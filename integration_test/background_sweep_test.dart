import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:prism/core/theme/theme_builder.dart';
import 'package:prism/core/theme/theme_config.dart';
import 'package:prism/features/background/application/background_input.dart';
import 'package:prism/features/background/domain/background_config.dart';
import 'package:prism/features/background/presentation/live_background.dart';
import 'package:prism/features/background/presentation/background_page.dart';
import 'package:prism/features/background/presentation/prism_background.dart';
import 'package:prism/features/player/application/player_controller.dart';
import 'package:prism/features/player/application/player_providers.dart';
import 'package:prism/features/player/engine/playback_engine.dart';
import 'package:prism/features/settings/application/settings_controller.dart';
import 'package:prism/features/settings/data/settings_store.dart';
import 'package:prism/features/settings/domain/app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:window_manager/window_manager.dart';

/// Profile fixture for comparing the same effects on two revisions without
/// reading the user's library or settings. Preview provides deterministic audio.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  const shots = String.fromEnvironment('PRISM_SWEEP_SHOTS');
  const styles = [
    'mesh',
    'aurora',
    'blobs',
    'starfield',
    'rain',
    'snow',
    'matrix',
    'asciiSmoke',
    'asciiDonut',
    'constellation',
    'ripple',
    'ridges',
    'lyrics',
    'galaxy',
    'holiday',
    'halloween',
    'prismatic',
    'blackHole',
    'fractalDream',
    'liquidChrome',
    'rainyWindow',
    'afterglow',
    'silk',
  ];

  Future<void> wait(WidgetTester tester, int ms) async {
    final deadline = DateTime.now().add(Duration(milliseconds: ms));
    do {
      await tester.pump(const Duration(milliseconds: 16));
    } while (DateTime.now().isBefore(deadline));
  }

  testWidgets('background frame timings', (tester) async {
    const scene = Key('benchmark scene');
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final settings = SettingsStore(SharedPreferencesAsync());

    if (shots.isNotEmpty) await Directory(shots).create(recursive: true);
    for (final name in styles) {
      final style = BackgroundStyle.parse(name);
      if (style == BackgroundStyle.cover) continue;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsStoreProvider.overrideWithValue(settings),
            initialSettingsProvider.overrideWithValue(const AppSettings()),
            currentTrackProvider.overrideWithValue(null),
            engineStateProvider.overrideWith((ref) => Stream.value(const EngineState())),
            tuningProvider.overrideWith((ref) => Stream.value(const PlaybackTuning())),
          ],
          child: MaterialApp(
            theme: buildPrismTheme(
              const ThemeConfig(),
              platformBrightness: Brightness.dark,
              reduceMotion: false,
            ),
            home: Scaffold(
              body: RepaintBoundary(
                key: scene,
                child: LiveBackground(
                  key: ValueKey(style),
                  style: style,
                  params: BackgroundConfig.defaultsFor(style),
                  preview: true,
                ),
              ),
            ),
          ),
        ),
      );
      await wait(tester, 1000);
      final startRss = ProcessInfo.currentRss;
      await binding.watchPerformance(() => wait(tester, 1800), reportKey: name);
      final size = tester.getSize(find.byKey(scene));
      stdout.writeln(
        'SWEEP $name ${size.width}x${size.height} '
        'rss=$startRss -> ${ProcessInfo.currentRss} peak=${ProcessInfo.maxRss}',
      );
      if (style == BackgroundStyle.liquidChrome &&
          const bool.fromEnvironment('PRISM_SWEEP_INTERACTION')) {
        final scope = ProviderScope.containerOf(tester.element(find.byKey(scene)));
        final input = scope.read(backgroundInputProvider);
        final center = tester.getCenter(find.byKey(scene));
        var next = 0;
        final drag = Ticker((elapsed) {
          final t = elapsed.inMicroseconds / 1e6;
          final at = center + Offset(size.width * .31 * math.sin(t * 3), size.height * .18 * math.sin(t * 5));
          input.pointer = at;
          if (elapsed.inMilliseconds >= next) {
            input.burst(at, strength: .5);
            next += 110;
          }
        });
        drag.start();
        try {
          await wait(tester, 800);
          await binding.watchPerformance(() => wait(tester, 4000), reportKey: 'chrome_drag');
        } finally {
          drag.dispose();
          input.pointer = null;
        }
      }
      if (shots.isNotEmpty) {
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(scene),
        );
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 0.67);
          try {
            final png = (await image.toByteData(
              format: ui.ImageByteFormat.png,
            ))!;
            await File('$shots/$name.png')
                .writeAsBytes(png.buffer.asUint8List());
          } finally {
            image.dispose();
          }
        });
      }
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await wait(tester, 1000);
    stdout.writeln('SWEEP settled rss=${ProcessInfo.currentRss}');
  });

  if (const bool.fromEnvironment('PRISM_SWEEP_INTERACTION')) {
    testWidgets('picker switching and minimizing', (tester) async {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      const picker = Key('benchmark picker');
      final settings = SettingsStore(SharedPreferencesAsync());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsStoreProvider.overrideWithValue(settings),
            initialSettingsProvider.overrideWithValue(
              const AppSettings(background: BackgroundConfig(style: 'galaxy')),
            ),
            currentTrackProvider.overrideWithValue(null),
            engineStateProvider.overrideWith(
              (ref) => Stream.value(const EngineState()),
            ),
            tuningProvider.overrideWith(
              (ref) => Stream.value(const PlaybackTuning()),
            ),
          ],
          child: MaterialApp(
            theme: buildPrismTheme(
              const ThemeConfig(),
              platformBrightness: Brightness.dark,
              reduceMotion: false,
            ),
            home: const RepaintBoundary(
              key: picker,
              child: PrismBackground(
                artworkPath: null,
                child: BackgroundPage(),
              ),
            ),
          ),
        ),
      );
      await wait(tester, 1500);
      final page = tester.element(find.byType(BackgroundPage));
      final provider = ProviderScope.containerOf(page);
      final controller = provider.read(settingsProvider.notifier);
      await binding.watchPerformance(
        () => wait(tester, 1800),
        reportKey: 'picker_idle',
      );
      if (shots.isNotEmpty) {
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(picker),
        );
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 0.67);
          try {
            final png = (await image.toByteData(
              format: ui.ImageByteFormat.png,
            ))!;
            await File('$shots/picker.png')
                .writeAsBytes(png.buffer.asUint8List());
          } finally {
            image.dispose();
          }
        });
      }
      final before = ProcessInfo.currentRss;
      await binding.watchPerformance(() async {
        for (var pass = 0; pass < 3; pass++) {
          for (final name in styles) {
            if (BackgroundStyle.parse(name) == BackgroundStyle.cover) continue;
            controller.update(
              (s) => s.copyWith(background: s.background.copyWith(style: name)),
            );
            await wait(tester, 90);
          }
          await wait(tester, 1000);
          stdout.writeln(
            'SWEEP picker pass=$pass rss=${ProcessInfo.currentRss}',
          );
        }
      }, reportKey: 'picker_switch');
      stdout.writeln('SWEEP picker rss=$before -> ${ProcessInfo.currentRss}');
      if (Platform.isWindows) {
        await tester.runAsync(() async {
          await windowManager.ensureInitialized();
          await windowManager.minimize();
          try {
            await Future<void>.delayed(const Duration(seconds: 2));
            stdout.writeln('SWEEP minimized rss=${ProcessInfo.currentRss}');
          } finally {
            await windowManager.restore();
          }
        });
        await wait(tester, 600);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await wait(tester, 1000);
      expect(tester.takeException(), isNull);
    });
  }
}
