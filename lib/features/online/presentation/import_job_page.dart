import 'dart:async';

import 'package:flutter/material.dart';
import '../../lyrics/presentation/lyrics_batch_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/widgets/artwork.dart';
import '../../library/application/library_providers.dart' show offlineSongsProvider;
import '../../library/domain/track.dart';
import '../../library/presentation/widgets/library_widgets.dart';
import '../../player/presentation/widgets/waveform_seek_bar.dart';

import 'package:url_launcher/url_launcher.dart';

import '../application/import_flow.dart';
import '../application/import_downloader.dart';
import 'import_saving.dart';
import '../application/match_service.dart';
import '../application/online_providers.dart';
import '../data/import_repository.dart';
import '../domain/import_intake.dart';
import '../domain/matching.dart';
import '../domain/online_error.dart';
import '../domain/external_track.dart';
import 'import_page.dart';
import '../../../l10n/l10n.dart';
import '../../../core/diagnostics/error_ui.dart';

enum _Filter { all, unmatched, matched, duplicates }

IconData sourceIcon(String? source) => switch (source) {
  'local' => Icons.folder_rounded,
  'youtube' || 'direct' => Icons.smart_display_rounded,
  'soundcloud' => Icons.cloud_rounded,
  'audius' => Icons.multitrack_audio_rounded,
  'manual' => Icons.touch_app_rounded,
  _ => Icons.help_outline_rounded,
};

String sourceLabel(Track t) => switch (t.sourceId) {
  'local' => l10n.yourLibrary,
  'youtube' => l10n.youtube,
  'soundcloud' => 'SoundCloud',
  'audius' => OnlineService.audius.label,
  _ => t.sourceId,
};

/// One import: matching progress, pause/resume, review with confidence,
/// "fix match", and saving as a Prism playlist.
class ImportJobPage extends ConsumerStatefulWidget {
  const ImportJobPage({super.key, required this.jobId});
  final int jobId;

  @override
  ConsumerState<ImportJobPage> createState() => _ImportJobPageState();
}

class _ImportJobPageState extends ConsumerState<ImportJobPage> {
  _Filter _filter = _Filter.all;
  bool _syncing = false;
  int _page = 0;

  Future<void> _resync(ImportJob job) async {
    setState(() => _syncing = true);
    try {
      await ref.read(importFlowProvider).resync(job, confirm: (change) => confirmImportSync(context, change));
    } on Object catch (e) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(importProblemFor(e).message)));
      }
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = ref.watch(importJobProvider(widget.jobId));
    final job = snapshot.value;
    final runner = ref.read(importRunnerProvider.notifier);
    ref.watch(importRunnerProvider.select((_) => runner.isRunning(widget.jobId)));
    final running = runner.isRunning(widget.jobId);
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;

    if (job == null) {
      return Scaffold(body: Center(child: Text(snapshot.isLoading ? l10n.waiting : l10n.thisImportWasDeleted)));
    }
    final unmatched = job.unmatched;
    final dupes = job.duplicates;
    final status = switch (_filter) {
      _Filter.all => null,
      _Filter.matched => ImportItemStatus.matched,
      _Filter.unmatched => ImportItemStatus.unmatched,
      _Filter.duplicates => ImportItemStatus.duplicate,
    };
    final count = switch (_filter) {
      _Filter.all => job.total,
      _Filter.matched => job.matched,
      _Filter.unmatched => unmatched,
      _Filter.duplicates => dupes,
    };
    final last = count == 0 ? 0 : (count - 1) ~/ importPageSize;
    final page = _page.clamp(0, last);
    final shown =
        ref.watch(importItemsProvider((id: job.id, page: page, status: status))).value ?? const <ImportItem>[];
    final done = job.total - job.pending;
    final original = Uri.tryParse(job.sourceUrl ?? '');

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(job.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (original != null && original.scheme == 'https')
            IconButton(
              tooltip: l10n.importSourceLink,
              onPressed: () => launchUrl(original, mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.open_in_new_rounded),
            ),
          if (ImportFlow.canResync(job))
            IconButton(
              tooltip: l10n.importResync,
              icon: const Icon(Icons.sync_rounded),
              onPressed: _syncing || running || job.reading ? null : () => _resync(job),
            ),
          if (job.playlistId != null)
            IconButton(
              tooltip: l10n.openPlaylist,
              icon: const Icon(Icons.queue_music_rounded),
              onPressed: () => context.go(Routes.playlist(job.playlistId!)),
            ),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${job.origin.label} · ${l10n.matchedOf(job.matched, job.total)}${unmatched > 0 ? ' · ${l10n.nNotFound(unmatched)}' : ''}${dupes > 0 ? ' · ${l10n.nDuplicates(dupes)}' : ''}',
                    style: text.bodyMedium,
                  ),
                  const SizedBox(height: 10),
                  if (job.reading && !job.held) Text(l10n.importReadingPages, style: text.bodySmall),
                  if (job.problem != null)
                    Text(
                      job.problem == l10n.importIncomplete
                          ? l10n.importIncomplete
                          : '${l10n.importIncomplete} ${job.problem}',
                      style: text.bodySmall?.copyWith(color: scheme.error),
                    ),
                  ImportSavingBar(job: job, matching: running || job.reading),
                  if ((running || job.reading) && !job.held) ...[
                    LinearProgressIndicator(value: job.total == 0 ? 0 : done / job.total),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Text(l10n.matchingLocalFilesFirstThenOnline(done, job.total), style: text.bodySmall),
                        ),
                        TextButton.icon(
                          onPressed: () => ref.read(importFlowProvider).pause(job.id),
                          icon: const Icon(Icons.pause_rounded),
                          label: Text(l10n.pause),
                        ),
                      ],
                    ),
                  ] else if (job.pending > 0 || job.held && job.reading) ...[
                    if (job.message != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(job.message!, style: text.bodySmall?.copyWith(color: scheme.tertiary)),
                      ),
                    FilledButton.tonalIcon(
                      onPressed: () => unawaited(
                        ref
                            .read(importFlowProvider)
                            .resume(
                              job,
                              confirm: (change) => mounted ? confirmImportSync(context, change) : Future.value(false),
                            ),
                      ),
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: Text(job.reading ? l10n.importResume : l10n.resumeMatchingLeft(job.pending)),
                    ),
                  ] else ...[
                    if (job.matched > 0) _ImportStorage(job.id),
                    if (job.matched > 0 && job.playlistId != null) LyricsBatchBar(jobId: job.id),
                    // Imports from before songs went in by themselves.
                    if (job.playlistId == null && job.matched > 0)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: FilledButton.icon(
                          onPressed: () => ref.read(importRepositoryProvider).writePlaylist(job.id),
                          icon: const Icon(Icons.playlist_add_rounded),
                          label: Text(l10n.createPlaylistN(job.matched)),
                        ),
                      ),
                    FindTheRest(jobIds: [job.id], notFound: unmatched),
                    TextButton.icon(
                      icon: const Icon(Icons.folder_copy_outlined),
                      label: Text(l10n.linkLocal),
                      onPressed: _syncing
                          ? null
                          : () async {
                              setState(() => _syncing = true);
                              final messenger = ScaffoldMessenger.maybeOf(context);
                              try {
                                final n = await ref.read(importRepositoryProvider).linkLocalFiles(job.id);
                                if (mounted) {
                                  messenger?.showSnackBar(
                                    SnackBar(content: Text('${l10n.linkLocalDone} · ${l10n.nSongs(n)}')),
                                  );
                                }
                              } on Object {
                                if (mounted) messenger?.showSnackBar(SnackBar(content: Text(l10n.importScanFailed)));
                              } finally {
                                if (mounted) setState(() => _syncing = false);
                              }
                            },
                    ),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final (f, label) in [
                        (_Filter.all, l10n.xAll(job.total)),
                        (_Filter.unmatched, l10n.notFound(unmatched)),
                        (_Filter.matched, l10n.matched(job.matched)),
                        if (dupes > 0) (_Filter.duplicates, l10n.duplicates(dupes)),
                      ])
                        ChoiceChip(
                          label: Text(label),
                          selected: _filter == f,
                          onSelected: (_) => setState(() {
                            _filter = f;
                            _page = 0;
                          }),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (last > 0)
            SliverToBoxAdapter(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: l10n.importPrevious,
                    onPressed: page == 0 ? null : () => setState(() => _page = page - 1),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Text('${page + 1} / ${last + 1}'),
                  IconButton(
                    tooltip: l10n.importNext,
                    onPressed: page == last ? null : () => setState(() => _page = page + 1),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            ),
          SliverList.builder(
            itemCount: shown.length,
            itemBuilder: (_, i) => _ItemTile(item: shown[i]),
          ),
          SliverPadding(padding: EdgeInsets.only(bottom: bottomInset(context))),
        ],
      ),
    );
  }
}

class _ImportStorage extends ConsumerWidget {
  const _ImportStorage(this.jobId);
  final int jobId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final counts = ref.watch(importStorageProvider(jobId)).value;
    if (counts == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Wrap(
        spacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            l10n.importStorageSummary(fmtNum(counts.cached), fmtNum(counts.local), fmtNum(counts.online)),
            style: Theme.of(context).textTheme.labelLarge,
          ),
          if (counts.cached > 0)
            TextButton.icon(
              icon: const Icon(Icons.offline_pin_rounded, size: 16),
              label: Text(l10n.importOfflineAction),
              onPressed: () => context.go('${Routes.library}?offline=1'),
            ),
          if (counts.cached > 0)
            Text(
              l10n.importCachedNote,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
        ],
      ),
    );
  }
}

class _ItemTile extends ConsumerWidget {
  const _ItemTile({required this.item});
  final ImportItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final w = item.wanted;
    final t = item.track;
    final cached =
        t != null &&
        t.sourceId != 'local' &&
        ref.watch(offlineSongsProvider.select((v) => v.value?.cached.contains(t.id) == true));
    final runner = ref.read(importRunnerProvider.notifier);
    final searching = ref.watch(importRunnerProvider.select((_) => runner.searching(item.id)));
    final Widget status = switch (item.status) {
      ImportItemStatus.pending => Text(searching ? l10n.importLooking : l10n.waiting, style: text.bodySmall),
      ImportItemStatus.duplicate => Text(l10n.duplicateOfSkipped((item.duplicateOf ?? 0) + 1), style: text.bodySmall),
      ImportItemStatus.skipped => Text(l10n.skipped, style: text.bodySmall),
      ImportItemStatus.unmatched => Text(
        item.matchSource == 'error' ? l10n.error(item.note ?? '') : item.note ?? l10n.noGoodMatchFound,
        style: text.bodySmall?.copyWith(color: scheme.error),
      ),
      ImportItemStatus.matched => Row(
        children: [
          Icon(
            cached ? Icons.offline_pin_rounded : sourceIcon(item.matchSource),
            size: 14,
            color: cached ? scheme.primary : scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              '${item.needsReview
                  ? l10n.importReviewNeeded
                  : t == null
                  ? l10n.noGoodMatchFound
                  : t.sourceId == 'local'
                  ? l10n.importDevice
                  : cached
                  ? l10n.cachedInLibrary
                  : l10n.importAvailable} · ${t?.title ?? ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.bodySmall,
            ),
          ),
        ],
      ),
    };
    return ListTile(
      leading: Artwork(path: t?.artworkPath ?? w.artworkUrl, size: 44, seed: w.album),
      title: Text(
        '${w.title} – ${w.artist.isEmpty ? l10n.unknownArtist : w.artist}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [status]),
      onTap: item.status == ImportItemStatus.pending
          ? () async {
              try {
                final found = await runner.playNext(item);
                if (context.mounted && found != null) await playTracksAnywhere(ref, [found]);
              } on Object catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(describeOnlineError(e))));
                }
              }
            }
          : t == null
          ? null
          : () => playTracksAnywhere(ref, [t]),
      trailing: item.status == ImportItemStatus.pending
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [TextButton(onPressed: () => showFixMatchSheet(context, ref, item), child: Text(l10n.fix))],
            ),
    );
  }
}

class FindTheRest extends ConsumerWidget {
  const FindTheRest({super.key, required this.jobIds, this.notFound = 1});
  final List<int> jobIds;
  final int notFound;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (notFound == 0) return const SizedBox.shrink();
    return FilledButton.tonalIcon(
      icon: const Icon(Icons.refresh_rounded),
      label: Text(l10n.importRecheck),
      onPressed: () async {
        final flow = ref.read(importFlowProvider);
        for (final id in jobIds) {
          await flow.retryUnmatched(id);
        }
      },
    );
  }
}

/// Pick the right song by hand: search local + online, each result with its
/// confidence; or mark "no match".
Future<void> showFixMatchSheet(BuildContext context, WidgetRef ref, ImportItem item) => showModalBottomSheet<void>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  builder: (_) => _FixMatchSheet(item: item),
);

class _FixMatchSheet extends ConsumerStatefulWidget {
  const _FixMatchSheet({required this.item});
  final ImportItem item;

  @override
  ConsumerState<_FixMatchSheet> createState() => _FixMatchSheetState();
}

class _FixMatchSheetState extends ConsumerState<_FixMatchSheet> {
  late final _query = TextEditingController(text: MatchScorer.queryFor(widget.item.wanted));
  Future<(List<ScoredCandidate>, Map<String, String>)>? _results;

  @override
  void initState() {
    super.initState();
    _results = _find();
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<(List<ScoredCandidate>, Map<String, String>)> _find() =>
      ref.read(matchServiceProvider).candidates(widget.item.wanted, _query.text);

  void _search() {
    final next = _find();
    setState(() => _results = next);
  }

  Future<void> _choose(ScoredCandidate c) async {
    final downloads = ref.read(importDownloaderProvider.notifier);
    final t = await ref.read(remoteTrackStoreProvider).ensure(c.track);
    final repo = ref.read(importRepositoryProvider);
    final w = widget.item.wanted;
    await repo.saveMatch(
      widget.item.id,
      trackId: t.id,
      confidence: c.score.value,
      source: manualSource,
      wanted: w.guessed
          ? w.copyWith(title: t.title, artists: t.artist.isEmpty ? w.artists : [t.artist], noAlts: true)
          : null,
    );
    await repo.refreshPlaylistOfItem(widget.item.id);
    downloads.autoSave(widget.item.jobId);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.item.wanted;
    final text = Theme.of(context).textTheme;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.8,
          child: Column(
            children: [
              ListTile(
                title: Text(l10n.fixMatch, style: text.titleLarge),
                subtitle: Text(
                  '${w.title} – ${w.artist}${w.durationMs > 0 ? ' · ${formatDuration(Duration(milliseconds: w.durationMs))}' : ''}',
                ),
                trailing: TextButton(
                  onPressed: () async {
                    final repo = ref.read(importRepositoryProvider);
                    await repo.rejectMatch(widget.item.id);
                    await repo.refreshPlaylistOfItem(widget.item.id);
                    if (context.mounted) Navigator.pop(context);
                  },
                  child: Text(l10n.noMatch),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  controller: _query,
                  onSubmitted: (_) => _search(),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: IconButton(icon: const Icon(Icons.arrow_forward_rounded), onPressed: _search),
                  ),
                ),
              ),
              if (w.guessed && w.spellings.length > 1)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final q in w.spellings.map(MatchScorer.queryFor).toSet())
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: ActionChip(
                            label: Text(q, maxLines: 1),
                            onPressed: () {
                              _query.text = q;
                              _search();
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              Expanded(
                child: FutureBuilder(
                  future: _results,
                  builder: (context, snap) {
                    if (snap.connectionState != ConnectionState.done) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snap.hasError) {
                      return ErrorText(
                        snap.error!,
                        text: describeOnlineError(snap.error!),
                        stack: snap.stackTrace,
                        where: 'import search',
                      );
                    }
                    final (list, errors) = snap.data!;
                    return ListView(
                      children: [
                        for (final e in errors.entries)
                          ListTile(
                            dense: true,
                            leading: const Icon(Icons.cloud_off_rounded),
                            title: Text('${e.key}: ${e.value}'),
                          ),
                        if (list.isEmpty) ListTile(title: Text(l10n.nothingFoundTryOtherWords)),
                        for (final c in list)
                          ListTile(
                            leading: Artwork(path: c.track.artworkPath, size: 44, seed: c.track.album),
                            title: Text(c.track.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${c.track.displayArtist} · ${sourceLabel(c.track)}'
                                  '${c.track.durationMs > 0 ? ' · ${formatDuration(c.track.duration)}' : ''}'
                                  '${c.score.note == null ? '' : ' · ${c.score.note}'}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 3),
                                ConfidenceChip(level: c.score.confidence, value: c.score.value),
                              ],
                            ),
                            isThreeLine: true,
                            onTap: () => _choose(c),
                            trailing: IconButton(
                              tooltip: l10n.listen,
                              icon: const Icon(Icons.play_circle_outline_rounded),
                              onPressed: () => playTracksAnywhere(ref, [c.track]),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
