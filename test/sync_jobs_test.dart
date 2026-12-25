import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism/core/db/app_database.dart';
import 'package:prism/features/online/data/import_repository.dart';
import 'package:prism/features/online/domain/external_track.dart';
import 'package:prism/features/tools/data/sync_jobs.dart';
import 'package:prism/features/tools/data/sync_records.dart';

import 'library_test.dart' show row;

void main() {
  late AppDatabase db;
  late ImportRepository repo;
  late SyncIndex index;
  late SyncJobs jobs;
  final songKey = 'track/${syncDigest("song")}';
  final listKey = 'list/${syncDigest("list")}';
  const fileSong = ExternalTrack(service: OnlineService.file, title: 'Песня', url: r'C:\private\song.flac');
  const fileJob = ImportedList(
    origin: OnlineService.file,
    name: 'Файл',
    sourceUrl: r'C:\private\mix.m3u',
    tracks: [fileSong],
  );
  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = ImportRepository(db);
    index = SyncIndex();
    jobs = SyncJobs(db, index);
  });
  tearDown(() => db.close());

  Future<SyncRecords> capture({int? track, int? playlist}) async {
    final data = <String, SyncData>{};
    await jobs.capture(data, {?track: songKey}, {?playlist: listKey}, (kind, id, seed) {
      final k = index.byId(kind)[id] ?? '$kind/${syncDigest(seed)}';
      index.rows[k] = id;
      return k;
    });
    return data;
  }

  Future<void> apply(SyncRecords data, {int? track, bool includeList = false}) {
    return db.transaction(
      () => jobs.apply({...data, if (includeList) listKey: {}}, data.keys.toSet(), {songKey: ?track}),
    );
  }

  test('public jobs remap playlist, duplicates, written ids and decisions, without starting work', () async {
    final song = await db.into(db.tracks).insert(row('a.flac', 'Title'));
    const wanted = ExternalTrack(
      service: OnlineService.youtube,
      title: 'Title',
      artists: ['Artist'],
      url: 'https://www.youtube.com/watch?v=abcdefghijk&secret=1',
      artworkUrl: 'https://i.ytimg.com/vi/abcdefghijk/default.jpg?secret=2',
      externalId: 'abcdefghijk',
      guessed: true,
    );
    final id = await repo.createJob(
      const ImportedList(
        name: 'Public',
        origin: OnlineService.youtube,
        sourceUrl: 'https://www.youtube.com/playlist?list=PLabc&secret=3',
        tracks: [
          wanted,
          wanted,
          fileSong,
          ExternalTrack(service: OnlineService.file, title: 'Another'),
        ],
      ),
    );
    final items = await repo.watchItems(id).first;
    await repo.saveMatch(items.first.id, trackId: song, confidence: 0.6, source: manualSource, note: 'secret=4');
    await repo.rejectMatch(items[2].id);
    final playlist = (await repo.writePlaylist(id, finish: false))!;
    await repo.setState(id, ImportJobState.paused, message: 'secret=5');
    final captured = await capture(track: song, playlist: playlist);
    final text = jsonEncode(captured);
    expect(text, isNot(contains('secret')));
    expect(text, isNot(contains('private')));
    final k = captured.keys.single;
    expect(captured[k]!['source'], 'https://www.youtube.com/playlist?list=PLabc');
    expect(captured[k]!['written'], [songKey]);

    // Simulate a clean installation with different integer keys.
    await repo.deleteJob(id);
    final targetSong = await db.into(db.tracks).insert(row('new.flac', 'Title'));
    final targetList = await db.into(db.playlists).insert(PlaylistsCompanion.insert(name: 'New'));
    index.rows.clear();
    index.rows[listKey] = targetList;
    await apply(captured, track: targetSong, includeList: true);
    final created = (await db.select(db.importJobs).get()).single;
    expect(created.id, isNot(id));
    expect(created.playlistId, targetList);
    expect(jsonDecode(created.writtenTrackIds), [targetSong]);
    expect((await repo.watchJob(created.id).first)!.held, isTrue);
    expect(await repo.unfinished(), isEmpty);
    final local = await repo.watchItems(created.id).first;
    expect(local[0].track?.id, targetSong);
    expect(local[0].wanted.url, 'https://www.youtube.com/watch?v=abcdefghijk');
    expect(local[0].wanted.artworkUrl, 'https://i.ytimg.com/vi/abcdefghijk/default.jpg');
    expect(local[0].decided, isTrue);
    expect(local[0].confidence, 0.6);
    expect(local[1].duplicateOf, 0);
    expect(local[2].decided, isTrue);
    expect(local[2].status, ImportItemStatus.unmatched);
    expect(local[3].status, ImportItemStatus.pending);
    expect(await capture(track: targetSong, playlist: targetList), captured);

    await apply(captured, track: targetSong, includeList: true);
    expect((await db.select(db.importJobs).get()).single.id, created.id);
    expect(await repo.watchItems(created.id).first, hasLength(4));
    await db.transaction(() => jobs.apply({}, {k}, {}));
    expect(await db.select(db.importJobs).get(), isEmpty);
    expect(await db.select(db.importItems).get(), isEmpty);
    expect(await db.select(db.playlists).get(), hasLength(2));
  });

  test('legacy account rows, unexpired API metadata and account links stay local', () async {
    await repo.createJob(
      const ImportedList(
        name: 'Private',
        origin: OnlineService.spotify,
        tracks: [
          fileSong,
          ExternalTrack(service: OnlineService.spotify, title: 'API', libraryOnly: true),
        ],
      ),
    );
    final marked = await repo.createJob(fileJob);
    await db.customStatement('INSERT INTO import_progress(job_id, retire_at) VALUES (?, 1)', [marked]);
    await repo.createJob(
      const ImportedList(
        name: 'Account',
        origin: OnlineService.youtube,
        sourceUrl: 'prism-account://youtube/likes',
        tracks: [fileSong],
      ),
    );
    expect(await capture(), isEmpty);
    final k = 'job/${syncDigest("marked")}';
    index.rows[k] = marked;
    await db.transaction(() => jobs.apply({}, {k}, {}));
    expect(await db.select(db.importJobs).get(), hasLength(3));
  });

  test('an edit from another device preserves the originating M3U and track paths locally', () async {
    final id = await repo.createJob(fileJob);
    final data = await capture();
    expect(jsonEncode(data), isNot(contains('private')));
    data.values.single['name'] = 'Renamed';
    await apply(data);
    final job = (await repo.watchJob(id).first)!;
    expect(job.name, 'Renamed');
    expect(job.sourceUrl, fileJob.sourceUrl);
    expect((await repo.watchItems(id).first).single.wanted.url, fileSong.url);
    expect(await capture(), data);
  });

  test('reject unsafe source, path injection and invalid decisions atomically', () async {
    await repo.createJob(fileJob);
    final data = await capture();
    final job = data.values.single;
    job['source'] = 'file:///path/to/another/file';
    await expectLater(apply(data), throwsFormatException);
    job.remove('source');
    final item = (job['items'] as List).single;
    item['song']['url'] = '/path/to/another/file';
    await expectLater(apply(data), throwsFormatException);
    item['song'].remove('url');
    item['status'] = 'invalid';
    await expectLater(apply(data), throwsFormatException);
    expect((await db.select(db.importItems).get()).single.status, 'pending');
    expect((await db.select(db.importJobs).get()).single.sourceUrl, fileJob.sourceUrl);
  });

  test('public ID only and no private URL suffixes', () async {
    for (final (service, url) in [
      (OnlineService.soundcloud, 'https://soundcloud.com/public/sets/playlist/s-secret'),
      (OnlineService.youtube, 'https://youtube.com/watch?v=abc%26secret=1'),
      (OnlineService.appleMusic, 'https://music.apple.com/ru/album/%D0%94/1234?i=111&secret=2#secret'),
      (OnlineService.yandex, 'https://music.yandex.example.com/playlists/secret'),
    ]) {
      await repo.createJob(ImportedList(name: service.name, origin: service, sourceUrl: url, tracks: [fileSong]));
    }
    final data = await capture();
    expect(jsonEncode(data), isNot(contains('secret')));
    expect(
      data.values.where((v) => v['source'] != null).single['source'],
      'https://music.apple.com/ru/album/%D0%94/1234?i=111',
    );
    await apply(data);
    expect(await capture(), data);
  });
}
