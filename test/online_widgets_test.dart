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
import 'package:prism/features/library/domain/track.dart';
import 'package:prism/features/library/application/library_providers.dart';
import 'package:prism/features/library/presentation/search_page.dart';
import 'package:prism/features/online/application/import_downloader.dart';
import 'package:prism/features/online/application/online_hub.dart';
import 'package:prism/features/online/application/online_providers.dart';
import 'package:prism/features/online/data/import_repository.dart';
import 'package:prism/features/online/data/oauth.dart';
import 'package:prism/features/online/data/online_config.dart';
import 'package:prism/features/online/data/online_http.dart';
import 'package:prism/features/online/data/remote_track_store.dart';
import 'package:prism/features/online/data/stream_cache.dart';
import 'package:prism/features/online/domain/external_track.dart';
import 'package:prism/features/online/presentation/import_job_page.dart';
import 'package:prism/features/online/presentation/import_page.dart';
import 'package:prism/features/online/presentation/import_review_page.dart';
import 'package:prism/features/online/presentation/import_saving.dart';
import 'package:prism/l10n/l10n.dart';
import 'package:prism/features/online/presentation/online_settings_page.dart';
import 'package:prism/features/player/application/player_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// The new screens render with real repositories (in-memory SQLite) and a
/// real OnlineHub (no network: nothing here triggers a request).
void main() {
  late AppDatabase db;
  late Directory dir;
  late OnlineHub hub;
  final opened = <Uri>[];

  setUp(() async {
    opened.clear();
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    db = AppDatabase(NativeDatabase.memory());
    dir = await Directory.systemTemp.createTemp('prism_online_ui_');
    hub = OnlineHub(
      configLoader: OnlineConfigLoader(dir),
      prefs: SharedPreferencesAsync(),
      tokens: MemoryTokenStore(),
      http: OnlineHttp(),
      launch: (uri) async {
        opened.add(uri);
        return true;
      },
      cache: StreamCache(Directory('${dir.path}/cache')),
    );
    await hub.init();
  });
  tearDown(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  Widget app(Widget child, {List<dynamic> extra = const []}) => ProviderScope(
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      onlineHubProvider.overrideWithValue(hub),
      currentTrackProvider.overrideWithValue(null),
      isPlayingProvider.overrideWithValue(false),
      ...extra.cast(),
    ],
    child: MaterialApp(
      theme: buildPrismTheme(const ThemeConfig(), platformBrightness: Brightness.dark, reduceMotion: true),
      home: child,
    ),
  );

  /// Lets database work started by a tap finish (real IO), then rebuilds.
  Future<void> settleDb(WidgetTester tester) async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
    await tester.pumpAndSettle();
  }

  /// Unmounts and lets drift's stream-cleanup timers run.
  Future<void> finish(WidgetTester tester) async {
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  }

  void bigScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('saving is opt-in, can be cancelled and switched off independently of playback', (tester) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(const Scaffold(body: SafeArea(child: ImportSavingSwitch()))));
    await tester.pumpAndSettle();
    expect(hub.flags.saveImports, isFalse);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.cancel));
    await tester.pumpAndSettle();
    expect(hub.flags.saveImports, isFalse);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.iUnderstandTurnOn));
    await settleDb(tester);
    expect(hub.flags.saveAudius, isTrue);
    expect(hub.flags.saveYoutube, isFalse);
    await tester.tap(find.byType(Switch));
    await settleDb(tester);
    expect(hub.flags.saveImports, isFalse);
    expect(hub.flags.audius, isTrue);
    await finish(tester);
  });

  testWidgets('narrow import hub opens all six services without a modal', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(const ImportPage()));
    await settleDb(tester);
    expect(find.text(l10n.deviceHub).hitTestable(), findsOneWidget);
    expect(find.text(l10n.importReview), findsNothing);
    final tile = find.text('Connected accounts');
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pumpAndSettle();
    for (final name in ['Spotify', 'Google / YouTube', 'SoundCloud', 'Apple Music', 'Deezer', 'Yandex Music']) {
      expect(find.text(name), findsWidgets);
    }
    expect(find.byIcon(Icons.gavel_rounded, skipOffstage: false), findsNothing);
    expect(find.byType(AlertDialog), findsNothing);
    await finish(tester);
  });

  testWidgets('online settings: statuses, flags, extractor needs a confirmation', (tester) async {
    bigScreen(tester);
    await tester.pumpWidget(app(const OnlineSettingsPage()));
    await tester.pumpAndSettle();
    // Technical configuration is now disclosed per service.
    expect(find.textContaining('spotify.clientId'), findsNothing);
    for (final service in ['Spotify', 'SoundCloud']) {
      await tester.tap(find.text(service));
      await tester.pumpAndSettle();
      expect(find.textContaining('${service.toLowerCase()}.clientId', findRichText: true), findsOneWidget);
    }
    await tester.tap(find.text('YouTube'));
    await tester.pumpAndSettle();
    expect(hub.module(OnlineService.deezer), isNotNull);
    expect(hub.module(OnlineService.appleMusic), isNull, reason: 'off by default');

    // Turning the extractor on asks first; "Cancel" keeps it off.
    await tester.tap(find.text('YouTube extractor'));
    await tester.pumpAndSettle();
    expect(find.text('Turn on the YouTube extractor?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(hub.flags.youtubeExtractor, isFalse);
    await tester.tap(find.text('YouTube extractor'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('I understand, turn on'));
    await tester.pumpAndSettle();
    expect(hub.flags.youtubeExtractor, isTrue);
    expect(hub.module(OnlineService.youtube), isNotNull);
    expect(hub.playable.map((m) => m.service), [OnlineService.youtube]);
    expect(find.text('What each service allows', skipOffstage: false), findsNothing);
    expect(find.byIcon(Icons.gavel_rounded, skipOffstage: false), findsNothing);
    expect(find.text('Personal use only'), findsNothing);
    await finish(tester);
  });

  /// What the system clipboard holds in these tests.
  void clipboard(WidgetTester tester, String? text) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.getData') return text == null ? null : {'text': text};
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
  }

  testWidgets('import box: works out the service, public links need no set-up', (tester) async {
    bigScreen(tester);
    clipboard(tester, null);
    await tester.pumpWidget(app(const ImportPage()));
    await tester.pumpAndSettle();
    final import = find.widgetWithText(FilledButton, 'Import');
    expect(tester.widget<FilledButton>(import).onPressed, isNull, reason: 'nothing pasted yet');
    expect(find.textContaining('A link adds a track list'), findsOneWidget);
    expect(find.text('Yandex Disk'), findsNothing);
    for (final name in ['Playlist', 'Screenshot', 'Audio files']) {
      expect(find.text(name), findsOneWidget);
    }

    await tester.enterText(find.byType(TextField).first, 'hello');
    await tester.pump();
    expect(find.text('Not a link Prism can read'), findsOneWidget);
    expect(tester.widget<FilledButton>(import).onPressed, isNull);

    for (final (url, label) in [
      ('https://www.deezer.com/playlist/908622995', 'Deezer playlist'),
      ('https://music.apple.com/us/album/x/1440857781', 'Apple Music album'),
      ('https://open.spotify.com/playlist/37i9', 'Spotify playlist'),
      ('https://www.youtube.com/playlist?list=PL1', 'YouTube playlist'),
      ('https://music.yandex.ru/users/me/playlists/1', 'Yandex Music playlist'),
    ]) {
      await tester.enterText(find.byType(TextField).first, 'Listen: $url');
      await tester.pump();
      expect(find.text(label), findsOneWidget, reason: url);
      expect(tester.widget<FilledButton>(import).onPressed, isNotNull, reason: url);
    }
    await finish(tester);
  });

  testWidgets('import box: a SoundCloud link without a key says what to do', (tester) async {
    bigScreen(tester);
    clipboard(tester, null);
    await tester.pumpWidget(app(const ImportPage()));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'https://soundcloud.com/a/sets/b');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Import'));
    await settleDb(tester);
    expect(find.text('Set up'), findsOneWidget);
    expect(find.textContaining('links need an approved app'), findsWidgets);
    await finish(tester);
  });

  testWidgets('clipboard: a copied playlist is offered, one song is not, no is remembered', (tester) async {
    bigScreen(tester);
    clipboard(tester, 'https://open.spotify.com/playlist/clip1?si=x');
    await tester.pumpWidget(app(const ImportPage()));
    await settleDb(tester);
    expect(find.text('Import this playlist?'), findsOneWidget);
    expect(find.text('Spotify playlist'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty, reason: 'offered, not pasted');

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Import this playlist?'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app(const ImportPage()));
    await settleDb(tester);
    expect(find.text('Import this playlist?'), findsNothing, reason: 'said no already');
    await tester.pumpWidget(const SizedBox());

    clipboard(tester, 'https://youtu.be/one-song');
    await tester.pumpWidget(app(const ImportPage()));
    await settleDb(tester);
    expect(find.text('Import this playlist?'), findsNothing);
    await finish(tester);
  });

  testWidgets('import lists active jobs separately and hides empty history', (tester) async {
    bigScreen(tester);
    clipboard(tester, null);
    final repo = ImportRepository(db);
    await tester.runAsync(
      () => repo.createJob(
        const ImportedList(
          name: 'Earlier',
          origin: OnlineService.spotify,
          sourceUrl: 'https://open.spotify.com/playlist/9',
          tracks: [
            ExternalTrack(service: OnlineService.spotify, title: 'One', artists: ['A']),
          ],
        ),
      ),
    );
    await tester.pumpWidget(app(const ImportPage()));
    await settleDb(tester);
    expect(find.text('Active imports'), findsOneWidget);
    expect(find.text('Recent imports'), findsNothing);
    expect(find.text('Earlier'), findsOneWidget);
    expect(find.byTooltip('Sync again'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('a processed import appears in the recent section', (tester) async {
    bigScreen(tester);
    clipboard(tester, null);
    await tester.runAsync(() => _seedJob(db));
    await tester.pumpWidget(app(const ImportPage()));
    await settleDb(tester);
    expect(find.text('Recent imports'), findsOneWidget);
    expect(find.text('Mix'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('review: one tap to accept, the list empties, the playlist follows', (tester) async {
    bigScreen(tester);
    final repo = ImportRepository(db);
    final id = (await tester.runAsync(() => _seedJob(db)))!;
    await tester.pumpWidget(app(const ImportReviewPage()));
    await settleDb(tester);
    expect(find.textContaining('Unsure'), findsOneWidget);
    expect(find.textContaining('Missing'), findsOneWidget);
    expect(find.textContaining('Good – A'), findsNothing, reason: 'sure matches are not asked about');
    expect(find.text('Accept 1'), findsOneWidget);
    expect(find.text('Skip 1 not found'), findsOneWidget);

    await tester.tap(find.byTooltip('Right song'));
    await settleDb(tester);
    await tester.pumpAndSettle();
    expect(find.textContaining('Unsure'), findsNothing);
    final job = (await tester.runAsync(() => repo.watchJob(id).first))!;
    expect(job.playlistId, isNotNull, reason: 'decisions reach the playlist right away');

    await tester.tap(find.byTooltip('No match'));
    await settleDb(tester);
    await tester.pumpAndSettle();
    expect(find.textContaining('Nothing to check'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('earlier YouTube matches offer a real download with explicit matching consent', (tester) async {
    bigScreen(tester);
    final id = (await tester.runAsync(() => _seedJob(db)))!;
    await tester.pumpWidget(app(ImportJobPage(jobId: id)));
    await settleDb(tester);
    await tester.tap(find.text(l10n.importDownloadSongs));
    await tester.pumpAndSettle();
    FilledButton confirm() => tester.widget(find.widgetWithText(FilledButton, l10n.iUnderstandTurnOn));
    expect(confirm().onPressed, isNull);
    await tester.tap(find.text(OnlineService.audius.label));
    await tester.pumpAndSettle();
    expect(confirm().onPressed, isNull);
    await tester.tap(find.text(l10n.youtubeExtractor));
    await tester.pumpAndSettle();
    expect(confirm().onPressed, isNotNull);
    await tester.tap(find.text(l10n.cancel));
    await tester.pumpAndSettle();
    expect(hub.flags.saveImports, isFalse);
    await finish(tester);
  });

  testWidgets('a synced import waits for consent, explicit save releases only a completed job', (tester) async {
    bigScreen(tester);
    final repo = ImportRepository(db);
    final queue = _RecordingDownloader();
    final id = (await tester.runAsync(() async {
      final id = await _seedJob(db);
      final items = await repo.watchItems(id).first;
      await repo.rejectMatch(items.last.id);
      await repo.hold(id, true);
      await repo.setState(id, ImportJobState.done);
      return id;
    }))!;
    await tester.pumpWidget(app(ImportJobPage(jobId: id), extra: [importDownloaderProvider.overrideWith(() => queue)]));
    await settleDb(tester);
    expect(queue.requested, isEmpty);
    await tester.tap(find.text(l10n.importDownloadSongs));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.cancel));
    await tester.pumpAndSettle();
    expect((await tester.runAsync(() => repo.watchJob(id).first))!.held, isTrue);
    expect(queue.requested, isEmpty);

    await tester.tap(find.text(l10n.importDownloadSongs));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.youtubeExtractor));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.iUnderstandTurnOn));
    await settleDb(tester);
    expect((await tester.runAsync(() => repo.watchJob(id).first))!.held, isFalse);
    expect(queue.requested, [id]);
    await finish(tester);
  });

  testWidgets('user-paused imports keep their hold and do not offer a save shortcut', (tester) async {
    bigScreen(tester);
    final repo = ImportRepository(db);
    final id = (await tester.runAsync(() async {
      final id = await _seedJob(db);
      await repo.hold(id, true);
      await repo.setState(id, ImportJobState.paused);
      return id;
    }))!;
    await tester.pumpWidget(app(ImportJobPage(jobId: id)));
    await settleDb(tester);
    expect(find.text(l10n.importDownloadSongs), findsNothing);
    await tester.runAsync(() async {
      await repo.setItemStatus((await repo.watchItems(id).first).last.id, ImportItemStatus.pending);
    });
    await settleDb(tester);
    expect(find.text(l10n.importDownloadSongs), findsNothing);
    expect(find.text(l10n.resumeMatchingLeft(1)), findsOneWidget);
    expect((await tester.runAsync(() => repo.watchJob(id).first))!.held, isTrue);
    await finish(tester);
  });

  testWidgets('import job: no check step, fix sheet, optional file save', (tester) async {
    bigScreen(tester);
    final id = (await tester.runAsync(() => _seedJob(db)))!;
    await tester.pumpWidget(app(ImportJobPage(jobId: id)));
    await tester.pumpAndSettle();
    // Every match is just used (and saved): no confidence badges, no Check list.
    expect(find.textContaining('93%'), findsNothing);
    expect(find.textContaining('Check'), findsNothing);
    expect(find.text('Good – A'), findsOneWidget);
    expect(find.text('Unsure – A'), findsOneWidget);
    // Imports from before songs went in by themselves can still be saved.
    expect(find.text('Create playlist (2 songs)'), findsOneWidget);
    expect(find.text('Search again'), findsOneWidget);

    // A wrong pick can still be fixed: the sheet opens with the search prefilled.
    final row = find.ancestor(of: find.text('Unsure – A'), matching: find.byType(ListTile));
    await tester.tap(find.descendant(of: row, matching: find.text('Fix')));
    await tester.pumpAndSettle();
    expect(find.text('Fix match'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'A Unsure'), findsOneWidget);
    await tester.tap(find.text('No match').last);
    await settleDb(tester);
    await tester.pumpAndSettle();
    expect(find.text('Marked as no match'), findsOneWidget);
    await finish(tester);
  });

  test('changing a source keeps existing players and import scope intact', () async {
    await hub.setFlags(hub.flags.copyWith(youtubeExtractor: true));
    final youtube = hub.module(OnlineService.youtube);
    expect(youtube, isNotNull);
    await hub.setFlags(hub.flags.copyWith(audius: true));
    expect(hub.module(OnlineService.youtube), same(youtube));
    final audio = hub.module(OnlineService.audius);
    expect(hub.searchable, contains(audio));
    expect(hub.playable, isNot(contains(audio)));
    await hub.setFlags(hub.flags.copyWith(youtubeExtractor: false));
    expect(hub.module(OnlineService.youtube), isNull);
    expect(hub.module(OnlineService.audius), same(audio));
  });

  testWidgets('disabling a source in settings clears its search checkmark and allows one-tap opt-in', (tester) async {
    await hub.setFlags(hub.flags.copyWith(audius: true));
    await tester.pumpWidget(
      app(const SearchPage(), extra: [searchResultsProvider.overrideWith((ref) async => const <Track>[])]),
    );
    final chip = find.widgetWithText(FilterChip, 'Audius');
    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(tester.widget<FilterChip>(chip).selected, isTrue);
    await hub.setFlags(hub.flags.copyWith(audius: false));
    await tester.pumpAndSettle();
    expect(tester.widget<FilterChip>(chip).selected, isFalse);
    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(hub.flags.audius, isFalse);
    await tester.tap(find.widgetWithText(FilledButton, 'Enable'));
    await tester.pumpAndSettle();
    expect(hub.flags.audius, isTrue);
    expect(tester.widget<FilterChip>(chip).selected, isTrue);
    await finish(tester);
  });

  testWidgets('web search uses the current query only on explicit click, even at phone width', (tester) async {
    tester.view.physicalSize = const Size(320, 690);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      app(const SearchPage(), extra: [searchResultsProvider.overrideWith((ref) async => const <Track>[])]),
    );
    const query = 'Ветер & море + / #?';
    await tester.enterText(find.byType(TextField), query);
    await tester.pump(const Duration(milliseconds: 220));
    await tester.tap(find.byType(PopupMenuButton<OnlineService>));
    await tester.pumpAndSettle();
    expect(opened, isEmpty);
    await tester.tap(
      find.byWidgetPredicate((w) => w is PopupMenuItem<OnlineService> && w.value == OnlineService.yandex),
    );
    await tester.pumpAndSettle();
    expect(opened.single.host, 'music.yandex.ru');
    expect(opened.single.queryParameters, {'text': query});
    expect(opened.single.fragment, isEmpty);
    expect(hub.flags.yandex, isFalse);
    await finish(tester);
  });

  testWidgets('catalogs are opt-in, expandable, and local lookups stay on device', (tester) async {
    bigScreen(tester);
    final catalog = <String>[], streaming = <String>[];
    await tester.runAsync(() => hub.setFlags(hub.flags.copyWith(youtubeExtractor: true)));
    final visible = ValueNotifier(true);
    addTearDown(visible.dispose);
    await tester.pumpWidget(
      app(
        ValueListenableBuilder<bool>(
          valueListenable: visible,
          builder: (_, v, _) => v ? const SearchPage() : const SizedBox(),
        ),
        extra: [
          searchResultsProvider.overrideWith((ref) async => const <Track>[]),
          onlineSearchProvider.overrideWith((ref, key) async {
            streaming.add(key.query);
            return <Track>[];
          }),
          catalogSearchProvider.overrideWith((ref, key) async {
            catalog.add(key.query);
            return List.generate(
              7,
              (i) => ExternalTrack(service: key.service, title: 'Result $i', url: 'https://www.deezer.com/track/$i'),
            );
          }),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'wave');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(catalog, isEmpty);
    await tester.tap(find.widgetWithText(FilterChip, 'Deezer'));
    await tester.pumpAndSettle();
    expect(catalog, ['wave']);
    expect(find.text('Result 4'), findsOneWidget);
    expect(find.text('Result 5'), findsNothing);
    await tester.tap(find.text('Show all results'));
    await tester.pumpAndSettle();
    expect(find.text('Result 5'), findsOneWidget);
    await tester.tap(find.byType(PopupMenuButton<int>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Look in my library'));
    await tester.pumpAndSettle();
    visible.value = false;
    await tester.pumpAndSettle();
    visible.value = true;
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Result 0');
    expect(catalog, ['wave']);
    expect(streaming, ['wave']);
    await finish(tester);
  });

  testWidgets('unified search: library + online sections, errors stay per service', (tester) async {
    bigScreen(tester);
    await tester.runAsync(() => hub.setFlags(hub.flags.copyWith(youtubeExtractor: true)));
    await tester.pumpWidget(
      app(
        const SearchPage(),
        extra: [
          searchResultsProvider.overrideWith((ref) async => const <Track>[]),
          onlineSearchProvider.overrideWith(
            (ref, key) async => [
              Track(
                id: 0,
                sourceId: 'youtube',
                uri: 'https://www.youtube.com/watch?v=q',
                title: 'Band - ${key.query}',
                artist: 'BandVEVO',
                durationMs: 200000,
              ),
            ],
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Type to search your library and online'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'song');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.text('Your library'), findsOneWidget);
    expect(find.text('Nothing found in your library'), findsOneWidget);
    expect(find.text('Band - song'), findsOneWidget);
    expect(find.text('BandVEVO · YouTube'), findsOneWidget);
    // Hide YouTube with its chip.
    await tester.tap(find.widgetWithText(FilterChip, 'YouTube'));
    await tester.pumpAndSettle();
    expect(find.text('Band - song'), findsNothing);
    await finish(tester);
  });
}

class _RecordingDownloader extends ImportDownloader {
  final requested = <int>[];
  @override
  void retry(int jobId) => requested.add(jobId);
}

Future<int> _seedJob(AppDatabase db) async {
  final repo = ImportRepository(db);
  final id = await repo.createJob(
    const ImportedList(
      name: 'Mix',
      origin: OnlineService.spotify,
      tracks: [
        ExternalTrack(service: OnlineService.spotify, title: 'Good', artists: ['A']),
        ExternalTrack(service: OnlineService.spotify, title: 'Unsure', artists: ['A']),
        ExternalTrack(service: OnlineService.spotify, title: 'Missing', artists: ['A']),
      ],
    ),
  );
  final items = await repo.watchItems(id).first;
  final t1 = await RemoteTrackStore(db).ensure(
    const Track(id: 0, sourceId: 'youtube', uri: 'https://www.youtube.com/watch?v=1', title: 'A - Good', artist: 'A'),
  );
  await repo.saveMatch(items[0].id, trackId: t1.id, confidence: 0.93, source: 'youtube');
  await repo.saveMatch(items[1].id, trackId: t1.id, confidence: 0.55, source: 'youtube', note: 'live version');
  await repo.saveMatch(items[2].id, trackId: null, confidence: 0.1, note: 'Not in your library.');
  await repo.setState(id, ImportJobState.review);
  return id;
}
