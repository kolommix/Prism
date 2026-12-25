import 'dart:async';
import 'features/background/application/background_crash_guard.dart';
import 'features/background/domain/background_config.dart';
import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/router/app_router.dart';
import 'core/theme/theme_builder.dart';
import 'features/audio_fx/application/loudness_controller.dart';
import 'features/background/application/background_input.dart';
import 'features/library/application/auto_tagger.dart';
import 'features/lyrics/application/lyrics_filler.dart';
import 'features/stats/application/stats_providers.dart';
import 'features/desktop/application/android_widget_sync.dart';
import 'features/desktop/application/desktop_extras.dart';
import 'features/desktop/presentation/mini_overlay.dart';
import 'features/desktop/presentation/window_caption.dart';
import 'features/player/application/player_providers.dart';
import 'features/player/engine/playback_engine.dart';
import 'features/online/domain/online_error.dart';
import 'features/player/platform/windows_desktop_integration.dart';
import 'features/settings/application/settings_controller.dart';
import 'l10n/l10n.dart';

import 'features/online/application/import_flow.dart';
import 'features/online/domain/import_intake.dart';
import 'features/playlists/application/share_inbox.dart';
import 'core/providers.dart';
import 'core/app_version.dart';
import 'core/motion/busy_pc.dart';
import 'features/library/application/library_providers.dart';
import 'features/together/presentation/together_sheet.dart';
import 'features/together/application/together_controller.dart';
import 'features/tools/data/device_link.dart';
import 'features/update/update_check.dart';
import 'features/update/update_installer.dart';
import 'features/onboarding/presentation/welcome_tour.dart';
import 'features/hotkeys/application/hotkey_controller.dart';
import 'features/lyrics/application/lyrics_window.dart';
import 'core/diagnostics/error_log.dart';
import 'core/diagnostics/error_ui.dart';
/// Windows integration instance (null on Android / in tests).
final windowsIntegrationProvider = Provider<WindowsDesktopIntegration?>((ref) => null);

/// Root widget: builds the theme from settings + current cover colors and
/// hosts the router. Theme changes animate (MaterialApp lerps ThemeData).
class PrismApp extends ConsumerStatefulWidget {
  const PrismApp({super.key, this.startArgs = const [], this.restoreDeviceLink = false});

  /// Test and preview shells never connect to the installed user's devices.
  final bool restoreDeviceLink;

  /// Command line: may hold a shared playlist.
  final List<String> startArgs;

  @override
  ConsumerState<PrismApp> createState() => _PrismAppState();
}

class _PrismAppState extends ConsumerState<PrismApp> with WidgetsBindingObserver {
  late final GoRouter _router = buildRouter();
  late final _routerConfig = prismRouterConfig(_router);
  final _routerHost = GlobalKey(debugLabel: 'routerHost');
  late Brightness _platformBrightness = WidgetsBinding.instance.platformDispatcher.platformBrightness;
  late bool _osReduceMotion = WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations;

  final _messenger = GlobalKey<ScaffoldMessengerState>();
  StreamSubscription<EngineEvent>? _playerEvents;
  StreamSubscription<ErrorEntry>? _errors;
  DateTime _lastCrashAt = DateTime(0);
  String? _lastError;
  DateTime _lastErrorAt = DateTime(0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      DeepLinks(_onImportRequest, onMusic: _onMusicDropped).start(widget.startArgs);
      _showTourOnce();
      _quietUpdateCheck();
      unawaited(_sayUpdated());
      final crashed = BackgroundCrashGuard.crashed;
      if (crashed != null) {
        BackgroundCrashGuard.crashed = null;
        _messenger.currentState?.showSnackBar(SnackBar(
          content: Text(l10n.bgCrashedOff(BackgroundStyle.parse(crashed).label)),
          duration: const Duration(seconds: 10),
        ));
      }
      // Imports that were still going when the app closed.
      unawaited(ref.read(importFlowProvider).resumeAll());
      if (widget.restoreDeviceLink) unawaited(ref.read(deviceLinkProvider).restore());
      // Do not run legacy repair on startup. It deletes the original file
      // before attempting a replacement that the current sources cannot supply.
    });
    // A streamed song that can't play (offline, removed video, service off)
    // is skipped by the player; say why, once, instead of failing silently.
    _playerEvents = ref.read(playerControllerProvider).events.listen((e) {
      if (e != EngineEvent.failed) return;
      final player = ref.read(playerControllerProvider);
      final err = player.lastError;
      if (err == null) return;
      final song = player.current;
      final where = song == null ? 'player' : 'player · ${song.artist.isEmpty ? '' : '${song.artist} - '}${song.title} (${song.sourceId})';
      final text = err is OnlineException ? err.message : l10n.playerCantPlay;
      final entry = ErrorLog.instance.record(err, null, where: where, message: text);
      final now = DateTime.now();
      if (text == _lastError && now.difference(_lastErrorAt) < const Duration(seconds: 8)) return;
      _lastError = text;
      _lastErrorAt = now;
      _messenger.currentState
          ?.showSnackBar(errorSnackBar(text, entry: entry, messenger: _messenger.currentState, duration: const Duration(seconds: 5)));
    });
    // Keep silent framework reports in the log without a popup.
    _errors = ErrorLog.instance.onError.listen((entry) {
      if (entry.level != ErrorLevel.crash && entry.level != ErrorLevel.framework) return;
      if (!ref.read(settingsProvider).errorPopups) return;
      final now = DateTime.now();
      if (now.difference(_lastCrashAt) < const Duration(seconds: 30)) return;
      _lastCrashAt = now;
      _messenger.currentState?.showSnackBar(
        errorSnackBar(l10n.errorSomethingBroke, entry: entry, messenger: _messenger.currentState, duration: const Duration(seconds: 8)),
      );
    });
  }

  /// First start: the welcome tour, over the app (the router's navigator).
  Future<void> _showTourOnce() async {
    final nav = _router.routerDelegate.navigatorKey.currentContext;
    if (nav == null) return;
    await WelcomeTour.maybeShow(nav, ref);
  }

  Future<void> _quietUpdateCheck() async {
    if (!ref.read(settingsProvider).autoCheckUpdates) return;
    final latest = await quietUpdateCheck(ref.read(prefsProvider));
    if (latest == null || !mounted) return;
    _messenger.currentState?.showSnackBar(SnackBar(
      content: Text(l10n.updateAvailable(latest.version)),
      duration: const Duration(seconds: 10),
      action: SnackBarAction(
        label: l10n.updateNow,
        onPressed: () {
          final c = _router.routerDelegate.navigatorKey.currentContext;
          if (c != null) unawaited(showUpdateDialog(c, latest));
        },
      ),
    ));
  }

  /// After an update: says so once, so friends know it worked.
  Future<void> _sayUpdated() async {
    const key = 'update.lastRunVersion';
    final prefs = ref.read(prefsProvider);
    final last = await prefs.getString(key);
    await prefs.setString(key, appVersion);
    if (last == null || !isNewerVersion(appVersion, last) || !mounted) return;
    _messenger.currentState?.showSnackBar(SnackBar(content: Text(l10n.updatedTo(appVersion))));
  }

  /// Songs or folders dragged onto the window: into the library at once, then
  /// one message with how many and a Play button.
  Future<void> _onMusicDropped(List<String> files, List<String> folders) async {
    final scan = ref.read(scanControllerProvider.notifier);
    _messenger.currentState?.showSnackBar(SnackBar(content: Text(l10n.dropAdding), duration: const Duration(seconds: 2)));
    try {
      for (final folder in folders) {
        await scan.addFolder(folder);
      }
      await scan.addFiles(files);
    } on Object catch (e, st) {
      _messenger.currentState?.showSnackBar(errorSnackBar(l10n.error(e), error: e, stack: st, where: 'add music', messenger: _messenger.currentState));
      return;
    }
    if (!mounted) return;
    final wanted = files.toSet();
    final prefixes = [for (final d in folders) d.endsWith(Platform.pathSeparator) ? d : '$d${Platform.pathSeparator}'];
    final library = await ref.read(libraryRepositoryProvider).watchTracks().first;
    final songs = [
      for (final t in library)
        if (wanted.contains(t.uri) || prefixes.any(t.uri.startsWith)) t,
    ]..sort((a, b) => a.uri.compareTo(b.uri));
    if (!mounted) return;
    _messenger.currentState?.hideCurrentSnackBar();
    _messenger.currentState?.showSnackBar(SnackBar(
      content: Text(songs.isEmpty ? l10n.dropNothingNew : l10n.dropAdded(songs.length)),
      duration: const Duration(seconds: 6),
      action: songs.isEmpty
          ? null
          : SnackBarAction(label: l10n.play, onPressed: () => ref.read(playerControllerProvider).playTracks(songs)),
    ));
  }

  /// A link or file from outside (share sheet, drag and drop, `liner://`): to the
  /// import screen, which takes it from the inbox and shows any problem.
  void _onImportRequest(ImportRequest request) {
    if (!mounted) return;
    ref.read(importInboxProvider.notifier).put(request);
    _router.go(Routes.importPlaylists);
  }

  @override
  void dispose() {
    _playerEvents?.cancel();
    _errors?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _router.dispose();
    super.dispose();
  }

  @override
  void didChangeLocales(List<Locale>? locales) => setState(() {});

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_offerInviteFromClipboard());
      final link = ref.read(deviceLinkProvider);
      if (link.paired && !link.paused) unawaited(link.sync());
    }
  }

  /// Codes already asked about (or this session's own), so nothing nags.
  final _askedInvites = <String>{};

  /// Prism comes to the front with a friend's invite in the clipboard (the
  /// "Copy invite" message): one click joins. Windows only: on Android every
  /// clipboard read shows a system notice.
  Future<void> _offerInviteFromClipboard() async {
    if (!Platform.isWindows) return;
    final together = ref.read(togetherProvider);
    if (together.role != TogetherRole.none || together.busy) return;
    final String? text;
    try {
      text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    } on Object {
      return;
    }
    final code = findInviteCode(text);
    if (code == null || !_askedInvites.add(code) || !mounted) return;
    _messenger.currentState?.showSnackBar(SnackBar(
      content: Text(l10n.togetherJoinFromClipboard(code)),
      duration: const Duration(seconds: 12),
      action: SnackBarAction(
        label: l10n.join,
        onPressed: () async {
          await ref.read(togetherProvider.notifier).join(code);
          final c = _router.routerDelegate.navigatorKey.currentContext;
          if (c != null && c.mounted) unawaited(showTogetherSheet(c));
        },
      ),
    ));
  }

  @override
  void didChangePlatformBrightness() =>
      setState(() => _platformBrightness = WidgetsBinding.instance.platformDispatcher.platformBrightness);

  @override
  void didChangeAccessibilityFeatures() => setState(
        () => _osReduceMotion = WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations,
      );

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final seed = ref.watch(currentPaletteProvider).value?.seed;
    ref.listen(settingsProvider.select((s) => s.closeToTray), (_, v) {
      ref.read(windowsIntegrationProvider)?.closeToTray = v;
    });
    ref.listen(settingsProvider.select((s) => s.highPriority), (_, v) => ProcessPriority.apply(high: v));
    // Listen together tells things once ("Max changed the music").
    ref.listen(togetherProvider.select((s) => (s.noticeId, s.notice)), (before, now) {
      if (now.$2 == null || before?.$1 == now.$1) return;
      _messenger.currentState?.showSnackBar(SnackBar(content: Text(now.$2!), duration: const Duration(seconds: 3)));
    });
    // The own session's code is never offered back.
    ref.listen(togetherProvider.select((s) => s.code), (_, code) {
      if (code != null) _askedInvites.add(code);
    });
    // A busy PC: colors snap instead of gliding (see BusyMeter).
    final busy = ref.watch(busyPcProvider);
    // Keeps normalisation mode + automatic loudness analysis running.
    ref.listen(libraryWatcherProvider, (_, _) {});
    ref.listen(loudnessControllerProvider, (_, _) {});
    // Finds missing covers and artists in the background (if on).
    ref.listen(autoTaggerProvider, (_, _) {});
    // Saves lyrics for the whole library in the background (if on).
    ref.listen(lyricsFillerProvider, (_, _) {});
    // Windows: system-wide hotkeys and the floating lyrics window.
    ref.listen(hotkeysProvider, (_, _) {});
    ref.listen(lyricsWindowProvider, (_, _) {});
    // A song's own volume comes back when it starts (if that setting is on).
    // Records listens for smart playlists and stats (never changes value).
    ref.watch(playRecorderProvider);
    // Android home-screen widget + Discord presence (no-ops elsewhere).
    ref.watch(androidWidgetSyncProvider);
    ref.watch(discordPresenceProvider);
    final mini = ref.watch(miniModeProvider);

    // The language is a global (see l10n.dart): switching it rebuilds everything.
    final locale = resolveAppLocale(settings.localeCode);
    if (setAppLocale(locale)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => rebuildAllWidgets());
    }

    final reduceMotion = settings.reduceMotion || _osReduceMotion;
    final theme = buildPrismTheme(
      settings.theme,
      platformBrightness: _platformBrightness,
      reduceMotion: reduceMotion,
      dynamicSeed: seed,
      panelOpacity: settings.background.isLive ? settings.background.panelOpacity.clamp(0.15, 1.0) : null,
      frostedPanels: settings.background.isLive && settings.background.frosted && !settings.background.batterySaver,
    );
    final input = ref.read(backgroundInputProvider);

    return MaterialApp.router(
      title: 'Prism',
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      scaffoldMessengerKey: _messenger,
      debugShowCheckedModeBanner: false,
      theme: theme,
      // Every frame of a theme animation rebuilds the whole app (~4 ms each,
      // measured), so keep it short; the background's own 1.2 s colour glide
      // carries the smooth feel on track changes.
      themeAnimationDuration: reduceMotion || busy
          ? Duration.zero
          : Duration(milliseconds: (450 * settings.theme.animationSpeed).round()),
      themeAnimationCurve: Curves.easeOutCubic,
      routerConfig: _routerConfig,
      // Windows mini mode: the full app stays mounted (offstage) under the overlay.
      builder: (context, child) {
        final host = KeyedSubtree(key: _routerHost, child: child!);
        return mini
          ? Stack(children: [Offstage(child: host), const Positioned.fill(child: MiniOverlayHost())])
          : MouseRegion(
              opaque: false,
              onExit: (_) => input.pointer = null,
              // Sees every pointer in the app without taking any of them.
              child: Listener(
                behavior: HitTestBehavior.translucent,
                onPointerHover: (e) => input.pointer = e.position,
                onPointerMove: (e) => input.pointer = e.position,
                onPointerUp: (e) {
                  if (e.kind != PointerDeviceKind.mouse) input.pointer = null;
                },
                onPointerCancel: (_) => input.pointer = null,
                onPointerDown: (e) {
                  input.pointer = e.position;
                  input.burst(e.position, strength: 0.5);
                },
                child: BackdropGroup(
                  child: WindowCaption(
                    child: Stack(
                      fit: StackFit.passthrough,
                      children: [host, const DropOverlay()],
                    ),
                  ),
                ),
              ),
            );
      },
    );
  }
}
