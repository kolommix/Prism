import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism/core/theme/theme_builder.dart';
import 'package:prism/core/theme/theme_config.dart';
import 'package:prism/features/desktop/presentation/mini_overlay.dart';
import 'package:prism/features/library/domain/track.dart';
import 'package:prism/features/player/application/player_controller.dart';
import 'package:prism/features/player/application/player_providers.dart';
import 'package:prism/features/player/engine/playback_engine.dart';
import 'package:prism/features/visualizer/presentation/visualizer.dart';

import 'player_controller_test.dart' show FakeEngine, MemoryStore;

const playing = EngineState(
  playing: true,
  status: EngineStatus.ready,
  position: Duration(seconds: 3),
  duration: Duration(minutes: 3),
);

List<dynamic> overrides([Track? track]) => [
      playerControllerProvider.overrideWithValue(PlayerController(engine: FakeEngine(), store: MemoryStore())),
      currentTrackProvider.overrideWithValue(track),
      engineStateProvider.overrideWith((ref) => Stream.value(playing)),
      isPlayingProvider.overrideWithValue(true),
      spectrumProvider.overrideWith((ref, track) async => null),
    ];

Widget app([Track? track]) => ProviderScope(
      overrides: [...overrides(track).cast()],
      child: MaterialApp(
        theme: buildPrismTheme(const ThemeConfig(), platformBrightness: Brightness.dark, reduceMotion: false),
        home: const SizedBox.shrink(),
        // The app builds the mini player in MaterialApp.builder, next to the
        // router, so the router's Overlay is not above it.
        builder: (context, child) => Stack(children: [child!, const Positioned.fill(child: MiniOverlayHost())]),
      ),
    );

void main() {
  testWidgets('all three layouts fit the minimum Windows mini size', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320,104));
    addTearDown(()=>tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(app(Track(id:1,uri:'song.mp3',title:'Очень длинное название песни '*4,
      artist:'Artist & Another Artist feat. Other',durationMs:180000)));
    for (final icon in [Icons.timer_outlined,Icons.graphic_eq_rounded,Icons.album_outlined]) {
      await tester.tap(find.byIcon(icon));
      await tester.pump(const Duration(milliseconds:500));
      expect(tester.takeException(),isNull);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('the mini player renders outside the router Overlay', (tester) async {
    await tester.pumpWidget(app());
    await tester.pump(const Duration(milliseconds: 200));
    // A Tooltip without an Overlay above it fails the frame with
    // "No Overlay widget found" (seen in the error log in mini mode).
    expect(tester.takeException(), isNull);
    expect(find.byType(MiniOverlay), findsOneWidget);
  });

  testWidgets('the mini player can leave mini mode', (tester) async {
    await tester.pumpWidget(app());
    await tester.pump();
    expect(find.byIcon(Icons.open_in_full_rounded), findsOneWidget);
    await tester.tap(find.byIcon(Icons.open_in_full_rounded));
    // The tap arms double-tap timers; let them run out before the test ends.
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });
}
