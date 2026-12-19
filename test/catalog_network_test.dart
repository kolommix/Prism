@Tags(['network'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:prism/features/online/data/online_http.dart';
import 'package:prism/features/online/services/audius/audius_module.dart';
import 'package:prism/features/online/services/link_only/link_modules.dart';

void main() {
  late OnlineHttp api;
  setUp(() => api = OnlineHttp(maxAttempts: 1));
  tearDown(() => api.close());

  test('public Apple Music and Deezer catalog links', () async {
    for (final module in [AppleMusicModule(api), DeezerModule(api)]) {
      final songs = await module.catalogSearch('piano', limit: 4);
      expect(songs, isNotEmpty);
      expect(songs.length, lessThanOrEqualTo(4));
      for (final song in songs) {
        expect(song.service, module.service);
        expect(Uri.parse(song.url!).scheme, 'https');
        expect(song.title.trim(), isNotEmpty);
      }
    }
  }, timeout: const Timeout(Duration(seconds: 50)));

  test('Audius search yields a public, seekable audio stream', () async {
    final module = AudiusModule(api);
    final tracks = await module.search('piano');
    expect(tracks, isNotEmpty);
    final shared = await module.sharedRecording(Uri.parse(tracks.first.uri));
    expect(shared?.uri, tracks.first.uri);
    expect(shared?.title, tracks.first.title);
    final client = http.Client();
    addTearDown(client.close);
    final uri = await module.streamUri(tracks.first);
    final response = await client
        .send(http.Request('GET', uri)..headers['Range'] = 'bytes=0-4095')
        .timeout(const Duration(seconds: 20));
    expect(response.statusCode, 206);
    expect(response.headers['content-type'], startsWith('audio/'));
    expect((await response.stream.toBytes()).length, 4096);
  }, timeout: const Timeout(Duration(seconds: 55)));
}
