@Tags(['audio'])
library;

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';
import 'package:prism/features/player/engine/windows_audio.dart';
import 'package:path/path.dart' as p;
import 'package:prism/core/sources/track_source.dart';
import 'package:prism/features/audio_fx/platform/audio_effects_backend.dart';
import 'package:prism/features/library/domain/track.dart';
import 'package:prism/features/player/engine/just_audio_deck_engine.dart';
import 'package:prism/features/player/domain/playback_plan.dart';
import 'package:prism/features/player/engine/playback_engine.dart';

import '../support/wav.dart';

class Source extends TrackSource {
  Source(this.held, this.release);
  final Set<int>? held;
  final Completer<void>? release;
  @override
  String get id => 'local';
  @override
  String get displayName => 'test';
  @override
  Set<TrackSourceCapability> get capabilities => const {};
  @override
  Future<Uri> resolvePlaybackUri(Track track) async {
    if (held?.contains(track.id) ?? false) await release!.future;
    return Uri.file(track.uri);
  }

  @override
  Future<List<Track>> search(String query, {int limit = 50}) async => const [];
}

class Effects extends NoAudioEffects {
  late List<AudioPlayer> decks;
  final extra = <AudioPlayer, double>{};
  final pitch = <AudioPlayer, double>{};

  @override
  Future<void> setExtraGainDb(double db, {required AudioPlayer player}) async => extra[player] = db;

  @override
  Future<void> setPitchRatio(double ratio, {required AudioPlayer player}) async => pitch[player] = ratio;
  @override
  Future<void> attach(List<AudioPlayer> players) async => decks = players;
}

void main() {
  final dll = p.absolute('windows/third_party/libmpv/libmpv-2.dll');
  final skip = Platform.isWindows && File(dll).existsSync() ? null : 'Windows + full libmpv only';
  final tracks = <Track>[];
  late Directory dir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeWindowsAudio(libmpv: dll);
    await JustAudioMediaKit.setGlobalProperty('ao', 'null');
    dir = await Directory.systemTemp.createTemp('prism_crossfade');
    for (final (id, hz) in [(1, 440.0), (2, 880.0), (3, 660.0), (4, 330.0)]) {
      final uri = p.join(dir.path, 'tone$id.wav');
      writeWav(uri, tones([hz], seconds: 4, sampleRate: 48000));
      tracks.add(Track(id: id, uri: uri, title: 'Track $id', durationMs: 4000));
    }
  });
  tearDownAll(() => dir.delete(recursive: true));

  Future<void> waitFor(bool Function() check, {Duration timeout = const Duration(seconds: 10)}) async {
    final timer = Stopwatch()..start();
    while (!check() && timer.elapsed < timeout) {
      await Future<void>.delayed(const Duration(milliseconds: 12));
    }
    expect(check(), isTrue);
  }

  (JustAudioDeckEngine, Effects) create({Set<int>? held, Completer<void>? release, PlanResolver? planFor}) {
    final effects = Effects();
    final engine = JustAudioDeckEngine(
      sources: TrackSourceRegistry([Source(held, release)]),
      effects: effects,
      planFor: planFor,
    );
    addTearDown(engine.dispose);
    return (engine, effects);
  }

  for (final (a, savedB, b) in [(.3, .3, .3), (.3, .8, .8), (.8, .3, .3), (.3, null, .3)]) {
    test('automatic transition from $a to ${savedB ?? 'inherited'}', () async {
      final (engine, effects) = create();
      final events = <EngineEvent>[];
      final targets = <double>[];
      addTearDown(engine.events.listen(events.add).cancel);
      addTearDown(engine.volumeChanges.listen(targets.add).cancel);
      await engine.setCrossfade(const Duration(seconds: 1));
      engine.setTrackVolumeResolver((track) => track.id == 1 ? a : savedB);
      final [outgoing, incoming] = effects.decks;
      final outLevels = <double>[];
      final inLevels = <double>[];
      final durations = <Duration?>[];
      addTearDown(outgoing.durationStream.listen(durations.add).cancel);
      final started = Stopwatch()..start();
      await engine.load(tracks[0], next: tracks[1]);
      expect(outgoing.volume, closeTo(a, .001));
      addTearDown(outgoing.volumeStream.listen(outLevels.add).cancel);
      addTearDown(incoming.volumeStream.listen(inLevels.add).cancel);
      await waitFor(() => engine.currentTrack?.id == 2);
      // Real time, null output: a 4 s track with 1 s overlap must not
      // advance during startup while the native decoder measures duration.
      expect(
        started.elapsed,
        greaterThan(const Duration(seconds: 2)),
        reason: 'Premature advance, outgoing durations $durations, position ${outgoing.position}, volumes $outLevels',
      );
      await waitFor(() => incoming.volume > .01 && outgoing.volume < a * .94);
      expect(outgoing.volume, inExclusiveRange(0, a));
      expect(incoming.volume, inExclusiveRange(0, b));
      await waitFor(() => !outgoing.playing);
      expect(outgoing.volume, 0);
      expect(incoming.volume, closeTo(b, .001));
      expect(outLevels, everyElement(lessThanOrEqualTo(a + .001)));
      expect(inLevels.skipWhile((level) => level == 1), everyElement(lessThanOrEqualTo(b + .001)));
      expect(events.where((e) => e == EngineEvent.advancedToNext), hasLength(1));
      expect(targets, [a, b]);
    }, skip: skip);
  }

  test('manual fade, independent of stored volumes, and never an advance event', () async {
    final (engine, effects) = create();
    final events = <EngineEvent>[];
    addTearDown(engine.events.listen(events.add).cancel);
    await engine.setVolume(.6);
    await engine.setCrossfade(const Duration(seconds: 9));
    await engine.load(tracks[0]);
    await waitFor(() => engine.state.playing && engine.state.status == EngineStatus.ready);
    final [outgoing, incoming] = effects.decks;
    final elapsed = Stopwatch()..start();
    await engine.load(tracks[1], transition: true);
    await waitFor(() => outgoing.volume < .59 && incoming.volume > .03);
    expect(outgoing.playing, isTrue);
    expect(incoming.volume, lessThan(.6));
    await waitFor(() => !outgoing.playing);
    expect(elapsed.elapsed, lessThan(const Duration(seconds: 2)));
    expect(incoming.volume, closeTo(.6, .001));
    expect(events, isNot(contains(EngineEvent.advancedToNext)));
  }, skip: skip);

  test('disabled transitions retain the native gapless window and restore its target', () async {
    final (engine, effects) = create();
    await engine.setCrossfade(const Duration(seconds: 3), smooth: false);
    engine.setTrackVolumeResolver((track) => track.id == 1 ? .3 : .8);
    final advanced = engine.events.firstWhere((e) => e == EngineEvent.advancedToNext);
    await engine.load(tracks[0], next: tracks[1]);
    final [deck, idle] = effects.decks;
    expect(deck.sequence, hasLength(2));
    await engine.seek(const Duration(milliseconds: 3650));
    await advanced.timeout(const Duration(seconds: 10));
    expect(engine.currentTrack?.id, 2);
    expect(deck.volume, closeTo(.8, .001));
    expect(idle.playing, isFalse);
    await engine.load(tracks[2], transition: true);
    expect(deck.volume, closeTo(.8, .001));
    expect(idle.playing, isFalse);
  }, skip: skip);

  test('sleep, slider and mute apply independently during an overlap', () async {
    final (engine, effects) = create();
    engine.setTrackVolumeResolver((track) => track.id == 1 ? .3 : .8);
    await engine.setCrossfade(const Duration(seconds: 2));
    await engine.load(tracks[0], next: tracks[1]);
    final [outgoing, incoming] = effects.decks;
    await waitFor(() => incoming.volume > .05);
    await engine.pause();
    final (outBefore, inBefore) = (outgoing.volume, incoming.volume);
    await engine.setSleepGain(.5);
    expect(outgoing.volume, closeTo(outBefore / 2, .015));
    expect(incoming.volume, closeTo(inBefore / 2, .015));
    await engine.setVolume(.45);
    expect(outgoing.volume, closeTo(outBefore / 2, .015));
    await engine.play();
    await waitFor(() => !outgoing.playing);
    expect(incoming.volume, closeTo(.225, .005));
    await engine.load(tracks[2], transition: true);
    await waitFor(() => outgoing.volume > .01);
    expect(incoming.playing, isTrue);
    await engine.setVolume(0);
    expect(outgoing.volume, 0);
    expect(incoming.volume, 0);
    await engine.setSleepGain(1);
    await waitFor(() => !incoming.playing);
    expect(outgoing.volume, 0);
    await engine.setVolume(.8);
    expect(outgoing.volume, closeTo(.8, .001));
  }, skip: skip);

  test('repeat-one keeps its deck and a short track still advances when repeat is disabled', () async {
    final (engine, effects) = create();
    final uri = p.join(dir.path, 'short.wav');
    writeWav(uri, tones([440], seconds: .4, sampleRate: 48000));
    final short = Track(id: 5, uri: uri, title: 'short', durationMs: 400);
    final events = <EngineEvent>[];
    addTearDown(engine.events.listen(events.add).cancel);
    await engine.setCrossfade(const Duration(seconds: 8));
    await engine.setRepeatOne(true);
    await engine.load(short, next: tracks[1]);
    await Future<void>.delayed(const Duration(milliseconds: 900));
    expect(engine.currentTrack?.id, short.id);
    expect(effects.decks[1].playing, isFalse);
    await engine.setRepeatOne(false);
    // The active deck changes before clip parameters finish applying.
    // Check both the new track and its notification within the same deadline.
    await waitFor(() => engine.currentTrack?.id == 2 && events.contains(EngineEvent.advancedToNext));
    expect(events.where((e) => e == EngineEvent.advancedToNext), hasLength(1));
  }, skip: skip);

  test('full-scale tracks leave headroom for coherent peaks', () async {
    final (engine, effects) = create();
    await engine.setCrossfade(const Duration(seconds: 1));
    await engine.load(tracks[0], next: tracks[1]);
    final [outgoing, incoming] = effects.decks;
    await waitFor(() => incoming.volume > .35 && outgoing.volume < .65);
    final sum = outgoing.volume + incoming.volume;
    expect(sum, closeTo(1, .02));
  }, skip: skip);

  test('preamp, normalization, clip gain and fades apply per deck', () async {
    final (engine, effects) = create(
      planFor: (track) async {
        if (track.id == 1) {
          return const PlaybackPlan(trackGainDb: 2, clips: [PlanClip(gainDb: 2, pitchSemitones: 12)]);
        }
        return const PlaybackPlan(trackGainDb: -3, clips: [PlanClip(gainDb: -3)], fadeIn: Duration(seconds: 1));
      },
    );
    engine.setTrackVolumeResolver((track) => track.id == 1 ? .75 : .8);
    await engine.setPreampDb(2);
    await engine.setCrossfade(const Duration(seconds: 1));
    await engine.load(tracks[0]);
    await waitFor(() => engine.state.playing && engine.state.status == EngineStatus.ready);
    final [outgoing, incoming] = effects.decks;
    expect(effects.extra[outgoing], closeTo(6 + 20 * math.log(.75) / math.ln10, .05));
    expect(effects.pitch[outgoing], 2);
    await engine.load(tracks[1], transition: true);
    expect(effects.extra[incoming] ?? 0, 0);
    expect(effects.pitch[outgoing], 2);
    expect(effects.pitch[incoming], 1);
    await waitFor(() => !outgoing.playing);
    expect(effects.extra[outgoing], 0);
    final target = .8 * math.pow(10, -4 / 20);
    await engine.pause();
    for (final (position, factor) in [(500, .5), (1500, 1.0)]) {
      await engine.seek(Duration(milliseconds: position));
      await engine.setSleepGain(1);
      expect(incoming.volume, closeTo(target * factor, .02));
    }
  }, skip: skip);

  test('slow resolution leaves the old track audible and newest request wins', () async {
    final release = Completer<void>();
    final (engine, effects) = create(held: {2, 3}, release: release);
    await engine.setVolume(.3);
    await engine.setCrossfade(const Duration(seconds: 4));
    await engine.load(tracks[0]);
    await waitFor(() => engine.state.playing && engine.state.status == EngineStatus.ready);
    final [a, b] = effects.decks;
    final previous = engine.load(tracks[1], transition: true);
    final next = engine.load(tracks[2], transition: true);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(a.playing, isTrue);
    expect(a.volume, closeTo(.3, .001));
    expect(b.playing, isFalse);
    await engine.load(tracks[3], transition: true);
    release.complete();
    await Future.wait([previous, next]);
    expect(engine.currentTrack?.id, 4);
    await engine.seek(const Duration(milliseconds: 250));
    expect(a.playing, isFalse);
    expect(a.volume, 0);
    expect(b.volume, closeTo(.3, .001));
    await Future<void>.delayed(const Duration(milliseconds: 450));
    expect(a.volume, 0);
    expect(b.volume, closeTo(.3, .001));
  }, skip: skip);
}
