@Tags(['audio'])
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:prism/core/db/app_database.dart';
import 'package:prism/core/ffmpeg/ffmpeg_runner.dart';
import 'package:prism/features/library/data/audio_metadata_tag_reader.dart';
import 'package:prism/features/library/data/library_scanner.dart';
import 'package:prism/features/online/application/file_transfers.dart';
import 'package:prism/features/online/application/import_file_check.dart';
import 'package:prism/features/online/data/oauth.dart';
import 'package:prism/features/online/data/online_config.dart';
import 'package:prism/features/online/data/yandex_disk.dart';
import 'package:prism/features/tools/data/lan_sync.dart';
import 'package:prism/features/tools/data/library_sync.dart';

void main() {
  final exe = p.absolute('windows/third_party/ffmpeg/ffmpeg.exe');
  test('Disk to library to TLS to second scanner, including a real decoder and Cyrillic tags', () async {
    final root = await Directory.systemTemp.createTemp('prism_music_pair_');
    addTearDown(() => root.delete(recursive: true));
    final pc = LibrarySync(AppDatabase(NativeDatabase.memory()));
    final phone = LibrarySync(AppDatabase(NativeDatabase.memory()));
    addTearDown(pc.db.close);
    addTearDown(phone.db.close);
    final ff = ProcessFfmpegRunner(exe);
    final check = ImportFileCheck(ffmpeg: ff);
    final sample = File(p.join(root.path, 'Гроза.mp3'));
    final result = await ff.run([
      '-f',
      'lavfi',
      '-i',
      'sine=frequency=440:duration=5',
      '-metadata',
      'title=Гроза',
      '-metadata',
      'artist=Вечер',
      '-b:a',
      '128k',
      '-y',
      sample.path,
    ]);
    expect(result.ok, isTrue, reason: result.tail);
    final bytes = await sample.readAsBytes();
    final digest = sha256.convert(bytes).toString();
    final cloud = YandexDisk(
      const OnlineConfig(),
      MemoryTokenStore(),
      client: () => MockClient((request) async {
        if (request.url.path == '/music') return http.Response.bytes(bytes, 200);
        final body = request.url.path.endsWith('/download')
            ? {'href': 'https://downloader.disk.yandex.ru/music'}
            : {'name': 'Гроза.mp3', 'type': 'file', 'size': bytes.length, 'sha256': digest};
        return http.Response.bytes(utf8.encode(jsonEncode(body)), 200);
      }),
    );
    final file = (await cloud.list(0, publicKey: 'https://disk.yandex.ru/i/fixture')).files.single;
    final copy = FileTransfer(file);
    await copy.copy(await root.createTemp('desktop-'), availableSpace, () {}, check: check);
    await sample.delete();
    LibraryScanner scanner(LibrarySync service) => LibraryScanner(
      repository: service.library,
      tagReader: AudioMetadataTagReader(),
      artworkDir: Directory(p.join(root.path, 'art')),
    );
    await scanner(pc).scanFiles([copy.saved!.path]).drain<void>();
    final first = (await pc.library.watchTracks().first).single;
    expect((first.title, first.artist), ('Гроза', 'Вечер'));
    expect(first.durationMs, closeTo(5000, 350));
    await pc.library.toggleFavorite(first.id);
    await pc.lists.addTracks(await pc.lists.create('Лето'), [first.id, first.id]);
    final channel = await LanSender.start(InternetAddress.loopbackIPv4, await pc.snapshot(shareAudio: true), port: 0);
    addTearDown(channel.close);
    final receiver = await LanReceiver.inspect('127.0.0.1', port: channel.port, loopback: true);
    addTearDown(receiver.close);
    expect(receiver.fingerprint, channel.fingerprint);
    final data = await receiver.pair(channel.pin);
    final base = await root.createTemp('phone-');
    Future<void> index(List<String> paths) => scanner(phone).scanFiles(paths).drain<void>();
    final report = await phone.importAudio(data, base, check, index, (_, _) {}, () => false);
    expect((report.favorites, report.songs, report.missing), (1, 2, 0));
    await receiver.close();
    final second = (await phone.library.watchTracks().first).single;
    expect(second.uri, isNot(first.uri));
    expect((second.title, second.artist), ('Гроза', 'Вечер'));
    expect(sha256.convert(await File(second.uri).readAsBytes()).toString(), digest);
    await scanner(phone).scanAll().drain<void>();
    expect((await phone.library.watchTracks().first).single.uri, second.uri);
    expect((await phone.merge(data)).toCopy, isEmpty);
    expect((await phone.lists.watchPlaylists().first).single.trackCount, 2);
  }, skip: Platform.isWindows && File(exe).existsSync() ? null : 'Windows plus bundled FFmpeg required');
}
