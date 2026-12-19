import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:prism/core/db/app_database.dart';
import 'package:prism/features/tools/data/lan_sync.dart';
import 'package:prism/features/tools/data/library_sync.dart';
import 'package:prism/features/online/application/import_file_check.dart';

import 'library_test.dart' show row;

void main() {
  late Directory root;
  late LibrarySync pc, phone;
  late LanSender sender;
  late LanReceiver receiver;
  late LibrarySnapshot snapshot;
  late File music;
  Future<void> start({bool audio = true}) async {
    root = await Directory.systemTemp.createTemp('prism_private_');
    addTearDown(() => root.delete(recursive: true));
    pc = LibrarySync(AppDatabase(NativeDatabase.memory()));
    phone = LibrarySync(AppDatabase(NativeDatabase.memory()), freeSpace: (_) async => 20000000);
    addTearDown(pc.db.close);
    addTearDown(phone.db.close);
    music = await File(p.join(root.path, 'Дом.mp3')).writeAsBytes(List.filled(500000, 9));
    await pc.library.upsertTracks([row(music.path, 'Дом', artist: 'Группа')]);
    final id = (await pc.library.watchTracks().first).single.id;
    await pc.library.toggleFavorite(id);
    await pc.lists.addTracks(await pc.lists.create('Путь'), [id, id]);
    snapshot = await pc.snapshot(shareAudio: audio);
    sender = await LanSender.start(InternetAddress.loopbackIPv4, snapshot, port: 0);
    addTearDown(sender.close);
    receiver = await LanReceiver.inspect('127.0.0.1', port: sender.port, loopback: true);
    addTearDown(receiver.close);
    expect(receiver.fingerprint, sender.fingerprint);
  }

  test('private IPv4 only, no hosts, URLs, loopback or public Internet', () async {
    for (final ip in ['192.168.10.2', '10.1.1.2', '172.16.0.1', '172.31.1.2']) {
      expect(isPrivateAddress(InternetAddress(ip)), isTrue);
    }
    for (final host in [
      '127.0.0.1',
      'localhost',
      'https://192.168.1.4',
      '::1',
      '172.32.0.1',
      '8.8.8.8',
      '169.254.1.2',
    ]) {
      await expectLater(LanReceiver.inspect(host), throwsFormatException);
    }
  });

  test('real TLS, wrong PIN retry, preview, streaming and incremental second merge', () async {
    await start();
    final wrong = sender.pin == '11111111' ? '22222222' : '11111111';
    await expectLater(receiver.pair(wrong), throwsFormatException);
    expect(sender.paired, isFalse);
    final data = await receiver.pair(sender.pin);
    expect(sender.paired, isTrue);
    expect(sender.sent, 0);
    expect(utf8.decode(utf8.encode(data.encode())), isNot(contains(root.path)));
    expect((await phone.merge(data)).toCopy.single.name, 'Дом.mp3');
    final target = await root.createTemp('local');
    Future<void> index(List<String> files) => phone.library.upsertTracks([row(files.single, 'Дом', artist: 'Группа')]);
    final report = await phone.importAudio(data, target, const ImportFileCheck(), index, (_, _) {}, () => false);
    expect((report.playlists, report.songs, report.favorites), (1, 2, 1));
    expect((await phone.merge(data)).toCopy, isEmpty);
    expect(sender.sent, 1);
    expect((await phone.library.watchTracks().first).single.uri, startsWith(target.path));
    await receiver.close();
    expect(sender.closed, isTrue);
  });

  test('an invitation is single-use, metadata only never sends media', () async {
    await start(audio: false);
    expect((await receiver.pair(sender.pin)).audio, isEmpty);
    final other = await LanReceiver.inspect('127.0.0.1', port: sender.port, loopback: true);
    addTearDown(other.close);
    await expectLater(other.pair(sender.pin), throwsFormatException);
    expect(sender.sent, 0);
  });

  test('reject a changed source, partial data never reaches the library', () async {
    await start();
    final data = await receiver.pair(sender.pin);
    await music.writeAsBytes(List.filled(500000, 8));
    final dest = await root.createTemp('dest');
    await expectLater(
      phone.importAudio(data, dest, const ImportFileCheck(), (_) async => fail('bad index'), (_, _) {}, () => false),
      throwsFormatException,
    );
    expect(dest.listSync(), isEmpty);
    expect(await phone.library.watchTracks().first, isEmpty);
  });

  test('a fresh sender on the same address cannot receive an old PIN', () async {
    await start();
    final port = sender.port;
    await sender.close();
    final other = await LanSender.start(InternetAddress.loopbackIPv4, snapshot, port: port);
    addTearDown(other.close);
    expect(other.fingerprint, isNot(sender.fingerprint));
    await expectLater(receiver.pair(other.pin), throwsA(isA<HandshakeException>()));
    expect(other.paired, isFalse);
  });
}
