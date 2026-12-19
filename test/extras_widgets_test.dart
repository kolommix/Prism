import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:prism/core/theme/theme_builder.dart';
import 'package:prism/core/theme/theme_config.dart';
import 'package:prism/features/library/domain/track.dart';
import 'package:prism/features/lyrics/application/lyrics_providers.dart';
import 'package:prism/features/lyrics/domain/lrc.dart';
import 'package:prism/features/lyrics/presentation/lyrics_view.dart';
import 'package:prism/features/player/application/player_controller.dart';
import 'package:prism/features/player/application/player_providers.dart';
import 'package:prism/features/player/engine/playback_engine.dart';
import 'package:prism/features/stats/application/stats_providers.dart';
import 'package:prism/features/stats/domain/listening_stats.dart';
import 'package:prism/features/stats/presentation/wrapped.dart';
import 'package:prism/features/stats/domain/wrapped.dart';
import 'package:prism/features/together/presentation/together_sheet.dart';
import 'package:prism/features/visualizer/domain/spectrum.dart';
import 'package:prism/features/visualizer/presentation/visualizer.dart';
import 'package:prism/features/visualizer/presentation/visualizer_painter.dart';
import 'package:prism/core/widgets/artwork.dart';

import 'package:prism/core/widgets/ambient_backdrop.dart';
import 'package:prism/features/library/presentation/widgets/library_widgets.dart';

import 'helpers.dart';

Widget app(Widget child, List<dynamic> overrides) => ProviderScope(
      overrides: [...overrides.cast()],
      child: MaterialApp(
        theme: buildPrismTheme(const ThemeConfig(), platformBrightness: Brightness.dark, reduceMotion: false),
        home: Scaffold(body: child),
      ),
    );

final song = t(1, title: 'Song', artist: 'Band');
final playing = EngineState(playing: true, status: EngineStatus.ready, position: const Duration(seconds: 3), duration: const Duration(minutes: 3));

List<dynamic> nowPlaying(Track track) => [
      currentTrackProvider.overrideWithValue(track),
      engineStateProvider.overrideWith((ref) => Stream.value(playing)),
      tuningProvider.overrideWith((ref) => Stream.value(const PlaybackTuning())),
      isPlayingProvider.overrideWithValue(true),
    ];

void main() {
  setUp(() => SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty());
  testWidgets('Wrapped cards render and swipe through', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final now = DateTime(2026, 11, 1, 21);
    final stats = computeStats([
      for (var i = 0; i < 12; i++) PlayRecord(t(i % 3 + 1, artist: 'Artist ${i % 2}'), now.subtract(Duration(days: i)), const Duration(minutes: 3)),
    ], from: DateTime(2026, 10), to: now);
    await tester.pumpWidget(app(WrappedCards(report: WrappedReport(StatsPeriod.month, stats), autoplay: false), []));
    await tester.pumpAndSettle();
    expect(find.text('minutes'), findsOneWidget);
    expect(find.textContaining('12 plays'), findsOneWidget);
    for (final next in ['Your top song', 'Top artists', 'When you listen', 'Longest listening streak']) {
      await tester.tap(find.byIcon(Icons.chevron_right_rounded));
      await tester.pumpAndSettle();
      expect(find.text(next), findsOneWidget, reason: next);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('synced lyrics highlight the current line', (tester) async {
    final lyrics = Lyrics(lines: parseLrc('[00:01.00]first line\n[00:02.50]current line\n[00:06.00]next line'), source: 'test');
    await tester.pumpWidget(app(const LyricsView(), [
      ...nowPlaying(song),
      currentLyricsProvider.overrideWith((ref) async => lyrics),
    ]));
    // Lyrics future, engine stream, post-frame sync, then the index setState.
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('current line'), findsOneWidget);
    // The current line is the karaoke one.
    expect(find.ancestor(of: find.text('current line'), matching: find.byType(KaraokeLine)), findsOneWidget);
    expect(find.ancestor(of: find.text('next line'), matching: find.byType(KaraokeLine)), findsNothing);
  });

  testWidgets('visualizer paints the spectrum around the cover disc', (tester) async {
    final rnd = math.Random(1);
    final spectrum = Spectrum(data: Uint8List.fromList(List.generate(48 * 300, (_) => rnd.nextInt(256))), bands: 48, fps: 30);
    for (final size in const [Size(400, 300), Size(220, 500), Size(40, 40)]) {
      await tester.pumpWidget(app(SizedBox(width: size.width, height: size.height, child: const Visualizer()), [
        ...nowPlaying(song),
        spectrumProvider.overrideWith((ref, track) async => spectrum),
      ]));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
      final canvas = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is VisualizerPainter);
      expect(canvas, findsOneWidget, reason: '$size');
      // The disc stays centred on the radial bars, above the style controls.
      expect(find.byType(Artwork), findsOneWidget, reason: '$size');
      final delta = tester.getCenter(find.byType(Artwork)) - tester.getCenter(canvas);
      expect(delta.distance, lessThan(.001), reason: '$size');
      final stage = tester.getRect(find.byType(Visualizer));
      final area = tester.getRect(canvas);
      expect(area.width, stage.width);
      expect(area.top, stage.top);
      if (size.width < 180 || size.height < 120) {
        expect(area, stage);
        expect(find.byType(VisualizerPicker), findsNothing);
      } else {
        final picker = tester.getRect(find.byType(VisualizerPicker));
        expect(area.bottom, picker.top);
        expect(picker.bottom, stage.bottom);
      }
      expect(tester.takeException(), isNull, reason: '$size');
    }
  });

  test('visualizer analyser: beats send rings, levels move by real time', () async {
    // Loud bass every other 0.3 s, quiet in between: beats.
    final data = Uint8List(48 * 300);
    for (var f = 0; f < 300; f++) {
      for (var b = 0; b < 48; b++) {
        data[f * 48 + b] = (f ~/ 9).isEven && b < 6 ? 250 : 20;
      }
    }
    final spectrum = Spectrum(data: data, bands: 48, fps: 30);
    final viz = VizAnalyser();
    var rings = 0;
    for (var ms = 0; ms < 3000; ms += 16) {
      await Future<void>.delayed(const Duration(milliseconds: 16));
      viz.update(spectrum, Duration(milliseconds: ms));
      rings = math.max(rings, viz.ripples.where((r) => r >= 0).length);
    }
    expect(viz.beat.beats, greaterThan(2));
    expect(rings, greaterThan(0));
    expect(viz.spin, greaterThan(0));
    // Reduced motion: no rings, no turning.
    final still = VizAnalyser();
    for (var ms = 0; ms < 1000; ms += 16) {
      await Future<void>.delayed(const Duration(milliseconds: 16));
      still.update(spectrum, Duration(milliseconds: ms), still: true);
    }
    expect(still.ripples.every((r) => r < 0), isTrue);
    expect(still.spin, 0);
  });

  testWidgets('cover pulses with the bass while playing', (tester) async {
    // Loud lows in every frame: the cover must grow, the halo must paint.
    final data = Uint8List(48 * 300);
    for (var f = 0; f < 300; f++) {
      for (var b = 0; b < 48; b++) {
        data[f * 48 + b] = b < 6 ? 250 : 120;
      }
    }
    final spectrum = Spectrum(data: data, bands: 48, fps: 30);
    await tester.pumpWidget(app(
      const Center(child: SizedBox.square(dimension: 200, child: BeatPulse(radius: BorderRadius.zero, child: ColoredBox(color: Colors.white)))),
      [...nowPlaying(song), spectrumProvider.overrideWith((ref, track) async => spectrum)],
    ));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final scale = tester.widget<Transform>(find.descendant(of: find.byType(BeatPulse), matching: find.byType(Transform)).first);
    expect(scale.transform.getMaxScaleOnAxis(), greaterThan(1.02));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('black & white backdrop + cover card hover play', (tester) async {
    var played = 0;
    await tester.pumpWidget(app(
      AmbientBackdrop(
        artworkPath: 'does/not/exist.jpg',
        child: Center(
          child: SizedBox(
            width: 180,
            height: 240,
            child: CoverCard(title: 'Album', subtitle: 'Band', onTap: () {}, onPlay: () => played++),
          ),
        ),
      ),
      const [],
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
    expect(find.text('Album'), findsOneWidget);
    // Play button only reacts while hovered.
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: tester.getCenter(find.byType(CoverCard)));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.play_arrow_rounded));
    await tester.pumpAndSettle();
    expect(played, 1);
    expect(tester.takeException(), isNull);
    await gesture.removePointer();
  });

  testWidgets('listen-together sheet offers host and join', (tester) async {
    await tester.pumpWidget(app(Builder(builder: (context) {
      return TextButton(onPressed: () => showTogetherSheet(context), child: const Text('open'));
    }), const []));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Start a session'), findsOneWidget);
    expect(find.text('Join'), findsOneWidget);
  });
}
