import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism/core/db/app_database.dart';
import 'package:prism/features/library/data/library_repository.dart';
import 'package:prism/features/online/data/oauth.dart';
import 'package:prism/features/player/application/player_controller.dart';
import 'package:prism/features/tools/data/device_link.dart';
import 'package:prism/features/tools/data/pc_remote.dart';
import 'package:prism/features/tools/data/sync_engine.dart';

import 'helpers.dart';
import 'player_controller_test.dart' show FakeEngine;

class _DelayedStore extends MemoryTokenStore {
  final ready = Completer<void>();

  @override
  Future<String?> read(String key) async {
    await ready.future;
    return super.read(key);
  }
}

void main() {
  test('QR pins the certificate, opt-in survives PC restart and remote controls the live player over TLS', () async {
    final address = InternetAddress.loopbackIPv4;
    final socket = await ServerSocket.bind(address, 0);
    final port = socket.port;
    await socket.close();
    final root = await Directory.systemTemp.createTemp('prism_player_remote_');
    addTearDown(() => root.delete(recursive: true));
    final a = AppDatabase(NativeDatabase.memory()), b = AppDatabase(NativeDatabase.memory());
    addTearDown(a.close);
    addTearDown(b.close);
    final player = PlayerController(engine: FakeEngine());
    addTearDown(player.dispose);
    final library = LibraryRepository(a);
    final computer = MemoryTokenStore();
    DeviceLink host([TokenStore? storage]) => DeviceLink(
      storage ?? computer,
      () => SyncEngine(a, root, null),
      loopback: true,
      port: port,
      remote: () => PcRemote(player, library),
    );
    var pc = host();
    final mobile = MemoryTokenStore();
    final phone = DeviceLink(mobile, () => SyncEngine(b, root, null), loopback: true, port: port);
    addTearDown(() {
      phone.dispose();
      pc.dispose();
    });
    await pc.restore();
    await phone.restore();
    await pc.invite(address);
    final digest = pc.inviteDigest!;
    final pin = pc.pin!;
    expect(digest, hasLength(64));
    await phone.pairQr(address.address, '0' * 64, pin);
    expect(phone.error, isA<HandshakeException>());
    expect(pc.paired, isFalse);
    expect(phone.paired, isFalse);
    final wrong = pin == '00000000' ? '11111111' : '00000000';
    await phone.pairQr(address.address, digest, wrong);
    expect(phone.error, isNotNull);
    expect(phone.address, isEmpty);
    expect(phone.fingerprint, isNull);
    expect(pc.pin, pin);
    expect(mobile.values, isEmpty);
    expect(computer.values, isEmpty);
    await phone.pairQr(address.address, digest, pin);
    expect(phone.error, isNull);
    expect(pc.inviteDigest, isNull);
    expect(pc.canHostRemote, isTrue);
    expect(phone.canHostRemote, isFalse);
    expect(pc.remoteEnabled, isFalse);
    await phone.setRemoteEnabled(true);
    await expectLater(phone.control(), throwsA(isA<PcRemoteDenied>()));
    await pc.setRemoteEnabled(true);
    expect(pc.remoteEnabled, isTrue);
    await expectLater(pc.control(), throwsA(isA<PcRemoteDenied>()));
    final empty = await phone.control();
    expect(empty.index, -1);
    expect(empty.queue, isEmpty);
    await player.playTracks([for (var i = 1; i <= 80; i++) t(i, title: 'Песня $i')]);
    var state = await phone.control();
    expect(state.title, 'Песня 1');
    expect(state.total, 80);
    expect(state.queue, hasLength(31));
    expect(state.playing, isTrue);
    expect(state.canFavorite, isFalse);
    expect(jsonEncode(state.toJson()), isNot(contains('/music/')));
    state = await phone.control(PcAction.pause, null, state);
    expect(player.state.playing, isFalse);
    state = await phone.control(PcAction.seek, 1900, state);
    expect(player.state.position.inMilliseconds, 1900);
    state = await phone.control(PcAction.play, null, state);
    expect(state.playing, isTrue);
    final old = state;
    state = await phone.control(PcAction.next, null, state);
    expect(state.index, 1);
    await expectLater(phone.control(PcAction.seek, 9000, old), throwsA(isA<PcRemoteStale>()));
    expect(player.state.position, Duration.zero);
    state = await phone.control(PcAction.previous, null, state);
    expect(state.index, 0);
    final end = await phone.control(PcAction.status, 78);
    expect(end.queue.map((item) => item.index), [78, 79]);
    state = await phone.control(PcAction.status, 40);
    expect(state.queue.first.index, 40);
    state = await phone.control(PcAction.jump, state.queue[2].index, state);
    expect(state.title, 'Песня 43');
    state = await phone.control(PcAction.volume, .37, state);
    expect(player.volume, .37);
    state = await phone.control(PcAction.mute, null, state);
    expect(state.muted, isTrue);
    state = await phone.control(PcAction.mute, null, state);
    expect(state.volume, .37);
    state = await phone.control(PcAction.shuffle, null, state);
    expect(state.shuffled, isTrue);
    state = await phone.control(PcAction.repeat, null, state);
    expect(state.repeat, isNot('off'));
    final sync = phone.sync();
    expect((await phone.control()).title, state.title);
    await sync;
    expect(phone.error, isNull);
    await pc.pause(true);
    pc.dispose();
    final delayed = _DelayedStore()..values.addAll(computer.values);
    pc = host(delayed);
    final startup = pc.restore();
    await pc.cancelInvitation();
    expect(pc.busy, isTrue);
    delayed.ready.complete();
    await startup;
    expect(pc.remoteEnabled && pc.paused, isTrue);
    await expectLater(phone.control(), throwsA(isA<SocketException>()));
    await pc.pause(false);
    await expectLater(phone.control(PcAction.pause, null, state), throwsA(isA<PcRemoteStale>()));
    expect((await phone.control()).title, state.title);
    await phone.pause(true);
    await expectLater(phone.control(), throwsA(isA<PcRemoteDenied>()));
    await phone.pause(false);
    await pc.setRemoteEnabled(false);
    await expectLater(phone.control(), throwsA(isA<PcRemoteDenied>()));
    await pc.setRemoteEnabled(true);
    await pc.forget();
    await phone.forget();
    await pc.invite(address);
    final expired = pc.pin == '00000000' ? '11111111' : '00000000';
    for (var n = 0; n < 5; n++) {
      await phone.pairQr(address.address, pc.inviteDigest!, expired);
    }
    expect(pc.pin, isNull);
    expect(pc.inviteDigest, isNull);
    expect(pc.fingerprint, isNull);
    expect(phone.paired, isFalse);
    expect(phone.fingerprint, isNull);
    expect(mobile.values, isEmpty);
    await pc.invite(address);
    await phone.pairQr(address.address, pc.inviteDigest!, pc.pin!);
    expect(phone.paired, isTrue);
    expect(pc.remoteEnabled, isFalse);
    await expectLater(phone.control(), throwsA(isA<PcRemoteDenied>()));
  });

  test('favorite requires the same saved song and expected state, input checked before action', () async {
    final dir = await Directory.systemTemp.createTemp('prism_remote_saved_');
    addTearDown(() => dir.delete(recursive: true));
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final player = PlayerController(engine: FakeEngine());
    addTearDown(player.dispose);
    final library = LibraryRepository(db);
    final file = await File('${dir.path}/test.mp3').writeAsBytes([1, 2]);
    final id = await library.addDownloadedFile(file, title: 'A', artist: 'B', album: 'C', durationMs: 9800);
    final track = (await library.trackById(id))!;
    await player.playTracks([track]);
    final remote = PcRemote(player, library);
    final state = await remote.handle({'action': 'status'}, () => true);
    expect(state.canFavorite, isTrue);
    expect(state.favorite, isFalse);
    final favorite = {'action': 'favorite', 'revision': state.revision, 'favorite': false};
    expect((await remote.handle(favorite, () => true)).favorite, isTrue);
    expect(await library.isFavorite(id), isTrue);
    await expectLater(remote.handle(favorite, () => true), throwsA(isA<PcRemoteStale>()));
    expect(await library.isFavorite(id), isTrue);
    final remove = {...favorite, 'favorite': true};
    var enabled = true;
    final pending = remote.handle(remove, () => enabled);
    enabled = false;
    await expectLater(pending, throwsA(isA<PcRemoteDenied>()));
    expect(await library.isFavorite(id), isTrue);
    for (final (name, value) in [('jump', -1), ('volume', 1.1), ('seek', 999999), ('volume', double.nan)]) {
      await expectLater(
        remote.handle({'action': name, 'value': value, 'revision': state.revision}, () => true),
        throwsFormatException,
      );
    }
    expect(player.volume, 1);
    expect(player.state.position, Duration.zero);
    await player.playTracks([track.copyWith(uri: 'other')]);
    expect((await remote.handle({'action': 'status'}, () => true)).canFavorite, isFalse);
  });
}
