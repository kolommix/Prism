import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:prism/core/db/app_database.dart';
import 'package:prism/core/providers.dart';
import 'package:prism/features/library/domain/track.dart';
import 'package:prism/features/online/application/file_transfers.dart';
import 'package:prism/features/online/application/import_flow.dart';
import 'package:prism/features/online/application/match_service.dart';
import 'package:prism/features/online/application/online_hub.dart';
import 'package:prism/features/online/application/online_providers.dart';
import 'package:prism/features/online/data/import_repository.dart';
import 'package:prism/features/online/data/oauth.dart';
import 'package:prism/features/online/data/online_http.dart';
import 'package:prism/features/online/domain/external_track.dart';
import 'package:prism/features/online/domain/link_parser.dart';
import 'package:prism/features/online/domain/online_error.dart';
import 'package:prism/features/online/services/link_only/link_modules.dart';
import 'package:prism/features/online/services/music_service_module.dart';
import 'package:prism/features/online/services/youtube/data_api_backend.dart';
import 'package:prism/features/online/services/spotify/spotify_module.dart';

class _StalledFile implements AudioFileSource {
  final started = Completer<void>();
  final finish = Completer<void>();
  @override
  String get name => 'Ночной эфир.mp3';
  @override
  Future<int> length() async => 20000;
  @override
  Stream<List<int>> open() async* {
    yield List.filled(5000,3);
    started.complete();
    await finish.future;
    yield List.filled(15000,7);
  }
}

class _Hub implements OnlineHub {
  @override
  final playable = <MusicServiceModule>[];
  late MusicServiceModule reader;
  @override
  MusicServiceModule linkReader(OnlineService service) => reader;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Catalog extends MusicServiceModule {
  final queries = <String>[];
  final first = Completer<void>();
  final gate = Completer<void>();
  @override
  OnlineService get service => OnlineService.soundcloud;
  @override
  String get playableSourceId => 'soundcloud';
  @override
  Set<ModuleFeature> get features => {ModuleFeature.stream, ModuleFeature.search};
  @override
  Future<List<Track>> search(String query, {int limit = 20}) async {
    queries.add(query);
    if (queries.length == 2) first.complete();
    await gate.future;
    return [
      Track(
        id: 0,
        sourceId: 'soundcloud',
        uri: 'https://soundcloud.com/band/${query.split(" ").last}',
        title: query.substring(5),
        artist: 'Band',
        durationMs: 200000,
      ),
    ];
  }
}

ExternalTrack song(int i) => ExternalTrack(
  service: OnlineService.deezer,
  title: 'Song $i',
  artists: const ['Band'],
  durationMs: 200000,
  externalId: '$i',
);
ImportedList page(List<int> ids, {String? url}) =>
    ImportedList(name: 'Mix', origin: OnlineService.deezer, sourceUrl: url, tracks: ids.map(song).toList());

void main() {
  test('two stalled catalog searches time out and can be retried', () async {
    final catalog = _Catalog();
    final matcher = MatchService(localSearch: (_) async => [], localByUri: (_) async => null,
      playable: () => [catalog], requestTimeout: const Duration(milliseconds: 100));
    await Future.wait([for (final n in [1,2])
      expectLater(matcher.match(song(n)), throwsA(isA<OnlineException>().having((e) => e.isTransient, 'retryable', true)))]);
    catalog.gate.complete();
    for (final n in [1,2,3,4]) {
      expect((await matcher.match(song(n))).matched, isTrue);
    }
  });
  late Directory dir;
  late AppDatabase db;
  late ProviderContainer container;
  late ImportRepository repo;
  late ImportFlow flow;
  late _Hub hub;
  late ImportRunner runner;

  void open() {
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        onlineHubProvider.overrideWithValue(hub),
        importBackoffProvider.overrideWithValue(ImportBackoff(null)),
      ],
    );
    repo = container.read(importRepositoryProvider);
    flow = container.read(importFlowProvider);
    runner = container.read(importRunnerProvider.notifier);
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('prism_import2_');
    db = AppDatabase(NativeDatabase.memory());
    hub = _Hub();
    open();
  });
  tearDown(() async {
    container.dispose();
    await db.close();
    await dir.delete(recursive: true);
  });
  for(final stop in [false,true]){
    test('stalled document provider releases the transfer queue, cancelled=$stop',()async {
      final source=_StalledFile();
      addTearDown(source.finish.complete);
      final t=FileTransfer(source,readTimeout:stop?const Duration(seconds:60):const Duration(milliseconds:200));
      final dest=await dir.createTemp('work-');
      final future=t.copy(dest,(_)async=>20000000,(){});
      await source.started.future;
      if(stop){
        t.cancelled=true;
        await future.timeout(const Duration(seconds:2));
      }else{
        await expectLater(future,throwsA(isA<TimeoutException>()));
      }
      expect(t.saved,isNull);
      expect(dest.listSync(),isEmpty);
    });
  }
  Future<ImportJob> finished(int id) async {
    final end = await repo
        .watchJob(id)
        .where(
          (j) =>
              j != null &&
              !j.reading &&
              (j.state == ImportJobState.done || j.state == ImportJobState.paused || j.state == ImportJobState.review),
        )
        .first
        .timeout(const Duration(seconds: 45));
    while (runner.isRunning(id)) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(end!.message, isNull, reason: end.message);
    return end;
  }

  Future<void> seed(int n) async {
    final paths = <String>[];
    for (var i = 0; i < n; i++) {
      final file = File('${dir.path}/$i.mp3')..writeAsBytesSync([1]);
      paths.add(file.path);
    }
    await db.batch((b) {
      for (var i = 0; i < n; i++) {
        b.insert(
          db.tracks,
          TracksCompanion.insert(
            uri: paths[i],
            folder: dir.path,
            title: 'Song $i',
            artist: const Value('Band'),
            durationMs: const Value(200000),
            searchText: Value('song $i band'),
          ),
        );
      }
    });
  }

  test('a stalled page and blocked producer cleanup cannot wedge the next import', () async {
    await seed(3);
    final fast = container.read(Provider((ref) => ImportFlow(ref, pageTimeout:const Duration(milliseconds:150))));
    final unblock = Completer<void>();
    addTearDown(unblock.complete);
    Stream<ImportedList> stalled(bool first) async* {
      if(first) yield page([0,1],url:'https://www.deezer.com/playlist/123');
      await unblock.future;
      yield page([2]);
    }
    await expectLater(fast.startPages(stalled(false)).timeout(const Duration(seconds:3)),
        throwsA(isA<OnlineException>().having((e)=>e.isTransient,'retryable',true)));
    final id = await fast.startPages(stalled(true));
    final partial=await repo.watchJob(id).firstWhere((j)=>j?.reading==false).timeout(const Duration(seconds:3));
    expect(partial!.total,2);
    expect(partial.problem,isNotNull);
    expect((await finished(await fast.startPages(Stream.value(page([2]))))).matched,1);
  });

  test('first page is usable while later pages wait, interrupted re-sync is non-destructive', () async {
    await seed(3);
    const url = 'https://www.deezer.com/playlist/123';
    final more = Completer<void>();
    Stream<ImportedList> pages() async* {
      yield page([2, 0], url: url);
      await more.future;
      yield page([1, 2], url: url);
    }

    final id = await flow.startPages(pages());
    final first = await repo.watchJob(id).firstWhere((j) => j?.matched == 2);
    expect(first!.reading, true);
    expect(first.playlistId, isNotNull);
    more.complete();
    expect((await finished(id)).matched, 4);
    final items = await repo.watchItems(id).first;
    expect(items.map((i) => i.position), [0, 1, 2, 3]);
    expect(items.map((i) => i.track?.title), ['Song 2', 'Song 0', 'Song 1', 'Song 2']);
    await repo.rejectMatch(items.last.id);
    Stream<ImportedList> broken() async* {
      yield page([2], url: url);
      throw OnlineException(OnlineErrorKind.server);
    }

    await expectLater(flow.startPages(broken()), throwsA(isA<OnlineException>()));
    expect((await repo.watchItems(id).first).length, 4);
    await flow.start(
      [
        page([2, 2, 0], url: url),
      ],
      confirm: (delta) async {
        expect(delta.removed, 1);
        expect(delta.added, 0);
        return false;
      },
    );
    expect((await repo.watchItems(id).first).length, 4);
    await flow.start([
      page([2, 2, 0], url: url),
    ], confirm: (_) async => true);
    await finished(id);
    final after = await repo.watchItems(id).first;
    expect(after.map((i) => i.id), [items[0].id, items[3].id, items[1].id]);
    expect(after[1].decided, true);
    await expectLater(repo.resync(id, page([])), throwsStateError);
  });

  test('pause holds incoming pages until explicit resume', () async {
    final second = Completer<void>();
    final reachedThird = Completer<void>();
    Stream<ImportedList> pages() async* {
      yield page([1]);
      await second.future;
      yield page([2]);
      reachedThird.complete();
      yield page([3]);
    }

    final id = await flow.startPages(pages());
    await flow.pause(id);
    second.complete();
    final paused = (await repo.watchJob(id).first)!;
    expect(paused.held, true);
    expect(paused.total, 1);
    expect(reachedThird.isCompleted, false);
    await flow.resume(paused);
    expect((await finished(id)).total, 3);
    expect(reachedThird.isCompleted, true);
  });

  test('priority, local lane during blocked network, dedup and cache', () async {
    await seed(1);
    final catalog = _Catalog();
    hub.playable.add(catalog);
    final id = (await flow.start([
      page([1, 2, 3, 4, 0, 5]),
    ])).single;
    await catalog.first.future.timeout(const Duration(seconds: 3));
    final items = await repo.watchItems(id).first;
    expect(items[4].track?.title, 'Song 0');
    final tap = runner.playNext(items.last);
    final again = runner.playNext(items.last);
    catalog.gate.complete();
    expect((await tap)?.title, 'Song 5');
    expect((await again)?.title, 'Song 5');
    expect((await finished(id)).matched, 6);
    expect(catalog.queries[2], 'Band Song 5');
    expect(catalog.queries.length, 5);
    final next = (await flow.start([
      page([5, 1, 2]),
    ])).single;
    expect((await finished(next)).matched, 3);
    expect(catalog.queries.length, 5);
    await repo.rejectMatch((await repo.watchItems(next).first).first.id);
    final repeated = (await flow.start([
      page([5]),
    ])).single;
    await finished(repeated);
    expect((await repo.watchItems(repeated).first).single.decided, true);
  });

  test('a later local page bypasses both stalled workers and a partial tail is reported', () async {
    await seed(1);
    final catalog = _Catalog();
    hub.playable.add(catalog);
    Stream<ImportedList> pages() async* {
      yield page([2, 3]);
      await catalog.first.future;
      yield page([0]);
      throw OnlineException(OnlineErrorKind.server);
    }

    final id = await flow.startPages(pages());
    final partial = await repo
        .watchJob(id)
        .firstWhere((j) => j?.problem != null && j?.matched == 1)
        .timeout(const Duration(seconds: 3));
    expect(partial!.total, 3);
    catalog.gate.complete();
    expect((await finished(id)).matched, 3);
    expect((await repo.watchItems(id).first).last.track?.sourceId, 'local');
  });

  test('local cache is revalidated and recording variants do not share decisions', () async {
    await seed(1);
    final first = (await flow.start([
      page([0]),
    ])).single;
    await finished(first);
    final item = (await repo.watchItems(first).first).single;
    expect((await repo.cached([item], {})).length, 1);
    final id = await repo.createJob(
      ImportedList(
        name: 'other',
        origin: OnlineService.deezer,
        tracks: [song(0).copyWith(title: 'Song 0 (Live)')],
      ),
    );
    expect(await repo.cached(await repo.pendingItems(id), {}), isEmpty);
    await File(item.track!.uri).delete();
    expect(await repo.cached([item], {}), isEmpty);
  });

  test('local relink matches Russian title case after the file arrives',()async{
    final job=(await flow.start([ImportedList(name:'Mix',origin:OnlineService.file,
      tracks:[song(0).copyWith(title:'НОЧНОЙ ЭФИР')])])).single;
    await finished(job);
    final file=await File('${dir.path}/Ночной эфир.mp3').writeAsBytes([1]);
    await db.into(db.tracks).insert(TracksCompanion.insert(uri:file.path,folder:dir.path,
      title:'Ночной эфир',artist:const Value('Band'),durationMs:const Value(200000)));
    expect(await repo.linkLocalFiles(job),1);
    expect((await repo.watchItems(job).first).single.track?.uri,file.path);
  });

  test('local relink replaces streamed matches, keeps manual decisions and never calls catalog',()async{
    final catalog=_Catalog()..gate.complete();
    hub.playable.add(catalog);
    final id=(await flow.start([page([0,1,2])])).single;
    await finished(id);
    final before=await repo.watchItems(id).first;
    expect(before.first.track?.sourceId,'soundcloud');
    await repo.rejectMatch(before.last.id);
    final calls=catalog.queries.length;
    await seed(3);
    expect(await repo.linkLocalFiles(id),2);
    expect(await repo.linkLocalFiles(id),0);
    expect(catalog.queries.length,calls);
    final after=await repo.watchItems(id).first;
    expect(after.first.track?.sourceId,'local');
    expect(after.last.decided,isTrue);
    expect(after.last.track,isNull);
    expect((await db.select(db.playlistEntries).get()).length,2);
  });

  test('API imports stay local and expiry retains library entries', () async {
    await seed(1);
    final catalog = _Catalog()..gate.complete();
    hub.playable.add(catalog);
    final id = (await flow.start([
      const ImportedList(
        name: 'API playlist',
        origin: OnlineService.spotify,
        sourceUrl: 'https://open.spotify.com/playlist/a',
        tracks: [
          ExternalTrack(service: OnlineService.spotify, title: 'Song 0', artists: ['Band'], libraryOnly: true),
          ExternalTrack(service: OnlineService.spotify, title: 'Secret artist', artists: ['Hidden'], libraryOnly: true),
        ],
      ),
    ])).single;
    final job = await finished(id);
    expect(catalog.queries, isEmpty);
    expect(job.matched, 1);
    await repo.expireMetadata(disconnect: OnlineService.spotify);
    final rows = await repo.watchItems(id).first;
    expect(rows.last.wanted.title, isNot('Secret artist'));
    expect(rows.first.track?.title, 'Song 0');
    expect((await db.select(db.playlistEntries).get()).single.trackId, rows.first.track!.id);
    expect((await repo.watchJob(id).first)?.sourceUrl, isNull);
  });

  test('mock account connects with S256 in a browser callback and disconnects', () async {
    final portProbe = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final port = portProbe.port;
    await portProbe.close();
    final tokens = MemoryTokenStore();
    final callback = Completer<void>();
    String? challenge;
    final client = OnlineHttp(
      client: MockClient((request) async {
        if (request.method == 'POST') {
          expect(Pkce.challenge(request.bodyFields['code_verifier']!), challenge);
          expect(request.bodyFields.containsKey('client_secret'), false);
          return http.Response('{"access_token":"mock","expires_in":3600}', 200);
        }
        return http.Response('{"display_name":"Example","images":[{"url":"https://example.org/avatar.png"}]}', 200);
      }),
    );
    final spotify = SpotifyModule(
      clientId: 'test',
      port: port,
      store: tokens,
      http: client,
      launch: (uri) async {
        final q = uri.queryParameters;
        expect(q['code_challenge_method'], 'S256');
        challenge = q['code_challenge'];
        final url = Uri.parse(q['redirect_uri']!).replace(queryParameters: {'code': 'mock', 'state': q['state']});
        unawaited(
          http.get(url).then((response) {
            expect(response.statusCode, 200);
            callback.complete();
          }),
        );
        return true;
      },
    );
    final account = await spotify.connect();
    expect(account.name, 'Example');
    expect(account.avatar, endsWith('.png'));
    await callback.future;
    await spotify.disconnect();
    expect(await spotify.account(), isNull);
    expect(tokens.values, isEmpty);
    client.close();
  });

  test('schema 9 and paused state survive reopening, explicit resume completes', () async {
    container.dispose();
    await db.close();
    final file = File('${dir.path}/db.sqlite');
    db = AppDatabase(NativeDatabase(file));
    final id = await ImportRepository(db).createJob(page([1, 2]));
    await db.customStatement('DROP TABLE import_cache');
    await db.customStatement('DROP TABLE import_progress');
    await db.customStatement('PRAGMA user_version=9');
    await db.close();
    db = AppDatabase(NativeDatabase(file));
    open();
    await runner.pause(id);
    container.dispose();
    await db.close();
    db = AppDatabase(NativeDatabase(file));
    open();
    await flow.resumeAll();
    expect((await repo.pendingItems(id)).length, 2);
    await runner.run(id, force: true);
    expect(await repo.pendingItems(id), isEmpty);
    final second = await repo.createJob(page([1]));
    container.dispose();
    open();
    await flow.resumeAll();
    expect((await finished(second)).pending, 0);
  });

  test('HTTP coalesces identical GETs and enforces a service-wide long Retry-After', () async {
    var calls = 0;
    final client = OnlineHttp(
      client: MockClient((r) async {
        calls++;
        return http.Response('', 429, headers: {'retry-after': '90'});
      }),
    );
    Future<void> request(String path) => client.getJson(Uri.https('example.org', path), service: OnlineService.spotify);
    await Future.wait([for (var i = 0; i < 5; i++) expectLater(request('a'), throwsA(isA<OnlineException>()))]);
    await expectLater(request('b'), throwsA(isA<OnlineException>()));
    expect(calls, 1);
    client.close();
  });

  test('disconnect while refreshing never resurrects credentials', () async {
    final tokens = MemoryTokenStore();
    await tokens.write(
      'prism.oauth.spotify',
      jsonEncode(OAuthToken(accessToken: 'old', refreshToken: 'r', expiresAt: DateTime(2000)).toJson()),
    );
    final gate = Completer<void>();
    final sent = Completer<void>();
    final client = OnlineHttp(
      client: MockClient((r) async {
        sent.complete();
        await gate.future;
        return http.Response('{"access_token":"x"}', 200);
      }),
    );
    final oauth = OAuthClient(
      service: OnlineService.spotify,
      authorizeUrl: Uri.https('example.org', 'login'),
      tokenUrl: Uri.https('example.org', 'token'),
      clientId: 'demo',
      scopes: const [],
      port: 1234,
      store: tokens,
      http: client,
      launch: (_) async => false,
    );
    final result = oauth.accessToken();
    await sent.future;
    await oauth.logout();
    gate.complete();
    await expectLater(result, throwsA(isA<OnlineException>()));
    expect(tokens.values, isEmpty);
    client.close();
  });

  test('YouTube hydrates one page at a time and rejects a missing tail', () async {
    var calls = 0;
    final backend = DataApiBackend((endpoint, args) async {
      calls++;
      if (endpoint == 'videos') {
        return {
          'items': [
            {
              'id': 'one',
              'snippet': {'title': 'Song'},
            },
          ],
        };
      }
      if (args['pageToken'] != null) return {'items': []};
      return {
        'items': [
          {
            'contentDetails': {'videoId': 'one'},
          },
        ],
        'nextPageToken': 'two',
        'pageInfo': {'totalResults': 2},
      };
    });
    final it = StreamIterator(backend.videoPages('list'));
    expect(await it.moveNext(), true);
    expect(it.current.single.title, 'Song');
    expect(calls, 2);
    await expectLater(it.moveNext(), throwsA(isA<OnlineException>()));
  });

  test('copies are streamed, cancellable, space checked and never overwrite', () async {
    final input = File('${dir.path}/song.mp3')..writeAsBytesSync(List.filled(800000, 1));
    final out = Directory('${dir.path}/out');
    final task = FileTransfer(SelectedAudio(input));
    await expectLater(task.copy(out, (_) async => 1, () {}), throwsA(isA<FileSystemException>()));
    task.cancelled = true;
    await task.copy(out, availableSpace, () {});
    expect(out.listSync(), isEmpty);
    task.cancelled = false;
    await task.copy(out, availableSpace, () {});
    final other = FileTransfer(SelectedAudio(input));
    await other.copy(out, availableSpace, () {});
    expect(task.saved!.path, isNot(other.saved!.path));
    expect(task.saved!.lengthSync(), input.lengthSync());
    expect(out.listSync(recursive: true).where((e) => e.path.endsWith('.part')), isEmpty);
  }, skip: !Platform.isWindows);

  for (final size in [100, 500, 1000, 5000]) {
    test('mock Deezer $size local songs, bounded observers', () async {
      await seed(size);
      var requests = 0;
      final client = OnlineHttp(
        client: MockClient((request) async {
          requests++;
          await Future<void>.delayed(const Duration(milliseconds: 5));
          if (!request.url.path.endsWith('/tracks')) return http.Response('{"title":"Test","nb_tracks":$size}', 200);
          final start = int.parse(request.url.queryParameters['index']!);
          return http.Response(
            jsonEncode({
              'total': size,
              if (start + 100 < size) 'next': 'page',
              'data': [
                for (var i = start; i < start + 100; i++)
                  {
                    'title': 'Song $i',
                    'id': i,
                    'artist': {'name': 'Band'},
                    'duration': 200,
                  },
              ],
            }),
            200,
          );
        }),
      );
      hub.reader = DeezerModule(client);
      final stopwatch = Stopwatch()..start();
      final rss = ProcessInfo.currentRss;
      var peak = rss, previous = 0, gap = 0;
      final timer = Timer.periodic(const Duration(milliseconds: 16), (_) {
        final now = stopwatch.elapsedMilliseconds;
        gap = max(gap, now - previous);
        previous = now;
        peak = max(peak, ProcessInfo.currentRss);
      });
      addTearDown(timer.cancel);
      final jobs = repo.watchJobs().listen((list) => expect(list.length, lessThanOrEqualTo(40)));
      final review = repo.watchReview().listen((list) => expect(list.length, lessThanOrEqualTo(60)));
      final id = await flow.startLink(parseMusicLink('https://www.deezer.com/playlist/5')!);
      final visible = Completer<int>(), local = Completer<int>();
      final items = repo.watchItems(id, limit: 60).listen((list) {
        expect(list.length, lessThanOrEqualTo(60));
        if (list.isNotEmpty && !visible.isCompleted) visible.complete(stopwatch.elapsedMilliseconds);
        if (!local.isCompleted && list.any((i) => i.track != null)) local.complete(stopwatch.elapsedMilliseconds);
      });
      final job = await finished(id);
      timer.cancel();
      final ms = stopwatch.elapsedMilliseconds;
      expect(job.total, size);
      expect(job.matched, size);
      expect(requests, 1 + size ~/ 100);
      expect((await repo.watchItems(id, offset: size - 1).first).single.position, size - 1);
      expect((await db.customSelect('SELECT COUNT(*) AS n FROM playlist_entries').getSingle()).read<int>('n'), size);
      await Future.wait([jobs.cancel(), review.cancel(), items.cancel()]);
      client.close();
      // ignore: avoid_print
      print(
        'IMPORT size=$size first=${await visible.future} local=${await local.future} total=$ms http=$requests RSS=${rss >> 20}->${peak >> 20} MiB gap16=$gap ms',
      );
    }, timeout: const Timeout(Duration(minutes: 2)));
  }
}
