import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../core/db/app_database.dart';

enum TrashKind { song, playlist, smart }

class TrashItem {
  const TrashItem(this.key, this.kind, this.title, this.artist, this.when, this.rescan);
  final String key, title, artist;
  final TrashKind kind;
  final DateTime when;
  final bool rescan;
}

typedef _Data = Map<String, dynamic>;

/// Local recovery records, never music files. Keep the existing exclusion
/// table separate so old installations and scans still skip removed paths.
class TrashRepository {
  TrashRepository(this.db);
  final AppDatabase db;

  Future<void> _ensure() async {
    await db.customStatement('''
      CREATE TABLE IF NOT EXISTS prism_trash(
        key TEXT PRIMARY KEY, original_id INTEGER, title TEXT NOT NULL,
        artist TEXT NOT NULL, deleted INTEGER NOT NULL, body TEXT
      )''');
    // Either end of a playlist entry may be in the trash. Keep the link
    // until both are restored, regardless of which one is restored first.
    await db.customStatement('''
      CREATE TABLE IF NOT EXISTS prism_trash_entries(
        id INTEGER PRIMARY KEY, playlist_id INTEGER NOT NULL,
        track_id INTEGER NOT NULL, position INTEGER NOT NULL
      )''');
    await db.customStatement('''
      CREATE TRIGGER IF NOT EXISTS forget_exclusion AFTER DELETE ON removed_tracks BEGIN
        DELETE FROM prism_trash_entries WHERE track_id=(
          SELECT original_id FROM prism_trash WHERE key='song/'||OLD.uri
        );
        DELETE FROM prism_trash WHERE key='song/'||OLD.uri;
      END''');
  }

  Stream<List<TrashItem>> watch() async* {
    await _ensure();
    yield* db
        .customSelect(
          '''
        SELECT key, title, artist, deleted, 0 AS rescan FROM prism_trash WHERE body IS NOT NULL
        UNION ALL
        SELECT 'song/'||r.uri, r.title, r.artist, r.removed_at*1000000, 1
        FROM removed_tracks r LEFT JOIN prism_trash t ON t.key='song/'||r.uri
        WHERE t.key IS NULL ORDER BY deleted DESC''',
          readsFrom: {db.removedTracks, db.playlists, db.smartPlaylists},
        )
        .watch()
        .map(
          (rows) => [
            for (final r in rows)
              TrashItem(
                r.read('key'),
                TrashKind.values.byName(r.read<String>('key').split('/').first),
                r.read('title'),
                r.read('artist'),
                DateTime.fromMicrosecondsSinceEpoch(r.read('deleted')),
                r.read<int>('rescan') == 1,
              ),
          ],
        );
  }

  Future<int> _save(String key, int id, String title, String artist, _Data body) async {
    final deleted = DateTime.now().microsecondsSinceEpoch;
    await db.customStatement('INSERT OR REPLACE INTO prism_trash VALUES (?,?,?,?,?,?)', [
      key,
      id,
      title,
      artist,
      deleted,
      jsonEncode(body),
    ]);
    return deleted;
  }

  /// Remote recovery supplies the current playlist contents. Keep only links
  /// to playlists still awaiting recovery on this device.
  Future<int?> takeTrackForSync(String uri) async {
    await _ensure();
    final r = await db
        .customSelect('SELECT original_id FROM prism_trash WHERE key=?', variables: [Variable('song/$uri')])
        .getSingleOrNull();
    final id = r?.read<int>('original_id');
    if (id != null) {
      await db.customStatement('DELETE FROM prism_trash WHERE key=?', ['song/$uri']);
      await db.customStatement(
        'DELETE FROM prism_trash_entries WHERE track_id=? AND playlist_id IN (SELECT id FROM playlists)',
        [id],
      );
    }
    return id;
  }

  /// Call inside the same transaction as the cascading delete.
  Future<int> saveTrack(TrackRow track) async {
    await _ensure();
    final id = track.id;
    final jobs = db.select(db.importItems)..where((t) => t.trackId.equals(id));
    final deleted = await _save('song/${track.uri}', id, track.title, track.artist, {
      'song': track,
      'plays': await (db.select(db.plays)..where((t) => t.trackId.equals(id))).get(),
      'fav': await (db.select(db.favorites)..where((t) => t.trackId.equals(id))).getSingleOrNull(),
      'edit': await (db.select(db.trackEdits)..where((t) => t.trackId.equals(id))).getSingleOrNull(),
      'lyrics': await (db.select(db.lyricsCache)..where((t) => t.trackId.equals(id))).getSingleOrNull(),
      'items': await jobs.map((i) => i.id).get(),
    });
    await db.customStatement(
      'INSERT OR IGNORE INTO prism_trash_entries SELECT id, playlist_id, track_id, position FROM playlist_entries WHERE track_id=?',
      [id],
    );
    return deleted;
  }

  Future<void> removePlaylist(int id, {bool smart = false}) => db.transaction(() async {
    await _ensure();
    if (smart) {
      final item = await (db.select(db.smartPlaylists)..where((s) => s.id.equals(id))).getSingleOrNull();
      if (item == null) return;
      await _save('smart/$id', id, (jsonDecode(item.json) as _Data)['name'] as String, '', item.toJson());
      await (db.delete(db.smartPlaylists)..where((s) => s.id.equals(id))).go();
      return;
    }
    final item = await (db.select(db.playlists)..where((p) => p.id.equals(id))).getSingleOrNull();
    if (item == null) return;
    final jobs = db.select(db.importJobs)..where((t) => t.playlistId.equals(id));
    await _save('playlist/$id', id, item.name, '', {'list': item, 'jobs': await jobs.map((i) => i.id).get()});
    await db.customStatement(
      'INSERT OR IGNORE INTO prism_trash_entries SELECT id, playlist_id, track_id, position FROM playlist_entries WHERE playlist_id=?',
      [id],
    );
    await (db.delete(db.playlists)..where((p) => p.id.equals(id))).go();
  });

  Future<void> _restoreLinks(int id, {required bool song}) async {
    final rows = await db
        .customSelect(
          '''
      SELECT e.* FROM prism_trash_entries e JOIN playlists p ON p.id=e.playlist_id
      JOIN tracks t ON t.id=e.track_id WHERE e.${song ? 'track_id' : 'playlist_id'}=?
      ORDER BY e.position, e.id''',
          variables: [Variable(id)],
        )
        .get();
    final positions = <int, List<PlaylistEntry>>{};
    for (final r in rows) {
      final list = r.read<int>('playlist_id');
      (positions[list] ??= []).add(
        PlaylistEntry(id: r.read('id'), playlistId: list, trackId: r.read('track_id'), position: r.read('position')),
      );
    }
    for (final e in positions.entries) {
      final existing =
          await (db.select(db.playlistEntries)
                ..where((t) => t.playlistId.equals(e.key))
                ..orderBy([(t) => OrderingTerm.asc(t.position)]))
              .get();
      final pending = await db
          .customSelect(
            'SELECT position FROM prism_trash_entries WHERE playlist_id=? ORDER BY position',
            variables: [Variable(e.key)],
          )
          .get();
      final order = existing.map((t) => t.id).toList();
      var skipped = 0, restored = 0;
      for (final entry in e.value) {
        while (skipped < pending.length && pending[skipped].read<int>('position') < entry.position) {
          skipped++;
        }
        final slot = entry.position - skipped + restored++;
        order.insert(slot.clamp(0, order.length), entry.id);
      }
      await db.batch((b) {
        b.insertAll(db.playlistEntries, e.value);
        for (var i = 0; i < order.length; i++) {
          b.update(
            db.playlistEntries,
            PlaylistEntriesCompanion(position: Value(i)),
            where: (t) => t.id.equals(order[i]),
          );
        }
      });
      await db.customStatement(
        'DELETE FROM prism_trash_entries WHERE playlist_id=? AND track_id IN (SELECT id FROM tracks)',
        [e.key],
      );
    }
  }

  Future<void> restore(String key, {int? deleted}) => db.transaction(() async {
    await _ensure();
    final r = await db
        .customSelect('SELECT body,deleted FROM prism_trash WHERE key=?', variables: [Variable(key)])
        .getSingleOrNull();
    if (deleted != null && deleted != r?.read<int>('deleted')) return;
    final raw = r?.readNullable<String>('body');
    if (deleted != null && raw == null) return;
    if (raw != null) {
      final data = jsonDecode(raw) as _Data;
      if (key.startsWith('song/')) {
        final saved = TrackRow.fromJson(data['song'] as _Data);
        final known = await (db.select(db.tracks)..where((s) => s.uri.equals(saved.uri))).getSingleOrNull();
        if (known == null) await db.into(db.tracks).insert(saved);
        final id = known?.id ?? saved.id;
        if (id != saved.id) {
          await db.customStatement('UPDATE prism_trash_entries SET track_id=? WHERE track_id=?', [id, saved.id]);
        }
        await db.batch((b) {
          b.insertAll(db.plays, [
            for (final p in data['plays'] as List) Play.fromJson(p as _Data).copyWith(trackId: id),
          ], mode: InsertMode.insertOrIgnore);
          if (data['fav'] case final _Data d) {
            b.insert(db.favorites, Favorite.fromJson(d).copyWith(trackId: id), mode: InsertMode.insertOrIgnore);
          }
          if (data['lyrics'] case final _Data d) {
            b.insert(db.lyricsCache, LyricsRow.fromJson(d).copyWith(trackId: id), mode: InsertMode.insertOrIgnore);
          }
          if (data['edit'] case final _Data d) {
            b.insert(db.trackEdits, TrackEdit.fromJson(d).copyWith(trackId: id), mode: InsertMode.insertOrIgnore);
          }
          for (final i in (data['items'] as List).cast<int>()) {
            b.update(
              db.importItems,
              ImportItemsCompanion(trackId: Value(id)),
              where: (t) => t.id.equals(i) & t.trackId.isNull(),
            );
          }
        });
        await _restoreLinks(id, song: true);
      } else if (key.startsWith('playlist/')) {
        final saved = Playlist.fromJson(data['list'] as _Data);
        await db.into(db.playlists).insert(saved);
        for (final job in (data['jobs'] as List).cast<int>()) {
          await (db.update(db.importJobs)..where((t) => t.id.equals(job) & t.playlistId.isNull())).write(
            ImportJobsCompanion(playlistId: Value(saved.id)),
          );
        }
        await _restoreLinks(saved.id, song: false);
      } else {
        await db.into(db.smartPlaylists).insert(SmartPlaylistRow.fromJson(data));
      }
      await db.customStatement('DELETE FROM prism_trash WHERE key=?', [key]);
    }
    if (key.startsWith('song/')) {
      await (db.delete(db.removedTracks)..where((r) => r.uri.equals(key.substring(5)))).go();
    }
  });

  Future<void> discardPlaylist(int id, {bool smart = false, bool restoredByPeer = false}) async {
    await _ensure();
    if (!smart) {
      await db.customStatement(
        restoredByPeer
            ? 'DELETE FROM prism_trash_entries WHERE playlist_id=? AND track_id IN (SELECT id FROM tracks)'
            : 'DELETE FROM prism_trash_entries WHERE playlist_id=?',
        [id],
      );
    }
    await db.customStatement('DELETE FROM prism_trash WHERE key=?', [smart ? 'smart/$id' : 'playlist/$id']);
  }

  Future<void> discard(TrashItem item) => db.transaction(() async {
    final row = await db
        .customSelect(
          'SELECT original_id FROM prism_trash WHERE key=? AND deleted=?',
          variables: [Variable(item.key), Variable(item.when.microsecondsSinceEpoch)],
        )
        .getSingleOrNull();
    if (row == null) return;
    final id = row.read<int>('original_id');
    if (item.kind == TrashKind.song) {
      await db.customStatement('DELETE FROM prism_trash_entries WHERE track_id=?', [id]);
      // Keep the scanner exclusion until the user adds this path again.
      await db.customStatement('UPDATE prism_trash SET title=?,artist=?,body=NULL WHERE key=?', ['', '', item.key]);
    } else {
      await discardPlaylist(id, smart: item.kind == TrashKind.smart);
    }
    db.notifyUpdates({TableUpdate.onTable(db.removedTracks)});
  });
}
