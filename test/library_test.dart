import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism/features/library/application/library_providers.dart';
import 'package:prism/features/library/application/library_watcher.dart';
import 'package:prism/features/library/data/audio_metadata_tag_reader.dart';
import 'package:prism/features/playlists/application/share_inbox.dart';
import 'package:path/path.dart' as p;
import 'package:prism/core/db/app_database.dart';
import 'package:prism/features/library/data/library_repository.dart';
import 'package:prism/features/library/data/library_scanner.dart';
import 'package:prism/features/library/data/search_text.dart';
import 'package:prism/features/library/domain/library_models.dart';
import 'package:prism/features/library/domain/tag_reader.dart';
import 'package:prism/features/settings/data/settings_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:prism/features/playlists/data/playlist_repository.dart';

/// Returns tags based on the file name: "Artist - Title.mp3". Counts reads so
/// tests can check that unchanged files are skipped.
class FakeTagReader extends TagReader {
  int reads = 0;

  @override
  Future<AudioTags> read(String path, {bool withCover = true}) async {
    reads++;
    final name = p.basenameWithoutExtension(path);
    final parts = name.split(' - ');
    return AudioTags(
      artist: parts.length > 1 ? parts.first : null,
      title: parts.length > 1 ? parts.last : null,
      album: p.basename(p.dirname(path)),
      duration: const Duration(minutes: 3),
      coverBytes: name.contains('cover') ? Uint8List.fromList([0xFF, 0xD8, 0xFF, 0x00]) : null,
    );
  }
}

TracksCompanion row(String uri, String title, {String artist = '', String album = ''}) => TracksCompanion.insert(
      uri: uri,
      folder: p.dirname(uri),
      title: title,
      artist: Value(artist),
      album: Value(album),
      searchText: Value(buildSearchText(title: title, artist: artist, album: album)),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late LibraryRepository repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = LibraryRepository(db);
  });
  tearDown(() => db.close());

  test('schema 8 migrates to schema 10 with its track and favorites intact', () async {
    final directory = await Directory.systemTemp.createTemp('prism_library_migrate_');
    addTearDown(() => directory.delete(recursive: true));
    final file = File(p.join(directory.path, 'v8.sqlite'));
    var old = AppDatabase(NativeDatabase(file, logStatements: false));
    final oldRepo = LibraryRepository(old);
    await oldRepo.upsertTracks([row('/music/song.mp3', 'Original')]);
    final original = (await oldRepo.watchTracks().first).single;
    await oldRepo.toggleFavorite(original.id);
    // Construct the exact pre-feature stores using the schema's former columns.
    await old.customStatement('DROP INDEX idx_import_title');
    await old.customStatement('ALTER TABLE tracks DROP COLUMN file_identity');
    await old.customStatement('ALTER TABLE tracks DROP COLUMN file_missing');
    await old.customStatement('ALTER TABLE removed_tracks DROP COLUMN file_identity');
    await old.customStatement('PRAGMA user_version = 8');
    await old.close();

    old = AppDatabase(NativeDatabase(file));
    addTearDown(old.close);
    final upgraded = LibraryRepository(old);
    expect((await upgraded.watchTracks().first).single.id, original.id);
    expect(await upgraded.isFavorite(original.id), isTrue);
    expect((await upgraded.scanInventory()).single.missing, isFalse);
  });

  test('automatic updates are off by default and the opt-in survives a restart', () async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    final store = SettingsStore(SharedPreferencesAsync());
    final initial = await store.load();
    expect(initial.autoUpdateMusicFolders, isFalse);
    await store.save(initial.copyWith(autoUpdateMusicFolders: true));
    expect((await SettingsStore(SharedPreferencesAsync()).load()).autoUpdateMusicFolders, isTrue);
  });

  group('search', () {
    test('normalizes accents, case and punctuation', () {
      expect(normalizeForSearch('Beyoncé — AC/DC!'), 'beyonce — ac dc');
      expect(searchTokens('  Daft   PUNK '), ['daft', 'punk']);
    });

    test('every token must match somewhere', () async {
      await repo.upsertTracks([
        row('/m/a.mp3', 'One More Time', artist: 'Daft Punk', album: 'Discovery'),
        row('/m/b.mp3', 'Around the World', artist: 'Daft Punk', album: 'Homework'),
        row('/m/c.mp3', 'Café del Mar', artist: 'Energy 52'),
      ]);
      expect((await repo.search('daft')).length, 2);
      expect((await repo.search('daft discovery')).single.title, 'One More Time');
      expect((await repo.search('cafe')).single.artist, 'Energy 52');
      expect(await repo.search('nothing here'), isEmpty);
      expect(await repo.search('   '), isEmpty);
    });

    test('LIKE wildcards in the query are treated literally', () async {
      await repo.upsertTracks([row('/m/a.mp3', '100% Pure'), row('/m/b.mp3', '1000 Pure')]);
      expect((await repo.search('100%')).single.title, '100% Pure');
    });
  });

  group('repository', () {
    test('upsert by uri keeps the id (favorites survive rescans)', () async {
      await repo.upsertTracks([row('/m/a.mp3', 'Old title')]);
      final id = (await repo.search('old')).single.id;
      await repo.toggleFavorite(id);
      await repo.upsertTracks([row('/m/a.mp3', 'New title')]);
      final t = (await repo.search('new')).single;
      expect(t.id, id);
      expect(await repo.isFavorite(id), isTrue);
    });

    test('albums and artists are aggregated', () async {
      await repo.upsertTracks([
        row('/m/1.mp3', 'a', artist: 'X', album: 'A1'),
        row('/m/2.mp3', 'b', artist: 'X', album: 'A1'),
        row('/m/3.mp3', 'c', artist: 'X', album: 'A2'),
        row('/m/4.mp3', 'd', artist: 'Y', album: 'B'),
      ]);
      final albums = await repo.watchAlbums().first;
      expect(albums.map((a) => (a.name, a.trackCount)), containsAll([('A1', 2), ('A2', 1), ('B', 1)]));
      final artists = await repo.watchArtists().first;
      final x = artists.firstWhere((a) => a.name == 'X');
      expect((x.trackCount, x.albumCount), (3, 2));
    });

    test('tracksByIds keeps the requested order and skips missing ids', () async {
      await repo.upsertTracks([row('/m/1.mp3', 'a'), row('/m/2.mp3', 'b'), row('/m/3.mp3', 'c')]);
      final all = await repo.watchTracks().first;
      final idOf = {for (final t in all) t.title: t.id};
      final got = await repo.tracksByIds([idOf['c']!, 999, idOf['a']!]);
      expect(got.map((t) => t.title), ['c', 'a']);
    });

    test('removeFolder deletes only that folder (not a prefix sibling)', () async {
      final sep = p.separator;
      await repo.addFolder('${sep}music');
      await repo.upsertTracks([
        row('${sep}music${sep}a.mp3', 'a'),
        row('${sep}music2${sep}b.mp3', 'b'),
      ]);
      await repo.removeFolder('${sep}music');
      final left = await repo.watchTracks().first;
      expect(left.single.title, 'b');
    });
  });

  group('scanner', () {
    late Directory root;
    late Directory artDir;
    late FakeTagReader tags;
    late LibraryScanner scanner;

    setUp(() async {
      root = await Directory.systemTemp.createTemp('prism_scan_');
      artDir = Directory(p.join(root.path, '_art'));
      tags = FakeTagReader();
      scanner = LibraryScanner(repository: repo, tagReader: tags, artworkDir: artDir, batchSize: 2);
    });
    tearDown(() => root.delete(recursive: true));

    Future<File> touch(String rel) async {
      final f = File(p.join(root.path, rel));
      await f.create(recursive: true);
      await f.writeAsString('fake audio $rel');
      return f;
    }

    test('finds supported files only, reads tags, falls back to file name', () async {
      await touch('Album A/Daft Punk - One More Time.mp3');
      await touch('Album A/Untagged.flac');
      await touch('Album B/sub/Artist - Song cover.m4a');
      await touch('Album B/notes.txt');
      await touch('Album B/image.jpg');

      final events = await scanner.scanFolders([root.path]).toList();
      final done = events.last as ScanFinished;
      expect(done.added, 3);

      final tracks = await repo.watchTracks().first;
      expect(tracks.map((t) => t.title), containsAll(['One More Time', 'Untagged', 'Song cover']));
      final omt = tracks.firstWhere((t) => t.title == 'One More Time');
      expect(omt.artist, 'Daft Punk');
      expect(omt.album, 'Album A');
      expect(omt.durationMs, 180000);
      // Cover written to the artwork cache.
      final withArt = tracks.firstWhere((t) => t.title == 'Song cover');
      expect(withArt.artworkPath, isNotNull);
      expect(File(withArt.artworkPath!).existsSync(), isTrue);
    });

    test('rescan skips unchanged files and removes deleted ones', () async {
      await touch('a/X - One.mp3');
      final gone = await touch('a/X - Two.ogg');
      await scanner.scanFolders([root.path]).drain<void>();
      expect(tags.reads, 2);

      await gone.delete();
      final events = await scanner.scanFolders([root.path]).toList();
      final done = events.last as ScanFinished;
      expect(tags.reads, 2, reason: 'unchanged file must not be re-read');
      expect((done.added, done.updated, done.removed), (0, 0, 1));
      expect((await repo.watchTracks().first).single.title, 'One');
    });

    test('missing root folder is ignored', () async {
      final events = await scanner.scanFolders([p.join(root.path, 'does-not-exist')]).toList();
      expect((events.last as ScanFinished).added, 0);
    });

    test('dropped songs join the library at once, without their folder', () async {
      final a = await touch('Downloads/Daft Punk - One More Time.mp3');
      final b = await touch('Downloads/Untagged.flac');
      await touch('Downloads/other.mp3'); // not dropped
      final events = await scanner.scanFiles([a.path, b.path, p.join(root.path, 'Downloads', 'readme.txt')]).toList();
      expect((events.last as ScanFinished).added, 2);
      expect((await repo.watchTracks().first).map((t) => t.title), unorderedEquals(['One More Time', 'Untagged']));
      expect(await repo.folders(), isEmpty, reason: 'only the songs, not the whole folder');

      // A scan of the library folders later leaves them alone.
      await touch('Library/X - Song.mp3');
      await scanner.scanFolders([p.join(root.path, 'Library')]).drain<void>();
      expect(await repo.watchTracks().first, hasLength(3));
    });

    test('a rename across roots keeps the original row, favorites, history and playlist', () async {
      final original = await touch('left/old.mp3');
      final right = await Directory(p.join(root.path, 'right')).create();
      final roots = [original.parent.path, right.path];
      for (final path in roots) {
        await repo.addFolder(path);
      }
      await scanner.scanAll().drain<void>();
      final track = (await repo.watchTracks().first).single;
      final playlist = await db.into(db.playlists).insert(PlaylistsCompanion.insert(name: 'Kept'));
      await db.into(db.playlistEntries).insert(PlaylistEntriesCompanion.insert(
        playlistId: playlist, trackId: track.id, position: 0,
      ));
      await db.into(db.plays).insert(PlaysCompanion.insert(
        trackId: track.id, playedAt: DateTime(2026, 12, 14), listenedMs: 12000,
      ));
      await repo.toggleFavorite(track.id);
      await repo.saveLoudness(track.id, lufs: -13.1, truePeakDb: -1.7);
      final destination = p.join(right.path, 'new.mp3');
      await original.rename(destination);
      await scanner.scanFolders([right.path]).drain<void>();
      final after = (await repo.watchTracks().first).single;
      expect((after.id, after.uri), (track.id, destination));
      expect(await repo.isFavorite(track.id), isTrue);
      expect((await db.select(db.plays).getSingle()).trackId, track.id);
      expect((await db.select(db.playlistEntries).getSingle()).trackId, track.id);
      expect((await db.select(db.tracks).getSingle()).loudnessLufs, -13.1);

      await File(destination).delete();
      await scanner.scanFolders([right.path]).drain<void>();
      expect(await repo.watchTracks().first, isEmpty);
      expect(await repo.trackById(track.id), isNotNull);
      expect(await repo.isFavorite(track.id), isTrue);
      expect(await db.select(db.plays).get(), hasLength(1));
    });

    test('unplugged roots keep their rows and a returned root updates them', () async {
      final original = await touch('disk/song.mp3');
      final drive = original.parent;
      await repo.addFolder(drive.path);
      await scanner.scanAll().drain<void>();
      final id = (await repo.watchTracks().first).single.id;
      final offline = await drive.rename(p.join(root.path, 'unplugged'));
      await scanner.scanAll().drain<void>();
      expect((await repo.watchTracks().first).single.id, id);
      await offline.rename(drive.path);
      await touch('disk/album/next.flac');
      await scanner.scanAll().drain<void>();
      expect((await repo.watchTracks().first).map((t) => t.title), unorderedEquals(['song', 'next']));
    });

    test('deliberately removed files stay excluded when moved', () async {
      final original = await touch('album/removed.mp3');
      await scanner.scanFolders([root.path]).drain<void>();
      final row = (await repo.watchTracks().first).single;
      await repo.removeFromLibrary([row]);
      await original.rename(p.join(root.path, 'new-name.mp3'));
      await scanner.scanFolders([root.path]).drain<void>();
      expect(await repo.watchTracks().first, isEmpty);
      expect(await repo.watchRemoved().first, hasLength(1));
    });

    test('ambiguous identical copies do not inherit an unrelated track id', () async {
      final original = await touch('original.mp3');
      await scanner.scanFolders([root.path]).drain<void>();
      final old = (await repo.watchTracks().first).single;
      await original.copy(p.join(root.path, 'copy-one.mp3'));
      await original.copy(p.join(root.path, 'copy-two.mp3'));
      await original.delete();
      await scanner.scanFolders([root.path]).drain<void>();
      final visible = await repo.watchTracks().first;
      expect(visible, hasLength(2));
      expect(visible.map((track) => track.id), isNot(contains(old.id)));
      expect(await repo.trackById(old.id), isNotNull);
    });

    test('scoped refresh parses changed tags without scanning other directories', () async {
      final a = await touch('one/edited.mp3');
      await touch('two/untouched.mp3');
      await scanner.scanFolders([root.path]).drain<void>();
      final before = (await repo.watchTracks().first).firstWhere((track) => p.equals(track.uri, a.path));
      await a.writeAsString('changed metadata and size');
      await a.setLastModified(DateTime.now().subtract(const Duration(seconds: 10)));
      await touch('two/not-yet-scanned.flac');
      await scanner.scanFolders([a.parent.path]).drain<void>();
      expect(tags.reads, 3);
      expect((await repo.watchTracks().first).map((t) => t.id), contains(before.id));
      expect(await repo.watchTracks().first, hasLength(2));
    });

    test('indexes thousands of songs and reads only one changed file during a targeted refresh', () async {
      final bulk = LibraryScanner(repository: repo, tagReader: tags, artworkDir: artDir);
      final album = Directory(p.join(root.path, 'bulk'))..createSync();
      const count = 2200;
      for (var i = 0; i < count; i++) {
        File(p.join(album.path, 'song-$i.flac')).writeAsStringSync('fixture track $i');
      }
      final changed = File(p.join(album.path, 'song-1.flac'));
      await changed.setLastModified(DateTime.now().subtract(const Duration(seconds: 10)));
      final sw = Stopwatch()..start();
      final startRss = ProcessInfo.currentRss;
      await bulk.scanFolders([root.path]).drain<void>();
      final initial = sw.elapsedMilliseconds;
      final indexedRss = ProcessInfo.currentRss;
      expect(await repo.trackCount(), count);
      expect(tags.reads, count);
      final mtime = await changed.lastModified();
      await changed.writeAsString('fixture track X');
      await changed.setLastModified(mtime);
      // A file event can report tag edits even when an editor restores the mtime.
      sw.reset();
      await bulk.scanChanges(
        roots: [root.path], dirs: {}, files: {changed.path}, retry: {}, active: () => true,
      ).drain<void>();
      expect(await repo.trackCount(), count);
      expect(tags.reads, count + 1);
      // ignore: avoid_print
      print('Smart Library fixture: $count initial in ${initial}ms; 1 targeted refresh in ${sw.elapsedMilliseconds}ms; '
          'test-process RSS ${startRss ~/ 1048576} → ${indexedRss ~/ 1048576} MiB');
    });

    test('automatic scans defer a growing or truncated WAV before inserting it', () async {
      final wav = await touch('big.wav');
      final header = ByteData(12)
        ..setUint32(0, 0x52494646)
        ..setUint32(4, 1024 * 1024, Endian.little)
        ..setUint32(8, 0x57415645);
      await wav.writeAsBytes(header.buffer.asUint8List());
      final retry = <String>{};
      final real = LibraryScanner(repository: repo, tagReader: AudioMetadataTagReader(), artworkDir: artDir);
      Future<void> scan() => real.scanChanges(
        roots: [root.path], dirs: {}, files: {wav.path}, retry: retry, active: () => true,
      ).drain<void>();
      await scan();
      expect(retry, contains(wav.path));
      await wav.setLastModified(DateTime.now().subtract(const Duration(seconds: 10)));
      retry.clear();
      await scan();
      expect(retry, contains(wav.path));
      expect(await repo.watchTracks().first, isEmpty);
    });

    test('manual requests and watcher refreshes serialize without dropping work', () async {
      final a = await touch('first/song.mp3');
      final b = await touch('second/track.ogg');
      await b.setLastModified(DateTime.now().subtract(const Duration(seconds: 10)));
      await repo.addFolder(root.path);
      final container = ProviderContainer(overrides: [
        libraryRepositoryProvider.overrideWithValue(repo),
        libraryScannerProvider.overrideWithValue(scanner),
      ]);
      addTearDown(container.dispose);
      final control = container.read(scanControllerProvider.notifier);
      await Future.wait([
        control.rescanFolder(a.parent.path),
        control.refreshWatched(roots: [root.path], directories: {}, files: {b.path}, retry: {}, active: () => true),
      ]);
      expect(await repo.watchTracks().first, hasLength(2));
    });

    test('a Windows recursive watcher notices a nested album and stops when disabled', () async {
      await repo.addFolder(root.path);
      final baseline = Completer<void>();
      final nextScan = Completer<void>();
      final watcher = LibraryWatcher(repo.watchFolders, ({
        required roots, required directories, required files, required retry, required active,
      }) async {
        await scanner.scanChanges(
          roots: roots, dirs: directories, files: files, retry: retry, active: active,
        ).drain<void>();
        if (!baseline.isCompleted) {
          baseline.complete();
        } else if (!nextScan.isCompleted && (await repo.watchTracks().first).isNotEmpty) {
          nextScan.complete();
        }
      });
      addTearDown(watcher.dispose);
      watcher.setEnabled(true);
      await baseline.future.timeout(const Duration(seconds: 10));
      final file = await touch('nested/album/song.flac');
      await file.setLastModified(DateTime.now().subtract(const Duration(seconds: 10)));
      await nextScan.future.timeout(const Duration(seconds: 15));
      expect(p.equals((await repo.watchTracks().first).single.uri, file.path), isTrue);
      watcher.setEnabled(false);
      await touch('after-disable.mp3');
      await Future<void>.delayed(const Duration(seconds: 3));
      expect(await repo.watchTracks().first, hasLength(1));
    }, skip: Platform.isWindows ? null : 'Windows recursive watcher');

    test('what was dropped: songs, folders, and playlists for import', () async {
      final song = await touch('d/a.MP3');
      final list = await touch('d/list.m3u');
      final folder = Directory(p.join(root.path, 'album'))..createSync();
      final (songs, folders, others) = await DeepLinks.sortDropped([list.path, folder.path, song.path]);
      expect(songs, [song.path]);
      expect(folders, [folder.path]);
      expect(others, [list.path]);
    });
  });

  group('playlists', () {
    late PlaylistRepository playlists;
    late List<int> trackIds;

    setUp(() async {
      playlists = PlaylistRepository(db);
      await repo.upsertTracks([for (var i = 1; i <= 4; i++) row('/m/$i.mp3', 'S$i')]);
      trackIds = [for (final t in await repo.watchTracks().first) t.id];
    });

    Future<List<String>> titles(int id) async => [for (final i in await playlists.watchItems(id).first) i.track.title];

    test('stale selection cannot delete or reorder a different playlist', () async {
      final a = await playlists.create('A');
      final b = await playlists.create('B');
      await playlists.addTracks(a, trackIds);
      await playlists.addTracks(b, trackIds);
      final ids = (await playlists.watchItems(b).first).map((e) => e.entryId).toList();
      await playlists.setOrder(a, ids.reversed.toList());
      await playlists.removeEntry(a, ids.first);
      await playlists.removeEntries(a, ids.toSet());
      expect(await titles(b), ['S1', 'S2', 'S3', 'S4']);
    });

    test('create, add, reorder, remove, rename, delete', () async {
      final id = await playlists.create('  Road trip  ');
      await playlists.addTracks(id, trackIds);
      expect(await titles(id), ['S1', 'S2', 'S3', 'S4']);

      await playlists.move(id, 0, 3);
      expect(await titles(id), ['S2', 'S3', 'S4', 'S1']);

      final items = await playlists.watchItems(id).first;
      await playlists.removeEntry(id, items[1].entryId);
      expect(await titles(id), ['S2', 'S4', 'S1']);

      await playlists.rename(id, 'Night drive');
      final list = await playlists.watchPlaylists().first;
      expect((list.single.name, list.single.trackCount), ('Night drive', 3));

      await playlists.delete(id);
      expect(await playlists.watchPlaylists().first, isEmpty);
    });

    test('same song can be added twice; empty names get a default', () async {
      final id = await playlists.create('   ');
      await playlists.addTracks(id, [trackIds[0], trackIds[0]]);
      expect(await titles(id), ['S1', 'S1']);
      expect((await playlists.watchPlaylists().first).single.name, 'New playlist');
    });

    test('deleting a track removes it from playlists (cascade)', () async {
      final id = await playlists.create('p');
      await playlists.addTracks(id, trackIds);
      await repo.deleteByUris(['/m/2.mp3']);
      expect(await titles(id), ['S1', 'S3', 'S4']);
    });
  });
}
