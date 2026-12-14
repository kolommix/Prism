import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism/core/db/app_database.dart';
import 'package:prism/core/providers.dart';
import 'package:prism/features/stats/application/stats_providers.dart';
import 'package:prism/features/stats/data/stats_repository.dart';

void main() {
  final now = DateTime(2024, 3, 3, 12);
  const key = (period: StatsPeriod.month, offset: 0);
  final window = StatsWindow.at(key, now);
  test('calendar boundaries and comparable previous intervals', () {
    expect(window.previous!.from, DateTime(2024, 2));
    expect(window.previous!.to, DateTime(2024, 2, 3, 12, 0, 1));
    expect(StatsPeriod.week.startOf(DateTime(2023, 1, 1)), DateTime(2022, 12, 26));
    expect(StatsWindow.at((period: StatsPeriod.month, offset: -1), now).range.to, DateTime(2024, 3));
    expect(StatsWindow.at((period: StatsPeriod.year, offset: 0), DateTime(2024, 2, 29, 14)).previous!.to, DateTime(2023, 2, 28, 14, 0, 1));
    expect(StatsWindow.at(key, DateTime(2024, 3, 31)).previous!.to, DateTime(2024, 3));
  });
  late AppDatabase db;
  late StatsRepository repo;
  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    repo = StatsRepository(db);
    await db.customStatement(
      """INSERT INTO tracks(uri,folder,title,artist,album,genre,search_text,file_size) VALUES
 ('a.mp3','x','A','Sun','Morning','Pop','a sun',123),('b.wav','x','B','Moon','Late','Rock','b moon',42),('c.wav','x','C','Sun','Morning','Pop','c sun',100)""",
    );
  });
  tearDown(() => db.close());
  test('empty, streaks, first artists, previous month, sorted ranks and library', () async {
    expect((await repo.dashboard(window, key.period)).base.isEmpty, isTrue);
    Future<void> play(int id, int day, int seconds) => repo.recordPlay(id, DateTime(2024, 3, day, 10), Duration(seconds: seconds));
    await play(3, -27, 100);
    await play(1, 0, 50);
    await play(1, 1, 35);
    await play(1, 2, 35);
    await play(2, 3, 120);
    final d = await repo.dashboard(window, key.period);
    expect(d.previous, (1, 100000));
    expect(d.newArtists, 1);
    expect(d.newSongs, 1);
    expect(d.streak, 3);
    expect(d.base.longestStreakDays, 3);
    expect(d.base.plays, 3);
    expect(d.base.byHour[10], 3);
    expect(d.bars.length, 3);
    expect(d.base.topTracks.first.item.id, 1);
    for (final k in RankKind.values) {
      expect((await repo.ranking(window.range, k, time: true)).first.track.id, 2);
    }
    expect((await repo.librarySummary()).bytes, 265);
    expect((await repo.history(window.range, query: 'MOON')).length, 1);
  });
  test('Wrapped and dashboard refresh after consecutive writes', () async {
    final c = ProviderContainer(overrides: [appDatabaseProvider.overrideWithValue(db)]);
    addTearDown(c.dispose);
    final provider = statsProvider(StatsPeriod.today);
    c.listen(provider, (_, _) {});
    expect((await c.read(provider.future)).plays, 0);
    for (var i = 1; i <= 2; i++) {
      await repo.recordPlay(1, DateTime.now(), const Duration(minutes: 1));
      await pumpEventQueue();
      expect((await c.read(provider.future)).plays, i);
    }
  });
  test('100k plays, index plan, bounded pages and aggregate buckets', () async {
    await db.customStatement(
      """WITH RECURSIVE seq(i) AS (VALUES(0) UNION ALL SELECT i+1 FROM seq WHERE i<99999)
 INSERT INTO plays(track_id,played_at,listened_ms) SELECT i%3+1,? - i*180,30000+i FROM seq""",
      [now.millisecondsSinceEpoch ~/ 1000],
    );
    final plan = await db
        .customSelect(
          'EXPLAIN QUERY PLAN SELECT * FROM plays WHERE played_at>=0 AND played_at<2000000000 ORDER BY played_at DESC,id DESC LIMIT 41',
        )
        .get();
    expect(plan.map((r) => r.data).join(), contains('idx_plays_time'));
    final w = StatsWindow.at((period: StatsPeriod.allTime, offset: 0), now);
    final rss = ProcessInfo.currentRss;
    final watch = Stopwatch()..start();
    final d = await repo.dashboard(w, StatsPeriod.allTime);
    final ms = watch.elapsedMilliseconds;
    expect(d.base.plays, 100000);
    expect(d.heat.length, 168);
    expect(d.bars.length, lessThan(13));
    watch.reset();
    final a = await repo.history(w.range), b = await repo.history(w.range, page: 1);
    expect(a.length, pageSize + 1);
    expect(a[pageSize].listened, b.first.listened);
    // ignore: avoid_print
    print(
      '100k dashboard ${ms}ms, two history pages ${watch.elapsedMilliseconds}ms, RSS change ${ProcessInfo.currentRss - rss} bytes, ${plan.first.data}',
    );
  });
}
