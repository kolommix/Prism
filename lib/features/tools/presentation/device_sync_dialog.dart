import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/l10n.dart';
import '../data/device_link.dart';
import '../data/lan_sync.dart';
import '../data/library_sync.dart';
import '../data/sync_engine.dart';
import 'sync_dialog.dart';

class DeviceSyncDialog extends ConsumerStatefulWidget {
  const DeviceSyncDialog({super.key});
  @override
  ConsumerState<DeviceSyncDialog> createState() => _DeviceSyncDialogState();
}

class _DeviceSyncDialogState extends ConsumerState<DeviceSyncDialog> {
  late final DeviceLink link = ref.read(deviceLinkProvider);
  final ip = TextEditingController(), pin = TextEditingController();
  bool joining = false, compared = false, editing = false, noNetwork = false;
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
      editing = compared = joining = noNetwork = false;
      pin.clear();
    });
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
    const SizedBox(height: 12),
    Text(l10n.deviceScope),
    const SizedBox(height: 8),
    Text(l10n.deviceWarning, style: Theme.of(context).textTheme.bodySmall),
    const SizedBox(height: 10),
    action(Icons.computer_rounded, l10n.deviceShow, addresses, primary: !Platform.isAndroid),
    action(
      Icons.smartphone_rounded,
      l10n.deviceEnter,
      () => setState(() => joining = true),
      primary: Platform.isAndroid,
    ),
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
    ...value(l10n.deviceIp, link.address),
    const SizedBox(height: 12),
    if (link.last case final last?)
      Text([l10n.deviceLast, dateShort(last), timeShort(last)].join(' · '))
    else if (!link.busy && !link.paused && link.error == null)
      Text(l10n.deviceWaiting),
    if (link.busy) ...[const SizedBox(height: 10), const LinearProgressIndicator(), Text(l10n.deviceSyncing)],
    if (!link.busy && !link.paused && (!link.server || !link.listening))
      action(Icons.sync_rounded, l10n.deviceNow, link.sync, primary: true),
    action(
      link.paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
      link.paused ? l10n.deviceResume : l10n.pause,
      () => link.pause(!link.paused),
    ),
    if (!link.busy) ...[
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
        title: Text(l10n.syncDevices),
        content: SizedBox(
          width: 430,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (noNetwork || link.error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(message, style: TextStyle(color: Theme.of(context).colorScheme.error)),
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
                  Text(l10n.deviceInvite),
                  ...value(l10n.deviceIp, link.address),
                  ...value(l10n.syncFingerprint, link.fingerprint!),
                  ...value(l10n.syncPin, link.pin!),
                ] else if (editing && link.server)
                  Text(l10n.syncNetworkHelp)
                else if (joining || editing)
                  ...join
                else
                  ...start,
                if (!paired && (joining || inviting || editing || choices != null))
                  TextButton(onPressed: back, child: Text(l10n.cancel)),
              ],
            ),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.close))],
      );
    },
  );
}
