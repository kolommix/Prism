import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:prism/core/theme/theme_builder.dart';
import 'package:prism/core/theme/theme_config.dart';
import 'package:prism/features/library/application/library_providers.dart';
import 'package:prism/features/library/domain/track.dart';
import 'package:prism/features/player/application/player_controller.dart';
import 'package:prism/features/player/application/player_providers.dart';
import 'package:prism/features/player/engine/playback_engine.dart';
import 'package:prism/features/settings/application/settings_controller.dart';
import 'package:prism/features/settings/data/settings_store.dart';
import 'package:prism/features/settings/domain/app_settings.dart';
import 'package:prism/features/stats/application/stats_providers.dart';
import 'package:prism/features/stats/domain/smart_playlist.dart';
import 'package:prism/features/tools/application/tools_providers.dart';
import 'package:prism/features/together/application/together_controller.dart';
import 'package:prism/features/visualizer/domain/spectrum.dart';
import 'package:prism/features/visualizer/presentation/visualizer.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'player_controller_test.dart' show FakeEngine;

class _NoSession extends TogetherController {
  @override
  TogetherState build() => const TogetherState();
}

class FeedbackFixture {
  FeedbackFixture() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
  }
  final player = PlayerController(engine: FakeEngine());
  late final store = SettingsStore(SharedPreferencesAsync());
  static const names = [
    'After Midnight',
    'Blue Hour',
    'Cloud Atlas',
    'Daylight',
    'Echoes',
    'Falling Leaves',
    'Glow',
    'Harbor',
    'Ice Fields',
    'Juniper',
    'Кино',
    'Листья',
    'Маяк',
    'Небо',
    'Океан',
    'Пальмы',
    'Север',
    'Тепло',
    'Утро',
    'Январь',
  ];
  late final tracks = List.generate(
    1200,
    (i) => Track(
      id: i + 1,
      uri: '/music/$i.flac',
      title: '${names[i ~/ 60]} ${i % 60 + 1}',
      album: ['Northern Skies', 'Дома', 'First Light', 'Острова'][i % 4],
      artist: ['Lake Studio', 'Лето', 'Полюс', 'North Road', 'Tides'][i % 5],
      addedAt: DateTime(2026, 12).subtract(Duration(days: i)),
      durationMs: 125000 + 27000 * (i % 8),
    ),
  );
  late final spectrum = Spectrum(
    bands: 80,
    fps: 24,
    data: Uint8List.fromList(
      List.generate(80 * 24 * 65, (i) {
        final t = i % 80 / 80;
        final k = i ~/ 80;
        return (102 +
                45 * math.cos(14 * t + .07 * k) +
                36 * math.sin(23 * t + .2 * k) +
                25 * math.sin(81 * t) +
                21 * math.cos(127 * t + .4 * k) +
                20 * math.sin(211 * t))
            .clamp(0, 255)
            .round();
      }),
    ),
  );
  Widget app(
    Widget child, {
    bool mono = false,
    bool playing = false,
    double scale = 1,
    AppSettings settings = const AppSettings(),
  }) => ProviderScope(
    key: UniqueKey(),
    overrides: [
      playerControllerProvider.overrideWithValue(player),
      togetherProvider.overrideWith(_NoSession.new),
      favoriteIdsProvider.overrideWith((ref) => Stream.value({3, 4, 5})),
      if (playing)
        engineStateProvider.overrideWith(
          (ref) => Stream.value(
            const EngineState(
              playing: true,
              position: Duration(seconds: 44),
              duration: Duration(seconds: 179),
              status: EngineStatus.ready,
            ),
          ),
        ),
      initialSettingsProvider.overrideWithValue(settings),
      settingsStoreProvider.overrideWithValue(store),
      librarySongsProvider.overrideWith((ref) => Stream.value(tracks)),
      favoriteTracksProvider.overrideWith((ref) => Stream.value([tracks[4], tracks[3], tracks[2]])),
      smartTracksProvider(builtInSmartPlaylists.first).overrideWith((ref) => Stream.value([tracks[79], tracks[5]])),
      offlineSongsProvider.overrideWith((ref) => Stream.value(const OfflineSongs(cached: {4, 6}, visible: {4, 6}))),
      duplicatesProvider.overrideWithValue(const AsyncData([])),
      albumsProvider.overrideWith((ref) => Stream.value([])),
      artistsProvider.overrideWith((ref) => Stream.value([])),
      folderSummariesProvider.overrideWith((ref) => Stream.value([])),
      currentTrackProvider.overrideWithValue(tracks[42]),
      spectrumProvider(tracks[42]).overrideWith((ref) async => spectrum),
    ],
    child: MaterialApp(
      theme: buildPrismTheme(
        mono ? const ThemeConfig() : prismTheme,
        platformBrightness: Brightness.dark,
        reduceMotion: false,
      ),
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
          child: child,
        ),
      ),
    ),
  );
}
