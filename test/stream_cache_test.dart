import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:prism/features/library/domain/track.dart';
import 'package:prism/features/online/application/import_file_check.dart';
import 'package:prism/features/online/data/stream_cache.dart';
import 'package:prism/features/online/domain/external_track.dart';
import 'package:prism/features/online/services/music_service_module.dart';

class _Source extends MusicServiceModule {
  final gate = Completer<void>();
  final started = Completer<void>();
  final completed = Completer<void>();
  final called = <int>[];
  @override
  OnlineService get service => OnlineService.file;
  @override
  Set<ModuleFeature> get features => {};
  @override
  Future<String> download(Track track, String base) async {
    called.add(track.id);
    if (track.id == 3 && !started.isCompleted) {
      started.complete();
      await gate.future;
      await File('$base.mp3').writeAsBytes(List.filled(20000, 8));
      completed.complete();
      return 'mp3';
    }
    await File('$base.mp3').writeAsBytes(List.filled(track.id == 5 ? 10 : 20000, 7));
    return 'mp3';
  }
}

void main() {
  late Directory dir;
  late StreamCache cache;
  late _Source source;
  Track song(int n) => Track(id: n, uri: 'song-$n', title: 'Song $n', sourceId: 'fake');
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('prism_cache_');
    cache = StreamCache(dir, timeout: const Duration(seconds: 1), check: const ImportFileCheck());
    source = _Source();
  });
  tearDown(() async {
    if (source.started.isCompleted) {
      if (!source.gate.isCompleted) source.gate.complete();
      await source.completed.future;
      for (var i = 0; i < 100 && dir.listSync().whereType<Directory>().isNotEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    }
    await dir.delete(recursive: true);
  });
  test('two successes, stalled third, valid fourth, truncated fifth, retry and late result', () async {
    final results = await Future.wait([for (var i = 1; i <= 5; i++) cache.download(song(i), source)]);
    expect(results, [true, true, false, true, false]);
    expect(cache.failures, 2);
    expect(cache.failedTracks.map((t) => t.id), [3, 5]);
    expect(cache.pendingCount, 0);
    expect(await cache.fileFor(song(5)), isNull);
    expect(await cache.download(song(3), source), isTrue);
    expect(cache.failedTracks.map((t) => t.id), [5]);
    source.gate.complete();
    await source.completed.future;
    expect((await (await cache.fileFor(song(3)))!.readAsBytes()).first, 7);
    expect(await cache.sizeBytes(), 80000);
  });

  test('cancel one active item without deleting other files or blocking the next item', () async {
    final one = cache.download(song(1), source);
    final stalled = cache.download(song(3), source);
    final next = cache.download(song(4), source);
    await source.started.future;
    expect(cache.pendingTracks.map((t) => t.id), [3, 4]);
    cache.cancelPending(song(3));
    expect(await Future.wait([one, stalled, next]), [true, false, true]);
    expect(cache.failedTracks, isEmpty);
    expect(await cache.fileFor(song(1)), isNotNull);
    expect(await cache.fileFor(song(4)), isNotNull);
  });
  test('same-song requests join and clear cancels queued and running saves', () async {
    final first = cache.download(song(3), source);
    final second = cache.download(song(3), source);
    final fourth = cache.download(song(4), source);
    await source.started.future;
    expect(cache.pendingCount, 2);
    await cache.clear();
    expect(await Future.wait([first, second, fourth]), [false, false, false]);
    expect(source.called, [3]);
    source.gate.complete();
    await source.completed.future;
    expect(await cache.fileFor(song(3)), isNull);
  });
}
