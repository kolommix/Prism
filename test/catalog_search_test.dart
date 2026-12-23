import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:prism/features/library/domain/track.dart';
import 'package:prism/features/online/application/online_hub.dart';
import 'package:prism/features/online/data/oauth.dart';
import 'package:prism/features/online/data/online_http.dart';
import 'package:prism/features/online/domain/external_track.dart';
import 'package:prism/features/online/domain/online_error.dart';
import 'package:prism/features/online/services/audius/audius_module.dart';
import 'package:prism/features/online/services/soundcloud/soundcloud_module.dart';
import 'package:prism/features/online/services/link_only/link_modules.dart';
import 'package:prism/features/online/services/music_service_module.dart';
import 'package:prism/features/online/services/spotify/spotify_module.dart';

void main() {
  final urls = <Uri>[];
  late Object json;
  late OnlineHttp httpApi;
  setUp(() {
    urls.clear();
    httpApi = OnlineHttp(
      client: MockClient((request) async {
        urls.add(request.url);
        return http.Response.bytes(utf8.encode(jsonEncode(json)), 200);
      }),
      maxAttempts: 1,
    );
  });
  tearDown(() => httpApi.close());
  test('Audius has to be explicitly enabled, even after upgrading', () {
    expect(OnlineFlags.fromJson({'youtube': true}).audius, isFalse);
    final flags = const OnlineFlags().withService(OnlineService.audius, true);
    expect(OnlineFlags.fromJson(flags.toJson()).enabled(OnlineService.audius), isTrue);
  });

  test('Audius filters gated, malformed, hidden and duplicate uploads', () async {
    final api = AudiusModule(httpApi);
    const open = {
      'id': 'A123',
      'title': ' Апрель ',
      'permalink': '/hello/piano',
      'is_streamable': true,
      'is_stream_gated': false,
      'user': {'name': 'Ace'},
      'duration': 14.5,
      'artwork': {'480x480': 'https://127.0.0.1/content/avoid'},
    };
    json = {
      'data': [
        null,
        43,
        open,
        open,
        for (final entry in [
          {'is_stream_gated': true},
          {'is_scheduled_release': true},
          {'is_available': false},
          {'is_streamable': false},
          {'is_unlisted': true},
          {'is_delete': true},
          {'is_stream_gated': null},
          {
            'stream_conditions': {'gate': true},
          },
          {'permalink': '//evil.example'},
          {'id': 'a/../b'},
        ])
          {...open, 'id': 'B', ...entry},
      ],
    };
    expect(await api.search(' '), isEmpty);
    expect(urls, isEmpty);
    final t = (await api.search(' Лето & май ')).single;
    expect(urls.single.queryParameters['query'], 'Лето & май');
    expect(t.uri, 'https://audius.co/hello/piano#A123');
    expect(t.artist, 'Ace');
    expect(t.title, 'Апрель');
    expect(t.durationMs, 14500);
    expect(t.artworkPath, isNull);
    expect((await api.streamUri(t)).toString(), 'https://api.audius.co/v1/tracks/A123/stream');
    for (final uri in [
      'https://audius.co/o#id/other',
      'https://user@audius.co/o#id',
      'https://other.example/o#id',
      'file:///xyz',
    ]) {
      await expectLater(
        api.streamUri(Track(id: 0, sourceId: 'audius', uri: uri, title: 'A', artist: 'B')),
        throwsA(isA<OnlineException>()),
      );
    }
  });

  test('Audius imports require both a public stream and an unconditional download grant', () async {
    final api = AudiusModule(httpApi, downloadsOnly: true);
    const open = {
      'id': 'Free', 'title': 'Theme', 'permalink': '/user/theme',
      'is_streamable': true, 'is_stream_gated': false, 'is_downloadable': true,
      'is_download_gated': false, 'access': {'download': true},
    };
    json = {'data': [
      open,
      {...open, 'id': 'Gated', 'is_download_gated': true},
      {...open, 'id': 'Follow', 'download_conditions': {'follow_user_id': 3}},
      {...open, 'id': 'Paid', 'access': {'download': false}},
      {...open, 'id': 'Unknown', 'access': null},
      {...open, 'id': 'Stream', 'is_downloadable': false},
    ]};
    final t = (await api.search('Theme')).single;
    expect(t.uri, endsWith('#Free'));
    json = {'data': {...open, 'is_downloadable': false}};
    await expectLater(api.download(t, 'unused'), throwsA(isA<OnlineException>()));
    expect(urls.last.path, '/v1/tracks/Free');
  });

  test('Apple returns only real Apple song links, unique by recording', () async {
    final api = AppleMusicModule(httpApi);
    const row = {
      'trackName': 'Wave',
      'artistName': 'Alice',
      'trackId': 123,
      'kind': 'song',
      'trackTimeMillis': 9123,
      'trackViewUrl': 'https://music.apple.com/us/album/wave/123',
    };
    json = {
      'results': [
        row,
        row,
        {...row, 'trackId': 2, 'kind': 'video'},
        {...row, 'trackId': 4, 'trackViewUrl': 'https://music.apple.com.evil.example/song/4'},
      ],
    };
    final hit = (await api.catalogSearch('  A&B ')).single;
    expect(urls.single.queryParameters['term'], 'A&B');
    expect(hit.durationMs, 9123);
    expect(hit.artist, 'Alice');
    expect(api.features, isNot(contains(ModuleFeature.stream)));
  });

  test('Deezer ignores injected URL and title-less rows, errors are isolated', () async {
    final api = DeezerModule(httpApi);
    const row = {'title': 'Night', 'id': 10, 'duration': 90, 'link': 'https://invalid.example'};
    json = {
      'data': [
        row,
        row,
        {'id': 11, 'title': 42},
        {'id': 12},
      ],
    };
    final hit = (await api.catalogSearch('night')).single;
    expect(hit.url, 'https://www.deezer.com/track/10');
    expect(hit.durationMs, 90000);
    json = {
      'error': {'code': 4},
    };
    await expectLater(
      api.catalogSearch('day'),
      throwsA(isA<OnlineException>().having((e) => e.kind, 'kind', OnlineErrorKind.rateLimited)),
    );
  });

  test('only an exact, public Audius ID can resolve a shared song', () async {
    final api = AudiusModule(httpApi);
    const row = {
      'id': 'A123',
      'title': 'March',
      'permalink': '/band/song',
      'is_streamable': true,
      'is_stream_gated': false,
    };
    for (final raw in [
      'https://elsewhere.test/artist/song#A123',
      'https://audius.co/artist/song?x=1#A123',
      'https://audius.co/a/b#abc/def',
    ]) {
      expect(await api.sharedRecording(Uri.parse(raw)), isNull);
    }
    expect(urls, isEmpty);
    final page = Uri.parse('https://audius.co/artist/song#A123');
    for (final change in [
      {'id': 'Another'},
      {'is_unlisted': true},
      {'is_stream_gated': true},
    ]) {
      json = {
        'data': {...row, ...change},
      };
      expect(await api.sharedRecording(page), isNull);
    }
    json = {'data': row};
    final found = await api.sharedRecording(page);
    expect(found?.uri, 'https://audius.co/band/song#A123');
    expect(found?.title, 'March');
    expect(urls.map((u) => u.toString()), everyElement('https://api.audius.co/v1/tracks/A123'));
  });

  test('SoundCloud URNs, catalog deduplication, signed AAC and older saved links', () async {
    final tokens = MemoryTokenStore();
    await tokens.write(
      'prism.oauth.soundcloud',
      jsonEncode(OAuthToken(accessToken: 'sample', expiresAt: DateTime.now().add(const Duration(hours: 1))).toJson()),
    );
    final api = SoundcloudModule(
      clientId: 'test',
      clientSecret: 'test',
      port: 9999,
      store: tokens,
      http: httpApi,
      launch: (_) async => false,
    );
    const row = {
      'urn': 'soundcloud:tracks:4999999999',
      'title': 'Tide',
      'access': 'playable',
      'sharing': 'public',
      'permalink_url': 'https://soundcloud.com/band/tide',
    };
    json = {
      'collection': [
        row,
        row,
        {...row, 'urn': 'soundcloud:tracks:4', 'access': 'preview'},
        {...row, 'urn': 'soundcloud:playlists:42'},
        {...row, 'urn': 'soundcloud:tracks:../broken'},
        null,
      ],
    };
    final t = (await api.search('Tide')).single;
    expect(t.uri, 'https://soundcloud.com/band/tide#sc=4999999999');
    expect(SoundcloudModule.trackFrom({'id': 4999999999, 'permalink_url': row['permalink_url']}).uri, t.uri);
    expect(await api.streamHeaders(t), isEmpty);
    json = {
      'hls_aac_160_url': 'https://playback.media-streaming.soundcloud.cloud/a/playlist.m3u8?x=1',
      'http_mp3_128_url': 'https://cf-media.sndcdn.com/b/legacy.mp3',
    };
    expect((await api.streamUri(t)).path, '/a/playlist.m3u8');
    expect(urls.last.path, '/tracks/soundcloud:tracks:4999999999/streams');
    json = {
      'hls_aac_160_url': 'https://wrong.test/skip',
      'hls_aac_96_url': 'https://playback.media-streaming.soundcloud.cloud/b/playlist.m3u8',
    };
    expect((await api.streamUri(t)).path, '/b/playlist.m3u8');
    json = {'hls_aac_96_url': 'file:///not-a-stream'};
    await expectLater(api.streamUri(t), throwsA(isA<OnlineException>()));
    json = {...row, 'sharing': 'private'};
    expect(await api.sharedRecording(Uri.parse(t.uri)), isNull);
    json = row;
    expect((await api.sharedRecording(Uri.parse(t.uri)))?.uri, t.uri);
    expect(urls.last.path, '/tracks/soundcloud:tracks:4999999999');
    final before = urls.length;
    await expectLater(
      api.streamUri(t.copyWith(uri: 'https://soundcloud.com/a/b#sc=1/2')),
      throwsA(isA<OnlineException>()),
    );
    expect(urls.length, before);
    json = {
      'collection': [
        {'urn': 'soundcloud:playlists:42', 'title': 'Winter', 'track_count': 1},
      ],
    };
    final list = (await api.myPlaylists()).single;
    expect(list.id, '42');
    json = {
      'collection': [row],
      'track_count': 1,
    };
    final songs = await api.fetchList(list);
    expect(songs.tracks.single.externalId, '4999999999');
    expect(urls.last.path, '/playlists/soundcloud:playlists:42/tracks');
    expect(urls.map((u) => u.host), everyElement('api.soundcloud.com'));
  });

  test('SoundCloud shares one app grant across simultaneous searches', () async {
    var tokens = 0, searches = 0;
    final service = OnlineHttp(
      client: MockClient((request) async {
        if (request.method == 'POST') {
          tokens++;
          expect(request.url.host, 'secure.soundcloud.com');
          expect(request.headers['Authorization'], startsWith('Basic '));
          return http.Response('{"access_token":"fake","expires_in":3600}', 200);
        }
        searches++;
        expect(request.url.host, 'api.soundcloud.com');
        expect(request.headers['Authorization'], 'OAuth fake');
        return http.Response('{"collection":[]}', 200);
      }),
      maxAttempts: 1,
    );
    addTearDown(service.close);
    final api = SoundcloudModule(
      clientId: 'test',
      clientSecret: 'test',
      port: 9999,
      store: MemoryTokenStore(),
      http: service,
      launch: (_) async => false,
    );
    await Future.wait([api.search('First'), api.search('Second'), api.search('Third')]);
    expect(tokens, 1);
    expect(searches, 3);
  });

  test('Spotify search needs sign-in and keeps the library-only restriction', () async {
    final tokens = MemoryTokenStore();
    SpotifyModule api() => SpotifyModule(
      clientId: 'test',
      port: 9999,
      store: tokens,
      http: httpApi,
      launch: (_) async => throw StateError('no implicit login'),
    );
    await expectLater(
      api().catalogSearch('Night'),
      throwsA(isA<OnlineException>().having((e) => e.kind, 'kind', OnlineErrorKind.auth)),
    );
    expect(urls, isEmpty);
    await tokens.write(
      'prism.oauth.spotify',
      jsonEncode(OAuthToken(accessToken: 'sample', expiresAt: DateTime.now().add(const Duration(hours: 1))).toJson()),
    );
    json = {
      'tracks': {
        'items': [
          null,
          {
            'name': 'Night',
            'id': 'abc',
            'artists': [
              {'name': 'Band'},
            ],
          },
          {'name': 'No', 'id': 'a/b'},
        ],
      },
    };
    final item = (await api().catalogSearch('Night & day', limit: 50)).single;
    expect(urls.single.path, '/v1/search');
    expect(urls.single.queryParameters, {'q': 'Night & day', 'limit': '10', 'type': 'track'});
    expect(item.libraryOnly, isTrue);
    expect(item.url, 'https://open.spotify.com/track/abc');
  });
}
