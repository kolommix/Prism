import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:prism/features/tools/data/device_lan.dart';
import 'package:prism/features/tools/data/library_sync.dart' show SyncNoSpace;

void main() {
  late Directory root;
  late DeviceHost host;
  late DeviceClient client;
  late DeviceEndpoint pc, phone;
  late File music, artwork;
  late String songKey, coverKey;
  late Map<String, int> pcNeeds, phoneNeeds;
  late List<String> commits;
  late int available;
  Future<void> Function()? beforeHostCommit;

  Future<DeviceClient> inspect({String? fingerprint}) async {
    final link = await DeviceClient.inspect('127.0.0.1', port: host.port, loopback: true, fingerprint: fingerprint);
    addTearDown(link.close);
    return link;
  }

  Future<void> start({int port = 0, String? identity, String? secret}) async {
    host = await DeviceHost.start(InternetAddress.loopbackIPv4, pc, port: port, identity: identity, secret: secret);
    addTearDown(host.close);
    client = await inspect();
    expect(client.fingerprint, host.fingerprint);
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('prism_devices_');
    addTearDown(() => root.delete(recursive: true));
    music = await File(p.join(root.path, 'Музыка.bin')).writeAsBytes(List.generate(800000, (i) => i % 251));
    artwork = await File(p.join(root.path, 'Картинка.bin')).writeAsBytes(List.filled(50000, 7));
    songKey = sha256.convert(await music.readAsBytes()).toString();
    coverKey = sha256.convert(await artwork.readAsBytes()).toString();
    pcNeeds = {coverKey: 50000};
    phoneNeeds = {songKey: 800000};
    available = 1000000000;
    commits = [];
    beforeHostCommit = null;
    DeviceEndpoint endpoint(String name, String other, Map<String, File> files, Map<String, int> needed) {
      var generation = 0;
      return DeviceEndpoint(
        temp: Directory(p.join(root.path, name)),
        freeSpace: (_) async => available,
        offer: () async => DeviceOffer(utf8.encode('$name-${++generation}'), files),
        plan: (remote) async {
          expect(utf8.decode(remote), '$other-$generation');
          return DevicePlan(needed, (received) async {
            expect(received.keys, needed.keys);
            for (final entry in received.entries) {
              expect((await sha256.bind(entry.value.openRead()).first).toString(), entry.key);
              expect(p.isWithin(root.path, entry.value.path), isTrue);
            }
            if (name == 'pc') await beforeHostCommit?.call();
            commits.add(name);
          });
        },
      );
    }

    pc = endpoint('pc', 'phone', {songKey: music}, pcNeeds);
    phone = endpoint('phone', 'pc', {coverKey: artwork}, phoneNeeds);
  });

  test('private IPv4 and explicitly enabled loopback only', () async {
    for (final ip in ['127.0.0.1', 'www.invalid', '8.8.8.8', '172.32.0.1', '::1', 'https://192.168.0.1/']) {
      await expectLater(DeviceClient.inspect(ip), throwsFormatException);
    }
    await expectLater(DeviceHost.start(InternetAddress.anyIPv4, pc), throwsFormatException);
  });

  test('single PIN, bidirectional bytes, successful empty second round and staging cleanup', () async {
    await start();
    final wrong = host.pin == '00000000' ? '11111111' : '00000000';
    await expectLater(client.sync(phone), throwsFormatException);
    await expectLater(client.pair(wrong), throwsFormatException);
    expect(host.paired, isFalse);
    await client.pair(host.pin);
    expect(host.secret, client.secret);
    expect(client.secret, isNotNull);
    final stranger = await inspect();
    await expectLater(stranger.pair(host.pin), throwsFormatException);
    await expectLater(stranger.resume(base64Url.encode(Uint8List(32))), throwsFormatException);
    await client.sync(phone);
    expect(commits, ['phone', 'pc']);
    expect(host.rounds, 1);
    expect(host.error, isNull);
    expect(pc.temp.listSync(), isEmpty);
    expect(phone.temp.listSync(), isEmpty);
    pcNeeds.clear();
    phoneNeeds.clear();
    await music.delete();
    await artwork.delete();
    await client.sync(phone);
    expect(commits, ['phone', 'pc', 'phone', 'pc']);
    expect(host.rounds, 2);
  });

  test('restarting both ends restores one pairing with certificate pinning', () async {
    await start();
    await client.pair(host.pin);
    final secret = client.secret!, digest = client.digest;
    final identity = host.identity;
    await client.close();
    await host.close();
    await start(identity: identity, secret: secret);
    expect(host.paired, isTrue);
    await expectLater(client.pair(host.pin), throwsFormatException);
    client = await inspect(fingerprint: digest);
    await client.resume(secret);
    expect(client.secret, secret);
    await client.sync(phone);
    expect(commits, ['phone', 'pc']);
    await host.close();
    await start();
    await expectLater(inspect(fingerprint: digest), throwsA(isA<HandshakeException>()));
  });

  test('server replacement after inspection cannot receive the PIN', () async {
    await start();
    final oldClient = client, port = host.port;
    await host.close();
    await start(port: port);
    await expectLater(oldClient.pair(host.pin), throwsA(isA<HandshakeException>()));
    expect(host.paired, isFalse);
  });

  test('five failed PIN attempts end an invitation', () async {
    await start();
    final wrong = host.pin == '00000000' ? '11111111' : '00000000';
    for (var i = 0; i < 5; i++) {
      await expectLater(client.pair(wrong), throwsFormatException);
    }
    expect(host.closed, isTrue);
    expect(host.paired, isFalse);
  });

  test('before committing, both directions must pass hash and size checks', () async {
    await start();
    await client.pair(host.pin);
    await artwork.writeAsBytes(List.filled(50000, 8));
    await expectLater(client.sync(phone), throwsA(anything));
    expect(commits, isEmpty);
    expect(host.error, isA<FormatException>());
    expect(host.rounds, 0);
    expect(pc.temp.listSync(), isEmpty);
    expect(phone.temp.listSync(), isEmpty);
    await artwork.writeAsBytes(List.filled(50000, 7));
    await music.writeAsBytes([1, 2, 3]);
    await expectLater(client.sync(phone), throwsA(anything));
    expect(commits, isEmpty);
    expect(phone.temp.listSync(), isEmpty);
  });

  test('peer cannot request unpublished files or arbitrary paths', () async {
    await start();
    await client.pair(host.pin);
    phoneNeeds.clear();
    phoneNeeds[coverKey] = 50000;
    await expectLater(client.sync(phone), throwsA(anything));
    expect(commits, isEmpty);
    phoneNeeds.clear();
    phoneNeeds['../outside'] = 1;
    await expectLater(client.sync(phone), throwsFormatException);
    expect(commits, isEmpty);
    expect(phone.temp.listSync(), isEmpty);
  });

  test('full disk prevents transfer before staging', () async {
    await start();
    await client.pair(host.pin);
    available = 1024;
    await expectLater(client.sync(phone), throwsA(isA<SyncNoSpace>()));
    expect(phone.temp.listSync(), isEmpty);
    expect(commits, isEmpty);
  });

  test('host apply failure does not report a successful round, can retry', () async {
    await start();
    await client.pair(host.pin);
    beforeHostCommit = () async => throw const FormatException();
    await expectLater(client.sync(phone), throwsA(anything));
    expect(commits, ['phone']);
    expect(host.rounds, 0);
    expect(host.error, isA<FormatException>());
    beforeHostCommit = null;
    await client.sync(phone);
    expect(commits, ['phone', 'phone', 'pc']);
    expect(host.rounds, 1);
  });

  test('closing during a round cancels the exchange and blocks further sessions', () async {
    await start();
    await client.pair(host.pin);
    final started = Completer<void>();
    final ready = Completer<void>();
    final waiting = DeviceEndpoint(
      offer: () async {
        started.complete();
        await ready.future;
        return phone.offer();
      },
      plan: phone.plan,
      temp: phone.temp,
    );
    final result = expectLater(client.sync(waiting), throwsA(anything));
    await started.future;
    await expectLater(client.sync(phone), throwsFormatException);
    await client.close();
    ready.complete();
    await result;
    await expectLater(client.sync(phone), throwsFormatException);
    expect(commits, isEmpty);
  });
}
