import 'dart:io';

import 'package:prism/core/db/app_database.dart';
import 'package:prism/features/library/domain/track.dart';
import 'package:prism/features/online/data/import_repository.dart';
import 'package:prism/features/online/data/remote_track_store.dart';
import 'package:prism/features/online/data/stream_cache.dart';
import 'package:prism/features/online/domain/external_track.dart';

/// Synthetic library. The files only model already-published entries in the
/// index. Real decoding is exercised in platform/offline_playback_audio_test.
Future<({int job, int playlist, List<Track> songs})> offlinePhotoFixture(AppDatabase db, StreamCache cache) async {
  final repo = ImportRepository(db);
  const names = [
    'Шорох',
    'Следы на песке',
    'Ранний рейс',
    'Полночь',
    'По течению',
    'Новый день',
    'После полуночи',
    'Маяк',
  ];
  final id = await repo.createJob(
    ImportedList(
      name: 'С фото, 18 декабря',
      origin: OnlineService.file,
      tracks: [
        for (final name in names) ExternalTrack(service: OnlineService.file, title: name, artists: const ['Волны']),
      ],
    ),
  );
  final items = await repo.watchItems(id).first;
  final songs = await RemoteTrackStore(db).ensureAll([
    for (var i = 0; i < 6; i++)
      Track(
        id: 0,
        sourceId: 'youtube',
        uri: 'https://www.youtube.com/watch?v=fixture000$i',
        title: names[i],
        artist: 'Волны',
        album: 'В пути',
        durationMs: 157000 + 13700 * i,
      ),
  ]);
  await cache.dir.create(recursive: true);
  for (var i = 0; i < items.length; i++) {
    final song = i < songs.length ? songs[i] : null;
    await repo.saveMatch(items[i].id, trackId: song?.id, confidence: song == null ? 0.0 : 0.99, source: song?.sourceId);
    if (song != null && i < 5) {
      await File('${cache.dir.path}/${StreamCache.keyFor(song.sourceId, song.uri)}.m4a')
          .writeAsBytes(List.filled(20000, 1));
    }
  }
  final playlist = await repo.writePlaylist(id);
  return (job: id, playlist: playlist!, songs: songs);
}
