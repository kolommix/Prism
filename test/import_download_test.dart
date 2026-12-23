import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism/core/db/app_database.dart';
import 'package:prism/core/providers.dart';
import 'package:prism/features/library/application/library_providers.dart';
import 'package:prism/features/library/domain/track.dart';
import 'package:prism/features/online/application/import_downloader.dart';
import 'package:prism/features/online/application/import_flow.dart';
import 'package:prism/features/online/application/match_service.dart';
import 'package:prism/features/online/data/photo_reader.dart';
import 'package:prism/features/online/domain/photo_songs.dart';
import 'package:prism/features/online/application/import_file_check.dart';
import 'package:prism/features/online/application/import_repair.dart';
import 'package:prism/features/online/application/online_hub.dart';
import 'package:prism/features/online/application/online_providers.dart';
import 'package:prism/features/online/data/import_repository.dart';
import 'package:prism/features/online/data/oauth.dart';
import 'package:prism/features/online/data/online_config.dart';
import 'package:prism/features/online/data/online_http.dart';
import 'package:prism/features/online/data/remote_track_store.dart';
import 'package:prism/features/online/data/stream_cache.dart';
import 'package:prism/features/online/domain/external_track.dart';
import 'package:prism/features/online/domain/online_error.dart';
import 'package:prism/features/online/services/music_service_module.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// Writes a small file instead of asking YouTube.
class _FakeYoutube extends MusicServiceModule {
  Completer<void>? gate;
  @override
  String get playableSourceId => 'youtube';
  int calls = 0;
  bool refuse = false;

  /// Video ids YouTube won't let us save.
  final blocked = <String>{};
  List<Track> results = const [];
  final saved = <String>[];

  @override
  OnlineService get service => OnlineService.youtube;
  @override
  Set<ModuleFeature> get features => const {ModuleFeature.stream, ModuleFeature.search};

  @override
  Future<String> download(Track track, String targetPathWithoutExt) async {
    calls++;
    await gate?.future;
    if (refuse) throw OnlineException(OnlineErrorKind.rateLimited, service: service);
    final id = Uri.parse(track.uri).queryParameters['v']!;
    if (blocked.contains(id)) throw OnlineException(OnlineErrorKind.notFound, service: service);
    saved.add(id);
    await File('$targetPathWithoutExt.m4a').writeAsString('audio');
    return 'm4a';
  }

  @override
  Future<List<Track>> search(String query, {int limit = 20}) async => results;
}

class _Photo extends PhotoReader {
  @override
  Future<OcrPage> read(String path) async =>
      ocrPageFromNative(jsonDecode(await File('test/fixtures/photo/phone_dark.json').readAsString()) as Map);
}

/// Says a file is whole unless its name holds a "broken" video id.
class _Check extends ImportFileCheck {
  final broken = <String>{};
  int checks = 0;

  @override
  Future<SavedAudio> check(File file, {int expectedMs = 0}) async {
    checks++;
    if (broken.any((id) => file.path.contains('[$id].')) || file.readAsStringSync() == 'broken') {
      return const SavedAudio(ok: false, reason: 'test');
    }
    return const SavedAudio(ok: true, durationMs: 199000);
  }
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test('file names are safe and keep the video id', () {
    expect(importFileName('AC/DC', 'Back: In "Black"?', 'abc'), 'AC DC - Back In Black [abc]');
    expect(importFileName('', 'Song', 'x'), 'Song [x]');
    expect(importFileName('A', 'y' * 300, 'x').length, lessThan(140));
  });

  test('waits longer after each refusal, and never gives up for good', () {
    // YouTube's "slow down" can last hours on a busy connection, so the last
    // steps are longer than they used to be (30 minutes was too eager).
    expect([for (var i = 0; i < 8; i++) importRetryDelay(i).inMinutes], [2, 5, 10, 20, 40, 60, 60, 60]);
  });

  test('old saved flags load with downloads off', () {
    expect(OnlineFlags.fromJson(const {'youtube': true}).importDownload, isFalse);
    expect(OnlineFlags.fromJson(const OnlineFlags(importDownload: true).toJson()).importDownload, isTrue);
  });

  group('downloads', () {
    late AppDatabase db;
    late Directory dir;
    late ProviderContainer c;
    late _FakeYoutube yt;
    late _Check check;
    late ImportRepository repo;

    setUp(() async {
      SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
      db = AppDatabase(NativeDatabase.memory());
      dir = await Directory.systemTemp.createTemp('prism_dl_');
      yt = _FakeYoutube();
      check = _Check();
      final hub = OnlineHub(
        configLoader: OnlineConfigLoader(dir),
        prefs: SharedPreferencesAsync(),
        tokens: MemoryTokenStore(),
        http: OnlineHttp(),
        launch: (_) async => true,
        cache: StreamCache(Directory('${dir.path}/stream_cache')),
      );
      await hub.init();
      c = ProviderContainer(overrides: [
        appDatabaseProvider.overrideWithValue(db),
        onlineHubProvider.overrideWithValue(hub),
        importDownloadModuleProvider.overrideWithValue(yt),
        matchServiceProvider.overrideWithValue(MatchService(
          localSearch: (_) async => [], localByUri: (_) async => null, playable: () => [yt],
        )),
        importFileCheckProvider.overrideWithValue(check),
      ]);
      repo = c.read(importRepositoryProvider);
    });
    tearDown(() async {
      c.dispose();
      await db.close();
      await dir.delete(recursive: true);
    });

    Future<Track> remote(String id) => RemoteTrackStore(db).ensure(Track(
          id: 0,
          sourceId: 'youtube',
          uri: 'https://www.youtube.com/watch?v=$id',
          title: 'Band - Song $id (Official Video)',
          artist: 'BandVEVO',
          durationMs: 200000,
        ));

    Future<int> job(int songs) => repo.createJob(ImportedList(
          name: 'Mix',
          origin: OnlineService.spotify,
          tracks: [
            for (var i = 0; i < songs; i++)
              ExternalTrack(service: OnlineService.spotify, title: 'Song $i', artists: const ['Band'], album: 'LP', externalId: '$i'),
          ],
        ));

    Future<void> finished() async {
      for (var i = 0; i < 400; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        if (c.read(importDownloaderProvider)?.running == false) return;
      }
      fail('never finished');
    }

    test('a search result saved to the library becomes a normal song', () async {
      final t = await remote('bbb');
      final downloader = c.read(importDownloaderProvider.notifier);
      final id = await downloader.saveToLibrary(t);
      var library = await c.read(libraryRepositoryProvider).watchTracks().first;
      final song = library.firstWhere((x) => x.id == id);
      expect(song.sourceId, 'local');
      expect(song.uri, contains('[bbb]'));
      expect(File(song.uri).existsSync(), isTrue);
      expect(song.durationMs, 199000, reason: 'the length of what was really saved');

      // Saving the same video again reuses the file and the song.
      expect(await downloader.saveToLibrary(t), id);
      library = await c.read(libraryRepositoryProvider).watchTracks().first;
      expect(library.length, 1);
    });

    test('a found song becomes a real library song with the imported names', () async {
      final id = await job(1);
      final item = (await repo.watchItems(id).first).single;
      await repo.saveMatch(item.id, trackId: (await remote('aaa')).id, confidence: 0.9, source: 'youtube');

      c.read(importDownloaderProvider.notifier).poke(id);
      await finished();

      final library = await c.read(libraryRepositoryProvider).watchTracks().first;
      expect(library.single.title, 'Song 0');
      expect(library.single.artist, 'Band');
      expect(library.single.album, 'LP');
      expect(library.single.durationMs, 199000, reason: 'the length of what was really saved');
      expect(library.single.uri, contains('[aaa]'));
      expect(File(library.single.uri).existsSync(), isTrue);

      final now = (await repo.watchItems(id).first).single;
      expect(now.track?.sourceId, 'local');
      expect(now.confidence, 0.9, reason: 'same match');
      final saved = (await repo.watchJob(id).first)!;
      final entries = await (db.select(db.playlistEntries)..where((e) => e.playlistId.equals(saved.playlistId!))).get();
      expect(entries.single.trackId, library.single.id, reason: 'the playlist plays the file');
      expect(c.read(importDownloaderProvider)!.done, 1);
    });

    test('an import and a simultaneous individual save share one complete file', () async {
      final id = await job(1);
      final item = (await repo.watchItems(id).first).single;
      final t = await remote('share');
      await repo.saveMatch(item.id, trackId: t.id, confidence: 1, source: 'youtube');
      final queue = c.read(importDownloaderProvider.notifier);
      yt.gate = Completer<void>();
      queue.poke(id);
      for (var n = 0; n < 100 && yt.calls == 0; n++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      final also = queue.saveToLibrary(t);
      yt.gate!.complete();
      final localId = await also;
      await finished();
      expect((await repo.watchItems(id).first).single.track?.id, localId);
      expect(yt.calls, 1);
      expect(c.read(importDownloadDirProvider).listSync().single, isA<File>());
    });

    test('a song that only streams stays out of the library until it is saved', () async {
      final id = await job(1);
      final item = (await repo.watchItems(id).first).single;
      await repo.saveMatch(item.id, trackId: (await remote('str')).id, confidence: 0.9, source: 'youtube');
      expect(await c.read(libraryRepositoryProvider).watchTracks().first, isEmpty);
    });

    test('pre-progress legacy imports retain the original accepted songs', () async {
      final id = await job(1);
      final item = (await repo.watchItems(id).first).single;
      await repo.saveMatch(item.id, trackId: (await remote('bbb')).id, confidence: 0.55, source: 'youtube');
      c.read(importDownloaderProvider.notifier).poke(id);
      await finished();
      expect(yt.calls, 1);
      expect(await c.read(libraryRepositoryProvider).watchTracks().first, hasLength(1));
    });

    test('photo and public list reach files automatically, including simultaneous arrivals', () async {
      final hub = c.read(onlineHubProvider);
      await hub.setFlags(hub.flags.copyWith(youtubeExtractor: true, importDownload: true));
      final flow = c.read(importFlowProvider);
      final photo = (await flow.readPhotos(['fixture'], reader: _Photo())).single.tracks.first;
      yt.results = [
        Track(id: 0, sourceId: 'youtube', uri: 'https://www.youtube.com/watch?v=photo',
          title: photo.title, artist: photo.artist, durationMs: photo.durationMs),
        const Track(id: 0, sourceId: 'youtube', uri: 'https://www.youtube.com/watch?v=list',
          title: 'Moonlight', artist: 'Band', durationMs: 200000),
      ];
      final ids = await flow.start([
        ImportedList(name: 'Photo', origin: OnlineService.file, tracks: [photo]),
        const ImportedList(name: 'Public', origin: OnlineService.deezer, sourceUrl: 'https://www.deezer.com/playlist/1',
          tracks: [ExternalTrack(service: OnlineService.deezer, title: 'Moonlight', artists: ['Band'], durationMs: 200000)]),
      ]);
      for (final id in ids) {
        await repo.watchItems(id).firstWhere((rows) => rows.single.track?.sourceId == 'local')
            .timeout(const Duration(seconds: 8));
      }
      await finished();
      expect(yt.saved, unorderedEquals(['photo', 'list']));
      expect(await c.read(libraryRepositoryProvider).watchTracks().first, hasLength(2));
    });

    test('unconfirmed guesses stay in review and a late download cannot overwrite a manual fix', () async {
      final id = await repo.createJob(const ImportedList(name: 'Review', origin: OnlineService.file,
          tracks: [ExternalTrack(service: OnlineService.file, title: 'Test')]), progressive: true);
      await repo.reading(id, false);
      final item = (await repo.watchItems(id).first).single;
      final first = await remote('first');
      await repo.saveMatch(item.id, trackId: first.id, confidence: 0.55, source: 'youtube');
      final queue = c.read(importDownloaderProvider.notifier);
      queue.poke(id);
      await finished();
      expect(yt.calls, 0);
      expect((await repo.watchSaveOptions(id).first).youtube, 0);
      await repo.acceptMatch(item.id);
      expect((await repo.watchSaveOptions(id).first).youtube, 1);
      yt.gate = Completer<void>();
      queue.retry(id);
      for (var i = 0; i < 100 && yt.calls == 0; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(yt.calls, 1);
      final next = await remote('chosen');
      await repo.saveMatch(item.id, trackId: next.id, confidence: 1, source: manualSource);
      yt.gate!.complete();
      await finished();
      expect((await repo.item(item.id))!.track?.id, next.id);
    });

    test('a blocked upload is replaced by another upload of the same song', () async {
      yt.blocked.add('blk');
      yt.results = [
        Track(id: 0, sourceId: 'youtube', uri: 'https://www.youtube.com/watch?v=blk', title: 'Song 0', artist: 'Band', durationMs: 200000),
        Track(id: 0, sourceId: 'youtube', uri: 'https://www.youtube.com/watch?v=zzz', title: 'Other thing', artist: 'Nobody', durationMs: 50000),
        Track(id: 0, sourceId: 'youtube', uri: 'https://www.youtube.com/watch?v=alt', title: 'Band - Song 0', artist: 'Band - Topic', durationMs: 200000),
      ];
      final id = await job(1);
      final item = (await repo.watchItems(id).first).single;
      await repo.saveMatch(item.id, trackId: (await remote('blk')).id, confidence: 0.9, source: 'youtube');
      c.read(importDownloaderProvider.notifier).poke(id);
      await finished();
      expect(yt.saved, ['alt'], reason: 'the unrelated result is not taken');
      final library = await c.read(libraryRepositoryProvider).watchTracks().first;
      expect(library.single.title, 'Song 0', reason: 'keeps the imported names');
      expect((await repo.watchItems(id).first).single.track?.sourceId, 'local');
    });

    test('blocked songs do not stop the others, cut-off files are cleaned up', () async {
      final folder = c.read(importDownloadDirProvider);
      await folder.create(recursive: true);
      final stale = File('${folder.path}/Old [x].webm.part')..writeAsStringSync('');
      // yt-dlp's leftovers of a cut-off save of 'ok': not "already saved".
      final frag = File('${folder.path}/Song [ok].m4a.part-Frag3')..writeAsStringSync('');
      final ytdl = File('${folder.path}/Song [ok].m4a.ytdl')..writeAsStringSync('');
      final id = await job(6);
      final items = await repo.watchItems(id).first;
      for (var i = 0; i < items.length; i++) {
        if (i < 5) yt.blocked.add('b$i');
        await repo.saveMatch(items[i].id, trackId: (await remote(i < 5 ? 'b$i' : 'ok')).id, confidence: 0.9, source: 'youtube');
      }
      c.read(importDownloaderProvider.notifier).poke(id);
      await finished();
      expect(stale.existsSync(), isFalse);
      expect(frag.existsSync() || ytdl.existsSync(), isFalse);
      expect(yt.saved, ['ok'], reason: 'five blocked in a row is not a refusing service');
      expect(c.read(importDownloaderProvider)!.failed, 5);
    });

    test('the same video is not downloaded twice', () async {
      final id = await job(2);
      final items = await repo.watchItems(id).first;
      final t = await remote('ccc');
      await repo.saveMatch(items[0].id, trackId: t.id, confidence: 0.9, source: 'youtube');
      c.read(importDownloaderProvider.notifier).poke(id);
      await finished();
      final first = yt.calls;
      await repo.saveMatch(items[1].id, trackId: t.id, confidence: 0.9, source: 'youtube');
      c.read(importDownloaderProvider.notifier).poke(id);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await finished();
      expect(yt.calls, first);
    });

    test('stops when the service keeps refusing, the song keeps streaming, retry works', () async {
      yt.refuse = true;
      final id = await job(8);
      final items = await repo.watchItems(id).first;
      for (var i = 0; i < items.length; i++) {
        await repo.saveMatch(items[i].id, trackId: (await remote('v$i')).id, confidence: 0.9, source: 'youtube');
      }
      c.read(importDownloaderProvider.notifier).poke(id);
      await finished();
      final d = c.read(importDownloaderProvider)!;
      expect(d.failed, greaterThanOrEqualTo(ImportDownloader.giveUpAfter));
      expect(d.failed, lessThan(8), reason: 'gives up instead of hammering the service');
      expect(d.message, isNotNull);
      expect((await repo.watchItems(id).first).first.track?.sourceId, 'youtube');

      yt.refuse = false;
      c.read(importDownloaderProvider.notifier).retry(id);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await finished();
      expect((await c.read(libraryRepositoryProvider).watchTracks().first), hasLength(8));
    });

    test('a broken save is thrown away and another upload is saved', () async {
      check.broken.add('hol');
      yt.results = [
        Track(id: 0, sourceId: 'youtube', uri: 'https://www.youtube.com/watch?v=alt', title: 'Band - Song 0', artist: 'Band - Topic', durationMs: 200000),
      ];
      final id = await job(1);
      final item = (await repo.watchItems(id).first).single;
      await repo.saveMatch(item.id, trackId: (await remote('hol')).id, confidence: 0.9, source: 'youtube');
      c.read(importDownloaderProvider.notifier).poke(id);
      await finished();
      expect(yt.saved, ['hol', 'alt']);
      final folder = c.read(importDownloadDirProvider);
      expect(folder.listSync().where((e) => e.path.contains('[hol]')), isEmpty, reason: 'the broken file is gone');
      expect((await c.read(libraryRepositoryProvider).watchTracks().first).single.uri, contains('[alt]'));
    });

    test('a broken file from an older version is not reused', () async {
      final folder = c.read(importDownloadDirProvider)..createSync(recursive: true);
      final old = File('${folder.path}/Old name [ddd].m4a')..writeAsStringSync('broken');
      final id = await job(1);
      final item = (await repo.watchItems(id).first).single;
      await repo.saveMatch(item.id, trackId: (await remote('ddd')).id, confidence: 0.9, source: 'youtube');
      c.read(importDownloaderProvider.notifier).poke(id);
      await finished();
      expect(yt.calls, 1, reason: 'saved again instead of reusing the broken copy');
      expect(old.existsSync(), isFalse);
      expect((await repo.watchItems(id).first).single.track?.sourceId, 'local');
    });

    test('repair: broken saved songs stream again and are saved once more', () async {
      final id = await job(2);
      final items = await repo.watchItems(id).first;
      await repo.saveMatch(items[0].id, trackId: (await remote('good1234567')).id, confidence: 0.9, source: 'youtube');
      await repo.saveMatch(items[1].id, trackId: (await remote('bad12345678')).id, confidence: 0.9, source: 'youtube');
      c.read(importDownloaderProvider.notifier).poke(id);
      await finished();
      expect(await c.read(libraryRepositoryProvider).watchTracks().first, hasLength(2));

      // Later it turns out one of them is broken (saved by an old version).
      check.broken.add('bad12345678');
      final callsBefore = yt.calls;
      final found = await c.read(importRepairProvider).run();
      expect(found, 1);
      final now = await repo.watchItems(id).first;
      expect(now[0].track?.sourceId, 'local');
      expect(now[1].track?.sourceId, isNot('local'), reason: 'back to the stream until it is saved again');
      expect((await c.read(libraryRepositoryProvider).watchTracks().first).map((t) => t.uri), everyElement(isNot(contains('bad12345678'))));

      // It gets saved again (whole this time).
      check.broken.clear();
      c.read(importDownloaderProvider.notifier).poke(id);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await finished();
      expect(yt.calls, greaterThan(callsBefore));
      expect(await c.read(libraryRepositoryProvider).watchTracks().first, hasLength(2));

      // Whole files are checked once, not at every start.
      final before = check.checks;
      expect(await c.read(importRepairProvider).run(), 0);
      expect(check.checks - before, lessThanOrEqualTo(1));
    });

    test('video id in saved file names', () {
      expect(ImportRepair.videoIdInFileName(r'C:mA - B [dQw4w9WgXcQ].m4a'), 'dQw4w9WgXcQ');
      expect(ImportRepair.videoIdInFileName('A - B [short].m4a'), isNull);
    });
  });
}
