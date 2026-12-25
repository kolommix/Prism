import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../core/db/app_database.dart';
import '../../online/data/import_repository.dart';
import '../../online/domain/external_track.dart';
import '../../online/domain/link_parser.dart';
import 'sync_records.dart';
import 'sync_tracks.dart' show syncCoverUrl;

/// Keep public catalog links usable for an explicit re-read. Local sources,
/// account/short links, private SoundCloud suffixes and signed parameters
/// cannot be used on a different device.
String? _publicLink(String? source, OnlineService service) {
  if (source == null || source.length > 2048 || service == OnlineService.file) return null;
  final link = parseMusicLink(source);
  if (link == null || link.service != service || link.kind == LinkKind.likes || link.kind == LinkKind.shortLink) {
    return null;
  }
  final url = link.url;
  if (url.scheme != 'https' || url.port != 443 || url.userInfo.isNotEmpty) return null;
  if (url.pathSegments.any((s) => RegExp(r'[\\/\x00-\x1f]').hasMatch(s))) return null;
  switch (service) {
    case OnlineService.youtube || OnlineService.spotify || OnlineService.deezer:
      return RegExp(r'^[a-zA-Z0-9_-]{1,160}$').hasMatch(link.id) ? link.canonicalUrl : null;
    case OnlineService.appleMusic:
      if (link.kind == LinkKind.track) {
        if (!RegExp(r'^[0-9]{1,30}$').hasMatch(link.id)) return null;
        return url.removeFragment().replace(queryParameters: {'i': link.id}).toString();
      }
    case OnlineService.soundcloud:
      if (url.pathSegments.length != (link.kind == LinkKind.track ? 2 : 3)) return null;
    case OnlineService.yandex:
      if (!RegExp(r'^music\.yandex\.(ru|com|kz|by|uz)$').hasMatch(url.host)) return null;
    default:
      return null;
  }
  return link.canonicalUrl;
}

final _id = RegExp(r'^[a-zA-Z0-9_.:-]{1,128}$');
final _match = RegExp(
  r'^(?:manual|local|youtube|soundcloud|audius|direct|error|miss:(?:youtube|soundcloud|audius)(?:,(?:youtube|soundcloud|audius)){0,2})$',
);

Map<String, Object?> _song(ExternalTrack wanted) {
  if (wanted.libraryOnly) throw const FormatException();
  final json = wanted.toJson()
    ..remove('url')
    ..remove('artworkUrl');
  if (wanted.service == OnlineService.file || !_id.hasMatch(wanted.externalId ?? '')) json.remove('externalId');
  if (!_id.hasMatch(wanted.isrc ?? '')) json.remove('isrc');
  if (_publicLink(wanted.url, wanted.service) case final url?) json['url'] = url;
  if (syncCoverUrl(wanted.artworkUrl) case final cover?) json['artworkUrl'] = cover;
  return json;
}

/// The durable import history travels with the playlists. Match caches,
/// running tasks, provider messages and errors (possibly containing local
/// paths or credentials) never travel. Decisions live in status/matchSource.
class SyncJobs {
  SyncJobs(this.db, this.index);
  final AppDatabase db;
  final SyncIndex index;

  // Also exclude legacy account jobs that predate import_progress.
  Future<Set<int>> _privateJobs() async => {
    for (final row in await db.customSelect("""
      SELECT job_id FROM import_progress WHERE retire_at IS NOT NULL
      UNION SELECT id FROM import_jobs WHERE source_url LIKE 'prism-account://%'
      UNION SELECT job_id FROM import_items WHERE
        CASE WHEN json_valid(json) THEN json_extract(json,'\$.libraryOnly') ELSE 1 END = 1
      """).get())
      row.read<int>('job_id'),
  };

  Future<List<ImportItemRow>> _items(int job) =>
      (db.select(db.importItems)
            ..where((i) => i.jobId.equals(job))
            ..orderBy([(i) => OrderingTerm.asc(i.position)]))
          .get();

  Future<void> capture(
    SyncRecords data,
    Map<int, String> tracks,
    Map<int, String> playlists,
    String Function(String kind, int id, Object seed) key,
  ) async {
    final excluded = await _privateJobs();
    for (final job in await db.select(db.importJobs).get()) {
      if (excluded.contains(job.id)) continue;
      final origin = OnlineService.byName(job.origin) ?? OnlineService.file;
      final source = _publicLink(job.sourceUrl, origin);
      final items = <SyncData>[];
      for (final item in await _items(job.id)) {
        final wanted = ExternalTrack.fromJson(jsonDecode(item.json) as SyncData);
        items.add({
          'position': item.position,
          'song': _song(wanted),
          'status': item.status,
          'track': ?tracks[item.trackId],
          'confidence': item.confidence,
          if (_match.hasMatch(item.matchSource ?? '')) 'match': item.matchSource,
          'duplicateOf': ?item.duplicateOf,
        });
      }
      final seed = source ?? [origin.name, job.name, job.createdAt.millisecondsSinceEpoch];
      data[key('job', job.id, seed)] = {
        'name': job.name,
        'origin': origin.name,
        'source': ?source,
        'playlist': ?playlists[job.playlistId],
        'written': [for (final id in jsonDecode(job.writtenTrackIds) as List) ?tracks[id]],
        'state': job.state,
        'createdMs': job.createdAt.millisecondsSinceEpoch,
        'updatedMs': job.updatedAt.millisecondsSinceEpoch,
        'items': items,
      };
    }
  }

  /// Called after playlists and tracks are remapped, in the merge transaction.
  Future<void> apply(SyncRecords merged, Set<String> changed, Map<String, int> tracks) async {
    final jobs = changed.where((k) => k.startsWith('job/'));
    if (jobs.isEmpty) return;
    final excluded = await _privateJobs();
    for (final k in jobs) {
      final id = index.rows[k];
      if (excluded.contains(id)) continue;
      final value = merged[k];
      if (value == null) {
        if (id != null) await (db.delete(db.importJobs)..where((j) => j.id.equals(id))).go();
        index.rows.remove(k);
        continue;
      }
      final current = id == null
          ? null
          : await (db.select(db.importJobs)..where((j) => j.id.equals(id))).getSingleOrNull();
      final origin = OnlineService.byName(value['origin'] as String?);
      final source = value['source'] as String?;
      final playlist = value['playlist'] as String?;
      final name = value['name'] as String;
      final state = value['state'] as String;
      final items = value['items'] as List;
      final written = value['written'] as List;
      if (origin == null ||
          source != _publicLink(source, origin) ||
          playlist != null && !playlist.startsWith('list/') ||
          !ImportJobState.values.any((s) => s.name == state) ||
          name.length > 4096 ||
          items.length > 300000 ||
          written.length > 300000) {
        throw const FormatException();
      }
      final entry = ImportJobsCompanion.insert(
        name: name,
        origin: origin.name,
        // A decision changed on the phone should not break file re-read on the PC.
        sourceUrl: Value(origin == OnlineService.file && current?.origin == origin.name ? current?.sourceUrl : source),
        playlistId: Value(merged.containsKey(playlist) ? index.rows[playlist] : null),
        writtenTrackIds: Value(jsonEncode([for (final key in written) ?tracks[key]])),
        state: Value(state),
        message: const Value(null),
        createdAt: Value(DateTime.fromMillisecondsSinceEpoch(value['createdMs'] as int)),
        updatedAt: Value(DateTime.fromMillisecondsSinceEpoch(value['updatedMs'] as int)),
      );
      final job = current?.id ?? await db.into(db.importJobs).insert(entry);
      index.rows[k] = job;
      final local = <int, ExternalTrack>{};
      if (current != null) {
        if (origin == OnlineService.file && current.origin == origin.name) {
          for (final i in await _items(job)) {
            local[i.position] = ExternalTrack.fromJson(jsonDecode(i.json) as SyncData);
          }
        }
        await (db.update(db.importJobs)..where((j) => j.id.equals(job))).write(entry);
        await (db.delete(db.importItems)..where((i) => i.jobId.equals(job))).go();
      }
      await db.customStatement(
        '''INSERT INTO import_progress(job_id,held) VALUES(?,1)
        ON CONFLICT(job_id) DO UPDATE SET held=1,reading=0,problem=NULL''',
        [job],
      );
      await db.batch((b) {
        var previous = -1;
        for (final item in items.cast<SyncData>()) {
          final position = item['position'] as int;
          final status = item['status'] as String;
          final confidence = (item['confidence'] as num).toDouble();
          final match = item['match'] as String?;
          final duplicate = item['duplicateOf'] as int?;
          if (position <= previous ||
              position > 1000000 ||
              duplicate != null && (duplicate < 0 || duplicate >= position) ||
              match != null && !_match.hasMatch(match) ||
              !confidence.isFinite ||
              confidence < 0 ||
              confidence > 1 ||
              !ImportItemStatus.values.any((s) => s.name == status)) {
            throw const FormatException();
          }
          previous = position;
          final raw = item['song'] as SyncData;
          final wanted = ExternalTrack.fromJson(raw);
          final song = _song(wanted);
          if (wanted.url != song['url'] || wanted.artworkUrl != song['artworkUrl']) throw const FormatException();
          final old = local[position];
          if (old?.url != null && jsonEncode(_song(old!)) == jsonEncode(song)) song['url'] = old.url;
          b.insert(
            db.importItems,
            ImportItemsCompanion.insert(
              jobId: job,
              position: position,
              // ImportRepository checks the canonical JSON before applying a
              // late local-file match. Keep ExternalTrack's normal key order.
              json: jsonEncode(ExternalTrack.fromJson(song).toJson()),
              status: Value(status),
              trackId: Value(tracks[item['track']]),
              confidence: Value(confidence),
              matchSource: Value(match),
              duplicateOf: Value(duplicate),
            ),
          );
        }
      });
    }
  }
}
