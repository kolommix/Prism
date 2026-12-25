import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:prism/core/db/app_database.dart';
import 'package:prism/features/library/data/library_repository.dart';
import 'package:prism/features/online/application/import_file_check.dart';
import 'package:prism/features/tools/data/sync_tracks.dart';

void main() {
  late Directory dir;
  late SyncTracks pc, phone;
  final files = <String, File>{};
  Future<String> offer(File source) async {
    final hash = (await sha256.bind(source.openRead()).first).toString();
    files[hash] = source;
    return hash;
  }

  Future<File> read(String hash) async => files[hash]!;
  Future<File> unexpected(String hash) async => fail('Unexpected read: $hash');
  Future<File> audio(String name, int sample) => File(p.join(dir.path, name)).writeAsBytes(List.filled(20000, sample));
  Future<int> add(SyncTracks target, File file, {String title = 'Звёзды'}) => target.db
      .into(target.db.tracks)
      .insert(
        TracksCompanion.insert(uri: file.path, folder: file.parent.path, title: title, artist: const Value('Вечер')),
      );

  setUp(() async {
    // Two independent executors simulate the PC and the phone.
    final oldWarning = driftRuntimeOptions.dontWarnAboutMultipleDatabases;
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    addTearDown(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = oldWarning);
    files.clear();
    dir = await Directory.systemTemp.createTemp('prism_private_path_');
    SyncTracks side(String name) => SyncTracks(
      AppDatabase(NativeDatabase.memory()),
      Directory(p.join(dir.path, name)),
      check: const ImportFileCheck(),
    );
    pc = side('pc');
    phone = side('phone');
  });
  tearDown(() async {
    await pc.db.close();
    await phone.db.close();
    await dir.delete(recursive: true);
  });

  test('files, portable refs, artwork, loudness, auto-tag undo and library order round-trip', () async {
    final song = await audio('private [0123456789A].opus', 7);
    final art = await File(p.join(dir.path, 'private.png')).writeAsBytes([137, 80, 78, 71]);
    final original = await File(p.join(dir.path, 'old.jpg')).writeAsBytes([255, 216, 255]);
    final id = await pc.db
        .into(pc.db.tracks)
        .insert(
          TracksCompanion.insert(
            uri: song.path,
            folder: dir.path,
            title: 'Ёлка',
            album: const Value('Ночь'),
            artist: const Value('День'),
            albumArtist: const Value('Мир'),
            genre: const Value('Jazz'),
            year: const Value(2010),
            discNumber: const Value(2),
            trackNumber: const Value(11),
            rgTrackGain: const Value(-3.2),
            rgTrackPeak: const Value(0.55),
            rgAlbumGain: const Value(-1.5),
            rgAlbumPeak: const Value(0.8),
            loudnessLufs: const Value(-14),
            truePeakDb: const Value(-1.25),
            artworkPath: Value(art.path),
            durationMs: const Value(150000),
            infoCheckedMs: const Value(34567),
            addedAt: Value(DateTime(2018)),
            infoOriginal: Value(jsonEncode({'title': 'До', 'artworkPath': original.path})),
          ),
        );
    await add(phone, await audio('other.mp3', 1));
    final target = await phone.capture(offer);
    final frame = await pc.capture(offer);
    final key = frame.keys[id]!;
    final wire = jsonEncode(frame.records);
    expect(wire, isNot(contains('private')));
    expect(
      SyncTracks.hashes(frame.records[key]!).toSet(),
      files.keys.where((v) => files[v]!.path != p.join(dir.path, 'other.mp3')).toSet(),
    );
    final ids = await phone.apply({...target.records, ...frame.records}, target.keys, read);
    expect(ids[key], isNot(id));
    final library = LibraryRepository(phone.db);
    final imported = (await library.trackById(ids[key]!))!;
    expect(imported.uri, endsWith('[0123456789A].opus'));
    expect(imported.uri, isNot(song.path));
    expect(await File(imported.uri).readAsBytes(), await song.readAsBytes());
    expect(await File(imported.artworkPath!).readAsBytes(), await art.readAsBytes());
    expect((await library.search('елка мир')).single.id, ids[key]);
    final repeat = await phone.capture(offer);
    expect(repeat.records[key], frame.records[key]);
    await phone.apply(repeat.records, repeat.keys, unexpected, changed: {});
    await library.undoAutoTags();
    final undone = (await library.trackById(ids[key]!))!;
    expect(undone.title, 'До');
    expect(undone.artworkPath, isNot(original.path));
    expect(await File(undone.artworkPath!).readAsBytes(), await original.readAsBytes());
  });

  test('content identity survives renamed files and equal titles with different audio', () async {
    final a = await add(pc, await audio('one.mp3', 4));
    final b = await add(pc, await audio('two.mp3', 5));
    final copy = await add(pc, await audio('same.mp3', 4), title: 'Duplicate');
    final renamed = await audio('renamed.mp3', 4);
    final local = await add(phone, renamed, title: 'New tags');
    final frame = await pc.capture(offer);
    final before = await phone.capture(offer);
    expect(frame.keys[a], before.keys[local]);
    expect(frame.keys.values.toSet(), hasLength(3));
    expect(files, hasLength(2));
    final ids = await phone.apply(frame.records, before.keys, read);
    expect(ids[frame.keys[a]], local);
    expect(ids[frame.keys[b]], isNot(local));
    expect(ids[frame.keys[copy]], isNot(local));
    final next = await phone.capture(offer, previousKeys: {for (final e in ids.entries) e.value: e.key});
    expect(next.records, frame.records);
    final again = await phone.apply(frame.records, next.keys, unexpected);
    expect(again, ids);
    expect((await LibraryRepository(phone.db).trackById(local))!.uri, renamed.path);
  });

  test('a temporarily disconnected disk and changes to bytes do not discard per-track data', () async {
    final song = await audio('disk.mp3', 8);
    final id = await add(pc, song);
    final first = await pc.capture(offer);
    final initial = await phone.apply(first.records, {}, read);
    final key = first.keys[id]!;
    final phoneId = initial[key]!;
    final repo = LibraryRepository(phone.db);
    final old = (await repo.trackById(phoneId))!;
    await repo.toggleFavorite(phoneId);
    await song.rename('${song.path}.gone');
    final disconnected = await pc.capture(offer, previousKeys: first.keys);
    expect(disconnected.keys[id], key);
    expect(disconnected.records[key]!['audio'], isNull);
    final local = await phone.capture(offer);
    await phone.apply(disconnected.records, local.keys, unexpected);
    expect((await repo.watchTracks().first).single.uri, old.uri);
    await audio('disk.mp3', 2);
    final changed = await pc.capture(offer, previousKeys: first.keys);
    await phone.apply(changed.records, local.keys, read);
    final current = (await repo.watchFavoriteTracks().first).single;
    expect(current.id, old.id);
    expect(await File(current.uri).readAsBytes(), await song.readAsBytes());
    expect(await File(old.uri).exists(), isTrue);
  });

  test('only public recording IDs and canonical artwork URLs cross devices', () async {
    final examples = {
      'youtube': 'https://www.youtube.com/watch?v=0123456789A&token=secret',
      'soundcloud': 'https://soundcloud.com/user/song?key=secret#sc=1234',
      'audius': 'https://audius.co/artist/song#abc2',
      'unknown': 'https://private.example/secret',
    };
    for (final e in examples.entries) {
      await pc.db
          .into(pc.db.tracks)
          .insert(
            TracksCompanion.insert(
              uri: e.value,
              folder: '',
              title: 'song',
              sourceId: Value(e.key),
              artworkPath: const Value('https://i.ytimg.com/vi/0123456789A/hq.jpg?token=secret'),
            ),
          );
    }
    final frame = await pc.capture(offer);
    expect(frame.records.length, 3);
    expect(jsonEncode(frame.records), isNot(contains('secret')));
    final ids = await phone.apply(frame.records, {}, unexpected);
    expect(ids, hasLength(3));
    expect((await phone.capture(offer)).records, frame.records);
    final first = frame.records.values.first;
    final ref = first['ref'] as Map<String, dynamic>;
    first['ref'] = {...ref, 'uri': 'https://127.0.0.1/watch?v=0123456789A'};
    await expectLater(phone.apply(frame.records, {}, unexpected), throwsFormatException);
  });

  test('empty covers, tiny audio and unreadable files keep their rows without blocking other tracks', () async {
    final tiny = await File(p.join(dir.path, 'tiny.mp3')).writeAsBytes([1, 2]);
    final empty = await File(p.join(dir.path, 'zero.wav')).create();
    final cover = await File(p.join(dir.path, 'empty.jpg')).create();
    final stale = await audio('unreadable.mp3', 7);
    final track = await audio('healthy.mp3', 3);
    await add(pc, tiny);
    await add(pc, empty);
    await add(pc, stale);
    final id = await add(pc, track);
    await pc.db.update(pc.db.tracks).write(TracksCompanion(artworkPath: Value(cover.path)));
    final frame = await pc.capture((file) async {
      if (file.path == stale.path) throw FileSystemException('unavailable', file.path);
      return offer(file);
    });
    expect(frame.records, hasLength(4));
    expect(files.values.single.path, track.path);
    final ids = await phone.apply(frame.records, {}, read);
    expect(ids, hasLength(4));
    final visible = await LibraryRepository(phone.db).watchTracks().first;
    expect(visible.single.id, ids[frame.keys[id]]);
    expect(visible.single.artworkPath, isNull);
    final restored = await pc.capture(offer, previousKeys: frame.keys);
    final local = await phone.capture(offer, previousKeys: {for (final e in ids.entries) e.value: e.key});
    expect(await phone.apply(restored.records, local.keys, read), ids);
    expect(await LibraryRepository(phone.db).watchTracks().first, hasLength(2));
  });

  test('explicit deletion excludes the local file, restoration reuses the same bytes', () async {
    final id = await add(pc, await audio('song.mp3', 7));
    final frame = await pc.capture(offer);
    final key = frame.keys[id]!;
    final ids = await phone.apply(frame.records, {}, read);
    final local = await phone.capture(offer);
    final repo = LibraryRepository(phone.db);
    final path = (await repo.trackById(ids[key]!))!.uri;
    await phone.apply({}, local.keys, unexpected);
    expect(await repo.trackById(ids[key]!), isNotNull);
    final source = LibraryRepository(pc.db);
    final undo = await source.removeFromLibrary([(await source.trackById(id))!]);
    files.clear();
    final removed = await pc.capture(offer, previousUris: pc.addresses);
    expect(files, isEmpty);
    expect(removed.records.values.single['track'], key);
    await phone.apply(removed.records, local.keys, unexpected, deleted: {key});
    expect(await repo.trackById(ids[key]!), isNull);
    expect((await repo.scanExclusions()).single.uri, path);
    expect(await File(path).exists(), isTrue);
    final next = await phone.capture(offer, previousUris: phone.addresses);
    expect(next.records, removed.records);
    await undo();
    final restored = await pc.capture(offer);
    await phone.apply(restored.records, next.keys, unexpected, deleted: {removed.records.keys.single});
    expect((await repo.watchTracks().first).single.uri, path);
    expect(await repo.scanExclusions(), isEmpty);
  });

  test('bad hashes, malformed suffixes and invalid songs cannot enter the library', () async {
    await add(pc, await audio('song.mp3', 9));
    final frame = await pc.capture(offer);
    final different = await audio('different.mp3', 3);
    await expectLater(phone.apply(frame.records, {}, (_) async => different), throwsFormatException);
    final value = frame.records.values.single;
    value['ext'] = '../../bad.mp3';
    await expectLater(phone.apply(frame.records, {}, unexpected), throwsFormatException);
    value['ext'] = '.mp3';
    value['upload'] = '../../bad';
    await expectLater(phone.apply(frame.records, {}, unexpected), throwsFormatException);
    value.remove('upload');
    final tiny = await File(p.join(dir.path, 'tiny.mp3')).writeAsBytes([1, 2, 3]);
    value['audio'] = await offer(tiny);
    await expectLater(phone.apply(frame.records, {}, read), throwsFormatException);
    expect(await phone.db.select(phone.db.tracks).get(), isEmpty);
    expect(Directory(p.join(phone.support.path, 'my_music')).listSync(), isEmpty);
  });

  test('tracks and related data are atomic and retry reuses verified files after rollback', () async {
    await add(pc, await audio('example.mp3', 8));
    final frame = await pc.capture(offer);
    final db = phone.db;
    final phases = <String>[];
    await expectLater(
      phone.apply(
        frame.records,
        {},
        read,
        beforeWrite: () async {
          expect(await db.select(db.tracks).get(), isEmpty);
          phases.add('before');
        },
        commit: (ids) async {
          expect((await db.select(db.tracks).getSingle()).id, ids.values.single);
          expect(phone.addresses.values.single, ids.keys.single);
          await db.into(db.favorites).insert(FavoritesCompanion.insert(trackId: Value(ids.values.single)));
          phases.add('commit');
          throw const FormatException();
        },
      ),
      throwsFormatException,
    );
    expect(phases, ['before', 'commit']);
    expect(await db.select(db.tracks).get(), isEmpty);
    expect(await db.select(db.favorites).get(), isEmpty);
    final retry = await phone.capture(offer);
    final ids = await phone.apply(frame.records, retry.keys, unexpected);
    expect(ids.values.single, (await db.select(db.tracks).getSingle()).id);
    final local = await phone.capture(offer);
    await expectLater(
      phone.apply(
        local.records,
        local.keys,
        unexpected,
        changed: {},
        beforeWrite: () async => phases.add('unchanged'),
        commit: (mapped) async {
          expect(mapped, ids);
          await db.into(db.favorites).insert(FavoritesCompanion.insert(trackId: Value(ids.values.single)));
          throw const FormatException();
        },
      ),
      throwsFormatException,
    );
    expect(phases.last, 'unchanged');
    expect(await db.select(db.favorites).get(), isEmpty);
  });
}
