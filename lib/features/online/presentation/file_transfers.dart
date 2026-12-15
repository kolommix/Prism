import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/l10n.dart';
import '../../library/data/library_scanner.dart';
import '../application/file_transfers.dart';

class FileTransfers extends ConsumerWidget {
  const FileTransfers({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasks = ref.watch(fileTransferProvider);
    final queue = ref.read(fileTransferProvider.notifier);
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: Text(l10n.importCloudHint, style: Theme.of(context).textTheme.bodySmall)),
            const SizedBox(width: 10),
            Flexible(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.cloud_download_outlined, size: 18),
                label: Text(l10n.importCloud),
                onPressed: () async {
                  try {
                    final files = await FilePicker.pickFiles(
                      type: Platform.isAndroid ? FileType.audio : FileType.custom,
                      allowedExtensions: Platform.isAndroid
                          ? null
                          : [for (final ext in supportedAudioExtensions) ext.substring(1)],
                    );
                    queue.add([
                      for (final file in files)
                        if (file.path != null) SelectedAudio(File(file.path!)),
                    ]);
                  } on Object catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(e.toString())));
                    }
                  }
                },
              ),
            ),
          ],
        ),
        if (tasks.isNotEmpty)
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 230),
            child: ListView.builder(
              shrinkWrap: true,
              primary: false,
              itemCount: tasks.length,
              itemBuilder: (context, index) {
                final t = tasks[index];
                final running = t.phase == TransferPhase.copying;
                return ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(t.source.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (running) LinearProgressIndicator(value: t.total == 0 ? 0 : t.bytes / t.total),
                      Text(switch (t.phase) {
                        TransferPhase.queued => l10n.importQueued,
                        TransferPhase.copying =>
                          '${(t.bytes / 1048576).toStringAsFixed(1)} / ${(t.total / 1048576).toStringAsFixed(1)} MB · ${(t.speed / 1048576).toStringAsFixed(1)} MB/s',
                        TransferPhase.indexing => l10n.checking,
                        TransferPhase.done => l10n.importDevice,
                        TransferPhase.failed => t.error ?? l10n.importScanFailed,
                        TransferPhase.cancelled => l10n.importCancelled,
                      }),
                    ],
                  ),
                  trailing: switch (t.phase) {
                    TransferPhase.queued || TransferPhase.copying => IconButton(
                      tooltip: l10n.cancel,
                      onPressed: () => queue.cancel(t),
                      icon: const Icon(Icons.close),
                    ),
                    TransferPhase.failed || TransferPhase.cancelled => IconButton(
                      tooltip: l10n.tryAgain,
                      onPressed: () => queue.retry(t),
                      icon: const Icon(Icons.refresh),
                    ),
                    _ => null,
                  },
                );
              },
            ),
          ),
      ],
    );
  }
}
