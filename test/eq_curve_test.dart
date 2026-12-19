import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism/core/theme/theme_builder.dart';
import 'package:prism/core/theme/theme_config.dart';
import 'package:prism/features/audio_fx/domain/eq_math.dart';
import 'package:prism/features/audio_fx/domain/eq_settings.dart';
import 'package:prism/features/audio_fx/presentation/eq_response_curve.dart';

const screenshot = EqSettings(
  enabled: true,
  gainsDb: [0, 0, 0, 12, -12, 0, 0, 0, 0, 0],
);

Widget plot(EqSettings settings, {void Function(int, double)? change}) =>
    MaterialApp(
      theme: buildPrismTheme(
        prismTheme,
        platformBrightness: Brightness.dark,
        reduceMotion: false,
      ),
      home: Scaffold(
        body: SizedBox(
          width: 680,
          child: EqResponseCurve(settings: settings, onBandChanged: change),
        ),
      ),
    );

List<Offset> paintedHandles(WidgetTester tester) {
  final render = tester.renderObject(
    find
        .descendant(
          of: find.byType(EqResponseCurve),
          matching: find.byType(CustomPaint),
        )
        .last,
  );
  final centers = <Offset>[];
  Path? path;
  expect(
    render,
    paints..everything((method, args) {
      if (method == #drawPath &&
          (args[1] as Paint).style == PaintingStyle.stroke) {
        path = args.first as Path;
      }
      if (method == #drawCircle && args[1] == 7.0) {
        centers.add(args[0] as Offset);
      }
      return true;
    }),
  );
  expect(centers, hasLength(10));
  final metric = path!.computeMetrics().single;
  final line = [
    for (double d = 0; d < metric.length; d += 0.4)
      metric.getTangentForOffset(d)!.position,
  ];
  for (final c in centers) {
    expect(
      line.any((p) => (p - c).distance < 0.4),
      isTrue,
      reason: 'Handle outside path at $c',
    );
    expect(c.dy, inInclusiveRange(7, 219));
  }
  return centers;
}

void main() {
  testWidgets(
    'adjacent 250 and 500 Hz handles sit on their combined response',
    (tester) async {
      await tester.pumpWidget(plot(screenshot));
      final centers = paintedHandles(tester);
      for (final (i, f) in eqBandFrequencies.indexed) {
        final center = Offset(
          math.log(f / 20) / math.log(1000) * 680,
          113 * (1 - eqResponseDb(screenshot, f) / 15),
        );
        expect(
          (centers[i] - center).distance,
          lessThan(0.001),
          reason: '$f Hz',
        );
      }
    },
  );

  testWidgets(
    'handles follow the line through boost, preamp, transitions and bypass',
    (tester) async {
      await tester.pumpWidget(plot(screenshot));
      await tester.pumpWidget(
        plot(screenshot.withBand(0, 12).copyWith(bassBoost: 1, preampDb: 6)),
      );
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 90));
        paintedHandles(tester);
      }
      await tester.pumpWidget(plot(screenshot.copyWith(enabled: false)));
      await tester.pumpAndSettle();
      expect(
        paintedHandles(tester).every((p) => (p.dy - 113).abs() < 0.001),
        isTrue,
      );
    },
  );

  testWidgets('drag preserves the starting gain with nonzero preamp', (
    tester,
  ) async {
    final changes = <(int, double)>[];
    await tester.pumpWidget(
      plot(
        const EqSettings(enabled: true, preampDb: -8),
        change: (i, db) => changes.add((i, db)),
      ),
    );
    final start = paintedHandles(tester)[3];
    final gesture = await tester.startGesture(start);
    await gesture.moveBy(const Offset(0, -30));
    await gesture.moveBy(const Offset(0, -15));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(changes.last, (3, 6.0));
  });
}
