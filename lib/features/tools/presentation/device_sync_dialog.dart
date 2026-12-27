import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/l10n.dart';
import '../../../core/theme/prism_theme_extensions.dart';
import '../data/device_invite.dart';
import '../data/qr_scanner.dart';
import '../data/device_link.dart';
import '../data/lan_sync.dart';
import '../data/library_sync.dart';
import '../data/sync_engine.dart';
import 'sync_dialog.dart';
import 'device_qr.dart';
import 'pc_remote_page.dart';

/// Kept above the link field so users can find pairing without expanding
/// accounts, opening a backup or already having a song in their library.
class DeviceHubButton extends ConsumerWidget {
  const DeviceHubButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final link = ref.watch(deviceLinkProvider);
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: link,
      builder: (context, _) {
        final shortcut = link.paired && !link.paused && !link.server;
        final status = !link.paired
            ? l10n.deviceHint
            : link.paused
            ? l10n.paused2
            : link.busy
            ? l10n.deviceSyncing
            : link.error != null
            ? l10n.deviceWaiting
            : l10n.devicePaired;
        return Material(
          color: theme.colorScheme.primary.withValues(alpha: .10),
          borderRadius: context.shape.medium,
          clipBehavior: Clip.antiAlias,
          child: Row(
            children: [
              Expanded(
                child: InkWell(
                  key: const ValueKey('import-devices'),
                  onTap: () => showDialog<void>(context: context, builder: (_) => const DeviceSyncDialog()),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Icon(Icons.devices_rounded, color: theme.colorScheme.primary),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(l10n.deviceHub, style: theme.textTheme.titleMedium),
                              Text(
                                status,
                                style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded),
                      ],
                    ),
                  ),
                ),
              ),
              if (shortcut)
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: IconButton.filled(
                    tooltip: l10n.pcRemote,
                    icon: const Icon(Icons.settings_remote_rounded),
                    onPressed: () => showPcRemote(context, link),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class DeviceSyncDialog extends ConsumerStatefulWidget {
  const DeviceSyncDialog({super.key, this.scanner});
  final Future<String?> Function(String)? scanner;
  @override
  ConsumerState<DeviceSyncDialog> createState() => _DeviceSyncDialogState();
}

class _DeviceSyncDialogState extends ConsumerState<DeviceSyncDialog> {
  late final DeviceLink link = ref.read(deviceLinkProvider);
  final ip = TextEditingController(), pin = TextEditingController();
  bool joining = false, compared = false, editing = false, noNetwork = false;
  String? scanError;
  bool scanning = false;
  List<InternetAddress>? choices;

  @override
  void initState() {
    super.initState();
    // Normally restored during app startup. Also works when opened directly.
    unawaited(link.restore());
  }

  @override
  void dispose() {
    if (!link.paired) unawaited(link.cancelInvitation());
    ip.dispose();
    pin.dispose();
    super.dispose();
  }

  Future<void> addresses() async {
    List<InternetAddress> list;
    try {
      list = await localAddresses();
    } on Object {
      list = [];
    }
    if (!mounted) return;
    setState(() {
      noNetwork = list.isEmpty;
      if (list.length > 1 || editing && list.isNotEmpty) choices = list;
    });
    if (list.length == 1 && !editing) await link.invite(list.single);
  }

  void back() {
    if (!link.paired) unawaited(link.cancelInvitation());
    setState(() {
      choices = null;
      scanError = null;
      editing = compared = joining = noNetwork = false;
      pin.clear();
    });
  }

  Future<void> scan() async {
    if (scanning || link.busy) return;
    setState(() {
      scanError = null;
      scanning = true;
      noNetwork = false;
    });
    try {
      final raw = await (widget.scanner ?? scanDeviceQr)(l10n.devicePrompt);
      if (!mounted || raw == null) return;
      final invite = DeviceInvite.parse(raw);
      if (invite == null) {
        scanError = l10n.deviceQrWrong;
        return;
      }
      final confirm = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: Text(l10n.deviceConfirm),
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(l10n.deviceQrCompare),
              ...value(l10n.deviceIp, invite.ip),
              ...value(l10n.syncFingerprint, invite.fingerprint),
              const SizedBox(height: 12),
              Text(l10n.deviceWarning),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.cancel)),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(l10n.devicePair)),
          ],
        ),
      );
      if (mounted && confirm == true) {
        await link.pairQr(invite.ip, invite.digest, invite.pin);
        if (mounted && !link.paired) {
          await link.cancelInvitation();
          scanError = l10n.deviceQrWrong;
        }
      }
    } on QrCameraDenied {
      scanError = l10n.deviceQrDenied;
    } on Object {
      scanError = l10n.deviceQrUnavailable;
    } finally {
      if (mounted) setState(() => scanning = false);
    }
  }

  Future<void> forget() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.deviceForget),
        content: SingleChildScrollView(child: Text(l10n.deviceForgetHint)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(l10n.deviceForget)),
        ],
      ),
    );
    if (confirm == true && mounted) {
      back();
      ip.clear();
      await link.forget();
    }
  }

  Widget action(IconData icon, String name, VoidCallback? onTap, {bool primary = false}) {
    final label = Text(name, textAlign: TextAlign.center);
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: primary
          ? FilledButton.icon(icon: Icon(icon), onPressed: onTap, label: label)
          : OutlinedButton.icon(icon: Icon(icon), onPressed: onTap, label: label),
    );
  }

  List<Widget> get start => [
    Text(l10n.deviceGuide),
    const SizedBox(height: 10),
    if (Platform.isAndroid || widget.scanner != null)
      action(Icons.qr_code_scanner_rounded, l10n.deviceScan, scanning ? null : scan, primary: true)
    else
      action(Icons.qr_code_rounded, l10n.deviceShow, addresses, primary: true),
    action(
      Icons.dialpad_rounded,
      l10n.deviceEnter,
      () => setState(() {
        joining = true;
        scanError = null;
        noNetwork = false;
      }),
    ),
    const SizedBox(height: 14),
    Text(l10n.deviceScope),
    const SizedBox(height: 6),
    Text(l10n.deviceWarning, style: Theme.of(context).textTheme.bodySmall),
    const Divider(height: 24),
    TextButton.icon(
      icon: const Icon(Icons.swap_horiz_rounded),
      label: Text(l10n.deviceManual),
      onPressed: () => showDialog<void>(context: context, builder: (_) => const SyncDialog()),
    ),
  ];

  List<Widget> get join => [
    if (link.fingerprint == null || editing) ...[
      TextField(
        controller: ip,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')), LengthLimitingTextInputFormatter(15)],
        decoration: InputDecoration(labelText: l10n.deviceIp, hintText: '192.168.1.10'),
        onChanged: (_) => setState(() {}),
      ),
      action(
        Icons.arrow_forward_rounded,
        l10n.next,
        ip.text.isEmpty
            ? null
            : () async {
                if (editing) {
                  setState(() => editing = false);
                  await link.changeAddress(ip.text);
                } else {
                  await link.inspect(ip.text);
                }
              },
        primary: true,
      ),
    ] else ...[
      Text(l10n.syncPairHint),
      ...value(l10n.syncFingerprint, link.fingerprint!),
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(l10n.syncCompare),
        value: compared,
        onChanged: (v) => setState(() => compared = v == true),
      ),
      TextField(
        controller: pin,
        enabled: compared,
        autocorrect: false,
        enableSuggestions: false,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)],
        decoration: InputDecoration(labelText: l10n.syncPin),
        onChanged: (_) => setState(() {}),
      ),
      action(
        Icons.sync_rounded,
        l10n.devicePair,
        compared && pin.text.length == 8
            ? () async {
                final code = pin.text;
                pin.clear();
                await link.pair(code);
              }
            : null,
        primary: true,
      ),
    ],
  ];

  List<Widget> value(String label, String content) => [
    const SizedBox(height: 12),
    Text(label, style: Theme.of(context).textTheme.labelMedium),
    SelectableText(content, style: Theme.of(context).textTheme.titleLarge),
  ];

  List<Widget> get connected => [
    Icon(link.paused ? Icons.pause_circle_outline_rounded : Icons.devices_rounded, size: 40),
    const SizedBox(height: 8),
    Text(
      link.paused ? l10n.paused2 : l10n.devicePaired,
      style: Theme.of(context).textTheme.titleMedium,
      textAlign: TextAlign.center,
    ),
    const SizedBox(height: 12),
    if (!link.paused) Text(l10n.deviceAuto),
    if (link.canHostRemote && !link.paused)
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(l10n.pcAllow),
        subtitle: Text(l10n.pcAllowHint, style: Theme.of(context).textTheme.bodySmall),
        value: link.remoteEnabled,
        onChanged: link.setRemoteEnabled,
      ),
    if (!link.server && !link.paused)
      action(Icons.settings_remote_rounded, l10n.pcRemote, () => showPcRemote(context, link), primary: true),
    const SizedBox(height: 12),
    if (link.last case final last?)
      Text([l10n.deviceLast, dateShort(last), timeShort(last)].join(' · '))
    else if (!link.busy && !link.paused && link.error == null)
      Text(l10n.deviceWaiting),
    if (link.busy) ...[const SizedBox(height: 10), const LinearProgressIndicator(), Text(l10n.deviceSyncing)],
    if (!link.busy && !link.paused && (!link.server || !link.listening))
      action(Icons.sync_rounded, l10n.deviceNow, link.sync),
    if (link.paused || link.busy)
      action(
        link.paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
        link.paused ? l10n.deviceResume : l10n.pause,
        () => link.pause(!link.paused),
        primary: link.paused,
      ),
    if (!link.busy)
      ExpansionTile(
        key: const PageStorageKey('device-management'),
        tilePadding: EdgeInsets.zero,
        initiallyExpanded: link.error != null,
        title: Text(l10n.deviceMore),
        subtitle: Text(link.address),
        children: [
          if (!link.paused) TextButton(onPressed: () => link.pause(true), child: Text(l10n.pause)),
          TextButton(
            onPressed: () {
              ip.text = link.address;
              setState(() => editing = true);
              if (link.server) unawaited(addresses());
            },
            child: Text(l10n.deviceReconnect),
          ),
          TextButton(onPressed: forget, child: Text(l10n.deviceForget)),
        ],
      ),
  ];

  String get message => switch (link.error) {
    SyncNoSpace() => l10n.syncNoSpace,
    LibraryChanged() => l10n.deviceChanged,
    PlatformException() => l10n.deviceSaveFailed,
    _ => link.paired ? l10n.deviceOffline : l10n.syncLanError,
  };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: link,
    builder: (context, _) {
      final paired = link.paired && !editing;
      final inviting = link.pin != null && !link.paired;
      return AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        title: Text(l10n.deviceHub),
        content: SizedBox(
          width: 430,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (scanError != null || noNetwork || link.error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(scanError ?? message, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                  ),
                if (paired)
                  ...connected
                else if (link.busy) ...[
                  Text(l10n.deviceConnecting),
                  const LinearProgressIndicator(),
                ] else if (choices case final addresses?) ...[
                  Text(l10n.syncNetworkHelp),
                  for (final addr in addresses)
                    action(Icons.wifi_rounded, addr.address, () {
                      final changing = editing;
                      setState(() {
                        choices = null;
                        editing = false;
                      });
                      if (changing) {
                        unawaited(link.changeAddress(addr.address));
                      } else {
                        unawaited(link.invite(addr));
                      }
                    }),
                ] else if (inviting) ...[
                  DeviceQr(DeviceInvite(link.address, link.inviteDigest!, link.pin!)),
                  const SizedBox(height: 10),
                  Text(link.address, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
                  Text(link.fingerprint!, textAlign: TextAlign.center),
                  const SizedBox(height: 10),
                  Text(l10n.deviceInvite, style: Theme.of(context).textTheme.bodySmall),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: Text(l10n.deviceManualDetails),
                    children: [...value(l10n.deviceIp, link.address), ...value(l10n.syncPin, link.pin!)],
                  ),
                ] else if (editing && link.server)
                  Text(l10n.syncNetworkHelp)
                else if (joining || editing)
                  ...join
                else
                  ...start,
              ],
            ),
          ),
        ),
        actions: [
          if (!paired && (joining || inviting || editing || choices != null))
            TextButton(onPressed: back, child: Text(l10n.cancel))
          else
            TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.close)),
        ],
      );
    },
  );
}
