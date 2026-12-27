import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;

import '../../../core/db/app_database.dart';
import '../../../core/ffmpeg/ffmpeg_runner.dart';
import '../../library/data/library_repository.dart';
import '../../library/data/search_text.dart';
import '../../library/data/trash_repository.dart';
import '../../library/domain/track.dart';
import '../../online/application/import_downloader.dart' show ImportDownloader;
import '../../online/application/import_file_check.dart';
import '../domain/track_matching.dart';

typedef _Record = Map<String, dynamic>;
typedef _Export = Future<String> Function(File file);
typedef _Resolve = Future<File> Function(String hash);

final _digest = RegExp(r'^[0-9a-f]{64}$');
final _trackKey = RegExp(r'^track/[0-9a-f]{64}$');
final _upload = RegExp(r'^(?:[A-Za-z0-9_-]{11}|audius-[A-Za-z0-9]{1,40})$');
final _savedName = RegExp(r'\[([a-zA-Z0-9_-]+)\]\.[a-zA-Z0-9]+$');
const _imageExtensions = {'.png', '.jpeg', '.jpg', '.webp', '.gif', '.bmp'};

String _hash(String value) => sha256.convert(utf8.encode(value)).toString();

String _checkedHash(Object? value) {
  if (value is! String || !_digest.hasMatch(value)) throw const FormatException();
  return value;
}

String _checkedText(Object? value) {
  if (value is! String || value.length > 16384 || value.contains('\x00')) throw const FormatException();
  return value;
}

String? syncCoverUrl(String? path) {
  if (path == null || path.length > 1024) return null;
  final uri = Uri.tryParse(path);
  if (uri == null || uri.scheme != 'https' || uri.port != 443 || uri.userInfo.isNotEmpty) return null;
  if (!const [
        '.mzstatic.com',
        '.ytimg.com',
        '.ggpht.com',
        '.dzcdn.net',
        '.scdn.co',
        '.sndcdn.com',
        '.audius.co',
        '.audius.org',
        '.yandex.net',
      ].any(uri.host.endsWith) &&
      uri.host != 'coverartarchive.org') {
    return null;
  }
  return uri.removeFragment().toString().split('?').first;
}

// Keep only the public page and service identifier, never playback URLs,
// request parameters, login details or private playlist links.
String? _page(Track song) {
  if (!const {'youtube', 'soundcloud', 'audius'}.contains(song.sourceId)) return null;
  final raw = Uri.tryParse(song.uri);
  if (raw == null || raw.scheme != 'https' || raw.userInfo.isNotEmpty || raw.port != 443) return null;
  if (song.sourceId == 'youtube' &&
      (!const {'youtube.com', 'www.youtube.com', 'music.youtube.com', 'm.youtube.com'}.contains(raw.host) ||
          raw.path != '/watch')) {
    return null;
  }
  if (song.sourceId == 'soundcloud' &&
      raw.host == 'soundcloud.com' &&
      raw.path == '/' &&
      RegExp(r'^sc=[0-9]{1,30}$').hasMatch(raw.fragment)) {
    return 'https://soundcloud.com/#${raw.fragment}';
  }
  final value = TrackRef.sharedUri(song);
  if (value.startsWith('h:') || value.length > 2048) return null;
  if (raw.pathSegments.any((s) => s.isEmpty || s == '..' || s == '.' || RegExp(r'[\\/\x00-\x1f]').hasMatch(s))) {
    return null;
  }
  return value;
}

String _remoteKey(String source, String page) =>
    'track/${_hash('$source:${source == 'youtube' ? page : Uri.parse(page).fragment}')}';

/// One capture/apply cycle for a pair of devices. Only the local sidecar
/// remembers the mapping from row IDs and paths to portable identities.
/// A content digest connects the same file on first contact. The saved
/// identity then survives moves, rewritten tags and disconnected disks.
class SyncTracks {
  SyncTracks(this.db, this.support, {ImportFileCheck? check})
    : _check = check ?? ImportFileCheck(ffmpeg: FfmpegRunner.forPlatform());

  final AppDatabase db;
  final Directory support;
  final ImportFileCheck _check;
  final _capturedAudio = <String, String>{};
  final _removed = <String, RemovedTrackRow>{};
  final _addresses = <String, String>{};
  Map<String, String> get addresses => Map.unmodifiable(_addresses);

  static Iterable<String> hashes(Map<String, dynamic> record) sync* {
    for (final field in const ['audio', 'cover', 'originalCover']) {
      if (record[field] case final value?) yield _checkedHash(value);
    }
  }

  Future<({Map<String, Map<String, dynamic>> records, Map<int, String> keys})> capture(
    Future<String> Function(File) export, {
    Map<int, String> previousKeys = const {},
    Map<String, String> previousUris = const {},
  }) async {
    _capturedAudio.clear();
    _removed.clear();
    _addresses.clear();
    final records = <String, _Record>{};
    final keys = <int, String>{};
    final rows = await (db.select(db.tracks)..orderBy([(r) => OrderingTerm.asc(r.id)])).get();
    final reserved = {for (final row in rows) ?previousKeys[row.id]};
    final counts = <String, int>{};
    for (final row in rows) {
      final local = row.sourceId == 'local';
      final song = LibraryRepository.rowToTrack(row);
      final page = local ? null : _page(song);
      if (!local && page == null) continue;
      final ext = local ? p.extension(row.uri).toLowerCase() : '';
      String? audio;
      if (local && ImportDownloader.savedExtensions.contains(ext)) {
        audio = await _offerFile(row.uri, export, minSize: ImportFileCheck.minBytes);
      }
      final address = _hash(row.uri);
      final previous = previousKeys[row.id];
      final initial = page != null ? _remoteKey(row.sourceId, page) : 'track/${audio ?? _hash('missing:$address')}';
      var key = previous ?? initial;
      // Separate intentionally duplicated files keep independent plays,
      // edits and playlist references. The blob is sent only once.
      while (records.containsKey(key) || key != previous && reserved.contains(key)) {
        final index = counts.update(initial, (i) => i + 1, ifAbsent: () => 1);
        key = 'track/${_hash('$initial:$index')}';
      }
      if (!_trackKey.hasMatch(key)) throw const FormatException();
      keys[row.id] = _addresses[address] = key;
      if (audio != null) _capturedAudio[key] = audio;
      final upload = local ? _savedName.firstMatch(p.basename(row.uri))?.group(1) : null;
      final ref = TrackRef(
        uri: page ?? 'h:${key.substring(6, 38)}',
        title: song.title,
        artist: song.artist,
        durationMs: song.durationMs,
        yt: youtubeIdOfTrack(song),
      );
      final record = records[key] = <String, dynamic>{
        'source': row.sourceId,
        'ref': ref.toJson(),
        'audio': ?audio,
        if (audio != null) 'ext': ext,
        if (upload != null && _upload.hasMatch(upload)) 'upload': upload,
        'album': row.album,
        'albumArtist': row.albumArtist,
        'genre': row.genre,
        'year': ?row.year,
        'trackNumber': ?row.trackNumber,
        'discNumber': ?row.discNumber,
        'addedAt': row.addedAt.millisecondsSinceEpoch,
        'rgTrackGain': ?row.rgTrackGain,
        'rgTrackPeak': ?row.rgTrackPeak,
        'rgAlbumGain': ?row.rgAlbumGain,
        'rgAlbumPeak': ?row.rgAlbumPeak,
        'loudnessLufs': ?row.loudnessLufs,
        'truePeakDb': ?row.truePeakDb,
        'infoCheckedMs': ?row.infoCheckedMs,
      };
      await _exportCover(record, 'cover', row.artworkPath, export);
      if (row.infoOriginal != null) {
        final old = jsonDecode(row.infoOriginal!) as _Record;
        record['original'] = _original(old);
        await _exportCover(record, 'originalCover', old['artworkPath'] as String?, export);
      }
    }
    for (final row in await db.select(db.removedTracks).get()) {
      final address = _hash(row.uri);
      var key = previousUris[address];
      // A pre-pairing exclusion has no row ID. Hash it locally if readable,
      // without ever offering the excluded file to the peer for download.
      if (key == null && ImportDownloader.savedExtensions.contains(p.extension(row.uri).toLowerCase())) {
        final digest = await _offerFile(
          row.uri,
          (file) async => (await sha256.bind(file.openRead()).first).toString(),
          minSize: ImportFileCheck.minBytes,
        );
        if (digest != null) key = 'track/$digest';
      }
      key ??= 'track/${_hash('excluded:$address')}';
      if (records.containsKey(key) || _removed.containsKey(key)) key = 'track/${_hash('excluded:$address')}';
      _addresses[address] = key;
      _removed[key] = row;
      records['removed/${key.substring(6)}'] = {
        'track': key,
        'title': row.title,
        'artist': row.artist,
        'removedAt': row.removedAt.millisecondsSinceEpoch,
      };
    }
    return (records: records, keys: keys);
  }

  static Future<bool> _regular(String path) async =>
      p.isAbsolute(path) && await FileSystemEntity.type(path, followLinks: false) == FileSystemEntityType.file;

  // A stale row or an unplugged drive must not block other library data.
  // Keep the record and offer its bytes again once the file is usable.
  static Future<String?> _offerFile(
    String path,
    _Export export, {
    int minSize = 1,
    int maxSize = 64 * 1024 * 1024 * 1024,
  }) async {
    try {
      if (!await _regular(path)) return null;
      final file = File(path);
      final length = await file.length();
      if (length < minSize || length > maxSize) return null;
      return _checkedHash(await export(file));
    } on FileSystemException {
      return null;
    }
  }

  static Future<void> _exportCover(_Record record, String field, String? path, _Export export) async {
    if (path == null) return;
    if (syncCoverUrl(path) case final url?) {
      record['${field}Url'] = url;
      return;
    }
    final ext = p.extension(path).toLowerCase();
    if (!_imageExtensions.contains(ext)) return;
    final digest = await _offerFile(path, export, maxSize: 32 * 1024 * 1024);
    if (digest == null) return;
    record[field] = digest;
    record['${field}Ext'] = ext;
  }

  static _Record _original(_Record value) => {
    for (final name in const ['title', 'artist', 'album', 'genre'])
      if (value[name] != null) name: _checkedText(value[name]),
    'year': value['year'] as int?,
  };

  /// [deleted] only contains confirmed removals since the last successful
  /// sync. Never infer one from a missing file, blob, or manifest entry.
  Future<Map<String, int>> apply(
    Map<String, Map<String, dynamic>> merged,
    Map<int, String> localKeys,
    Future<File> Function(String) resolve, {
    Set<String>? changed,
    Set<String> deleted = const {},
    Future<void> Function()? beforeWrite,
    Future<void> Function(Map<String, int> ids)? commit,
  }) async {
    final ids = {for (final e in localKeys.entries) e.value: e.key};
    final todo = {
      for (final e in merged.entries)
        if (e.key.startsWith('track/') && (changed == null || changed.contains(e.key) || !ids.containsKey(e.key)))
          e.key: e.value,
    };
    final gone = {
      for (final key in deleted)
        if (ids.containsKey(key) && !merged.containsKey(key)) key,
    };
    final exclusions = {
      for (final e in merged.entries)
        if (e.key.startsWith('removed/') && (changed == null || changed.contains(e.key)))
          'track/${_checkedHash(e.key.substring(8))}': e.value,
    };
    final restore = {
      for (final key in deleted)
        if (key.startsWith('removed/') && !merged.containsKey(key)) 'track/${_checkedHash(key.substring(8))}',
    };
    if (todo.isEmpty && gone.isEmpty && exclusions.isEmpty && restore.isEmpty) {
      if (beforeWrite != null || commit != null) {
        await db.transaction(() async {
          await beforeWrite?.call();
          await commit?.call(ids);
        });
      }
      return ids;
    }
    final rows = {for (final r in await db.select(db.tracks).get()) r.id: r};
    final matcher = TrackMatcher(rows.values.where((r) => r.sourceId != 'local').map(LibraryRepository.rowToTrack));
    final prepared = <String, TracksCompanion>{};
    for (final e in todo.entries) {
      final key = e.key;
      if (!_trackKey.hasMatch(key)) throw const FormatException();
      final record = e.value;
      final ref = TrackRef.fromJson(record['ref'] as _Record);
      final source = record['source'] as String;
      final remote = source != 'local';
      if (ref.durationMs < 0 || ref.durationMs > 0x7fffffffffffffff ~/ 1000) throw const FormatException();
      final song = Track(id: 0, sourceId: source, uri: ref.uri, title: ref.title);
      if (remote) {
        if (_page(song) != ref.uri || record['audio'] != null) throw const FormatException();
        // Never conflate different recordings just because the tags match.
        // Exact page matching also repairs a lost local mapping on a retry.
        final match = matcher.match(ref);
        if (match != null && match.sourceId == source && match.uri == ref.uri) ids[key] ??= match.id;
      } else if (ref.uri != 'h:${key.substring(6, 38)}') {
        throw const FormatException();
      }
      final old = rows[ids[key]];
      if (old != null && old.sourceId != source) throw const FormatException();
      String uri;
      var missing = false;
      if (remote) {
        uri = old?.uri ?? ref.uri;
      } else if (record['audio'] != null) {
        final hash = _checkedHash(record['audio']);
        final ext = record['ext'] as String;
        final upload = record['upload'] as String?;
        if (!ImportDownloader.savedExtensions.contains(ext) || upload != null && !_upload.hasMatch(upload)) {
          throw const FormatException();
        }
        final original = old?.uri ?? _removed[key]?.uri;
        if (original != null &&
            await _regular(original) &&
            (_capturedAudio[key] ?? (await sha256.bind(File(original).openRead()).first).toString()) == hash) {
          uri = original;
        } else {
          final suffix = upload == null ? '' : ' [$upload]';
          uri = await _publish(
            upload == null ? 'my_music' : 'imported_music',
            'sync-${_hash('$key:$hash')}$suffix$ext',
            hash,
            resolve,
            duration: ref.durationMs,
          );
        }
      } else {
        // Keep a disconnected library entry (including its playlists and
        // history) until the real file reappears. Never use a peer's path.
        uri = old?.uri ?? p.join(support.path, 'my_music', 'missing-${key.substring(6)}');
        missing = old == null || old.fileMissing;
      }
      final cover = await _importCover(record, 'cover', resolve);
      String? original;
      if (record['original'] case final _Record oldTags) {
        original = jsonEncode({
          ..._original(oldTags),
          'artworkPath': await _importCover(record, 'originalCover', resolve),
        });
      }
      final album = _checkedText(record['album']);
      final albumArtist = _checkedText(record['albumArtist']);
      final changedFile = !remote && !missing && (old?.uri != uri || old?.fileMissing == true);
      final stat = changedFile ? await File(uri).stat() : null;
      prepared[key] = TracksCompanion.insert(
        uri: uri,
        sourceId: Value(source),
        folder: remote ? '' : p.dirname(uri),
        title: _checkedText(ref.title),
        artist: Value(_checkedText(ref.artist)),
        album: Value(album),
        albumArtist: Value(albumArtist),
        genre: Value(_checkedText(record['genre'])),
        year: Value(record['year'] as int?),
        trackNumber: Value(record['trackNumber'] as int?),
        discNumber: Value(record['discNumber'] as int?),
        durationMs: Value(ref.durationMs),
        artworkPath: Value(cover),
        addedAt: Value(DateTime.fromMillisecondsSinceEpoch(record['addedAt'] as int)),
        fileMissing: Value(missing),
        fileSize: stat == null ? const Value.absent() : Value(stat.size),
        modifiedMs: stat == null ? const Value.absent() : Value(stat.modified.millisecondsSinceEpoch),
        fileIdentity: changedFile ? const Value(null) : const Value.absent(),
        searchText: Value(
          buildSearchText(title: ref.title, artist: ref.artist, album: album, albumArtist: albumArtist),
        ),
        rgTrackGain: Value((record['rgTrackGain'] as num?)?.toDouble()),
        rgTrackPeak: Value((record['rgTrackPeak'] as num?)?.toDouble()),
        rgAlbumGain: Value((record['rgAlbumGain'] as num?)?.toDouble()),
        rgAlbumPeak: Value((record['rgAlbumPeak'] as num?)?.toDouble()),
        loudnessLufs: Value((record['loudnessLufs'] as num?)?.toDouble()),
        truePeakDb: Value((record['truePeakDb'] as num?)?.toDouble()),
        infoCheckedMs: Value(record['infoCheckedMs'] as int?),
        infoOriginal: Value(original),
      );
    }

    await db.transaction(() async {
      await beforeWrite?.call();
      final trash = TrashRepository(db);
      final recovered = <String, int>{};
      for (final key in {...restore, ...prepared.keys}) {
        final row = _removed[key];
        if (row == null) continue;
        if (prepared.containsKey(key)) {
          final id = await trash.takeTrackForSync(row.uri);
          if (id != null && !rows.containsKey(id)) recovered[key] = id;
        }
        await (db.delete(db.removedTracks)..where((t) => t.uri.equals(row.uri))).go();
        _addresses.remove(_hash(row.uri));
      }
      for (final key in {...gone, ...exclusions.keys}) {
        if (merged.containsKey(key)) continue;
        final record = exclusions[key];
        if (record != null && record['track'] != key) throw const FormatException();
        final old = rows[ids[key]];
        final uri = old?.uri ?? _removed[key]?.uri ?? p.join(support.path, 'my_music', 'removed-${key.substring(6)}');
        await db
            .into(db.removedTracks)
            .insertOnConflictUpdate(
              RemovedTracksCompanion.insert(
                uri: uri,
                title: Value(_checkedText(record?['title'] ?? old?.title ?? '')),
                artist: Value(_checkedText(record?['artist'] ?? old?.artist ?? '')),
                removedAt: record == null
                    ? const Value.absent()
                    : Value(DateTime.fromMillisecondsSinceEpoch(record['removedAt'] as int)),
                fileIdentity: Value(old?.fileIdentity ?? _removed[key]?.fileIdentity),
              ),
            );
        _addresses[_hash(uri)] = key;
        if (old != null && gone.contains(key)) {
          await trash.saveTrack(old);
          await (db.delete(db.tracks)..where((t) => t.id.equals(old.id))).go();
          ids.remove(key);
        }
      }
      for (final e in prepared.entries) {
        final old = rows[ids[e.key]];
        if (old == null) {
          final id = recovered[e.key];
          ids[e.key] = await db.into(db.tracks).insert(id == null ? e.value : e.value.copyWith(id: Value(id)));
        } else {
          final count = await (db.update(
            db.tracks,
          )..where((t) => t.id.equals(old.id) & t.uri.equals(old.uri))).write(e.value);
          if (count != 1) throw const FormatException();
          _addresses.remove(_hash(old.uri));
        }
        _addresses[_hash(e.value.uri.value)] = e.key;
      }
      await commit?.call(ids);
    });
    return ids;
  }

  Future<String?> _importCover(_Record record, String field, _Resolve resolve) async {
    if (record[field] == null) {
      final url = record['${field}Url'] as String?;
      if (url != syncCoverUrl(url)) throw const FormatException();
      return url;
    }
    final hash = _checkedHash(record[field]);
    final ext = record['${field}Ext'] as String;
    if (!_imageExtensions.contains(ext)) throw const FormatException();
    return _publish('artwork', 'sync-$hash$ext', hash, resolve);
  }

  /// Build filenames from verified identifiers only. Verify the copied
  /// bytes before publication, including on retries after interruption.
  Future<String> _publish(String folder, String name, String hash, _Resolve resolve, {int? duration}) async {
    final dir = Directory(p.join(support.path, folder));
    await dir.create(recursive: true);
    if (!p.isWithin(await support.resolveSymbolicLinks(), await dir.resolveSymbolicLinks())) {
      throw const FormatException();
    }
    final target = File(p.join(dir.path, name));
    final type = await FileSystemEntity.type(target.path, followLinks: false);
    if (type == FileSystemEntityType.file && (await sha256.bind(target.openRead()).first).toString() == hash) {
      return target.path;
    }
    if (type != FileSystemEntityType.notFound) throw const FormatException();
    final source = await resolve(hash);
    if (duration == null && await source.length() > 32 * 1024 * 1024) throw const FormatException();
    final staging = await dir.createTemp('.sync-');
    final part = File(p.join(staging.path, 'copy.part'));
    try {
      await source.copy(part.path);
      if ((await sha256.bind(part.openRead()).first).toString() != hash) throw const FormatException();
      if (duration != null && !(await _check.checkTransfer(part, name, expectedMs: duration)).ok) {
        throw const FormatException();
      }
      if (await FileSystemEntity.type(target.path, followLinks: false) != FileSystemEntityType.notFound) {
        throw const FormatException();
      }
      return part.renameSync(target.path).path;
    } finally {
      if (await part.exists()) await part.delete();
      await staging.delete();
    }
  }
}
