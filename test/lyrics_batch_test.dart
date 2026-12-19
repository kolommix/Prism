import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:prism/core/db/app_database.dart';
import 'package:prism/core/providers.dart';
import 'package:prism/features/library/application/library_providers.dart';
import 'package:prism/features/library/data/library_repository.dart';
import 'package:prism/features/library/data/library_scanner.dart';
import 'package:prism/features/library/domain/library_models.dart';
import 'package:prism/features/library/domain/track.dart';
import 'package:prism/features/lyrics/application/lyrics_filler.dart';
import 'package:prism/features/lyrics/application/lyrics_providers.dart';
import 'package:prism/features/lyrics/data/lyrics_repository.dart';
import 'package:prism/features/online/data/import_repository.dart';
import 'package:prism/features/online/domain/external_track.dart';
import 'package:prism/features/settings/application/settings_controller.dart';
import 'package:prism/features/settings/domain/app_settings.dart';

import 'feedback_fixture.dart';
import 'library_test.dart' show FakeTagReader;

class _Service extends LrclibClient {
  final calls = <int>[];
  final missing = <int>{};
  Completer<void>? gate;
  bool offline = false;
  @override
  Future<LrclibResult> lookup(Track t, {bool Function()? stillOnline}) async {
    calls.add(t.id);
    await gate?.future;
    if (offline) return const LrclibUnavailable('fixture');
    if (missing.contains(t.id)) return const LrclibNotFound();
    return LrclibFound(plain: 'Fixture ${t.id}');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late _Service service;
  late LyricsRepository repo;
  late LibraryRepository library;
  late ProviderContainer container;
  late LyricsFiller filler;
  LyricsFillState read() => container.read(lyricsFillerProvider);
  Future<void> waitFor(bool Function() condition) async {
    for (var i = 0; i < 200 && !condition(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(condition(), isTrue);
  }

  setUp(() async {
    final fixture = FeedbackFixture();
    addTearDown(fixture.player.dispose);
    db = AppDatabase(NativeDatabase.memory());
    service = _Service();
    repo = LyricsRepository(db, lrclib: service);
    library = LibraryRepository(db);
    await library.upsertTracks([
      for (var i = 1; i <= 5; i++)
        TracksCompanion.insert(uri: 'test://song/$i', folder: '', sourceId: const Value('test'), title: 'Title $i'),
    ]);
    container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        lyricsRepositoryProvider.overrideWithValue(repo),
        initialSettingsProvider.overrideWithValue(const AppSettings()),
        settingsStoreProvider.overrideWithValue(fixture.store),
      ],
    );
    container.listen(lyricsFillerProvider, (_, _) {}, fireImmediately: true);
    filler = container.read(lyricsFillerProvider.notifier);
  });

  tearDown(() async {
    container.dispose();
    await db.close();
  });

  test('a scan reports only inserts and never includes a rescan of the same file', () async {
    final dir = await Directory.systemTemp.createTemp('prism_added_test');
    addTearDown(() => dir.delete(recursive: true));
    final scanner = LibraryScanner(repository: library, tagReader: FakeTagReader(), artworkDir: dir);
    final file = File(p.join(dir.path, 'one.mp3'))..writeAsStringSync('demo');
    final first = await scanner.scanFiles([file.path]).last as ScanFinished;
    expect(first.newTrackIds, [(await library.trackByUri(file.path))!.id]);
    file.writeAsStringSync('updated song data');
    final rescan = await scanner.scanFiles([file.path]).last as ScanFinished;
    expect(rescan.newTrackIds, isEmpty);
    expect(rescan.updated, 1);
  });

  test('new songs wait for the user, skip saved lyrics and retry only missing songs', () async {
    await repo.lyricsFor((await library.trackById(2))!, online: true);
    service.calls.clear();
    service.missing.add(3);
    container.read(libraryAdditionsProvider.notifier).publish([1, 2, 3, 3]);
    await waitFor(() => read().offered == 2);
    expect(service.calls, isEmpty);
    await filler.findOffered(pace: Duration.zero);
    expect(service.calls, unorderedEquals([1, 3]));
    expect((read().found, read().total, read().canRetry), (1, 2, true));
    service.missing.clear();
    await filler.retry(pace: Duration.zero);
    expect(service.calls.last, 3);
    expect(service.calls.length, 3);
    expect(read().found, 1);
    expect(read().canRetry, isFalse);
    await filler.findIn([1, 2, 3], pace: Duration.zero);
    expect(service.calls.length, 3);
    expect(read().total, 0);
  });

  test('automatic additions do not backfill old tracks and stop when online lyrics is disabled', () async {
    final settings = container.read(settingsProvider.notifier);
    settings.update((s) => s.copyWith(lyricsForNewTracks: true));
    container.read(libraryAdditionsProvider.notifier).publish([4], jobId: 42);
    await waitFor(() => read().found == 1 && !read().running);
    expect(read().jobId, 42);
    expect(service.calls, [4]);
    settings.update((s) => s.copyWith(onlineLyrics: false));
    container.read(libraryAdditionsProvider.notifier).publish([5]);
    await filler.findIn([3]);
    await pumpEventQueue();
    expect(service.calls, [4]);
    expect(read().running, isFalse);
    expect(read().offered, 0);
  });

  test('a second arrival joins the single worker, cancellation prevents later requests', () async {
    container.read(settingsProvider.notifier).update((s) => s.copyWith(lyricsForNewTracks: true));
    final gate = service.gate = Completer();
    final work = filler.findIn([2, 4], pace: Duration.zero);
    await waitFor(() => service.calls.isNotEmpty);
    container.read(libraryAdditionsProvider.notifier).publish([2, 3]);
    await pumpEventQueue();
    gate.complete();
    await work;
    expect(service.calls, unorderedEquals([4, 2, 3]));
    final second = service.gate = Completer();
    final cancel = filler.findIn([1, 5], pace: Duration.zero);
    await waitFor(() => service.calls.length == 4);
    filler.cancel();
    second.complete();
    await cancel;
    expect(service.calls.length, 4);
    expect(read().running, isFalse);
  });

  test('an unavailable service stops the batch and retry recovers all missing tracks', () async {
    service.offline = true;
    await filler.findIn([1, 2, 3, 4, 5], pace: Duration.zero);
    expect(service.calls.length, 3);
    expect(read().canRetry, isTrue);
    expect(read().note, isNotNull);
    service.offline = false;
    await filler.retry(pace: Duration.zero);
    expect(read().found, 5);
    expect(read().done, 5);
  });

  test('playlist lookup includes unique accepted items across pages, ignoring suggestions', () async {
    final imports = ImportRepository(db);
    final id = await imports.createJob(
      ImportedList(
        name: 'Mix',
        origin: OnlineService.file,
        tracks: [for (var i = 0; i < 105; i++) ExternalTrack(service: OnlineService.file, title: 'Demo $i')],
      ),
      progressive: true,
      skipDuplicates: false,
    );
    final songs = await imports.watchItems(id, limit: 110).first;
    await imports.saveMatch(songs[0].id, trackId: 1, confidence: .85, source: 'local');
    await imports.saveMatch(songs[1].id, trackId: 2, confidence: .42, source: 'local');
    await imports.saveMatch(songs[100].id, trackId: 1, confidence: 1, source: 'manual');
    await imports.saveMatch(songs[104].id, trackId: 5, confidence: .2, source: 'manual');
    final eligible = await imports.acceptedTrackIds(id);
    expect(eligible, [1, 5]);
    await filler.findIn(eligible, jobId: id, pace: Duration.zero);
    expect(service.calls, unorderedEquals([1, 5]));
    expect(read().jobId, id);
  });
}
