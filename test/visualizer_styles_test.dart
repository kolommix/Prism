import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism/features/library/application/library_providers.dart';
import 'package:prism/features/library/domain/track.dart';
import 'package:prism/features/online/application/online_providers.dart';
import 'package:prism/features/online/data/stream_cache.dart';
import 'package:prism/features/settings/application/settings_controller.dart';
import 'package:prism/features/settings/domain/app_settings.dart';
import 'package:prism/features/visualizer/data/spectrum_service.dart';
import 'package:prism/features/visualizer/domain/spectrum.dart';
import 'package:prism/features/visualizer/presentation/visualizer.dart';
import 'package:prism/features/visualizer/presentation/visualizer_painter.dart';
import 'package:prism/l10n/l10n.dart';

import 'feedback_fixture.dart';

class _Recorder extends SpectrumService {
  _Recorder(Directory dir) : super(ffmpeg: null, cacheDir: dir);
  final calls = <Track>[];

  @override
  Future<Spectrum?> spectrumFor(Track t) async {
    calls.add(t);
    return null;
  }
}

void main() {
  test('only a published offline copy is analysed and its last-played date is untouched', () async {
    final dir = await Directory.systemTemp.createTemp('prism_viz');
    addTearDown(() => dir.delete(recursive: true));
    final service = _Recorder(dir);
    final cache = StreamCache(dir);
    const song = Track(id: 5, sourceId: 'demo', title: 'Test', uri: 'demo://song/5');
    final key = StreamCache.keyFor(song.sourceId, song.uri);
    final file = await File('${dir.path}/$key.m4a').writeAsString('complete');
    await file.setLastModified(DateTime(2010));
    final modified = await file.lastModified();
    final c = ProviderContainer(
      overrides: [
        offlineFileKeysProvider.overrideWith((ref) => cache.watchKeys()),
        streamCacheProvider.overrideWithValue(cache),
        spectrumServiceProvider.overrideWith((ref) async => service),
      ],
    );
    addTearDown(c.dispose);
    c.listen(offlineFileKeysProvider, (_, _) {}, fireImmediately: true);
    const limit = Duration(seconds: 5);
    expect(await c.read(offlineFileKeysProvider.future).timeout(limit), contains(key));
    final openPlayer = c.listen(spectrumProvider(song), (_, _) {});
    await c.read(spectrumProvider(song).future).timeout(limit);
    expect(c.exists(spectrumProvider(song)), isTrue);
    openPlayer.close();
    await c.pump();
    expect(c.exists(spectrumProvider(song)), isFalse, reason: 'release FFT memory when leaving a song');
    await c.read(spectrumProvider(song.copyWith(uri: 'demo://song/6')).future).timeout(limit);
    expect(service.calls.single.sourceId, 'local');
    expect(await FileSystemEntity.identical(service.calls.single.uri, file.path), isTrue);
    expect(await file.lastModified(), modified);
    expect(song.sourceId, 'demo');
  });

  test('legacy settings, unknown modes and JSON roundtrip', () {
    expect(AppSettings.fromJson({}).visualizerStyle, 'vinyl');
    expect(VisualizerStyle.parse('deleted'), VisualizerStyle.vinyl);
    for (final style in VisualizerStyle.values) {
      final s = AppSettings(visualizerStyle: style.name, lyricsForNewTracks: true);
      final read = AppSettings.fromJson(s.toJson());
      expect(read.visualizerStyle, style.name);
      expect(read.lyricsForNewTracks, isTrue);
    }
  });

  test('all three modes paint distinct music frames, including a still in power saving', () async {
    final fixture = FeedbackFixture();
    addTearDown(fixture.player.dispose);
    final viz = VizAnalyser()..update(fixture.spectrum, Duration.zero, still: true);
    addTearDown(viz.dispose);
    expect(viz.phase, 0);
    for (final low in [false, true]) {
      final coverage = <int>{};
      for (final style in VisualizerStyle.values) {
        final recorder = ui.PictureRecorder();
        final painter = VisualizerPainter(viz: viz, ink: Colors.white, led: Colors.orange, lowPower: low, style: style);
        painter.paint(Canvas(recorder), const Size(420, 260));
        final picture = recorder.endRecording();
        final image = await picture.toImage(420, 260);
        final data = (await image.toByteData())!.buffer.asUint8List();
        var count = 0;
        for (var i = 3; i < data.length; i += 4) {
          if (data[i] > 35) count++;
        }
        expect(count, greaterThan(800), reason: style.name);
        coverage.add(count);
        image.dispose();
        picture.dispose();
      }
      expect(coverage, hasLength(3));
    }
  });

  testWidgets('a compact player switches all views and remembers the selection', (tester) async {
    final fixture = FeedbackFixture();
    addTearDown(fixture.player.dispose);
    setAppLocale(const Locale('ru'));
    addTearDown(() => setAppLocale(const Locale('en')));
    await tester.pumpWidget(
      fixture.app(
        const Scaffold(
          body: Center(child: SizedBox(width: 264, height: 224, child: Visualizer())),
        ),
        scale: 1.35,
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(tester.element(find.byType(Visualizer)));
    for (final mode in ['wave', 'vinyl', 'spectrum']) {
      await tester.tap(find.byKey(ValueKey('viz-$mode')));
      await tester.pumpAndSettle();
      expect(container.read(settingsProvider).visualizerStyle, mode);
      final canvas = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is VisualizerPainter);
      expect(tester.getSize(canvas).width, 264, reason: 'Wave and radial bars need the entire stage');
      expect(tester.takeException(), isNull);
    }
    expect((await fixture.store.load()).visualizerStyle, 'spectrum');
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
