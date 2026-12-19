import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/prism_theme_extensions.dart';
import '../../../l10n/l10n.dart';
import '../../online/application/online_providers.dart';
import '../../settings/application/settings_controller.dart';
import '../application/lyrics_filler.dart';

/// One-tap opt-in for this scan or one finished playlist. The work continues
/// across navigation and is shared with the progress indicator in Settings.
class LyricsBatchBar extends ConsumerWidget {
  const LyricsBatchBar({super.key, this.jobId});
  final int? jobId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(settingsProvider.select((s) => s.onlineLyrics))) return const SizedBox.shrink();
    final fill = ref.watch(lyricsFillerProvider);
    final worker = ref.read(lyricsFillerProvider.notifier);
    final same = fill.targeted && fill.jobId == jobId;
    final offer = !fill.running && jobId == null && fill.offered > 0 && !same;
    if (!same && !offer) {
      if (jobId == null) return const SizedBox.shrink();
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          key: const ValueKey('lyrics-import'),
          onPressed: fill.running
              ? null
              : () async {
                  try {
                    final ids = await ref.read(importRepositoryProvider).acceptedTrackIds(jobId!);
                    if (context.mounted) await worker.findIn(ids, jobId: jobId);
                  } on Object {
                    if (context.mounted) {
                      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(l10n.lyricsBatchFailed)));
                    }
                  }
                },
          icon: const Icon(Icons.lyrics_outlined),
          label: Text(l10n.lyricsForImport),
        ),
      );
    }
    final theme = Theme.of(context);
    final label = offer
        ? l10n.lyricsNewOffer(fmtNum(fill.offered))
        : fill.note ??
              (fill.running
                  ? l10n.savingLyricsProgress(fill.done, fill.total, fill.found)
                  : l10n.lyricsBatchResult(fmtNum(fill.found), fmtNum(fill.total)));
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 6),
      child: Material(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: context.shape.medium,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(Icons.lyrics_outlined, color: theme.colorScheme.onSurfaceVariant, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 10,
                      children: [
                        Text(label, style: theme.textTheme.bodyMedium),
                        if (offer)
                          TextButton(
                            key: const ValueKey('lyrics-find-added'),
                            onPressed: () => worker.findOffered(),
                            child: Text(l10n.lyricsFindAdded),
                          )
                        else if (!fill.running && fill.canRetry)
                          TextButton(
                            key: const ValueKey('lyrics-retry'),
                            onPressed: () => worker.retry(),
                            child: Text(l10n.lyricsRetryMissing),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: fill.running ? l10n.stop : l10n.close,
                    onPressed: fill.running ? worker.cancel : worker.dismiss,
                    icon: Icon(fill.running ? Icons.stop_circle_outlined : Icons.close_rounded, size: 20),
                  ),
                ],
              ),
              if (fill.running)
                Padding(
                  padding: const EdgeInsets.only(right: 10, bottom: 6),
                  child: LinearProgressIndicator(value: fill.total == 0 ? null : fill.done / fill.total),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
