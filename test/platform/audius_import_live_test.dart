@Tags(['audio', 'network'])
library;

import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:prism/core/db/app_database.dart';
import 'package:prism/core/providers.dart';
import 'package:prism/core/ffmpeg/ffmpeg_runner.dart';
import 'package:prism/features/online/application/import_downloader.dart';
import 'package:prism/features/online/application/import_flow.dart';
import 'package:prism/features/online/application/online_hub.dart';
import 'package:prism/features/online/application/online_providers.dart';
import 'package:prism/features/online/application/import_file_check.dart';
import 'package:prism/features/online/data/oauth.dart';
import 'package:prism/features/online/data/online_config.dart';
import 'package:prism/features/online/data/online_http.dart';
import 'package:prism/features/online/data/stream_cache.dart';
import 'package:prism/features/online/domain/external_track.dart';
import 'package:prism/features/online/services/audius/audius_module.dart';
import 'package:prism/features/settings/application/settings_controller.dart';
import 'package:prism/features/settings/domain/app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  test('open Audius sample is saved and decodes to the advertised duration', () async {
    final api = OnlineHttp(maxAttempts: 1);
    addTearDown(api.close);
    final module = AudiusModule(api, downloadsOnly: true);
    final tracks = await module.search('Enlia Free royalty free Vocal Sample 37', limit: 20);
    final track = tracks.firstWhere((t) => t.uri.endsWith('#gJx2lqp'));
    final dir = await Directory.systemTemp.createTemp('prism-audius-');
    addTearDown(() => dir.delete(recursive: true));
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final hub = OnlineHub(
      configLoader: OnlineConfigLoader(dir),
      prefs: SharedPreferencesAsync(),
      tokens: MemoryTokenStore(),
      http: api,
      launch: (_) async => false,
      cache: StreamCache(Directory(p.join(dir.path, 'cache'))),
    );
    await hub.init();
    await hub.setFlags(const OnlineFlags(audius: true, audiusImports: true, youtube: false, soundcloud: false));
    final checker = ImportFileCheck(ffmpeg: ProcessFfmpegRunner(p.absolute('windows/third_party/ffmpeg/ffmpeg.exe')));
    final c = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        onlineHubProvider.overrideWithValue(hub),
        initialSettingsProvider.overrideWithValue(const AppSettings(onlineLyrics: false)),
        importFileCheckProvider.overrideWithValue(checker),
      ],
    );
    addTearDown(c.dispose);
    final id = (await c.read(importFlowProvider).start([
      ImportedList(
        name: 'Test',
        origin: OnlineService.file,
        tracks: [
          ExternalTrack(
            service: OnlineService.file,
            title: track.title,
            artists: [track.artist],
            durationMs: track.durationMs,
          ),
        ],
      ),
    ])).single;
    final repo = c.read(importRepositoryProvider);
    final item =
        (await repo
                .watchItems(id)
                .firstWhere((rows) => rows.single.track?.sourceId == 'local')
                .timeout(const Duration(seconds: 65)))
            .single;
    final file = File(item.track!.uri);
    expect(file.path, contains('[audius-gJx2lqp]'));
    final audio = await checker.check(file, expectedMs: track.durationMs);
    expect(audio.ok, isTrue, reason: audio.reason);
    expect(audio.durationMs, closeTo(track.durationMs, 2000));
    expect(c.read(importDownloadDirProvider).listSync().whereType<File>(), hasLength(1));
    expect((await db.select(db.playlistEntries).get()).single.trackId, item.track!.id);
  }, timeout: const Timeout(Duration(minutes: 2)));
}
