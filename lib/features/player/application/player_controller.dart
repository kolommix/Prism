import 'dart:async';
import 'dart:math';

import '../../library/domain/track.dart';
import '../domain/playback_queue.dart';
import '../engine/playback_engine.dart';
import 'playback_state_store.dart';
import 'song_volumes.dart';

/// Live playback adjustments (not part of the queue).
class PlaybackTuning {
  const PlaybackTuning({this.speed = 1.0, this.pitchSemitones = 0.0, this.loopA, this.loopB});

  final double speed;
  final double pitchSemitones;

  /// A-B loop points (output time of the current track). A set without B
  /// means "A marked, waiting for B".
  final Duration? loopA;
  final Duration? loopB;

  bool get looping => loopA != null && loopB != null;

  PlaybackTuning copyWith({double? speed, double? pitchSemitones, Duration? loopA, Duration? loopB}) =>
      PlaybackTuning(
        speed: speed ?? this.speed,
        pitchSemitones: pitchSemitones ?? this.pitchSemitones,
        loopA: loopA ?? this.loopA,
        loopB: loopB ?? this.loopB,
      );
}

/// Where a listen-together guest's play, pause, skip, seek and "play next"
/// go instead of this player: to the host, so everyone's music changes. Each
/// returns true when it took the action (the local player then does nothing).
abstract interface class PlayerRemote {
  bool play();
  bool pause();
  bool seek(Duration position);
  bool skipNext();
  bool skipPrevious();
  bool jumpTo(int index);
  bool playTracks(List<Track> tracks, int startIndex);
  bool playNext(List<Track> tracks);
  bool addToQueue(List<Track> tracks);
}

/// The player itself, never routed to [PlayerController.remote]: listen
/// together follows the host with it.
class LocalPlayer {
  LocalPlayer._(this._p);
  final PlayerController _p;

  Future<void> play() => _p._play();
  Future<void> pause() => _p._pause();
  Future<void> seek(Duration position) => _p._engine.seek(position);
  Future<void> playTracks(
    List<Track> tracks, {
    int startIndex = 0,
    bool? shuffle,
    Duration position = Duration.zero,
    bool play = true,
  }) => _p._playTracks(tracks, startIndex: startIndex, shuffle: shuffle, position: position, play: play);

  /// A new queue around the song that plays, without restarting it.
  Future<void> setQueue(List<Track> tracks, int index) => _p._replaceQueue(tracks, index);
}

/// The brain of playback: owns the [PlaybackQueue] and keeps the
/// [PlaybackEngine] fed with "current + next".
///
/// Platform integrations (Android notification via audio_service, Windows
/// media keys / tray) and the UI all talk to this one object, so behaviour is
/// identical everywhere.
class PlayerController {
  PlayerController({
    required this._engine,
    this._store,
    Random? random,
    SongVolumes? songVolumes,
    bool volumePerSong = false,
  }) : _random = random ?? Random(),
       // ignore: prefer_initializing_formals
       _songVolumes = songVolumes {
    setVolumePerSong(volumePerSong);
    _volumeSub = _engine.volumeChanges.listen(_updateVolume);
    _eventSub = _engine.events.listen(_onEngineEvent);
    _stateSub = _engine.stateStream.listen(_onEngineState);
  }

  final PlaybackEngine _engine;
  final PlaybackStateStore? _store;

  /// Set while this player is a listen-together guest (see [PlayerRemote]).
  PlayerRemote? _remote;
  PlayerRemote? get remote => _remote;
  set remote(PlayerRemote? value) {
    if (identical(_remote, value)) return;
    _remote = value;
    unawaited(_engine.setRepeatOne(value == null && _queue.repeatMode == QueueRepeatMode.one));
    unawaited(_syncNext());
  }

  /// This player without the [remote] detour.
  late final LocalPlayer local = LocalPlayer._(this);
  final Random _random;
  late final StreamSubscription<EngineEvent> _eventSub;
  late final StreamSubscription<EngineState> _stateSub;
  late final StreamSubscription<double> _volumeSub;

  final _queueCtrl = StreamController<PlaybackQueue>.broadcast();
  PlaybackQueue _queue = PlaybackQueue.empty;

  /// Index of the track we told the engine is "next" (see [_syncNext]).
  int? _engineNextIndex;
  DateTime _lastSave = DateTime.fromMillisecondsSinceEpoch(0);
  int _consecutiveFailures = 0;
  bool _playRequested = false;
  int _sessionUpdatedMs = 0;
  int get sessionUpdatedMs => _sessionUpdatedMs;
  void _markActivity() => _sessionUpdatedMs = DateTime.now().millisecondsSinceEpoch;

  final _tuningCtrl = StreamController<PlaybackTuning>.broadcast();
  PlaybackTuning _tuning = const PlaybackTuning();

  PlaybackQueue get queue => _queue;
  Stream<PlaybackQueue> get queueStream => _queueCtrl.stream;
  EngineState get state => _engine.state;
  Stream<EngineState> get stateStream => _engine.stateStream;
  Stream<EngineEvent> get events => _engine.events;

  /// Why the last track failed to open (for a short message in the UI).
  Object? get lastError => _engine.lastError;
  Track? get current => _queue.current;
  Track? get audibleTrack => _engine.currentTrack ?? current;
  PlaybackTuning get tuning => _tuning;
  Stream<PlaybackTuning> get tuningStream => _tuningCtrl.stream;

  // ---------------------------------------------------- speed / pitch / A-B

  Future<void> setSpeed(double speed) async {
    _setTuning(_tuning.copyWith(speed: speed.clamp(0.25, 4.0)));
    await _engine.setSpeed(_tuning.speed);
  }

  Future<void> setPitchSemitones(double semitones) async {
    _setTuning(_tuning.copyWith(pitchSemitones: semitones.clamp(-12.0, 12.0)));
    await _engine.setPitchSemitones(_tuning.pitchSemitones);
  }

  /// Sets loop point A (first tap), then B (second tap), then clears.
  Future<void> cycleAbLoop() async {
    final pos = _engine.state.position;
    if (_tuning.loopA == null) {
      _setTuning(PlaybackTuning(speed: _tuning.speed, pitchSemitones: _tuning.pitchSemitones, loopA: pos));
    } else if (_tuning.loopB == null && pos > _tuning.loopA! + const Duration(milliseconds: 200)) {
      _setTuning(_tuning.copyWith(loopB: pos));
      await _engine.setAbLoop(_tuning.loopA, pos);
    } else {
      await clearAbLoop();
    }
  }

  Future<void> setAbLoop(Duration a, Duration b) async {
    _setTuning(_tuning.copyWith(loopA: a, loopB: b));
    await _engine.setAbLoop(a, b);
  }

  Future<void> clearAbLoop() async {
    _setTuning(PlaybackTuning(speed: _tuning.speed, pitchSemitones: _tuning.pitchSemitones));
    await _engine.setAbLoop(null, null);
  }

  /// EQ preamp (applied through the engine's gain path on every platform).
  Future<void> setPreampDb(double db) => _engine.setPreampDb(db);

  /// The current track's plan changed (live edit preset applied/removed or
  /// loudness analysed): reload it at the same position.
  Future<void> reloadCurrent() => _engine.reloadCurrent();

  /// Restores this player's pitch/gain on the shared effects backend.
  Future<void> reapplyEffects() => _engine.reapplyEffects();

  void _setTuning(PlaybackTuning t) {
    _tuning = t;
    if (!_tuningCtrl.isClosed) _tuningCtrl.add(t);
  }

  // ------------------------------------------------------------- queue ops

  /// Replaces the queue and starts playing [tracks] from [startIndex].
  Future<void> playTracks(List<Track> tracks, {int? startIndex, bool? shuffle}) async {
    // A row tap supplies an index (including zero). The collection's Shuffle
    // button leaves the starting song up to us.
    final start = startIndex ?? (shuffle == true ? _randomStart(tracks) : 0);
    if (remote != null && shuffle == true && startIndex == null) {
      final order = const PlaybackQueue(shuffled: true).load(tracks, startIndex: start, random: _random);
      if (remote!.playTracks(order.tracks, 0)) return;
    } else if (remote?.playTracks(tracks, start) ?? false) {
      return;
    }
    await _playTracks(tracks, startIndex: start, shuffle: shuffle, transition: true);
  }

  int _randomStart(List<Track> songs) {
    if (songs.length < 2) return 0;
    final pick = _random.nextInt(songs.length);
    final previous = current?.id;
    if (songs[pick].id != previous) return pick;
    // Also handle playlists with several entries pointing to the same song.
    final alternatives = [for (var i = 0; i < songs.length; i++) if (songs[i].id != previous) i];
    return alternatives.isEmpty ? pick : alternatives[_random.nextInt(alternatives.length)];
  }

  Future<void> _playTracks(
    List<Track> tracks, {
    int startIndex = 0,
    bool? shuffle,
    Duration position = Duration.zero,
    bool play = true,
    bool transition = false,
  }) async {
    var q = _queue;
    if (shuffle != null) q = q.copyWith(shuffled: shuffle);
    _setQueue(q.load(tracks, startIndex: startIndex, random: _random));
    // A new queue is a new try: songs that failed before must not eat the
    // skip budget (three dead streams used to stop every later album).
    _consecutiveFailures = 0;
    await _loadCurrent(play: play, position: position, transition: transition);
  }

  Future<void> _replaceQueue(List<Track> tracks, int index) async {
    _setQueue(_queue.copyWith(shuffled: false).load(tracks, startIndex: index, random: _random));
    await _syncNext();
  }

  Future<void> playNext(List<Track> tracks) async {
    if (remote?.playNext(tracks) ?? false) return;
    final wasEmpty = _queue.isEmpty;
    _setQueue(_queue.addAllNext(tracks));
    wasEmpty ? await _loadCurrent(play: true) : await _syncNext();
  }

  Future<void> addToQueue(List<Track> tracks) async {
    if (remote?.addToQueue(tracks) ?? false) return;
    final wasEmpty = _queue.isEmpty;
    _setQueue(_queue.addToEnd(tracks));
    wasEmpty ? await _loadCurrent(play: true) : await _syncNext();
  }

  Future<void> removeAt(int index) async {
    final removingCurrent = index == _queue.index;
    _setQueue(_queue.removeAt(index));
    if (_queue.isEmpty) {
      await _engine.stop();
    } else if (removingCurrent) {
      await _loadCurrent(play: _engine.state.playing, transition: true);
    } else {
      await _syncNext();
    }
  }

  /// [from]/[to] are final indices (see [PlaybackQueue.reorderableToTarget]).
  Future<void> move(int from, int to) async {
    _setQueue(_queue.move(from, to));
    await _syncNext();
  }

  /// Moves several items together (multi-select drag, move to top/bottom).
  Future<void> moveMany(Iterable<int> indices, int start) async {
    _setQueue(_queue.moveMany(indices, start));
    await _syncNext();
  }

  /// Removes several items, highest first so the others keep their index.
  Future<void> removeMany(Iterable<int> indices) async {
    for (final i in indices.toSet().toList()..sort((a, b) => b - a)) {
      await removeAt(i);
    }
  }

  Future<void> jumpTo(int index) async {
    if (remote?.jumpTo(index) ?? false) return;
    if (index == _queue.index) return seek(Duration.zero);
    _consecutiveFailures = 0;
    _setQueue(_queue.jumpTo(index));
    await _loadCurrent(play: true, transition: true);
  }

  Future<void> skipNext() async {
    if (remote?.skipNext() ?? false) return;
    await _skipNext();
  }

  Future<void> _skipNext({bool transition = true}) async {
    final before = _queue.index;
    if (_wrapShuffle) {
      _beginNextShuffle(_engineNextIndex ?? _randomStart(_queue.tracks));
      await _loadCurrent(play: true, transition: transition);
      return;
    }
    _setQueue(_queue.skipNext());
    if (_queue.index != before) await _loadCurrent(play: true, transition: transition);
  }

  /// Restarts the track if more than 3 s played, otherwise goes back.
  Future<void> skipPrevious() async {
    if (remote?.skipPrevious() ?? false) return;
    final state = _engine.state;
    final position = state.trackId == null || state.trackId == current?.id ? state.position : Duration.zero;
    if (position > const Duration(seconds: 3) || _queue.previousIndex == null) {
      return seek(Duration.zero);
    }
    _setQueue(_queue.skipPrevious());
    await _loadCurrent(play: true, transition: true);
  }

  Future<void> setShuffle(bool enabled) async {
    _setQueue(_queue.setShuffle(enabled, random: _random));
    await _syncNext();
  }

  Future<void> toggleShuffle() => setShuffle(!_queue.shuffled);

  Future<void> setRepeat(QueueRepeatMode mode) async {
    _setQueue(_queue.setRepeat(mode));
    await _engine.setRepeatOne(remote == null && mode == QueueRepeatMode.one);
    await _syncNext();
  }

  Future<void> cycleRepeat() => setRepeat(_queue.cycleRepeat().repeatMode);

  // ------------------------------------------------------------ transport

  Future<void> play() async {
    if (remote?.play() ?? false) return;
    await _play();
  }

  // Allows a temporary preview to yield to later playback commands, including
  // a second pause from media keys while the player is already paused.
  int _transportRevision = 0;
  int get transportRevision => _transportRevision;

  Future<void> _play() async {
    _transportRevision++;
    if (_queue.isEmpty) return;
    _playRequested = true;
    _markActivity();
    if (_engine.state.status == EngineStatus.idle) {
      await _loadCurrent(play: true, position: _engine.state.position);
      return;
    }
    if (_engine.state.status == EngineStatus.completed) await _engine.seek(Duration.zero);
    await _engine.play();
  }

  Future<void> pause() async {
    if (remote?.pause() ?? false) return;
    await _pause();
  }

  Future<void> _pause() async {
    _transportRevision++;
    if (_playRequested) _markActivity();
    _playRequested = false;
    await _engine.pause();
    await _save(force: true);
  }

  Future<void> togglePlay() => _engine.state.playing ? pause() : play();

  Future<void> seek(Duration position) async {
    _transportRevision++;
    if (remote?.seek(position) ?? false) return;
    _markActivity();
    await _engine.seek(position);
    if (!state.playing) await _save(force: true);
  }

  Future<void> stop() async {
    _transportRevision++;
    _playRequested = false;
    await _save(force: true);
    await _engine.stop();
  }

  /// Writes the queue and position now (quitting: the next start resumes here).
  Future<void> saveSession() async {
    await Future.wait([_save(force: true), if (_songVolumes != null) _songVolumes.flush()]);
  }

  Future<void> setCrossfade(Duration d, {bool? smooth}) => _engine.setCrossfade(d, smooth: smooth);
  /// The user's volume 0..1 (saved, restored at start).
  double get volume => _volume;
  double _volume = 1;
  double _beforeMute = 1;
  final _volumeCtrl = StreamController<double>.broadcast(sync: true);
  Stream<double> get volumeStream => _volumeCtrl.stream;
  final SongVolumes? _songVolumes;
  SongVolumes? get songVolumes => _songVolumes;
  bool _volumePerSong = false;
  Timer? _volumeSave;

  void setVolumePerSong(bool enabled) {
    _volumePerSong = enabled;
    _engine.setTrackVolumeResolver(enabled ? (track) => _songVolumes?.of(track.id) : null);
  }

  void _updateVolume(double value) {
    if (_volume == value) return;
    _volume = value;
    if (value > 0) _beforeMute = value;
    if (!_volumeCtrl.isClosed) _volumeCtrl.add(value);
  }

  Future<void> setVolume(double v) {
    final level = v.clamp(0.0, 1.0);
    _updateVolume(level);
    if (current case final track? when _volumePerSong) _songVolumes?.remember(track.id, level);
    _volumeSave?.cancel();
    _volumeSave = Timer(const Duration(milliseconds: 400), () => unawaited(_save(force: true)));
    return _engine.setVolume(level, trackId: current?.id);
  }

  Future<void> toggleMute() => setVolume(
    _volume > 0 ? 0 : (_volumePerSong ? _songVolumes?.of(current?.id ?? -1) : null) ?? _beforeMute,
  );

  /// Sleep timer fade 0..1 on top of the user's volume (never saved).
  Future<void> setFade(double f) => _engine.setSleepGain(f);

  // ---------------------------------------------------------- persistence

  /// Restores the last session (queue + position) without auto-playing.
  Future<void> restore(Future<List<Track>> Function(List<int> ids) loadTracks) async {
    final saved = await _store?.load();
    if (saved == null) return;
    _updateVolume(saved.volume);
    await _engine.setVolume(_volume);
    if (saved.trackIds.isEmpty) return;
    await _restoreQueue(saved, loadTracks, startup: true);
  }

  bool get _canReceiveQueue => remote == null && !state.playing &&
      state.status != EngineStatus.loading && state.status != EngineStatus.buffering;

  /// Follow a paired device only when idle. Never copy master volume or
  /// autoplay, and give any local command during the database read priority.
  Future<void> syncSession(SavedPlayback? saved, Future<List<Track>> Function(List<int> ids) loadTracks) async {
    if (!_canReceiveQueue) return;
    if (saved == null) {
      if (_queue.isEmpty) return;
      _playRequested = false;
      _engineNextIndex = null;
      _dropLoopPoints();
      _setQueue(PlaybackQueue.empty);
      await Future.wait([_engine.stop(), _engine.setRepeatOne(false)]);
      return;
    }
    await _restoreQueue(saved, loadTracks, startup: false);
  }

  Future<void> _restoreQueue(
    SavedPlayback saved,
    Future<List<Track>> Function(List<int> ids) loadTracks, {
    required bool startup,
  }) async {
    final revision = _transportRevision;
    final previous = _queue;
    final rows = await loadTracks(saved.trackIds);
    if (rows.isEmpty || (!startup && (!_canReceiveQueue || revision != _transportRevision || previous != _queue))) return;
    final byId = {for (final t in rows) t.id: t};
    final order = remapPlayback(saved.trackIds, saved.index, saved.position, (id) => byId[id]);
    if (order.ids.isEmpty) return;
    final original = [for (final id in saved.originalIds) if (byId[id] != null) byId[id]!];
    var restored = PlaybackQueue(
      tracks: List.unmodifiable(order.ids),
      originalOrder: List.unmodifiable(original.length == order.ids.length ? original : order.ids),
      index: order.index,
      repeatMode: saved.repeatMode,
      shuffled: saved.shuffled,
    );
    // A new start gets a new shuffle behind the saved song (it stays where it was).
    if (startup && saved.shuffled && restored.length > 2) {
      restored = restored.setShuffle(false).setShuffle(true, random: _random);
    }
    _sessionUpdatedMs = saved.updatedMs;
    _consecutiveFailures = 0;
    _playRequested = false;
    _setQueue(restored, activity: false);
    await _engine.setRepeatOne(saved.repeatMode == QueueRepeatMode.one);
    if (revision == _transportRevision && _queue == restored) await _loadCurrent(play: false, position: order.position);
  }

  Future<void> _save({bool force = false, Duration? position}) async {
    final store = _store;
    if (store == null) return;
    final now = DateTime.now();
    // The wall clock can go backwards (DST, NTP): a negative difference used
    // to stop the periodic save for the length of the jump.
    if (!force && now.difference(_lastSave).abs() < const Duration(seconds: 5)) return;
    _lastSave = now;
    await store.save(SavedPlayback(
      trackIds: [for (final t in _queue.tracks) t.id],
      originalIds: [for (final t in _queue.originalOrder) t.id],
      index: _queue.index,
      position: position ?? _engine.state.position,
      repeatMode: _queue.repeatMode,
      shuffled: _queue.shuffled,
      volume: _volume,
      updatedMs: _sessionUpdatedMs,
    ));
  }

  // -------------------------------------------------------------- internals

  void _setQueue(PlaybackQueue q, {bool activity = true}) {
    if (activity) _markActivity();
    final before = _queue.current?.id;
    _queue = q;
    final trackChanged = q.current?.id != before;
    if (!_queueCtrl.isClosed) _queueCtrl.add(q);
    // A skip hasn't opened the new song yet: the engine's position still
    // belongs to the old one, so the new one is saved at its start. The real
    // position is written once the load finishes (_loadCurrent).
    unawaited(_save(force: true, position: trackChanged ? Duration.zero : null));
  }

  bool get _wrapShuffle => _queue.shuffled && _queue.repeatMode == QueueRepeatMode.all &&
      _queue.length > 1 && _queue.index == _queue.length - 1;

  void _beginNextShuffle(int index) {
    final next = _queue.jumpTo(index).setShuffle(false).setShuffle(true, random: _random);
    _setQueue(next);
  }

  /// "Next" for the engine. With repeat-one the engine loops by itself, so we
  /// pre-buffer the track a manual "next" would go to.
  int? _computeEngineNext() {
    if (remote != null) return null;
    if (_wrapShuffle) return _randomStart(_queue.tracks);
    return _queue.repeatMode == QueueRepeatMode.one ? _queue.setRepeat(QueueRepeatMode.all).nextIndex : _queue.nextIndex;
  }

  Future<void> _loadCurrent({required bool play, Duration position = Duration.zero, bool transition = false}) async {
    _transportRevision++;
    _playRequested = play;
    final cur = _queue.current;
    if (cur == null) return;
    _dropLoopPoints();
    _engineNextIndex = _computeEngineNext();
    await _engine.load(
      cur,
      next: _engineNextIndex == null ? null : _queue.tracks[_engineNextIndex!],
      position: position,
      play: play,
      transition: transition,
    );
    if (_queue.current?.id != cur.id) return;
    // Write the position this song really started at (the queue change saved
    // 0 before the player had it). Without this, a quick kill right after a
    // skip resumed the next track minutes in.
    _lastSave = DateTime.fromMillisecondsSinceEpoch(0);
    await _save(force: true);
  }

  /// Always re-sends next: even if the index is unchanged, the track at that
  /// index may differ after a reorder or "play next".
  Future<void> _syncNext() async {
    final n = _computeEngineNext();
    _engineNextIndex = n;
    await _engine.setNext(n == null ? null : _queue.tracks[n]);
  }

  Future<void> _onEngineEvent(EngineEvent e) async {
    switch (e) {
      case EngineEvent.advancedToNext:
        if (remote != null) return;
        _consecutiveFailures = 0;
        _dropLoopPoints();
        final active = _engine.currentTrack;
        var n = _engineNextIndex;
        if (active != null && (n == null || n >= _queue.length || _queue.tracks[n].id != active.id)) {
          final actual = _queue.tracks.indexWhere((track) => track.id == active.id);
          n = actual < 0 ? null : actual;
        }
        if (n != null) {
          if (_wrapShuffle) {
            _beginNextShuffle(n);
          } else {
            _setQueue(_queue.jumpTo(n));
          }
        }
        await _syncNext();
      case EngineEvent.ended:
        await _save(force: true);
      case EngineEvent.failed:
        // Skip broken files, but don't loop forever over a fully broken queue.
        // A failed load for a paused session must never start the next song.
        if (!_playRequested) return;
        _consecutiveFailures++;
        if (remote == null && _consecutiveFailures < _queue.length && _queue.skipNext().index != _queue.index) {
          // Its own decision, never sent to a listen-together host.
          await _skipNext(transition: false);
        }
    }
  }

  void _onEngineState(EngineState s) {
    if (s.playing && (s.trackId == null || s.trackId == current?.id)) {
      _markActivity();
      unawaited(_save());
    }
  }

  /// A-B points belong to one track; the engine clears its own on load.
  void _dropLoopPoints() {
    if (_tuning.loopA == null) return;
    _setTuning(PlaybackTuning(speed: _tuning.speed, pitchSemitones: _tuning.pitchSemitones));
  }

  /// A song got new info (cover, artist): everything showing it updates, the
  /// sound doesn't notice.
  void refreshTrackInfo(Track fresh) {
    List<Track> swap(List<Track> list) => [for (final t in list) t.id == fresh.id ? fresh : t];
    _setQueue(_queue.copyWith(tracks: swap(_queue.tracks), originalOrder: swap(_queue.originalOrder)), activity: false);
  }

  Future<void> dispose() async {
    _volumeSave?.cancel();
    await saveSession();
    await _eventSub.cancel();
    await _stateSub.cancel();
    await _volumeSub.cancel();
    await _volumeCtrl.close();
    _songVolumes?.dispose();
    await _queueCtrl.close();
    await _tuningCtrl.close();
    await _engine.dispose();
  }
}
