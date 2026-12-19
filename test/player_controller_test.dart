import 'dart:async';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:prism/features/library/domain/track.dart';
import 'package:prism/features/player/application/playback_state_store.dart';
import 'package:prism/features/player/application/player_controller.dart';
import 'package:prism/features/player/domain/playback_queue.dart';
import 'package:prism/features/player/engine/playback_engine.dart';

import 'helpers.dart';

/// Records what the controller asks the engine to do.
class FakeEngine implements PlaybackEngine {
  final _events = StreamController<EngineEvent>.broadcast(sync: true);
  final _states = StreamController<EngineState>.broadcast(sync: true);
  EngineState _state = const EngineState();

  Track? loaded;
  Track? next;
  bool transitioned = false;
  double? Function(Track)? volumeFor;
  final _volumes = StreamController<double>.broadcast(sync: true);

  @override
  Stream<double> get volumeChanges => _volumes.stream;
  @override
  Track? get currentTrack => null;
  @override
  void setTrackVolumeResolver(double? Function(Track)? resolve) => volumeFor = resolve;
  bool repeatOne = false;
  Duration? loadedAt;

  void emit(EngineEvent e) => _events.add(e);
  void setPosition(Duration d) => _state = _state.copyWith(position: d, status: EngineStatus.ready);

  @override
  Stream<EngineEvent> get events => _events.stream;
  @override
  Object? lastError;
  @override
  Stream<EngineState> get stateStream => _states.stream;
  @override
  EngineState get state => _state;

  @override
  Future<void> load(Track current, {Track? next, Duration position = Duration.zero, bool play = true, bool transition = false}) async {
    transitioned = transition;
    loaded = current;
    final target = volumeFor?.call(current);
    if (target != null && volume > 0) {
      volume = target;
      _volumes.add(volume);
    }
    this.next = next;
    loadedAt = position;
    _state = EngineState(playing: play, status: EngineStatus.ready, position: position);
  }

  @override
  Future<void> setNext(Track? next) async => this.next = next;
  @override
  Future<void> play() async => _state = _state.copyWith(playing: true);
  @override
  Future<void> pause() async => _state = _state.copyWith(playing: false);
  @override
  Future<void> seek(Duration position) async => _state = _state.copyWith(position: position);
  @override
  Future<void> stop() async => _state = const EngineState();
  double volume = 1;
  @override
  Future<void> setVolume(double volume, {int? trackId}) async => this.volume = volume;
  @override
  Future<void> setCrossfade(Duration duration, {bool? smooth}) async {}
  double sleepGain = 1;
  @override
  Future<void> setSleepGain(double gain) async => sleepGain = gain;
  @override
  Future<void> setRepeatOne(bool enabled) async => repeatOne = enabled;
  @override
  Future<void> reloadCurrent() async {}
  @override
  Future<void> reapplyEffects() async {}
  @override
  Future<void> setSpeed(double speed) async => this.speed = speed;
  @override
  Future<void> setPitchSemitones(double semitones) async => pitch = semitones;
  @override
  Future<void> setPreampDb(double db) async {}
  @override
  Future<void> setAbLoop(Duration? a, Duration? b) async => loop = (a, b);
  @override
  Future<void> dispose() async {}

  double speed = 1;
  double pitch = 0;
  (Duration?, Duration?) loop = (null, null);
}

class MemoryStore implements PlaybackStateStore {
  SavedPlayback? saved;
  @override
  Future<SavedPlayback?> load() async => saved;
  @override
  Future<void> save(SavedPlayback state) async => saved = state;
}

void main() {
  late FakeEngine engine;
  late MemoryStore store;
  late PlayerController player;
  final songs = [for (var i = 1; i <= 4; i++) t(i)];

  setUp(() {
    engine = FakeEngine();
    store = MemoryStore();
    player = PlayerController(engine: engine, store: store);
  });

  test('playTracks loads current and pre-buffers next', () async {
    await player.playTracks(songs, startIndex: 1);
    expect(engine.loaded!.id, 2);
    expect(engine.next!.id, 3);
  });

  test('collection shuffle varies the start, avoids the last song and keeps every entry', () async {
    final controller = PlayerController(engine: engine, random: Random(17));
    addTearDown(controller.dispose);
    final first = <int>{};
    for (var i = 0; i < 20; i++) {
      final previous = controller.current?.id;
      await controller.playTracks(songs, shuffle: true);
      first.add(controller.current!.id);
      expect(controller.current!.id, isNot(previous));
      expect(controller.queue.tracks, unorderedEquals(songs));
      expect(controller.queue.originalOrder, songs);
    }
    expect(first.length, greaterThan(1));
    await controller.playTracks(songs, shuffle: true, startIndex: 0);
    expect(controller.current, songs.first);
    await controller.playTracks(songs, startIndex: 2);
    expect(controller.current, songs[2]);
    await controller.playTracks([songs[2], songs[2], songs[1]], shuffle: true);
    expect(controller.current, songs[1]);
    await controller.playTracks([songs[1]], shuffle: true);
    expect(controller.current, songs[1]);
  });

  test('shuffle honors the preloaded track for both gapless and manual wrap', () async {
    await player.playTracks(songs, shuffle: true);
    await player.setRepeat(QueueRepeatMode.all);
    for (var pass = 0; pass < 8; pass++) {
      await player.jumpTo(songs.length - 1);
      final buffered = engine.next!;
      expect(buffered, isNot(player.current));
      if (pass.isEven) {
        engine.emit(EngineEvent.advancedToNext);
        await pumpEventQueue();
      } else {
        await player.skipNext();
      }
      expect(player.current, buffered);
      expect(player.queue.index, 0);
      expect(player.queue.tracks, unorderedEquals(songs));
      expect(engine.next, player.queue.tracks[1]);
    }
    await player.setShuffle(false);
    expect(player.queue.tracks, songs);
  });

  test('gapless advance from the engine moves the queue and feeds a new next', () async {
    await player.playTracks(songs);
    engine.emit(EngineEvent.advancedToNext);
    await pumpEventQueue();
    expect(player.current!.id, 2);
    expect(engine.next!.id, 3);
  });

  test('"play next" and reorder update the engine next without reloading', () async {
    await player.playTracks(songs);
    final loadedBefore = engine.loaded;
    await player.playNext([t(9)]);
    expect(engine.next!.id, 9);
    await player.move(1, 3); // move 9 to the end
    expect(engine.next!.id, 2);
    expect(identical(engine.loaded, loadedBefore), isTrue);
  });

  test('repeat one tells the engine to loop and still pre-buffers the next song', () async {
    await player.playTracks(songs, startIndex: 3);
    await player.setRepeat(QueueRepeatMode.one);
    expect(engine.repeatOne, isTrue);
    expect(engine.next!.id, 1, reason: 'manual "next" wraps to the start');
  });

  test('previous restarts the song after 3 seconds', () async {
    await player.playTracks(songs, startIndex: 2);
    engine.setPosition(const Duration(seconds: 10));
    await player.skipPrevious();
    expect(player.current!.id, 3);
    expect(engine.state.position, Duration.zero);
    await player.skipPrevious();
    expect(player.current!.id, 2);
  });

  test('manual queue and library actions request a transition only on a different song', () async {
    await player.playTracks(songs);
    expect(engine.transitioned, isTrue);
    await player.skipNext();
    expect((engine.loaded?.id, engine.transitioned), (2, true));
    await player.skipPrevious();
    expect((engine.loaded?.id, engine.transitioned), (1, true));
    await player.jumpTo(3);
    expect((engine.loaded?.id, engine.transitioned), (4, true));
    await player.local.playTracks(songs, startIndex: 1, position: const Duration(seconds: 10), play: false);
    expect((engine.loaded?.id, engine.transitioned), (2, false));
    expect(engine.loadedAt, const Duration(seconds: 10));
    expect(engine.state.playing, isFalse);
  });

  test('a broken file is skipped', () async {
    await player.playTracks(songs);
    engine.emit(EngineEvent.failed);
    await pumpEventQueue();
    expect(player.current!.id, 2);
  });

  test('session is saved and restored at the same position', () async {
    await player.playTracks(songs, startIndex: 2);
    engine.setPosition(const Duration(seconds: 42));
    await player.pause();

    final engine2 = FakeEngine();
    final restored = PlayerController(engine: engine2, store: store);
    await restored.restore((ids) async => [for (final id in ids) songs.firstWhere((s) => s.id == id)]);
    expect(restored.current!.id, 3);
    expect(engine2.loadedAt, const Duration(seconds: 42));
    expect(engine2.state.playing, isFalse, reason: 'restore must not auto-play');
  });


  test('volume is kept for the next start, the sleep fade is not', () async {
    await player.playTracks(songs);
    await player.setVolume(0.3);
    await player.setFade(0.5);
    expect(engine.volume * engine.sleepGain, closeTo(0.15, 1e-9));
    await player.pause();

    final engine2 = FakeEngine();
    final restored = PlayerController(engine: engine2, store: store);
    await restored.restore((ids) async => [for (final id in ids) songs.firstWhere((s) => s.id == id)]);
    expect(restored.volume, 0.3);
    expect(engine2.volume, 0.3);
  });

  test('old saved sessions without a volume start at full volume', () {
    final s = SavedPlayback.fromJson({'ids': [1], 'index': 0});
    expect(s.volume, 1);
    expect(SavedPlayback.fromJson({...s.toJson(), 'volume': 0.25}).volume, 0.25);
  });
}
