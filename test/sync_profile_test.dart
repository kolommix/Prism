import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:prism/core/db/app_database.dart';
import 'package:prism/core/providers.dart';
import 'package:prism/core/theme/theme_config.dart';
import 'package:prism/features/audio_fx/application/eq_controller.dart';
import 'package:prism/features/audio_fx/domain/eq_settings.dart';
import 'package:prism/features/background/data/background_files.dart';
import 'package:prism/features/background/domain/background_config.dart';
import 'package:prism/features/library/application/library_providers.dart';
import 'package:prism/features/library/domain/track.dart';
import 'package:prism/features/player/application/playback_state_store.dart';
import 'package:prism/features/player/application/player_controller.dart';
import 'package:prism/features/player/application/player_providers.dart';
import 'package:prism/features/player/application/song_volumes.dart';
import 'package:prism/features/player/domain/playback_queue.dart';
import 'package:prism/features/player/engine/playback_engine.dart';
import 'package:prism/features/settings/application/settings_controller.dart';
import 'package:prism/features/settings/domain/app_settings.dart';
import 'package:prism/features/tools/data/sync_profile.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'helpers.dart';
import 'player_controller_test.dart' show FakeEngine, MemoryStore;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late AppDatabase db;
  late Map<String, File> files;

  Future<String> capture(File f) async {
    final hash = sha256.convert(await f.readAsBytes()).toString();
    files[hash] = f;
    return hash;
  }

  Future<File> resolve(String id) async => files[id]!;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('prism-profile-');
    db = AppDatabase(NativeDatabase.memory());
    files = {};
    addTearDown(() => root.delete(recursive: true));
    addTearDown(db.close);
  });

  ProviderContainer device(String name, {AppSettings settings = const AppSettings(), EqState eq = const EqState()}) {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    final prefs = SharedPreferencesAsync();
    final engine = FakeEngine();
    final player = PlayerController(
      engine: engine,
      store: PrefsPlaybackStateStore(prefs),
      songVolumes: SongVolumes(prefs: prefs),
    );
    final c = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        prefsProvider.overrideWithValue(prefs),
        backgroundFilesProvider.overrideWithValue(BackgroundFiles(Directory(p.join(root.path, name)), null)),
        initialSettingsProvider.overrideWithValue(settings),
        initialEqProvider.overrideWithValue(eq),
        playerControllerProvider.overrideWithValue(player),
      ],
    );
    addTearDown(player.dispose);
    addTearDown(c.dispose);
    return c;
  }

  test('customizations and preset changes persist, consent and local configuration stay private', () async {
    const source = AppSettings(
      theme: ThemeConfig(name: 'Quiz'),
      localeCode: 'ru',
      crossfadeSeconds: 4,
      volumePerSong: true,
      eqDetailed: true,
      seekBarDensity: 1.5,
      autoUpdateMusicFolders: true,
      visualizerLive: true,
      discordPresence: true,
      discordClientId: 'private-id',
      relayUrl: 'private-url',
    );
    const preset = EqPreset(name: 'Фокус / 1', gainsDb: [2, 3, 4, 0, 0, 0, 0, 0, 0, 0], preampDb: -1);
    final settings = const EqSettings().applyPreset(preset);
    final a = device(
      'sender',
      settings: source,
      eq: EqState(settings: settings, customPresets: [preset]),
    );
    final b = device(
      'receiver',
      settings: const AppSettings(onlineLyrics: false, togetherInternet: false, autoFindInfo: false),
    );
    final receiver = b.read(syncProfileProvider);
    expect(await receiver.capture({}, capture), isEmpty);
    final records = await a.read(syncProfileProvider).capture({}, capture);
    expect(jsonEncode(records), isNot(contains('private-')));
    expect(jsonEncode(records), isNot(contains('discord')));
    records['pref/onlineLyrics'] = {'value': true};
    records['pref/relayUrl'] = {'value': 'another-private-url'};
    await receiver.apply(records, {}, resolve);
    final synced = b.read(settingsProvider);
    expect((synced.theme.name, synced.localeCode, synced.crossfadeSeconds), ('Quiz', 'ru', 4));
    expect((synced.seekBarDensity, synced.eqDetailed, synced.volumePerSong), (1.5, true, true));
    expect(synced.relayUrl, isEmpty);
    expect(synced.visualizerLive || synced.discordPresence || synced.autoUpdateMusicFolders, isFalse);
    expect(synced.onlineLyrics || synced.togetherInternet || synced.autoFindInfo, isFalse);
    expect(await b.read(settingsStoreProvider).load(), synced);
    expect(b.read(eqControllerProvider).settings, settings);
    expect((await b.read(eqStoreProvider).load()).customPresets, [preset]);

    final key = records.keys.singleWhere((k) => k.startsWith('pref/eqPreset/'));
    await receiver.apply({}, {}, resolve, changed: {'pref/localeCode', key});
    expect(b.read(eqControllerProvider).customPresets, isEmpty);
    expect(b.read(eqControllerProvider).settings, settings);
    expect(b.read(settingsProvider).localeCode, '');
    expect(b.read(settingsProvider).crossfadeSeconds, 4);
  });

  test('background picture and ordered video frames copied once by hash and no raw paths follow a theme', () async {
    final dir = Directory(p.join(root.path, 'sender'));
    final image = File(p.join(dir.path, 'bg_images', 'private.png'));
    await image.create(recursive: true);
    await image.writeAsBytes([1, 7, 9]);
    final video = await Directory(p.join(dir.path, 'bg_video', 'secret')).create(recursive: true);
    for (final n in [2, 1, 3]) {
      await File(p.join(video.path, '0000$n.jpg')).writeAsBytes([n == 3 ? 1 : n, 9]);
    }
    await File(p.join(video.path, 'private.txt')).writeAsString('not a frame');
    final cfg = BackgroundConfig(style: 'video', videoDir: video.path, imagePath: image.path);
    final theme = ThemeConfig(
      background: {...cfg.toJson(), 'unexpected': image.path, 'imageData': 'AQI=', 'imageExt': '.png'},
    );
    final a = device(
      'sender',
      settings: AppSettings(theme: theme, background: cfg),
    );
    final b = device('receiver');
    final records = await a.read(syncProfileProvider).capture({}, capture);
    expect(jsonEncode(records), isNot(contains('secret')));
    expect(jsonEncode(records), isNot(contains('private.png')));
    expect(SyncProfile.blobs(records), hasLength(4));
    expect(files, hasLength(3));
    final profile = b.read(syncProfileProvider);
    await profile.apply(records, {}, resolve);
    final synced = b.read(settingsProvider);
    expect(synced.theme.background!['imageData'], 'AQI=');
    expect(synced.theme.background!['videoDir'], isEmpty);
    expect(synced.background.style, 'video');
    expect(synced.background.imagePath, isNot(image.path));
    expect(await File(synced.background.imagePath).readAsBytes(), [1, 7, 9]);
    expect(await File(p.join(synced.background.videoDir, '00002.jpg')).readAsBytes(), [2, 9]);
    expect(await File(p.join(synced.background.videoDir, '00003.jpg')).readAsBytes(), [1, 9]);
    expect(await profile.capture({}, capture), records);
    await profile.apply(records, {}, (_) => fail('unchanged media must not be read'), changed: {'pref/eqDetailed'});
    expect(b.read(settingsProvider).background, synced.background);
  });

  test('foreign paths, extensions, malformed frame IDs and corrupt blobs cannot be installed', () async {
    final outside = await File(p.join(root.path, 'private')).writeAsString('private contents');
    final cfg = BackgroundConfig(style: 'image', imagePath: outside.path, videoDir: root.path);
    final c = device('sender', settings: AppSettings(background: cfg));
    final profile = c.read(syncProfileProvider);
    final records = await profile.capture({}, capture);
    expect(files, isEmpty);
    expect(records['pref/background']!['style'], 'cover');
    final imported = await c.read(backgroundFilesProvider).fromThemeJson(cfg.toJson());
    expect((imported!.imagePath, imported.videoDir), ('', ''));
    final bad = {
      'pref/background': <String, dynamic>{
        'frames': ['../file'],
      },
    };
    await expectLater(profile.apply(bad, {}, resolve), throwsFormatException);
    final hash = '0' * 64;
    final corrupt = {
      'pref/background': <String, dynamic>{'image': hash, 'ext': '/../name.cmd'},
    };
    await expectLater(profile.apply(corrupt, {}, (_) async => outside), throwsFormatException);
    expect(c.read(settingsProvider).background, cfg);
    expect(await Directory(p.join(root.path, 'sender', 'bg_images')).list().length, 0);
  });

  test('portable resume maps repeated tracks, shuffle order, position and volumes without autoplay', () async {
    final a = device('sender');
    final player = a.read(playerControllerProvider);
    await player.playTracks([t(30), t(10), t(20), t(10)], startIndex: 2);
    await player.setRepeat(QueueRepeatMode.one);
    await player.seek(const Duration(seconds: 21));
    await player.pause();
    player.songVolumes!.remember(10, .45);
    final records = await a.read(syncProfileProvider).capture({10: 'x', 20: 'y', 30: 'z'}, capture);
    expect(records['pref/playback']!['updatedMs'], greaterThan(0));
    expect(records['pref/playback']!['ids'], ['z', 'x', 'y', 'x']);
    expect(records['pref/playback']!.containsKey('volume'), isFalse);
    records['pref/playback']!
      ..['orig'] = ['x', 'x', 'y', 'z']
      ..['shuffled'] = true;

    final b = device('receiver');
    for (final name in ['second', 'first']) {
      await db.into(db.tracks).insert(TracksCompanion.insert(uri: '/$name.mp3', folder: '/', title: name));
    }
    final local = b.read(playerControllerProvider);
    await local.setVolume(0);
    final sync = b.read(syncProfileProvider);
    await sync.apply(records, {'x': 2, 'y': 1}, resolve);
    expect(ids(local.queue.tracks), [2, 1, 2]);
    expect(ids(local.queue.originalOrder), [2, 2, 1]);
    expect(local.queue.index, 1);
    expect(local.queue.shuffled, isTrue);
    expect(local.current!.id, 1);
    expect(local.queue.repeatMode, QueueRepeatMode.one);
    expect(local.state.position, const Duration(seconds: 21));
    expect(local.state.playing, isFalse);
    expect(local.volume, 0);
    expect(local.songVolumes!.of(2), .45);
    final saved = await PrefsPlaybackStateStore(b.read(prefsProvider)).load();
    expect(saved!.trackIds, [2, 1, 2]);
    expect(saved.position, const Duration(seconds: 21));
    expect(saved.updatedMs, records['pref/playback']!['updatedMs']);
    final levels = SongVolumes(prefs: b.read(prefsProvider));
    await levels.load();
    expect(levels.of(2), .45);
    await sync.apply({}, {'x': 2, 'y': 1}, resolve, changed: {'pref/volume/x'});
    expect(local.songVolumes!.of(2), isNull);
    expect(local.current!.id, 1);

    await local.play();
    await sync.apply({}, {'x': 2, 'y': 1}, resolve, changed: {'pref/playback'});
    expect(local.state.playing, isTrue);
    expect(local.current!.id, 1);
  });

  test('a removed song before the resume index and a failed paused load never replace the current song', () async {
    final engine = FakeEngine();
    final store = MemoryStore()
      ..saved = const SavedPlayback(
        trackIds: [9, 1, 2, 3],
        originalIds: [9, 1, 2, 3],
        index: 2,
        position: Duration(seconds: 99),
        repeatMode: QueueRepeatMode.off,
        shuffled: false,
        updatedMs: 54321,
      );
    final player = PlayerController(engine: engine, store: store);
    addTearDown(player.dispose);
    await player.restore((ids) async => [t(1), t(2), t(3)]);
    expect(player.current!.id, 2);
    expect(engine.loadedAt, const Duration(seconds: 99));
    expect(store.saved!.updatedMs, 54321);
    engine.emit(EngineEvent.failed);
    await pumpEventQueue();
    expect(player.state.playing, isFalse);
    expect(player.current!.id, 2);
    await player.restore((ids) async => [t(1), t(3)]);
    expect(player.current!.id, 3);
    expect(engine.loadedAt, Duration.zero);
  });

  test('a local queue edit while tracks are loading wins', () async {
    final engine = FakeEngine();
    final player = PlayerController(engine: engine);
    addTearDown(player.dispose);
    const saved = SavedPlayback(
      trackIds: [1, 2],
      originalIds: [1, 2],
      index: 1,
      position: Duration(seconds: 20),
      repeatMode: QueueRepeatMode.all,
      shuffled: false,
    );
    final blocked = Completer<List<Track>>();
    final inflight = player.syncSession(saved, (_) => blocked.future);
    await player.playTracks([t(4)]);
    await player.pause();
    blocked.complete([t(1), t(2)]);
    await inflight;
    expect(player.current!.id, 4);
    expect(player.state.playing, isFalse);
  });

  test('restoring a very long queue respects SQLite bind limits and repeats', () async {
    final c = device('receiver');
    final repo = c.read(libraryRepositoryProvider);
    await db.into(db.tracks).insert(TracksCompanion.insert(uri: '/first.mp3', folder: '/', title: 'first'));
    final rows = await repo.tracksByIds([for (var i = 0; i < 35000; i++) i + 1, 1]);
    expect(ids(rows), [1, 1]);
  });
}
