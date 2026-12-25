import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show Value, InsertMode;
import 'package:path/path.dart' as p;

import '../../../core/db/app_database.dart';
import '../../library/data/library_repository.dart';
import '../../library/data/library_scanner.dart';
import '../../library/domain/track.dart';
import '../../online/application/file_transfers.dart';
import '../../online/application/import_file_check.dart';
import '../../playlists/data/playlist_repository.dart';
import '../domain/track_matching.dart';

typedef SyncList = ({String name, List<int> songs});
typedef SyncProgress = void Function(int done, int total);
typedef ReceiveAudio = Stream<List<int>> Function(int index);

class SyncNoSpace implements Exception {
  const SyncNoSpace();
}

/// References are indices into a portable catalog. No database IDs, paths,
/// service tokens, or profile settings are exchanged.
class LibrarySnapshot {
  LibrarySnapshot(this.tracks, this.favorites, this.playlists, this.audio);
  final List<TrackRef> tracks;
  final Set<int> favorites;
  final List<SyncList> playlists;
  final Map<int, SyncAudio> audio;
  static const maxBytes = 16 * 1024 * 1024;
  static const filename = 'prism-sync.json';

  String encode() {
    final json = jsonEncode({
      'format': 'prism-sync',
      'version': 1,
      'tracks': [for (final t in tracks) t.toJson()],
      'favorites': favorites.toList(),
      'lists': [
        for (final pl in playlists) {'name': pl.name, 'songs': pl.songs},
      ],
      'files': [
        for (final e in audio.entries)
          {'index': e.key, 'sha256': e.value.sha256Hex, 'name': e.value.name, 'size': e.value.size},
      ],
    });
    if (utf8.encode(json).length > maxBytes) throw const FormatException();
    return json;
  }

  static LibrarySnapshot decode(List<int> bytes, {Directory? root, ReceiveAudio? receive}) {
    if (bytes.length > maxBytes) throw const FormatException();
    final json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    if (json['format'] != 'prism-sync' || json['version'] != 1) throw const FormatException();
    final raw = json['tracks'] as List;
    if (raw.length > 100000 || (json['lists'] as List).length > 5000) throw const FormatException();
    final tracks = [for (final entry in raw) TrackRef.fromJson(entry as Map<String, dynamic>)];
    for (final r in tracks) {
      if (r.title.length > 4096 ||
          r.artist.length > 4096 ||
          r.uri.length > 256 ||
          !RegExp(r'^h:[0-9a-f]{32}$').hasMatch(r.uri) ||
          r.durationMs < 0) {
        throw const FormatException();
      }
    }
    int index(Object? i) {
      if (i is! int || i < 0 || i >= tracks.length) throw const FormatException();
      return i;
    }

    final favorites = {for (final id in json['favorites'] as List) index(id)};
    final playlists = <SyncList>[];
    var entries = 0;
    for (final item in json['lists'] as List) {
      final name = (item['name'] as String).trim();
      final ids = item['songs'] as List;
      entries += ids.length;
      if (name.isEmpty || name.length > 200 || entries > 300000) throw const FormatException();
      playlists.add((name: name, songs: ids.map(index).toList()));
    }
    final audio = <int, SyncAudio>{};
    if (root != null || receive != null) {
      for (final file in json['files'] as List) {
        final id = index(file['index']);
        if (audio.containsKey(id)) throw const FormatException();
        audio[id] = SyncAudio(
          root,
          file['sha256'] as String,
          file['name'] as String,
          file['size'] as int,
          receive: receive == null ? null : () => receive(id),
        );
      }
    }
    return LibrarySnapshot(tracks, favorites, playlists, audio);
  }
}

/// One directory per content hash. Never follow manifest paths or symlinks.
class SyncAudio implements AudioFileSource, VerifiedAudio {
  SyncAudio(this.root, this.sha256Hex, this.name, this.size, {this.original, this.receive}) {
    if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(sha256Hex) ||
        name.length > 240 ||
        p.windows.basename(name) != name ||
        name.contains(':') ||
        name.contains('\u0000') ||
        !isSupportedAudioFile(name) ||
        size <= 0 ||
        size > 64 * 1024 * 1024 * 1024 ||
        [root, original, receive].where((v) => v != null).length != 1) {
      throw const FormatException();
    }
  }
  final Directory? root;
  final File? original;
  final Stream<List<int>> Function()? receive;
  @override
  final String sha256Hex;
  @override
  final String name;
  final int size;
  File get file => original ?? File(p.join(root!.path, 'PrismAudio', sha256Hex, name));
  @override
  Future<int> length() async {
    if (receive != null) return size;
    if (original != null) return original!.length();
    final actual = await file.resolveSymbolicLinks();
    if (!p.isWithin(await root!.resolveSymbolicLinks(), actual) || await file.length() != size) {
      throw const FormatException();
    }
    return size;
  }

  @override
  Stream<List<int>> open() => receive?.call() ?? file.openRead();
}

class SyncReport {
  int songs = 0, favorites = 0, playlists = 0, missing = 0, conflicts = 0;
  final toCopy = <SyncAudio>[];
  int get bytes => toCopy.fold<int>(0, (sum, t) => sum + t.size);
}

class LibrarySync {
  LibrarySync(this.db, {this.freeSpace = availableSpace})
    : library = LibraryRepository(db),
      lists = PlaylistRepository(db);
  final AppDatabase db;
  final Future<int> Function(Directory) freeSpace;
  final LibraryRepository library;
  final PlaylistRepository lists;

  Future<LibrarySnapshot> snapshot({
    Directory? withAudio,
    bool shareAudio = false,
    SyncProgress? progress,
    bool Function()? cancelled,
  }) async {
    final local = await library.watchTracks().first;
    final positions = {for (var n = 0; n < local.length; n++) local[n].id: n};
    final fav = {for (final id in await library.watchFavoriteIds().first) ?positions[id]};
    final playlists = <SyncList>[];
    for (final list in await lists.watchPlaylists().first) {
      final items = await lists.watchItems(list.id).first;
      final songs = [for (final item in items) ?positions[item.track.id]];
      if (songs.isNotEmpty || items.isEmpty) playlists.add((name: list.name, songs: songs));
    }
    final audio = <int, SyncAudio>{};
    if (withAudio != null || shareAudio) {
      final root = await withAudio?.resolveSymbolicLinks();
      for (var i = 0; i < local.length; i++) {
        if (cancelled?.call() == true) throw const FormatException();
        progress?.call(i, local.length);
        final track = local[i];
        if (track.sourceId != 'local' || !isSupportedAudioFile(track.uri)) continue;
        final src = File(track.uri);
        if (!await src.exists()) continue;
        final hash = (await sha256.bind(src.openRead()).first).toString();
        if (withAudio == null || root == null) {
          audio[i] = SyncAudio(null, hash, p.basename(track.uri), await src.length(), original: src);
          continue;
        }
        final item = SyncAudio(withAudio, hash, p.basename(track.uri), await src.length());
        final target = item.file;
        if (await target.exists()) {
          await item.length();
          if ((await sha256.bind(target.openRead()).first).toString() != hash) throw const FormatException();
        } else {
          final top = target.parent.parent;
          await top.create();
          if (!p.isWithin(root, await top.resolveSymbolicLinks())) throw const FormatException();
          await target.parent.create();
          if (!p.isWithin(root, await target.parent.resolveSymbolicLinks())) throw const FormatException();
          final staging = await target.parent.createTemp('part-');
          final part = File(p.join(staging.path, 'copy.part'));
          try {
            await src.copy(part.path);
            if ((await sha256.bind(part.openRead()).first).toString() != hash || await target.exists()) {
              throw const FormatException();
            }
            await part.rename(target.path);
          } finally {
            if (await part.exists()) await part.delete();
            await staging.delete();
          }
        }
        audio[i] = item;
      }
    }
    if (shareAudio || withAudio != null) progress?.call(local.length, local.length);
    return LibrarySnapshot(local.map(TrackRef.shared).toList(), fav, playlists, audio);
  }

  /// Preview and apply run the same merge against fresh database state.
  /// Preserve local order and multiplicity, appending only extra occurrences.
  Future<SyncReport> merge(LibrarySnapshot source, {bool apply = false}) => db.transaction(() async {
    final report = SyncReport();
    final local = await library.watchTracks().first;
    final matcher = TrackMatcher(local);
    // The receiving scanner can read different tags from the file than
    // the sending device's edited title. Recognize verified copies across
    // restarts, including a retry after an interrupted import.
    final pattern = RegExp(r'^audio-([a-f0-9]{32})-');
    final imported = <String, Track>{};
    if (source.audio.isNotEmpty) {
      for (final t in local) {
        final digest = pattern.firstMatch(p.basename(p.dirname(t.uri)))?.group(1);
        if (digest != null) imported[digest] = t;
      }
    }
    final ids = <int, int>{};
    final hashes = <String>{};
    for (var i = 0; i < source.tracks.length; i++) {
      final audio = source.audio[i];
      final matched = imported[audio?.sha256Hex.substring(0, 32)] ?? matcher.match(source.tracks[i], matchPath: false);
      if (matched == null) {
        report.missing++;
        if (audio != null && hashes.add(audio.sha256Hex)) report.toCopy.add(audio);
      } else {
        ids[i] = matched.id;
      }
    }
    final existing = await library.watchFavoriteIds().first;
    final add = {for (final i in source.favorites) ?ids[i]}..removeAll(existing);
    report.favorites = add.length;
    if (apply) {
      await db.batch((b) {
        for (final id in add) {
          b.insert(db.favorites, FavoritesCompanion.insert(trackId: Value(id)), mode: InsertMode.insertOrIgnore);
        }
      });
    }
    final targets = <String, List<int>>{};
    for (final list in await lists.watchPlaylists().first) {
      (targets[list.name] ??= []).add(list.id);
    }
    final incoming = <String, int>{};
    for (final pl in source.playlists) {
      incoming[pl.name] = (incoming[pl.name] ?? 0) + 1;
    }
    for (final pl in source.playlists) {
      final choices = targets[pl.name] ?? const [];
      if (choices.length > 1 || incoming[pl.name]! > 1) {
        report.conflicts++;
        continue;
      }
      final id = choices.firstOrNull;
      final counts = <int, int>{};
      if (id != null) {
        for (final row in await lists.watchItems(id).first) {
          counts[row.track.id] = (counts[row.track.id] ?? 0) + 1;
        }
      }
      final append = <int>[];
      for (final index in pl.songs) {
        final song = ids[index];
        if (song == null) continue;
        final n = counts[song] ?? 0;
        if (n > 0) {
          counts[song] = n - 1;
        } else {
          append.add(song);
        }
      }
      if (append.isEmpty && (id != null || pl.songs.isNotEmpty)) continue;
      report.songs += append.length;
      report.playlists++;
      if (apply) await lists.addTracks(id ?? await lists.create(pl.name), append);
    }
    return report;
  });

  /// Copies are indexed before the atomic metadata merge. An interrupted
  /// transfer leaves complete, playable files and a repeatable merge.
  Future<SyncReport> importAudio(
    LibrarySnapshot source,
    Directory base,
    ImportFileCheck check,
    Future<void> Function(List<String>) index,
    SyncProgress progress,
    bool Function() cancelled,
  ) async {
    final report = await merge(source);
    if (report.toCopy.isNotEmpty) {
      await base.create(recursive: true);
      if (await freeSpace(base) < report.bytes + 1024 * 1024) throw const SyncNoSpace();
    }
    final batch = <String>[];
    var done = 0;
    Future<void> flush() async {
      if (batch.isEmpty) return;
      final paths = batch.toList();
      batch.clear();
      await index(paths);
      for (final path in paths) {
        if (await library.trackByUri(path) == null) throw const FormatException();
      }
    }

    try {
      for (final t in report.toCopy) {
        if (cancelled()) throw const FormatException();
        progress(done, report.toCopy.length);
        final task = FileTransfer(t);
        await task.copy(base, freeSpace, () {
          if (cancelled()) task.cancelled = true;
        }, check: check);
        if (task.saved == null) throw const FormatException();
        batch.add(task.saved!.path);
        done++;
        if (batch.length >= 32) await flush();
      }
    } finally {
      await flush();
    }
    if (cancelled()) throw const FormatException();
    progress(done, report.toCopy.length);
    return merge(source, apply: true);
  }
}
