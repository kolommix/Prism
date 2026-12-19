import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:prism/core/db/app_database.dart';
import 'package:prism/core/providers.dart';
import 'package:prism/core/theme/theme_builder.dart';
import 'package:prism/core/theme/theme_config.dart';
import 'package:prism/features/background/domain/background_config.dart';
import 'package:prism/features/background/presentation/live_background.dart';
import 'package:prism/features/desktop/presentation/mini_overlay.dart';
import 'package:prism/features/library/domain/track.dart';
import 'package:prism/features/online/application/online_hub.dart';
import 'package:prism/features/online/application/online_providers.dart';
import 'package:prism/features/online/data/oauth.dart';
import 'package:prism/features/online/data/online_config.dart';
import 'package:prism/features/online/data/online_http.dart';
import 'package:prism/features/online/data/stream_cache.dart';
import 'package:prism/features/online/presentation/import_page.dart';
import 'package:prism/features/player/application/player_controller.dart';
import 'package:prism/features/player/application/player_providers.dart';
import 'package:prism/features/player/engine/playback_engine.dart';
import 'package:prism/features/tools/presentation/sync_dialog.dart';
import 'package:prism/features/visualizer/presentation/visualizer.dart';
import 'package:prism/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../test/player_controller_test.dart' show FakeEngine, MemoryStore;

/// Real Windows rasterizer with isolated settings, no personal tracks, network,
/// audio output or clipboard reads. Outputs are local and gitignored.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Prism 2.0 screens and fragment shaders', (tester) async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    setAppLocale(const Locale('ru'));
    final db = AppDatabase(NativeDatabase.memory());
    final temp = await Directory.systemTemp.createTemp('prism_preview_');
    addTearDown(db.close);
    addTearDown(() => temp.delete(recursive: true));
    final prefs = SharedPreferencesAsync();
    final hub = OnlineHub(
      configLoader: OnlineConfigLoader(temp),
      prefs: prefs,
      tokens: MemoryTokenStore(),
      http: OnlineHttp(),
      launch: (_) async => false,
      cache: StreamCache(Directory('${temp.path}/cache')),
    );
    await hub.init();
    final output = await Directory('build/review-2').create(recursive: true);
    final player = PlayerController(engine: FakeEngine(), store: MemoryStore());
    final track = Track(
      id: 1,
      uri: 'fixture.mp3',
      title: 'Летняя гроза',
      artist: 'Горизонт',
      durationMs: 232000,
      album: 'Горизонт',
    );
    final key = GlobalKey();
    Future<void> display(Widget child, Size size, {bool mini = false, Brightness light = Brightness.dark}) async {
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            prefsProvider.overrideWithValue(prefs),
            onlineHubProvider.overrideWithValue(hub),
            currentTrackProvider.overrideWithValue(mini ? track : null),
            isPlayingProvider.overrideWithValue(mini),
            playerControllerProvider.overrideWithValue(player),
            engineStateProvider.overrideWith(
              (ref) => Stream.value(
                const EngineState(
                  playing: true,
                  position: Duration(seconds: 88),
                  duration: Duration(seconds: 232),
                  status: EngineStatus.ready,
                ),
              ),
            ),
            spectrumProvider.overrideWith((ref, track) async => null),
          ],
          child: MaterialApp(
            theme: buildPrismTheme(
              light == Brightness.light
                  ? const ThemeConfig(brightness: ThemeBrightnessMode.light, monochrome: false)
                  : const ThemeConfig(),
              platformBrightness: light,
              reduceMotion: false,
            ),
            home: Builder(
              builder: (context) => ColoredBox(
                color: Colors.black,
                child: Center(
                  child: SizedBox.fromSize(
                    size: size,
                    child: MediaQuery(
                      data: MediaQuery.of(context).copyWith(size: size),
                      child: RepaintBoundary(
                        key: key,
                        child: ColoredBox(color: Theme.of(context).colorScheme.surface, child: child),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    Future<void> shot(String name) async {
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 30));
      }
      expect(tester.takeException(), isNull);
      final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage();
        try {
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('${output.path}/$name.png').writeAsBytes(png!.buffer.asUint8List());
        } finally {
          image.dispose();
        }
      });
    }

    await display(const ImportPage(), const Size(820, 680));
    await shot('import');
    await display(const ImportPage(), const Size(360, 680), light: Brightness.light);
    await shot('phone');
    await display(const SyncDialog(), const Size(380, 670));
    await shot('sync');
    await display(const MiniOverlayHost(), const Size(430, 110), mini: true);
    await shot('mini');
    for (final icon in [Icons.timer_outlined, Icons.graphic_eq_rounded]) {
      await tester.tap(find.byIcon(icon));
      await shot(icon == Icons.timer_outlined ? 'clock' : 'wave');
    }
    for (final style in [BackgroundStyle.afterglow, BackgroundStyle.silk]) {
      await display(
        LiveBackground(style: style, params: BackgroundConfig.defaultsFor(style), preview: true),
        const Size(840, 470),
      );
      await shot(style.name);
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  });
}
