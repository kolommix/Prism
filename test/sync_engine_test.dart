import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:prism/core/db/app_database.dart';
import 'package:prism/core/theme/theme_config.dart';
import 'package:prism/features/editor/domain/edit_decision_list.dart';
import 'package:prism/features/library/data/library_repository.dart';
import 'package:prism/features/online/application/import_file_check.dart';
import 'package:prism/features/player/domain/reorder.dart';
import 'package:prism/features/playlists/data/playlist_repository.dart';
import 'package:prism/features/stats/domain/smart_playlist.dart';
import 'package:prism/features/tools/data/device_lan.dart';
import 'package:prism/features/tools/data/library_sync.dart' show SyncNoSpace;
import 'package:prism/features/tools/data/sync_engine.dart';

/// Real TLS sockets and two independent SQLite files. No service access,
/// OS credentials, user libraries or system settings are used.
class TestSyncPair {
  TestSyncPair({this.check = const ImportFileCheck()});
  final ImportFileCheck check;
  late Directory root;
  late SyncEngine pc, phone;
  late DeviceHost host;
  late DeviceClient client;
  int space = 1 << 40;
  final requested = <String, List<int>>{};
  Future<void> Function()? beforeHostApply;

  Future<void> start() async {
    final oldWarning = driftRuntimeOptions.dontWarnAboutMultipleDatabases;
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    addTearDown(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = oldWarning);
    root = await Directory.systemTemp.createTemp('prism_private_sync_');
    addTearDown(() => root.delete(recursive: true));
    await _open();
    addTearDown(_close);
  }

  Future<void> _open({String? identity, String? secret, String? fingerprint}) async {
    SyncEngine engine(String name) {
      final support = Directory(p.join(root.path, name))..createSync();
      final db = AppDatabase(NativeDatabase(File(p.join(support.path, 'library.sqlite'))));
      return SyncEngine(db, support, null, check: check, freeSpace: (_) async => space);
    }

    pc = engine('pc');
    phone = engine('phone');
    host = await DeviceHost.start(
      InternetAddress.loopbackIPv4,
      _endpoint(pc),
      port: 0,
      identity: identity,
      secret: secret,
    );
    client = await DeviceClient.inspect('127.0.0.1', port: host.port, loopback: true, fingerprint: fingerprint);
    expect(client.fingerprint, host.fingerprint);
    if (secret == null) {
      await client.pair(host.pin);
    } else {
      await client.resume(secret);
    }
  }

  Future<void> restart() async {
    final identity = host.identity, secret = client.secret!, fingerprint = client.digest;
    await _close();
    await _open(identity: identity, secret: secret, fingerprint: fingerprint);
  }

  Future<void> _close() async {
    await client.close();
    await host.close();
    await pc.stop();
    await phone.stop();
    await pc.db.close();
    await phone.db.close();
  }

  DeviceEndpoint _endpoint(SyncEngine engine) {
    final isHost = identical(engine, pc);
    final endpoint = engine.endpoint(host: isHost);
    return DeviceEndpoint(
      temp: endpoint.temp,
      freeSpace: endpoint.freeSpace,
      offer: () async {
        final snapshot = await endpoint.offer();
        final bytes = snapshot.manifest;
        expect(utf8.decode(bytes.first == 0x1f ? gzip.decode(bytes) : bytes), isNot(contains('prism_private_sync_')));
        return snapshot;
      },
      plan: (remote) async {
        final plan = await endpoint.plan(remote);
        requested[isHost ? 'pc' : 'phone'] = plan.needed.values.toList()..sort();
        return DevicePlan(plan.needed, (files) async {
          if (isHost) await beforeHostApply?.call();
          await plan.apply(files);
        });
      },
    );
  }

  Future<void> sync() async {
    requested.clear();
    await client.sync(_endpoint(phone));
    expect(host.error, isNull);
    for (final side in [pc, phone]) {
      final staging = Directory(p.join(side.support.path, 'sync_staging'));
      if (await staging.exists()) expect(staging.listSync(), isEmpty);
      expect(await side.db.customSelect('PRAGMA foreign_key_check').get(), isEmpty);
    }
  }

  Future<int> add(SyncEngine side, String title, int sample, {int length = 20000}) async {
    final file = await File(p.join(side.support.path, '$title.mp3')).writeAsBytes(List.filled(length, sample));
    return LibraryRepository(side.db)
        .addDownloadedFile(file, title: title, artist: 'Музыка', album: 'Ночь', durationMs: 180000);
  }
}

void main() {
  late TestSyncPair pair;
  setUp(() async {
    pair = TestSyncPair();
    await pair.start();
  });
  Future<List<String>> titles(PlaylistRepository lists, int id) async =>
      (await lists.watchItems(id).first).map((e) => e.track.title).toList();
  Future<void> listen(AppDatabase db, int track, int ms) async {
    await db
        .into(db.plays)
        .insert(PlaysCompanion.insert(trackId: track, playedAt: DateTime.utc(2025, 6), listenedMs: ms));
  }

  test(
    'two-way TLS remaps IDs, edit paths, lyrics and plays, preserving repeated and empty lists on restart',
    () async {
      final pc = pair.pc.db, phone = pair.phone.db;
      final a = await pair.add(pair.pc, 'A', 1, length: 1100000);
      final b = await pair.add(pair.pc, 'B', 2);
      final c = await pair.add(pair.phone, 'C', 3);
      expect(a, c, reason: 'Different songs have the same local ID');
      final pcLib = LibraryRepository(pc);
      await pcLib.toggleFavorite(a);
      await LibraryRepository(phone).toggleFavorite(c);
      await listen(pc, a, 101);
      await listen(pc, a, 101);
      await listen(phone, c, 202);
      await phone
          .into(phone.lyricsCache)
          .insert(
            LyricsCacheCompanion.insert(
              trackId: Value(c),
              plain: const Value('Строка'),
              synced: const Value('[00:01.00]Строка'),
              source: 'lrc-file',
              offsetMs: const Value(-320),
            ),
          );
      final merge = EditOp.merge(uri: (await pcLib.trackById(b))!.uri, durationMs: 180000);
      final edit = EditDecisionList(
        sourceUri: (await pcLib.trackById(a))!.uri,
        sourceDurationMs: 180000,
        ops: [
          EditOp.batch(ops: [merge]),
        ],
        redoOps: [merge],
        cursorMs: 463,
      );
      await pc
          .into(pc.trackEdits)
          .insert(TrackEditsCompanion.insert(trackId: Value(a), json: jsonEncode(edit), livePreset: const Value(true)));
      final pcLists = PlaylistRepository(pc);
      final mix = await pcLists.create('Mix');
      await pcLists.addTracks(mix, [b, a, a]);
      await pcLists.setSort(mix, PlaylistSort.album);
      await pcLists.create('Mix');
      await PlaylistRepository(phone).create('Empty');
      const theme = ThemeConfig(name: 'Blue', cornerRadius: 9);
      const smart = SmartPlaylist(name: 'New', rules: [SmartRule.recentlyAdded(days: 3)]);
      await phone
          .into(phone.savedThemes)
          .insert(SavedThemesCompanion.insert(name: theme.name, json: theme.toShareableJson()));
      await pc.into(pc.smartPlaylists).insert(SmartPlaylistsCompanion.insert(json: jsonEncode(smart)));

      Future<void> verify(SyncEngine side) async {
        final db = side.db;
        final library = LibraryRepository(db);
        final songs = {for (final t in await library.watchTracks().first) t.title: t};
        expect(songs.keys, unorderedEquals(['A', 'B', 'C']));
        for (final (title, first) in [('A', 1), ('B', 2), ('C', 3)]) {
          final path = songs[title]!.uri;
          expect(p.isWithin(side.support.path, path), isTrue);
          expect((await File(path).openRead(0, 1).first).single, first);
        }
        expect((await library.watchFavoriteTracks().first).map((e) => e.title), unorderedEquals(['A', 'C']));
        final plays = await db.select(db.plays).get();
        expect(
          plays.map((e) => (e.trackId, e.listenedMs)),
          unorderedEquals([(songs['A']!.id, 101), (songs['A']!.id, 101), (songs['C']!.id, 202)]),
        );
        final lyrics = await db.select(db.lyricsCache).getSingle();
        expect(
          (lyrics.trackId, lyrics.plain, lyrics.synced, lyrics.offsetMs),
          (songs['C']!.id, 'Строка', '[00:01.00]Строка', -320),
        );
        final row = await db.select(db.trackEdits).getSingle();
        expect((row.trackId, row.livePreset), (songs['A']!.id, true));
        final edl = EditDecisionList.fromJson(jsonDecode(row.json));
        expect((edl.sourceUri, edl.cursorMs), (songs['A']!.uri, 463));
        expect(((edl.ops.single as BatchOp).ops.single as MergeOp).uri, songs['B']!.uri);
        expect((edl.redoOps.single as MergeOp).uri, songs['B']!.uri);
        final lists = PlaylistRepository(db);
        final all = await lists.watchPlaylists().first;
        expect(all.map((e) => (e.name, e.trackCount)), unorderedEquals([('Mix', 3), ('Mix', 0), ('Empty', 0)]));
        final id = all.singleWhere((e) => e.trackCount > 0).id;
        expect(await titles(lists, id), ['B', 'A', 'A']);
        expect(await lists.watchSort(id).first, PlaylistSort.album);
        expect(ThemeConfig.fromShareableJson((await db.select(db.savedThemes).getSingle()).json), theme);
        expect(SmartPlaylist.fromJson(jsonDecode((await db.select(db.smartPlaylists).getSingle()).json)), smart);
      }

      await pair.sync();
      expect(pair.requested, {
        'pc': [20000],
        'phone': [20000, 1100000],
      });
      await verify(pair.pc);
      await verify(pair.phone);
      await pair.restart();
      await pair.sync();
      expect(pair.requested, {'pc': [], 'phone': []});
      await verify(pair.pc);
      await verify(pair.phone);
    },
  );

  test('large histories survive compressed manifests and stay stable on repeat', () async {
    final track = await pair.add(pair.pc, 'History', 4);
    await pair.pc.db.batch((batch) {
      for (var n = 0; n < 1200; n++) {
        batch.insert(
          pair.pc.db.plays,
          PlaysCompanion.insert(
            trackId: track,
            playedAt: DateTime.utc(2025, 1, 1).add(Duration(minutes: n)),
            listenedMs: n + 1,
          ),
        );
      }
    });
    await pair.sync();
    await pair.sync();
    expect(await pair.phone.db.select(pair.phone.db.plays).get(), hasLength(1200));
    expect(pair.requested['phone'], isEmpty);
  });

  test('unlikes, renames, reorders, clearing history and removals propagate without deleting files', () async {
    final a = await pair.add(pair.pc, 'A', 11);
    final b = await pair.add(pair.pc, 'B', 22);
    final pc = pair.pc.db, phone = pair.phone.db;
    final lists = PlaylistRepository(pc), remote = PlaylistRepository(phone);
    final id = await lists.create('Before');
    await lists.addTracks(id, [a, b, a]);
    await LibraryRepository(pc).toggleFavorite(a);
    await listen(pc, a, 8000);
    await pair.sync();
    final peerId = (await remote.watchPlaylists().first).single.id;
    final phoneLib = LibraryRepository(phone);
    await phoneLib.toggleFavorite((await phoneLib.watchFavoriteTracks().first).single.id);
    await phone.delete(phone.plays).go();
    await remote.rename(peerId, 'After');
    await remote.move(peerId, 1, 0);
    await pair.sync();
    expect(await lists.watchName(id).first, 'After');
    expect(await titles(lists, id), ['B', 'A', 'A']);
    expect(await pc.select(pc.plays).get(), isEmpty);
    expect(await pc.select(pc.favorites).get(), isEmpty);
    final local = LibraryRepository(pc);
    final song = (await local.trackById(a))!;
    final copy = (await phoneLib.watchTracks().first).firstWhere((e) => e.title == 'A');
    await local.removeFromLibrary([song]);
    await pair.sync();
    expect(await titles(remote, peerId), ['B']);
    expect(await phoneLib.trackById(copy.id), isNull);
    expect((await phoneLib.scanExclusions()).single.uri, copy.uri);
    expect(await File(copy.uri).exists(), isTrue);
    expect(await File(song.uri).exists(), isTrue);
    await remote.delete(peerId);
    await pair.sync();
    await pair.sync();
    expect(await lists.watchPlaylists().first, isEmpty);
    expect((await local.watchTracks().first).single.id, b);
    expect(await phoneLib.scanExclusions(), hasLength(1));
  });

  test('concurrent additions to a shared playlist preserve both devices and repeat counts', () async {
    final pc = PlaylistRepository(pair.pc.db), phone = PlaylistRepository(pair.phone.db);
    final common = await pair.add(pair.pc, 'Common', 7);
    final mix = await pc.create('Together');
    await pc.addTracks(mix, [common]);
    await pair.sync();
    final otherMix = (await phone.watchPlaylists().first).single.id;
    final left = await pair.add(pair.pc, 'Left', 8);
    final right = await pair.add(pair.phone, 'Right', 9);
    await pc.addTracks(mix, [left, left]);
    await phone.addTracks(otherMix, [right]);
    await pair.sync();
    final both = await titles(pc, mix);
    expect(both, unorderedEquals(['Common', 'Left', 'Left', 'Right']));
    expect(await titles(phone, otherMix), both);
    await pair.sync();
    expect(await titles(phone, otherMix), both);
    expect(await titles(pc, mix), both);
  });

  test('a disconnect after the phone commit retries with a fresh process and no duplicate plays', () async {
    final a = await pair.add(pair.pc, 'A', 6);
    await listen(pair.pc.db, a, 49000);
    final b = await pair.add(pair.phone, 'B', 5);
    await listen(pair.phone.db, b, 5000);
    pair.beforeHostApply = () async => throw const LibraryChanged();
    await expectLater(pair.sync(), throwsA(anything));
    expect(pair.host.error, isA<LibraryChanged>());
    expect(await pair.pc.db.select(pair.pc.db.tracks).get(), hasLength(1));
    expect(await pair.phone.db.select(pair.phone.db.tracks).get(), hasLength(2));
    pair.beforeHostApply = null;
    await pair.restart();
    await pair.sync();
    expect(pair.requested, {
      'pc': [20000],
      'phone': [],
    });
    await pair.sync();
    for (final db in [pair.pc.db, pair.phone.db]) {
      expect(await db.select(db.tracks).get(), hasLength(2));
      expect((await db.select(db.plays).get()).map((p) => p.listenedMs), unorderedEquals([49000, 5000]));
    }
  });

  test('a local mutation while the other device sends its version aborts the conflicting write', () async {
    final pc = PlaylistRepository(pair.pc.db);
    final phone = PlaylistRepository(pair.phone.db);
    final mix = await pc.create('Initial');
    await pair.sync();
    await phone.rename((await phone.watchPlaylists().first).single.id, 'Phone');
    pair.beforeHostApply = () async {
      await pc.rename(mix, 'Local change');
      await Future<void>.delayed(Duration.zero);
    };
    await expectLater(pair.sync(), throwsA(anything));
    expect(pair.host.error, isA<LibraryChanged>());
    expect(await pc.watchName(mix).first, 'Local change');
  });

  test('replacing audio keeps edit references valid when the receiving device gets a new path', () async {
    final first = await pair.add(pair.pc, 'First', 2);
    final second = await pair.add(pair.pc, 'Second', 3);
    final pc = pair.pc.db, phone = pair.phone.db;
    final source = LibraryRepository(pc);
    final a = (await source.trackById(first))!;
    final b = (await source.trackById(second))!;
    final edit = EditDecisionList(
      sourceUri: a.uri,
      sourceDurationMs: 180000,
      ops: [EditOp.merge(uri: b.uri, durationMs: 180000)],
    );
    await pc
        .into(pc.trackEdits)
        .insert(
          TrackEditsCompanion.insert(trackId: Value(first), json: jsonEncode(edit), livePreset: const Value(true)),
        );
    await pair.sync();
    await File(a.uri).writeAsBytes(List.filled(26000, 4));
    await File(b.uri).writeAsBytes(List.filled(28000, 5));
    await pair.sync();
    final tracks = {for (final t in await LibraryRepository(phone).watchTracks().first) t.title: t};
    final row = await phone.select(phone.trackEdits).getSingle();
    final received = EditDecisionList.fromJson(jsonDecode(row.json));
    expect(await File(received.sourceUri).length(), 26000);
    expect(received.sourceUri, tracks['First']!.uri);
    expect((received.ops.single as MergeOp).uri, tracks['Second']!.uri);
    await pair.sync();
    expect(await pc.select(pc.trackEdits).get(), hasLength(1));
    expect(await phone.select(phone.trackEdits).get(), hasLength(1));
  });

  test('insufficient space fails before exposing partial rows or files, then sync recovers', () async {
    await pair.add(pair.pc, 'Disk', 4);
    pair.space = 1;
    await expectLater(pair.sync(), throwsA(isA<SyncNoSpace>()));
    expect(await pair.phone.db.select(pair.phone.db.tracks).get(), isEmpty);
    pair.space = 1 << 40;
    await pair.restart();
    await pair.sync();
    expect(await pair.phone.db.select(pair.phone.db.tracks).get(), hasLength(1));
  });
}
