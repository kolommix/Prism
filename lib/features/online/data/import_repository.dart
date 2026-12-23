import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'package:drift/drift.dart';

import '../../../core/db/app_database.dart';
import '../../library/data/library_repository.dart';
import '../../library/domain/track.dart';
import '../domain/external_track.dart';
import '../domain/matching.dart';
import '../../../l10n/l10n.dart';

enum ImportItemStatus { pending, matched, unmatched, duplicate, skipped }

enum ImportJobState { matching, paused, review, done }

typedef ImportSaveOptions = ({int youtube, int audius, int canSearch, int privateItems});

/// [ImportItem.matchSource] of a decision made by the user.
const manualSource = 'manual';

/// What a re-sync changed.
class ResyncResult {
  const ResyncResult({required this.added, required this.removed, this.moved = 0});
  final int added;
  final int removed, moved;
}

typedef ImportDecision = ({
  ImportItem item,
  Track? track,
  double score,
  String? source,
  String? note,
  ExternalTrack? corrected,
});

String _hash(String s) => sha256.convert(utf8.encode(s)).toString();
String _songKey(ExternalTrack t) => recordingKey(t);
String _cacheKey(ExternalTrack t) => _hash(recordingKey(t));
String? _isrcKey(ExternalTrack t) {
  final id = t.isrc?.replaceAll('-', '').toUpperCase();
  if (id == null || !RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}$').hasMatch(id)) return null;
  return _hash('isrc:$id:${variantsOf(t.title).join(",")}');
}

class ImportJob {
  const ImportJob({
    required this.id,
    required this.name,
    required this.origin,
    this.sourceUrl,
    this.playlistId,
    required this.state,
    this.message,
    required this.createdAt,
    required this.updatedAt,
    this.total = 0,
    this.pending = 0,
    this.matched = 0,
    this.lowConfidence = 0,
    this.unmatched = 0,
    this.duplicates = 0,
    this.reading = false,
    this.held = false,
    this.problem,
  });

  final int id;
  final String name;
  final OnlineService origin;
  final String? sourceUrl;
  final int? playlistId;
  final ImportJobState state;
  final String? message;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int total;
  final int pending;
  final int matched;
  final int lowConfidence;
  final int unmatched, duplicates;
  final bool reading, held;
  final String? problem;
}

class ImportItem {
  const ImportItem({
    required this.id,
    required this.jobId,
    required this.position,
    required this.wanted,
    required this.status,
    this.track,
    this.confidence = 0,
    this.matchSource,
    this.note,
    this.duplicateOf,
    this.jobName,
  });

  /// Only filled in the Review list, which mixes imports.
  final String? jobName;

  final int id;
  final int jobId;
  final int position;
  final ExternalTrack wanted;
  final ImportItemStatus status;
  final Track? track;
  final double confidence;
  final String? matchSource;
  final String? note;
  final int? duplicateOf;

  MatchConfidence get level =>
      status == ImportItemStatus.matched ? MatchConfidence.of(confidence) : MatchConfidence.none;

  /// The user decided already (accept, fix, "no match"): not asked again.
  bool get decided => matchSource == manualSource;
  bool get needsReview =>
      !decided &&
      (status == ImportItemStatus.unmatched || (status == ImportItemStatus.matched && level == MatchConfidence.low));
}

/// Import jobs and items with a durable queue and match cache (schema v10).
class ImportRepository {
  ImportRepository(this._db);
  final AppDatabase _db;
  int _writes = 0;

  int? _retirement(ImportedList list) => list.tracks.any((t) => t.libraryOnly)
      ? DateTime.now().add(const Duration(days: 28)).millisecondsSinceEpoch
      : null;

  /// Discard only temporary API metadata from new account imports. A user's
  /// playlist, its entries, corrections and original local files stay intact.
  Future<void> expireMetadata({OnlineService? disconnect}) => _db.transaction(() async {
    final jobs = await _db
        .customSelect(
          'SELECT j.id,j.playlist_id,j.name FROM import_jobs j JOIN import_progress p ON p.job_id=j.id '
          'WHERE p.retire_at IS NOT NULL AND (p.retire_at<=? OR j.origin=?)',
          variables: [Variable.withInt(DateTime.now().millisecondsSinceEpoch), Variable<String>(disconnect?.name)],
        )
        .get();
    for (final job in jobs) {
      final id = job.read<int>('id');
      final title = l10n.importedPlaylist;
      final playlist = job.readNullable<int>('playlist_id');
      if (playlist != null) {
        await (_db.update(_db.playlists)
              ..where((p) => p.id.equals(playlist) & p.name.equals(_name(job.read<String>('name')))))
            .write(PlaylistsCompanion(name: Value(title)));
      }
      await _db.customUpdate(
        """UPDATE import_items SET json=json_object('service','file',
        'title',COALESCE((SELECT title FROM tracks t WHERE t.id=import_items.track_id AND t.source_id='local'),?)),
        note=NULL, status=CASE WHEN track_id IS NULL THEN 'skipped' ELSE status END WHERE job_id=?""",
        variables: [Variable.withString(title), Variable.withInt(id)],
        updates: {_db.importItems},
      );
      await (_db.update(_db.importJobs)..where((j) => j.id.equals(id))).write(
        ImportJobsCompanion(
          name: Value(title),
          sourceUrl: const Value(null),
          message: const Value(null),
          state: const Value('done'),
        ),
      );
      await _db.customStatement(
        'UPDATE import_progress SET reading=0,held=1,problem=NULL,retire_at=NULL WHERE job_id=?',
        [id],
      );
    }
    // API-only rows never enter import_cache. Keep unrelated file decisions.
  });

  Future<int> createJob(ImportedList list, {bool skipDuplicates = true, bool progressive = false}) =>
      _db.transaction(() async {
        final id = await _db
            .into(_db.importJobs)
            .insert(
              ImportJobsCompanion.insert(name: list.name, origin: list.origin.name, sourceUrl: Value(list.sourceUrl)),
            );
        if (progressive) {
          final playlist = await _db.into(_db.playlists).insert(PlaylistsCompanion.insert(name: _name(list.name)));
          await (_db.update(
            _db.importJobs,
          )..where((j) => j.id.equals(id))).write(ImportJobsCompanion(playlistId: Value(playlist)));
          await _db.customStatement('INSERT INTO import_progress(job_id,reading,retire_at) VALUES(?,1,?)', [
            id,
            _retirement(list),
          ]);
        }
        final dupes = skipDuplicates ? findImportDuplicates(list.tracks) : const <int, int>{};
        await _db.batch((b) {
          for (var i = 0; i < list.tracks.length; i++) {
            final dupOf = dupes[i];
            b.insert(
              _db.importItems,
              ImportItemsCompanion.insert(
                jobId: id,
                position: i,
                json: jsonEncode(list.tracks[i].toJson()),
                status: Value(
                  (dupOf != null && skipDuplicates ? ImportItemStatus.duplicate : ImportItemStatus.pending).name,
                ),
                duplicateOf: Value(dupOf),
              ),
            );
          }
        });
        return id;
      });

  Future<void> appendPage(int id, int start, List<ExternalTrack> tracks) => _db.transaction(() async {
    if (tracks.any((t) => t.libraryOnly)) {
      await _db.customStatement('UPDATE import_progress SET retire_at=COALESCE(retire_at,?) WHERE job_id=?', [
        DateTime.now().add(const Duration(days: 28)).millisecondsSinceEpoch,
        id,
      ]);
    }
    final count = await _db
        .customSelect(
          'SELECT COALESCE(MAX(position),-1)+1 AS n FROM import_items WHERE job_id=?',
          variables: [Variable.withInt(id)],
        )
        .getSingle();
    if (count.read<int>('n') != start) throw StateError('Import changed during pagination');
    await _db.batch((b) {
      for (var i = 0; i < tracks.length; i++) {
        b.insert(
          _db.importItems,
          ImportItemsCompanion.insert(jobId: id, position: start + i, json: jsonEncode(tracks[i].toJson())),
        );
      }
    });
  });

  Future<void> reading(int id, bool active, {String? problem}) async {
    await _db.customUpdate(
      'UPDATE import_progress SET reading=?,problem=? WHERE job_id=?',
      variables: [Variable.withBool(active), Variable<String>(problem), Variable.withInt(id)],
      updates: {_db.importJobs},
    );
  }

  Future<void> hold(int id, bool held) async {
    await _db.customUpdate(
      'INSERT INTO import_progress(job_id,held) SELECT id,? FROM import_jobs WHERE id=? '
      'ON CONFLICT(job_id) DO UPDATE SET held=excluded.held',
      variables: [Variable.withBool(held), Variable.withInt(id)],
      updates: {_db.importJobs},
    );
  }

  Future<List<int>> unfinished() async => [
    for (final r in await _db.customSelect(
      """SELECT j.id FROM import_jobs j LEFT JOIN import_progress p ON p.job_id=j.id
    WHERE COALESCE(p.held,0)=0 AND (p.reading=1 OR j.state='matching' OR EXISTS
      (SELECT 1 FROM import_items i WHERE i.job_id=j.id AND i.status='pending'))""",
    ).get())
      r.read<int>('id'),
  ];

  /// Earlier import of the same link / file: importing it again syncs that one.
  Future<ImportJob?> jobForSource(String? sourceUrl) async {
    if (sourceUrl == null) return null;
    final rows = await _jobsQuery('WHERE j.source_url = ?', [Variable.withString(sourceUrl)], limit: 1).get();
    return rows.isEmpty ? null : rows.first;
  }

  /// Jobs with their item counts, newest first.
  Selectable<ImportJob> _jobsQuery(String where, List<Variable> vars, {int limit = 40, int offset = 0}) => _db
      .customSelect(
        """WITH recent AS (SELECT j.id FROM import_jobs j $where ORDER BY j.updated_at DESC,j.id DESC LIMIT $limit OFFSET $offset),
        counts AS (SELECT i.job_id,COUNT(*) AS total,
        SUM(i.status='pending') AS pending, SUM(i.status='matched') AS matched,
        SUM(i.status='unmatched') AS unmatched, SUM(i.status='duplicate') AS duplicates,
        SUM(i.status='matched' AND i.confidence<0.7 AND COALESCE(i.match_source,'')<>'manual') AS low
        FROM import_items i WHERE i.job_id IN (SELECT id FROM recent) GROUP BY i.job_id)
        SELECT j.*,p.reading,p.held,p.problem,c.total,c.pending,c.matched,c.unmatched,c.duplicates,c.low
        FROM recent r JOIN import_jobs j ON j.id=r.id LEFT JOIN import_progress p ON p.job_id=j.id
        LEFT JOIN counts c ON c.job_id=r.id ORDER BY j.updated_at DESC,j.id DESC""",
        variables: vars,
        readsFrom: {_db.importJobs, _db.importItems},
      )
      .map((r) {
        final j = _db.importJobs.map(r.data);
        return ImportJob(
          id: j.id,
          name: j.name,
          origin: OnlineService.byName(j.origin) ?? OnlineService.file,
          sourceUrl: j.sourceUrl,
          playlistId: j.playlistId,
          state: ImportJobState.values.byName(j.state),
          message: j.message,
          createdAt: j.createdAt,
          updatedAt: j.updatedAt,
          reading: r.readNullable<int>('reading') == 1,
          held: r.readNullable<int>('held') == 1,
          problem: r.readNullable<String>('problem'),
          unmatched: r.readNullable<int>('unmatched') ?? 0,
          duplicates: r.readNullable<int>('duplicates') ?? 0,
          total: r.readNullable<int>('total') ?? 0,
          pending: r.readNullable<int>('pending') ?? 0,
          matched: r.readNullable<int>('matched') ?? 0,
          lowConfidence: r.readNullable<int>('low') ?? 0,
        );
      });

  Stream<List<ImportJob>> watchJobs({int limit = 40, int offset = 0}) =>
      _jobsQuery('', const [], limit: limit, offset: offset).watch();

  Stream<ImportJob?> watchJob(int id) =>
      _jobsQuery('WHERE j.id = ?', [Variable.withInt(id)]).watch().map((l) => l.firstOrNull);

  /// Count matched rows across every page. Offline copies keep the original
  /// provider id so a cache eviction never rewrites the user's playlist.
  Stream<({int local,int cached,int online})> watchStorage(int id, Set<int> cachedIds) {
    final saved = cachedIds.isEmpty ? '0' : 't.id IN (${cachedIds.join(',')})';
    return _db.customSelect(
      """SELECT
      COUNT(CASE WHEN t.source_id = 'local' THEN 1 END) AS local_files,
      COUNT(CASE WHEN t.source_id != 'local' AND ($saved) THEN 1 END) AS offline_files,
      COUNT(CASE WHEN t.source_id != 'local' AND NOT ($saved) THEN 1 END) AS remote_only
      FROM import_items i JOIN tracks t ON t.id = i.track_id
      WHERE i.job_id = ? AND i.status = 'matched' AND t.file_missing = 0""",
      variables: [Variable.withInt(id)], readsFrom: {_db.tracks, _db.importItems},
    ).watchSingle().map((r)=>(local:r.read<int>('local_files'),cached:r.read<int>('offline_files'),online:r.read<int>('remote_only')));
  }

  Stream<List<ImportItem>> watchItems(int jobId, {int limit = 100, int offset = 0, ImportItemStatus? status}) {
    final q =
        _db.select(_db.importItems).join([leftOuterJoin(_db.tracks, _db.tracks.id.equalsExp(_db.importItems.trackId))])
          ..where(
            _db.importItems.jobId.equals(jobId) &
                (status == null ? const Constant(true) : _db.importItems.status.equals(status.name)),
          )
          ..limit(limit, offset: offset)
          ..orderBy([OrderingTerm(expression: _db.importItems.position)]);
    return q.watch().map(
      (rows) => [for (final row in rows) _item(row.readTable(_db.importItems), row.readTableOrNull(_db.tracks))],
    );
  }

  ImportItem _item(ImportItemRow r, TrackRow? t, [String? jobName]) => ImportItem(
    jobName: jobName,
    id: r.id,
    jobId: r.jobId,
    position: r.position,
    wanted: ExternalTrack.fromJson(jsonDecode(r.json) as Map<String, dynamic>),
    status: ImportItemStatus.values.byName(r.status),
    track: t == null ? null : LibraryRepository.rowToTrack(t),
    confidence: r.confidence,
    matchSource: r.matchSource,
    note: r.note,
    duplicateOf: r.duplicateOf,
  );

  Future<List<ImportItem>> pendingItems(int jobId, {int after = -1, int limit = 64, int? through}) async {
    final rows =
        await (_db.select(_db.importItems)
              ..where(
                (i) =>
                    i.jobId.equals(jobId) &
                    i.status.equals(ImportItemStatus.pending.name) &
                    i.position.isBiggerThanValue(after) &
                    (through == null ? const Constant(true) : i.position.isSmallerOrEqualValue(through)),
              )
              ..limit(limit)
              ..orderBy([(i) => OrderingTerm(expression: i.position)]))
            .get();
    return [for (final r in rows) _item(r, null)];
  }

  Future<ImportItem?> item(int id) async {
    final row = await (_db.select(_db.importItems)..where((i) => i.id.equals(id))).getSingleOrNull();
    if (row == null) return null;
    final t = row.trackId == null
        ? null
        : await (_db.select(_db.tracks)..where((t) => t.id.equals(row.trackId!))).getSingleOrNull();
    return _item(row, t);
  }

  /// One indexed lookup for a page. No directory enumeration or URI resolution.
  Future<bool> hasLocalFiles() async =>
      (await _db.customSelect("SELECT 1 FROM tracks WHERE source_id='local' AND file_missing=0 LIMIT 1").get())
          .isNotEmpty;

  Future<Map<String, List<Track>>> exactTitles(List<ImportItem> items) async {
    final titles = items.map((i) => i.wanted.title).toSet();
    if (titles.isEmpty) return {};
    final result = <String, List<Track>>{};
    final rows = await _db
        .customSelect(
          "SELECT * FROM tracks WHERE source_id='local' AND file_missing=0 "
          "AND title COLLATE NOCASE IN (${List.filled(titles.length, '?').join(',')}) LIMIT 512",
          variables: titles.map(Variable.withString).toList(),
        )
        .get();
    for (final r in rows) {
      final t = LibraryRepository.rowToTrack(_db.tracks.map(r.data));
      (result[t.title.toLowerCase()] ??= []).add(t);
    }
    return result;
  }

  Future<Map<int, ImportDecision>> cached(List<ImportItem> items, Set<String> sources, {bool retry = false}) async {
    final keys = <String, List<ImportItem>>{};
    for (final i in items) {
      if (i.wanted.libraryOnly) continue;
      for (final key in [_cacheKey(i.wanted), ?_isrcKey(i.wanted)]) {
        (keys[key] ??= []).add(i);
      }
    }
    if (keys.isEmpty) return {};
    final rows = await _db
        .customSelect(
          "SELECT c.key,c.score,c.source,c.track_id,t.* FROM import_cache c LEFT JOIN tracks t ON t.id=c.track_id "
          "WHERE c.expires>? AND c.key IN (${List.filled(keys.length, '?').join(',')}) AND COALESCE(t.file_missing,0)=0 ORDER BY c.source='manual' DESC",
          variables: [Variable.withInt(DateTime.now().millisecondsSinceEpoch), ...keys.keys.map(Variable.withString)],
        )
        .get();
    final out = <int, ImportDecision>{};
    final available = <int, bool>{};
    await Future.wait([
      for (final r in rows)
        if (r.readNullable<String>('source_id') == 'local')
          File(r.read<String>('uri')).exists().then((ok) {
            available[r.read<int>('id')] = ok;
          }),
    ]);
    for (final r in rows) {
      final source = r.readNullable<String>('source');
      final t = r.readNullable<int>('track_id') == null ? null : LibraryRepository.rowToTrack(_db.tracks.map(r.data));
      if (t == null && source != manualSource && (retry || source != 'miss:${sources.join(",")}')) continue;
      if (t != null && (t.sourceId == 'local' ? available[t.id] != true : !sources.contains(t.sourceId))) continue;
      for (final i in keys[r.read<String>('key')]!) {
        if (i.wanted.libraryOnly && t != null && t.sourceId != 'local') continue;
        out[i.id] ??= (
          item: i,
          track: t,
          score: r.read<double>('score'),
          source: source,
          note: t == null && source == manualSource ? l10n.markedAsNoMatch : null,
          corrected: null,
        );
      }
    }
    return out;
  }

  void _remember(Batch b, ExternalTrack t, int? track, double score, String? source) {
    if (t.libraryOnly) return;
    final manual = source == manualSource;
    if (!manual && (track == null ? source?.startsWith('miss:') != true : score < 0.7)) return;
    final ttl = manual
        ? const Duration(days: 28)
        : track == null
        ? const Duration(minutes: 15)
        : const Duration(days: 7);
    for (final key in [_cacheKey(t), if (track != null && score >= 0.85 && !manual) ?_isrcKey(t)]) {
      if (++_writes % 128 == 0) {
        b.customStatement(
          'DELETE FROM import_cache WHERE rowid IN (SELECT rowid FROM import_cache ORDER BY expires DESC LIMIT -1 OFFSET 8064)',
        );
      }
      b.customStatement(
        """INSERT INTO import_cache(key,track_id,score,source,expires) VALUES (?,?,?,?,?)
        ON CONFLICT(key) DO UPDATE SET track_id=excluded.track_id,score=excluded.score,source=excluded.source,expires=excluded.expires
        WHERE excluded.source='manual' OR COALESCE(import_cache.source,'')!='manual' OR import_cache.expires<=?""",
        [
          key,
          track,
          score,
          source,
          DateTime.now().add(ttl).millisecondsSinceEpoch,
          DateTime.now().millisecondsSinceEpoch,
        ],
      );
    }
  }

  Future<void> pruneCache() async {
    await _db.customStatement('DELETE FROM import_cache WHERE expires<=?', [DateTime.now().millisecondsSinceEpoch]);
    await _db.customStatement(
      'DELETE FROM import_cache WHERE rowid IN (SELECT rowid FROM import_cache ORDER BY expires DESC LIMIT -1 OFFSET 8192)',
    );
  }

  Future<void> saveBatch(List<ImportDecision> decisions, {bool remember = true}) async {
    if (decisions.isEmpty) return;
    await _db.batch((b) {
      for (final d in decisions) {
        b.update(
          _db.importItems,
          ImportItemsCompanion(
            status: Value(d.track == null ? 'unmatched' : 'matched'),
            trackId: Value(d.track?.id),
            confidence: Value(d.score),
            matchSource: Value(d.source),
            note: Value(d.note),
            json: d.corrected == null ? const Value.absent() : Value(jsonEncode(d.corrected!.toJson())),
          ),
          where: (i) => i.id.equals(d.item.id) & i.status.equals('pending'),
        );
        if (remember) _remember(b, d.item.wanted, d.track?.id, d.score, d.source);
      }
    });
  }

  /// Link newly indexed files without asking the online catalog again.
  /// Manual choices, skipped rows, duplicates and unresolved work stay put.
  Future<int> linkLocalFiles(int jobId) async {
    final changes=<ImportDecision>[];
    // This is an explicit, one-shot lookup. Build a Unicode-aware title
    // index once for the whole playlist. SQLite NOCASE folds ASCII only.
    final titles = <String,List<Track>>{};
    for (final track in await LibraryRepository(_db).watchTracks().first) {
      (titles[track.title.trim().toLowerCase()] ??= []).add(track);
    }
    for (var offset=0;;offset+=100){
      final rows=await watchItems(jobId,offset:offset).first;
      final todo=rows.where((i)=>!i.decided && i.track?.sourceId!='local' &&
        (i.status==ImportItemStatus.unmatched || i.status==ImportItemStatus.matched)).toList();
      for(final i in todo){
        final candidates=titles[i.wanted.title.trim().toLowerCase()];
        if(candidates==null) continue;
        final best=MatchScorer.best(i.wanted,candidates);
        if(best==null || best.score.value<0.85 || !await File(best.track.uri).exists())continue;
        changes.add((item:i,track:best.track,score:best.score.value,source:'local',note:null,corrected:null));
      }
      if(rows.length<100)break;
    }
    if(changes.isEmpty)return 0;
    return _db.transaction(()async{
      var linked=0;
      for(final change in changes){
        final original=change.item;
        final count=await (_db.update(_db.importItems)..where((i)=>
          i.id.equals(original.id) & i.jobId.equals(jobId) & i.status.equals(original.status.name) &
          (i.matchSource.isNull() | i.matchSource.equals(manualSource).not()) &
          (original.track==null?i.trackId.isNull():i.trackId.equals(original.track!.id)) &
          i.json.equals(jsonEncode(original.wanted.toJson())))).write(ImportItemsCompanion(
            status:const Value('matched'),trackId:Value(change.track!.id),confidence:Value(change.score),
            matchSource:const Value('local'),note:const Value(null)));
        linked+=count;
      }
      if(linked>0) await writePlaylist(jobId,finish:false);
      return linked;
    });
  }

  Future<void> _manual(int id) async {
    final row = await item(id);
    if (row != null) await _db.batch((b) => _remember(b, row.wanted, row.track?.id, row.confidence, manualSource));
  }

  Future<void> saveMatch(
    int itemId, {
    required int? trackId,
    required double confidence,
    String? source,
    String? note,
    ExternalTrack? wanted,
  }) async {
    await (_db.update(_db.importItems)..where((i) => i.id.equals(itemId))).write(
      ImportItemsCompanion(
        // Names read off a picture, corrected by a sure match.
        json: wanted == null ? const Value.absent() : Value(jsonEncode(wanted.toJson())),
        status: Value((trackId == null ? ImportItemStatus.unmatched : ImportItemStatus.matched).name),
        trackId: Value(trackId),
        confidence: Value(confidence),
        matchSource: Value(source),
        note: Value(note),
      ),
    );
    if (source == manualSource) await _manual(itemId);
  }

  /// Use the same acceptance rule as the playlist, including legacy jobs.
  Future<List<ImportItem>> downloadableItems(int jobId, {int after = -1, required Set<String> sources}) async {
    final accepted = _db.importItems.confidence.isBiggerOrEqualValue(0.7) |
        _db.importItems.matchSource.equals(manualSource) |
        CustomExpression<bool>('NOT EXISTS (SELECT 1 FROM import_progress WHERE job_id = $jobId)');
    final q =
        _db.select(_db.importItems).join([innerJoin(_db.tracks, _db.tracks.id.equalsExp(_db.importItems.trackId))])
          ..where(
            _db.importItems.jobId.equals(jobId) &
                _db.importItems.position.isBiggerThanValue(after) &
                accepted &
                _db.importItems.status.equals(ImportItemStatus.matched.name) &
                _db.tracks.sourceId.isIn(sources),
          )
          ..limit(64)
          ..orderBy([OrderingTerm(expression: _db.importItems.position)]);
    final rows = await q.get();
    return [for (final r in rows) _item(r.readTable(_db.importItems), r.readTable(_db.tracks))];
  }

  /// The song now lives in a file: same match, new track.
  Future<int> relinkItem(int itemId, int trackId, {required int expectedId}) => (_db.update(
    _db.importItems,
  )..where((i) => i.id.equals(itemId) & i.trackId.equals(expectedId)))
      .write(ImportItemsCompanion(trackId: Value(trackId)));

  Stream<ImportSaveOptions> watchSaveOptions(int id) => _db.customSelect(
    """WITH candidates AS (
        SELECT t.source_id, i.status, COALESCE(i.match_source,'') AS decision,
          COALESCE(json_extract(i.json,'\$.libraryOnly'),0) AS restricted,
          i.status='matched' AND (i.confidence>=0.7 OR i.match_source='manual' OR p.job_id IS NULL) AS confirmed
        FROM import_items i LEFT JOIN tracks t ON t.id=i.track_id
        LEFT JOIN import_progress p ON p.job_id=i.job_id WHERE i.job_id=?
      ) SELECT COUNT(CASE WHEN source_id='youtube' AND confirmed AND NOT restricted THEN 1 END) AS yt,
        COUNT(CASE WHEN source_id='audius' AND confirmed AND NOT restricted THEN 1 END) AS au,
        COUNT(CASE WHEN status='unmatched' AND decision!='manual' AND NOT restricted THEN 1 END) AS search,
        COUNT(CASE WHEN status='unmatched' AND restricted THEN 1 END) AS private_items
      FROM candidates""",
    variables: [Variable.withInt(id)], readsFrom: {_db.importItems, _db.tracks, _db.importJobs},
  ).watchSingle().map((r) => (
    youtube: r.read<int>('yt'),
    audius: r.read<int>('au'),
    canSearch: r.read<int>('search'),
    privateItems: r.read<int>('private_items'),
  ));

  /// "Yes, this is the right song."
  Future<void> acceptMatch(int itemId) async {
    await (_db.update(
      _db.importItems,
    )..where((i) => i.id.equals(itemId))).write(const ImportItemsCompanion(matchSource: Value(manualSource)));
    await _manual(itemId);
  }

  /// "None of these": the song stays out of the playlist and isn't asked about again.
  Future<void> rejectMatch(int itemId) =>
      saveMatch(itemId, trackId: null, confidence: 0, source: manualSource, note: l10n.markedAsNoMatch);

  /// Everything still waiting for a decision, across all imports.
  Stream<List<ImportItem>> watchReview({int limit = 60, int offset = 0}) {
    final q =
        _db.select(_db.importItems).join([
            leftOuterJoin(_db.tracks, _db.tracks.id.equalsExp(_db.importItems.trackId)),
            innerJoin(_db.importJobs, _db.importJobs.id.equalsExp(_db.importItems.jobId)),
          ])
          ..where(
            (_db.importItems.status.equals(ImportItemStatus.unmatched.name) |
                    (_db.importItems.status.equals(ImportItemStatus.matched.name) &
                        _db.importItems.confidence.isSmallerThanValue(0.7))) &
                (_db.importItems.matchSource.isNull() | _db.importItems.matchSource.equals(manualSource).not()),
          )
          ..limit(limit, offset: offset)
          ..orderBy([
            OrderingTerm.desc(_db.importJobs.updatedAt),
            OrderingTerm.desc(_db.importJobs.id),
            OrderingTerm(expression: _db.importItems.position),
          ]);
    return q.watch().map(
      (rows) => [
        for (final row in rows)
          _item(row.readTable(_db.importItems), row.readTableOrNull(_db.tracks), row.readTable(_db.importJobs).name),
      ],
    );
  }

  /// Asks again about songs nothing was found for. "No match" decisions stay.
  Future<void> requeueUnmatched(int jobId) =>
      (_db.update(_db.importItems)..where(
            (i) =>
                i.jobId.equals(jobId) &
                i.status.equals(ImportItemStatus.unmatched.name) &
                (i.matchSource.isNull() | i.matchSource.equals(manualSource).not()),
          ))
          .write(ImportItemsCompanion(status: Value(ImportItemStatus.pending.name), note: const Value(null)));

  /// Only complete snapshots enter this transaction. Each occurrence consumes
  /// one old row, so duplicate tracks retain independent manual decisions.
  Future<ResyncResult> resync(int jobId, ImportedList fresh, {bool preview = false, bool allowEmpty = false}) =>
      _db.transaction(() async {
        if (fresh.tracks.isEmpty && !allowEmpty) throw StateError('Empty snapshot requires confirmation');
        final rows =
            await (_db.select(_db.importItems)
                  ..where((i) => i.jobId.equals(jobId))
                  ..orderBy([(i) => OrderingTerm(expression: i.position)]))
                .get();
        final byKey = <String, Queue<ImportItemRow>>{};
        for (final r in rows) {
          final t = ExternalTrack.fromJson(jsonDecode(r.json) as Map<String, dynamic>);
          (byKey[_songKey(t)] ??= Queue()).add(r);
        }
        var added = 0, moved = 0, removed = 0;
        await _db.batch((b) {
          for (var i = 0; i < fresh.tracks.length; i++) {
            final t = fresh.tracks[i];
            final same = byKey[_songKey(t)];
            final json = jsonEncode(t.toJson());
            if (same != null && same.isNotEmpty) {
              final old = same.removeFirst();
              if (old.position != i) moved++;
              final retry = old.status == 'duplicate' || (old.status == 'matched' && old.trackId == null);
              if (!preview && (retry || old.position != i || old.json != json)) {
                b.update(
                  _db.importItems,
                  ImportItemsCompanion(
                    position: Value(i),
                    json: Value(json),
                    status: retry ? const Value('pending') : const Value.absent(),
                    duplicateOf: const Value(null),
                  ),
                  where: (x) => x.id.equals(old.id),
                );
              }
            } else {
              added++;
              if (!preview) {
                b.insert(_db.importItems, ImportItemsCompanion.insert(jobId: jobId, position: i, json: json));
              }
            }
          }
          for (final left in byKey.values.expand((x) => x)) {
            removed++;
            if (!preview) b.deleteWhere(_db.importItems, (x) => x.id.equals(left.id));
          }
        });
        if (!preview) {
          await reading(jobId, false);
          if (_retirement(fresh) case final expires?) {
            await _db.customStatement('UPDATE import_progress SET retire_at=? WHERE job_id=?', [expires, jobId]);
          }
          await setState(jobId, ImportJobState.matching);
          await writePlaylist(jobId, finish: false);
        }
        return ResyncResult(added: added, removed: removed, moved: moved);
      });

  /// Puts a decision on an item into the job's playlist right away.
  Future<void> refreshPlaylistOfItem(int itemId) async {
    final item = await (_db.select(_db.importItems)..where((i) => i.id.equals(itemId))).getSingleOrNull();
    if (item != null) await writePlaylist(item.jobId, finish: false);
  }

  Future<void> setItemStatus(int itemId, ImportItemStatus status) => (_db.update(
    _db.importItems,
  )..where((i) => i.id.equals(itemId))).write(ImportItemsCompanion(status: Value(status.name)));

  Future<void> setState(int jobId, ImportJobState state, {String? message}) =>
      (_db.update(_db.importJobs)..where((j) => j.id.equals(jobId))).write(
        ImportJobsCompanion(state: Value(state.name), message: Value(message), updatedAt: Value(DateTime.now())),
      );

  Future<void> rename(int jobId, String name) =>
      (_db.update(_db.importJobs)..where((j) => j.id.equals(jobId))).write(ImportJobsCompanion(name: Value(name)));

  Future<void> deleteJob(int jobId) => (_db.delete(_db.importJobs)..where((j) => j.id.equals(jobId))).go();

  /// Same admission rule as the playlist, excluding manual additions outside
  /// this import and low-confidence suggestions still awaiting review.
  static const _acceptedTracks = """SELECT track_id FROM import_items WHERE job_id=? AND status='matched'
      AND track_id IS NOT NULL AND (confidence>=0.7 OR match_source='manual' OR NOT EXISTS
      (SELECT 1 FROM import_progress WHERE job_id=?)) ORDER BY position""";

  Future<List<int>> acceptedTrackIds(int jobId) async {
    final rows = await _db.customSelect(_acceptedTracks,
      variables: [Variable.withInt(jobId), Variable.withInt(jobId)]).get();
    return rows.map((r) => r.read<int>('track_id')).toSet().toList();
  }

  /// Creates (or refreshes) the Prism playlist: matched songs in import order,
  /// then any songs the user added to it by hand. With [finish] the job counts
  /// as done. Returns null when there is nothing to show yet.
  Future<int?> writePlaylist(int jobId, {bool finish = true}) => _db.transaction(() async {
    final job = await (_db.select(_db.importJobs)..where((j) => j.id.equals(jobId))).getSingle();
    const tracksSql = _acceptedTracks;
    final vars = [Variable.withInt(jobId), Variable.withInt(jobId)];
    var playlistId = job.playlistId;
    if (playlistId != null &&
        await (_db.select(_db.playlists)..where((p) => p.id.equals(playlistId!))).getSingleOrNull() == null) {
      playlistId = null; // deleted by the user meanwhile
    }
    if (playlistId != null) {
      // A growing, untouched playlist needs only one INSERT SELECT for the
      // new suffix. Keep entry ids and avoid round-tripping all rows to Dart.
      final pid = Variable.withInt(playlistId);
      final current = await _db
          .customSelect(
            'SELECT json_group_array(track_id) AS ids,COUNT(*) AS n FROM '
            '(SELECT track_id FROM playlist_entries WHERE playlist_id=? ORDER BY position)',
            variables: [pid],
          )
          .getSingle();
      final n = current.read<int>('n');
      if (current.read<String>('ids') == job.writtenTrackIds) {
        final wanted =
            (await _db
                    .customSelect('SELECT json_group_array(track_id) AS ids FROM ($tracksSql)', variables: vars)
                    .getSingle())
                .read<String>('ids');
        final previous = job.writtenTrackIds;
        if (n == 0 || wanted == previous || wanted.startsWith('${previous.substring(0, previous.length - 1)},')) {
          if (wanted != previous) {
            await _db.customInsert(
              'INSERT INTO playlist_entries(playlist_id,track_id,position) '
              'SELECT ?,track_id,?+ROW_NUMBER() OVER ()-1 FROM ($tracksSql LIMIT -1 OFFSET ?)',
              variables: [pid, Variable.withInt(n), ...vars, Variable.withInt(n)],
              updates: {_db.playlistEntries},
            );
            await (_db.update(
              _db.playlists,
            )..where((p) => p.id.equals(playlistId!))).write(PlaylistsCompanion(updatedAt: Value(DateTime.now())));
          }
          if (finish || wanted != previous) {
            await (_db.update(_db.importJobs)..where((j) => j.id.equals(jobId))).write(
              ImportJobsCompanion(
                writtenTrackIds: Value(wanted),
                updatedAt: Value(DateTime.now()),
                state: finish ? Value(ImportJobState.done.name) : const Value.absent(),
                message: finish ? const Value(null) : const Value.absent(),
              ),
            );
          }
          return playlistId;
        }
      }
    }
    final items = await _db.customSelect(tracksSql, variables: vars).get();
    if (playlistId == null && items.isEmpty) return null;
    playlistId ??= await _db.into(_db.playlists).insert(PlaylistsCompanion.insert(name: _name(job.name)));
    final written = (jsonDecode(job.writtenTrackIds) as List).cast<int>();
    final current =
        await (_db.select(_db.playlistEntries)
              ..where((e) => e.playlistId.equals(playlistId!))
              ..orderBy([(e) => OrderingTerm(expression: e.position)]))
            .get();
    // Songs the import found, in import order. Two items can point at one file
    // and both stay: that is how the imported playlist was laid out.
    final wanted = [for (final i in items) i.read<int>('track_id')];
    final counts = <int, int>{};
    for (final id in written) {
      counts[id] = (counts[id] ?? 0) + 1;
    }
    final byHand = <int>[];
    final owned = <int>[];
    for (final e in current) {
      if ((counts[e.trackId] ?? 0) > 0) {
        counts[e.trackId] = counts[e.trackId]! - 1;
        owned.add(e.trackId);
      } else {
        byHand.add(e.trackId);
      }
    }
    // Preserve user removals and reordering. When the imported subsequence
    // has been edited, only append genuinely new occurrences.
    var managed = wanted;
    var next = [...wanted, ...byHand];
    if (owned.length != written.length || Iterable<int>.generate(owned.length).any((i) => owned[i] != written[i])) {
      final before = <int, int>{};
      for (final id in written) {
        before[id] = (before[id] ?? 0) + 1;
      }
      final extra = <int>[];
      for (final id in wanted) {
        if ((before[id] ?? 0) > 0) {
          before[id] = before[id]! - 1;
        } else {
          extra.add(id);
        }
      }
      next = [for (final e in current) e.trackId, ...extra];
      managed = [...written, ...extra];
    }
    await _db.batch((b) {
      for (var i = 0; i < next.length; i++) {
        if (i < current.length) {
          final old = current[i];
          if (old.trackId != next[i] || old.position != i) {
            b.update(
              _db.playlistEntries,
              PlaylistEntriesCompanion(trackId: Value(next[i]), position: Value(i)),
              where: (e) => e.id.equals(old.id),
            );
          }
        } else {
          b.insert(
            _db.playlistEntries,
            PlaylistEntriesCompanion.insert(playlistId: playlistId!, trackId: next[i], position: i),
          );
        }
      }
      for (final old in current.skip(next.length)) {
        b.deleteWhere(_db.playlistEntries, (e) => e.id.equals(old.id));
      }
    });
    await (_db.update(
      _db.playlists,
    )..where((p) => p.id.equals(playlistId!))).write(PlaylistsCompanion(updatedAt: Value(DateTime.now())));
    await (_db.update(_db.importJobs)..where((j) => j.id.equals(jobId))).write(
      ImportJobsCompanion(
        playlistId: Value(playlistId),
        writtenTrackIds: Value(jsonEncode(managed)),
        state: finish ? Value(ImportJobState.done.name) : const Value.absent(),
        message: finish ? const Value(null) : const Value.absent(),
        updatedAt: Value(DateTime.now()),
      ),
    );
    return playlistId;
  });

  static String _name(String n) {
    final t = n.trim();
    return t.isEmpty ? l10n.importedPlaylist : (t.length > 200 ? t.substring(0, 200) : t);
  }
}
