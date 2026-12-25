import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism/core/db/app_database.dart';
import 'package:prism/features/online/data/oauth.dart';
import 'package:prism/features/playlists/data/playlist_repository.dart';
import 'package:prism/features/tools/data/device_link.dart';
import 'package:prism/features/tools/data/sync_engine.dart';

Future<void> _idle(DeviceLink link) async {
  if (!link.busy) return;
  final done = Completer<void>();
  void check() {
    if (!link.busy && !done.isCompleted) done.complete();
  }

  link.addListener(check);
  try {
    await done.future.timeout(const Duration(seconds: 10));
  } finally {
    link.removeListener(check);
  }
}

void main() {
  test('paired controllers persist, restore, pause, reconnect and forget without losing songs', () async {
    final address = InternetAddress.loopbackIPv4;
    final socket = await ServerSocket.bind(address, 0);
    final port = socket.port;
    await socket.close();
    final root = await Directory.systemTemp.createTemp('prism_link_test_');
    addTearDown(() => root.delete(recursive: true));
    final a = AppDatabase(NativeDatabase.memory()), b = AppDatabase(NativeDatabase.memory());
    addTearDown(a.close);
    addTearDown(b.close);
    final computer = MemoryTokenStore(), mobile = MemoryTokenStore();
    DeviceLink link(TokenStore storage, AppDatabase db) =>
        DeviceLink(storage, () => SyncEngine(db, root, null), loopback: true, port: port);
    var pc = link(computer, a), phone = link(mobile, b);
    addTearDown(() {
      pc.dispose();
      phone.dispose();
    });
    await pc.restore();
    await phone.restore();
    expect(pc.listening, isFalse);
    await pc.invite(address);
    expect(pc.pin, hasLength(8));
    await pc.cancelInvitation();
    expect(pc.listening, isFalse);
    await pc.invite(address);
    await phone.inspect(address.address);
    expect(phone.fingerprint, pc.fingerprint);
    final code = pc.pin!;
    await PlaylistRepository(a).create('Плейлист');
    await phone.pair(code);
    expect(phone.error, isNull);
    expect(pc.error, isNull);
    expect(phone.last, isNotNull);
    expect((await b.select(b.playlists).getSingle()).name, 'Плейлист');
    expect(computer.values.values.single, isNot(contains('"pin"')));
    expect(mobile.values.values.single, isNot(contains('PRIVATE KEY')));
    await pc.pause(true);
    expect(pc.listening, isFalse);
    await phone.pause(true);
    await PlaylistRepository(b).create('Mobile');
    pc.dispose();
    phone.dispose();
    pc = link(computer, a);
    phone = link(mobile, b);
    await pc.restore();
    await phone.restore();
    expect(pc.paused, isTrue);
    expect(phone.paused, isTrue);
    await pc.pause(false);
    expect(pc.listening, isTrue);
    await phone.pause(false);
    expect(phone.error, isNull);
    expect(await a.select(a.playlists).get(), hasLength(2));
    await pc.pause(true);
    phone.dispose();
    phone = link(mobile, b);
    await pc.pause(false);
    await PlaylistRepository(b).create('Automatic');
    await phone.restore();
    await _idle(phone);
    expect(phone.error, isNull);
    expect(await a.select(a.playlists).get(), hasLength(3));
    await phone.changeAddress('8.8.8.8');
    expect(phone.address, address.address);
    expect(phone.error, isA<FormatException>());
    await pc.forget();
    await phone.forget();
    expect(computer.values, isEmpty);
    expect(mobile.values, isEmpty);
    expect(pc.listening, isFalse);
    expect(await b.select(b.playlists).get(), hasLength(3));
  });
}
