import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../../core/providers.dart';
import '../../../l10n/l10n.dart';
import '../../library/application/library_providers.dart';
import '../../online/application/import_file_check.dart';
import '../../online/application/online_providers.dart';
import '../data/library_sync.dart';
import '../data/lan_sync.dart';

class SyncDialog extends ConsumerStatefulWidget {
  const SyncDialog({super.key});
  @override
  ConsumerState<SyncDialog> createState() => _SyncDialogState();
}

class _SyncDialogState extends ConsumerState<SyncDialog> {
  late final service = LibrarySync(ref.read(appDatabaseProvider));
  LibrarySnapshot? pending;
  SyncReport? report;
  bool busy = false, includeAudio = false, copyAudio = false, stop = false;
  String? message;
  int done = 0, total = 0;
  final ip = TextEditingController(), pin = TextEditingController();
  bool wifi = true, receiving = false, compared = false, disposing = false;
  List<InternetAddress>? choices;
  LanSender? sender;
  LanReceiver? receiver;

  @override
  void dispose() {
    disposing = true;
    ip.dispose();
    pin.dispose();
    unawaited(sender?.close());
    unawaited(receiver?.close());
    super.dispose();
  }

  void progress(int current, int count) {
    if (mounted) {
      setState(() {
        done = current;
        total = count;
      });
    }
  }

  bool cancelled() => stop || !mounted;
  Future<void> run(Future<void> Function() task, {bool network = false}) async {
    if (busy) return;
    setState(() {
      busy = true;
      message = null;
      stop = false;
      total = done = 0;
    });
    try {
      await task();
    } on SyncNoSpace {
      if (mounted) message = l10n.syncNoSpace;
    } on Object {
      if (mounted) {
        message = stop
            ? l10n.importCancelled
            : network
            ? l10n.syncLanError
            : l10n.syncError;
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> send() async {
    final addresses = await localAddresses();
    if (!mounted) return;
    if (addresses.isEmpty) throw const FormatException();
    if (addresses.length == 1) {
      await serve(addresses.single);
    } else {
      choices = addresses;
    }
  }

  Future<void> serve(InternetAddress address) async {
    final data = await service.snapshot(shareAudio: includeAudio, progress: progress, cancelled: cancelled);
    if (cancelled()) throw const FormatException();
    final channel = await LanSender.start(
      address,
      data,
      changed: () {
        if (mounted && !disposing) setState(() {});
      },
    );
    if (cancelled()) {
      await channel.close();
      return;
    }
    choices = null;
    sender = channel;
  }

  Future<void> receive() async {
    final channel = receiver;
    if (channel == null) {
      final inspected = await LanReceiver.inspect(ip.text);
      if (!mounted) {
        await inspected.close();
        return;
      }
      receiver = inspected;
      return;
    }
    if (!compared) return;
    final data = await channel.pair(pin.text);
    pin.clear();
    if (!mounted) return;
    report = await service.merge(data);
    pending = data;
    copyAudio = false;
    receiving = false;
  }

  Future<void> export() async {
    if (!includeAudio) {
      final snapshot = await service.snapshot();
      if (!mounted) return;
      final saved = await FilePicker.saveFile(
        dialogTitle: l10n.syncExport,
        fileName: LibrarySnapshot.filename,
        mimeType: 'application/json',
        bytes: utf8.encode(snapshot.encode()),
      );
      if (saved != null) message = l10n.backupSaved;
      return;
    }
    final path = await FilePicker.getDirectoryPath(dialogTitle: l10n.syncExport);
    if (path == null || !mounted) return;
    // Each export owns its directory. Never replace another snapshot.
    final root = await Directory(path).createTemp('Prism-');
    final snapshot = await service.snapshot(withAudio: root, progress: progress, cancelled: cancelled);
    if (cancelled()) throw const FormatException();
    final part = await File(p.join(root.path, 'manifest.part')).writeAsString(snapshot.encode(), flush: true);
    await part.rename(p.join(root.path, LibrarySnapshot.filename));
    message = '${l10n.backupSaved}\n${root.path}';
  }

  Future<void> open(bool folder) async {
    final LibrarySnapshot data;
    if (folder) {
      final path = await FilePicker.getDirectoryPath(dialogTitle: l10n.syncFolder);
      if (path == null || !mounted) return;
      final file = File(p.join(path, LibrarySnapshot.filename));
      if (await file.length() > LibrarySnapshot.maxBytes) throw const FormatException();
      data = LibrarySnapshot.decode(await file.readAsBytes(), root: Directory(path));
    } else {
      final file = await FilePicker.pickFile(
        dialogTitle: l10n.syncOpen,
        type: FileType.custom,
        allowedExtensions: ['json'],
      );
      if (file == null || !mounted) return;
      if ((await file.length() ?? 0) > LibrarySnapshot.maxBytes) throw const FormatException();
      data = LibrarySnapshot.decode(await file.readAsBytes());
    }
    if (!mounted) return;
    report = await service.merge(data);
    pending = data;
    copyAudio = false;
  }

  Future<void> merge() async {
    final data = pending!;
    if (copyAudio) {
      final app = ref.read(onlineHubProvider).cache.dir.parent;
      report = await service.importAudio(
        data,
        Directory(p.join(app.path, 'my_music')),
        ref.read(importFileCheckProvider),
        ref.read(scanControllerProvider.notifier).addFiles,
        progress,
        cancelled,
      );
    } else {
      report = await service.merge(data, apply: true);
    }
    pending = null;
    message = l10n.syncFinished;
    unawaited(receiver?.close());
  }

  List<Widget> sending(LanSender channel) {
    if (channel.closed) return [Text(l10n.syncEnded), Text('${l10n.syncSent} · ${fmtNum(channel.sent)}')];
    if (channel.paired) {
      return [
        const Icon(Icons.devices_rounded, size: 40),
        Text(l10n.syncLinked, textAlign: TextAlign.center),
        Text('${l10n.syncSent} · ${fmtNum(channel.sent)}', textAlign: TextAlign.center),
      ];
    }
    return [
      Text(l10n.syncWait),
      for (final row in [
        (l10n.syncAddress, channel.address.address),
        (l10n.syncFingerprint, channel.fingerprint),
        (l10n.syncPin, channel.pin),
      ]) ...[
        const SizedBox(height: 14),
        Text(row.$1, style: Theme.of(context).textTheme.labelMedium),
        SelectableText(row.$2, style: Theme.of(context).textTheme.titleLarge),
      ],
    ];
  }

  List<Widget> pairing() {
    final channel = receiver;
    return [
      if (channel == null)
        TextField(
          controller: ip,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')), LengthLimitingTextInputFormatter(15)],
          decoration: InputDecoration(labelText: l10n.syncAddress, hintText: '192.168.1.10'),
        )
      else ...[
        Text(l10n.syncPairHint),
        const SizedBox(height: 12),
        Text(l10n.syncFingerprint, style: Theme.of(context).textTheme.labelMedium),
        Text(channel.fingerprint, style: Theme.of(context).textTheme.titleLarge),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.syncCompare),
          value: compared,
          onChanged: (v) => setState(() => compared = v == true),
        ),
        TextField(
          controller: pin,
          enabled: compared,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(8)],
          onChanged: (_) => setState(() {}),
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(labelText: l10n.syncPin),
        ),
      ],
      const SizedBox(height: 12),
      FilledButton(
        onPressed: channel != null && (!compared || pin.text.length != 8) ? null : () => run(receive, network: true),
        child: Text(channel == null ? l10n.next : l10n.connect),
      ),
      TextButton(
        onPressed: () {
          unawaited(channel?.close());
          pin.clear();
          setState(() {
            receiver = null;
            receiving = false;
            compared = false;
            message = null;
          });
        },
        child: Text(l10n.cancel),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final r = report;
    return PopScope(
      canPop: !busy,
      child: AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        title: Text(l10n.deviceManual),
        content: SizedBox(
          width: 430,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (busy) ...[
                  if (!receiving && pending == null) Text(l10n.syncScan),
                  LinearProgressIndicator(value: total == 0 ? null : done / total),
                  if (total > 0) Text('${fmtNum(done)} / ${fmtNum(total)}'),
                ] else ...[
                  if (message != null) SelectableText(message!, style: Theme.of(context).textTheme.titleSmall),
                  if (sender case final channel?)
                    ...sending(channel)
                  else if (receiving)
                    ...pairing()
                  else if (choices case final addresses?) ...[
                    Text(l10n.syncNetworkHelp),
                    for (final addr in addresses)
                      OutlinedButton(onPressed: () => run(() => serve(addr), network: true), child: Text(addr.address)),
                    TextButton(onPressed: () => setState(() => choices = null), child: Text(l10n.cancel)),
                  ] else if (r == null) ...[
                    SegmentedButton<bool>(
                      showSelectedIcon: false,
                      segments: [
                        ButtonSegment(value: true, label: Text(l10n.syncWifi)),
                        ButtonSegment(value: false, label: Text(l10n.syncFiles)),
                      ],
                      selected: {wifi},
                      onSelectionChanged: (v) => setState(() {
                        wifi = v.single;
                        includeAudio = false;
                        message = null;
                      }),
                    ),
                    const SizedBox(height: 12),
                    Text(wifi ? l10n.syncWifiGuide : l10n.syncGuide),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(l10n.syncAudio),
                      value: includeAudio,
                      onChanged: (v) => setState(() => includeAudio = v == true),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        includeAudio ? (wifi ? l10n.syncWifiAudio : l10n.syncAudioHint) : l10n.syncLocalOnly,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    if (wifi) ...[
                      FilledButton.icon(
                        icon: const Icon(Icons.upload_rounded),
                        onPressed: () => run(send, network: true),
                        label: Text(l10n.syncSend),
                      ),
                      const SizedBox(height: 6),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.download_rounded),
                        label: Text(l10n.syncReceive),
                        onPressed: () => setState(() {
                          receiving = true;
                          message = null;
                        }),
                      ),
                    ] else ...[
                      FilledButton.icon(
                        icon: const Icon(Icons.upload_rounded),
                        onPressed: () => run(export),
                        label: Text(l10n.syncExport),
                      ),
                      const Divider(height: 24),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.file_open_outlined),
                        label: Text(l10n.syncOpen),
                        onPressed: () => run(() => open(false)),
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.folder_open_rounded),
                        label: Text(l10n.syncFolder),
                        onPressed: () => run(() => open(true)),
                      ),
                    ],
                  ] else ...[
                    if (pending != null) Text(l10n.syncReview),
                    const SizedBox(height: 12),
                    for (final item in [
                      (l10n.syncLists, r.playlists),
                      (l10n.syncEntries, r.songs),
                      (l10n.syncLikes, r.favorites),
                      (l10n.syncMissing, r.missing),
                      (l10n.syncSkipped, r.conflicts),
                    ])
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          children: [
                            Expanded(child: Text(item.$1)),
                            Text(fmtNum(item.$2), style: Theme.of(context).textTheme.titleMedium),
                          ],
                        ),
                      ),
                    if (pending != null && r.toCopy.isNotEmpty) ...[
                      Text(l10n.syncReviewFiles, style: Theme.of(context).textTheme.bodySmall),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(l10n.syncCopyAudio),
                        subtitle: Text('${fmtNum(r.toCopy.length)} · ${fmtNum(r.bytes / 1048576, 1)} MB'),
                        value: copyAudio,
                        onChanged: (v) => setState(() => copyAudio = v == true),
                      ),
                    ],
                  ],
                ],
              ],
            ),
          ),
        ),
        actions: [
          if (busy && total > 0)
            TextButton(onPressed: stop ? null : () => setState(() => stop = true), child: Text(l10n.syncCancel)),
          if (!busy) TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.close)),
          if (!busy && pending != null) FilledButton(onPressed: () => run(merge), child: Text(l10n.syncMerge)),
        ],
      ),
    );
  }
}
