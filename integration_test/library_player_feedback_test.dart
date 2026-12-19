import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:prism/features/library/presentation/library_page.dart';
import 'package:prism/features/lyrics/application/lyrics_filler.dart';
import 'package:prism/features/player/presentation/now_playing_page.dart';
import 'package:prism/l10n/l10n.dart';

import '../test/feedback_fixture.dart';

class _NewSongs extends LyricsFiller {
  @override
  LyricsFillState build() => const LyricsFillState(offered: 12);
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const profile = bool.fromEnvironment('PRISM_PLAYER_PROFILE');
  if (profile) binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  testWidgets('browse the library and switch visualizers inside the full player', (tester) async {
    final fixture = FeedbackFixture();
    addTearDown(fixture.player.dispose);
    final folder = Directory(profile ? 'build/player-profile' : 'build/player-review')..createSync(recursive: true);
    final capture = GlobalKey();
    Future<void> wait([int n = 16]) async {
      for (var i = 0; i < n; i++) {
        await tester.pump(const Duration(milliseconds: 35));
      }
      expect(tester.takeException(), isNull);
    }

    Future<void> open(Size size, Widget child, {String locale = 'ru', bool mono = false, bool playing = false}) async {
      await tester.pumpWidget(const SizedBox.shrink());
      setAppLocale(Locale(locale));
      await tester.pumpWidget(
        fixture.app(
          FittedBox(
            fit: BoxFit.contain,
            child: SizedBox.fromSize(
              size: size,
              child: MediaQuery(
                data: MediaQueryData(size: size),
                child: RepaintBoundary(
                  key: capture,
                  child: Builder(
                    builder: (context) => ColoredBox(color: Theme.of(context).colorScheme.surface, child: child),
                  ),
                ),
              ),
            ),
          ),
          mono: mono,
          playing: playing,
        ),
      );
      await wait();
    }

    Future<void> shot(String name) async {
      await wait();
      final boundary = capture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage();
        try {
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('${folder.path}/$name.png').writeAsBytes(data!.buffer.asUint8List());
        } finally {
          image.dispose();
        }
      });
    }

    Future<void> tap(String key) async {
      await tester.tap(find.byKey(ValueKey(key)));
      await wait(6);
    }

    await open(const Size(1080, 732), const LibraryPage());
    await shot('library');
    await tap('songs-favorites');
    await shot('favorites');
    await open(const Size(360, 740), const LibraryPage());
    await shot('phone');
    final bounds = tester.getRect(find.byKey(const ValueKey('songs-scroll-rail')));
    final pointer = await tester.startGesture(Offset(bounds.center.dx, bounds.top + 10));
    await wait(4);
    await pointer.moveTo(Offset(bounds.center.dx, bounds.top + bounds.height * .69));
    await shot('scroll');
    if (profile) {
      await binding.watchPerformance(() async {
        for (var i = 1; i <= 120; i++) {
          final fraction = .69 - .62 * (i < 60 ? i : 120 - i) / 60;
          await pointer.moveTo(Offset(bounds.center.dx, bounds.top + bounds.height * fraction));
          await tester.pump(const Duration(milliseconds: 16));
        }
      }, reportKey: 'song-scroll');
    }
    await pointer.up();
    await tap('songs-frequent');
    await shot('frequent');
    await open(
      const Size(344, 740),
      ProviderScope(overrides: [lyricsFillerProvider.overrideWith(_NewSongs.new)], child: const LibraryPage()),
    );
    expect(find.byKey(const ValueKey('lyrics-find-added')).hitTestable(), findsOneWidget);
    await shot('lyrics');
    await tester.tap(find.byTooltip(l10n.close));
    await wait();
    expect(find.byKey(const ValueKey('lyrics-find-added')), findsNothing);
    await open(const Size(382, 826), const NowPlayingPage(), playing: true);
    await tester.tap(find.text(l10n.visualizer));
    await wait();
    if (profile) {
      for (var i = 0; i < 10; i++) {
        for (final mode in ['wave', 'spectrum', 'vinyl']) {
          await tap('viz-$mode');
        }
        debugPrint('Visualizer round ${i + 1}, RSS ${ProcessInfo.currentRss ~/ (1024 * 1024)} MiB');
      }
    }
    for (final mode in ['vinyl', 'spectrum', 'wave']) {
      await tap('viz-$mode');
      if (profile) {
        await binding.watchPerformance(() async {
          final elapsed = Stopwatch()..start();
          while (elapsed.elapsedMilliseconds < 2400) {
            await tester.pump(const Duration(milliseconds: 16));
          }
        }, reportKey: mode);
      }
      await shot(mode);
    }
    await open(const Size(350, 740), const LibraryPage(), mono: true, locale: 'en');
    await shot('mono');
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });
}
