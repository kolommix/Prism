import 'dart:math';

import '../../library/data/library_repository.dart';
import '../../library/domain/track.dart';
import '../../player/application/player_controller.dart';
import '../../player/domain/playback_queue.dart';

/// The peer can only operate the PC's existing player. No paths, source IDs,
/// tokens, URLs to play, shell commands or arbitrary database IDs on the wire.
enum PcAction { status, play, pause, next, previous, seek, volume, mute, shuffle, repeat, favorite, jump }

class PcRemoteDenied implements Exception {
  const PcRemoteDenied();
}

class PcRemoteStale implements Exception {
  const PcRemoteStale();
}

const _pageSize = 31;
const _maxDuration = 365 * Duration.millisecondsPerDay;

String _text(String value) => value.length <= 256 ? value : String.fromCharCodes(value.runes.take(256));

class PcSong {
  const PcSong(this.index, this.title, this.artist);

  final int index;
  final String title;
  final String artist;
}

class PcState {
  const PcState({
    required this.revision,
    required this.title,
    required this.artist,
    required this.album,
    required this.repeat,
    required this.index,
    required this.total,
    required this.positionMs,
    required this.durationMs,
    required this.playing,
    required this.shuffled,
    required this.favorite,
    required this.canFavorite,
    required this.volume,
    required this.queue,
  });

  final String revision, title, artist, album, repeat;
  final int index, total, positionMs, durationMs;
  final bool playing, shuffled, favorite, canFavorite;
  final double volume;
  final List<PcSong> queue;
  bool get muted => volume == 0;

  Map<String, dynamic> toJson() => {
    'revision': revision,
    'title': title,
    'artist': artist,
    'album': album,
    'repeat': repeat,
    'index': index,
    'total': total,
    'positionMs': positionMs,
    'durationMs': durationMs,
    'playing': playing,
    'shuffled': shuffled,
    'favorite': favorite,
    'canFavorite': canFavorite,
    'volume': volume,
    'queue': [
      for (final item in queue) [item.index, item.title, item.artist],
    ],
  };

  factory PcState.fromJson(Map<String, dynamic> json) {
    final rows = json['queue'] as List;
    final total = json['total'] as int;
    final index = json['index'] as int;
    final duration = json['durationMs'] as int;
    final position = json['positionMs'] as int;
    final volume = (json['volume'] as num).toDouble();
    if (rows.length > _pageSize ||
        total < 0 ||
        total > 0x7fffffff ||
        (total == 0 ? index != -1 : index < 0 || index >= total) ||
        duration < 0 ||
        duration > _maxDuration ||
        position < 0 ||
        position > duration ||
        !volume.isFinite ||
        volume < 0 ||
        volume > 1 ||
        !const {'off', 'one', 'all'}.contains(json['repeat'])) {
      throw const FormatException();
    }
    final queue = <PcSong>[];
    for (final row in rows) {
      if (row case [int i, String title, String artist]
          when i >= 0 && i < total && (queue.isEmpty || queue.last.index + 1 == i)) {
        queue.add(PcSong(i, _text(title), _text(artist)));
      } else {
        throw const FormatException();
      }
    }
    return PcState(
      revision: json['revision'] as String,
      title: _text(json['title'] as String),
      artist: _text(json['artist'] as String),
      album: _text(json['album'] as String),
      repeat: json['repeat'] as String,
      index: index,
      total: total,
      positionMs: position,
      durationMs: duration,
      playing: json['playing'] as bool,
      shuffled: json['shuffled'] as bool,
      favorite: json['favorite'] as bool,
      canFavorite: json['canFavorite'] as bool,
      volume: volume,
      queue: List.unmodifiable(queue),
    );
  }
}

/// One instance per paired host. A token identifies this exact immutable queue
/// and current index. Late taps from before a skip, reorder or PC restart must
/// never act on the replacement song.
class PcRemote {
  PcRemote(this._player, this._library);

  final PlayerController _player;
  final LibraryRepository _library;
  final _random = Random.secure();
  WeakReference<PlaybackQueue>? _seen;
  String _revision = '';
  bool _executing = false;

  String get _stamp {
    if (!identical(_seen?.target, _player.queue)) {
      _seen = WeakReference(_player.queue);
      _revision = List.generate(4, (_) => _random.nextInt(1 << 30)).join('-');
    }
    return _revision;
  }

  int get _duration {
    final state = _player.state;
    final track = _player.current;
    if (track == null) return 0;
    final output = state.trackId == null || state.trackId == track.id ? state.duration?.inMilliseconds : null;
    return (output ?? track.durationMs).clamp(0, _maxDuration);
  }

  Future<bool> _saved(Track? track) async =>
      track != null && track.id > 0 && (await _library.trackById(track.id))?.uri == track.uri;

  Future<PcState> _snapshot(int? first) async {
    final queue = _player.queue;
    final revision = _stamp;
    final track = queue.current;
    final saved = await _saved(track);
    final favorite = saved && await _library.isFavorite(track!.id);
    if (_stamp != revision) throw const PcRemoteStale();
    final engine = _player.state;
    final duration = _duration;
    final start = first != null && first < queue.length
        ? first
        : max<int>(0, min<int>(queue.index - 10, queue.length - _pageSize));
    String artist(Track song) => _text(song.artist.isNotEmpty ? song.artist : song.albumArtist);
    return PcState(
      revision: revision,
      title: _text(track?.title ?? ''),
      artist: track == null ? '' : artist(track),
      album: _text(track?.album ?? ''),
      repeat: queue.repeatMode.name,
      index: queue.index,
      total: queue.length,
      positionMs: engine.trackId == null || engine.trackId == track?.id
          ? engine.position.inMilliseconds.clamp(0, duration)
          : 0,
      durationMs: duration,
      playing: engine.playing,
      shuffled: queue.shuffled,
      canFavorite: saved,
      favorite: favorite,
      volume: _player.volume.clamp(0, 1),
      queue: [
        for (var i = start; i < min(queue.length, start + _pageSize); i++)
          PcSong(i, _text(queue.tracks[i].title), artist(queue.tracks[i])),
      ],
    );
  }

  /// Permission is checked again after asynchronous database lookups. A
  /// paired client cannot enqueue concurrent mutations or forward commands to
  /// a third device through a listen-together guest.
  Future<PcState> handle(Map<String, dynamic> request, bool Function() allowed) async {
    void check() {
      if (!allowed() || _player.remote != null) throw const PcRemoteDenied();
    }

    check();
    final action = PcAction.values.byName(request['action'] as String);
    final value = request['value'] as num?;
    if (value != null && !value.isFinite) throw const FormatException();
    if (action == PcAction.status) {
      if (value != null && (value is! int || value < 0)) throw const FormatException();
      return _snapshot(value as int?);
    }
    void validate() {
      check();
      if (request['revision'] != _stamp) throw const PcRemoteStale();
    }

    validate();
    if (_executing) throw const PcRemoteStale();
    _executing = true;
    try {
      if (_player.current == null && action != PcAction.volume && action != PcAction.mute) {
        throw const PcRemoteStale();
      }
      switch (action) {
        case PcAction.status:
          throw const FormatException();
        case PcAction.play:
          await _player.play();
        case PcAction.pause:
          await _player.pause();
        case PcAction.next:
          await _player.skipNext();
        case PcAction.previous:
          await _player.skipPrevious();
        case PcAction.seek:
          if (value is! int || value < 0 || value > _duration || _duration == 0) throw const FormatException();
          await _player.seek(Duration(milliseconds: value));
        case PcAction.volume:
          if (value == null || value < 0 || value > 1) throw const FormatException();
          await _player.setVolume(value.toDouble());
        case PcAction.mute:
          if (request['muted'] != (_player.volume == 0)) throw const PcRemoteStale();
          await _player.toggleMute();
        case PcAction.shuffle:
          await _player.toggleShuffle();
        case PcAction.repeat:
          await _player.cycleRepeat();
        case PcAction.favorite:
          final track = _player.current!;
          if (!await _saved(track) || request['favorite'] != await _library.isFavorite(track.id)) {
            throw const PcRemoteStale();
          }
          validate();
          await _library.toggleFavorite(track.id);
        case PcAction.jump:
          if (value is! int || value < 0 || value >= _player.queue.length) throw const FormatException();
          await _player.jumpTo(value);
      }
      check();
      return await _snapshot(null);
    } finally {
      _executing = false;
    }
  }
}
