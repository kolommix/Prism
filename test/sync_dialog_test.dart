import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:prism/core/theme/theme_builder.dart';
import 'package:prism/core/theme/theme_config.dart';
import 'package:prism/features/online/data/oauth.dart';
import 'package:prism/features/online/data/online_config.dart';
import 'package:prism/features/online/data/yandex_disk.dart';
import 'package:prism/features/online/presentation/disk_dialog.dart';
import 'package:prism/features/tools/presentation/sync_dialog.dart';
import 'package:prism/l10n/l10n.dart';

void main() {
  Future<void> start(WidgetTester t, Widget dialog, String lang, Brightness brightness, Size size) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    addTearDown(() => setAppLocale(const Locale('en')));
    setAppLocale(Locale(lang));
    await t.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildPrismTheme(
            const ThemeConfig(brightness: ThemeBrightnessMode.system, monochrome: false),
            platformBrightness: brightness,
            reduceMotion: true,
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(1.2)),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDialog<Object>(context: context, builder: (_) => dialog),
                child: const Text('Show'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Show'));
    await t.pumpAndSettle();
  }

  Future<void> press(WidgetTester t, Finder finder) async {
    await t.pumpAndSettle();
    await Scrollable.ensureVisible(t.element(finder), alignment: 0.5);
    await t.pumpAndSettle();
    await t.tap(finder);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  }

  for (final lang in ['ru', 'en']) {
    for (final size in [const Size(320, 640), const Size(720, 360), const Size(1200, 820)]) {
      final light = size.height > 500 ? Brightness.light : Brightness.dark;
      testWidgets('sync Wi-Fi and file choices, $lang $size', (t) async {
        await start(t, const SyncDialog(), lang, light, size);
        expect(t.takeException(), isNull);
        expect(find.text(l10n.syncWifi), findsOneWidget);
        await press(t, find.text(l10n.syncAudio));
        expect(find.text(l10n.syncWifiAudio), findsOneWidget);
        await press(t, find.text(l10n.syncReceive));
        expect(find.byType(TextField), findsOneWidget);
        await t.enterText(find.byType(TextField), 'localhost');
        expect(t.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
        await press(t, find.text(l10n.cancel));
        await press(t, find.text(l10n.syncFiles));
        expect(find.text(l10n.syncOpen), findsOneWidget);
        expect(find.text(l10n.syncLocalOnly), findsOneWidget);
        await press(t, find.text(l10n.close));
      });
      testWidgets('Disk picker supports long file names, $lang $size', (t) async {
        final disk = YandexDisk(
          const OnlineConfig(),
          MemoryTokenStore(),
          client: () => MockClient(
            (_) async => http.Response.bytes(
              utf8.encode(
                jsonEncode({
                  'type': 'dir',
                  '_embedded': {
                    'items': [
                      for (var i = 1; i <= 10; i++)
                        {
                          'name': 'Имя группы — Song $i из альбома с очень длинным названием.mp3',
                          'path': '/Music/$i.mp3',
                          'size': 20000,
                        },
                    ],
                  },
                }),
              ),
              200,
            ),
          ),
        );
        await start(
          t,
          DiskDialog(disk: disk, publicKey: 'https://disk.yandex.ru/d/test', launch: (_) async => true),
          lang,
          light,
          size,
        );
        expect(t.takeException(), isNull);
        await t.enterText(find.byType(TextField), '9.mp3');
        await t.pumpAndSettle();
        await press(t, find.byType(Checkbox).first);
        expect(t.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNotNull);
        await press(t, find.byType(FilledButton));
      });
    }
  }
}
