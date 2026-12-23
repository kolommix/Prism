import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/l10n.dart';
import '../../playlists/domain/playlist_share.dart';
import '../data/import_repository.dart';
import '../data/network_check.dart';
import '../data/photo_reader.dart';
import '../domain/external_track.dart';
import '../domain/import_intake.dart';
import '../domain/import_parsers.dart';
import '../domain/link_parser.dart';
import '../domain/online_error.dart';
import '../domain/photo_songs.dart';
import '../services/link_only/link_modules.dart';
import '../services/music_service_module.dart';
import 'online_providers.dart';
import 'import_downloader.dart';

typedef ConfirmSync = Future<bool> Function(ResyncResult change);

/// Everything an import does between "here is a link or file" and "the songs
/// are arriving". There is no preview step: tracks go in as they are found, and
/// the uncertain ones wait in the Review list.
class ImportFlow {
  ImportFlow(this._ref, {this.pageTimeout = const Duration(minutes: 1)});
  final Ref _ref;
  final Duration pageTimeout;

  // Bound each network read separately. A long playlist and time spent
  // paused or reviewing changes must not count towards this deadline.
  Future<bool> _next(StreamIterator<ImportedList> it) =>
      it.moveNext().timeout(pageTimeout, onTimeout: () => throw OnlineException(OnlineErrorKind.server));

  void _release(StreamIterator<ImportedList> it) {
    // An async* producer blocked on I/O may never complete cancel().
    unawaited(it.cancel().catchError((Object _) {}));
  }

  Stream<ImportedList> _bounded(Stream<ImportedList> pages) async* {
    final it = StreamIterator(pages);
    try {
      while (await _next(it)) {
        yield it.current;
      }
    } finally {
      _release(it);
    }
  }

  final _reading = <int, StreamIterator<ImportedList>>{};
  final _paused = <int, Completer<void>>{};
  final _opening = <String, Future<int>>{};

  /// Reads what a link points to. Throws [OnlineException]; "offline" only
  /// when the internet really is gone (see NetworkCheck).
  Future<List<ImportedList>> readLink(ParsedLink link) async {
    try {
      return await _readLink(link);
    } on OnlineException catch (e) {
      throw await _ref.read(networkCheckProvider).explain(e);
    }
  }

  Future<List<ImportedList>> _readLink(ParsedLink link) async => [await MusicServiceModule.collect(_bounded(_linkPages(link)))];

  Stream<ImportedList> _linkPages(ParsedLink link) async* {
    var target = link;
    if (link.kind == LinkKind.shortLink) {
      final full = parseMusicLink((await followRedirects(link.url)).toString());
      if (full == null || full.kind == LinkKind.shortLink || full.service != link.service) {
        throw OnlineException(OnlineErrorKind.notFound, service: link.service);
      }
      target = full;
    }
    final reader = _ref.read(onlineHubProvider).linkReader(target.service);
    await for (final page in reader.linkPages(target)) {
      yield ImportedList(name: page.name, origin: page.origin, tracks: page.tracks, sourceUrl: target.canonicalUrl);
    }
  }

  Future<int> startLink(ParsedLink link, {ConfirmSync? confirm}) async {
    try {
      return await startPages(_linkPages(link), confirm: confirm);
    } on OnlineException catch (e) {
      throw await _ref.read(networkCheckProvider).explain(e);
    }
  }

  /// Reads a playlist file (CSV, JSON, M3U, .liner).
  List<ImportedList> readFile(String name, String text) => parseImportFile(name, text);

  Future<List<ImportedList>> parseFile(String name, String text) async {
    if (text.length < 65536) return readFile(name, text);
    try {
      return await Isolate.run(() => parseImportFile(name, text));
    } on ImportFormatException {
      // Re-create the localized error in the UI isolate.
      return readFile(name, text);
    }
  }

  /// Reads the song names in screenshots or photos of a playlist (several
  /// pictures of one long list become one list). Nothing leaves the device;
  /// the songs are then found like any other import.
  Future<List<ImportedList>> readPhotos(List<String> paths, {PhotoReader reader = const PhotoReader()}) async {
    final songs = <ExternalTrack>[];
    var readAny = false;
    for (final path in paths) {
      try {
        songs.addAll(songsFromPhoto(await reader.read(path)));
        readAny = true;
      } on PhotoReadException {
        // Try the other pictures.
      }
    }
    if (!readAny) throw ImportFormatException(l10n.photoCantRead);
    final unique = dedupeSongs(songs);
    if (unique.isEmpty) throw ImportFormatException(l10n.photoNoSongs);
    return [
      ImportedList(name: l10n.photoListName(dateShort(DateTime.now())), origin: OnlineService.file, tracks: unique),
    ];
  }

  /// Reads a piece of text: a shared playlist, a link or a file path.
  Future<List<ImportedList>> readText(String text) async {
    switch (classifyImportText(text)) {
      case SharedPlaylistInput(:final text):
        return [decodeSharedPlaylist(text)];
      case ServiceLinkInput(:final link):
        return readLink(link);
      case FileInput(:final path):
        return parseFile(path, decodeImportBytes(await File(path).readAsBytes()));
      case PhotosInput(:final paths):
        return readPhotos(paths);
      case UnknownInput():
        throw ImportFormatException(l10n.notALinkPrismCanRead);
    }
  }

  Future<List<int>> start(List<ImportedList> lists, {ConfirmSync? confirm}) async => [
    for (final list in lists) await startPages(Stream.value(list), confirm: confirm),
  ];

  /// The caller can navigate as soon as the first transaction commits.
  /// The iterator is owned by this app-scoped provider, never by a route.
  Future<int> startPages(Stream<ImportedList> pages, {ConfirmSync? confirm}) async {
    final iterator = StreamIterator(pages);
    try {
      if (!await _next(iterator)) throw OnlineException(OnlineErrorKind.badResponse);
      final source = iterator.current.sourceUrl;
      if (source == null) return await _begin(iterator, confirm);
      final existing = _opening[source];
      if (existing != null) {
        _release(iterator);
        return await existing;
      }
      final opening = _opening[source] = _begin(iterator, confirm);
      try {
        return await opening;
      } finally {
        _opening.remove(source);
      }
    } on Object {
      _release(iterator);
      rethrow;
    }
  }

  Future<int> _begin(StreamIterator<ImportedList> it, ConfirmSync? confirm) async {
    final repo = _ref.read(importRepositoryProvider);
    final first = it.current;
    final old = await repo.jobForSource(first.sourceUrl);
    if (old != null) {
      if (_reading.containsKey(old.id)) {
        _release(it);
        return old.id;
      }
      final all = [...first.tracks];
      while (await _next(it)) {
        all.addAll(it.current.tracks);
      }
      await _replace(
        old,
        ImportedList(name: first.name, origin: first.origin, sourceUrl: first.sourceUrl, tracks: all),
        confirm,
      );
      return old.id;
    }
    // Photos and inline shares have no durable source to reopen after a crash.
    final size = first.sourceUrl == null ? first.tracks.length : first.tracks.length.clamp(0, 100);
    final id = await repo.createJob(
      ImportedList(
        name: first.name,
        origin: first.origin,
        sourceUrl: first.sourceUrl,
        tracks: first.tracks.take(size).toList(),
      ),
      skipDuplicates: false,
      progressive: true,
    );
    _reading[id] = it;
    unawaited(_ref.read(importRunnerProvider.notifier).run(id));
    unawaited(_continue(id, it, size));
    return id;
  }

  Future<void> _continue(int id, StreamIterator<ImportedList> it, int offset) async {
    final repo = _ref.read(importRepositoryProvider);
    var count = offset;
    bool active() => _ref.mounted && identical(_reading[id], it);
    try {
      do {
        final page = it.current;
        for (var i = offset; i < page.tracks.length; i += 100) {
          if (_paused[id] case final gate?) await gate.future;
          if (!active()) return;
          final batch = page.tracks.sublist(i, (i + 100).clamp(0, page.tracks.length));
          await repo.appendPage(id, count, batch);
          count += batch.length;
          if (active()) unawaited(_ref.read(importRunnerProvider.notifier).run(id));
        }
        offset = 0;
        if (_paused[id] case final gate?) await gate.future;
      } while (active() && await _next(it));
      if (active()) await repo.reading(id, false);
    } on Object catch (e) {
      if (active()) await repo.reading(id, false, problem: describeOnlineError(e));
    } finally {
      if (active()) {
        _reading.remove(id);
        unawaited(_ref.read(importRunnerProvider.notifier).run(id));
      }
      _release(it);
    }
  }

  Future<void> pause(int id) async {
    if (_reading.containsKey(id)) _paused.putIfAbsent(id, Completer<void>.new);
    await _ref.read(importRunnerProvider.notifier).pause(id);
  }

  Future<void> resume(ImportJob job, {ConfirmSync? confirm}) async {
    final id = job.id;
    final repo = _ref.read(importRepositoryProvider);
    await repo.hold(id, false);
    _paused.remove(id)?.complete();
    if (job.reading && !_reading.containsKey(id)) {
      // The app closed while the user had paused the reader.
      await repo.reading(id, false, problem: l10n.importIncomplete);
      if (canResync(job)) {
        try {
          await resync(job, confirm: confirm);
        } on Object catch (e) {
          await repo.reading(id, false, problem: describeOnlineError(e));
        }
      }
    }
    if (_ref.mounted) await _ref.read(importRunnerProvider.notifier).run(id, force: true);
  }

  Future<void> cancel(int id) async {
    final it = _reading.remove(id);
    _paused.remove(id)?.complete();
    await _ref.read(importRunnerProvider.notifier).pause(id);
    if (it != null) _release(it);
  }

  Future<void> _replace(ImportJob job, ImportedList list, ConfirmSync? confirm) async {
    final repo = _ref.read(importRepositoryProvider);
    final preview = await repo.resync(job.id, list, preview: true, allowEmpty: true);
    if (preview.removed > 0 || preview.moved > 0 || list.tracks.isEmpty) {
      if (confirm == null || !await confirm(preview)) return;
    }
    await repo.resync(job.id, list, allowEmpty: true);
    unawaited(_ref.read(importRunnerProvider.notifier).run(job.id, force: true));
  }

  Future<void> resync(ImportJob job, {ConfirmSync? confirm}) async {
    final source = job.sourceUrl;
    if (source == null || _reading.containsKey(job.id)) throw OnlineException(OnlineErrorKind.unsupported);
    final ImportedList fresh;
    if (source.startsWith('prism-account://')) {
      final service = _ref.read(onlineHubProvider).module(job.origin);
      if (service == null) throw OnlineException(OnlineErrorKind.disabled, service: job.origin);
      fresh = await MusicServiceModule.collect(_bounded(service.likesPages()));
    } else if (parseMusicLink(source) case final link?) {
      fresh = (await readLink(link)).single;
    } else {
      final lists = await _reread(source);
      fresh = lists.firstWhere(
        (l) => l.sourceUrl == source,
        orElse: () => throw OnlineException(OnlineErrorKind.notFound),
      );
    }
    await _replace(job, fresh, confirm);
  }

  /// A file source is the path, plus "#name" for one list of several.
  Future<List<ImportedList>> _reread(String source) async {
    final hash = source.lastIndexOf('#');
    final path = hash > 0 && !File(source).existsSync() ? source.substring(0, hash) : source;
    final file = File(path);
    if (!await file.exists()) throw ImportFormatException(l10n.importErrorFileGone(path));
    return parseFile(path, decodeImportBytes(await file.readAsBytes()));
  }

  /// Looks again for the songs nothing was found for (say, YouTube was just
  /// turned on). Songs the user marked "no match" stay as they are.
  Future<void> retryUnmatched(int jobId) async {
    await _ref.read(importRepositoryProvider).requeueUnmatched(jobId);
    unawaited(_ref.read(importRunnerProvider.notifier).run(jobId, force: true, low: true));
  }

  Future<void> disconnect(MusicServiceModule module) async {
    final repo = _ref.read(importRepositoryProvider);
    final hub = _ref.read(onlineHubProvider);
    await module.disconnect();
    hub.notify();
    for (final id in _reading.keys.toList()) {
      final job = await repo.watchJob(id).first;
      if (job?.origin == module.service) await cancel(id);
    }
    await repo.expireMetadata(disconnect: module.service);
  }

  Future<void> resumeAll() async {
    final repo = _ref.read(importRepositoryProvider);
    await repo.expireMetadata();
    await repo.pruneCache();
    final backoff = _ref.read(importBackoffProvider);
    for (final id in await backoff.interruptedSaves()) {
      if (!_ref.mounted) return;
      final job = await repo.watchJob(id).first;
      if (job != null && !job.held && _ref.mounted) {
        _ref.read(importDownloaderProvider.notifier).autoSave(id);
      } else {
        await backoff.saving(id, false);
      }
    }
    for (final id in await repo.unfinished()) {
      if (!_ref.mounted) return;
      final job = await repo.watchJob(id).first;
      if (job == null || job.held) continue;
      if (job.reading && !_reading.containsKey(id)) {
        // Re-read to a complete snapshot. Never append a guessed offset.
        await repo.reading(id, false, problem: l10n.importIncomplete);
        if (canResync(job)) {
          unawaited(resync(job).catchError((Object e) => repo.reading(id, false, problem: describeOnlineError(e))));
        }
      }
      unawaited(_ref.read(importRunnerProvider.notifier).run(id));
    }
  }

  void dispose() {
    for (final it in _reading.values) {
      _release(it);
    }
    _reading.clear();
    for (final gate in _paused.values) {
      gate.complete();
    }
    _paused.clear();
  }

  /// True when [job] can be read again from where it came from.
  static bool canResync(ImportJob job) {
    final s = job.sourceUrl;
    if (s == null || s.isEmpty) return false;
    return s.startsWith('prism-account://') || parseMusicLink(s) != null || job.origin == OnlineService.file;
  }
}

final importFlowProvider = Provider<ImportFlow>((ref) {
  final flow = ImportFlow(ref);
  ref.onDispose(flow.dispose);
  return flow;
});
