import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/motion/smooth_scroll.dart';
import '../../../l10n/l10n.dart';
import '../application/library_providers.dart';
import '../data/trash_repository.dart';

Future<void> showRemovedSongs(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => const _TrashSheet(),
);

class TrashButton extends StatelessWidget {
  const TrashButton({super.key, this.compact = false});
  final bool compact;

  @override
  Widget build(BuildContext context) {
    const icon = Icon(Icons.delete_outline_rounded);
    void open() => showRemovedSongs(context);
    if (compact || MediaQuery.sizeOf(context).width < 380) {
      return IconButton(tooltip: l10n.removedSongs, icon: icon, onPressed: open);
    }
    return TextButton.icon(icon: icon, label: Text(l10n.removedSongs), onPressed: open);
  }
}

class _TrashSheet extends ConsumerStatefulWidget {
  const _TrashSheet();
  @override
  ConsumerState<_TrashSheet> createState() => _TrashSheetState();
}

class _TrashSheetState extends ConsumerState<_TrashSheet> {
  bool busy = false;

  Future<void> _act(TrashItem item, {bool discard = false}) async {
    if (busy) return;
    if (discard) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(l10n.trashForget),
          content: SingleChildScrollView(child: Text(l10n.trashForgetHint)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(l10n.cancel)),
            FilledButton(onPressed: () => Navigator.pop(dialog, true), child: Text(l10n.trashForget)),
          ],
        ),
      );
      if (!mounted || ok != true) return;
    }
    setState(() => busy = true);
    try {
      final repo = ref.read(trashRepositoryProvider);
      if (discard) {
        await repo.discard(item);
      } else if (item.rescan) {
        final scan = ref.read(scanControllerProvider.notifier);
        await repo.restore(item.key);
        await scan.rescanAll();
      } else {
        await repo.restore(item.key, deleted: item.when.microsecondsSinceEpoch);
      }
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.restoreFailed(e.toString()))));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(trashItemsProvider);
    final items = data.value ?? const <TrashItem>[];
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .78,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 6, 0),
              child: Row(
                children: [
                  Expanded(child: Text(l10n.removedSongs, style: text.titleLarge)),
                  const CloseButton(),
                ],
              ),
            ),
            if (busy || data.isLoading) const LinearProgressIndicator(),
            Expanded(
              child: SmoothCustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                      child: Text(l10n.removedSongsHelp, style: text.bodyMedium),
                    ),
                  ),
                  if (data.hasError || items.isEmpty && !data.isLoading)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text(
                          data.hasError ? l10n.restoreFailed(data.error.toString()) : l10n.trashEmpty,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  SliverList.builder(
                    itemCount: items.length,
                    itemBuilder: (context, i) {
                      final item = items[i];
                      final (icon, caption) = switch (item.kind) {
                        TrashKind.song => (Icons.music_note_rounded, item.artist),
                        TrashKind.playlist => (Icons.queue_music_rounded, l10n.playlist),
                        TrashKind.smart => (Icons.auto_awesome_rounded, l10n.smartPlaylist),
                      };
                      return Padding(
                        key: ValueKey(item.key),
                        padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
                        child: Row(
                          children: [
                            Icon(icon, size: 22),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.title.isEmpty ? item.key.substring(5) : item.title,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: text.titleMedium,
                                  ),
                                  Text(
                                    [if (caption.isNotEmpty) caption, dateShort(item.when)].join(' · '),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: text.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: item.rescan ? l10n.trashRescan : l10n.restoreAction,
                              icon: const Icon(Icons.restore_rounded),
                              onPressed: busy ? null : () => _act(item),
                            ),
                            if (!item.rescan)
                              PopupMenuButton<bool>(
                                enabled: !busy,
                                onSelected: (_) => _act(item, discard: true),
                                itemBuilder: (_) => [PopupMenuItem(value: true, child: Text(l10n.trashForget))],
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
