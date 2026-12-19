@Tags(['audio'])
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:prism/core/ffmpeg/ffmpeg_runner.dart';
import 'package:prism/features/online/application/import_file_check.dart';
import 'package:prism/features/online/application/online_hub.dart';
import 'package:prism/features/online/data/stream_cache.dart';
import 'package:prism/features/online/domain/external_track.dart';
import 'package:prism/features/online/services/youtube/youtube_backend.dart';
import 'package:prism/features/online/services/youtube/youtube_module.dart';

// Use the production track source and module. Only the network and account
// configuration are substituted. Each recording is a locally generated tone.
class _AudioCatalog extends YoutubeBackend {
  _AudioCatalog(this.audio);
  final File audio;
  final lateThird = Completer<void>();
  final done = Completer<void>();
  final calls = <String>[];
  @override
  String get name => 'fixture';
  @override
  bool get canStream => true;
  @override
  Future<YtAudioStream> audioStream(String id, {bool refresh = false}) async =>
      YtAudioStream(
        url: Uri.https('fixture.invalid', id),
        container: 'mp4',
        length: await audio.length(),
        mimeType: 'audio/mp4',
      );
  @override
  Future<String> download(String id, String pathWithoutExt) async {
    calls.add(id);
    if (id.endsWith('3') && calls.length == 3) {
      await lateThird.future;
      try {
        await File('$pathWithoutExt.m4a').writeAsBytes([1, 2]);
      } finally {
        done.complete();
      }
    } else {
      await audio.copy('$pathWithoutExt.m4a');
    }
    return 'm4a';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Session implements OnlineHub {
  _Session(this.cache, this.youtube);
  @override
  final StreamCache cache;
  final YoutubeModule? youtube;
  @override
  OnlineFlags flags = const OnlineFlags(offlineCache: true);
  @override
  YoutubeModule? module(OnlineService service) => youtube;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final exe = p.absolute('windows/third_party/ffmpeg/ffmpeg.exe');
  test(
    'offline playback after two saves, a stalled third copy, retry and restart',
    () async {
      final root = await Directory.systemTemp.createTemp('prism_player_cache_');
      addTearDown(() => root.delete(recursive: true));
      final sample = File(p.join(root.path, 'Эфир.m4a'));
      final ff = ProcessFfmpegRunner(exe);
      final result = await ff.run([
        '-f',
        'lavfi',
        '-i',
        'sine=frequency=440:duration=6',
        '-c:a',
        'aac',
        '-b:a',
        '128k',
        '-y',
        sample.path,
      ]);
      expect(result.ok, isTrue, reason: result.tail);
      final check = ImportFileCheck(ffmpeg: ff);
      final dir = Directory(p.join(root.path, 'cache'));
      final cache = StreamCache(
        dir,
        timeout: const Duration(seconds: 3),
        check: check,
      );
      final backend = _AudioCatalog(sample);
      final service = YoutubeModule(catalog: backend, streamer: backend);
      final player = RemoteTrackSource(
        _Session(cache, service),
        OnlineService.youtube,
        youtubeSourceId,
      );
      final songs = List.generate(
        6,
        (i) => YoutubeModule.trackFromVideo(
          YtVideo(
            id: 'TestAudio0${i + 1}',
            title: 'Песня ${i + 1}',
            channel: 'Пример',
            durationMs: 6000,
          ),
        ).copyWith(id: i + 1),
      );
      for (final song in songs) {
        expect((await player.resolvePlaybackUri(song)).host, 'fixture.invalid');
      }
      // Joining the last ticket also waits for all earlier queue entries.
      expect(await cache.download(songs.last, service), isTrue);
      expect(cache.failedTracks, [songs[2]]);
      expect(backend.calls, [for (var i = 1; i <= 6; i++) 'TestAudio0$i']);
      expect(await cache.download(songs[2], service), isTrue);
      backend.lateThird.complete();
      await backend.done.future;
      await sample.delete();
      service.dispose();
      final offline = RemoteTrackSource(
        _Session(StreamCache(dir, check: check), null),
        OnlineService.youtube,
        youtubeSourceId,
      );
      for (final song in songs) {
        final resolved = await offline.resolvePlaybackUri(song);
        expect(resolved.isScheme('file'), isTrue);
        expect(await offline.playbackHeaders(song), isEmpty);
        expect(
          (await check.check(
            File.fromUri(resolved),
            expectedMs: song.durationMs,
          )).ok,
          isTrue,
        );
      }
      expect(cache.failures, 0);
      expect(cache.pendingCount, 0);
    },
    skip: Platform.isWindows && File(exe).existsSync()
        ? null
        : 'Windows plus bundled FFmpeg required',
  );
}
