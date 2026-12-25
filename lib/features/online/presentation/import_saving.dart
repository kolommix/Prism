import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/l10n.dart';
import '../application/import_downloader.dart';
import '../application/import_flow.dart';
import '../application/online_providers.dart';
import '../data/import_repository.dart';
import '../domain/external_track.dart';
import '../domain/online_error.dart';

Future<bool> _configure(
  BuildContext context,
  WidgetRef ref, {
  bool disable = false,
  Set<OnlineService> matches = const {},
}) async {
  final hub = ref.read(onlineHubProvider);
  final flags = hub.flags;
  var youtube = !disable && flags.saveYoutube;
  var audius =
      !disable &&
      (flags.saveAudius || !flags.saveImports && (matches.isEmpty || matches.contains(OnlineService.audius)));
  bool supported() =>
      (youtube && (matches.isEmpty || matches.contains(OnlineService.youtube))) ||
      (audius && (matches.isEmpty || matches.contains(OnlineService.audius)));
  if (!disable) {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, change) => AlertDialog(
          scrollable: true,
          insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          constraints: const BoxConstraints(maxWidth: 520),
          titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          contentPadding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
          actionsPadding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
          title: Text(l10n.importDownloadAsk),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.importSaveExplanation, style: Theme.of(context).textTheme.bodyMedium),
              if (matches.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    l10n.importSaveNeeds(matches.map((s) => s.label).join(' · ')),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(OnlineService.audius.label),
                subtitle: Text(l10n.importAudiusHint, style: Theme.of(context).textTheme.bodySmall),
                value: audius,
                onChanged: (value) => change(() => audius = value == true),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.youtubeExtractor),
                subtitle: Text(l10n.importDownloadTerms, style: Theme.of(context).textTheme.bodySmall),
                value: youtube,
                onChanged: (value) => change(() => youtube = value == true),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.cancel)),
            FilledButton(
              onPressed: supported() ? () => Navigator.pop(context, true) : null,
              child: Text(l10n.iUnderstandTurnOn),
            ),
          ],
        ),
      ),
    );
    if (!context.mounted || ok != true) return false;
  }
  try {
    final f = hub.flags;
    await hub.setFlags(
      f.copyWith(
        youtube: f.youtube || youtube,
        youtubeExtractor: f.youtubeExtractor || youtube,
        importDownload: youtube,
        audius: f.audius || audius,
        audiusImports: audius,
      ),
    );
    if (!context.mounted) return false;
    ref.invalidate(importDownloadModuleProvider);
    ref.invalidate(importAudiusProvider);
    if (disable) ref.read(importDownloaderProvider.notifier).stop();
    return true;
  } on Object catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(describeOnlineError(e))));
    }
    return false;
  }
}

class ImportSavingSwitch extends ConsumerWidget {
  const ImportSavingSwitch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(onlineRevisionProvider);
    final f = ref.watch(onlineHubProvider).flags;
    final sources = [if (f.saveAudius) OnlineService.audius.label, if (f.saveYoutube) l10n.youtube];
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: MediaQuery.sizeOf(context).width < 480 ? null : const Icon(Icons.download_rounded),
      title: Text(l10n.importDownloadSwitch, style: Theme.of(context).textTheme.titleMedium),
      subtitle: Text(
        sources.isEmpty ? l10n.importSaveOff : sources.join(' · '),
        style: Theme.of(context).textTheme.bodySmall,
      ),
      onTap: () => _configure(context, ref),
      trailing: Switch(
        value: f.saveImports,
        onChanged: (on) => _configure(context, ref, disable: !on),
      ),
    );
  }
}

class ImportSavingBar extends ConsumerWidget {
  const ImportSavingBar({super.key, required this.job, required this.matching});
  final ImportJob job;
  final bool matching;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(onlineRevisionProvider);
    final flags = ref.watch(onlineHubProvider).flags;
    final options = ref.watch(importSaveOptionsProvider(job.id)).value;
    final queue = ref.read(importDownloaderProvider.notifier);
    final status = ref.watch(importDownloaderProvider.select((_) => queue.report(job.id)));
    final active = status?.running == true;
    final failed = status?.failed ?? 0;
    final text = Theme.of(context).textTheme;
    final hasYoutube = (options?.youtube ?? 0) > 0;
    final hasAudius = (options?.audius ?? 0) > 0;
    final search = (options?.canSearch ?? 0) > 0;
    final matches = {if (hasYoutube) OnlineService.youtube, if (hasAudius) OnlineService.audius};
    final canSave = hasYoutube && flags.saveYoutube || hasAudius && flags.saveAudius;
    final needsSetup = !canSave && (matches.isNotEmpty || !flags.saveImports && search);
    // Synced jobs are held to prevent automatic downloads. A finished job
    // has no Resume action, so allow a deliberate save from this screen.
    bool paused(ImportJob j) => j.reading || j.pending > 0 || j.state == ImportJobState.paused;
    if (job.held && paused(job) || options == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (active) ...[
          LinearProgressIndicator(semanticsLabel: l10n.importDownloadSwitch),
          const SizedBox(height: 4),
          Text(
            l10n.importDownloading(status!.done, status.current ?? ''),
            style: text.bodySmall,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ] else ...[
          if ((status?.done ?? 0) > 0) Text(l10n.importDownloaded(status!.done), style: text.bodySmall),
          if (failed > 0) Text(l10n.importDownloadFailed(failed), style: text.bodySmall),
          if (status?.message case final message?) Text(message, style: text.bodySmall),
          if (!matching && (hasYoutube || hasAudius || needsSetup)) ...[
            if (needsSetup)
              Text(
                matches.isEmpty ? l10n.importSaveOff : l10n.importSaveNeeds(matches.map((s) => s.label).join(' · ')),
                style: text.bodySmall,
              ),
            FilledButton.tonalIcon(
              icon: Icon(failed > 0 ? Icons.refresh_rounded : Icons.download_rounded),
              label: Text(
                matches.isEmpty
                    ? l10n.importChooseSources
                    : failed > 0
                    ? l10n.importTryAgainSongs
                    : l10n.importDownloadSongs,
              ),
              onPressed: () async {
                if (needsSetup && !await _configure(context, ref, matches: matches)) return;
                if (!context.mounted) return;
                if (job.held) {
                  final repo = ref.read(importRepositoryProvider);
                  final current = await repo.watchJob(job.id).first;
                  if (!context.mounted || current == null || paused(current)) return;
                  await repo.hold(job.id, false);
                  if (!context.mounted) return;
                }
                final f = ref.read(onlineHubProvider).flags;
                if (hasYoutube && f.saveYoutube || hasAudius && f.saveAudius) queue.retry(job.id);
                if (search && needsSetup) await ref.read(importFlowProvider).retryUnmatched(job.id);
              },
            ),
          ] else if (!matching && options.privateItems > 0) ...[
            Text(l10n.importLocalOnlyNote, style: text.bodySmall),
          ],
          if (!matching && search && flags.saveImports && !needsSetup)
            TextButton.icon(
              icon: const Icon(Icons.manage_search_rounded),
              label: Text(l10n.importChooseSources),
              onPressed: () async {
                if (!await _configure(context, ref) || !context.mounted) return;
                await ref.read(importFlowProvider).retryUnmatched(job.id);
              },
            ),
        ],
      ],
    );
  }
}
