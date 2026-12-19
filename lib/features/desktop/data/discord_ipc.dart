import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import '../../../l10n/l10n.dart';

/// The Prism app registered on Discord: built in, so nobody has to touch the
/// developer portal. An application id is public (it travels in every status),
/// not a secret. Settings can still override it with your own.
const prismDiscordClientId = '1568018022571180102';

// ------------------------------------------------------------------ frames

/// Discord IPC frame: little-endian int32 opcode, int32 length, UTF-8 JSON.
Uint8List encodeFrame(int op, Map<String, Object?> payload) => _frameBytes(op, utf8.encode(jsonEncode(payload)));

Uint8List _frameBytes(int op, List<int> body) {
  final b = ByteData(8 + body.length)
    ..setInt32(0, op, Endian.little)
    ..setInt32(4, body.length, Endian.little);
  final out = b.buffer.asUint8List();
  out.setRange(8, out.length, body);
  return out;
}

/// Parses (op, length) from an 8-byte header.
(int, int) decodeHeader(Uint8List h) {
  final b = ByteData.sublistView(h);
  return (b.getInt32(0, Endian.little), b.getInt32(4, Endian.little));
}

/// A stable local position label also works when Discord can't freeze a bar.
String discordTime(Duration time) {
  final seconds = time.inSeconds < 0 ? 0 : time.inSeconds;
  final mins = (seconds ~/ 60) % 60;
  final secs = (seconds % 60).toString().padLeft(2, '0');
  if (seconds < 3600) return '$mins:$secs';
  return '${seconds ~/ 3600}:${mins.toString().padLeft(2, '0')}:$secs';
}

/// SET_ACTIVITY payload for a song (pure, tested).
Map<String, Object?> activityFrame({
  required String title,
  required String artist,
  required String album,
  required bool playing,
  required Duration position,
  required Duration duration,
  required int nowMs,
  required int pid,
  double speed = 1,
  String? largeImageKey,
  String? coverUrl,
  String? linkUrl,
  String? artistUrl,
  String? coverLink,
  String? badge,
  String? badgeHint,
  String? badgeLink,
  bool decorated = false,
  bool minimal = false,
  List<(String, String)> buttons = const [],
  (String, int, int)? party,
}) {
  final rate = speed.isFinite && speed > 0 ? speed.clamp(0.25, 4.0) : 1.0;
  final length = duration.inMilliseconds;
  final elapsed = length > 0
      ? position.inMilliseconds.clamp(0, length)
      : position.isNegative
      ? 0
      : position.inMilliseconds;
  final start = nowMs - (elapsed / rate).round();
  final image = !minimal && coverUrl != null && coverUrl.isNotEmpty ? coverUrl : largeImageKey;
  final who = artist.isEmpty ? l10n.unknownArtist : artist;
  final song = title.isEmpty ? l10n.unknownSong : title;
  final name = minimal
      ? l10n.discordMusic
      : decorated
      ? '${playing ? "▶" : "Ⅱ"}  $song'
      : song;
  final time = discordTime(Duration(milliseconds: elapsed));
  final whenPaused = length > 0 ? '$time / ${discordTime(duration)}' : time;
  final state = minimal
      ? (playing ? l10n.playingInPrism : l10n.paused2)
      : !playing && (elapsed > 0 || length > 0)
      ? '${l10n.paused2} $whenPaused  ·  $who'
      : !playing
      ? l10n.paused(who)
      : decorated && (rate - 1).abs() >= 0.005
      ? '$who  ·  ${fmtNum(rate, (rate * 10).round() == rate * 10 ? 1 : 2)}×'
      : who;
  final caption = [
    if (!minimal && album.isNotEmpty) album,
    if (!minimal && decorated && party != null) '${l10n.listeningTogether} · ${fmtNum(party.$2)}',
  ].join('  ·  ');
  return {
    'cmd': 'SET_ACTIVITY',
    'nonce': '$nowMs',
    'args': {
      'pid': pid,
      'activity': {
        'type': 2, // "Listening to"
        // Member list shows "Listening to <song>" instead of the app name.
        'status_display_type': 2,
        'details': _cut(name),
        'state': _cut(state),
        if (!minimal && linkUrl != null && linkUrl.isNotEmpty) 'details_url': linkUrl,
        if (!minimal && artistUrl != null) 'state_url': artistUrl,
        // A paused presence uses text. Future timestamps reset the bar to 0.
        if (!minimal && playing && length > 0) 'timestamps': {'start': start, 'end': start + (length / rate).round()},
        'assets': {
          if (image != null && image.isNotEmpty) 'large_image': image,
          'large_text': _cut(caption.isEmpty ? 'Prism' : caption),
          if (!minimal && coverLink != null) 'large_url': coverLink,
          if (!minimal && badge != null) ...{
            'small_image': badge,
            'small_text': _cut(badgeHint ?? (playing ? l10n.playingInPrism : l10n.paused2)),
            'small_url': ?badgeLink,
          },
        },
        if (!minimal && buttons.isNotEmpty)
          'buttons': [
            for (final (label, url) in buttons.take(2)) {'label': _cut(label, limit: 30), 'url': url},
          ],
        // "Listening together" shows as a group on the profile.
        if (!minimal && party != null)
          'party': {
            'id': party.$1,
            'size': [party.$2, party.$3],
          },
      },
    },
  };
}

/// What an activity shows, without the nonce and with the bar's times to the
/// nearest two seconds: the same key twice is not worth one of Discord's few
/// updates (about five per 20 s; more are held back, so the next song showed late).
String activityKey(Map<String, Object?>? frame) {
  if (frame == null) return 'clear';
  Object? round(Object? v) => switch (v) {
    final Map<Object?, Object?> m => {for (final e in m.entries) e.key: e.key == 'nonce' ? null : round(e.value)},
    final List<Object?> l => [for (final x in l) round(x)],
    final int n when n > 1000000000000 => (n / 2000).round(),
    _ => v,
  };
  return jsonEncode(round(frame));
}

/// The same activity with only the plain fields: used when Discord refuses
/// an extra (links and buttons depend on the Discord version).
Map<String, Object?> plainActivity(Map<String, Object?> frame) {
  final args = frame['args'] as Map<String, Object?>?;
  final activity = args?['activity'] as Map<String, Object?>?;
  if (args == null || activity == null) return frame;
  return {
    ...frame,
    'args': {
      ...args,
      'activity': {
        for (final e in activity.entries)
          if (const {'type', 'state', 'details', 'timestamps'}.contains(e.key)) e.key: e.value,
        if (activity['assets'] case final Map assets)
          'assets': {
            if (assets['large_image'] != null) 'large_image': assets['large_image'],
            if (assets['large_text'] != null) 'large_text': assets['large_text'],
          },
      },
    },
  };
}

String _cut(String s, {int limit = 120}) {
  final clean = s.replaceAll(RegExp(r'[\x00-\x1f\x7f]+'), ' ').trim();
  if (clean.length <= limit) return clean.length < 2 ? '$clean ' : clean;
  // IPC strings are UTF-8. Never split the surrogate pair of an emoji.
  var end = limit - 1;
  if (clean.codeUnitAt(end - 1) & 0xfc00 == 0xd800) end--;
  return '${clean.substring(0, end)}…';
}

// ------------------------------------------------------- Win32 named pipe

final class _K32 {
  _K32() : _lib = DynamicLibrary.open('kernel32.dll');
  final DynamicLibrary _lib;

  late final createFile = _lib
      .lookupFunction<
        IntPtr Function(Pointer<Utf16>, Uint32, Uint32, Pointer<Void>, Uint32, Uint32, IntPtr),
        int Function(Pointer<Utf16>, int, int, Pointer<Void>, int, int, int)
      >('CreateFileW');
  late final writeFile = _lib
      .lookupFunction<
        Int32 Function(IntPtr, Pointer<Uint8>, Uint32, Pointer<Uint32>, Pointer<Void>),
        int Function(int, Pointer<Uint8>, int, Pointer<Uint32>, Pointer<Void>)
      >('WriteFile');
  late final readFile = _lib
      .lookupFunction<
        Int32 Function(IntPtr, Pointer<Uint8>, Uint32, Pointer<Uint32>, Pointer<Void>),
        int Function(int, Pointer<Uint8>, int, Pointer<Uint32>, Pointer<Void>)
      >('ReadFile');
  late final closeHandle = _lib.lookupFunction<Int32 Function(IntPtr), int Function(int)>('CloseHandle');
  late final peekNamedPipe = _lib
      .lookupFunction<
        Int32 Function(IntPtr, Pointer<Void>, Uint32, Pointer<Uint32>, Pointer<Uint32>, Pointer<Uint32>),
        int Function(int, Pointer<Void>, int, Pointer<Uint32>, Pointer<Uint32>, Pointer<Uint32>)
      >('PeekNamedPipe');
}

/// Blocking client for Discord's local IPC pipe (use from an isolate).
class DiscordIpc {
  DiscordIpc({this.pipeBase = r'\\.\pipe\discord-ipc-'});

  final String pipeBase;
  final _k = _K32();
  int _handle = -1;

  static const _genericRW = 0x80000000 | 0x40000000;
  static const _openExisting = 3;

  bool get connected => _handle != -1;

  /// Pipe found but Discord said no (wrong id). Null while it's not running.
  String? get refusal => lastReply?['code'] != null ? (lastReply?['message'] as String? ?? 'Refused') : null;

  /// The Discord user from the handshake.
  String? get userName {
    final data = lastReply?['data'];
    if (data is! Map) return null;
    final user = data['user'];
    if (user is! Map) return null;
    final name = user['global_name'] ?? user['username'];
    return name is String ? name : null;
  }

  /// Connects to the first pipe 0..9 and performs the handshake.
  bool connect(String clientId) {
    lastReply = null;
    for (var i = 0; i < 10 && _handle == -1; i++) {
      final name = '$pipeBase$i'.toNativeUtf16();
      final h = _k.createFile(name, _genericRW, 0, nullptr, _openExisting, 0, 0);
      calloc.free(name);
      if (h != -1 && h != 0) _handle = h;
    }
    if (_handle == -1) return false;
    lastReply = send(0, {'v': 1, 'client_id': clientId});
    // A wrong ID still answers, with {code: 4000, message: Invalid Client ID}.
    if (!connected || lastReply == null || lastReply!['code'] != null) {
      close();
      return false;
    }
    return true;
  }

  /// Last handshake reply (READY, or an error like "Invalid Client ID").
  Map<String, dynamic>? lastReply;

  void _write(Uint8List frame) {
    final buf = calloc<Uint8>(frame.length);
    final n = calloc<Uint32>();
    try {
      buf.asTypedList(frame.length).setAll(0, frame);
      if (_k.writeFile(_handle, buf, frame.length, n, nullptr) == 0 || n.value != frame.length) {
        throw const OSError('write');
      }
    } finally {
      calloc.free(buf);
      calloc.free(n);
    }
  }

  int _available(Pointer<Uint32> count) {
    if (_k.peekNamedPipe(_handle, nullptr, 0, nullptr, count, nullptr) == 0) throw const OSError('pipe disconnected');
    return count.value;
  }

  /// Detect a Discord restart while a long song is playing, even when
  /// there has been no reason to publish a new activity.
  bool checkIdle() {
    if (!connected) return false;
    final count = calloc<Uint32>();
    try {
      final timer = Stopwatch()..start();
      for (var i = 0; i < 8 && _available(count) > 0; i++) {
        _receive(timer);
        if (!connected) return false;
      }
      return true;
    } on Object {
      close();
      return false;
    } finally {
      calloc.free(count);
    }
  }

  /// Discord may ping before acknowledging an activity. Echo the original
  /// bytes in a PONG, then keep waiting for the actual reply.
  Map<String, dynamic>? _receive(Stopwatch timer) {
    final (op, len) = decodeHeader(_read(8, timer));
    if (len < 0 || len > 1024 * 1024) throw const FormatException('Discord frame length');
    final body = _read(len, timer);
    if (op == 3) {
      _write(_frameBytes(4, body));
      return null;
    }
    if (op == 4) return null;
    if (op == 2) {
      close();
    } else if (op != 1) {
      throw const FormatException('Discord opcode');
    }
    return jsonDecode(utf8.decode(body)) as Map<String, dynamic>;
  }

  Map<String, dynamic>? send(int op, Map<String, Object?> payload) {
    if (!connected) return null;
    try {
      _write(encodeFrame(op, payload));
      final timer = Stopwatch()..start();
      for (var i = 0; i < 16 && connected; i++) {
        final response = _receive(timer);
        if (response == null) continue;
        if (!connected) return op == 0 ? response : null;
        if (response['nonce'] != null && response['nonce'] != payload['nonce']) continue;
        return response;
      }
      close();
      return null;
    } on Object {
      close();
      return null;
    }
  }

  Uint8List _read(int len, Stopwatch timer) {
    final out = Uint8List(len);
    final buf = calloc<Uint8>(len == 0 ? 1 : len);
    final n = calloc<Uint32>();
    try {
      var got = 0;
      while (got < len) {
        if (timer.elapsed > const Duration(seconds: 3)) throw const OSError('Discord reply timeout');
        final available = _available(n);
        if (available == 0) {
          // This client belongs to the dedicated IPC isolate.
          sleep(const Duration(milliseconds: 8));
          continue;
        }
        final length = available < len - got ? available : len - got;
        if (_k.readFile(_handle, buf + got, length, n, nullptr) == 0 || n.value == 0) throw const OSError('read');
        got += n.value;
      }
      out.setAll(0, buf.asTypedList(len));
      return out;
    } finally {
      calloc.free(buf);
      calloc.free(n);
    }
  }

  void close() {
    if (_handle != -1) _k.closeHandle(_handle);
    _handle = -1;
  }
}

// ------------------------------------------------- background isolate

/// How the status is doing, for the settings page.
enum DiscordLink { off, needsId, notRunning, badId, connected, basic, refused }

class DiscordStatus {
  const DiscordStatus(this.link, {this.user, this.message});
  final DiscordLink link;
  final String? user;
  final String? message;
}

/// Keeps one Discord connection in a background isolate (pipe reads block).
/// Send activities with [update]; null clears the presence. If Discord isn't
/// running it keeps trying, and shows the song as soon as Discord starts.
class DiscordPresence {
  DiscordPresence({this.onStatus});

  final void Function(DiscordStatus)? onStatus;
  SendPort? _port;
  Isolate? _isolate;
  ReceivePort? _inbox;

  Future<void> start() async {
    if (!Platform.isWindows || _isolate != null) return;
    final inbox = ReceivePort();
    _inbox = inbox;
    final ready = Completer<SendPort>();
    inbox.listen((msg) {
      if (msg is SendPort) {
        ready.complete(msg);
      } else if (msg is List) {
        onStatus?.call(
          DiscordStatus(DiscordLink.values[msg[0] as int], user: msg[1] as String?, message: msg[2] as String?),
        );
      }
    });
    _isolate = await Isolate.spawn(_main, inbox.sendPort);
    _port = await ready.future;
  }

  void update(String clientId, Map<String, Object?>? activity) => _port?.send([clientId, activity]);

  void stop() {
    _port?.send(null);
    _inbox?.close();
    _inbox = null;
    _isolate = null;
    _port = null;
  }

  static void _main(SendPort reply) {
    final inbox = ReceivePort();
    reply.send(inbox.sendPort);
    final ipc = DiscordIpc();
    var client = '';
    Map<String, Object?>? last;
    String? sentKey;
    String? reported;

    void report(DiscordLink link, {String? user, String? message}) {
      final key = '${link.index}|$user|$message';
      if (key == reported) return;
      reported = key;
      reply.send([link.index, user, message]);
    }

    void apply() {
      if (client.isEmpty) return;
      if (!ipc.connected) {
        if (!ipc.connect(client)) {
          final refused = ipc.refusal;
          if (refused != null) {
            report(DiscordLink.badId, message: refused);
          } else {
            report(DiscordLink.notRunning);
          }
          return;
        }
        report(DiscordLink.connected, user: ipc.userName);
        sentKey = null; // a new connection shows nothing yet
      }
      final key = activityKey(last);
      if (key == sentKey) return;
      final frame =
          last ??
          {
            'cmd': 'SET_ACTIVITY',
            'nonce': 'clear',
            'args': {'pid': pid},
          };
      final answer = ipc.send(1, frame);
      if (answer == null) {
        sentKey = null;
        report(DiscordLink.notRunning); // Discord was closed; retried below
        return;
      }
      if (answer['evt'] == 'ERROR' && last != null) {
        final basic = ipc.send(1, plainActivity(frame));
        if (basic == null || basic['evt'] == 'ERROR') {
          sentKey = null;
          report(basic == null ? DiscordLink.notRunning : DiscordLink.refused);
          return;
        }
        report(DiscordLink.basic, user: ipc.userName);
      } else if (last != null) {
        report(DiscordLink.connected, user: ipc.userName);
      }
      sentKey = key;
    }

    final retry = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!ipc.checkIdle()) apply();
    });
    inbox.listen((msg) {
      if (msg == null) {
        retry.cancel();
        ipc.close();
        inbox.close();
        return;
      }
      final list = msg as List;
      final id = list[0] as String;
      last = (list[1] as Map?)?.cast<String, Object?>();
      if (id.isEmpty) {
        if (ipc.connected) {
          ipc.send(1, {
            'cmd': 'SET_ACTIVITY',
            'nonce': 'off',
            'args': {'pid': pid},
          });
        }
        ipc.close();
        client = '';
        sentKey = null;
        reported = null;
        return;
      }
      if (id != client) {
        ipc.close();
        client = id;
      }
      apply();
    });
  }
}
