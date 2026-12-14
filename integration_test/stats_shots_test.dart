// ignore_for_file: invalid_use_of_protected_member
import 'dart:io';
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
import 'package:window_manager/window_manager.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Stats layouts with synthetic listens', (tester) async {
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
    const out = String.fromEnvironment('SHOTS', defaultValue: 'build/stats');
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
    await shot('desktop');
    await windowManager.setSize(const Size(390, 800));
    await shot('phone');
    for (final tab in [l10n.xTop, l10n.history, l10n.xLibrary]) {
      await tester.tap(find.text(tab).first);
      await shot(tab);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
