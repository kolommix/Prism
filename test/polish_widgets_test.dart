import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism/core/db/app_database.dart';
import 'package:prism/core/providers.dart';
import 'package:prism/core/theme/theme_builder.dart';
import 'package:prism/core/theme/theme_config.dart';
import 'package:prism/features/desktop/presentation/discord_settings.dart';
import 'package:prism/features/library/domain/track.dart';
import 'package:prism/features/library/presentation/widgets/song_scroll_view.dart';
import 'package:prism/features/library/presentation/widgets/track_tile.dart';
import 'package:prism/features/player/presentation/now_playing_page.dart';
import 'package:prism/features/player/presentation/widgets/track_text.dart';
import 'package:prism/features/shell/presentation/app_shell.dart';
import 'package:prism/features/library/domain/library_models.dart';
import 'package:prism/features/playlists/application/playlist_providers.dart';
import 'package:prism/features/playlists/presentation/playlists_page.dart';
import 'package:prism/features/stats/domain/smart_playlist.dart';
import 'package:prism/features/player/application/player_controller.dart';
import 'package:prism/features/player/application/player_providers.dart';
import 'package:prism/features/settings/application/settings_controller.dart';
import 'package:prism/features/settings/domain/app_settings.dart';
import 'package:prism/features/settings/presentation/settings_page.dart';
import 'package:prism/features/stats/presentation/wrapped.dart';
import 'package:prism/features/stats/application/stats_providers.dart';
import 'package:prism/features/stats/domain/wrapped.dart' show Edition;
import 'package:prism/l10n/l10n.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'player_controller_test.dart' show MemoryStore, FakeEngine;

void main() {
  late AppDatabase db;
  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    db = AppDatabase(NativeDatabase.memory());
  });
  tearDown(() async {
    await db.close();
    setAppLocale(const Locale('en'));
  });
  Future<void> start(
    WidgetTester tester,
    Widget page, {
    double width = 746,
    double scale = 1,
    String lang = 'ru',
    List<Edition> entries = const [],
  }) async {
    tester.view.physicalSize = Size(width, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    setAppLocale(Locale(lang));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          playlistsProvider.overrideWith(
            (ref) => Stream.value([
              PlaylistSummary(id: 11, name: 'Полет', trackCount: 19, updatedAt: DateTime(2026, 1)),
              PlaylistSummary(id: 13, name: 'Café', trackCount: 3, updatedAt: DateTime(2026, 2)),
            ]),
          ),
          smartPlaylistsProvider.overrideWith((ref) => Stream.value(builtInSmartPlaylists)),
          initialSettingsProvider.overrideWithValue(const AppSettings(discordPresence: true, onlineLyrics: false)),
          editionsProvider.overrideWith((ref) async => entries),
          editionLeaderProvider.overrideWith((ref, edition) async => null),
          playerControllerProvider.overrideWithValue(PlayerController(engine: FakeEngine(), store: MemoryStore())),
          currentTrackProvider.overrideWithValue(
            const Track(
              id: 1,
              uri: 'fixture',
              title: 'Night Train',
              artist: 'North Station',
              album: 'Into the Blue',
              durationMs: 137000,
            ),
          ),
        ],
        child: MaterialApp(
          theme: buildPrismTheme(prismTheme, platformBrightness: Brightness.dark, reduceMotion: true),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: page,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> finish(WidgetTester tester) async {
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  final field = find.byKey(const ValueKey('settings-search'));

  for (final (width, scale, language) in [(320.0, 1.5, 'ru'), (360.0, 1.0, 'ru'), (390.0, 1.3, 'en')]) {
    testWidgets('phone library and navigation retain readable type at $width x $scale ($language)', (tester) async {
      final rows = [
        for (var i = 0; i < 80; i++)
          Track(id: i + 2, uri: 'fixture-$i', title: 'На другом берегу реки $i', artist: 'Огни города', durationMs: 200000),
      ];
      await start(
        tester,
        Scaffold(
          body: SongScrollView(songs: rows, sort: null, header: const SizedBox.shrink(), empty: const SizedBox.shrink()),
          bottomNavigationBar: PhoneNavigation(index: 0, onSelect: (_) {}),
        ),
        width: width,
        scale: scale,
        lang: language,
      );
      final first = find.byType(TrackTile).first;
      final context = tester.element(first);
      final text = Theme.of(context).textTheme;
      expect(text.bodySmall!.fontSize, 13);
      expect(MediaQuery.textScalerOf(context).scale(16), 16 * scale);
      expect(tester.getSize(first).height, greaterThanOrEqualTo(40 * scale + 31));
      final caption = find.descendant(of: find.byType(ExcludeSemantics), matching: find.text(l10n.xLibrary)).last;
      expect(tester.getSize(caption).width, greaterThan(width / 6));
      await tester.drag(find.byType(SongScrollView), const Offset(0, -485));
      await tester.pumpAndSettle();
      await finish(tester);
    });

    testWidgets('full phone player fits at $width x $scale ($language)', (tester) async {
      await start(tester, const NowPlayingPage(), width: width, scale: scale, lang: language);
      expect(tester.widget<TrackText>(find.byType(TrackText)).titleLines, 2);
      expect(find.byType(SegmentedButton<PlayerStage>), findsOneWidget);
      await finish(tester);
    });
  }

  testWidgets('playlist search and sort cover regular and smart names on a small screen', (tester) async {
    await start(tester, const PlaylistsPage(), width: 320, scale: 1.13);
    expect(tester.getTopLeft(find.text('Café')).dy, lessThan(tester.getTopLeft(find.text('Полет')).dy));
    await tester.tap(find.byTooltip(l10n.playlistSortMenu));
    await tester.pumpAndSettle();
    final sizeItem = find.ancestor(
      of: find.text(l10n.playlistByCount),
      matching: find.byWidgetPredicate((w) => w is CheckedPopupMenuItem),
    );
    expect(sizeItem.hitTestable(), findsOneWidget);
    await tester.tap(sizeItem);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Полет')).dy, lessThan(tester.getTopLeft(find.text('Café')).dy));
    await tester.tap(find.byTooltip(l10n.playlistFilter));
    await tester.pumpAndSettle();
    for (final (query, label) in [
      ('cafe', 'Café'),
      ('полёт', 'Полет'),
      (smartPlaylistLabel('Forgotten gems'), smartPlaylistLabel('Forgotten gems')),
      ('never there', l10n.playlistNoneFound),
    ]) {
      await tester.enterText(find.byKey(const Key('playlist-filter')), query);
      await tester.pumpAndSettle();
      expect(find.text(label), findsWidgets);
      if (label != 'Café') expect(find.text('Café'), findsNothing);
    }
    await finish(tester);
  });

  testWidgets('wide settings keeps the current category and opens indexed controls in place', (tester) async {
    await start(tester, const SettingsPage());
    await tester.tap(find.text(l10n.appearance));
    await tester.pumpAndSettle();
    expect(find.text(l10n.langTitle), findsOneWidget);
    expect(find.text(l10n.seekBarSize), findsNothing);
    await tester.enterText(field, 'waveform');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-result-seek')), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text(l10n.movesWithTheMusic), findsOneWidget);
    await tester.enterText(field, 'xxyyzz');
    await tester.pumpAndSettle();
    expect(find.text(l10n.settingsFindNone), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text(l10n.movesWithTheMusic), findsOneWidget);
    await finish(tester);
  });

  testWidgets('compact settings can find Discord in another language and switch display modes', (tester) async {
    await start(tester, const SettingsPage(), lang: 'en', width: 320, scale: 1.13);
    await tester.enterText(field, 'дискорд');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-result-discord')));
    await tester.pumpAndSettle();
    final scope = ProviderScope.containerOf(tester.element(find.byType(DiscordSettings)));
    expect(find.textContaining('Night Train'), findsOneWidget);
    await tester.tap(find.text(l10n.discordMinimalStyle));
    await tester.pumpAndSettle();
    expect(scope.read(settingsProvider).discordCardStyle, DiscordCardStyle.minimal);
    expect(find.textContaining('Night Train'), findsNothing);
    expect(find.text(l10n.findAlbumArt), findsNothing);
    await tester.tap(find.text(l10n.discordClassicStyle));
    await tester.pumpAndSettle();
    expect(find.text('Night Train'), findsOneWidget);
    final own = find.text(l10n.useMyOwnApplication);
    await tester.ensureVisible(own);
    await tester.pumpAndSettle();
    await tester.tap(own);
    await tester.pumpAndSettle();
    await tester.enterText(find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)), '123');
    await tester.tap(find.text(l10n.apply));
    await tester.pumpAndSettle();
    expect(find.text(l10n.discordIdInvalid), findsOneWidget);
    expect(scope.read(settingsProvider).discordClientId, isEmpty);
    await finish(tester);
  }, skip: !Platform.isWindows);

  testWidgets('narrow controls and sliders survive enlarged text in Russian', (tester) async {
    await start(tester, const SettingsPage(), width: 304, scale: 1.24);
    for (final section in [l10n.appearance, l10n.playback, l10n.listenTogether]) {
      final row = find.text(section);
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
      final error = tester.takeException();
      if (error != null) {
        await finish(tester);
        fail('$section: $error');
      }
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
    await finish(tester);
  });

  testWidgets('period filters change the featured edition without hiding history', (tester) async {
    final now = DateTime.now();
    Edition edition(StatsPeriod p, int offset, int plays) =>
        (period: p, start: p.startOf(now, offset), plays: plays, time: Duration(minutes: 3 * plays));
    await start(
      tester,
      const Scaffold(body: WrappedHub()),
      width: 340,
      scale: 1.2,
      entries: [
        edition(StatsPeriod.week, 0, 9),
        edition(StatsPeriod.week, -1, 48),
        edition(StatsPeriod.month, 0, 204),
        edition(StatsPeriod.month, -1, 286),
        edition(StatsPeriod.month, -2, 241),
        edition(StatsPeriod.allTime, 0, 731),
      ],
    );
    expect(find.text(l10n.wrapShow), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, l10n.allTime));
    await tester.pumpAndSettle();
    expect(find.textContaining(l10n.nPlays(731)), findsOneWidget);
    expect(find.text(l10n.wrapArchive), findsNothing);
    await tester.tap(find.widgetWithText(ChoiceChip, StatsPeriod.month.label));
    await tester.pumpAndSettle();
    expect(find.textContaining(l10n.nPlays(286)), findsOneWidget);
    expect(find.textContaining(l10n.nPlays(731)), findsNothing);
    await finish(tester);
  });

  testWidgets('empty Wrapped hub offers an explanation for a library without history', (tester) async {
    await start(tester, const Scaffold(body: WrappedHub()), width: 320);
    await tester.pumpAndSettle();
    expect(find.text(l10n.noListensYetInThisPeriod), findsOneWidget);
    await finish(tester);
  });
}
