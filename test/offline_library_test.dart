import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism/core/db/app_database.dart';
import 'package:prism/core/providers.dart';
import 'package:prism/features/library/application/library_providers.dart';
import 'package:prism/features/library/data/library_repository.dart';
import 'package:prism/features/online/data/import_repository.dart';
import 'package:prism/features/online/data/stream_cache.dart';
import 'package:prism/features/playlists/data/playlist_repository.dart';

import 'support/offline_photo.dart';

void main() {
  test('old screenshot cache appears after restart, survives sorting and preserves the playlist on eviction', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final dir = await Directory.systemTemp.createTemp('prism_photo_cache');
    addTearDown(() => dir.delete(recursive: true));
    final cache = StreamCache(dir);
    final sample = await offlinePhotoFixture(db, cache);
    final songs = sample.songs;
    final library = LibraryRepository(db);
    final entries = PlaylistRepository(db);
    final jobs = ImportRepository(db);
    final key = StreamCache.keyFor(songs.last.sourceId, songs.last.uri);
    await File('${dir.path}/$key.m4a.part').writeAsString('not published');
    await File('${dir.path}/$key.m4a').create();
    final pending = await Directory('${dir.path}/pending-one').create();
    await File('${pending.path}/$key.m4a').writeAsString('pending');
    final first = File('${dir.path}/${StreamCache.keyFor(songs.first.sourceId, songs.first.uri)}.m4a');
    await first.setLastModified(DateTime(2015));
    final c = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        offlineFileKeysProvider.overrideWith((ref) => cache.watchKeys()),
      ],
    );
    addTearDown(c.dispose);
    final snapshots = <List<int>>[];
    c.listen(librarySongsProvider, (_, v) {
      if (v.hasValue) snapshots.add(v.value!.map((t) => t.id).toList());
    }, fireImmediately: true);
    Future<void> waitForSongs(int count) async {
      for (var i = 0; i < 150; i++) {
        final v = c.read(librarySongsProvider);
        if (v.hasError) throw v.error!;
        if (!v.isLoading && v.value?.length == count) return;
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      fail('Expected $count ready songs. Got $snapshots');
    }

    await waitForSongs(5);
    expect(snapshots.last, unorderedEquals(songs.take(5).map((t) => t.id)));
    expect((await first.lastModified()).year, 2015, reason: 'discovery cannot update LRU timestamps');
    final ids = c.read(offlineSongsProvider).requireValue.cached;
    expect(await jobs.watchStorage(sample.job, ids).first, (local: 0, cached: 5, online: 1));
    expect((await jobs.watchJob(sample.job).first)!.unmatched, 2);
    expect((await entries.watchItems(sample.playlist).first), hasLength(6));
    expect((await library.watchTracks().first), isEmpty, reason: 'file tools only see local files');
    expect((await library.search('Волны')), isEmpty);
    expect((await library.watchFolderSummaries().first), isEmpty);
    c.read(searchQueryProvider.notifier).set('волны');
    // Keep streams actively watched as the collection tabs do. Reading
    // only .future can pause an unobserved StreamProvider in Riverpod 3.
    c.listen(artistTracksProvider('Волны'), (_, _) {});
    c.listen(albumTracksProvider((album: 'В пути', artist: 'Волны')), (_, _) {});
    c.listen(albumsProvider, (_, _) {});
    c.listen(artistsProvider, (_, _) {});
    c.listen(searchResultsProvider, (_, _) {});
    expect(await c.read(searchResultsProvider.future), hasLength(5));
    expect(await c.read(artistTracksProvider('Волны').future), hasLength(5));
    expect(await c.read(albumTracksProvider((album: 'В пути', artist: 'Волны')).future), hasLength(5));
    expect(await c.read(albumsProvider.future), hasLength(1));
    expect(await c.read(artistsProvider.future), hasLength(1));
    c.read(trackSortProvider.notifier).set(TrackSort.duration);
    expect((await c.read(librarySongsProvider.future)).first.id, songs[4].id);
    await cache.remove(songs.first);
    await waitForSongs(4);
    expect(await c.read(searchResultsProvider.future), hasLength(4));
    await cache.clear();
    await waitForSongs(0);
    expect(await c.read(searchResultsProvider.future), isEmpty);
    expect(await entries.watchItems(sample.playlist).first, hasLength(6));
    expect(await jobs.watchStorage(sample.job, {}).first, (local: 0, cached: 0, online: 6));
  });
  test('a previously imported file wins over an offline copy of that exact upload', () {
    const uri = 'https://www.youtube.com/watch?v=fixture0003';
    final rows = [
      (id: 1, source: 'local', uri: '/app/imported_music/Track [fixture0003].m4a'),
      (id: 2, source: 'youtube', uri: uri),
    ];
    final index = OfflineSongs.match(rows, {StreamCache.keyFor('youtube', uri)});
    expect(index.cached, {2});
    expect(index.visible, isEmpty);
  });
}
