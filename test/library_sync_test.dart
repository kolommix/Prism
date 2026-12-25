import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:prism/core/db/app_database.dart';
import 'package:prism/features/tools/data/library_sync.dart';
import 'package:prism/features/online/application/import_file_check.dart';
import 'package:prism/features/online/application/file_transfers.dart';

import 'library_test.dart' show row;

void main() {
  late Directory dir;
  late LibrarySync pc, phone;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('prism_sync_');
    pc = LibrarySync(AppDatabase(NativeDatabase.memory()));
    phone = LibrarySync(AppDatabase(NativeDatabase.memory()), freeSpace: (_) async => 20000000);
    await pc.library.upsertTracks([
      row('C:/private/Music/a.mp3', 'Blue', artist: 'Звезда'),
      row('C:/private/b.mp3', 'Green'),
    ]);
    await phone.library.upsertTracks([
      row('/Music/other.mp3', 'Other'),
      row('/Music/blue.mp3', 'Blue', artist: 'Звезда'),
    ]);
    final blue = (await pc.library.watchTracks().first).first;
    await pc.library.toggleFavorite(blue.id);
    await pc.lists.addTracks(await pc.lists.create('Mix'), [blue.id, blue.id]);
  });
  tearDown(() async {
    await pc.db.close();
    await phone.db.close();
    await dir.delete(recursive: true);
  });
  test('two devices merge without sending paths, duplicating plays or losing local entries', () async {
    final raw = (await pc.snapshot()).encode();
    expect(raw, isNot(contains('private')));
    final data = LibrarySnapshot.decode(utf8.encode(raw));
    final other = (await phone.library.watchTracks().first).last;
    final id = await phone.lists.create('Mix');
    await phone.lists.addTracks(id, [other.id]);
    final preview = await phone.merge(data);
    expect((preview.songs, preview.missing, preview.favorites), (2, 1, 1));
    expect(await phone.library.watchFavoriteIds().first, isEmpty);
    await phone.merge(data, apply: true);
    final repeat = await phone.merge(data, apply: true);
    expect((repeat.playlists, repeat.songs, repeat.favorites), (0, 0, 0));
    expect((await phone.lists.watchItems(id).first).map((i) => i.track.title), ['Other', 'Blue', 'Blue']);
    expect((await phone.library.watchFavoriteTracks().first).single.title, 'Blue');
  });
  test('same-name conflicts never guess which playlist to write', () async {
    await phone.lists.create('Mix');
    await phone.lists.create('Mix');
    final report = await phone.merge(await pc.snapshot(), apply: true);
    expect(report.conflicts, 1);
    expect(report.songs, 0);
  });
  test('empty playlists survive a snapshot and repeat without duplicates', () async {
    await pc.lists.create('Later');
    final data = LibrarySnapshot.decode(utf8.encode((await pc.snapshot()).encode()));
    expect((await phone.merge(data, apply: true)).playlists, 2);
    expect((await phone.merge(data, apply: true)).playlists, 0);
    expect((await phone.lists.watchPlaylists().first).firstWhere((p) => p.name == 'Later').trackCount, 0);
  });
  test('new playlists are added exactly once', () async {
    final data = await pc.snapshot();
    expect((await phone.merge(data, apply: true)).songs, 2);
    expect((await phone.merge(data, apply: true)).songs, 0);
    expect((await phone.lists.watchPlaylists().first).single.trackCount, 2);
  });
  test('reject malformed indexes and paths', () async {
    final data = jsonDecode((await pc.snapshot()).encode()) as Map;
    data['favorites'] = [999];
    expect(() => LibrarySnapshot.decode(utf8.encode(jsonEncode(data))), throwsFormatException);
    for (final n in ['../bad.mp3', 'C:bad.mp3', 'sub/file.mp3', 'evil.exe']) {
      expect(() => SyncAudio(dir, 'a' * 64, n, 1), throwsFormatException);
    }
  });
  test('an uppercase Cyrillic path resolves both after copying and from a Windows playlist', () async {
    const path = r'C:\Музыка\Ёлка\Дом.mp3';
    await pc.library.upsertTracks([row(path, 'Дом')]);
    expect((await pc.library.trackByUri(path))?.title, 'Дом');
    expect((await pc.library.trackByUri(path.toLowerCase()))?.title, 'Дом');
    expect(await pc.library.trackByUri(r'C:\Музыка\Ёлка\Дым.mp3'), isNull);
  });
  test('a reused path on a different device cannot link an unrelated song', () async {
    await phone.library.upsertTracks([row('C:/private/b.mp3', 'Different')]);
    expect((await phone.merge(await pc.snapshot())).missing, 1);
  });
  test('real copy, interrupted batch and repeat after tags change stay additive', () async {
    for (final n in [1, 2, 3]) {
      final f = await File(p.join(dir.path, 'recording$n.mp3')).writeAsBytes(List.filled(20000, n));
      await pc.library.upsertTracks([row(f.path, 'Edited $n')]);
      await pc.library.toggleFavorite((await pc.library.trackByUri(f.path))!.id);
    }
    final exchange = await dir.createTemp('sync');
    final data = LibrarySnapshot.decode(utf8.encode((await pc.snapshot(withAudio: exchange)).encode()), root: exchange);
    final dest = await dir.createTemp('receive');
    final batches = <int>[];
    Future<void> index(List<String> paths) async {
      batches.add(paths.length);
      await phone.library.upsertTracks([for (final path in paths) row(path, p.basename(path))]);
    }

    var stop = false;
    await expectLater(
      phone.importAudio(data, dest, const ImportFileCheck(), index, (n, _) => stop = n == 1, () => stop),
      throwsFormatException,
    );
    expect(await phone.library.watchFavoriteIds().first, isEmpty);
    expect((await phone.merge(data)).toCopy.length, 1);
    final done = await phone.importAudio(data, dest, const ImportFileCheck(), index, (_, _) {}, () => false);
    expect(done.favorites, 4);
    expect(done.toCopy, isEmpty);
    final repeat = await LibrarySync(phone.db)
        .importAudio(data, dest, const ImportFileCheck(), index, (_, _) {}, () => false);
    expect(repeat.favorites, 0);
    expect(batches, [2, 1]);
    expect(dest.listSync(), hasLength(3));
  });
  test('portable audio copies are verified and corrupt copies never indexed', () async {
    final file = File(p.join(dir.path, 'recording.mp3'));
    await file.writeAsBytes(List.filled(20000, 7));
    await pc.library.upsertTracks([row(file.path, 'Recording')]);
    final exchange = await dir.createTemp('sync');
    final data = await pc.snapshot(withAudio: exchange);
    final copy = LibrarySnapshot.decode(utf8.encode(data.encode()), root: exchange).audio.values.single;
    final dest = await dir.createTemp('receive');
    final one = FileTransfer(copy);
    await one.copy(dest, (_) async => 20000000, () {}, check: const ImportFileCheck());
    expect(await one.saved!.readAsBytes(), await file.readAsBytes());
    await copy.file.writeAsBytes(List.filled(20000, 3));
    final bad = FileTransfer(copy);
    await expectLater(
      bad.copy(dest, (_) async => 20000000, () {}, check: const ImportFileCheck()),
      throwsFormatException,
    );
    expect(bad.saved, isNull);
    expect(dest.listSync(), hasLength(1));
  });
}
