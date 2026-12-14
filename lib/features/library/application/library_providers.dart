import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../../settings/application/settings_controller.dart';
import 'library_watcher.dart';
import '../data/audio_metadata_tag_reader.dart';
import '../data/library_repository.dart';
import '../data/library_scanner.dart';
import '../domain/library_models.dart';
import '../domain/tag_reader.dart';
import '../domain/track.dart';

final libraryRepositoryProvider = Provider<LibraryRepository>((ref) => LibraryRepository(ref.watch(appDatabaseProvider)));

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

final albumsProvider = StreamProvider<List<AlbumSummary>>((ref) => ref.watch(libraryRepositoryProvider).watchAlbums());

final artistsProvider = StreamProvider<List<ArtistSummary>>((ref) => ref.watch(libraryRepositoryProvider).watchArtists());

final folderSummariesProvider =
    StreamProvider<List<FolderSummary>>((ref) => ref.watch(libraryRepositoryProvider).watchFolderSummaries());

final libraryFoldersProvider = StreamProvider<List<String>>((ref) => ref.watch(libraryRepositoryProvider).watchFolders());

final albumTracksProvider = StreamProvider.family<List<Track>, ({String album, String artist})>(
  (ref, key) => ref.watch(libraryRepositoryProvider).watchAlbumTracks(key.album, key.artist),
);

final artistTracksProvider = StreamProvider.family<List<Track>, String>(
  (ref, artist) => ref.watch(libraryRepositoryProvider).watchArtistTracks(artist),
);

final folderTracksProvider = StreamProvider.family<List<Track>, String>(
  (ref, folder) => ref.watch(libraryRepositoryProvider).watchFolderTracks(folder),
);

final favoriteIdsProvider = StreamProvider<Set<int>>((ref) => ref.watch(libraryRepositoryProvider).watchFavoriteIds());

final favoriteTracksProvider =
    StreamProvider<List<Track>>((ref) => ref.watch(libraryRepositoryProvider).watchFavoriteTracks());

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
  ref.watch(tracksProvider);
  return ref.watch(libraryRepositoryProvider).search(q);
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

  Future<void> addFolder(String path) => _enqueue(() async {
    await ref.read(libraryRepositoryProvider).addFolder(path);
    await _run(ref.read(libraryScannerProvider).scanFolders([path]));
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

  Future<void> removeFolder(String path) =>
      _enqueue(() => ref.read(libraryRepositoryProvider).removeFolder(path));

  Future<void> rescanAll() => _enqueue(() => _run(ref.read(libraryScannerProvider).scanAll()));

  Future<void> rescanFolder(String path) =>
      _enqueue(() => _run(ref.read(libraryScannerProvider).scanFolders([path])));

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
    await _run(ref.read(libraryScannerProvider).scanChanges(
      roots: selected,
      dirs: directories.where(withinSelected).toSet(),
      files: files.where(withinSelected).toSet(),
      retry: retry,
      active: active,
    ), showProgress: false);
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
final removedTracksProvider = StreamProvider((ref) => ref.watch(libraryRepositoryProvider).watchRemoved());

final scanControllerProvider = NotifierProvider<ScanController, ScanProgress?>(ScanController.new);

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
