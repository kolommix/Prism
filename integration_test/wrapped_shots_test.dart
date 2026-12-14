// ignore_for_file: invalid_use_of_protected_member
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:prism/core/db/app_database.dart';
import 'package:prism/core/providers.dart';
import 'package:prism/core/theme/theme_builder.dart';
import 'package:prism/core/theme/theme_config.dart';
import 'package:prism/features/stats/presentation/stats_page.dart';
import 'package:prism/l10n/l10n.dart';
import 'package:prism/features/stats/presentation/wrapped.dart';
import 'package:prism/features/stats/data/stats_repository.dart';
import 'package:prism/features/stats/domain/dashboard.dart';
import 'package:prism/features/stats/domain/wrapped.dart' as design;
import 'package:window_manager/window_manager.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Wrapped layouts with synthetic listens', (tester) async {
    await windowManager.ensureInitialized();
    setAppLocale(const Locale('ru'));
    await initAppLocaleData();
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db.customStatement(
      """INSERT INTO tracks(uri,folder,title,artist,album,genre,search_text,file_size) VALUES
 ('a.mp3','x','Night Train','North Station','Morning','Pop','night train',2340000),('b.wav','x','Evening','Moon','Late','Rock','evening moon',42000000),('c.wav','x','Время не ждёт','Полярный круг','Север','Pop','время не ждет',10000000)""",
    );
    await db.customStatement(
      """WITH RECURSIVE seq(i) AS (VALUES(0) UNION ALL SELECT i+1 FROM seq WHERE i<3000)
 INSERT INTO plays(track_id,played_at,listened_ms) SELECT (i%5)%3+1,? - i*1741+(i%7)*11721,40000+(i*3711)%243000 FROM seq""",
      [DateTime.now().millisecondsSinceEpoch ~/ 1000],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildPrismTheme(const ThemeConfig(), platformBrightness: Brightness.dark, reduceMotion: true),
          home: const ColoredBox(color: Colors.black, child: StatsPage()),
        ),
      ),
    );
    const out = String.fromEnvironment('SHOTS', defaultValue: 'build/wrapped');
    await Directory(out).create(recursive: true);
    Future<void> shot(String name) async {
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pumpAndSettle();
      final view = tester.binding.renderViews.first;
      final img = await (view.layer! as OffsetLayer).toImage(Offset.zero & view.size);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      await File('$out/stats-$name.png').writeAsBytes(data!.buffer.asUint8List());
      img.dispose();
    }

    await windowManager.setSize(const Size(1240, 880));

    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.wrapped).first);
    await shot('hub');
    final rss = <int>[];
    for (int i = 0; i < 10; i++) {
      await tester.tap(find.text(l10n.allTime.toUpperCase()).last);
      for (int j = 0; j < 50 && find.byType(WrappedCards).evaluate().isEmpty; j++) {
        await tester.pump(const Duration(milliseconds: 80));
      }
      await tester.pump(const Duration(milliseconds: 450));
      if (find.byIcon(Icons.pause_rounded).evaluate().isNotEmpty) await tester.tap(find.byIcon(Icons.pause_rounded));
      await tester.pumpAndSettle();
      if (i == 0) {
        await shot('total');
        await tester.tap(find.byIcon(Icons.chevron_right_rounded));
        await shot('song');
        await windowManager.setSize(const Size(390, 800));
        await shot('narrow');
        await windowManager.setSize(const Size(800, 390));
        await shot('landscape');
        await windowManager.setSize(const Size(1240, 880));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      rss.add(ProcessInfo.currentRss ~/ 1048576);
    }
    debugPrint('Wrapped RSS MiB $rss');
    await windowManager.setSize(const Size(390, 800));
    await shot('hub-narrow');
    final repo = StatsRepository(db), now = DateTime.now();
    final r = await repo.wrapped((await repo.editions(now)).singleWhere((e) => e.period == StatsPeriod.allTime), now);
    for (final square in [true, false]) {
      for (final slide in r.slides) {
        final key = GlobalKey();
        await tester.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, home: Center(child: exportProof(r, slide, key, square))));
        await tester.pumpAndSettle();
        final bytes = await wrappedPng(key);
        final header = ByteData.sublistView(bytes);
        expect(header.getUint32(16), 1080);
        expect(header.getUint32(20), square ? 1080 : 1920);
        await File('$out/${slide.name}-$square.png').writeAsBytes(bytes);
      }
    }
    final cover = File('${Directory(out).parent.parent.path}/docs/prism-discord-icon.png');
    if (await cover.exists()) {
      await db.customStatement("UPDATE tracks SET artwork_path=?", [cover.path]);
      final artReport = await repo.wrapped((await repo.editions(now)).last, now);
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: WrappedCards(report: artReport, style: design.Ink.cover, autoplay: false),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.chevron_right_rounded));
      await shot('album');
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
