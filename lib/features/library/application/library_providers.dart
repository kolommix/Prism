import 'dart:async';

import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../../online/data/stream_cache.dart';
import '../../online/domain/link_parser.dart';
import '../../settings/application/settings_controller.dart';
import 'library_watcher.dart';
import '../data/audio_metadata_tag_reader.dart';
import '../data/library_repository.dart';
import '../data/trash_repository.dart';
import '../data/library_scanner.dart';
import '../domain/library_models.dart';
import '../domain/tag_reader.dart';
import '../domain/track.dart';

final libraryRepositoryProvider = Provider<LibraryRepository>(
  (ref) => LibraryRepository(ref.watch(appDatabaseProvider)),
);

final tagReaderProvider = Provider<TagReader>((ref) => AudioMetadataTagReader());

final libraryScannerProvider = Provider<LibraryScanner>(
  (ref) => LibraryScanner(
    repository: ref.watch(libraryRepositoryProvider),
    tagReader: ref.watch(tagReaderProvider),
    artworkDir: ref.watch(artworkDirProvider),
  ),
);

// ------------------------------------------------------------------ lists

class TrackSortNotifier extends Notifier<TrackSort> {
  @override
  TrackSort build() => TrackSort.title;
  void set(TrackSort sort) => state = sort;
}

final trackSortProvider = NotifierProvider<TrackSortNotifier, TrackSort>(TrackSortNotifier.new);

final tracksProvider = StreamProvider<List<Track>>(
  (ref) => ref.watch(libraryRepositoryProvider).watchTracks(sort: ref.watch(trackSortProvider)),
);

/// Bootstrap supplies the cache stream independently of account connectivity.
/// A library-only session needs no credentials or online module.
final offlineFileKeysProvider = StreamProvider<Set<String>>((ref) => const Stream.empty());

class OfflineSongs {
  const OfflineSongs({this.cached = const {}, this.visible = const {}});
  final Set<int> cached;
  final Set<int> visible;

  static final _upload = RegExp(r'\[([a-zA-Z0-9_-]+)\]\.[a-zA-Z0-9]+$');

  static OfflineSongs match(List<({int id, String source, String uri})> rows, Set<String> keys) {
    final imported = <String>{
      for (final row in rows)
        if (row.source == 'local')
          if (_upload.firstMatch(row.uri)?.group(1) case final String id) id,
    };
    final cached = <int>{}, visible = <int>{};
    for (final row in rows) {
      if (row.source == 'local' || !keys.contains(StreamCache.keyFor(row.source, row.uri))) continue;
      cached.add(row.id);
      if (row.source == 'youtube' && imported.contains(parseMusicLink(row.uri)?.id)) continue;
      visible.add(row.id);
    }
    return OfflineSongs(cached: Set.unmodifiable(cached), visible: Set.unmodifiable(visible));
  }
}

/// Keep playlist and favorite ids intact. No cache path becomes a local row
/// and no duplicate is shown if the exact upload is already in imported_music.
final offlineSongsProvider = StreamProvider<OfflineSongs>((ref) {
  final keys = ref.watch(offlineFileKeysProvider).value;
  if (keys == null || keys.isEmpty) return Stream.value(const OfflineSongs());
  return ref
      .watch(libraryRepositoryProvider)
      .watchOfflineCandidates()
      .map((rows) => OfflineSongs.match(rows, keys))
      .distinct((a, b) => setEquals(a.cached, b.cached) && setEquals(a.visible, b.visible));
});

Set<int> _visibleOffline(Ref ref) => ref.watch(offlineSongsProvider).value?.visible ?? const <int>{};

/// File-management tools deliberately stay on tracksProvider.
final librarySongsProvider = StreamProvider<List<Track>>(
  (ref) => ref
      .watch(libraryRepositoryProvider)
      .watchTracks(sort: ref.watch(trackSortProvider), offlineIds: _visibleOffline(ref)),
);

final albumsProvider = StreamProvider<List<AlbumSummary>>(
  (ref) => ref.watch(libraryRepositoryProvider).watchAlbums(offlineIds: _visibleOffline(ref)),
);

final artistsProvider = StreamProvider<List<ArtistSummary>>(
  (ref) => ref.watch(libraryRepositoryProvider).watchArtists(offlineIds: _visibleOffline(ref)),
);

final folderSummariesProvider = StreamProvider<List<FolderSummary>>(
  (ref) => ref.watch(libraryRepositoryProvider).watchFolderSummaries(),
);

final libraryFoldersProvider = StreamProvider<List<String>>(
  (ref) => ref.watch(libraryRepositoryProvider).watchFolders(),
);

final albumTracksProvider = StreamProvider.family<List<Track>, ({String album, String artist})>(
  (ref, key) =>
      ref.watch(libraryRepositoryProvider).watchAlbumTracks(key.album, key.artist, offlineIds: _visibleOffline(ref)),
);

final artistTracksProvider = StreamProvider.family<List<Track>, String>(
  (ref, artist) => ref.watch(libraryRepositoryProvider).watchArtistTracks(artist, offlineIds: _visibleOffline(ref)),
);

final folderTracksProvider = StreamProvider.family<List<Track>, String>(
  (ref, folder) => ref.watch(libraryRepositoryProvider).watchFolderTracks(folder),
);

final favoriteIdsProvider = StreamProvider<Set<int>>((ref) => ref.watch(libraryRepositoryProvider).watchFavoriteIds());

final favoriteTracksProvider = StreamProvider<List<Track>>(
  (ref) => ref.watch(libraryRepositoryProvider).watchFavoriteTracks(),
);

// ----------------------------------------------------------------- search

class SearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';
  void set(String q) => state = q;
}

final searchQueryProvider = NotifierProvider<SearchQueryNotifier, String>(SearchQueryNotifier.new);

final searchResultsProvider = FutureProvider<List<Track>>((ref) async {
  final q = ref.watch(searchQueryProvider);
  if (q.trim().isEmpty) return const [];
  // Re-run when the library changes (e.g. during a scan).
  ref.watch(librarySongsProvider);
  return ref.watch(libraryRepositoryProvider).search(q, offlineIds: _visibleOffline(ref));
});

// ------------------------------------------------------------------- scan

/// Drives folder scans and exposes the latest progress (null = idle).
class ScanController extends Notifier<ScanProgress?> {
  StreamIterator<ScanProgress>? _scan;
  Future<void> _tail = Future.value();
  bool _disposed = false;

  @override
  ScanProgress? build() {
    ref.onDispose(() {
      _disposed = true;
      unawaited(_scan?.cancel());
    });
    return null;
  }

  bool get isScanning => state != null && state is! ScanFinished;

  Future<void> addFolder(String path) => addFolders([path]);

  Future<void> addFolders(List<String> paths) => _enqueue(() async {
    final repo = ref.read(libraryRepositoryProvider);
    final roots = distinctMusicRoots(paths);
    final registered = await repo.folders();
    for (final path in roots) {
      if (!registered.any((root) => withinMusicFolder(root, path))) {
        await repo.addFolder(path);
      }
    }
    await _run(ref.read(libraryScannerProvider).scanFolders(roots));
  });

  /// Dropping files explicitly restores the chosen paths.
  Future<void> addFiles(List<String> paths) => _enqueue(() async {
    if (paths.isEmpty) return;
    final repo = ref.read(libraryRepositoryProvider);
    for (final path in paths) {
      await repo.restoreRemoved(path);
    }
    await _run(ref.read(libraryScannerProvider).scanFiles(paths));
  });

  Future<void> removeFolder(String path) => _enqueue(() => ref.read(libraryRepositoryProvider).removeFolder(path));

  Future<void> rescanAll() => _enqueue(() => _run(ref.read(libraryScannerProvider).scanAll()));

  Future<void> rescanFolder(String path) => _enqueue(() => _run(ref.read(libraryScannerProvider).scanFolders([path])));

  Future<void> refreshWatched({
    required List<String> roots,
    required Set<String> directories,
    required Set<String> files,
    required Set<String> retry,
    required bool Function() active,
  }) => _enqueue(() async {
    if (!active()) return;
    final registered = (await ref.read(libraryRepositoryProvider).folders()).map(libraryPathKey).toSet();
    final selected = roots.where((root) => registered.contains(libraryPathKey(root))).toList();
    bool withinSelected(String path) => selected.any((root) => withinMusicFolder(root, path));
    if (selected.isEmpty || !active()) return;
    await _run(
      ref
          .read(libraryScannerProvider)
          .scanChanges(
            roots: selected,
            dirs: directories.where(withinSelected).toSet(),
            files: files.where(withinSelected).toSet(),
            retry: retry,
            active: active,
          ),
      showProgress: false,
    );
  });

  Future<void> _enqueue(Future<void> Function() work) {
    final result = _tail.then((_) async {
      if (!_disposed) await work();
    });
    _tail = result.catchError((Object _) {});
    return result;
  }

  Future<void> _run(Stream<ScanProgress> stream, {bool showProgress = true}) async {
    if (_disposed) return;
    final scan = _scan = StreamIterator(stream);
    try {
      while (await scan.moveNext() && !_disposed) {
        if (scan.current case ScanFinished(:final newTrackIds) when newTrackIds.isNotEmpty) {
          ref.read(libraryAdditionsProvider.notifier).publish(newTrackIds);
        }
        if (showProgress) state = scan.current;
      }
    } finally {
      await scan.cancel();
      _scan = null;
      if (!_disposed && showProgress && state is! ScanFinished) state = null;
    }
  }
}

/// Songs the user took out of Prism (their files stay).
final trashRepositoryProvider = Provider((ref) => TrashRepository(ref.watch(appDatabaseProvider)));
final trashItemsProvider = StreamProvider((ref) => ref.watch(trashRepositoryProvider).watch());
final trashCountProvider = Provider((ref) => ref.watch(trashItemsProvider).whenData((items) => items.length));

final removedTracksProvider = StreamProvider((ref) => ref.watch(libraryRepositoryProvider).watchRemoved());

final scanControllerProvider = NotifierProvider<ScanController, ScanProgress?>(ScanController.new);

/// Also includes quiet changes discovered by the folder watcher. Subscribers
/// can process just the new tracks without reloading the library.
typedef AddedTracks = ({List<int> ids, int? jobId});

class LibraryAdditions extends Notifier<AddedTracks> {
  @override
  AddedTracks build() => (ids: const [], jobId: null);

  void publish(List<int> ids, {int? jobId}) => state = (ids: List<int>.unmodifiable(ids), jobId: jobId);
}

final libraryAdditionsProvider = NotifierProvider<LibraryAdditions, AddedTracks>(LibraryAdditions.new);

final libraryWatcherProvider = Provider<LibraryWatcher>((ref) {
  final watcher = LibraryWatcher(
    ref.watch(libraryRepositoryProvider).watchFolders,
    ref.watch(scanControllerProvider.notifier).refreshWatched,
  );
  ref.listen(
    settingsProvider.select((s) => s.autoUpdateMusicFolders),
    (_, enabled) => watcher.setEnabled(enabled),
    fireImmediately: true,
  );
  ref.onDispose(watcher.dispose);
  return watcher;
});
