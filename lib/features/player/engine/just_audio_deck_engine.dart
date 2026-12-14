import 'dart:async';
import 'dart:math' as math;

import 'package:just_audio/just_audio.dart';

import '../../../core/sources/track_source.dart';
import '../../audio_fx/domain/eq_math.dart';
import '../../audio_fx/platform/audio_effects_backend.dart';
import '../../library/domain/track.dart';
import '../domain/playback_plan.dart';
import 'playback_engine.dart';

/// Resolves how a track should be played (live edit preset, track gain).
typedef PlanResolver = Future<PlaybackPlan> Function(Track track);

/// A track inside a deck's playlist window, expanded into its clips.
class _Entry {
  _Entry(this.track, this.plan);
  final Track track;
  final PlaybackPlan plan;
  int get clipCount => plan.clips.length;
}

/// One `just_audio` player plus bookkeeping.
class _Deck {
  _Deck(this.name) : player = AudioPlayer();

  final String name;
  final AudioPlayer player;

  /// Tracks currently in this player's playlist (current [+ next]).
  final window = <_Entry>[];

  double target = 1;
  double level = 1;
  double extraDb = 0;
  double? appliedPitch;

  int get flatLength => window.fold(0, (n, e) => n + e.clipCount);

  /// Maps a playlist index to (entry, clip).
  (int, int) locate(int flatIndex) {
    var i = flatIndex;
    for (var e = 0; e < window.length; e++) {
      if (i < window[e].clipCount) return (e, i);
      i -= window[e].clipCount;
    }
    return (window.isEmpty ? 0 : window.length - 1, 0);
  }

  _Entry? get current => window.isEmpty ? null : window.first;

  /// Clip index of the current entry that is playing now.
  int get clipIndex {
    final (e, c) = locate(player.currentIndex ?? 0);
    return e == 0 ? c : 0;
  }
}

class _Fade {
  _Fade(this.length);

  Duration length;
  final clock = Stopwatch();
  final done = Completer<void>();
  double from = 0;

  double get progress => from + (1 - from) * (clock.elapsedMicroseconds / length.inMicroseconds).clamp(0, 1);

  void shorten(Duration limit) {
    final current = progress;
    if (length * ((1 - current) / (1 - from)) <= limit) return;
    from = current;
    length = limit;
    clock.reset();
  }
}

/// [PlaybackEngine] built on two `just_audio` players ("decks").
///
/// **Gapless mode** (crossfade = 0): automatic playback uses the active deck.
/// Its playlist is a sliding window `[current clips…, next clips…]`; the backend
/// (ExoPlayer on Android, libmpv via media_kit on Windows) pre-buffers what
/// comes next and switches without a gap. When playback enters the next
/// track we drop the old track's clips and the controller appends a new next.
///
/// **Crossfade mode**: the active deck holds only the current track. The
/// spare deck prepares the new track. Once ready, the new deck becomes
/// active, starts silently, and the two independent levels are mixed.
///
/// **Plans**: a track is played according to its [PlaybackPlan] – a plain
/// track is one source; a track with a live edit preset is a run of clipped
/// sources. On every clip change the engine applies that clip's speed,
/// pitch and gain; fades and the A-B loop are driven by a 50 ms ticker.
///
/// All playlist mutations run through [_serial] so they never interleave.
class JustAudioDeckEngine implements PlaybackEngine {
  JustAudioDeckEngine({
    required this._sources,
    AudioEffectsBackend? effects,
    PlanResolver? planFor,
    this._ownsEffects = true,
  }) : _effects = effects ?? NoAudioEffects(),
       _planFor = planFor ?? ((_) async => PlaybackPlan.plain) {
    for (final deck in _decks) {
      _subs.add(deck.player.playerStateStream.listen((s) => _onPlayerState(deck, s)));
      _subs.add(deck.player.currentIndexStream.listen((i) => _onIndex(deck, i)));
      _subs.add(deck.player.durationStream.listen((_) => _emit()));
      _subs.add(deck.player.errorStream.listen((e) => _onPlayerError(deck, e)));
    }
    _effectsReady = _effects.attach([for (final d in _decks) d.player]);
  }

  final TrackSourceRegistry _sources;
  final AudioEffectsBackend _effects;
  late final Future<void> _effectsReady;
  final PlanResolver _planFor;

  /// False when the effects backend is shared with another engine.
  final bool _ownsEffects;
  final _decks = [_Deck('A'), _Deck('B')];
  final _subs = <StreamSubscription<Object?>>[];
  final _stateCtrl = StreamController<EngineState>.broadcast();
  final _eventCtrl = StreamController<EngineEvent>.broadcast(sync: true);
  final _volumeCtrl = StreamController<double>.broadcast(sync: true);

  int _activeIdx = 0;
  _Deck get _active => _decks[_activeIdx];
  _Deck get _idle => _decks[1 - _activeIdx];

  Track? _next;
  Duration _crossfade = Duration.zero;
  bool _smooth = false;
  bool _repeatOne = false;
  double _volume = 1.0;
  bool _muted = false;
  double _sleepGain = 1;
  double? Function(Track)? _volumeFor;
  double _speed = 1.0;
  double _pitch = 0.0;
  double _preampDb = 0.0;
  Duration? _loopA, _loopB;
  _Fade? _fade;
  bool get _fading => _fade != null;
  bool _disposed = false;
  bool _openingStandby = false;
  int _request = 0;
  Completer<void>? _cancelLoad;
  int _volumeRequest = 0;
  (int, double)? _volumeOverride;
  bool _loading = false;
  int _nextRevision = 0;
  int? _preparingRevision;
  int? _gaplessPreparing;
  bool _tickQueued = false;
  Duration? _tickInterval;
  static const _manualFade = Duration(milliseconds: 300);
  bool _endedSent = false;

  /// Should the song be audible? A pause during a slow open (a stream can take
  /// seconds) must win over the play decision made when the load was asked for;
  /// otherwise the sleep timer (and every pause while skipping) was undone.
  bool _playWanted = false;

  /// The next track couldn't be resolved (e.g. a stream link failed): when the
  /// current one ends we report [EngineEvent.failed] so the controller loads
  /// it again (and skips it if it still fails) instead of stopping.
  bool _nextUnresolved = false;
  int _tickCount = 0;
  Duration _lastWrapPosition = Duration.zero;
  Timer? _ticker;
  EngineState _state = const EngineState();

  /// Why the last load failed, so the UI can say it (e.g. "you're offline").
  Object? _lastError;
  @override
  Object? get lastError => _lastError;
  Future<void> _serial = Future.value();

  bool get _gapless => _crossfade == Duration.zero;

  @override
  Stream<EngineState> get stateStream => _stateCtrl.stream;
  @override
  EngineState get state => _state;
  @override
  Stream<EngineEvent> get events => _eventCtrl.stream;
  @override
  Stream<double> get volumeChanges => _volumeCtrl.stream;
  @override
  Track? get currentTrack => _active.current?.track;

  @override
  void setTrackVolumeResolver(double? Function(Track)? resolve) => _volumeFor = resolve;

  void _targetFor(_Deck deck, Track track) {
    final override = _volumeOverride;
    final saved = override?.$1 == track.id ? override?.$2 : _volumeFor?.call(track);
    deck.level = deck.target = saved != null && saved > 0 ? saved.clamp(0.0, 1.0) : _volume;
  }

  void _publishTarget() {
    _effects.setActivePlayer(_active.player);
    _volume = _active.target;
    final override = _volumeOverride;
    final displayed = override?.$1 == currentTrack?.id ? override?.$2 ?? _volume : _volume;
    _volumeCtrl.add(_muted ? 0 : displayed);
  }

  /// Runs [op] after every previously queued operation finished.
  Future<void> _run(Future<void> Function() op) {
    final result = _serial.then((_) async {
      if (_disposed) return;
      await _effectsReady;
      if (!_disposed) await op();
    });
    _serial = result.catchError((Object _) {});
    return result;
  }

  void _schedule(Future<void> Function() op) {
    unawaited(
      _run(op).catchError((Object error, StackTrace stack) {
        Zone.current.handleUncaughtError(error, stack);
      }),
    );
  }

  /// How long opening a song may take before it counts as failed.
  static const openLimitLocal = Duration(seconds: 15);
  static const openLimitRemote = Duration(seconds: 45);

  /// A local file that can't be opened is tried once more after this: a
  /// just-saved import can be held for a moment (antivirus scan, the import's
  /// own check).
  static const reopenDelay = Duration(milliseconds: 1500);

  /// Counts loads; a load that already reported its failure is not reported
  /// again by the player's error stream.
  int _loadGen = 0;
  int _failedGen = -1;

  bool _isLocal(_Entry e) => e.plan.renderedFile != null || e.track.sourceId == 'local';

  /// Puts [build]'s sources into [deck]. Never waits forever: a stuck open is
  /// stopped and counts as failed. Local songs get a second try.
  Future<void> _open(
    _Deck deck,
    bool local,
    Future<List<AudioSource>> Function() build, {
    int index = 0,
    Duration position = Duration.zero,
    bool retry = true,
  }) async {
    for (var attempt = 0; ; attempt++) {
      try {
        // Resolving a stream (HTTP requests, a cache lookup) is part of the
        // open: without a limit a dead network held every later command.
        final sources = await build().timeout(local ? openLimitLocal : openLimitRemote);
        await deck.player
            .setAudioSources(sources, initialIndex: index, initialPosition: position)
            .timeout(local ? openLimitLocal : openLimitRemote);
        return;
      } on Object catch (e) {
        if (e is TimeoutException) {
          // Ends the stuck open (the player is made again on the next load).
          await deck.player.stop().timeout(const Duration(seconds: 5), onTimeout: () {}).catchError((Object _) {});
        }
        if (!retry || !local || attempt > 0 || e is PlayerInterruptedException) rethrow;
        await Future<void>.delayed(reopenDelay);
      }
    }
  }

  Future<_Entry> _entryFor(Track track) async => _Entry(track, await _planFor(track));

  /// One just_audio source per clip (a plain track is one plain source).
  Future<List<AudioSource>> _sourcesFor(_Entry entry) async {
    final rendered = entry.plan.renderedFile;
    if (rendered != null) return [AudioSource.uri(Uri.file(rendered), tag: entry.track)];
    final source = _sources.sourceFor(entry.track);
    final uri = await source.resolvePlaybackUri(entry.track);
    final headers = await source.playbackHeaders(entry.track);
    AudioSource child() => AudioSource.uri(uri, headers: headers.isEmpty ? null : headers, tag: entry.track);
    if (!entry.plan.isEdited) return [child()];
    return [
      for (final c in entry.plan.clips)
        ClippingAudioSource(child: child() as UriAudioSource, start: c.sourceStart, end: c.sourceEnd, tag: entry.track),
    ];
  }

  /// Multi-clip tracks can't use LoopMode.one (that loops one clip), so
  /// repeat-one plays them alone with LoopMode.all.
  bool _isolate(_Entry e) => _repeatOne && e.clipCount > 1;

  LoopMode _loopModeFor(_Entry e) => !_repeatOne ? LoopMode.off : (e.clipCount > 1 ? LoopMode.all : LoopMode.one);

  // ------------------------------------------------------------- commands

  @override
  Future<void> load(
    Track current, {
    Track? next,
    Duration position = Duration.zero,
    bool play = true,
    bool transition = false,
  }) async {
    if (_disposed) return;
    final request = ++_request;
    _cancelLoad?.complete();
    final canceled = _cancelLoad = Completer<void>();
    if (_volumeOverride?.$1 != current.id) _volumeOverride = null;
    _loading = true;
    final wasPlaying = _playWanted &&
        _active.current != null &&
        _active.player.processingState != ProcessingState.completed;
    _playWanted = play;
    _setNextTrack(next);

    try {
      if (transition && _smooth && play && wasPlaying && current.id != currentTrack?.id) {
        // Resolve slow sources while the outgoing deck and transport remain live.
        final staged = _idle.current?.track.id == current.id && !_fading;
        final prepared = staged ? null : await Future.any([_prepare(current), canceled.future.then((_) => null)]);
        if (request != _request || _disposed) return;
        Future<void>? drained;
        await _run(() async {
          if (request != _request) return;
          final fade = _fade;
          if (fade == null) return;
          if (!_playWanted || !_active.player.playing) {
            await _finishFade();
          } else {
            // Free one deck quickly even when interrupting a long auto fade.
            fade.shorten(const Duration(milliseconds: 100));
            drained = fade.done.future;
          }
        });
        if (drained != null) await Future.any([drained!, canceled.future]);
        await _run(() async {
          if (request != _request) return;
          if (!_smooth) {
            await _loadNow(current, position: position, prepared: prepared);
            return;
          }
          if (_idle.current?.track.id != current.id) {
            final media = prepared ?? await _prepare(current);
            await _stage(media, position: position, retry: true);
          } else if (position != Duration.zero) {
            final (clip, inClip) = _idle.current!.plan.locate(position);
            await _idle.player.seek(inClip, index: clip);
          }
          if (request != _request || _disposed) {
            await _discardStaged();
            return;
          }
          await _startCrossfade(_manualFade, automatic: false);
        });
      } else {
        await _run(() async {
          if (request == _request) await _loadNow(current, position: position);
        });
      }
    } on Object catch (error) {
      await _run(() async {
        if (request != _request) return;
        await _discardStaged();
        await _reportLoadFailure(error);
      });
    } finally {
      if (request == _request) {
        _loading = false;
        _cancelLoad = null;
        await _run(() async {
          if (request != _request) return;
          if (_gapless && !_fading) await _syncGapless();
          // A short source or untimed PCM output may already have finished
          // while the load still owned the transport.
          await _checkCompleted();
        });
      }
    }
  }

  bool get _canOverlap => _active.player.playing && _active.player.processingState == ProcessingState.ready;

  Future<(_Entry, List<AudioSource>)> _prepare(Track track) async {
    final timeout = track.sourceId == 'local' ? openLimitLocal : openLimitRemote;
    return (() async {
      final entry = await _entryFor(track);
      return (entry, await _sourcesFor(entry));
    })().timeout(timeout);
  }

  Future<void> _stage(
    (_Entry, List<AudioSource>) media, {
    Duration position = Duration.zero,
    bool retry = false,
  }) async {
    final incoming = _idle;
    await _discardStaged();
    final (entry, sources) = media;
    final (clip, inClip) = entry.plan.locate(position);
    _openingStandby = true;
    try {
      await incoming.player.setVolume(0);
      incoming.window.add(entry);
      await _applyDeckParams(incoming, clipIndex: clip);
      await _open(incoming, _isLocal(entry), () async => sources, index: clip, position: inClip, retry: retry);
      await incoming.player.setLoopMode(_loopModeFor(entry));
      await _applyClipParams();
    } finally {
      _openingStandby = false;
    }
  }

  Future<void> _discardStaged() async {
    if (_fading) return;
    final deck = _idle;
    deck.window.clear();
    if (deck.player.processingState != ProcessingState.idle) await deck.player.stop();
  }

  /// Loads in place when there is no outgoing track to mix.
  Future<void> _loadNow(Track current, {required Duration position, (_Entry, List<AudioSource>)? prepared}) async {
    await _finishFade();
    await _discardStaged();
    _endedSent = false;
    _nextUnresolved = false;
    ++_loadGen;
    _loopA = _loopB = null;

    final entry = prepared?.$1 ?? await _entryFor(current);
    final (clip, inClip) = entry.plan.locate(position);
    final deck = _active;

    await deck.player.pause();
    _targetFor(deck, current);
    deck.window
      ..clear()
      ..add(entry);
    await _applyDeckParams(deck, clipIndex: clip);
    await _applyVolumes();
    await _open(
      deck,
      _isLocal(entry),
      () async => prepared?.$2 ?? await _sourcesFor(entry),
      index: clip,
      position: inClip,
    );
    await deck.player.setLoopMode(_loopModeFor(entry));
    await _applyClipParams();
    _publishTarget();
    if (_playWanted) _playDeck(deck);
    _startTicker();
    _emit();
  }

  Future<void> _reportLoadFailure(Object error) async {
    _lastError = error;
    _failedGen = _loadGen;
    _endedSent = true;
    await _finishFade();
    final deck = _active;
    deck.window.clear();
    await deck.player.stop().timeout(const Duration(seconds: 5), onTimeout: () {});
    _emit();
    _eventCtrl.add(EngineEvent.failed);
  }

  @override
  Future<void> reloadCurrent() => _run(() async {
    // Inside the queue on purpose: a reload asked for while a skip is
    // being opened must see that skip's track and its position, not the
    // ones from before it.
    final cur = _active.current;
    if (cur == null) return;
    final plan = await _planFor(cur.track);
    // Only the gain changed (e.g. loudness was just measured): swap the plan
    // in place – no reload, no hiccup.
    if (_sameStructure(cur.plan, plan)) {
      _active.window[0] = _Entry(cur.track, plan);
      await _applyVolumes();
      return;
    }
    // Re-read after the plan was built (another command may have run).
    final now = _active.current;
    if (now == null) return;
    final pos = _state.position;
    await _loadNow(now.track, position: pos);
    if (_gapless) await _syncGapless();
  });

  static bool _sameStructure(PlaybackPlan a, PlaybackPlan b) {
    if (a.clips.length != b.clips.length || a.fadeIn != b.fadeIn || a.fadeOut != b.fadeOut) return false;
    if (a.renderedFile != b.renderedFile) return false;
    for (var i = 0; i < a.clips.length; i++) {
      if (a.clips[i] != b.clips[i]) return false;
    }
    return true;
  }

  void _setNextTrack(Track? next) {
    if (_next?.id == next?.id) return;
    _next = next;
    _nextRevision++;
    _nextUnresolved = false;
  }

  @override
  Future<void> setNext(Track? next) {
    _setNextTrack(next);
    return _run(() async {
      if (_loading) return;
      if (!_fading && _idle.current?.track.id != _next?.id) await _discardStaged();
      if (_gapless && !_fading) await _syncGapless();
      if (!_gapless && _active.player.processingState == ProcessingState.completed) await _checkCompleted();
    });
  }

  Future<void> _syncGapless() async {
    final deck = _active;
    final cur = deck.current;
    if (cur == null || _loading) return;
    final (entry, _) = deck.locate(deck.player.currentIndex ?? 0);
    if (entry != 0) return; // the native gapless index callback owns the window now
    final next = _gapless && !_isolate(cur) ? _next : null;
    final buffered = deck.window.length > 1 ? deck.window[1].track : null;
    if (buffered?.id == next?.id) return;
    if (buffered != null) {
      await deck.player.removeAudioSourceRange(cur.clipCount, deck.flatLength);
      deck.window.removeAt(1);
    }
    if (next == null) return;
    final revision = _nextRevision;
    if (next.sourceId != 'local') {
      if (_gaplessPreparing != revision) {
        _gaplessPreparing = revision;
        unawaited(_prepareRemoteGapless(next, revision));
      }
      return;
    }
    try {
      final media = await _prepare(next);
      if (revision == _nextRevision) await _addGapless(media);
    } on Object {
      if (revision == _nextRevision) _nextUnresolved = true;
    }
  }

  Future<void> _prepareRemoteGapless(Track next, int revision) async {
    try {
      final media = await _prepare(next);
      await _run(() async {
        if (revision != _nextRevision || _loading || !_gapless || _fading) return;
        if (_active.player.processingState == ProcessingState.completed && _playWanted) {
          await _stage(media);
          if (revision == _nextRevision && !_loading && _playWanted) {
            await _startCrossfade(Duration.zero, automatic: true);
          }
        } else {
          await _addGapless(media);
        }
      });
    } on Object {
      await _run(() async {
        if (revision != _nextRevision || _loading) return;
        await _discardStaged();
        _nextUnresolved = true;
        await _checkCompleted();
      });
    } finally {
      if (_gaplessPreparing == revision) _gaplessPreparing = null;
    }
  }

  Future<void> _addGapless((_Entry, List<AudioSource>) media) async {
    final deck = _active;
    final (entry, sources) = media;
    deck.window.add(entry);
    try {
      await deck.player.addAudioSources(sources);
    } on Object {
      deck.window.removeLast();
      rethrow;
    }
  }

  void _playDeck(_Deck deck) => unawaited(
    deck.player.play().catchError((Object error) {
      if (error is PlayerException) _onPlayerError(deck, error);
    }),
  );

  @override
  Future<void> play() {
    _playWanted = true;
    return _run(() async {
      if (_loading && _active.player.processingState == ProcessingState.completed) return;
      _endedSent = false;
      _playDeck(_active);
      if (_fading) _playDeck(_idle);
      _startTicker();
    });
  }

  @override
  Future<void> pause() async {
    _playWanted = false;
    // A native open on the spare deck can outlast the pause button.
    if (_openingStandby) await _active.player.pause();
    await _run(() async {
      _fade?.clock.stop();
      await _active.player.pause();
      if (_fading) {
        await _idle.player.pause();
        // A pending manual switch is waiting to reuse the spare deck.
        if (_loading) await _finishFade();
      }
      _emit();
    });
  }

  @override
  Future<void> seek(Duration position) => _run(() => _seekOutput(position));

  Future<void> _seekOutput(Duration position) async {
    if (_fading) await _finishFade();
    _endedSent = false;
    final entry = _active.current;
    if (entry == null) return;
    if (!_gapless) {
      _nextRevision++;
      _nextUnresolved = false;
      await _discardStaged();
    }
    final (clip, inClip) = entry.plan.locate(position < Duration.zero ? Duration.zero : position);
    await _active.player.seek(inClip, index: clip);
    _emit();
  }

  @override
  Future<void> stop() {
    _request++;
    _cancelLoad?.complete();
    _cancelLoad = null;
    _nextRevision++;
    _loading = false;
    _playWanted = false;
    return _run(() async {
      _cancelFade();
      for (final d in _decks) {
        await d.player.stop();
      }
      _idle.window.clear();
      _ticker?.cancel();
      _ticker = null;
      _emit();
    });
  }

  @override
  Future<void> setVolume(double volume, {int? trackId}) {
    final level = volume.clamp(0.0, 1.0);
    final request = ++_volumeRequest;
    final wasMuted = _muted;
    _muted = level == 0;
    if (!_muted && trackId != null) _volumeOverride = (trackId, level);
    return _run(() async {
      if (request != _volumeRequest) return;
      if (!_muted && (trackId == null || currentTrack?.id == trackId)) {
        _volumeOverride = null;
        _volume = _active.target = level;
        if (!_fading || wasMuted) _active.level = level;
      }
      await _applyVolumes();
    });
  }

  @override
  Future<void> setSleepGain(double gain) => _run(() async {
    _sleepGain = gain.clamp(0.0, 1.0);
    await _applyVolumes();
  });

  @override
  Future<void> setCrossfade(Duration duration, {bool? smooth}) => _run(() async {
    final enabled = smooth ?? duration > Duration.zero;
    final length = enabled && duration > Duration.zero ? duration : Duration.zero;
    if (_smooth == enabled && _crossfade == length) return;
    final wasGapless = _gapless;
    _smooth = enabled;
    _crossfade = length;
    if (wasGapless == _gapless) return;
    _nextRevision++;
    _nextUnresolved = false;
    if (_gapless) await _discardStaged();
    if (!_fading) await _syncGapless();
  });

  @override
  Future<void> setRepeatOne(bool enabled) => _run(() async {
    if (_repeatOne == enabled) return;
    _repeatOne = enabled;
    _nextRevision++;
    _nextUnresolved = false;
    if (enabled) await _discardStaged();
    final cur = _active.current;
    if (cur == null) return;
    await _active.player.setLoopMode(_loopModeFor(cur));
    if (_gapless && !_fading) await _syncGapless();
  });

  @override
  Future<void> setSpeed(double speed) => _run(() async {
    _speed = speed.clamp(0.25, 4.0);
    await _applyClipParams();
  });

  @override
  Future<void> setPitchSemitones(double semitones) => _run(() async {
    _pitch = semitones.clamp(-12.0, 12.0);
    await _applyClipParams();
  });

  @override
  Future<void> reapplyEffects() => _run(() async {
    _effects.setActivePlayer(_active.player);
    for (final deck in _decks) {
      deck.appliedPitch = null;
      deck.extraDb = -999;
    }
    await _applyClipParams();
  });

  @override
  Future<void> setPreampDb(double db) => _run(() async {
    _preampDb = db;
    await _applyVolumes();
  });

  @override
  Future<void> setAbLoop(Duration? a, Duration? b) => _run(() async {
    if (a != null && b != null && b > a + const Duration(milliseconds: 200)) {
      _loopA = a;
      _loopB = b;
      if (_state.position >= b || _state.position < a) await _seekOutput(a);
    } else {
      _loopA = _loopB = null;
    }
  });

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _playWanted = false;
    _request++;
    _cancelLoad?.complete();
    _cancelLoad = null;
    _ticker?.cancel();
    for (final s in _subs) {
      await s.cancel();
    }
    await _serial;
    await _effectsReady.catchError((Object _) {});
    _cancelFade();
    _ownsEffects ? await _effects.dispose() : await _effects.detach([for (final d in _decks) d.player]);
    for (final d in _decks) {
      await d.player.dispose();
    }
    await _volumeCtrl.close();
    await _stateCtrl.close();
    await _eventCtrl.close();
  }

  // -------------------------------------------------------------- internals

  void _onIndex(_Deck deck, int? index) {
    if (index == null || _disposed) return;
    _schedule(() async {
      if (deck.current == null) return;
      final (entry, _) = deck.locate(deck.player.currentIndex ?? 0);
      if (identical(deck, _active) && entry > 0 && !_loading) {
        final old = deck.window.removeAt(0);
        _targetFor(deck, deck.window.first.track);
        await deck.player.removeAudioSourceRange(0, old.clipCount);
        _setNextTrack(null);
        _loopA = _loopB = null;
        _endedSent = false;
        // Update the level as soon as the native playlist reports the boundary.
        await _applyClipParams();
        await deck.player.setLoopMode(_loopModeFor(deck.window.first));
        _publishTarget();
        _eventCtrl.add(EngineEvent.advancedToNext);
        _emit();
      } else if (entry == 0) {
        await _applyClipParams();
      }
    });
  }

  void _onPlayerState(_Deck deck, PlayerState s) {
    if (_disposed || !identical(deck, _active)) return;
    if (s.processingState == ProcessingState.completed) _schedule(_checkCompleted);
    if (s.playing) _startTicker();
    _emit();
  }

  Future<void> _checkCompleted() async {
    if (_loading || _endedSent || _active.player.processingState != ProcessingState.completed) return;
    if (_fading) await _finishFade();
    if (!_repeatOne && _playWanted && _next != null && !_nextUnresolved) {
      if (_gaplessPreparing != _nextRevision) await _tryAutomatic();
      return;
    }
    _endedSent = true;
    if (_nextUnresolved && _next != null && !_repeatOne) {
      _nextUnresolved = false;
      _eventCtrl.add(EngineEvent.failed);
    } else {
      _eventCtrl.add(EngineEvent.ended);
    }
  }

  /// The playing song broke (file gone, stream cut, can't be decoded): the
  /// player stops by itself, so say "failed" and the controller moves on
  /// instead of sitting there silent. Checked after any running load, which
  /// reports its own failure.
  void _onPlayerError(_Deck deck, PlayerException e) {
    final gen = _loadGen;
    _schedule(() async {
      if (_loading || !identical(deck, _active) || deck.current == null || _failedGen == gen || gen != _loadGen) return;
      if (deck.player.processingState != ProcessingState.idle) return;
      _lastError = e;
      _failedGen = gen;
      deck.window.clear();
      _eventCtrl.add(EngineEvent.failed);
    });
  }

  Future<void> _applyDeckParams(_Deck deck, {int? clipIndex}) async {
    final entry = deck.current;
    if (entry == null) return;
    final clip = entry.plan.clips[(clipIndex ?? deck.clipIndex).clamp(0, entry.clipCount - 1)];
    final speed = (_speed * clip.speed).clamp(0.25, 4.0);
    if ((deck.player.speed - speed).abs() > 0.001) await deck.player.setSpeed(speed);
    final pitch = _pitch + clip.pitchSemitones;
    if (deck.appliedPitch != pitch) {
      await _effects.setPitchRatio(semitonesToRatio(pitch), player: deck.player);
      deck.appliedPitch = pitch;
    }
  }

  /// Applies speed, pitch and gain of the clip each deck is playing now.
  Future<void> _applyClipParams() async {
    for (final deck in _decks) {
      await _applyDeckParams(deck);
    }
    await _applyVolumes();
  }

  /// Track level, edit/normalization gains and the sleep envelope feed the
  /// mixer. Only an individual player's excess uses its native session gain.
  Future<void> _applyVolumes() async {
    final incoming = _active;
    final outgoing = _idle;
    final inLevel = _linear(incoming);
    final outLevel = _fading ? _linear(outgoing) : 0.0;
    final progress = _fade?.progress ?? 1;
    final a = outLevel * math.cos(progress * math.pi / 2);
    final b = inLevel * math.sin(progress * math.pi / 2);
    // Equal power below full scale. Cap the worst-case sum at full scale
    // (or the louder solo level when gain is intentional).
    final peak = math.max(1.0, math.max(outLevel, inLevel));
    final headroom = a + b > peak ? peak / (a + b) : 1.0;
    await _writeVolume(outgoing, a * headroom * _sleepGain);
    await _writeVolume(incoming, b * headroom * _sleepGain);
  }

  double _linear(_Deck deck) {
    final entry = deck.current;
    if (_muted || entry == null) return 0;
    final clip = deck.clipIndex.clamp(0, entry.clipCount - 1);
    final gainDb = _preampDb + entry.plan.trackGainDb + entry.plan.clips[clip].gainDb;
    final planFade = entry.plan.fadeFactor(entry.plan.toOutput(clip, deck.player.position), _totalOf(entry, deck));
    return deck.level * planFade * dbToLinear(gainDb);
  }

  Future<void> _writeVolume(_Deck deck, double linear) async {
    final max = _effects.maxLinearVolume;
    final extra = linear > max ? 20 * math.log(linear / max) / math.ln10 : 0.0;
    final next = math.min(linear, max);
    if (extra < deck.extraDb) await _writeExtraGain(deck, extra);
    if ((deck.player.volume - next).abs() > 0.0005 || (next == 0 && deck.player.volume != 0)) {
      await deck.player.setVolume(next);
    }
    if (extra > deck.extraDb) await _writeExtraGain(deck, extra);
  }

  Future<void> _writeExtraGain(_Deck deck, double extra) async {
    if ((extra - deck.extraDb).abs() < 0.05 && extra != 0) return;
    await _effects.setExtraGainDb(extra, player: deck.player);
    deck.extraDb = extra;
  }

  Duration? _totalOf(_Entry e, _Deck d) {
    if (!e.plan.isEdited) return d.player.duration ?? e.track.duration;
    return e.plan.outputDuration(sourceDuration: e.track.durationMs > 0 ? e.track.duration : null);
  }

  void _startTicker() {
    if (_disposed) return;
    final interval = Duration(milliseconds: _fading ? 24 : 50);
    if (_ticker != null && _tickInterval == interval) return;
    _ticker?.cancel();
    _tickInterval = interval;
    _ticker = Timer.periodic(interval, (_) {
      if (_tickQueued) return;
      _tickQueued = true;
      _schedule(() async {
        try {
          await _tick();
        } finally {
          _tickQueued = false;
        }
      });
    });
  }

  Future<void> _tick() async {
    final p = _active.player;
    final e = _active.current;
    if (!p.playing || !_playWanted || (p.processingState == ProcessingState.completed && _endedSent)) {
      _fade?.clock.stop();
      _ticker?.cancel();
      _ticker = null;
      _emit();
      return;
    }

    if (!_loading && p.processingState == ProcessingState.completed) {
      await _checkCompleted();
      return;
    }
    _tickCount++;
    final fade = _fade;
    if (fade != null) {
      if (p.processingState != ProcessingState.ready && !_loading) {
        fade.clock.stop();
      } else {
        fade.clock.start();
      }
    }
    if (_loopA != null && _loopB != null && _positionOf(_active) >= _loopB!) await _seekOutput(_loopA!);
    final deck = _active;
    final settling = deck.level != deck.target;
    if (settling) {
      final difference = deck.target - deck.level;
      deck.level = difference.abs() < .005 ? deck.target : deck.level + difference * .45;
    }
    if (fade != null && fade.progress >= 1) {
      await _finishFade();
    } else if (_fading ||
        settling ||
        (e != null && (e.plan.fadeIn > Duration.zero || e.plan.fadeOut > Duration.zero))) {
      await _applyVolumes();
    }
    if (_tickCount % (_fading ? 10 : 5) == 0) {
      _emit();
      _checkRepeatWrap(e, p.playing);
    }
    if (!_gapless && !_fading && !_repeatOne && !_loading && _loopA == null && !_nextUnresolved) {
      await _tryAutomatic();
    }
  }

  Duration _positionOf(_Deck deck) {
    final entry = deck.current;
    if (entry == null || !entry.plan.isEdited) return deck.player.position;
    return entry.plan.toOutput(deck.clipIndex, deck.player.position);
  }

  /// Repeat-one is looped by the player itself: it never reports "completed",
  /// so a jump from the song's end back to its start is the only sign that one
  /// play ended. The sleep timer's "end of song" and the stats need that sign.
  void _checkRepeatWrap(_Entry? e, bool playing) {
    final pos = _state.position;
    final total = e == null ? null : _totalOf(e, _active);
    if (_repeatOne &&
        playing &&
        total != null &&
        pos < const Duration(seconds: 2) &&
        _lastWrapPosition > const Duration(seconds: 10) &&
        _lastWrapPosition >= total - const Duration(seconds: 4)) {
      _eventCtrl.add(EngineEvent.ended);
    }
    _lastWrapPosition = pos;
  }

  Future<void> _tryAutomatic() async {
    final next = _next;
    final current = _active.current;
    if (_loading || !_playWanted || next == null || current == null) return;
    final completed = _active.player.processingState == ProcessingState.completed;
    final total = _totalOf(current, _active);
    final overlap = total == null || total <= Duration.zero ? Duration.zero : _shorter(_crossfade, total ~/ 2);
    final remaining = total == null ? null : (total - _positionOf(_active)) * (1 / _speed);
    if (_idle.current?.track.id == next.id) {
      if (completed) {
        await _startCrossfade(Duration.zero, automatic: true);
      } else if (remaining != null && remaining <= overlap && _canOverlap) {
        await _startCrossfade(_shorter(overlap, remaining), automatic: true);
      }
      return;
    }

    final revision = _nextRevision;
    final lead = next.sourceId == 'local' ? const Duration(milliseconds: 650) : const Duration(seconds: 2);
    if (_preparingRevision == revision || (!completed && (remaining == null || remaining > overlap + lead))) return;
    _preparingRevision = revision;
    unawaited(_prepareAutomatic(next, revision));
  }

  Future<void> _prepareAutomatic(Track track, int revision) async {
    try {
      final media = await _prepare(track);
      await _run(() async {
        if (revision != _nextRevision || _loading || _repeatOne || _fading) return;
        if (_gapless && _active.player.processingState != ProcessingState.completed) return;
        await _stage(media);
        if (revision == _nextRevision && !_loading && _loopA == null) {
          await _tryAutomatic();
        }
      });
    } on Object {
      await _run(() async {
        if (revision != _nextRevision || _loading) return;
        await _discardStaged();
        _nextUnresolved = true;
        await _checkCompleted();
      });
    } finally {
      if (_preparingRevision == revision) _preparingRevision = null;
    }
  }

  Future<void> _startCrossfade(Duration length, {required bool automatic}) async {
    final request = _request;
    final incoming = _idle;
    final outgoing = _active;
    final entry = incoming.current!;
    final total = _totalOf(entry, incoming);
    if (total != null && total > Duration.zero) length = _shorter(length, total * (.5 / _speed));
    if (!_canOverlap || !_playWanted) length = Duration.zero;
    _targetFor(incoming, entry.track);

    if (length <= Duration.zero) {
      await outgoing.player.stop();
      outgoing.window.clear();
    } else {
      // The incoming deck was prepared at zero. Keep the outgoing deck's
      // current level intact at the moment the active role changes.
      _fade = _Fade(length);
    }
    _activeIdx = 1 - _activeIdx;
    _endedSent = false;
    _lastWrapPosition = Duration.zero;
    _loopA = _loopB = null;
    ++_loadGen;
    if (automatic) _setNextTrack(null);

    await _applyClipParams();
    if (request != _request || _disposed) return;
    _publishTarget();
    if (_playWanted) _playDeck(incoming);
    if (incoming.player.playing && incoming.player.processingState == ProcessingState.ready) _fade?.clock.start();
    if (automatic) _eventCtrl.add(EngineEvent.advancedToNext);
    _startTicker();
    _emit();
  }

  static Duration _shorter(Duration a, Duration b) => a < b ? a : b;

  Future<void> _finishFade() async {
    final fade = _fade;
    if (fade == null) return;
    final outgoing = _idle;
    _fade = null;
    try {
      await _applyVolumes();
    } finally {
      try {
        await outgoing.player.stop();
      } finally {
        outgoing.window.clear();
        fade.done.complete();
      }
    }
    if (_playWanted) _startTicker();
    if (_gapless && !_loading) await _syncGapless();
  }

  void _cancelFade() {
    final fade = _fade;
    _fade = null;
    fade?.done.complete();
  }

  void _emit() {
    if (_disposed) return;
    final d = _active;
    final p = d.player;
    final e = d.current;
    var position = p.position;
    var buffered = p.bufferedPosition;
    var duration = p.duration;
    if (e != null && e.plan.isEdited) {
      final idx = d.clipIndex.clamp(0, e.clipCount - 1);
      position = e.plan.toOutput(idx, position);
      buffered = e.plan.toOutput(idx, buffered);
      duration = _totalOf(e, d);
    }
    final next = EngineState(
      playing: p.playing,
      trackId: e?.track.id,
      status: switch (p.processingState) {
        ProcessingState.idle => EngineStatus.idle,
        ProcessingState.loading => EngineStatus.loading,
        ProcessingState.buffering => EngineStatus.buffering,
        ProcessingState.ready => EngineStatus.ready,
        ProcessingState.completed => EngineStatus.completed,
      },
      position: position,
      bufferedPosition: buffered,
      duration: duration,
    );
    // Identical snapshots (e.g. while paused) would only cause rebuilds.
    if (_same(next, _state)) return;
    _state = next;
    if (!_stateCtrl.isClosed) _stateCtrl.add(_state);
  }

  static bool _same(EngineState a, EngineState b) =>
      a.playing == b.playing &&
      a.trackId == b.trackId &&
      a.status == b.status &&
      a.duration == b.duration &&
      a.position == b.position &&
      (a.bufferedPosition - b.bufferedPosition).abs() < const Duration(milliseconds: 500);
}
