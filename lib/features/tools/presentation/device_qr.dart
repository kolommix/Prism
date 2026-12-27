import 'package:flutter/material.dart';
import 'package:qr/qr.dart';

import '../../../l10n/l10n.dart';
import '../data/device_invite.dart';

class DeviceQr extends StatelessWidget {
  const DeviceQr(this.invite, {super.key});
  final DeviceInvite invite;

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: l10n.deviceShow,
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 264),
        child: AspectRatio(
          aspectRatio: 1,
          child: RepaintBoundary(child: CustomPaint(painter: _CodePainter(invite.encode()))),
        ),
      ),
    ),
  );
}

class _CodePainter extends CustomPainter {
  _CodePainter(this.data);
  final String data;
  late final code = QrImage(QrCode.fromData(data: data, errorCorrectLevel: QrErrorCorrectLevel.M));

  @override
  void paint(Canvas canvas, Size size) {
    final count = code.moduleCount;
    final cell = size.shortestSide / (count + 8);
    final ink = Paint()..isAntiAlias = false;
    canvas.drawRect(Offset.zero & size, ink..color = Colors.white);
    ink.color = Colors.black;
    for (var y = 0; y < count; y++) {
      for (var x = 0; x < count; x++) {
        if (code.isDark(y, x)) canvas.drawRect(Rect.fromLTWH((4 + x) * cell, (4 + y) * cell, cell, cell), ink);
      }
    }
  }

  @override
  bool shouldRepaint(_CodePainter oldDelegate) => oldDelegate.data != data;
}
