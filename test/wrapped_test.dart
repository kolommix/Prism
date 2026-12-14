import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism/core/db/app_database.dart';
import 'package:prism/features/stats/data/stats_repository.dart';
import 'package:prism/features/stats/domain/dashboard.dart';
import 'package:prism/features/stats/domain/listening_stats.dart';
import 'package:prism/features/stats/domain/wrapped.dart';
import 'package:prism/features/stats/presentation/wrapped.dart';
import 'package:prism/l10n/l10n.dart';

import 'helpers.dart';

void main() {
  final now = DateTime(2026, 1, 13, 12);
  group('Wrapped editions', () {
    late AppDatabase db;
    late StatsRepository repo;
    setUp(() async {
      db = AppDatabase(NativeDatabase.memory());
      repo = StatsRepository(db);
      await db.customStatement(
        """WITH RECURSIVE seq(i) AS (VALUES(1) UNION ALL SELECT i+1 FROM seq WHERE i<21)
 INSERT INTO tracks(uri,folder,title,artist,album,genre,search_text,file_size) SELECT 'a'||i,'x','Track'||i,'Artist'||i,'LP'||i,'Rock','a',1000 FROM seq""",
      );
    });
    tearDown(() async => db.close());
    Future<void> play(int id, DateTime date) => repo.recordPlay(id, date, const Duration(minutes: 2));
    test('empty and sparse history omit invalid slides and periods', () async {
      expect(await repo.editions(now), isEmpty);
      await play(1, now);
      final list = await repo.editions(now);
      expect(list.length, 4);
      final r = await repo.wrapped(list.first, now);
      expect(r.preview, isTrue);
      expect(r.merits, isEmpty);
      expect(r.slides, [Spread.total, Spread.song, Spread.artists, Spread.albums, Spread.discoveries, Spread.finale]);
    });
    test('local Monday across years, gaps, fixed historical anchors and previous period', () async {
      await play(1, DateTime(2025, 12, 30, 1));
      await play(1, DateTime(2026, 1, 1, 1));
      await play(2, DateTime(2026, 1, 6, 1));
      await play(3, DateTime(2026, 1, 12, 1));
      await play(3, DateTime(2026, 1, 7, 23));
      final entries = await repo.editions(now);
      final weeks = entries.where((e) => e.period == StatsPeriod.week).toList();
      expect(weeks.map((e) => e.plays), [1, 2, 2]);
      expect(weeks.last.start, DateTime(2025, 12, 29));
      expect((await repo.wrapped(weeks.last, DateTime(2027))).stats.plays, 2);
      final week = await repo.wrapped(weeks.first, now);
      expect(week.dashboard!.previous?.$1, 1);
      expect(week.slides, contains(Spread.comparison));
      expect(week.slides, isNot(contains(Spread.evolution)));
      final months = entries.where((e) => e.period == StatsPeriod.month);
      expect(months.length, 2);
      final month = await repo.wrapped(months.first, now);
      expect(month.dashboard!.newSongs, 2);
      expect(month.slides, contains(Spread.evolution));
      expect(month.slides, isNot(contains(Spread.comparison)));
      final year = await repo.wrapped(entries.firstWhere((e) => e.period == StatsPeriod.year), now);
      expect(year.stats.plays, 4);
      expect(year.dashboard!.artists, 3);
      expect(
        year.stats.plays,
        (await repo.dashboard(StatsWindow.at((period: StatsPeriod.year, offset: 0), now), StatsPeriod.year)).base.plays,
      );
      expect(entries.last.plays, 5);
    });
    test('achievements and returns count distinct listening dates', () async {
      for (int i = 1; i <= 21; i++) {
        await play(i, DateTime(2026, 1, 1, 2));
      }
      for (int i = 2; i <= 8; i++) {
        await play(1, DateTime(2026, 1, i, 3));
        await play(2, DateTime(2026, 1, 1, 4));
      }
      await play(2, DateTime(2026, 1, 1, 5));
      final r = await repo.wrapped((await repo.editions(now)).last, now);
      expect(r.returning!.$2, 8);
      expect(r.stats.topTracks.first.item.id, 2);
      expect(r.merits, containsAll(Merit.values));
      expect(r.slides, containsAll([Spread.repeat, Spread.badges]));
    });
  });
  final stats = computeStats([PlayRecord(t(1), now, const Duration(minutes: 3))], from: DateTime(2026), to: now);
  final report = WrappedReport(StatsPeriod.year, stats);
  testWidgets('inactive, hidden, dialog and disposal stop autoplay', (tester) async {
    Widget story(bool visible) => ProviderScope(
      child: MaterialApp(
        home: TickerMode(
          enabled: visible,
          child: WrappedCards(report: report),
        ),
      ),
    );
    await tester.pumpWidget(story(true));
    await tester.pump(const Duration(seconds: 1));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump(const Duration(seconds: 9));
    expect(find.text(l10n.wrapTime), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.tap(find.byIcon(Icons.play_arrow_rounded));
    await tester.pump();
    await tester.pumpWidget(story(false));
    await tester.pump(const Duration(seconds: 9));
    await tester.pumpWidget(story(true));
    expect(find.text(l10n.wrapTime), findsOneWidget);
    await tester.tap(find.byIcon(Icons.ios_share_rounded));
    await tester.pumpAndSettle();
    expect(find.text(l10n.wrapCurrent), findsWidgets);
    await tester.tap(find.text(l10n.close));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(story(true));
    await tester.pump();
    for (final _ in report.slides) {
      await tester.pump(const Duration(seconds: 8));
      await tester.pump();
    }
    expect(find.byIcon(Icons.replay), findsOneWidget);
    await tester.tap(find.byIcon(Icons.replay));
    await tester.pump();
    expect(find.text(l10n.wrapTime), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(find.text(l10n.yourTopSong), findsOneWidget);
    await tester.drag(find.byType(WrappedCards), const Offset(350, 0));
    await tester.pump();
    expect(find.text(l10n.wrapTime), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets('phone portrait and landscape, large text, high DPI and long metadata', (tester) async {
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final long = WrappedReport(
      StatsPeriod.week,
      computeStats(
        [
          for (int i = 1; i <= 5; i++)
            PlayRecord(t(i, title: 'Длинное название ' * 20, artist: 'Длинное имя ' * 15 + '$i'), now, const Duration(minutes: 4)),
        ],
        from: DateTime(2026),
        to: now,
      ),
      preview: true,
    );
    for (final size in [const Size(320, 640), const Size(720, 320)]) {
      tester.view.physicalSize = size * 3;
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.7)),
              child: child!,
            ),
            home: WrappedCards(key: ValueKey(size), report: long, autoplay: false),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (int i = 1; i < long.slides.length; i++) {
        await tester.tap(find.byIcon(Icons.chevron_right_rounded));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      await tester.tap(find.byIcon(Icons.ios_share_rounded));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    }
  });
}
