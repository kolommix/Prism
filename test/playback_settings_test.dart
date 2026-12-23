import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:prism/features/player/application/song_volumes.dart';
import 'package:prism/features/player/domain/playback_plan.dart';
import 'package:prism/features/settings/data/settings_store.dart';
import 'package:prism/features/settings/domain/app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';

void main() {
  test('only the legacy Discord default changes, private mode and later choices survive', () async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    final prefs = SharedPreferencesAsync();
    final store = SettingsStore(prefs);
    expect((await store.load()).discordCardStyle, DiscordCardStyle.classic);
    for (final style in [DiscordCardStyle.minimal, DiscordCardStyle.player]) {
      await prefs.setString('settings.v1', jsonEncode(AppSettings(discordCardStyle: style, discordPresence: false).toJson()));
      final upgraded = await store.load();
      expect(upgraded.discordCardStyle, style == DiscordCardStyle.player ? DiscordCardStyle.classic : style);
      expect(upgraded.discordPresence, isFalse);
      await store.save(upgraded.copyWith(discordCardStyle: DiscordCardStyle.player));
      expect((await store.load()).discordCardStyle, DiscordCardStyle.player);
    }
  });

  test('a decoder reporting zero on startup does not trigger an immediate transition', () {
    const stored = Duration(seconds: 4);
    const actual = Duration(milliseconds: 3978);
    const plan = PlaybackPlan.plain;
    expect(plan.playbackDuration(Duration.zero, stored), stored);
    expect(plan.playbackDuration(null, stored), stored);
    expect(plan.playbackDuration(actual, stored), actual);
    expect(plan.playbackDuration(Duration.zero, Duration.zero), isNull);
    expect(plan.playbackDuration(null, Duration.zero), isNull);
    expect(plan.playbackDuration(const Duration(milliseconds: -1), stored), stored);
    const edit = PlaybackPlan(
      clips: [
        PlanClip(sourceEnd: Duration(seconds: 1)),
        PlanClip(sourceStart: Duration(seconds: 2), speed: 2),
      ],
    );
    expect(edit.playbackDuration(const Duration(seconds: 1), stored), const Duration(seconds: 2));
  });

  test('legacy crossfade and independently saved switch survive restart', () async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    final prefs = SharedPreferencesAsync();
    final store = SettingsStore(prefs);
    await prefs.setString('settings.v1', jsonEncode({'crossfadeSeconds': 0}));
    final disabled = await store.load();
    expect(disabled.transitionsEnabled, isFalse);
    expect(disabled.crossfade, Duration.zero);

    await prefs.setString('settings.v1', jsonEncode({'crossfadeSeconds': 7, 'volumePerSong': true}));
    final legacy = await store.load();
    expect(legacy.transitionsEnabled, isTrue);
    expect(legacy.crossfade, const Duration(seconds: 7));
    await store.save(legacy.copyWith(smoothTransitions: false));
    final off = await SettingsStore(SharedPreferencesAsync()).load();
    expect(off.transitionsEnabled, isFalse);
    expect(off.crossfade, Duration.zero);
    expect(off.crossfadeSeconds, 7);
    expect(off.volumePerSong, isTrue);
    await store.save(off.copyWith(smoothTransitions: true));
    expect((await SettingsStore(SharedPreferencesAsync()).load()).crossfade, const Duration(seconds: 7));
  });

  test('old song volume key survives restart and mute preserves the saved level', () async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    final prefs = SharedPreferencesAsync();
    await prefs.setString('player.songVolumes.v1', '{"1":0.3,"2":0.8}');
    final memory = SongVolumes(prefs: prefs);
    await memory.load();
    expect(memory.of(1), .3);
    memory.remember(1, 0);
    memory.remember(2, .7);
    await memory.flush();
    final reopened = SongVolumes(prefs: SharedPreferencesAsync());
    await reopened.load();
    expect((reopened.of(1), reopened.of(2)), (.3, .7));
  });
}
