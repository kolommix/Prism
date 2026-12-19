import 'dart:io';
import 'dart:math' as math;

import '../../tools/domain/track_matching.dart';
import '../../audio_fx/domain/eq_settings.dart';
import '../../audio_fx/domain/eq_math.dart';

EqSettings? _readEq(Object? value) {
  if (value is! Map || value['enabled'] is! bool) return null;
  final gains = value['gainsDb'];
  if (gains is! List || gains.length != eqBandFrequencies.length) return null;
  final bass = value['bassBoost'], preamp = value['preampDb'];
  if (bass is! num || preamp is! num || !bass.isFinite || !preamp.isFinite ||
      gains.any((v) => v is! num || !v.isFinite)) {
    return null;
  }
  final eq = EqSettings(enabled:value['enabled']==true,
    gainsDb:gains.cast<num>().map((v)=>v.toDouble()).toList(),bassBoost:bass.toDouble(),
    preampDb:preamp.toDouble()).sanitized();
  return eq.copyWith(preampDb:math.min(eq.preampDb,eqAutoPreampDb(eq)));
}

/// What the host broadcasts.
class SharedState {
  const SharedState({
    required this.queue,
    required this.index,
    required this.positionMs,
    required this.playing,
    required this.speed,
    required this.sentAtMs,
    this.queueVersion = 0,
    this.includesQueue = false,
    this.hostName = '',
    this.people = const [],
    this.who = const [],
    this.control = false,
    this.eq,
  });

  final List<TrackRef> queue;
  final int index;
  final int positionMs;
  final bool playing;
  final double speed;

  /// Host clock (ms since epoch) when the position was read.
  final int sentAtMs;

  /// Changes with the queue. Most messages leave [queue] empty and only carry
  /// this; a guest who missed the last queue asks for it again.
  final int queueVersion;
  // An empty snapshot clears playback, an empty delta only updates position.
  final bool includesQueue;

  final String hostName;

  /// Everyone listening with the host.
  final List<String> people;

  /// The same people with how it goes for each (newer versions).
  final List<SessionPerson> who;

  /// Guests may play, pause, skip, seek and add songs.
  final bool control;
  final EqSettings? eq;

  Map<String, Object> toJson() => {
        't': 'state',
        'queue': [for (final r in queue) r.toJson()],
        'index': index,
        'pos': positionMs,
        'playing': playing,
        'speed': speed,
        'at': sentAtMs,
        'qv': queueVersion,
        if (includesQueue) 'full': true,
        'name': hostName,
        'people': people,
        'who': [for (final w in who) w.toJson()],
        'ctl': control,
        if (eq case final settings?) 'eq': settings.toJson()..remove('presetName'),
      };

  factory SharedState.fromJson(Map<String, dynamic> j) {
    // A peer can send anything: keep the lists small enough that one message
    // can't freeze the sheet (a 500 KB `people` list used to become chips).
    final name = j['name'];
    return SharedState(
      queue: [
        for (final r in (j['queue'] as List? ?? const []).take(200))
          if (r is Map) TrackRef.fromJson(Map<String, dynamic>.from(r)),
      ],
      index: j['index'] is int ? j['index'] as int : 0,
      positionMs: j['pos'] is int ? j['pos'] as int : 0,
      playing: j['playing'] == true,
      speed: (j['speed'] as num?)?.toDouble().clamp(0.25,4.0) ?? 1,
      eq: _readEq(j['eq']),
      sentAtMs: j['at'] is int ? j['at'] as int : 0,
      queueVersion: j['qv'] is int ? j['qv'] as int : 0,
      includesQueue: j['full'] == true || j['index'] == -1,
      hostName: name is String ? (name.length > 40 ? name.substring(0, 40) : name) : '',
      people: [for (final p in (j['people'] as List? ?? const []).take(100)) if (p is String) p.length > 40 ? p.substring(0, 40) : p],
      who: [
        for (final w in (j['who'] as List? ?? const []).take(100))
          if (w is Map) SessionPerson.fromJson(w),
      ],
      control: j['ctl'] == true,
    );
  }

  /// Where the host is *now* (guest time + [clockOffsetMs] = host time).
  Duration expectedPosition({required int guestNowMs, required int clockOffsetMs}) {
    if (!playing) return Duration(milliseconds: positionMs);
    final elapsed = math.max(0, guestNowMs + clockOffsetMs - sentAtMs);
    return Duration(milliseconds: positionMs + (elapsed * speed).round());
  }
}

/// How it goes for one guest, shown to everyone.
enum PersonStatus {
  /// Plays along.
  listening,

  /// Looking for the host's song online.
  finding,

  /// Doesn't have the host's song and couldn't find it.
  missing;

  static PersonStatus parse(Object? v) => values.where((x) => x.name == v).firstOrNull ?? listening;
}

class SessionPerson {
  const SessionPerson(this.name, this.status);
  final String name;
  final PersonStatus status;

  Map<String, Object> toJson() => {'n': name, 'st': status.name};

  static SessionPerson fromJson(Map<dynamic, dynamic> j) {
    final n = j['n'];
    final name = n is String ? (n.length > 40 ? n.substring(0, 40) : n) : '';
    return SessionPerson(name, PersonStatus.parse(j['st']));
  }
}

/// What a guest asks the host to do (when the host lets guests control).
enum TogetherCommand {
  play,
  pause,
  seek,
  next,
  previous,

  /// Jump to a song of the shared queue (`i` = index in the shared window).
  jump,

  /// Songs to play right after the current one (`refs`).
  playNext,

  /// Songs for the end of the queue (`refs`).
  add,

  /// Play this song now (`refs`, one).
  playNow;

  static TogetherCommand? parse(Object? v) => values.where((x) => x.name == v).firstOrNull;
}

/// Guests send at most this many songs in one command.
const maxCommandSongs = 50;

/// Guest seeks when it is more than this far off.
const maxDrift = Duration(milliseconds: 700);

/// Should the guest seek? (pure, tested)
bool needsSeek(Duration local, Duration expected) => (local - expected).abs() > maxDrift;

/// Clock offset from one ping round trip (NTP-style, symmetric delay).
int clockOffsetMs({required int sentMs, required int receivedMs, required int hostMs}) =>
    hostMs + ((receivedMs - sentMs) ~/ 2) - receivedMs;

/// Prefer the least delayed recent round trip. A single delayed pong must
/// not move every guest seek by half the network stall.
class SessionClock {
  final _samples = <(int,int)>[];
  int get offset => _samples.isEmpty ? 0 : _samples.reduce((a,b)=>a.$1 < b.$1 ? a : b).$2;
  void reset()=>_samples.clear();
  void observe({required int sent,required int received,required int host}) {
    final rtt = received-sent;
    if (rtt < 0 || rtt > 4000 || host <= 0) return;
    _samples.add((rtt,clockOffsetMs(sentMs:sent,receivedMs:received,hostMs:host)));
    if (_samples.length > 5) _samples.removeAt(0);
  }
}

// ------------------------------------------------------------ session codes

const _alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; // no 0/O/1/I

/// Five characters: easy to read out, hard to bump into on a shared server.
String randomRoom([math.Random? r]) {
  final rnd = r ?? math.Random.secure();
  return List.generate(5, (_) => _alphabet[rnd.nextInt(_alphabet.length)]).join();
}

/// Which of [count] public servers a session is on, read from its code. The
/// host picks a code that points at the server it reached, so a guest goes
/// straight there, even when another server happens to answer for the guest.
int brokerOfRoom(String room, int count) {
  if (count <= 1 || room.isEmpty) return 0;
  return math.max(0, _alphabet.indexOf(room[0])) % count;
}

/// A random code that points at server [broker].
String randomRoomOn(int broker, int count, [math.Random? r]) {
  final rnd = r ?? math.Random.secure();
  while (true) {
    final room = randomRoom(rnd);
    if (brokerOfRoom(room, count) == broker) return room;
  }
}

/// The part of the queue guests get: a few songs back, more ahead. Big queues
/// stay small on the wire. (start, end) of [length] around [index].
(int, int) sharedWindow(int index, int length, {int before = 5, int after = 40}) =>
    (math.max(0, index - before), math.min(length, index + after + 1));

/// Same-Wi-Fi join code when the internet is off: room + host IPv4 in hex, e.g.
/// `K7QX-C0A80105`.
String lanCode(String room, InternetAddress ip) =>
    '$room-${ip.rawAddress.map((b) => b.toRadixString(16).padLeft(2, '0')).join().toUpperCase()}';

/// Parses a join code. `K7QX-C0A80105` → (room, host IP); `K7QXA` → (room, null)
/// meaning "find it on this network or on the server". Null = invalid.
(String, InternetAddress?)? parseJoinCode(String input) {
  final s = input.trim().toUpperCase().replaceAll(' ', '');
  final m = RegExp(r'^([A-Z0-9]{4,8})(?:-([0-9A-F]{8}))?$').firstMatch(s);
  if (m == null) return null;
  final hex = m.group(2);
  if (hex == null) return (m.group(1)!, null);
  final b = [for (var i = 0; i < 8; i += 2) int.parse(hex.substring(i, i + 2), radix: 16)];
  return (m.group(1)!, InternetAddress('${b[0]}.${b[1]}.${b[2]}.${b[3]}'));
}
