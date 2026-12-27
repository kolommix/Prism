import 'dart:io';

import 'lan_sync.dart';

/// The scanned text is never dispatched as a URL. Only a fixed-format
/// invitation on the local network can produce a pairing request.
class DeviceInvite {
  const DeviceInvite(this.ip, this.digest, this.pin);
  final String ip, digest, pin;
  String get fingerprint => lanFingerprint(digest);
  String encode() => 'PRISM:1:$ip:$digest:$pin';

  static DeviceInvite? parse(String text) {
    if (text.length > 100) return null;
    final match = RegExp(r'^PRISM:1:([0-9.]{7,15}):([a-f0-9]{64}):([0-9]{8})$').firstMatch(text);
    if (match == null || match.end != text.length) return null;
    final ip = InternetAddress.tryParse(match[1]!);
    if (ip == null || ip.address != match[1] || !isPrivateAddress(ip)) return null;
    return DeviceInvite(ip.address, match[2]!, match[3]!);
  }
}
