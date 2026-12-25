import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:prism/core/db/app_database.dart';
import 'package:prism/core/providers.dart';
import 'package:prism/core/theme/theme_config.dart';
import 'package:prism/features/audio_fx/application/eq_controller.dart';
import 'package:prism/features/background/data/background_files.dart';
import 'package:prism/features/background/domain/background_config.dart';
import 'package:prism/features/library/application/library_providers.dart';
import 'package:prism/features/library/domain/track.dart';
import 'package:prism/features/online/application/import_file_check.dart';
import 'package:prism/features/player/application/playback_state_store.dart';
import 'package:prism/features/player/application/player_controller.dart';
import 'package:prism/features/player/application/player_providers.dart';
import 'package:prism/features/player/application/song_volumes.dart';
import 'package:prism/features/player/domain/playback_queue.dart';
import 'package:prism/features/settings/application/settings_controller.dart';
import 'package:prism/features/settings/domain/app_settings.dart';
import 'package:prism/features/tools/data/device_lan.dart';
import 'package:prism/features/tools/data/sync_engine.dart';
import 'package:prism/features/tools/data/sync_profile.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'player_controller_test.dart' show FakeEngine;

class _Device {
  _Device(this.root) {
    // SharedPreferencesAsync captures its platform instance at construction.
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    final prefs = SharedPreferencesAsync();
    playback = PrefsPlaybackStateStore(prefs);
    player = PlayerController(
      engine: FakeEngine(),
      store: playback,
      songVolumes: SongVolumes(prefs: prefs),
    );
    scope = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        prefsProvider.overrideWithValue(prefs),
        backgroundFilesProvider.overrideWithValue(BackgroundFiles(root, null)),
        playerControllerProvider.overrideWithValue(player),
      ],
    );
    engine = SyncEngine(
      db,
      root,
      scope.read(syncProfileProvider),
      check: const ImportFileCheck(),
      freeSpace: (_) async => 1000000000,
    );
  }

  final Directory root;
  final db = AppDatabase(NativeDatabase.memory());
  late final ProviderContainer scope;
  late final PlayerController player;
  late final PrefsPlaybackStateStore playback;
  late final SyncEngine engine;
  AppSettings get settings => scope.read(settingsProvider);
  SettingsController get change => scope.read(settingsProvider.notifier);
  EqState get eq => scope.read(eqControllerProvider);
  EqController get mixer => scope.read(eqControllerProvider.notifier);

  Future<Track> song(String title, int sample) async {
    final path = p.join(root.path, '$title.mp3');
    await File(path).writeAsBytes(List.filled(20000, sample));
    final id = await db
        .into(db.tracks)
        .insert(TracksCompanion.insert(uri: path, folder: root.path, title: title, durationMs: const Value(180000)));
    return (await scope.read(libraryRepositoryProvider).trackById(id))!;
  }

  Future<void> close() async {
    await engine.stop();
    scope.dispose();
    await player.dispose();
    await db.close();
    await root.delete(recursive: true);
  }
}

// Exercise the same two offers and two commits used by the socket transport.
// Give each side exactly the files it requested from the peer.
Future<(int, int)> _round(_Device pc, _Device phone, {Future<void> Function()? beforeCommit}) async {
  final host = pc.engine.endpoint(host: true);
  final client = phone.engine.endpoint(host: false);
  final left = await host.offer();
  final right = await client.offer();
  final a = await host.plan(right.manifest);
  final b = await client.plan(left.manifest);
  await beforeCommit?.call();
  await a.apply({for (final k in a.needed.keys) k: right.files[k]!});
  await b.apply({for (final k in b.needed.keys) k: left.files[k]!});
  return (a.needed.length, b.needed.length);
}

Map<String, dynamic> _profile(DeviceOffer offer) {
  final manifest = jsonDecode(utf8.decode(offer.manifest)) as Map<String, dynamic>;
  final entries = manifest['entries'] as Map<String, dynamic>;
  return {
    for (final e in entries.entries)
      if (e.key.startsWith('pref/')) e.key: e.value,
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Device pc, phone;

  setUp(() async {
    final old = driftRuntimeOptions.dontWarnAboutMultipleDatabases;
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    addTearDown(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = old);
    pc = _Device(await Directory.systemTemp.createTemp('prism-profile-pc'));
    phone = _Device(await Directory.systemTemp.createTemp('prism-profile-phone'));
    addTearDown(pc.close);
    addTearDown(phone.close);
  });

  test('two-way profile, theme, queue, EQ, reset and deletion converge without resending media', () async {
    final one = await pc.song('One', 11);
    final two = await pc.song('Two', 12);
    final three = await phone.song('Three', 13);
    final image = File(p.join(pc.root.path, 'bg_images', 'private.png'));
    await image.create(recursive: true);
    await image.writeAsBytes([1, 2, 3]);
    const theme = ThemeConfig(name: 'Пример', monochrome: true);
    await pc.scope.read(savedThemesRepositoryProvider).save(theme);
    await pc.change.restore(
      AppSettings(
        theme: theme,
        localeCode: 'ru',
        lyricsOffsetMs: 125,
        background: BackgroundConfig(style: 'image', imagePath: image.path),
      ),
    );
    await phone.change.restore(const AppSettings(visualizerStyle: 'wave', onlineLyrics: false));
    pc.mixer.setBand(1, -3);
    pc.mixer.savePreset('Focus');
    pc.player.songVolumes!.remember(one.id, .35);
    await pc.player.playTracks([two, one, two], startIndex: 1);
    await pc.player.setRepeat(QueueRepeatMode.all);
    await pc.player.seek(const Duration(seconds: 43));
    await pc.player.pause();
    await phone.player.setVolume(0);

    expect(await _round(pc, phone), (1, 3));
    expect(pc.settings.visualizerStyle, 'wave');
    expect(pc.settings.onlineLyrics, isTrue);
    expect(phone.settings.onlineLyrics, isFalse);
    expect(phone.settings.theme, theme);
    expect(phone.settings.localeCode, 'ru');
    expect(await File(phone.settings.background.imagePath).readAsBytes(), [1, 2, 3]);
    expect(p.isWithin(phone.root.path, phone.settings.background.imagePath), isTrue);
    expect((await phone.scope.read(savedThemesRepositoryProvider).watchAll().first).single.$2, theme);
    expect(phone.eq.settings, pc.eq.settings);
    expect(phone.eq.customPresets, pc.eq.customPresets);
    expect(phone.player.queue.tracks.map((t) => t.title), ['Two', 'One', 'Two']);
    expect(phone.player.queue.repeatMode, QueueRepeatMode.all);
    final resumed = phone.player.current!;
    expect(resumed.id, isNot(one.id));
    expect(resumed.title, 'One');
    expect(phone.player.songVolumes!.of(resumed.id), .35);
    expect(phone.player.state.position, const Duration(seconds: 43));
    expect(phone.player.state.playing, isFalse);
    expect(phone.player.volume, 0);
    expect((await phone.playback.load())!.index, 1);

    // Independent edits survive on both sides. A setting back at the default
    // and a removed custom preset are changes, not missing data.
    await pc.change.restore(pc.settings.copyWith(localeCode: '', crossfadeSeconds: 6));
    const replacement = ThemeConfig(name: 'Two', monochrome: false);
    await phone.change.restore(phone.settings.copyWith(theme: replacement, reduceMotion: true));
    phone.mixer.deletePreset('Focus');
    phone.mixer.setBand(3, 5);
    phone.mixer.savePreset('Travel');
    phone.player.songVolumes!.forget(resumed.id);
    await phone.player.playTracks([three, resumed]);
    await phone.player.seek(const Duration(seconds: 62));
    await phone.player.pause();
    expect(await _round(pc, phone), (0, 0));
    expect(pc.eq.customPresets.single.name, 'Travel');
    expect(pc.eq.settings.gainsDb[3], 5);
    expect(pc.settings.theme, replacement);
    expect(pc.settings.reduceMotion, isTrue);
    expect(phone.settings.localeCode, isEmpty);
    expect(phone.settings.crossfadeSeconds, 6);
    expect(pc.player.current!.title, 'Three');
    expect(pc.player.current!.id, isNot(three.id));
    expect(pc.player.songVolumes!.of(one.id), isNull);
    expect(pc.player.state.playing, isFalse);
    expect(pc.player.state.position, const Duration(seconds: 62));
    expect((await pc.playback.load())!.position, const Duration(seconds: 62));
    expect(await _round(pc, phone), (0, 0));
    final a = _profile(await pc.engine.endpoint(host: true).offer());
    final b = _profile(await phone.engine.endpoint(host: false).offer());
    expect(a, b);
    expect(a['pref/localeCode'].last, isNull);
    expect(jsonEncode(a), isNot(contains('private.png')));
  });

  test('local changes made during media transfer survive and propagate on the next round', () async {
    final source = await pc.song('Shared', 18);
    final local = await phone.song('Copy', 18);
    await pc.change.restore(const AppSettings(localeCode: 'ru', lyricsOffsetMs: 104));
    pc.mixer.setBand(2, 1);
    pc.mixer.savePreset('A');
    pc.player.songVolumes!.remember(source.id, .55);
    await pc.player.playTracks([source]);
    await pc.player.pause();

    await _round(
      pc,
      phone,
      beforeCommit: () async {
        await phone.change.restore(const AppSettings(localeCode: 'en'));
        phone.mixer.setBand(2, -4);
        phone.mixer.savePreset('A');
        phone.player.songVolumes!.remember(local.id, .7);
        await phone.player.playTracks([local]);
        await phone.player.seek(const Duration(seconds: 19));
        await phone.player.pause();
      },
    );
    expect(phone.settings.localeCode, 'en');
    expect(phone.settings.lyricsOffsetMs, 104);
    expect(phone.eq.customPresets.single.gainsDb[2], -4);
    expect(phone.player.songVolumes!.of(local.id), .7);
    expect(phone.player.state.position, const Duration(seconds: 19));
    expect(await _round(pc, phone), (0, 0));
    expect(pc.settings.localeCode, 'en');
    expect(pc.eq.settings.gainsDb[2], -4);
    expect(pc.player.songVolumes!.of(source.id), .7);
    expect(pc.player.state.position, const Duration(seconds: 19));
  });
}
