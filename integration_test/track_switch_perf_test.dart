import 'dart:async';
import 'dart:developer' as dev;
import 'dart:isolate' as iso;
import 'dart:io';

import 'package:drift/drift.dart' show Value;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
// ignore: depend_on_referenced_packages
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:prism/core/db/app_database.dart';
import 'package:prism/features/library/application/library_providers.dart';
import 'package:prism/features/settings/data/settings_store.dart';
import 'package:prism/features/settings/domain/app_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:prism/features/player/application/player_providers.dart';
import 'package:prism/main.dart' as app;
import 'package:vm_service/vm_service.dart' as vm;
import 'package:vm_service/vm_service_io.dart';

import '../test/support/wav.dart';

class _FixturePaths extends PathProviderPlatform {
  _FixturePaths(this.path);
  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;

  @override
  Future<String?> getTemporaryPath() async => path;

  @override
  Future<String?> getApplicationCachePath() async => path;
}

Future<double?> _processCpuMs() async {
  if (!Platform.isWindows) return null;
  final result = await Process.run('powershell.exe', [
    '-NoProfile',
    '-NonInteractive',
    '-Command',
    '(Get-Process -Id $pid).TotalProcessorTime.TotalMilliseconds.ToString([Globalization.CultureInfo]::InvariantCulture)',
  ]);
  return result.exitCode == 0 ? double.tryParse((result.stdout as String).trim()) : null;
}

/// Switching songs on the real app (real library), silent. Reports how long the
/// UI thread was blocked around each switch and, for every block over 150 ms,
/// the Dart functions the CPU profiler saw most during it.
///
/// flutter drive --profile -d windows --dart-define=SKIP=40 --driver=test_driver/perf_driver.dart --target=integration_test/track_switch_perf_test.dart
/// Use --dart-define=PRISM_SYNTHETIC_SWITCH=true for an isolated pair of
/// runs on generated WAVs, with and without manual smoothing.
/// SKIP moves that far into the queue first: songs played before are cached
/// (lyrics, spectrum, covers) and hide first-play costs.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  Future<void> wait(WidgetTester tester, int ms) async {
    final end = DateTime.now().add(Duration(milliseconds: ms));
    while (DateTime.now().isBefore(end)) {
      await tester.pump(const Duration(milliseconds: 16));
    }
  }

  testWidgets('track switch', (tester) async {
    const synthetic = bool.fromEnvironment('PRISM_SYNTHETIC_SWITCH');
    Directory? fixture;
    if (synthetic) {
      fixture = await Directory.systemTemp.createTemp('prism_switch_perf');
      PathProviderPlatform.instance = _FixturePaths(fixture.path);
      SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
      await SettingsStore(SharedPreferencesAsync())
          .save(const AppSettings(onlineLyrics: false, discordPresence: false));
    }
    await app.main();
    await wait(tester, 6000);
    final c = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
    final player = c.read(playerControllerProvider);
    if (fixture != null) {
      final rows = <TracksCompanion>[];
      for (var i = 0; i < 12; i++) {
        final uri = '${fixture.path}/track-${i.toString().padLeft(2, '0')}.wav';
        // Silent PCM keeps the real volume envelopes and decoding in the test.
        writeWav(uri, tones([440.0 + 40 * i], seconds: 8, amplitude: 0));
        rows.add(
          TracksCompanion.insert(
            uri: uri,
            folder: fixture.path,
            title: 'Switch test $i',
            durationMs: const Value(8000),
          ),
        );
      }
      final repo = c.read(libraryRepositoryProvider);
      await repo.upsertTracks(rows);
      final tracks = await repo.watchTracks().first;
      expect(tracks, hasLength(12));

      for (final smooth in [false, true]) {
        final name = smooth ? 'switch_smooth' : 'switch_gapless';
        await player.setCrossfade(smooth ? const Duration(seconds: 3) : Duration.zero, smooth: smooth);
        await player.playTracks(tracks);
        await wait(tester, 1800);
        final cpuBefore = await _processCpuMs();
        final elapsed = Stopwatch()..start();
        final rss = <int>[ProcessInfo.currentRss];
        final switches = <int>[];
        await binding.watchPerformance(() async {
          for (var i = 1; i <= 8; i++) {
            final sw = Stopwatch()..start();
            await player.skipNext();
            switches.add(sw.elapsedMilliseconds);
            expect(player.state.trackId, tracks[i].id);
            rss.add(ProcessInfo.currentRss);
            await wait(tester, 650);
            rss.add(ProcessInfo.currentRss);
          }
        }, reportKey: name);
        final cpuAfter = await _processCpuMs();
        final cpu = cpuBefore == null || cpuAfter == null
            ? null
            : (cpuAfter - cpuBefore) * 100 / elapsed.elapsedMilliseconds;
        debugPrint(
          'SWITCH $name ms=$switches rssMiB=${rss.map((v) => (v / 1048576).round()).toList()} '
          'cpuCorePct=${cpu?.toStringAsFixed(2)} logicalCores=${Platform.numberOfProcessors}',
        );
        await player.stop();
      }
      return;
    }
    // Silent and not saved: the fade the sleep timer uses.
    await player.setFade(0);
    addTearDown(() => player.setFade(1));
    if (player.queue.tracks.length < 3) {
      debugPrint('STALL no queue to switch through');
      return;
    }
    // Put the user's place in the queue back afterwards.
    final startIndex = player.queue.index;
    final startPos = player.state.position;
    addTearDown(() async {
      await player.jumpTo(startIndex);
      await player.pause();
      await player.seek(startPos);
      await player.saveSession();
    });
    const skip = int.fromEnvironment('SKIP');
    if (skip > 0) await player.jumpTo((startIndex + skip) % player.queue.length);
    await player.play();
    await wait(tester, 2000);

    // Gaps in the event loop: a blocked UI thread shows up here even when no
    // frame was asked for. Timeline clock, to ask the profiler about them.
    final gaps = <int>[];
    final windows = <(int, int)>[];
    var last = dev.Timeline.now;
    final probe = Timer.periodic(const Duration(milliseconds: 4), (_) {
      final now = dev.Timeline.now;
      final gap = (now - last) ~/ 1000;
      if (gap > 40) gaps.add(gap);
      if (gap > 150) windows.add((last, now - last));
      last = now;
    });
    final calls = <int>[];
    await binding.watchPerformance(() async {
      for (var i = 0; i < 8; i++) {
        final sw = Stopwatch()..start();
        await player.skipNext();
        calls.add(sw.elapsedMilliseconds);
        await wait(tester, 1500);
      }
    }, reportKey: 'track_switch');
    probe.cancel();
    await player.pause();
    debugPrint('STALL next() ms: $calls');
    debugPrint('STALL event-loop gaps >40 ms: $gaps');

    final info = await dev.Service.getInfo();
    final uri = info.serverWebSocketUri;
    if (uri == null || windows.isEmpty) return;
    final service = await vmServiceConnectUri(uri.toString());
    try {
      final isolateId = dev.Service.getIsolateId(iso.Isolate.current)!;
      for (final (start, extent) in windows) {
        final s = await service.getCpuSamples(isolateId, start, extent);
        final fns = s.functions ?? const <vm.ProfileFunction>[];
        String name(int i) {
          final f = fns[i].function;
          final owner = f is vm.FuncRef ? f.owner : null;
          final cls = owner is vm.ClassRef ? '${owner.name}.' : '';
          final lib = fns[i].resolvedUrl ?? '';
          return '$cls${f is vm.FuncRef ? f.name : f?.toString() ?? '?'} (${lib.split('/').skip(lib.split('/').length > 2 ? lib.split('/').length - 2 : 0).join('/')})';
        }

        final self = <String, int>{}, incl = <String, int>{};
        for (final sample in s.samples ?? const <vm.CpuSample>[]) {
          final stack = sample.stack ?? const <int>[];
          if (stack.isEmpty) continue;
          self.update(name(stack.first), (v) => v + 1, ifAbsent: () => 1);
          for (final n in {for (final i in stack) name(i)}) {
            incl.update(n, (v) => v + 1, ifAbsent: () => 1);
          }
        }
        String top(Map<String, int> m, int n) => (m.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
            .take(n)
            .map((e) => '${e.value} ${e.key}')
            .join('\n    ');
        debugPrint(
          'STALL window ${extent ~/ 1000} ms, ${s.sampleCount} samples\n  self:\n    ${top(self, 8)}\n  inclusive:\n    ${top(incl, 25)}',
        );
      }
    } finally {
      await service.dispose();
    }
  });
}
