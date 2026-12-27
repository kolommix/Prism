import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism/core/db/app_database.dart';
import 'package:prism/features/library/application/library_providers.dart';
import 'package:prism/core/theme/theme_builder.dart';
import 'package:prism/core/theme/theme_config.dart';
import 'package:prism/features/library/presentation/removed_songs.dart';
import 'package:prism/l10n/l10n.dart';
import 'package:prism/features/library/data/library_repository.dart';
import 'package:prism/features/library/data/trash_repository.dart';
import 'package:prism/features/playlists/data/playlist_repository.dart';
import 'package:prism/features/stats/data/stats_repository.dart';
import 'package:prism/features/stats/domain/smart_playlist.dart';

import 'sync_engine_test.dart' show TestSyncPair;

class _Trash extends Fake implements TrashRepository {
  String? restored;
  @override
  Future<void> restore(String key, {int? deleted}) async {
    restored = key;
  }
}

void main() {
  late AppDatabase db;
  late LibraryRepository lib;
  late PlaylistRepository lists;
  late TrashRepository trash;
  Future<int> add(String title) =>
      db.into(db.tracks).insert(TracksCompanion.insert(uri: '/$title.mp3', folder: '/', title: title));
  Future<List<int>> order(int id) async => (await lists.watchItems(id).first).map((t) => t.track.id).toList();
  group('local Trash', () {
    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      trash = TrashRepository(db);
      lib = LibraryRepository(db);
      lists = PlaylistRepository(db);
    });
    tearDown(() => db.close());
    for (final songFirst in [true, false]) {
      for (final restoreSongFirst in [true, false]) {
        test('repeated playlist places, remove song first $songFirst, restore song first $restoreSongFirst', () async {
          final a = await add('A'), b = await add('B'), c = await add('C');
          final p = await lists.create('Playlist');
          final ids = [a, b, a, c, b, a];
          await lists.addTracks(p, ids);
          await lib.toggleFavorite(a);
          await db
              .into(db.lyricsCache)
              .insert(
                LyricsCacheCompanion.insert(
                  trackId: Value(a),
                  source: 'test',
                  plain: const Value('words'),
                  offsetMs: const Value(230),
                ),
              );
          await db.into(db.trackEdits).insert(TrackEditsCompanion.insert(trackId: Value(a), json: '{}'));
          Future<void> remove() async {
            await lib.removeFromLibrary([(await lib.trackById(a))!, (await lib.trackById(b))!]);
          }

          if (songFirst) await remove();
          await lists.delete(p);
          if (!songFirst) await remove();
          expect(await trash.watch().first, hasLength(3));
          if (!restoreSongFirst) await trash.restore('playlist/$p');
          await trash.restore('song//B.mp3');
          await trash.restore('song//A.mp3');
          if (restoreSongFirst) await trash.restore('playlist/$p');
          expect(await order(p), ids);
          expect(await trash.watch().first, isEmpty);
          expect((await db.select(db.lyricsCache).getSingle()).offsetMs, 230);
          expect((await db.select(db.trackEdits).getSingle()).trackId, a);
          expect((await db.select(db.favorites).getSingle()).trackId, a);
          expect(await db.customSelect('PRAGMA foreign_key_check').get(), isEmpty);
        });
      }
    }
    test('discard forgets history, remains excluded, and stale Undo does not resurrect it', () async {
      final a = await add('A');
      final undo = await lib.removeFromLibrary([(await lib.trackById(a))!]);
      await trash.discard((await trash.watch().first).single);
      await undo();
      expect(await trash.watch().first, isEmpty);
      expect(await lib.scanExclusions(), hasLength(1));
      expect(await lib.trackById(a), isNull);
    });
    test('legacy exclusions and empty smart lists', () async {
      await db.into(db.removedTracks).insert(RemovedTracksCompanion.insert(uri: '/old'));
      expect((await trash.watch().first).single.rescan, isTrue);
      await lib.restoreRemoved('/old');
      final stats = StatsRepository(db);
      final id = await stats.saveSmartPlaylist(const SmartPlaylist(name: 'Recent'));
      await stats.deleteSmartPlaylist(id);
      await trash.restore((await trash.watch().first).single.key);
      expect((await stats.watchSmartPlaylists().first).last.name, 'Recent');
      expect(await trash.watch().first, isEmpty);
    });
  });
  testWidgets('Trash restores an empty playlist from the compact Russian sheet', (tester) async {
    final controller = _Trash();
    setAppLocale(const Locale('ru'));
    addTearDown(() => setAppLocale(const Locale('en')));
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          trashRepositoryProvider.overrideWithValue(controller),
          trashItemsProvider.overrideWith(
            (ref) => Stream.value([TrashItem('playlist/1', TrashKind.playlist, 'Прогулка', '', DateTime(2026), false)]),
          ),
        ],
        child: MaterialApp(
          theme: buildPrismTheme(prismTheme, platformBrightness: Brightness.dark, reduceMotion: true),
          home: const Scaffold(body: Center(child: TrashButton())),
        ),
      ),
    );
    await tester.tap(find.byTooltip(l10n.removedSongs));
    await tester.pumpAndSettle();
    expect(find.text('Прогулка'), findsOneWidget);
    await tester.tap(find.byTooltip(l10n.restoreAction));
    await tester.pumpAndSettle();
    expect(controller.restored, 'playlist/1');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
  for (final first in [null, TrashKind.song, TrashKind.playlist]) {
    test('peer recovery after restart restores plays, favorites and repeats exactly once, first=$first', () async {
      final pair = TestSyncPair();
      await pair.start();
      final a = await pair.add(pair.pc, 'A', 51);
      final b = await pair.add(pair.pc, 'B', 64);
      final pc = pair.pc.db;
      final lists = PlaylistRepository(pc);
      final song = (await LibraryRepository(pc).trackById(a))!;
      final id = await lists.create('Shared');
      await lists.addTracks(id, [a, b, a]);
      await LibraryRepository(pc).toggleFavorite(a);
      await StatsRepository(pc).recordPlay(a, DateTime(2026), const Duration(seconds: 3));
      await pair.sync();
      await LibraryRepository(pc).removeFromLibrary([song]);
      await lists.delete(id);
      await pair.sync();
      await pair.restart();
      expect(await File(song.uri).exists(), isTrue);
      final other = TrashRepository(pair.phone.db);
      final items = await other.watch().first;
      expect(items, hasLength(2));
      if (first == null) {
        for (final item in items) {
          await other.restore(item.key);
        }
      } else {
        await other.restore(items.singleWhere((e) => e.kind == first).key);
        await pair.sync();
        final local = TrashRepository(pair.pc.db);
        await local.restore((await local.watch().first).single.key);
      }
      await pair.sync();
      await pair.sync();
      for (final store in [pair.phone.db, pair.pc.db]) {
        expect(await TrashRepository(store).watch().first, isEmpty);
        final playlists = PlaylistRepository(store);
        final p = (await playlists.watchPlaylists().first).single;
        expect((await playlists.watchItems(p.id).first).map((e) => e.track.title), ['A', 'B', 'A']);
        expect(await store.select(store.plays).get(), hasLength(1));
        expect(await store.select(store.favorites).get(), hasLength(1));
      }
    });
  }
}
