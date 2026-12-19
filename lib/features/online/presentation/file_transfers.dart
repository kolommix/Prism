import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/l10n.dart';
import '../../library/data/library_scanner.dart';
import '../application/file_transfers.dart';
import '../application/online_providers.dart';
import '../data/yandex_disk.dart';
import 'disk_dialog.dart';

Future<void> pickDiskAudio(BuildContext context, WidgetRef ref, {String? publicKey}) async {
  final hub = ref.read(onlineHubProvider);
  final disk = YandexDisk(hub.config, hub.tokens);
  final selected = await showDialog<List<DiskAudio>>(
    context: context,
    builder: (_) => DiskDialog(disk: disk, launch: hub.launch, publicKey: publicKey),
  );
  if (context.mounted && selected != null) ref.read(fileTransferProvider.notifier).add(selected);
}

class _PickedDocument implements AudioFileSource {
  _PickedDocument(this.file);
  final PlatformFile file;
  @override
  String get name => file.name;
  @override
  Future<int> length() async => await file.length() ?? 0;
  @override
  Stream<List<int>> open() => file.readAsByteStream();
}

class ImportSources extends ConsumerWidget {
  const ImportSources({super.key, required this.onPlaylist, required this.photosSupported, required this.onPhotos});
  final VoidCallback? onPlaylist, onPhotos;
  final bool photosSupported;

  Future<void> _audio(BuildContext context, WidgetRef ref) async {
    try {
      final files = await FilePicker.pickFiles(
        type: Platform.isAndroid ? FileType.audio : FileType.custom,
        allowedExtensions: Platform.isAndroid ? null : [for (final ext in supportedAudioExtensions) ext.substring(1)],
      );
      if (context.mounted && files.isNotEmpty) {
        ref.read(fileTransferProvider.notifier).add(files.map(_PickedDocument.new));
      }
    } on Object {
      if (context.mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(l10n.importScanFailed)));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    Widget option(IconData icon, String name, String details, String help, VoidCallback? action) {
      final shape = BorderRadius.circular(14);
      return Tooltip(
        message: help,
        child: Material(
          color: scheme.primary.withValues(alpha: 0.065),
          borderRadius: shape,
          child: InkWell(
            borderRadius: shape,
            onTap: action,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 13, 8, 12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 22, color: action == null ? theme.disabledColor : scheme.primary),
                  const SizedBox(height: 6),
                  Text(name, style: theme.textTheme.titleSmall, textAlign: TextAlign.center),
                  const SizedBox(height: 2),
                  Text(
                    details,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final options = [
      option(
        Icons.queue_music_rounded,
        l10n.sourcePlaylist,
        'CSV · JSON · M3U',
        Platform.isWindows ? l10n.importFileOrDrop : l10n.importFileHint,
        onPlaylist,
      ),
      if (photosSupported)
        option(
          Icons.image_search_rounded,
          l10n.sourcePhoto,
          'RU · EN',
          Platform.isWindows ? l10n.photoHintDrop : l10n.photoHint,
          onPhotos,
        ),
      option(
        Icons.audio_file_rounded,
        l10n.sourceAudio,
        l10n.sourceDevice,
        l10n.importCloudHint,
        () => _audio(context, ref),
      ),
      option(Icons.cloud_outlined, l10n.diskName, l10n.sourceDisk, l10n.diskConsent, () => pickDiskAudio(context, ref)),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final scaled = MediaQuery.textScalerOf(context).scale(14) / 14;
        final cols = box.maxWidth >= options.length * 146 * scaled
            ? options.length
            : box.maxWidth >= 212 * scaled
            ? 2
            : 1;
        return Column(
          children: [
            for (var i = 0; i < options.length; i += cols) ...[
              if (i > 0) const SizedBox(height: 8),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var k = i; k < i + cols && k < options.length; k++) ...[
                      if (k > i) const SizedBox(width: 8),
                      Expanded(child: options[k]),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class FileTransfers extends ConsumerWidget {
  const FileTransfers({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasks = ref.watch(fileTransferProvider);
    if (tasks.isEmpty) return const SizedBox.shrink();
    final queue = ref.read(fileTransferProvider.notifier);
    final active = tasks.where((t) => t.phase == TransferPhase.copying || t.phase == TransferPhase.indexing);
    final waiting = tasks.where((t) => t.phase == TransferPhase.queued);
    final failed = tasks.where((t) => t.phase == TransferPhase.failed);
    final cancelled = tasks.where((t) => t.phase == TransferPhase.cancelled);
    final shown = [
      ...active,
      ...failed,
      ...waiting,
      ...cancelled,
      ...tasks.reversed.where((t) => t.phase == TransferPhase.done),
    ];
    final counts = [
      if (queue.completed > 0) '${l10n.transferSaved} ${fmtNum(queue.completed)}',
      if (waiting.isNotEmpty) '${l10n.importQueued} ${fmtNum(waiting.length)}',
      if (failed.isNotEmpty) '${l10n.cacheFailures} ${fmtNum(failed.length)}',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 24),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.transferTitle, style: Theme.of(context).textTheme.titleSmall),
                  if (counts.isNotEmpty) Text(counts.join('  ·  '), style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
            if (failed.isNotEmpty)
              IconButton(
                icon: const Icon(Icons.sync_rounded),
                tooltip: l10n.transferRetry,
                onPressed: queue.retryFailed,
              ),
            if (queue.completed > 0 || cancelled.isNotEmpty || failed.isNotEmpty)
              IconButton(
                icon: const Icon(Icons.playlist_remove_rounded),
                tooltip: l10n.transferClear,
                onPressed: queue.dismissFinished,
              ),
          ],
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 230),
          child: ListView.builder(
            shrinkWrap: true,
            primary: false,
            itemCount: shown.length,
            itemBuilder: (context, index) {
              final t = shown[index];
              final running = t.phase == TransferPhase.copying;
              return ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(t.source.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (running) LinearProgressIndicator(value: t.total == 0 ? null : t.bytes / t.total),
                    Text(switch (t.phase) {
                      TransferPhase.queued => l10n.importQueued,
                      TransferPhase.copying =>
                        '${fmtNum(t.bytes / 1048576, 1)} / ${fmtNum(t.total / 1048576, 1)} MB · ${fmtNum(t.speed / 1048576, 1)} MB/s',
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
                    onPressed: t.canRetry ? () => queue.retry(t) : null,
                    icon: const Icon(Icons.refresh),
                  ),
                  TransferPhase.done => Icon(
                    Icons.check_circle_outline_rounded,
                    color: Theme.of(context).colorScheme.primary,
                    size: 19,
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
