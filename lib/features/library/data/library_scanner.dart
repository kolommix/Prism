import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show Value;
import 'package:path/path.dart' as p;

import '../../../core/db/app_database.dart';
import '../domain/library_models.dart';
import '../domain/tag_reader.dart';
import 'library_repository.dart';
import 'search_text.dart';

/// File extensions the scanner picks up (lower-case, with dot).
const supportedAudioExtensions = {'.mp3', '.flac', '.m4a', '.ogg', '.wav'};

bool isSupportedAudioFile(String path) => supportedAudioExtensions.contains(p.extension(path).toLowerCase());

/// Walks library folders, reads tags of new/changed files and syncs the DB.
///
/// The scan is incremental: a file whose size and modification time did not
/// change since the last scan is skipped, so re-scanning a big library is
/// mostly just a directory walk.
class _Counts {
  final newIds = <int>[];
  int updated = 0;
}

typedef _KnownFile = ({String uri, int size, int modified, String? identity, bool missing});

String libraryPathKey(String path) {
  final absolute = p.normalize(p.absolute(path));
  return Platform.isWindows ? absolute.toLowerCase() : absolute;
}

bool withinMusicFolder(String root, String path) =>
    libraryPathKey(root) == libraryPathKey(path) || p.isWithin(libraryPathKey(root), libraryPathKey(path));

/// Deduplicates nested folders and differently spelled Windows paths.
List<String> distinctMusicRoots(Iterable<String> paths) {
  final ordered = paths.map((path) => p.normalize(p.absolute(path))).toList()
    ..sort((a, b) => a.length.compareTo(b.length));
  final result = <String>[];
  for (final path in ordered) {
    if (!result.any((root) => withinMusicFolder(root, path))) result.add(path);
  }
  return result;
}

class LibraryScanner {
  LibraryScanner({
    required LibraryRepository repository,
    required TagReader tagReader,
    required this._artworkDir,
    this.batchSize = 200,
  }) : _repo = repository,
       _tags = tagReader;

  final LibraryRepository _repo;
  final TagReader _tags;
  final Directory _artworkDir;

  /// Rows are written in batches of this size (one transaction each), so the
  /// UI updates gradually during long scans.
  final int batchSize;

  Stream<ScanProgress> scanAll() async* {
    yield* scanFolders(await _repo.folders());
  }

  Stream<ScanProgress> scanFolders(List<String> roots) async* {
    yield* _scan(dirs: roots, roots: {...await _repo.folders(), ...roots});
  }

  /// Explicitly dropped files may live outside the watched roots.
  Stream<ScanProgress> scanFiles(List<String> paths) => _scan(files: paths);

  /// Reuses the same reconciliation for folder snapshots and precise events.
  Stream<ScanProgress> scanChanges({
    required List<String> roots,
    required Set<String> dirs,
    required Set<String> files,
    required Set<String> retry,
    required bool Function() active,
  }) => _scan(dirs: dirs, files: files, roots: roots, retry: retry, active: active);

  Stream<ScanProgress> _scan({
    Iterable<String> dirs = const [],
    Iterable<String> files = const [],
    Iterable<String> roots = const [],
    Set<String>? retry,
    bool Function()? active,
  }) async* {
    final sw = Stopwatch()..start();
    final known = {for (final row in await _repo.scanInventory()) libraryPathKey(row.uri): row};
    final excluded = {for (final row in await _repo.scanExclusions()) libraryPathKey(row.uri): row};
    final scope = distinctMusicRoots(dirs);
    final owners = roots.toSet().toList()..sort((a, b) => b.length.compareTo(a.length));
    final exact = files.map(libraryPathKey).toSet();
    final incomplete = <String>[];
    final found = <String, (String, FileStat)>{};

    Future<void> discover(String path) async {
      final key = libraryPathKey(path);
      if (!isSupportedAudioFile(path) || excluded.containsKey(key)) return;
      try {
        final stat = await File(path).stat();
        if (stat.type == FileSystemEntityType.file) {
          found[key] = (path, stat);
        } else if (stat.type != FileSystemEntityType.notFound) {
          incomplete.add(path);
        }
      } on FileSystemException {
        incomplete.add(path);
        retry?.add(path);
      }
    }

    for (final dir in scope) {
      if (active?.call() == false) return;
      final folder = Directory(dir);
      try {
        if (!await folder.exists()) continue;
        await for (final entry in folder.list(recursive: true, followLinks: false)) {
          if (active?.call() == false) return;
          if (entry is File) await discover(entry.path);
        }
      } on FileSystemException {
        incomplete.add(dir);
      }
    }
    for (final file in files) {
      if (retry != null && !owners.any((root) => withinMusicFolder(root, file))) continue;
      if (await FileSystemEntity.type(file, followLinks: false) == FileSystemEntityType.link) continue;
      await discover(p.normalize(p.absolute(file)));
    }
    if (active?.call() == false) return;
    yield ScanProgress.discovering(found: found.length);

    final byIdentity = <String, List<_KnownFile>>{};
    final excludedByIdentity = <String, List<RemovedTrackRow>>{};
    for (final row in known.values) {
      if (row.identity case final id?) (byIdentity[id] ??= []).add(row);
    }
    for (final row in excluded.values) {
      if (active?.call() == false) return;
      var identity = row.fileIdentity;
      if (identity == null && retry != null && scope.any((root) => withinMusicFolder(root, row.uri))) {
        final stat = await File(row.uri).stat();
        if (stat.type == FileSystemEntityType.file) {
          identity = await _fileIdentity(row.uri, stat);
          if (identity != null && active?.call() != false) await _repo.cacheExclusionIdentity(row.uri, identity);
        }
      }
      if (identity != null) (excludedByIdentity[identity] ??= []).add(row);
    }

    final counts = _Counts();
    final changes = <(String, FileStat, String)>[];
    final newIdentities = <String, int>{};
    final moved = <String>{};
    final seeds = <({String path, int size, int modified, String identity})>[];
    final canCheck = <String, bool>{};
    final directoryEntries = <String, Set<String>>{};
    for (final entry in found.entries) {
      if (active?.call() == false) return;
      final (path, stat) = entry.value;
      final previous = known[entry.key];
      final mtime = stat.modified.millisecondsSinceEpoch;
      final same = previous != null && previous.size == stat.size && previous.modified == mtime;
      // The usual steady-state scan just stats unchanged files. Old rows are
      // fingerprinted once, before a later unpaired move needs their identity.
      final notified = retry != null && exact.contains(entry.key);
      if (same && previous.identity != null && !previous.missing && previous.uri == path && !notified) continue;
      if (retry != null && DateTime.now().difference(stat.modified) < const Duration(seconds: 2)) {
        retry.add(path);
        continue;
      }
      final identity = await _fileIdentity(path, stat);
      if (identity == null) {
        retry?.add(path);
        continue;
      }
      if (same && previous.uri == path && (previous.identity == null || previous.identity == identity)) {
        if (!previous.missing && previous.identity != null) continue;
        seeds.add((path: path, size: stat.size, modified: mtime, identity: identity));
        if (seeds.length >= batchSize) {
          if (active?.call() == false) return;
          await _repo.cacheFileIdentities(seeds);
          seeds.clear();
        }
        continue;
      }
      if (previous == null) newIdentities.update(identity, (n) => n + 1, ifAbsent: () => 1);
      changes.add((path, stat, identity));
    }

    if (active?.call() == false) return;
    if (seeds.isNotEmpty) await _repo.cacheFileIdentities(seeds);
    if (changes.isNotEmpty && !await _artworkDir.exists()) await _artworkDir.create(recursive: true);
    for (var start = 0; start < changes.length; start += batchSize) {
      if (active?.call() == false) return;
      final chunk = changes.skip(start).take(batchSize);
      final read = <(String, FileStat, String)>[];
      for (final item in chunk) {
        final (path, stat, identity) = item;
        final key = libraryPathKey(path);
        final current = known[key];
        if (retry != null || dirs.isNotEmpty) {
          var suppressed = false;
          for (final row in excludedByIdentity[identity] ?? const <RemovedTrackRow>[]) {
            if (await _confirmedMissing(row.uri, owners, canCheck, directoryEntries)) {
              suppressed = true;
              break;
            }
          }
          if (suppressed) continue;
        }
        final candidates = byIdentity[identity] ?? const <_KnownFile>[];
        final old = current != null && current.uri != path && current.identity == identity
            ? current
            : current == null && candidates.length == 1 && newIdentities[identity] == 1
            ? candidates.single
            : null;
        if (old != null &&
            (current != null || await _confirmedMissing(old.uri, owners, canCheck, directoryEntries)) &&
            active?.call() != false &&
            await _repo.moveScannedTrack(
              old.uri,
              path,
              identity: identity,
              modified: stat.modified.millisecondsSinceEpoch,
            )) {
          moved.add(libraryPathKey(old.uri));
          counts.updated++;
        } else {
          read.add(item);
        }
      }
      if (read.isNotEmpty) {
        final paths = [for (final item in read) item.$1];
        final tags = await _tags.readMany(paths);
        final artwork = await _repo.artworkOf(paths);
        final pending = <TracksCompanion>[];
        for (var i = 0; i < read.length; i++) {
          final (path, stat, identity) = read[i];
          if (!await _unchanged(path, stat) || (retry != null && !tags[i].readable)) {
            retry?.add(path);
            continue;
          }
          pending.add(await _buildRow(path, stat, tags[i], identity: identity, previousArtwork: artwork[path]));
          if (known.containsKey(libraryPathKey(path))) {
            counts.updated++;
          }
        }
        if (active?.call() == false) return;
        counts.newIds.addAll(await _repo.upsertScannedTracks(pending));
      }
      yield ScanProgress.reading(
        done: (start + batchSize).clamp(0, changes.length),
        total: changes.length,
        currentFile: p.basename(chunk.last.$1),
      );
    }

    final gone = <String>[];
    for (final entry in known.entries) {
      if (active?.call() == false) return;
      if (entry.value.missing || found.containsKey(entry.key) || moved.contains(entry.key)) continue;
      final path = entry.value.uri;
      if (!exact.contains(entry.key) && !scope.any((dir) => withinMusicFolder(dir, path))) continue;
      if (incomplete.any((dir) => withinMusicFolder(dir, path))) continue;
      if (await _confirmedMissing(path, owners, canCheck, directoryEntries)) gone.add(path);
    }
    if (active?.call() == false) return;
    final removed = await _repo.markUnavailable(gone);
    yield ScanProgress.finished(added: counts.newIds.length, newTrackIds: counts.newIds,
      updated: counts.updated, removed: removed, took: sw.elapsed);
  }

  /// A delete event and stat alone cannot distinguish an unplugged drive or
  /// lost permissions. Verify a readable root and an accessible directory that
  /// no longer lists the file or the first missing ancestor.
  static Future<bool> _confirmedMissing(
    String path,
    List<String> roots,
    Map<String, bool> readable,
    Map<String, Set<String>> directoryEntries,
  ) async {
    final owner = roots.where((root) => p.isWithin(libraryPathKey(root), libraryPathKey(path))).firstOrNull;
    if (owner == null) return false;
    try {
      if (await FileSystemEntity.type(path, followLinks: false) != FileSystemEntityType.notFound) return false;
      if (readable[owner] == null) {
        readable[owner] = false;
        await Directory(owner).list(followLinks: false).isEmpty;
        readable[owner] = true;
      }
      if (readable[owner] != true) return false;
      var child = path;
      var parent = p.dirname(path);
      while (withinMusicFolder(owner, parent)) {
        final type = await FileSystemEntity.type(parent, followLinks: false);
        if (type == FileSystemEntityType.directory) {
          final key = libraryPathKey(parent);
          final entries = directoryEntries[key] ??= await Directory(parent)
              .list(followLinks: false)
              .map((entry) => libraryPathKey(entry.path))
              .toSet();
          return !entries.contains(libraryPathKey(child)) &&
              await FileSystemEntity.type(path, followLinks: false) == FileSystemEntityType.notFound;
        }
        if (type != FileSystemEntityType.notFound || p.equals(parent, owner)) return false;
        child = parent;
        parent = p.dirname(parent);
      }
    } on FileSystemException {
      return false;
    }
    return false;
  }

  static Future<bool> _unchanged(String path, FileStat before) async {
    try {
      final after = await File(path).stat();
      return after.type == FileSystemEntityType.file && before.size == after.size && before.modified == after.modified;
    } on FileSystemException {
      return false;
    }
  }

  static Future<String?> _fileIdentity(String path, FileStat stat) async {
    if (stat.size == 0) return null;
    const block = 16384;
    try {
      final handle = await File(path).open();
      final bytes = BytesBuilder();
      try {
        if (stat.size <= 4 * block) {
          final content = await handle.read(stat.size);
          if (content.length != stat.size) return null;
          bytes.add(content);
        } else {
          final last = stat.size - block;
          for (final offset in [0, last ~/ 3, 2 * last ~/ 3, last]) {
            await handle.setPosition(offset);
            final sample = await handle.read(block);
            if (sample.length != block) return null;
            bytes.add(sample);
          }
        }
      } finally {
        await handle.close();
      }
      if (!await _unchanged(path, stat)) return null;
      return '${stat.size}:${sha256.convert(bytes.takeBytes())}';
    } on FileSystemException {
      return null;
    }
  }

  Future<TracksCompanion> _buildRow(
    String path,
    FileStat stat,
    AudioTags tags, {
    required String identity,
    String? previousArtwork,
  }) async {
    final title = _clean(tags.title) ?? p.basenameWithoutExtension(path);
    final artist = _clean(tags.artist) ?? '';
    final album = _clean(tags.album) ?? '';
    final albumArtist = _clean(tags.albumArtist) ?? '';
    final artwork =
        previousArtwork ??
        await _saveCover(tags, album: album, artist: albumArtist.isEmpty ? artist : albumArtist, path: path);

    return TracksCompanion.insert(
      uri: path,
      folder: p.dirname(path),
      title: title,
      artist: Value(artist),
      album: Value(album),
      albumArtist: Value(albumArtist),
      genre: Value(_clean(tags.genre) ?? ''),
      year: Value(tags.year),
      trackNumber: Value(tags.trackNumber),
      discNumber: Value(tags.discNumber),
      durationMs: Value(tags.duration?.inMilliseconds ?? 0),
      artworkPath: Value(artwork),
      fileSize: Value(stat.size),
      fileIdentity: Value(identity),
      fileMissing: const Value(false),
      modifiedMs: Value(stat.modified.millisecondsSinceEpoch),
      searchText: Value(buildSearchText(title: title, artist: artist, album: album, albumArtist: albumArtist)),
      rgTrackGain: Value(tags.rgTrackGain),
      rgTrackPeak: Value(tags.rgTrackPeak),
      rgAlbumGain: Value(tags.rgAlbumGain),
      rgAlbumPeak: Value(tags.rgAlbumPeak),
    );
  }

  /// Writes the cover once per album (or per file for loose singles) into the
  /// artwork cache, named by a hash so duplicates share one file.
  Future<String?> _saveCover(
    AudioTags tags, {
    required String album,
    required String artist,
    required String path,
  }) async {
    final bytes = tags.coverBytes;
    if (bytes == null || bytes.isEmpty) return null;
    final key = album.isNotEmpty ? 'album:$artist|$album' : 'file:$path';
    final name = md5.convert(utf8.encode(key)).toString();
    final ext = _looksLikePng(bytes) ? '.png' : '.jpg';
    final file = File(p.join(_artworkDir.path, '$name$ext'));
    try {
      if (!await file.exists()) await file.writeAsBytes(bytes, flush: false);
      return file.path;
    } on FileSystemException {
      return null;
    }
  }

  static bool _looksLikePng(List<int> b) =>
      b.length > 4 && b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47;

  static String? _clean(String? s) {
    if (s == null) return null;
    final t = s.replaceAll('\u0000', '').trim();
    return t.isEmpty ? null : t;
  }
}
