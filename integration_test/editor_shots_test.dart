// ignore_for_file: invalid_use_of_protected_member
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:prism/l10n/l10n.dart';
import 'package:window_manager/window_manager.dart';

import '../test/editor_fixture.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Editor window sizes', (tester) async {
    await windowManager.ensureInitialized();
    setAppLocale(const Locale('ru'));
    await tester.pumpWidget(sampleEditor(SampleEditor(), repeat: true));
    const out = String.fromEnvironment('SHOTS', defaultValue: 'build/editor-shots');
    await Directory(out).create(recursive: true);
    final samples = <int>[];
    for (var i = 0; i < 10; i++) {
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(l10n.edExit));
      await tester.pumpAndSettle();
      expect(find.text('Open'), findsOneWidget);
      samples.add(ProcessInfo.currentRss);
    }
    await File('$out/rss.txt').writeAsString(samples.join(', '));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    for (final size in [const Size(1240, 760), const Size(410, 800)]) {
      await windowManager.setSize(size);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      final view = tester.binding.renderViews.first;
      final img = await (view.layer! as OffsetLayer).toImage(Offset.zero & view.size);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      await File('$out/editor-${size.width.toInt()}.png').writeAsBytes(data!.buffer.asUint8List());
      img.dispose();
      if (size.width > 900) {
        await tester.tap(find.text(l10n.edTabSegment));
        await tester.pumpAndSettle();
        final inspector = await (view.layer! as OffsetLayer).toImage(Offset.zero & view.size);
        final png = await inspector.toByteData(format: ui.ImageByteFormat.png);
        await File('$out/editor-inspector.png').writeAsBytes(png!.buffer.asUint8List());
        inspector.dispose();
        await tester.tap(find.text(l10n.edTabEdit));
        await tester.pumpAndSettle();
      }
    }
  });
}
