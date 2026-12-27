import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../core/db/app_database.dart';
import '../../../core/theme/theme_config.dart';
import '../../editor/domain/edit_decision_list.dart';
import '../../library/data/trash_repository.dart';
import '../../player/domain/reorder.dart';
import '../../stats/domain/smart_playlist.dart';
import 'sync_jobs.dart';
import 'sync_profile.dart';
import 'sync_records.dart';

DateTime _date(Object? ms) => DateTime.fromMillisecondsSinceEpoch(ms as int);

/// Resolve all sources locally, including merges inside batches and redo.
EditDecisionList? _translateEdit(EditDecisionList edit, String source, Map<String, String> refs) {
  var missing = false;
  EditOp translate(EditOp op) {
    if (op is BatchOp) return op.copyWith(ops: op.ops.map(translate).toList());
    if (op is MergeOp) {
      final mapped = refs[op.uri];
      if (mapped == null) missing = true;
      return op.copyWith(uri: mapped ?? '');
    }
    return op;
  }

  final result = edit.copyWith(
    sourceUri: source,
    ops: edit.ops.map(translate).toList(),
    redoOps: edit.redoOps.map(translate).toList(),
  );
  return missing ? null : result;
}

/// Stable keys for mutable user objects survive renames and duplicate titles.
/// Row IDs never leave their own database.
class SyncCollections {
  SyncCollections(this.db, this.index);

  final AppDatabase db;
  final SyncIndex index;

  Future<SyncRecords> capture(Map<int, String> tracks) async {
    final data = <String, SyncData>{};
    final maps = <String, Map<int, String>>{};
    final counts = <String, int>{};
    String key(String kind, int id, Object seed) {
      final saved = (maps[kind] ??= index.byId(kind))[id];
      if (saved != null) return saved;
      final stem = '$kind/${syncDigest(seed)}';
      var k = stem;
      while (data.containsKey(k) || index.rows.containsKey(k) || index.stamps.containsKey(k)) {
        final n = counts.update(stem, (n) => n + 1, ifAbsent: () => 1);
        k = '$kind/${syncDigest([seed, n])}';
      }
      index.rows[k] = id;
      return k;
    }

    for (final f in await db.select(db.favorites).get()) {
      if (tracks[f.trackId] case final id?) data['fav/$id'] = {'addedMs': f.addedAt.millisecondsSinceEpoch};
    }
    for (final p in await db.select(db.plays).get()) {
      final id = tracks[p.trackId];
      if (id == null) continue;
      final value = {'track': id, 'at': p.playedAt.millisecondsSinceEpoch, 'ms': p.listenedMs};
      data[key('play', p.id, value)] = value;
    }
    for (final l in await db.select(db.lyricsCache).get()) {
      if (tracks[l.trackId] case final id?) {
        data['lyrics/$id'] = {
          'plain': ?l.plain,
          'synced': ?l.synced,
          'source': l.source,
          'fetchedMs': l.fetchedAt.millisecondsSinceEpoch,
          'offset': l.offsetMs,
        };
      }
    }
    final edits = await db.select(db.trackEdits).get();
    if (edits.isNotEmpty) {
      final paths = {for (final row in await db.select(db.tracks).get()) row.uri: ?tracks[row.id]};
      for (final e in edits) {
        final id = tracks[e.trackId];
        if (id == null) continue;
        final edit = _translateEdit(EditDecisionList.fromJson(jsonDecode(e.json) as SyncData), id, paths);
        if (edit == null) continue;
        data['edit/$id'] = {
          'edl': edit.toJson(),
          'live': e.livePreset,
          'updatedMs': e.updatedAt.millisecondsSinceEpoch,
        };
      }
    }
    final entries = <int, List<String>>{};
    for (final e in await (db.select(db.playlistEntries)..orderBy([(e) => OrderingTerm.asc(e.position)])).get()) {
      if (tracks[e.trackId] case final id?) (entries[e.playlistId] ??= []).add(id);
    }
    final lists = <int, String>{};
    for (final p in await db.select(db.playlists).get()) {
      final k = lists[p.id] = key('list', p.id, p.name);
      data[k] = {
        'name': p.name,
        'sort': p.sortMode,
        'songs': entries[p.id] ?? <String>[],
        'createdMs': p.createdAt.millisecondsSinceEpoch,
        'updatedMs': p.updatedAt.millisecondsSinceEpoch,
      };
    }
    for (final t in await db.select(db.savedThemes).get()) {
      final theme = SyncProfile.portableTheme(ThemeConfig.fromShareableJson(t.json));
      data[key('theme', t.id, theme.toJson())] = {
        'value': theme.toJson(),
        'createdMs': t.createdAt.millisecondsSinceEpoch,
      };
    }
    for (final s in await db.select(db.smartPlaylists).get()) {
      final smart = SmartPlaylist.fromJson(jsonDecode(s.json) as SyncData).copyWith(id: 0);
      data[key('smart', s.id, smart.toJson())] = {
        'value': smart.toJson(),
        'createdMs': s.createdAt.millisecondsSinceEpoch,
      };
    }
    await SyncJobs(db, index).capture(data, tracks, lists, key);
    return data;
  }

  /// Called within the same transaction as the track remap and sync index.
  Future<void> apply(SyncRecords merged, Set<String> changed, Map<String, int> tracks) async {
    final trash = TrashRepository(db);
    final paths = <String, String>{};
    if (changed.any((k) => k.startsWith('edit/'))) {
      final keys = {for (final e in tracks.entries) e.value: e.key};
      for (final row in await db.select(db.tracks).get()) {
        if (keys[row.id] case final k?) paths[k] = row.uri;
      }
    }

    for (final k in changed) {
      final value = merged[k];
      final id = index.rows[k];
      final kind = k.split('/').first;
      final song = tracks[k.substring(k.indexOf('/') + 1)];
      if (value == null) {
        switch (kind) {
          case 'fav':
            if (song != null) await (db.delete(db.favorites)..where((t) => t.trackId.equals(song))).go();
          case 'lyrics':
            if (song != null) await (db.delete(db.lyricsCache)..where((t) => t.trackId.equals(song))).go();
          case 'edit':
            if (song != null) await (db.delete(db.trackEdits)..where((t) => t.trackId.equals(song))).go();
          case 'list':
            if (id != null) await trash.removePlaylist(id);
          case 'play':
            if (id != null) await (db.delete(db.plays)..where((t) => t.id.equals(id))).go();
          case 'smart':
            if (id != null) await trash.removePlaylist(id, smart: true);
          case 'theme':
            if (id != null) await (db.delete(db.savedThemes)..where((t) => t.id.equals(id))).go();
        }
        continue;
      }
      switch (kind) {
        case 'fav':
          if (song != null) {
            await db
                .into(db.favorites)
                .insertOnConflictUpdate(
                  FavoritesCompanion.insert(trackId: Value(song), addedAt: Value(_date(value['addedMs']))),
                );
          }
        case 'play':
          final track = tracks[value['track']];
          if (track == null) continue;
          final play = PlaysCompanion.insert(
            trackId: track,
            playedAt: _date(value['at']),
            listenedMs: value['ms'] as int,
          );
          if (id == null) {
            index.rows[k] = await db.into(db.plays).insert(play);
          } else {
            await (db.update(db.plays)..where((t) => t.id.equals(id))).write(play);
          }
        case 'lyrics':
          if (song != null) {
            await db
                .into(db.lyricsCache)
                .insertOnConflictUpdate(
                  LyricsCacheCompanion.insert(
                    trackId: Value(song),
                    synced: Value(value['synced'] as String?),
                    plain: Value(value['plain'] as String?),
                    source: value['source'] as String,
                    fetchedAt: Value(_date(value['fetchedMs'])),
                    offsetMs: Value(value['offset'] as int),
                  ),
                );
          }
        case 'edit':
          final path = paths[k.substring(5)];
          if (song == null || path == null) continue;
          final edl = _translateEdit(EditDecisionList.fromJson(value['edl'] as SyncData), path, paths);
          if (edl == null) continue;
          await db
              .into(db.trackEdits)
              .insertOnConflictUpdate(
                TrackEditsCompanion.insert(
                  trackId: Value(song),
                  json: jsonEncode(edl.toJson()),
                  livePreset: Value(value['live'] as bool),
                  updatedAt: Value(_date(value['updatedMs'])),
                ),
              );
        case 'list':
          final list = PlaylistsCompanion.insert(
            name: value['name'] as String,
            sortMode: Value(PlaylistSort.parse(value['sort'] as String).name),
            createdAt: Value(_date(value['createdMs'])),
            updatedAt: Value(_date(value['updatedMs'])),
          );
          final pid = index.rows[k] = id ?? await db.into(db.playlists).insert(list);
          if (id != null) {
            if (await (db.update(db.playlists)..where((t) => t.id.equals(id))).write(list) == 0) {
              await db.into(db.playlists).insert(list.copyWith(id: Value(id)));
              await trash.discardPlaylist(id, restoredByPeer: true);
            }
            await (db.delete(db.playlistEntries)..where((t) => t.playlistId.equals(id))).go();
          }
          await db.batch((b) {
            var n = 0;
            for (final key in value['songs'] as List) {
              if (tracks[key] case final tid?) {
                b.insert(
                  db.playlistEntries,
                  PlaylistEntriesCompanion.insert(playlistId: pid, trackId: tid, position: n++),
                );
              }
            }
          });
        case 'theme':
          final theme = SyncProfile.portableTheme(ThemeConfig.fromJson(value['value'] as SyncData));
          final entry = SavedThemesCompanion.insert(
            name: theme.name,
            json: theme.toShareableJson(),
            createdAt: Value(_date(value['createdMs'])),
          );
          if (id == null) {
            index.rows[k] = await db.into(db.savedThemes).insert(entry);
          } else {
            await (db.update(db.savedThemes)..where((t) => t.id.equals(id))).write(entry);
          }
        case 'smart':
          final smart = SmartPlaylist.fromJson(value['value'] as SyncData).copyWith(id: 0);
          final entry = SmartPlaylistsCompanion.insert(
            json: jsonEncode(smart.toJson()),
            createdAt: Value(_date(value['createdMs'])),
          );
          if (id == null) {
            index.rows[k] = await db.into(db.smartPlaylists).insert(entry);
          } else {
            if (await (db.update(db.smartPlaylists)..where((t) => t.id.equals(id))).write(entry) == 0) {
              await db.into(db.smartPlaylists).insert(entry.copyWith(id: Value(id)));
              await trash.discardPlaylist(id, smart: true);
            }
          }
      }
    }
    await SyncJobs(db, index).apply(merged, changed, tracks);
  }
}
