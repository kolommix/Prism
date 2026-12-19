import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:prism/features/online/application/file_transfers.dart';
import 'package:prism/features/online/application/import_file_check.dart';
import 'package:prism/features/online/data/oauth.dart';
import 'package:prism/features/online/data/online_config.dart';
import 'package:prism/features/online/data/yandex_disk.dart';

void main() {
  late MemoryTokenStore store;
  late YandexDisk disk;
  late Directory dir;
  late List<http.Request> requests;
  final bytes = List.filled(32000, 9);
  var host = 'downloader.disk.yandex.ru';
  var digest = sha256.convert(bytes).toString();
  var expired = false;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('disk_audio_');
    store = MemoryTokenStore();
    requests = [];
    host = 'downloader.disk.yandex.ru';
    digest = sha256.convert(bytes).toString();
    expired = false;
    disk = YandexDisk(
      OnlineConfig.fromJson({
        'yandexDisk': {'clientId': 'test', 'clientSecret': 'fixture'},
      }),
      store,
      client: () => MockClient((request) async {
        requests.add(request);
        http.Response json(Object v, [int code = 200]) => http.Response.bytes(utf8.encode(jsonEncode(v)), code);
        switch (request.url.path) {
          case '/v1/disk/public/resources':
            final file = {
              'type': 'file',
              'name': 'Трек.mp3',
              'size': bytes.length,
              'path': '/Трек.mp3',
              'sha256': digest,
            };
            return json(
              request.url.queryParameters['public_key']!.contains('/i/')
                  ? file
                  : {
                      'type': 'dir',
                      '_embedded': {
                        'items': [
                          file,
                          {'type': 'dir', 'path': '/more', 'name': 'more'},
                        ],
                      },
                    },
            );
          case '/v1/disk/public/resources/download':
            return json({'href': 'https://$host/get'});
          case '/device/code':
            return json({'device_code': 'challenge', 'user_code': 'abcd', 'interval': 5, 'expires_in': 600});
          case '/token':
            return json({'access_token': 'fixture-token'});
          case '/v1/disk/resources/files':
            if (expired) return json({}, 401);
            return json({
              'items': [
                for (final n in ['Ночь.mp3', 'other.exe', '../bad.mp3', 'C:bad.mp3'])
                  {'name': n, 'path': 'disk:/Music/$n', 'size': bytes.length, 'sha256': digest},
              ],
            });
          case '/v1/disk/resources/download':
            return json({'href': 'https://$host/get?signature=private'});
          case '/get':
            return http.Response.bytes(bytes, 200);
          default:
            throw StateError('unexpected request');
        }
      }),
    );
  });
  tearDown(() async {
    await dir.delete(recursive: true);
  });
  Future<DiskAudio> login() async {
    final challenge = await disk.start();
    expect(challenge.code, 'abcd');
    expect(await disk.poll(challenge, active: () => true), isTrue);
    final page = await disk.list(0);
    expect(page.next, isNull);
    return page.files.single;
  }

  test('read-only sign in, selected audio survives disconnect, no token at file host', () async {
    final file = await login();
    final task = FileTransfer(file);
    await task.copy(dir, (_) async => 10000000, () {}, check: const ImportFileCheck());
    expect(requests.first.bodyFields['scope'], 'cloud_api:disk.read');
    expect(requests[2].headers['Authorization'], 'OAuth fixture-token');
    expect(requests.last.headers.containsKey('Authorization'), isFalse);
    await disk.disconnect();
    expect(await disk.connected(), isFalse);
    expect(await task.saved!.readAsBytes(), bytes);
    expect(task.saved!.path, endsWith('Ночь.mp3'));
  });
  test('one-time configuration imports only Yandex Disk client keys', () async {
    final device = disk.withClientFile(
      utf8.encode(
        jsonEncode({
          'yandexDisk': {'clientId': 'local-id', 'clientSecret': 'local-app-key'},
          'spotify': {'clientId': 'unrelated'},
        }),
      ),
    );
    expect(device.config.spotifyClientId, isEmpty);
    final challenge = await device.start();
    expect(requests.single.bodyFields['client_id'], 'local-id');
    expect(await device.poll(challenge, active: () => true), isTrue);
    expect(await disk.connected(), isTrue);
    expect(store.values.values, orderedEquals(['fixture-token']));
    expect(() => disk.withClientFile(utf8.encode('{}')), throwsFormatException);
    expect(() => disk.withClientFile(List.filled(70000, 0)), throwsFormatException);
  });
  test('cancelled login never stores a credential', () async {
    expect(await disk.poll(await disk.start(), active: () => false), isFalse);
    expect(store.values, isEmpty);
  });
  test('reject off-domain download before network and mask signed URLs', () async {
    host = 'yandex.ru.example.org';
    final file = await login();
    await expectLater(
      file.open().drain<void>(),
      throwsA(isA<FormatException>().having((e) => e.message, 'safe', isNot(contains('private')))),
    );
    expect(requests.last.url.host, 'cloud-api.yandex.net');
  });
  test('wrong digest cleans up partial audio, retry requests a fresh link', () async {
    digest = 'bad';
    final task = FileTransfer(await login());
    for (var n = 0; n < 2; n++) {
      await expectLater(
        task.copy(dir, (_) async => 10000000, () {}, check: const ImportFileCheck()),
        throwsFormatException,
      );
      expect(dir.listSync(), isEmpty);
    }
    expect(requests.where((r) => r.url.path.endsWith('/download')), hasLength(2));
  });
  test('expired login is cleared', () async {
    await login();
    expired = true;
    await expectLater(disk.list(0), throwsFormatException);
    expect(store.values, isEmpty);
  });
  test('public file and folder links need no token, folder selection keeps the path', () async {
    for (final key in ['https://disk.yandex.ru/i/example', 'https://yadi.sk/d/example']) {
      final page = await disk.list(0, publicKey: key);
      expect(page.files.single.name, 'Трек.mp3');
      await page.files.single.open().drain<void>();
      final req = requests[requests.length - 2];
      expect(req.url.queryParameters['public_key'], key);
      expect(req.url.queryParameters['path'], key.contains('/d/') ? '/Трек.mp3' : null);
      expect(requests.any((r) => r.headers.containsKey('Authorization')), isFalse);
    }
    for (final bad in [
      'https://disk.yandex.ru.example.org/d/key',
      'http://disk.yandex.ru/i/key',
      'https://user@disk.yandex.ru/i/key',
      'https://disk.yandex.ru/client/disk',
    ]) {
      expect(YandexDisk.publicLink(bad), isFalse);
    }
  });
  test('previous account selection cannot download under a different login', () async {
    final old = await login();
    store.values[store.values.keys.single] = 'new-session';
    await expectLater(old.open().drain<void>(), throwsFormatException);
    expect(requests.any((r) => r.url.path.endsWith('/download')), isFalse);
  });
}
