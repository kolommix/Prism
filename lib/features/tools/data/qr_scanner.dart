import 'dart:io';

import 'package:flutter/services.dart';

import '../../../core/platform/android_permissions.dart';
import '../../../l10n/l10n.dart';

class QrCameraDenied implements Exception {
  const QrCameraDenied();
}

/// Read a QR code as text. The pairing dialog validates the result before
/// connecting. A scan never opens links, saves pictures or logs the payload.
Future<String?> scanDeviceQr(String prompt) async {
  if (!Platform.isAndroid) throw UnsupportedError('Android only');
  if (!await AndroidPermissions.requestCamera()) throw const QrCameraDenied();
  return const MethodChannel('prism/deviceQr').invokeMethod<String>('scan', {'prompt': prompt, 'cancel': l10n.cancel});
}
