import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism/core/theme/theme_builder.dart';
import 'package:prism/core/theme/theme_config.dart';
import 'package:prism/features/editor/application/editor_controller.dart';
import 'package:prism/features/editor/data/peak_cache.dart';
import 'package:prism/features/editor/domain/audio_analysis.dart';
import 'package:prism/features/editor/domain/timeline.dart';
import 'package:prism/features/editor/domain/edit_decision_list.dart';
import 'package:prism/features/editor/presentation/editor_page.dart';
import 'package:prism/features/library/domain/track.dart';

class SampleEditor extends EditorController {
  SampleEditor({this.segments = false}) : super(1);
  final bool segments;
  @override
  EditorState build() {
    const d = Duration(minutes: 3, seconds: 42);
    final random = Random(42);
    final peaks = Uint8List.fromList(
      List.generate(44400, (i) => (220 * sin(i / 4200).abs() * (.4 + random.nextDouble() * .6) * (.75 + .25 * cos(i / 65))).round()),
    );
    final edits = segments
        ? const [EditOp.split(atMs: 48000), EditOp.split(atMs: 96000), EditOp.gain(startMs: 48000, endMs: 96000, db: -4)]
        : const <EditOp>[];
    return EditorState(
      history: EditHistory.of(edits),
      track: const Track(id: 1, uri: 'sample.wav', title: 'Night Train', artist: 'North Station'),
      sourceDuration: d,
      timeline: Timeline.fromOps(d, edits),
      analysis: AudioAnalysis(pyramid: PeakPyramid(200, peaks), beats: const [], silences: const []),
      cursor: const Duration(seconds: 78),
      selA: const Duration(seconds: 48),
      selB: const Duration(seconds: 96),
    );
  }

  @override
  void setView(Duration start, Duration length) {}
  @override
  Future<void> refineSelection() async {}
  @override
  Future<void> seekPreview(Duration out) async {
    state = state.copyWith(cursor: out);
  }
}

Widget sampleEditor(SampleEditor editor, {bool repeat = false}) => ProviderScope(
  overrides: [editorControllerProvider(1).overrideWith(() => repeat ? SampleEditor(segments: true) : editor)],
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: buildPrismTheme(const ThemeConfig(), platformBrightness: Brightness.dark, reduceMotion: true),
    home: Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const EditorPage(trackId: 1))),
          child: const Text('Open'),
        ),
      ),
    ),
  ),
);
