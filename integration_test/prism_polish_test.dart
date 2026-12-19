import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:prism/features/audio_fx/application/eq_controller.dart';
import 'package:prism/features/audio_fx/domain/eq_settings.dart';
import 'package:prism/features/audio_fx/presentation/equalizer_page.dart';
import 'package:prism/features/audio_fx/presentation/eq_response_curve.dart';
import 'package:prism/features/library/presentation/library_page.dart';
import 'package:prism/features/library/presentation/search_page.dart';
import 'package:prism/features/library/application/library_providers.dart';
import 'package:prism/features/online/presentation/online_settings_page.dart';
import 'package:prism/features/online/domain/external_track.dart';
import 'package:prism/features/settings/application/settings_controller.dart';
import 'package:prism/features/settings/domain/app_settings.dart';
import 'package:prism/features/settings/presentation/settings_page.dart';
import 'package:prism/features/stats/presentation/wrapped.dart';
import 'package:prism/features/stats/domain/wrapped.dart' show Spread;
import 'package:prism/features/stats/presentation/stats_page.dart';
import 'package:prism/features/together/application/together_controller.dart';
import 'package:prism/features/together/domain/together_protocol.dart';
import 'package:prism/features/together/presentation/together_sheet.dart';
import 'package:prism/features/playlists/presentation/playlists_page.dart';
import 'package:prism/features/playlists/data/playlist_repository.dart';
import 'package:prism/core/db/app_database.dart';
import 'package:prism/core/providers.dart';
import 'package:prism/core/theme/theme_builder.dart';
import 'package:prism/core/theme/theme_config.dart';

import 'package:prism/features/library/domain/track.dart';
import 'package:prism/features/online/application/online_hub.dart';
import 'package:prism/features/online/application/online_providers.dart';
import 'package:prism/features/online/data/oauth.dart';
import 'package:prism/features/online/data/online_config.dart';
import 'package:prism/features/online/data/online_http.dart';
import 'package:prism/features/online/data/stream_cache.dart';
import 'package:prism/features/online/presentation/import_page.dart';
import 'package:prism/features/online/presentation/import_job_page.dart';
import 'package:prism/features/player/application/player_controller.dart';
import 'package:prism/features/player/application/player_providers.dart';
import 'package:prism/features/player/engine/playback_engine.dart';

import 'package:prism/features/visualizer/presentation/visualizer.dart';
import 'package:prism/l10n/l10n.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../test/player_controller_test.dart' show FakeEngine, MemoryStore;
import '../test/support/offline_photo.dart';

class _LocalOnly extends OnlineConfigLoader {
  _LocalOnly(super.supportDir);
  @override
  Future<OnlineConfig> load() async => const OnlineConfig();
}

class _Room extends TogetherController {
  _Room(this.room);
  final TogetherState room;
  @override
  TogetherState build() => room;
}

/// Local fixtures only. Uses Windows text shaping and the real Flutter
/// compositor. No playback, user database, LAN scan or real OAuth session.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const profile = bool.fromEnvironment('PRISM_POLISH_PERF');
  if (profile) binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  testWidgets('Prism follow-up screens, narrow and wide, RU and EN', (tester) async {
    await initAppLocaleData();
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    setAppLocale(const Locale('ru'));
    final db = AppDatabase(NativeDatabase.memory());
    final temp = await Directory.systemTemp.createTemp('prism_preview_');
    addTearDown(db.close);
    addTearDown(() => temp.delete(recursive: true));
    final prefs = SharedPreferencesAsync();
    final hub = OnlineHub(
      configLoader: _LocalOnly(temp),
      prefs: prefs,
      tokens: MemoryTokenStore(),
      http: OnlineHttp(),
      launch: (_) async => false,
      cache: StreamCache(Directory('${temp.path}/cache')),
    );
    await hub.init();
    final output = await Directory('build/review-27').create(recursive: true);
    final player = PlayerController(engine: FakeEngine(), store: MemoryStore());
    addTearDown(player.dispose);

    addTearDown(hub.http.close);
    await hub.setFlags(hub.flags.copyWith(audius: true, appleMusicLinks: true));
    await db.customStatement(
      """INSERT INTO tracks(uri,folder,title,artist,album,genre,search_text,file_size,duration_ms) VALUES
 ('a.mp3','x','Летняя гроза','Горизонт','После дождя','Pop','летняя гроза',2340000,232000),
 ('b.wav','x','Evening','Moon','Late','Rock','evening moon',42000000,142000),
 ('c.wav','x','Время не ждёт','Полярный круг','Север','Pop','время не ждет',10000000,192000),
 ('d.mp3','x','Morning Light','Northern Sky','Morning','Pop','morning light',2578000,211000),
 ('e.mp3','x','Дальняя станция','Горизонт','После дождя','Pop','дальняя станция',3578000,248000)""",
    );
    await db.customStatement(
      """WITH RECURSIVE seq(i) AS (VALUES(0) UNION ALL SELECT i+1 FROM seq WHERE i<4000)
 INSERT INTO plays(track_id,played_at,listened_ms) SELECT (i%9)%5+1,? - i*8101-(i%7)*1921,40000+(i*3711)%183000 FROM seq""",
      [DateTime.now().millisecondsSinceEpoch ~/ 1000],
    );
    final playlists = PlaylistRepository(db);
    await playlists.addTracks(await playlists.create('В дороге'), [3, 1, 2, 4, 5]);
    await playlists.addTracks(await playlists.create('Читать вечером'), [4, 2]);
    await playlists.addTracks(await playlists.create('Под шум дождя'), [1, 5, 4]);
    const track = Track(
      id: 1,
      uri: 'a.mp3',
      title: 'Летняя гроза',
      artist: 'Горизонт',
      album: 'После дождя',
      durationMs: 232000,
    );
    const wide = Size(746, 644);
    const phone = Size(360, 718);
    const dialog = Size(880, 700);
    final key = GlobalKey();
    Future<void> display(
      Widget child, {
      Size size = wide,
      bool light = false,
      bool mono = false,
      String locale = 'ru',
      TogetherState room = const TogetherState(),
    }) async {
      setAppLocale(Locale(locale));
      final pattern = light
          ? const ThemeConfig(brightness: ThemeBrightnessMode.light, monochrome: false)
          : mono
          ? const ThemeConfig()
          : prismTheme;
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            prefsProvider.overrideWithValue(prefs),
            onlineHubProvider.overrideWithValue(hub),
            offlineFileKeysProvider.overrideWith((ref) => hub.cache.watchKeys()),
            currentTrackProvider.overrideWithValue(track),
            isPlayingProvider.overrideWithValue(true),
            playerControllerProvider.overrideWithValue(player),
            engineStateProvider.overrideWith(
              (ref) => Stream.value(
                const EngineState(
                  playing: true,
                  position: Duration(seconds: 88),
                  duration: Duration(seconds: 232),
                  status: EngineStatus.ready,
                ),
              ),
            ),
            spectrumProvider.overrideWith((ref, track) async => null),
            togetherProvider.overrideWith(() => _Room(room)),
            nearbySessionsProvider.overrideWith((ref) => Stream.value(const [])),
            initialSettingsProvider.overrideWithValue(
              AppSettings(
                togetherName: 'Алексей',
                discordPresence: true,
                theme: pattern,
                autoFindInfo: false,
                onlineLyrics: false,
              ),
            ),
            initialEqProvider.overrideWithValue(
              const EqState(
                settings: EqSettings(enabled: true, presetName: 'Custom', gainsDb: [0, 0, 0, 12, -12, 0, 0, 0, 0, 0]),
              ),
            ),
            searchResultsProvider.overrideWith((ref) async => [track]),
            onlineSearchProvider.overrideWith(
              (ref, request) async => [
                const Track(
                  id: 0,
                  sourceId: 'audius',
                  uri: 'https://audius.co/band/test#abc',
                  title: 'Summer Rain',
                  artist: 'Night Sail',
                  durationMs: 195000,
                ),
              ],
            ),
            catalogSearchProvider.overrideWith(
              (ref, request) async => [
                ExternalTrack(
                  service: request.service,
                  title: 'Летняя гроза',
                  artists: const ['Горизонт'],
                  album: 'Окна',
                  durationMs: 211000,
                  url: 'https://www.deezer.com/track/1',
                ),
              ],
            ),
          ],
          child: MaterialApp(
            locale: Locale(locale),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            debugShowCheckedModeBanner: false,
            theme: buildPrismTheme(
              pattern,
              platformBrightness: light ? Brightness.light : Brightness.dark,
              reduceMotion: !profile,
            ),
            builder: (context, navigator) => ColoredBox(
              color: Colors.black,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox.fromSize(
                    size: size,
                    child: MediaQuery(
                      data: MediaQuery.of(context).copyWith(size: size),
                      child: RepaintBoundary(
                        key: key,
                        child: ColoredBox(color: Theme.of(context).colorScheme.surface, child: navigator!),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            home: child,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 90));
    }

    Future<void> shot(String name) async {
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 30));
      }
      expect(tester.takeException(), isNull);
      final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage();
        try {
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          await File('${output.path}/$name.png').writeAsBytes(png!.buffer.asUint8List());
        } finally {
          image.dispose();
        }
      });
    }

    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder.first);
      await tester.pump(const Duration(milliseconds: 90));
      await tester.tap(finder.first);
      await tester.pump(const Duration(milliseconds: 300));
    }

    if (profile) {
      // Same routes, fonts, language and synthetic history as the visual
      // proofs. Keep PNG readback outside every timing sample.
      Future<void> settle(int ms) async {
        final watch = Stopwatch()..start();
        while (watch.elapsedMilliseconds < ms) {
          await tester.pump(const Duration(milliseconds: 16));
        }
      }

      await display(const EqualizerPage());
      await settle(450);
      final scope = ProviderScope.containerOf(tester.element(find.byType(EqResponseCurve)));
      final eq = scope.read(eqControllerProvider.notifier);
      await binding.watchPerformance(() async {
        for (var i = 0; i < 120; i++) {
          final dbValue = ((i % 48) - 24).abs() - 12.0;
          eq.setBand(3, dbValue);
          await tester.pump(const Duration(milliseconds: 16));
        }
        await settle(300);
      }, reportKey: 'eq_changes');
      expect(tester.takeException(), isNull);
      await display(const SettingsPage());
      await settle(450);
      // The integration binding leaves the native keyboard connected. AOT
      // ignores the test keyboard's debug-only wildcard client id (-1).
      // Connect it before focusing the field to get a real client id.
      if (!tester.testTextInput.isRegistered) {
        tester.testTextInput.register();
        addTearDown(tester.testTextInput.unregister);
      }
      await binding.watchPerformance(() async {
        for (final name in [l10n.appearance, l10n.playback, l10n.listenTogether, l10n.xLibrary, l10n.appearance]) {
          await tap(find.text(name));
        }
        final field = find.byKey(const ValueKey('settings-search'));
        for (final query in ['disc', 'discord', 'звук', 'библиотека', 'discord']) {
          await tester.enterText(field, query);
          await settle(200);
          expect(tester.widget<TextField>(field).controller!.text, query);
        }
        await tap(find.byKey(const Key('settings-result-discord')));
        await settle(250);
      }, reportKey: 'settings');
      expect(tester.takeException(), isNull);
      await display(const Scaffold(body: WrappedHub()));
      await settle(550);
      await tap(find.text(l10n.wrapShow));
      await settle(550);
      final report = tester.widget<WrappedCards>(find.byType(WrappedCards)).report;
      await binding.watchPerformance(() async {
        for (final i in [1, 3, 4, 5, 7, report.slides.length - 1, 0]) {
          await tap(find.byKey(ValueKey('chapter-$i')));
        }
        await tap(find.byTooltip(l10n.wrapMix));
        await settle(300);
      }, reportKey: 'wrapped_chapters');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await settle(350);
      return;
    }

    await display(const EqualizerPage(), locale: 'en');
    await shot('equalizer');
    await display(const EqualizerPage(), size: phone);
    await shot('equalizer-phone');
    const entry = Scaffold(body: Center(child: TogetherButton()));
    await display(entry, size: dialog);
    await tap(find.byType(TogetherButton));
    await shot('lobby');
    const host = TogetherState(
      role: TogetherRole.host,
      code: 'K7QXA',
      connected: true,
      overInternet: true,
      guests: 3,
      people: ['Максим', 'Александра', 'Лена'],
      who: [
        SessionPerson('Максим', PersonStatus.listening),
        SessionPerson('Александра', PersonStatus.missing),
        SessionPerson('Лена', PersonStatus.finding),
      ],
    );
    await display(entry, size: dialog, room: host);
    await tap(find.byType(TogetherButton));
    await shot('together');
    await display(entry, size: phone, light: true);
    await tap(find.byType(TogetherButton));
    await shot('lobby-phone');
    await display(entry, size: phone, room: host, mono: true);
    await tap(find.byType(TogetherButton));
    await shot('room-phone');

    await display(const SettingsPage());
    await shot('settings');
    await tap(find.text(l10n.appearance));
    await shot('appearance');
    final field = find.byKey(const ValueKey('settings-search'));
    await tester.enterText(field, 'discord');
    await shot('settings-search');
    await tap(find.byKey(const Key('settings-result-discord')));
    await shot('discord');
    await display(const SettingsPage(), size: phone, light: true);
    await shot('settings-phone');
    await tester.enterText(field, 'discord');
    await tester.pump();
    await tap(find.byKey(const Key('settings-result-discord')));
    await shot('discord-phone');
    await display(const OnlineSettingsPage());
    await shot('services');
    await display(const OnlineSettingsPage(), size: phone, locale: 'en');
    await shot('services-phone');
    await display(const OnlineSettingsPage(), locale: 'en');
    await tester.ensureVisible(find.text('Yandex Music').first);
    await shot('services-end');
    expect(find.text('What each service allows', skipOffstage: false), findsNothing);
    expect(find.byIcon(Icons.gavel_rounded, skipOffstage: false), findsNothing);

    await display(const SearchPage());
    await tester.enterText(find.byType(TextField), 'гроза');
    await tester.pump(const Duration(milliseconds: 180));
    await tap(find.widgetWithText(FilterChip, 'Audius'));
    await tap(find.widgetWithText(FilterChip, 'Deezer'));
    await shot('search');
    await display(const SearchPage(), size: phone, light: true);
    await shot('search-phone');

    await display(const Scaffold(body: WrappedHub()));
    await shot('wrapped');
    await tap(find.text(l10n.wrapShow));
    for (var i = 0; i < 50 && find.byType(WrappedCards).evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 80));
    }
    expect(find.byType(WrappedCards), findsOneWidget);
    if (find.byIcon(Icons.pause_rounded).evaluate().isNotEmpty) await tap(find.byIcon(Icons.pause_rounded));
    await shot('story');
    final report = tester.widget<WrappedCards>(find.byType(WrappedCards)).report;
    await tap(find.byTooltip(l10n.wrapMix));
    await shot('mix');
    await tap(find.text(l10n.wrapPlayMix));
    expect(player.current?.id, report.mix.first.id);
    await tap(find.byTooltip(l10n.wrapChapters));
    await shot('chapters');
    await display(WrappedCards(report: report, autoplay: false), size: const Size(1200, 710));
    await shot('story-wide');
    for (final (slide, square) in [
      (Spread.finale, true),
      (Spread.rhythm, false),
      (Spread.bookends, true),
      (Spread.albums, true),
    ]) {
      expect(report.slides, contains(slide));
      final boundary = GlobalKey();
      await display(Scaffold(body: Center(child: exportProof(report, slide, boundary, square))));
      await shot('card-${slide.name}');
      await tester.runAsync(() async {
        final bytes = await wrappedPng(boundary);
        final header = ByteData.sublistView(bytes);
        expect(header.getUint32(16), 1080);
        expect(header.getUint32(20), square ? 1080 : 1920);
        await File('${output.path}/export-${slide.name}.png').writeAsBytes(bytes);
      });
    }
    await display(const Scaffold(body: WrappedHub()), size: phone);
    await shot('wrapped-phone');

    await display(const StatsPage());
    await shot('stats');
    await display(const ImportPage());
    await shot('import');
    await display(const LibraryPage());
    await shot('library');
    await display(const PlaylistsPage());
    await shot('playlists');
    await display(const PlaylistsPage(), size: phone, light: true);
    await shot('playlists-phone');
    final photo = await offlinePhotoFixture(db, hub.cache);
    await display(const LibraryPage());
    await shot('library-saved');
    await tap(find.byKey(const ValueKey('library-offline')));
    await shot('library-filter');
    expect(find.text('Шорох'), findsOneWidget);
    expect(find.text('Новый день'), findsNothing);
    expect(find.text(track.title), findsNothing);
    await display(const LibraryPage(offlineOnly: true), size: const Size(320, 700), light: true);
    await shot('library-saved-phone');
    await display(ImportJobPage(jobId: photo.job));
    await shot('photo-saved');
    expect(find.textContaining('Офлайн — 5'), findsOneWidget);
    await display(
      ImportJobPage(jobId: photo.job),
      size: phone,
      locale: 'en',
    );
    await shot('photo-saved-phone');
    expect(find.textContaining('5 offline'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 1));
  }, timeout: const Timeout(Duration(minutes: 4)));
}
