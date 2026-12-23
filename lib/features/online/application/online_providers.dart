import '../../../core/diagnostics/error_log.dart';

import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/providers.dart';
import '../../library/application/library_providers.dart';
import '../../library/domain/track.dart';
import '../../player/application/player_providers.dart';
import '../../settings/application/settings_controller.dart';
import '../data/import_repository.dart';

import '../data/remote_track_store.dart';
import '../data/stream_cache.dart';
import '../domain/external_track.dart';
import '../domain/online_error.dart';
import '../services/music_service_module.dart';

import 'match_service.dart';
import 'import_downloader.dart';
import 'online_hub.dart';
import '../../../l10n/l10n.dart';

final onlineHubProvider = Provider<OnlineHub>((ref) => throw UnimplementedError('override in bootstrap'));

/// Re-emits whenever modules / flags / accounts change.
final onlineRevisionProvider = StreamProvider<int>((ref) {
  final hub = ref.watch(onlineHubProvider);
  return hub.revisions;
});

final streamCacheProvider = Provider<StreamCache>((ref) => ref.watch(onlineHubProvider).cache);

final remoteTrackStoreProvider = Provider<RemoteTrackStore>((ref) => RemoteTrackStore(ref.watch(appDatabaseProvider)));

final importRepositoryProvider = Provider<ImportRepository>((ref) => ImportRepository(ref.watch(appDatabaseProvider)));

final matchServiceProvider = Provider<MatchService>((ref) {
  final hub = ref.watch(onlineHubProvider);
  final repo = ref.watch(libraryRepositoryProvider);
  return MatchService(
    localSearch: (q) => repo.search(q, limit: 40),
    localByUri: repo.trackByUri,
    playable: () => hub.playable,
    exists: (t) => File(t.uri).exists(),
  );
});

/// Account of a service (null = not connected). Errors are kept per service.
final accountProvider = FutureProvider.family<AccountInfo?, OnlineService>((ref, s) async {
  ref.watch(onlineRevisionProvider);
  final m = ref.watch(onlineHubProvider).module(s);
  if (m == null || !m.features.contains(ModuleFeature.login)) return null;
  final repo = ref.read(importRepositoryProvider);
  try {
    return await m.account();
  } on OnlineException catch (e) {
    if (e.kind == OnlineErrorKind.auth) await repo.expireMetadata(disconnect: s);
    rethrow;
  }
});

final importJobsProvider = StreamProvider.autoDispose.family<List<ImportJob>, int>(
  (ref, page) => ref.watch(importRepositoryProvider).watchJobs(limit: 41, offset: page * 40),
);

final importJobProvider = StreamProvider.autoDispose.family<ImportJob?, int>(
  (ref, id) => ref.watch(importRepositoryProvider).watchJob(id),
);

final importStorageProvider = StreamProvider.autoDispose.family<({int local, int cached, int online}), int>((ref, id) {
  final ids = ref.watch(offlineSongsProvider).value?.cached ?? const <int>{};
  return ref.watch(importRepositoryProvider).watchStorage(id, ids);
});

/// Songs waiting for a yes or no, across all imports.
final importReviewProvider = StreamProvider.autoDispose.family<List<ImportItem>, int>(
  (ref, page) => ref.watch(importRepositoryProvider).watchReview(limit: 61, offset: page * 60),
);

typedef ImportPageKey = ({int id, int page, ImportItemStatus? status});
const importPageSize = 60;
final importItemsProvider = StreamProvider.autoDispose.family<List<ImportItem>, ImportPageKey>(
  (ref, key) => ref
      .watch(importRepositoryProvider)
      .watchItems(key.id, offset: key.page * importPageSize, limit: importPageSize, status: key.status),
);

/// Online part of the unified search: one entry per searchable service.
final onlineSearchProvider = FutureProvider.autoDispose.family<List<Track>, ({OnlineService service, String query})>((
  ref,
  key,
) async {
  ref.watch(onlineRevisionProvider);
  final q = key.query.trim();
  if (q.length < 2) return const [];
  // Debounce: typing fast must not burn API quota.
  var cancelled = false;
  ref.onDispose(() => cancelled = true);
  await Future<void>.delayed(const Duration(milliseconds: 450));
  if (cancelled) return const [];
  final m = ref.read(onlineHubProvider).module(key.service);
  if (m == null) throw OnlineException(OnlineErrorKind.disabled, service: key.service);
  return m
      .search(q, limit: 15)
      .timeout(
        const Duration(seconds: 16),
        onTimeout: () => throw OnlineException(OnlineErrorKind.server, service: key.service),
      );
});

/// Metadata never goes into RemoteTrackStore. The user explicitly chooses
/// catalogs and can search for the result on this device without leaking
/// a connected account's metadata into another provider.
final catalogSearchProvider = FutureProvider.autoDispose
    .family<List<ExternalTrack>, ({OnlineService service, String query})>((ref, key) async {
      ref.watch(onlineRevisionProvider);
      final query = key.query.trim();
      if (query.length < 2) return const [];
      await Future<void>.delayed(const Duration(milliseconds: 600));
      if (!ref.mounted) return const [];
      final module = ref.read(onlineHubProvider).module(key.service);
      if (module == null || !module.features.contains(ModuleFeature.catalogSearch)) {
        throw OnlineException(OnlineErrorKind.disabled, service: key.service);
      }
      return module
          .catalogSearch(query)
          .timeout(
            const Duration(seconds: 15),
            onTimeout: () => throw OnlineException(OnlineErrorKind.server, service: key.service),
          );
    });

/// Saves remote tracks (gives them ids) and plays them.
Future<void> playTracksAnywhere(WidgetRef ref, List<Track> tracks, {int startIndex = 0}) async {
  final context = ref.context;
  final saved = await ref.read(remoteTrackStoreProvider).ensureAll(tracks);
  if (!context.mounted) return;
  await ref.read(playerControllerProvider).playTracks(saved, startIndex: startIndex);
}

// --------------------------------------------------------------- matching

/// How long an import waits before it tries again by itself after a service
/// refused or the connection dropped: longer every time, at most an hour.
Duration importRetryDelay(int attempt) => Duration(minutes: const [2, 5, 10, 20, 40, 60][attempt.clamp(0, 5)]);

/// When a paused import may try again, also after a restart.
///
/// The timers live in memory, so before this every start of the app asked
/// YouTube right away, was refused again ("asks to slow down") and wrote
/// another error, no matter how often the import had just been paused.
class ImportBackoff {
  ImportBackoff(this._prefs);

  /// Null in tests: then nothing is remembered between starts.
  final SharedPreferencesAsync? _prefs;
  static const _prefix = 'import.backoff.';

  String _key(int jobId, String what) => '$_prefix$what.$jobId';

  // Matching can finish before the last files arrive. Only resume lists
  // which were actively saving, never the entire history after an upgrade.
  Future<void> saving(int jobId, bool active) async {
    try {
      final key = _key(jobId, 'saving');
      if (active) {
        await _prefs?.setBool(key, true);
      } else {
        await _prefs?.remove(key);
      }
    } on Object {
      // Preferences unavailable. Manual retry is still available.
    }
  }

  Future<Iterable<int>> interruptedSaves() async {
    try {
      const start = '${_prefix}saving.';
      final keys = await _prefs?.getKeys() ?? const <String>{};
      return [for (final key in keys) if (key.startsWith(start)) ?int.tryParse(key.substring(start.length))];
    } on Object {
      return const [];
    }
  }

  /// When [jobId] may try [what] again, or null when nothing is waiting.
  Future<DateTime?> until(int jobId, String what) async {
    final prefs = _prefs;
    if (prefs == null) return null;
    try {
      final ms = await prefs.getInt(_key(jobId, what));
      return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
    } on Object {
      return null;
    }
  }

  Future<void> set(int jobId, String what, DateTime at) async {
    try {
      await _prefs?.setInt(_key(jobId, what), at.millisecondsSinceEpoch);
    } on Object {
      // No prefs (tests): the in-memory timer still works.
    }
  }

  Future<void> clear(int jobId, String what) async {
    try {
      await _prefs?.remove(_key(jobId, what));
    } on Object {
      // Nothing to clear.
    }
  }
}

final importBackoffProvider = Provider<ImportBackoff>((ref) {
  try {
    return ImportBackoff(ref.watch(prefsProvider));
  } on Object {
    return ImportBackoff(null); // Tests without a settings store.
  }
});

class ImportRun {
  const ImportRun({required this.jobId, required this.done, required this.total, this.running = true});
  final int jobId;
  final int done;
  final int total;
  final bool running;
}

/// Only a bounded page lives in each worker. SQLite owns the backlog.
class _Work {
  bool stopped = false, again = false, low = false;
  int after = -1;
  bool localRunning = false, started = false;
  Future<void>? scan;
  Object? scanError;
  OnlineException? failure;
  final complete = Completer<void>();
  final written = Stopwatch()..start();
  bool published = false;
}

class ImportRunner extends Notifier<ImportRun?> {
  final _active = <int, _Work>{};
  final _retries = <int, Timer>{};
  final _attempts = <int, int>{};
  final _playing = <int, Future<Track?>>{};
  final _searching = <int, Completer<void>>{};
  final _lanes = [<Completer<void>>[], <Completer<void>>[], <Completer<void>>[]];
  int _busy = 0;
  static const workers = 2;

  @override
  ImportRun? build() {
    ref.onDispose(() {
      for (final job in _active.values) {
        job.stopped = true;
      }
      for (final timer in _retries.values) {
        timer.cancel();
      }
      for (final q in _lanes) {
        for (final c in q) {
          c.complete();
        }
        q.clear();
      }
    });
    return null;
  }

  bool isRunning(int id) => _active[id]?.stopped == false;
  bool searching(int item) => _searching.containsKey(item);
  void _notify(int id) {
    if (ref.mounted) state = ImportRun(jobId: id, done: 0, total: 0, running: _active.isNotEmpty);
  }

  Future<void> pause([int? jobId]) async {
    final id = jobId ?? state?.jobId;
    if (id == null) return;
    _active[id]?.stopped = true;
    ref.read(importDownloaderProvider.notifier).stop(id);
    _retries.remove(id)?.cancel();
    _notify(id);
    final repo = ref.read(importRepositoryProvider);
    await repo.hold(id, true);
    await repo.setState(id, ImportJobState.paused);
  }

  Future<void> _slot(int priority) async {
    if (_busy < workers) {
      _busy++;
      return;
    }
    final c = Completer<void>();
    _lanes[priority].add(c);
    await c.future;
  }

  void _release() {
    for (final q in _lanes) {
      if (q.isNotEmpty) {
        q.removeAt(0).complete();
        return;
      }
    }
    _busy--;
  }

  /// A tap takes the next available slot and joins an existing lookup.
  Future<Track?> playNext(ImportItem item) => _playing[item.id] ??= _resolve(item, priority: 0).whenComplete(() {
    _playing.remove(item.id);
  });

  Set<String> get _sources => ref.read(onlineHubProvider).playable.map((m) => m.playableSourceId!).toSet();

  Future<Track?> _resolve(ImportItem item, {required int priority, _Work? job}) async {
    final repo = ref.read(importRepositoryProvider);
    final matcher = ref.read(matchServiceProvider);
    final store = ref.read(remoteTrackStoreProvider);
    // A tap on an active song joins the entire transaction, including its
    // database write. Never bypass the two-slot limit or race a second save.
    final existing = _searching[item.id];
    if (existing != null) {
      await existing.future;
      if (!ref.mounted || job?.stopped == true) return null;
      final saved = await repo.item(item.id);
      return saved?.needsReview == false ? saved?.track : null;
    }
    await _slot(priority);
    Completer<void>? owner;
    try {
      if (!ref.mounted || job?.stopped == true || job?.failure != null) return null;
      final raced = _searching[item.id];
      if (raced != null) {
        await raced.future;
        if (!ref.mounted || job?.stopped == true) return null;
      }
      owner = _searching[item.id] = Completer<void>();
      final current = await repo.item(item.id);
      if (current == null || current.status != ImportItemStatus.pending) {
        return current?.needsReview == false ? current?.track : null;
      }
      _notify(item.jobId);
      final cached = (await repo.cached([item], _sources, retry: job?.low == true))[item.id];
      if (cached != null) {
        await repo.saveBatch([cached], remember: false);
      } else {
        final result = await matcher.match(item.wanted);
        if (!ref.mounted || job?.stopped == true) return null;
        final track = result.track == null ? null : await store.ensure(result.track!);
        await repo.saveBatch([
          (
            item: item,
            track: track,
            score: result.score.value,
            source: result.source,
            note: result.note,
            corrected: result.wanted,
          ),
        ]);
      }
      if (priority == 0) {
        await repo.writePlaylist(item.jobId, finish: false);
        if (ref.mounted) ref.read(importDownloaderProvider.notifier).autoSave(item.jobId);
        final saved = await repo.item(item.id);
        return saved?.needsReview == false ? saved?.track : null;
      }
    } finally {
      if (owner != null) {
        _searching.remove(item.id);
        owner.complete();
      }
      _release();
      _notify(item.jobId);
    }
    return null;
  }

  Future<void> run(int id, {bool force = false, bool low = false}) async {
    final prev = _active[id];
    if (prev != null) {
      if (prev.stopped && force) {
        await prev.complete.future;
        if (ref.mounted) await run(id, force: true, low: low);
      } else {
        prev.again = true;
        if (prev.started && !prev.localRunning && !prev.stopped) _scan(id, prev, ref.read(importRepositoryProvider));
      }
      return;
    }
    final job = _Work()..low = low;
    _active[id] = job;
    _notify(id);
    final repo = ref.read(importRepositoryProvider);
    final backoff = ref.read(importBackoffProvider);
    try {
      final info = await repo.watchJob(id).first;
      if (info == null || (info.held && !force)) return;
      if (force) await repo.hold(id, false);
      _retries.remove(id)?.cancel();
      final until = await backoff.until(id, 'match');
      final wait = until?.difference(DateTime.now()) ?? Duration.zero;
      if (wait > Duration.zero && !force) {
        job.failure = OnlineException(OnlineErrorKind.rateLimited, retryAfter: wait);
      }
      if (!ref.mounted || job.stopped) return;
      await repo.setState(id, ImportJobState.matching);
      do {
        job.again = false;
        job.started = true;
        if (!job.localRunning) _scan(id, job, repo);
        if (job.failure == null) await _catalog(id, job, repo);
        await job.scan;
        if (job.scanError case final e?) throw e;
        if (job.again && !job.stopped) continue;
        if (!ref.mounted || job.stopped) return;
        await repo.pruneCache();
        final latest = await repo.watchJob(id).first;
        if (latest == null || job.stopped) return;
        final pending = latest.pending;
        final saved = await repo.writePlaylist(id, finish: pending == 0 && !latest.reading);
        if (ref.mounted && !job.stopped && latest.matched > 0) {
          ref.read(importDownloaderProvider.notifier).autoSave(id);
        }
        if (pending == 0) {
          _attempts.remove(id);
          await backoff.clear(id, 'match');
          if (saved == null) await repo.setState(id, ImportJobState.review);
          if (ref.mounted && saved != null && !latest.reading && !job.stopped) {
            final s = ref.read(settingsProvider);
            if (s.onlineLyrics && (s.lyricsForNewTracks || s.lyricsForLibrary)) {
              try {
                final ids = await repo.acceptedTrackIds(id);
                if (ref.mounted && !job.stopped && ids.isNotEmpty) {
                  ref.read(libraryAdditionsProvider.notifier).publish(ids, jobId: id);
                }
              } on Object catch (e, st) {
                ErrorLog.instance.record(e, st, where: 'lyrics after playlist import');
              }
            }
          }
        } else if (job.failure case final error?) {
          final n = _attempts[id] ?? 0;
          _attempts[id] = n + 1;
          final delay = error.retryAfter ?? importRetryDelay(n);
          final retry = delay < const Duration(seconds: 1) ? const Duration(seconds: 1) : delay;
          await repo.setState(
            id,
            ImportJobState.paused,
            message: '${error.message} ${l10n.importRetryIn(retry.inMinutes.clamp(1, 1440))}',
          );
          await backoff.set(id, 'match', DateTime.now().add(retry));
          if (ref.mounted && !job.stopped) {
            _retries.remove(id)?.cancel();
            _retries[id] = Timer(retry, () => unawaited(run(id)));
          }
        } else {
          job.again = true;
        }
      } while (job.again && !job.stopped && ref.mounted);
    } on Object catch (e, st) {
      if (ref.mounted && !job.stopped) {
        ErrorLog.instance.record(e, st, where: 'import match');
        await repo.setState(id, ImportJobState.paused, message: describeOnlineError(e));
      }
    } finally {
      _active.remove(id);
      job.complete.complete();
      _notify(id);
    }
  }

  Future<void> _publish(int id, _Work job, ImportRepository repo) async {
    if (job.published && job.written.elapsedMilliseconds < 850) return;
    job.published = true;
    job.written.reset();
    await repo.writePlaylist(id, finish: false);
    if (ref.mounted && !job.stopped) ref.read(importDownloaderProvider.notifier).autoSave(id);
  }

  void _scan(int id, _Work job, ImportRepository repo) {
    job.localRunning = true;
    job.scan = _local(id, job, repo)
        .catchError((Object e) {
          job.scanError = e;
        })
        .whenComplete(() {
          job.localRunning = false;
        });
  }

  Future<void> _local(int id, _Work job, ImportRepository repo) async {
    final matcher = ref.read(matchServiceProvider);
    final store = ref.read(remoteTrackStoreProvider);
    final emptyLibrary = !await repo.hasLocalFiles();
    while (!job.stopped && ref.mounted) {
      final page = await repo.pendingItems(id, after: job.after);
      if (page.isEmpty || job.stopped) return;

      final hits = await repo.cached(page, _sources, retry: true);
      // Recheck local titles before committing an old remote match. A file
      // may have arrived via the picker, device sync or a watched folder.
      final remote = [
        for (final h in hits.values)
          if (h.source != manualSource && h.track != null && h.track!.sourceId != 'local') h.item,
      ];
      if (!emptyLibrary && remote.isNotEmpty) {
        final indexed = await repo.exactTitles(remote);
        for (final i in remote) {
          final local = await matcher.localOnly(i.wanted, indexed[i.wanted.title.toLowerCase()] ?? const []);
          if (local?.source == 'local') hits.remove(i.id);
        }
      }
      await repo.saveBatch(hits.values.toList(), remember: false);
      final todo = page.where((i) => !hits.containsKey(i.id)).toList();
      if (emptyLibrary && (_sources.isEmpty || todo.every((i) => i.wanted.libraryOnly))) {
        await repo.saveBatch([
          for (final i in todo)
            (
              item: i,
              track: null,
              score: 0.0,
              source: null,
              note: i.wanted.libraryOnly ? l10n.noGoodMatchFound : l10n.notInYourLibraryTurnOn,
              corrected: null,
            ),
        ], remember: false);
        job.after = page.last.position;
        await Future<void>.delayed(Duration.zero);
        continue;
      }
      final titles = await repo.exactTitles(todo);
      final localOnly = _sources.isEmpty;
      Future<MatchResult?> lookup(ImportItem item) async {
        final wanted = item.wanted;
        final hit = await matcher.localOnly(wanted, titles[wanted.title.toLowerCase()] ?? const []);
        if (hit != null || (!localOnly && !wanted.libraryOnly)) return hit;
        // Batch local misses and fuzzy results too. They need no network slot.
        return matcher.match(wanted);
      }

      final results = <(ImportItem, MatchResult)>[];
      for (var start = 0; start < todo.length; start += 8) {
        if (job.stopped) return;
        final chunk = todo.skip(start).take(8).toList();
        final found = await Future.wait([for (final i in chunk) lookup(i)]);
        for (var i = 0; i < chunk.length; i++) {
          if (found[i] case final result?) results.add((chunk[i], result));
        }
      }
      if (job.stopped) return;
      final saved = await store.ensureAll([for (final r in results) ?r.$2.track]);
      var index = 0;
      await repo.saveBatch([
        for (var n = 0; n < results.length; n++)
          (
            item: results[n].$1,
            track: results[n].$2.track == null ? null : saved[index++],
            score: results[n].$2.score.value,
            source: results[n].$2.source,
            note: results[n].$2.note,
            corrected: results[n].$2.wanted,
          ),
      ]);
      job.after = page.last.position;
      if (hits.isNotEmpty || results.isNotEmpty) await _publish(id, job, repo);
      await Future<void>.delayed(Duration.zero);
    }
  }

  Future<void> _catalog(int id, _Work job, ImportRepository repo) async {
    // Never spend a network slot on an unchecked position.
    while (!job.stopped && job.failure == null && ref.mounted) {
      final page = await repo.pendingItems(id, limit: 16, through: job.after);
      if (page.isEmpty) {
        if (!job.localRunning || job.scanError != null) return;
        await Future<void>.delayed(const Duration(milliseconds: 20));
        continue;
      }
      var cursor = 0;
      Future<void> worker() async {
        while (cursor < page.length && !job.stopped && job.failure == null && ref.mounted) {
          final i = page[cursor++];
          try {
            await _resolve(i, priority: job.low ? 2 : 1, job: job);
          } on OnlineException catch (e) {
            if (e.isTransient) {
              job.failure = e;
              return;
            }
            await repo.saveMatch(i.id, trackId: null, confidence: 0, note: e.message, source: 'error');
          } on Object catch (e, st) {
            if (job.stopped) return;
            ErrorLog.instance.record(e, st, where: 'import item');
            await repo.saveMatch(i.id, trackId: null, confidence: 0, note: l10n.error(e), source: 'error');
          }
          if (!job.stopped) await _publish(id, job, repo);
        }
      }

      await Future.wait([worker(), worker()]);
    }
  }
}

final importRunnerProvider = NotifierProvider<ImportRunner, ImportRun?>(ImportRunner.new);
