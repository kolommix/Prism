import 'dart:io';

import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;

import '../../../core/db/app_database.dart';
import '../domain/artist_names.dart';
import '../domain/library_models.dart';
import '../domain/track.dart';
import 'search_text.dart';
import '../../tools/data/tag_writer.dart' show TagEdit;

/// Columns the songs list can be sorted by.
enum TrackSort { title, artist, album, recentlyAdded, duration }

/// All read/write access to the local music library.
///
/// UI code never builds SQL – it calls (or watches) these methods through
/// Riverpod providers. Every `watch*` method returns a stream that re-emits
/// when the underlying tables change, so lists update live during a scan.
class LibraryRepository {
  LibraryRepository(this._db);

  final AppDatabase _db;

  /// Local-only by default. Display queries can opt into verified offline
  /// references. Editors, scans, exports and matchers still require files.
  static const _local = 'local';

  // Only ids read as integers from this database enter the clause. Avoid
  // SQLite's host parameter limit for large caches on older phones.
  static String _visible(Set<int> offlineIds) => offlineIds.isEmpty
      ? "source_id = 'local' AND file_missing = 0"
      : "(source_id = 'local' OR id IN (${offlineIds.join(',')})) AND file_missing = 0";

  /// Only the columns needed to correlate an offline copy with an existing
  /// library identity. A prior file import may already own the same upload.
  Stream<List<({int id, String source, String uri})>> watchOfflineCandidates() =>
      _db.customSelect(
        "SELECT id, source_id, uri FROM tracks WHERE file_missing = 0 "
        "AND (source_id != 'local' OR uri LIKE '%imported_music%[%].%')",
        readsFrom: {_db.tracks},
      ).watch().map((rows) => [
        for(final row in rows)
          (id:row.read<int>('id'),source:row.read<String>('source_id'),uri:row.read<String>('uri')),
      ]);

  // ---------------------------------------------------------------- folders

  Stream<List<String>> watchFolders() =>
      (_db.select(_db.libraryFolders)..orderBy([(f) => OrderingTerm(expression: f.path)]))
          .map((f) => f.path)
          .watch();

  Future<List<String>> folders() =>
      _db.select(_db.libraryFolders).map((f) => f.path).get();

  Future<void> addFolder(String path) => _db
      .into(_db.libraryFolders)
      .insert(LibraryFoldersCompanion.insert(path: path), mode: InsertMode.insertOrIgnore);

  /// Removes a registered root. A nested or enclosing registered root still
  /// owns any tracks shared with it.
  Future<void> removeFolder(String path) => _db.transaction(() async {
    await (_db.delete(_db.libraryFolders)..where((f) => f.path.equals(path))).go();
    final remaining = await folders();
    String key(String value) => Platform.isWindows ? p.normalize(value).toLowerCase() : p.normalize(value);
    bool exclusivelyOwned(String uri) =>
        p.isWithin(key(path), key(uri)) && !remaining.any((root) => p.isWithin(key(root), key(uri)));
    final inventory = await scanInventory();
    await deleteByUris([for (final row in inventory) if (exclusivelyOwned(row.uri)) row.uri]);
    final exclusions = await scanExclusions();
    final remove = [for (final row in exclusions) if (exclusivelyOwned(row.uri)) row.uri];
    for (var start = 0; start < remove.length; start += 400) {
      final paths = remove.skip(start).take(400);
      await (_db.delete(_db.removedTracks)..where((t) => t.uri.isIn(paths))).go();
    }
  });

  // ----------------------------------------------------------------- tracks

  Stream<List<Track>> watchTracks({TrackSort sort = TrackSort.title, Set<int> offlineIds = const {}}) {
    final q = _db.select(_db.tracks)
      ..where((t) => CustomExpression<bool>(_visible(offlineIds)))
      ..orderBy(_orderFor(sort));
    return q.map(rowToTrack).watch();
  }

  Future<Track?> trackById(int id) =>
      (_db.select(_db.tracks)..where((t) => t.id.equals(id))).map(rowToTrack).getSingleOrNull();

  /// Use the unique index for saved files and case-sensitive service IDs.
  /// SQLite's built-in lower() only folds ASCII. Windows M3Us can spell
  /// Cyrillic folder names differently, so fold both sides in Dart.
  Future<Track?> trackByUri(String uri) async {
    final exact = await (_db.select(_db.tracks)..where((t) => t.uri.equals(uri)))
        .map(rowToTrack)
        .getSingleOrNull();
    if (exact != null || !p.windows.isAbsolute(uri) || uri.contains('://')) return exact;
    final key = uri.toLowerCase();
    final candidates = await (_db.select(_db.tracks)
          ..where((t) => t.sourceId.equals(_local) & t.uri.length.equals(uri.runes.length)))
        .get();
    for (final row in candidates) {
      if (row.uri.toLowerCase() == key) return rowToTrack(row);
    }
    return null;
  }

  /// Loads several tracks and returns them **in the order of [ids]**
  /// (used to restore the queue). Missing ids are skipped.
  Future<List<Track>> tracksByIds(List<int> ids) async {
    if (ids.isEmpty) return const [];
    // A synced queue can contain an entire library, including repeats.
    // Keep every query below even older Android SQLite parameter limits.
    final unique = ids.toSet().toList();
    final byId = <int, Track>{};
    for (var start = 0; start < unique.length; start += 900) {
      final chunk = unique.skip(start).take(900);
      final rows = await (_db.select(_db.tracks)..where((t) => t.id.isIn(chunk))).map(rowToTrack).get();
      for (final t in rows) {
        byId[t.id] = t;
      }
    }
    return [for (final id in ids) if (byId[id] != null) byId[id]!];
  }

  Future<int> trackCount() async {
    final count = _db.tracks.id.count();
    final row = await (_db.selectOnly(_db.tracks)
          ..addColumns([count])
          ..where((_db.tracks.sourceId.equals(_local) & _db.tracks.fileMissing.equals(false))))
        .getSingle();
    return row.read(count) ?? 0;
  }

  /// Fast token search. Every word of [query] must appear somewhere in
  /// title/artist/album (accents and case ignored). Uses the pre-computed
  /// `search_text` column, so it is a single indexed-free scan of one column –
  /// a few milliseconds even for tens of thousands of songs.
  Future<List<Track>> search(String query, {int limit = 200, Set<int> offlineIds = const {}}) {
    final tokens = searchTokens(query);
    if (tokens.isEmpty) return Future.value(const []);
    final q = _db.select(_db.tracks)
      ..where((t) {
        Expression<bool> expr = CustomExpression<bool>('(${_visible(offlineIds)})');
        for (final token in tokens) {
          expr = expr & t.searchText.like('%${_escapeLike(token)}%', escapeChar: '\\');
        }
        return expr;
      })
      ..orderBy([(t) => OrderingTerm(expression: t.title.collate(Collate.noCase))])
      ..limit(limit);
    return q.map(rowToTrack).get();
  }

  // ----------------------------------------------------- albums / artists

  Stream<List<AlbumSummary>> watchAlbums({Set<int> offlineIds = const {}}) {
    return _db
        .customSelect(
          'SELECT album, '
          "CASE WHEN album_artist <> '' THEN album_artist ELSE artist END AS a_artist, "
          'COUNT(*) AS cnt, MAX(year) AS yr, MAX(artwork_path) AS art '
          'FROM tracks WHERE ${_visible(offlineIds)} GROUP BY album, a_artist '
          'ORDER BY album COLLATE NOCASE',
          readsFrom: {_db.tracks},
        )
        .watch()
        .map((rows) => [
              for (final r in rows)
                AlbumSummary(
                  name: r.read<String>('album'),
                  artist: r.read<String>('a_artist'),
                  trackCount: r.read<int>('cnt'),
                  year: r.readNullable<int>('yr'),
                  artworkPath: r.readNullable<String>('art'),
                ),
            ]);
  }

  Stream<List<ArtistSummary>> watchArtists({Set<int> offlineIds = const {}}) {
    return _db
        .customSelect(
          'SELECT artist, COUNT(*) AS cnt, COUNT(DISTINCT album) AS albums, '
          'MAX(artwork_path) AS art FROM tracks WHERE ${_visible(offlineIds)} '
          'GROUP BY artist ORDER BY artist COLLATE NOCASE',
          readsFrom: {_db.tracks},
        )
        .watch()
        .map((rows) => [
              for (final r in rows)
                ArtistSummary(
                  name: r.read<String>('artist'),
                  trackCount: r.read<int>('cnt'),
                  albumCount: r.read<int>('albums'),
                  artworkPath: r.readNullable<String>('art'),
                ),
            ]);
  }

  Stream<List<FolderSummary>> watchFolderSummaries() {
    return _db
        .customSelect(
          "SELECT folder, COUNT(*) AS cnt FROM tracks WHERE source_id = 'local' AND file_missing = 0 GROUP BY folder ORDER BY folder COLLATE NOCASE",
          readsFrom: {_db.tracks},
        )
        .watch()
        .map((rows) => [
              for (final r in rows)
                FolderSummary(path: r.read<String>('folder'), trackCount: r.read<int>('cnt')),
            ]);
  }

  /// Tracks of one album ordered by disc/track number.
  Stream<List<Track>> watchAlbumTracks(String album, String artist, {Set<int> offlineIds = const {}}) {
    final q = _db.select(_db.tracks)
      ..where((t) =>
          CustomExpression<bool>('(${_visible(offlineIds)})') &
          t.album.equals(album) &
          (t.albumArtist.equals(artist) | (t.albumArtist.equals('') & t.artist.equals(artist))))
      ..orderBy([
        (t) => OrderingTerm(expression: t.discNumber),
        (t) => OrderingTerm(expression: t.trackNumber),
        (t) => OrderingTerm(expression: t.title),
      ]);
    return q.map(rowToTrack).watch();
  }

  /// Every song [artist] is on: alone, or as one of several ("Rat Boy, IBDY"
  /// is on the pages of Rat Boy and of IBDY), also as album artist.
  Stream<List<Track>> watchArtistTracks(String artist, {Set<int> offlineIds = const {}}) {
    if (artist.trim().isEmpty) return _watchExactArtist(artist,offlineIds);
    final like = '%${_escapeLike(artist.trim())}%';
    final q = _db.select(_db.tracks)
      ..where((t) =>
          CustomExpression<bool>('(${_visible(offlineIds)})') &
          (t.artist.like(like, escapeChar: '\\') | t.albumArtist.like(like, escapeChar: '\\')))
      ..orderBy([
        (t) => OrderingTerm(expression: t.album),
        (t) => OrderingTerm(expression: t.discNumber),
        (t) => OrderingTerm(expression: t.trackNumber),
      ]);
    // LIKE also finds "Rat Boy" inside "Pirate Boys": keep only real name matches.
    return q.map(rowToTrack).watch().map(
          (list) => [for (final t in list) if (hasArtist(t.artist, artist) || hasArtist(t.albumArtist, artist)) t],
        );
  }

  Stream<List<Track>> _watchExactArtist(String artist, Set<int> offlineIds) {
    final q = _db.select(_db.tracks)
      ..where((t) => CustomExpression<bool>('(${_visible(offlineIds)})') & t.artist.equals(artist))
      ..orderBy([
        (t) => OrderingTerm(expression: t.album),
        (t) => OrderingTerm(expression: t.discNumber),
        (t) => OrderingTerm(expression: t.trackNumber),
      ]);
    return q.map(rowToTrack).watch();
  }

  Stream<List<Track>> watchFolderTracks(String folder) {
    final q = _db.select(_db.tracks)
      ..where((t) => (t.sourceId.equals(_local) & t.fileMissing.equals(false)) & t.folder.equals(folder))
      ..orderBy([(t) => OrderingTerm(expression: t.uri)]);
    return q.map(rowToTrack).watch();
  }

  // -------------------------------------------------------------- favorites

  Stream<Set<int>> watchFavoriteIds() =>
      _db.select(_db.favorites).map((f) => f.trackId).watch().map((ids) => ids.toSet());

  Stream<List<Track>> watchFavoriteTracks() {
    final q = _db.select(_db.tracks).join([
      innerJoin(_db.favorites, _db.favorites.trackId.equalsExp(_db.tracks.id)),
    ])
      ..where(_db.tracks.fileMissing.equals(false))
      ..orderBy([OrderingTerm.desc(_db.favorites.addedAt)]);
    return q.map((row) => rowToTrack(row.readTable(_db.tracks))).watch();
  }

  Future<bool> isFavorite(int trackId) async =>
      await (_db.select(_db.favorites)..where((f) => f.trackId.equals(trackId))).getSingleOrNull() !=
      null;

  /// Toggles favorite and returns the new state.
  Future<bool> toggleFavorite(int trackId) async {
    if (await isFavorite(trackId)) {
      await (_db.delete(_db.favorites)..where((f) => f.trackId.equals(trackId))).go();
      return false;
    }
    await _db.into(_db.favorites).insert(FavoritesCompanion.insert(trackId: Value(trackId)));
    return true;
  }

  // --------------------------------------------------------------- loudness

  /// Local tracks with neither ReplayGain tags nor a measurement.
  Future<List<Track>> tracksWithoutLoudness({int limit = 100000}) =>
      (_db.select(_db.tracks)
            ..where((t) => t.rgTrackGain.isNull() & t.loudnessLufs.isNull() & (t.sourceId.equals('local') & t.fileMissing.equals(false)))
            ..limit(limit))
          .map(rowToTrack)
          .get();

  Stream<int> watchTracksWithoutLoudnessCount() {
    final count = _db.tracks.id.count();
    final q = _db.selectOnly(_db.tracks)
      ..addColumns([count])
      ..where(_db.tracks.rgTrackGain.isNull() & _db.tracks.loudnessLufs.isNull() & (_db.tracks.sourceId.equals(_local) & _db.tracks.fileMissing.equals(false)));
    return q.watchSingle().map((r) => r.read(count) ?? 0);
  }

  Future<void> saveLoudness(int trackId, {required double lufs, required double truePeakDb}) =>
      (_db.update(_db.tracks)..where((t) => t.id.equals(trackId)))
          .write(TracksCompanion(loudnessLufs: Value(lufs), truePeakDb: Value(truePeakDb)));

  // ------------------------------------------------------- scanner support

  /// Covers the library shows for these files now (only those with one).
  Future<Map<String, String>> artworkOf(List<String> uris) async {
    final out = <String, String>{};
    for (var i = 0; i < uris.length; i += 500) {
      final chunk = uris.sublist(i, i + 500 > uris.length ? uris.length : i + 500);
      final rows = await (_db.selectOnly(_db.tracks)
            ..addColumns([_db.tracks.uri, _db.tracks.artworkPath])
            ..where(_db.tracks.uri.isIn(chunk) & _db.tracks.artworkPath.isNotNull()))
          .get();
      for (final r in rows) {
        out[r.read(_db.tracks.uri)!] = r.read(_db.tracks.artworkPath)!;
      }
    }
    return out;
  }

  /// "Remove cover": none, also when the library had one the file never held.
  Future<void> clearArtwork(int id) =>
      (_db.update(_db.tracks)..where((t) => t.id.equals(id))).write(const TracksCompanion(artworkPath: Value(null)));

  /// Only the columns needed by the scanner, including unavailable rows.
  Future<List<({String uri, int size, int modified, String? identity, bool missing})>> scanInventory() async {
    final t = _db.tracks;
    final rows = await (_db.selectOnly(t)
          ..addColumns([t.uri, t.fileSize, t.modifiedMs, t.fileIdentity, t.fileMissing])
          ..where(t.sourceId.equals(_local)))
        .get();
    return [
      for (final row in rows)
        (
          uri: row.read(t.uri)!,
          size: row.read(t.fileSize)!,
          modified: row.read(t.modifiedMs)!,
          identity: row.read(t.fileIdentity),
          missing: row.read(t.fileMissing)!,
        ),
    ];
  }

  /// Update the path only. Every relationship stays attached to the same id.
  Future<bool> moveScannedTrack(String oldPath, String path, {required String identity, required int modified}) =>
      _db.transaction(() async {
        final t = _db.tracks;
        if (await (_db.select(t)..where((t) => t.uri.equals(path))).getSingleOrNull() != null) return false;
        if (await (_db.select(_db.removedTracks)..where((r) => r.uri.equals(path))).getSingleOrNull() != null) return false;
        return await (_db.update(t)..where((t) =>
            t.sourceId.equals(_local) & t.uri.equals(oldPath) & t.fileIdentity.equals(identity))).write(
          TracksCompanion(uri: Value(path), folder: Value(p.dirname(path)), modifiedMs: Value(modified), fileMissing: const Value(false)),
        ) == 1;
      });

  Future<void> cacheFileIdentities(List<({String path, int size, int modified, String identity})> files) =>
      _db.batch((b) {
        final t = _db.tracks;
        for (final file in files) {
          b.update(
            t,
            TracksCompanion(fileIdentity: Value(file.identity), fileMissing: const Value(false)),
            where: (t) => t.uri.equals(file.path) & t.fileSize.equals(file.size) & t.modifiedMs.equals(file.modified),
          );
        }
      });

  Future<int> markUnavailable(Iterable<String> paths) async {
    final list = paths.toList();
    var changed = 0;
    for (var i = 0; i < list.length; i += 400) {
      final chunk = list.skip(i).take(400);
      changed += await (_db.update(_db.tracks)..where((t) =>
          t.sourceId.equals(_local) & t.fileMissing.equals(false) & t.uri.isIn(chunk))).write(
        const TracksCompanion(fileMissing: Value(true)),
      );
    }
    return changed;
  }

  // ---------------------------------------------------- info found online

  /// Local songs with something missing that haven't been looked up yet.
  Future<List<Track>> tracksMissingInfo() async {
    final rows = await (_db.select(_db.tracks)
          ..where((t) =>
              (t.sourceId.equals('local') & t.fileMissing.equals(false)) &
              t.infoCheckedMs.isNull() &
              ((t.artist.equals('') & t.albumArtist.equals('')) | t.artworkPath.isNull()))
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .get();
    return rows.map(rowToTrack).toList();
  }

  Future<void> markInfoChecked(int id) => (_db.update(_db.tracks)..where((t) => t.id.equals(id)))
      .write(TracksCompanion(infoCheckedMs: Value(DateTime.now().millisecondsSinceEpoch)));

  /// The song still waits for the background search (nobody edited or checked
  /// it since the search made its list): the current row, else null.
  Future<Track?> uncheckedTrack(int id) async {
    final r = await (_db.select(_db.tracks)..where((t) => t.id.equals(id) & t.infoCheckedMs.isNull())).getSingleOrNull();
    return r == null ? null : rowToTrack(r);
  }

  /// What the user typed for a song whose file can't hold tags (Opus, WebM,
  /// OGG): kept in the library. Not "found online", so Undo there leaves it.
  Future<void> saveUserInfo(Track t, TagEdit e, {String? coverPath}) async {
    final title = e.title ?? t.title;
    final artist = e.artist ?? t.artist;
    final album = e.album ?? t.album;
    await (_db.update(_db.tracks)..where((r) => r.id.equals(t.id))).write(
      TracksCompanion(
        title: Value(title),
        artist: Value(artist),
        album: Value(album),
        genre: Value(e.genre ?? t.genre),
        year: Value(e.year ?? t.year),
        trackNumber: Value(e.trackNumber ?? t.trackNumber),
        artworkPath: e.removeCover ? const Value(null) : (coverPath != null ? Value(coverPath) : const Value.absent()),
        searchText: Value(buildSearchText(title: title, artist: artist, album: album, albumArtist: t.albumArtist)),
        infoCheckedMs: Value(DateTime.now().millisecondsSinceEpoch),
        infoOriginal: const Value(null),
      ),
    );
  }

  /// After the file was read again: a file without a picture keeps the cover
  /// the library had (imported songs, covers found online).
  Future<void> keepArtworkIfNone(int id, String artworkPath) =>
      (_db.update(_db.tracks)..where((t) => t.id.equals(id) & t.artworkPath.isNull()))
          .write(TracksCompanion(artworkPath: Value(artworkPath)));

  /// Fills in what was found. The audio file is not touched, and what the row
  /// held before is kept for [undoAutoTags].
  Future<void> applyAutoTag(Track t, AutoTagChange c) async {
    final title = c.title ?? t.title;
    final artist = c.artist ?? t.artist;
    final album = c.album ?? t.album;
    await (_db.update(_db.tracks)..where((r) => r.id.equals(t.id))).write(
      TracksCompanion(
        title: Value(title),
        artist: Value(artist),
        album: Value(album),
        genre: Value(c.genre ?? t.genre),
        year: Value(c.year ?? t.year),
        artworkPath: Value(c.artworkPath ?? t.artworkPath),
        searchText: Value(buildSearchText(title: title, artist: artist, album: album, albumArtist: t.albumArtist)),
        infoCheckedMs: Value(DateTime.now().millisecondsSinceEpoch),
        infoOriginal: Value(jsonEncode({
          'title': t.title,
          'artist': t.artist,
          'album': t.album,
          'genre': t.genre,
          'year': t.year,
          'artworkPath': t.artworkPath,
        })),
      ),
    );
  }

  /// Everything found online goes back to what the files say. They stay marked
  /// as checked, so they aren't searched for again by themselves.
  Future<int> undoAutoTags() async {
    final rows = await (_db.select(_db.tracks)..where((t) => t.infoOriginal.isNotNull())).get();
    await _db.batch((b) {
      for (final r in rows) {
        final o = jsonDecode(r.infoOriginal!) as Map<String, dynamic>;
        final title = o['title'] as String? ?? r.title;
        final artist = o['artist'] as String? ?? '';
        final album = o['album'] as String? ?? '';
        b.update(
          _db.tracks,
          TracksCompanion(
            title: Value(title),
            artist: Value(artist),
            album: Value(album),
            genre: Value(o['genre'] as String? ?? ''),
            year: Value(o['year'] as int?),
            artworkPath: Value(o['artworkPath'] as String?),
            searchText: Value(buildSearchText(title: title, artist: artist, album: album, albumArtist: r.albumArtist)),
            infoOriginal: const Value(null),
          ),
          where: (t) => t.id.equals(r.id),
        );
      }
    });
    return rows.length;
  }

  /// Songs without a result (or undone) can be looked up again.
  Future<void> clearInfoChecks() => (_db.update(_db.tracks)..where((t) => t.infoOriginal.isNull()))
      .write(const TracksCompanion(infoCheckedMs: Value(null)));

  /// How many songs have info found online.
  Stream<int> watchAutoTaggedCount() {
    final c = _db.tracks.id.count();
    return (_db.selectOnly(_db.tracks)
          ..addColumns([c])
          ..where(_db.tracks.infoOriginal.isNotNull()))
        .watchSingle()
        .map((r) => r.read(c) ?? 0);
  }

  /// Inserts or updates tracks by `uri`, keeping existing ids (so favorites
  /// and playlists survive rescans).
  Future<void> upsertTracks(List<TracksCompanion> rows) async {
    if (rows.isEmpty) return;
    await _db.batch((b) {
      for (final row in rows) {
        b.insert(
          _db.tracks,
          row,
          onConflict: DoUpdate((_) => row, target: [_db.tracks.uri]),
        );
      }
    });
  }

  /// Scan writes are filtered again inside the transaction in case a user
  /// excluded a song while its tags were being parsed.
  Future<List<int>> upsertScannedTracks(List<TracksCompanion> rows) async {
    if (rows.isEmpty) return const [];
    return _db.transaction(() async {
      final paths = rows.map((row) => row.uri.value);
      final blocked = {
        for (final row in await (_db.select(_db.removedTracks)..where((t) => t.uri.isIn(paths))).get()) row.uri,
      };
      final existing = {
        for (final row in await (_db.select(_db.tracks)..where((t) => t.uri.isIn(paths))).get()) row.uri: row,
      };
      await upsertTracks([
        for (final row in rows)
          if (!blocked.contains(row.uri.value))
            if (existing[row.uri.value] case final old? when old.infoOriginal != null)
              row.copyWith(
                title: Value(old.title), artist: Value(old.artist), album: Value(old.album),
                genre: Value(old.genre), year: Value(old.year), searchText: Value(old.searchText),
              )
            else row,
      ]);
      final added = paths.where((path) => !blocked.contains(path) && !existing.containsKey(path)).toSet();
      if (added.isEmpty) return const <int>[];
      final t = _db.tracks;
      return (_db.selectOnly(t)..addColumns([t.id])..where(t.uri.isIn(added)))
          .map((r) => r.read(t.id)!).get();
    });
  }

  /// Takes songs out of Prism without touching their files: scans skip them
  /// from now on. Returns an undo that puts back everything, also their plays,
  /// favorites and playlist places (it only works while the app is open; after
  /// that [restoreRemoved] brings the song back through a scan).
  Future<Future<void> Function()> removeFromLibrary(Iterable<Track> tracks) => _db.transaction(() async {
        final ids = [for (final t in tracks) t.id];
        final uris = [for (final t in tracks) t.uri];
        final rows = await (_db.select(_db.tracks)..where((t) => t.id.isIn(ids))).get();
        final plays = await (_db.select(_db.plays)..where((x) => x.trackId.isIn(ids))).get();
        final favorites = await (_db.select(_db.favorites)..where((x) => x.trackId.isIn(ids))).get();
        final entries = await (_db.select(_db.playlistEntries)..where((x) => x.trackId.isIn(ids))).get();
        final edits = await (_db.select(_db.trackEdits)..where((x) => x.trackId.isIn(ids))).get();
        final lyrics = await (_db.select(_db.lyricsCache)..where((x) => x.trackId.isIn(ids))).get();
        final imports = await (_db.select(_db.importItems)..where((x) => x.trackId.isIn(ids))).get();
        await _db.batch((b) {
          for (final t in tracks) {
            b.insert(
              _db.removedTracks,
              RemovedTracksCompanion.insert(
                uri: t.uri, title: Value(t.title), artist: Value(t.artist),
                fileIdentity: Value(rows.where((r) => r.id == t.id).firstOrNull?.fileIdentity),
              ),
              mode: InsertMode.insertOrReplace,
            );
          }
        });
        await (_db.delete(_db.tracks)..where((t) => t.id.isIn(ids))).go();
        return () => _db.transaction(() async {
              await (_db.delete(_db.removedTracks)..where((r) => r.uri.isIn(uris))).go();
              await _db.batch((b) {
                b.insertAll(_db.tracks, rows, mode: InsertMode.insertOrIgnore);
                b.insertAll(_db.plays, plays, mode: InsertMode.insertOrIgnore);
                b.insertAll(_db.favorites, favorites, mode: InsertMode.insertOrIgnore);
                b.insertAll(_db.playlistEntries, entries, mode: InsertMode.insertOrIgnore);
                b.insertAll(_db.trackEdits, edits, mode: InsertMode.insertOrIgnore);
                b.insertAll(_db.lyricsCache, lyrics, mode: InsertMode.insertOrIgnore);
                for (final i in imports) {
                  b.update(_db.importItems, ImportItemsCompanion(trackId: Value(i.trackId)), where: (t) => t.id.equals(i.id));
                }
              });
            });
      });

  /// Keeps [keep] and takes the other copies of the same song out of the
  /// library. Their place in playlists, likes, listens and imports moves to
  /// [keep] first, so nothing is lost; a playlist that already had [keep]
  /// doesn't get it twice. Rescans skip the extras (like "Remove from Prism").
  Future<void> mergeDuplicates(Track keep, List<Track> extras) => _db.transaction(() async {
        final ids = [for (final t in extras) if (t.id != keep.id) t.id];
        if (ids.isEmpty) return;
        final withKeep = {
          for (final e in await (_db.select(_db.playlistEntries)..where((e) => e.trackId.equals(keep.id))).get()) e.playlistId,
        };
        final entries = await (_db.select(_db.playlistEntries)..where((e) => e.trackId.isIn(ids))).get();
        for (final e in entries) {
          if (withKeep.add(e.playlistId)) {
            await (_db.update(_db.playlistEntries)..where((x) => x.id.equals(e.id)))
                .write(PlaylistEntriesCompanion(trackId: Value(keep.id)));
          } else {
            await (_db.delete(_db.playlistEntries)..where((x) => x.id.equals(e.id))).go();
          }
        }
        await (_db.update(_db.plays)..where((x) => x.trackId.isIn(ids))).write(PlaysCompanion(trackId: Value(keep.id)));
        final liked = await (_db.select(_db.favorites)..where((x) => x.trackId.isIn(ids))).get();
        if (liked.isNotEmpty) {
          await _db.into(_db.favorites).insert(
                FavoritesCompanion.insert(trackId: Value(keep.id), addedAt: Value(liked.first.addedAt)),
                mode: InsertMode.insertOrIgnore,
              );
        }
        await (_db.update(_db.importItems)..where((x) => x.trackId.isIn(ids)))
            .write(ImportItemsCompanion(trackId: Value(keep.id)));
        await _db.batch((b) {
          for (final t in extras) {
            if (t.id == keep.id) continue;
            b.insert(
              _db.removedTracks,
              RemovedTracksCompanion.insert(uri: t.uri, title: Value(t.title), artist: Value(t.artist)),
              mode: InsertMode.insertOrReplace,
            );
          }
        });
        await (_db.delete(_db.tracks)..where((t) => t.id.isIn(ids))).go();
      });

  /// A song saved by an import becomes a normal library song. Returns its id.
  Future<int> addDownloadedFile(
    File file, {
    required String title,
    required String artist,
    required String album,
    required int durationMs,
    String? artwork,
  }) async {
    final stat = await file.stat();
    // Already a library song (saved by an earlier import, maybe renamed by
    // the user since): keep its names, only the file facts change.
    final known = await (_db.select(_db.tracks)..where((t) => t.uri.equals(file.path))).getSingleOrNull();
    if (known != null) {
      await (_db.update(_db.tracks)..where((t) => t.id.equals(known.id))).write(TracksCompanion(
        fileSize: Value(stat.size),
        modifiedMs: Value(stat.modified.millisecondsSinceEpoch),
        durationMs: known.durationMs > 0 ? const Value.absent() : Value(durationMs),
      ));
      return known.id;
    }
    await upsertTracks([
      TracksCompanion.insert(
        uri: file.path,
        folder: p.dirname(file.path),
        title: title,
        artist: Value(artist),
        album: Value(album),
        durationMs: Value(durationMs),
        artworkPath: Value(artwork),
        fileSize: Value(stat.size),
        modifiedMs: Value(stat.modified.millisecondsSinceEpoch),
        searchText: Value(buildSearchText(title: title, artist: artist, album: album, albumArtist: '')),
      ),
    ]);
    final row = await (_db.select(_db.tracks)..where((t) => t.uri.equals(file.path))).getSingle();
    return row.id;
  }

  Stream<List<RemovedTrackRow>> watchRemoved() =>
      (_db.select(_db.removedTracks)..orderBy([(r) => OrderingTerm.desc(r.removedAt)])).watch();

  Future<List<RemovedTrackRow>> scanExclusions() => _db.select(_db.removedTracks).get();

  Future<void> cacheExclusionIdentity(String path, String identity) =>
      (_db.update(_db.removedTracks)..where((t) => t.uri.equals(path) & t.fileIdentity.isNull()))
          .write(RemovedTracksCompanion(fileIdentity: Value(identity)));

  /// Scans may add this song again.
  Future<void> restoreRemoved(String uri) => (_db.delete(_db.removedTracks)..where((r) => r.uri.equals(uri))).go();

  Future<int> deleteByUris(Iterable<String> uris) async {
    final list = uris.toList();
    var deleted = 0;
    // SQLite has a limit on bound variables; chunk large deletions.
    for (var i = 0; i < list.length; i += 500) {
      final chunk = list.sublist(i, i + 500 > list.length ? list.length : i + 500);
      deleted += await (_db.delete(_db.tracks)..where((t) => t.uri.isIn(chunk))).go();
    }
    return deleted;
  }

  // ---------------------------------------------------------------- helpers

  /// Maps a database row to the domain [Track] (also used by playlists).
  static Track rowToTrack(TrackRow r) => Track(
        id: r.id,
        addedAt: r.addedAt,
        sourceId: r.sourceId,
        uri: r.uri,
        title: r.title,
        artist: r.artist,
        album: r.album,
        albumArtist: r.albumArtist,
        genre: r.genre,
        year: r.year,
        trackNumber: r.trackNumber,
        discNumber: r.discNumber,
        durationMs: r.durationMs,
        artworkPath: r.artworkPath,
        rgTrackGain: r.rgTrackGain,
        rgTrackPeak: r.rgTrackPeak,
        rgAlbumGain: r.rgAlbumGain,
        rgAlbumPeak: r.rgAlbumPeak,
        loudnessLufs: r.loudnessLufs,
        truePeakDb: r.truePeakDb,
      );

  List<OrderClauseGenerator<$TracksTable>> _orderFor(TrackSort sort) => switch (sort) {
        TrackSort.title => [(t) => OrderingTerm(expression: t.title.collate(Collate.noCase))],
        TrackSort.artist => [
            (t) => OrderingTerm(expression: t.artist.collate(Collate.noCase)),
            (t) => OrderingTerm(expression: t.album.collate(Collate.noCase)),
            (t) => OrderingTerm(expression: t.trackNumber),
          ],
        TrackSort.album => [
            (t) => OrderingTerm(expression: t.album.collate(Collate.noCase)),
            (t) => OrderingTerm(expression: t.discNumber),
            (t) => OrderingTerm(expression: t.trackNumber),
          ],
        TrackSort.recentlyAdded => [(t) => OrderingTerm.desc(t.addedAt), (t) => OrderingTerm.desc(t.id)],
        TrackSort.duration => [(t) => OrderingTerm.desc(t.durationMs)],
      };

  static String _escapeLike(String s) =>
      s.replaceAll('\\', '\\\\').replaceAll('%', '\\%').replaceAll('_', '\\_');
}
