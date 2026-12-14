import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism/core/db/app_database.dart';
import 'package:prism/core/providers.dart';
import 'package:prism/features/editor/application/editor_controller.dart';
import 'package:prism/features/editor/domain/edit_decision_list.dart';
import 'package:prism/features/editor/presentation/edit_waveform.dart';
import 'package:prism/features/editor/presentation/segment_panels.dart';
import 'package:prism/features/player/application/player_controller.dart';
import 'package:prism/features/player/application/player_providers.dart';
import 'package:prism/l10n/l10n.dart';

import 'editor_fixture.dart';
import 'library_test.dart' show row;
import 'player_controller_test.dart' show FakeEngine, MemoryStore;
import 'helpers.dart';

class _Loading extends SampleEditor {
  @override
  EditorState build() => const EditorState();
}

class _Busy extends SampleEditor {
  @override
  EditorState build() => super.build().copyWith(busy: 'Exporting');
}

void main() {
  Future<void> open(WidgetTester t, SampleEditor editor, Size size) async {
    await t.binding.setSurfaceSize(size);
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(sampleEditor(editor));
    await t.tap(find.text('Open'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
  }

  for (final size in [const Size(320, 568), const Size(390, 820), const Size(760, 360), const Size(1200, 760)]) {
    testWidgets('editor layout and back $size', (tester) async {
      await open(tester, SampleEditor(), size);
      expect(find.byType(EditWaveform), findsOneWidget);
      expect(find.byKey(const Key('editor-exit')), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Open'), findsOneWidget);
    });
  }
  testWidgets('Escape while loading', (tester) async {
    await open(tester, _Loading(), const Size(360, 640));
    expect(find.text(l10n.readingWaveform), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);
  });
  testWidgets('cursor, selection, zoom, export and exit', (tester) async {
    await open(tester, SampleEditor(), const Size(1160, 740));
    final wave = find.byType(EditWaveform);
    final rect = tester.getRect(wave);
    await tester.tapAt(rect.center);
    await tester.pumpAndSettle(const Duration(milliseconds: 400));
    expect(tester.widget<EditWaveform>(wave).cursor.inSeconds, 111);
    expect(tester.widget<EditWaveform>(wave).selection, isNull);
    await tester.dragFrom(rect.center, const Offset(135, 0));
    await tester.pumpAndSettle();
    final range = tester.widget<EditWaveform>(wave).selection;
    expect(range, isNotNull);
    await tester.tap(find.byTooltip(l10n.edZoomIn));
    await tester.pumpAndSettle();
    expect(tester.widget<EditWaveform>(wave).selection, range);
    expect(find.byType(WaveOverview), findsOneWidget);
    await tester.tap(find.text(l10n.edExport));
    await tester.pumpAndSettle();
    expect(find.text(l10n.edAdvanced), findsOneWidget);
    await tester.tap(find.text(l10n.edOverwrite));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.edReplace));
    await tester.pumpAndSettle();
    expect(find.text(l10n.edReplaceAsk), findsOneWidget);
    await tester.tap(find.text(l10n.cancel).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.cancel));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('editor-exit')));
    await tester.pumpAndSettle();
    expect(find.text('Open'), findsOneWidget);
  });
  testWidgets('pinch does not replace a selection', (tester) async {
    await open(tester, SampleEditor(), const Size(390, 800));
    final wave = find.byType(EditWaveform);
    final center = tester.getCenter(wave);
    final initial = tester.widget<EditWaveform>(wave);
    final a = await tester.startGesture(center - const Offset(45, 0), pointer: 1);
    final b = await tester.startGesture(center + const Offset(45, 0), pointer: 2);
    for (var i = 0; i < 5; i++) {
      await a.moveBy(const Offset(-12, 0));
      await b.moveBy(const Offset(12, 0));
      await tester.pump();
    }
    await a.up();
    await b.moveBy(const Offset(22, 0));
    await b.up();
    await tester.pumpAndSettle();
    expect(tester.widget<EditWaveform>(wave).selection, initial.selection);
    expect(tester.widget<EditWaveform>(wave).view.length, lessThan(initial.view.length));
  });

  testWidgets('busy exit asks first and can be declined', (tester) async {
    await open(tester, _Busy(), const Size(390, 800));
    await tester.tap(find.byKey(const Key('editor-exit')));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(l10n.edAbort), findsOneWidget);
    await tester.tap(find.text(l10n.edStay));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Exporting'), findsOneWidget);
  });

  testWidgets('one slider drag commits once', (tester) async {
    final values = <double>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LiveSlider(label: 'Gain', value: 0, min: -10, max: 10, format: (v) => '$v', onCommit: values.add),
        ),
      ),
    );
    final g = await tester.startGesture(tester.getCenter(find.byType(Slider)));
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(12, 0));
      await tester.pump();
    }
    expect(values, isEmpty);
    await g.up();
    expect(values, hasLength(1));
  });
  test('history survives database restart, rapid A/B yields to main controls', () async {
    final dir = await Directory.systemTemp.createTemp('prism-session');
    final file = File('${dir.path}/test.db');
    addTearDown(() => dir.delete(recursive: true));
    final main = PlayerController(engine: FakeEngine(), store: MemoryStore());
    await main.playTracks([t(1)]);
    for (var i = 0; i < 3; i++) {
      final db = AppDatabase(NativeDatabase(file));
      if (i == 0) await db.into(db.tracks).insert(row('demo.wav', 'Demo').copyWith(durationMs: const Value(60000)));
      final engine = FakeEngine();
      final editor = EditorController(1, createPreview: () => engine);
      final provider = editorControllerProvider(1);
      final c = ProviderContainer(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          artworkDirProvider.overrideWithValue(dir),
          playerControllerProvider.overrideWithValue(main),
          provider.overrideWith(() => editor),
        ],
      );
      c.listen(provider, (_, _) {});
      for (var n = 0; n < 100 && !c.read(provider).ready; n++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(c.read(provider).ready, isTrue, reason: c.read(provider).error);
      if (i == 0) {
        editor.apply(const EditOp.split(atMs: 10000));
        editor.apply(const EditOp.cut(startMs: 0, endMs: 10000));
        editor.undo();
        editor.setCursor(const Duration(seconds: 16));
        editor.setView(const Duration(seconds: 10), const Duration(seconds: 18));
      } else {
        if (i == 1) {
          expect(c.read(provider).timeline!.segments, hasLength(2));
          expect(c.read(provider).restoredViewLength.inSeconds, 18);
          expect(c.read(provider).cursor.inSeconds, 16);
          editor.redo();
        }
        expect(c.read(provider).timeline!.duration.inSeconds, 50);
        await editor.seekPreview(const Duration(seconds: 16));
        await editor.togglePreview();
        expect(main.state.playing, isFalse);
        await Future.wait([editor.setPreviewB(false), editor.setPreviewB(true), editor.setPreviewB(false)]);
        expect(engine.loadedAt!.inMilliseconds, closeTo(26000, 250));
        await editor.setPreviewB(true);
        expect(engine.loadedAt!.inMilliseconds, closeTo(16000, 250));
        if (i == 2) await main.pause();
      }
      expect(await editor.prepareExit(), isTrue);
      c.dispose();
      await pumpEventQueue();
      expect(main.state.playing, i != 2);
      await db.close();
    }
    await main.dispose();
  });
}
