@Tags(['audio'])
library;

import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:prism/core/ffmpeg/ffmpeg_runner.dart';
import 'package:prism/features/library/data/audio_metadata_tag_reader.dart';
import 'package:prism/features/library/data/library_repository.dart';
import 'package:prism/features/library/data/library_scanner.dart';
import 'package:prism/features/online/application/import_file_check.dart';
import 'package:prism/features/tools/data/sync_engine.dart';

import '../sync_engine_test.dart' show TestSyncPair;

void main() {
  final exe = p.absolute('windows/third_party/ffmpeg/ffmpeg.exe');
  test('both devices can decode the other device’s recording after TLS sync and a full restart', () async {
    final ffmpeg = ProcessFfmpegRunner(exe);
    final check = ImportFileCheck(ffmpeg: ffmpeg);
    final pair = TestSyncPair(check: check);
    await pair.start();
    final digests = <String, Digest>{};
    Future<void> tone(SyncEngine side, String name, int hz, String ext) async {
      final source = File(p.join(side.support.path, '$name.$ext'));
      final generated = await ffmpeg.run([
        '-f',
        'lavfi',
        '-i',
        'sine=frequency=$hz:duration=5',
        '-metadata',
        'title=$name',
        '-metadata',
        'artist=Тест',
        if (ext == 'mp3') ...['-b:a', '128k'],
        '-y',
        source.path,
      ]);
      expect(generated.ok, isTrue, reason: generated.tail);
      digests[name] = await sha256.bind(source.openRead()).first;
      final repo = LibraryRepository(side.db);
      await LibraryScanner(
        repository: repo,
        tagReader: AudioMetadataTagReader(),
        artworkDir: side.support,
      ).scanFiles([source.path]).drain<void>();
      final track = (await repo.watchTracks().first).single;
      expect(track.title, name);
      expect(track.durationMs, closeTo(5000, 350));
      await repo.toggleFavorite(track.id);
    }

    await tone(pair.pc, 'Один', 420, 'mp3');
    await tone(pair.phone, 'Два', 660, 'flac');
    await pair.sync();
    expect(pair.requested['phone'], hasLength(1));
    expect(pair.requested['pc'], hasLength(1));
    await pair.restart();
    await pair.sync();
    expect(pair.requested, {'pc': [], 'phone': []});
    for (final (side, incoming) in [(pair.pc, 'Два'), (pair.phone, 'Один')]) {
      final all = await LibraryRepository(side.db).watchFavoriteTracks().first;
      expect(all.map((e) => e.title), unorderedEquals(digests.keys));
      final track = all.singleWhere((song) => song.title == incoming);
      final received = File(track.uri);
      expect(p.isWithin(side.support.path, received.path), isTrue);
      expect(await sha256.bind(received.openRead()).first, digests[incoming]);
      final decoded = await check.check(received, expectedMs: 5000);
      expect(decoded.ok, isTrue, reason: decoded.reason);
      expect(decoded.durationMs, closeTo(5000, 350));
    }
  }, skip: Platform.isWindows && File(exe).existsSync() ? null : 'Requires the bundled Windows FFmpeg');
}
