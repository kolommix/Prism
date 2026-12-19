import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:prism/core/theme/theme_builder.dart';
import 'package:prism/core/theme/theme_config.dart';
import 'package:prism/features/background/domain/background_config.dart';
import 'package:prism/features/background/presentation/background_page.dart';
import 'package:prism/features/background/presentation/live_background.dart';
import 'package:prism/features/background/presentation/prism_background.dart';
import 'package:prism/features/player/application/player_controller.dart';
import 'package:prism/features/player/application/player_providers.dart';
import 'package:prism/features/player/engine/playback_engine.dart';
import 'package:prism/features/settings/application/settings_controller.dart';
import 'package:prism/features/settings/data/settings_store.dart';
import 'package:prism/features/settings/domain/app_settings.dart';
import 'package:prism/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// Real shaders and glyphs on Windows, with no user library or persisted settings.
/// Set --dart-define=PRISM_POSTERS=true to export mobile gallery frames to
/// build/background-review/posters for encoding with tool/background_posters.ps1.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const output = 'build/background-review';

  Future<void> save(ui.Image image, String name) async {
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final file = File('$output/$name.png');
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  }

  if (const bool.fromEnvironment('PRISM_POSTERS')) {
    testWidgets('export the default scenes on the Windows rasterizer', (tester) async {
      final theme = buildPrismTheme(prismTheme, platformBrightness: Brightness.dark, reduceMotion: false);
      await tester.runAsync(() async {
        for (final group in BackgroundCollection.values) {
          for (final style in group.styles) {
            for (final lang in style.showsLyrics ? ['en', 'ru'] : ['en']) {
              setAppLocale(Locale(lang));
              final params = BackgroundConfig.defaultsFor(style);
              final image = await renderBackgroundPoster(
                style,
                params,
                params.followTheme ? theme.colorScheme.primary : Color(params.color),
                params.followTheme ? theme.colorScheme.tertiary : Color(params.accent),
                song: style.showsLyrics ? demoBackgroundSong(theme.textTheme.titleLarge?.fontFamily) : null,
              );
              final filename = backgroundPosterAsset(style).split('/').last.split('.').first;
              await save(image, 'posters/$filename');
            }
          }
        }
      });
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('browse, tune and expand real backgrounds', (tester) async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    final prefs = SettingsStore(SharedPreferencesAsync());
    final key = GlobalKey();

    Future<void> open(Size size, String lang, BackgroundStyle style, {bool mono = false}) async {
      setAppLocale(Locale(lang));
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            settingsStoreProvider.overrideWithValue(prefs),
            initialSettingsProvider.overrideWithValue(AppSettings(background: BackgroundConfig(style: style.name))),
            currentTrackProvider.overrideWithValue(null),
            engineStateProvider.overrideWith((ref) => Stream.value(const EngineState())),
            tuningProvider.overrideWith((ref) => Stream.value(const PlaybackTuning())),
          ],
          child: MaterialApp(
            theme: buildPrismTheme(
              mono ? const ThemeConfig() : prismTheme,
              platformBrightness: Brightness.dark,
              reduceMotion: false,
            ),
            home: FittedBox(
              fit: BoxFit.contain,
              child: SizedBox.fromSize(
                size: size,
                child: MediaQuery(
                  data: MediaQueryData(size: size),
                  child: RepaintBoundary(
                    key: key,
                    child: const PrismBackground(artworkPath: null, child: BackgroundPage()),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    Future<void> shot(String name) async {
      for (var i = 0; i < 22; i++) {
        await tester.pump(const Duration(milliseconds: 36));
      }
      expect(tester.takeException(), isNull);
      final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async => save(await boundary.toImage(), name));
    }

    await open(const Size(1320, 810), 'en', BackgroundStyle.afterglow);
    await shot('desktop');
    for (final collection in BackgroundCollection.values) {
      await tester.tap(find.byKey(ValueKey('bg-filter-${collection.name}')));
      await tester.pump();
      await tester.tap(find.byKey(ValueKey(collection.styles.first)));
      await shot(collection.name);
    }
    await tester.tap(find.byIcon(Icons.fullscreen_rounded));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pump(const Duration(milliseconds: 400));
    await open(const Size(1180, 760), 'ru', BackgroundStyle.asciiSmoke, mono: true);
    await tester.tap(find.byKey(const ValueKey('bg-filter-digital')));
    await shot('mono');
    await open(const Size(1060, 700), 'ru', BackgroundStyle.cover);
    await shot('cover');
    await open(const Size(360, 740), 'ru', BackgroundStyle.silk);
    await shot('compact');
    await tester.tap(find.byIcon(Icons.tune_rounded));
    await shot('compact-editor');
    await open(const Size(1320, 810), 'ru', BackgroundStyle.afterglow);
    await shot('desktop-ru');
    await tester.tap(find.byKey(const ValueKey('bg-filter-digital')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey(BackgroundStyle.lyrics)));
    await shot('lyrics-ru');
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });
}
