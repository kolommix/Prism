import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show TableUpdate;
import 'package:path/path.dart' as p;

import '../../../core/db/app_database.dart';
import '../../online/application/file_transfers.dart';
import '../../online/application/import_file_check.dart';
import 'device_lan.dart';
import 'library_sync.dart';
import 'sync_collections.dart';
import 'sync_profile.dart';
import 'sync_records.dart';
import 'sync_tracks.dart';

class LibraryChanged implements Exception {
  const LibraryChanged();
}

typedef _Stat = ({int bytes, int modified, String digest});

Future<String> _digestFile(String path) async => (await sha256.bind(File(path).openRead()).first).toString();

// Keep large history/lyrics payloads off the player isolate. Small transfers
// avoid isolate startup. The receiver caps decoded data as well as wire bytes.
const _large = 128 * 1024;
const _maxDecoded = 128 * 1024 * 1024;

Future<(SyncFrame, Uint8List)> _encode(SyncIndex index, SyncRecords records, Map<String, int> sizes) async {
  (SyncFrame, Uint8List) encode() {
    final frame = index.frame(records);
    final bytes = utf8.encode(jsonEncode({'version': 1, 'entries': frame.encode(), 'sizes': sizes}));
    if (bytes.length > _maxDecoded) throw const FormatException();
    return (frame, bytes.length < _large ? bytes : Uint8List.fromList(gzip.encode(bytes)));
  }

  return records.length >= 200 ? Isolate.run(encode) : encode();
}

Future<(SyncFrame, Set<String>, SyncData)> _combine(SyncFrame local, Uint8List wire, bool host) async {
  final compressed = wire.isNotEmpty && wire.first == 0x1f;
  Future<(SyncFrame, Set<String>, SyncData)> merge() async {
    var bytes = wire;
    if (compressed) {
      final decoded = BytesBuilder(copy: false);
      Stream<List<int>> chunks() async* {
        for (var i = 0; i < wire.length; i += 8192) {
          yield Uint8List.sublistView(wire, i, (i + 8192).clamp(0, wire.length));
        }
      }

      await for (final part in chunks().transform(gzip.decoder)) {
        if (decoded.length + part.length > _maxDecoded) throw const FormatException();
        decoded.add(part);
      }
      bytes = decoded.takeBytes();
    }
    final body = jsonDecode(utf8.decode(bytes)) as SyncData;
    if (body['version'] != 1) throw const FormatException();
    final remote = SyncFrame.decode(body['entries'] as SyncData);
    final result = host ? SyncFrame.merge(local, remote) : SyncFrame.merge(remote, local);
    return (result, result.changesFrom(local.data), body['sizes'] as SyncData);
  }

  return compressed || local.data.length >= 200 ? Isolate.run(merge) : merge();
}

/// Only the authenticated device link has access to this endpoint. The old
/// one-way file format cannot write settings, deletions or sync bookkeeping.
class SyncEngine {
  SyncEngine(this.db, this.support, this.profile, {this.check, this.freeSpace = availableSpace});
  final AppDatabase db;
  final Directory support;
  final SyncProfile? profile;
  final ImportFileCheck? check;
  final Future<int> Function(Directory) freeSpace;
  final _files = <String, _Stat>{};
  StreamSubscription<Set<TableUpdate>>? _edits;
  int _epoch = 0;

  Future<void> stop() async {
    _epoch++;
    await _edits?.cancel();
    _edits = null;
  }

  Future<void> forget() async {
    await stop();
    _files.clear();
    await db.customStatement('DROP TABLE IF EXISTS device_sync_state');
  }

  Future<SyncIndex> _load() async {
    await db.customStatement(
      'CREATE TABLE IF NOT EXISTS device_sync_state (id INTEGER PRIMARY KEY, body TEXT NOT NULL)',
    );
    final row = await db.customSelect('SELECT body FROM device_sync_state WHERE id=1').getSingleOrNull();
    return SyncIndex(saved: row == null ? null : jsonDecode(row.read<String>('body')) as SyncData);
  }

  Future<void> _save(SyncIndex index) =>
      db.customStatement('INSERT OR REPLACE INTO device_sync_state(id,body) VALUES(1,?)', [jsonEncode(index.toJson())]);

  DeviceEndpoint endpoint({required bool host}) {
    _Round? round;
    return DeviceEndpoint(
      temp: Directory(p.join(support.path, 'sync_staging')),
      freeSpace: freeSpace,
      offer: () async {
        await stop();
        final epoch = _epoch;
        final dirty = <String>{};
        _edits = db.tableUpdates().listen((changes) => dirty.addAll(changes.map((c) => c.table)));
        final index = await _load();
        final next = round = _Round(this, index, host, dirty, epoch);
        return next.offer();
      },
      plan: (remote) {
        final current = round!;
        round = null;
        return current.plan(remote);
      },
    );
  }
}

class _Round {
  _Round(this.engine, this.index, this.host, this.dirty, this.epoch)
    : tracks = SyncTracks(engine.db, engine.support, check: engine.check),
      collections = SyncCollections(engine.db, index);
  final SyncEngine engine;
  final SyncIndex index;
  final bool host;
  final Set<String> dirty;
  final int epoch;
  final SyncTracks tracks;
  final SyncCollections collections;
  late final Map<int, String> localKeys;
  late final SyncFrame local;
  final files = <String, File>{};
  final sizes = <String, int>{};
  final seen = <String>{};

  void _active() {
    if (engine._epoch != epoch) throw const LibraryChanged();
  }

  Future<String> _file(File f) async {
    _active();
    final stat = await f.stat();
    if (stat.type != FileSystemEntityType.file ||
        stat.size <= 0 ||
        await FileSystemEntity.type(f.path, followLinks: false) != FileSystemEntityType.file) {
      throw const FormatException();
    }
    final path = f.path;
    final cached = engine._files[path];
    final time = stat.modified.microsecondsSinceEpoch;
    final String hash;
    if (cached != null && cached.bytes == stat.size && cached.modified == time) {
      hash = cached.digest;
    } else {
      hash = stat.size > 1048576 ? await Isolate.run(() => _digestFile(path)) : await _digestFile(path);
      engine._files[path] = (bytes: stat.size, modified: time, digest: hash);
    }
    seen.add(path);
    files[hash] = f;
    sizes[hash] = stat.size;
    return hash;
  }

  Future<DeviceOffer> offer() async {
    final catalog = await tracks.capture(_file, previousKeys: index.byId('track'), previousUris: index.addresses);
    localKeys = catalog.keys;
    final records = catalog.records;
    records.addAll(await engine.db.transaction(() => collections.capture(localKeys)));
    final profile = engine.profile;
    if (profile != null) records.addAll(await profile.capture(localKeys, _file));
    _active();
    engine._files.removeWhere((path, _) => !seen.contains(path));
    final (frame, bytes) = await _encode(index, records, sizes);
    local = frame;
    return DeviceOffer(bytes, files);
  }

  Future<DevicePlan> plan(Uint8List bytes) async {
    _active();
    final (result, changes, sizes) = await _combine(local, bytes, host);
    _active();
    // Replacing an audio file can change its local path. Regenerate even
    // unchanged edits, including nested merge inputs and redo operations.
    if (changes.any(
      (k) =>
          k.startsWith('track/') &&
          local.data[k] != null &&
          result.data[k] != null &&
          local.data[k]?['audio'] != result.data[k]?['audio'],
    )) {
      changes.addAll(result.data.keys.where((k) => k.startsWith('edit/')));
    }
    final missing = <String, int>{};
    final hashes = {
      for (final k in changes)
        if (k.startsWith('track/') && result.data[k] != null) ...SyncTracks.hashes(result.data[k]!),
      if (changes.contains('pref/background')) ...SyncProfile.blobs(result.data),
    };
    var total = 0;
    for (final hash in hashes) {
      if (files.containsKey(hash)) continue;
      final size = sizes[hash] as int;
      if (size <= 0 || size > 64 * 1024 * 1024 * 1024) throw const FormatException();
      total += size;
      missing[hash] = size;
    }
    // Both the verified staging file and the published copy may coexist.
    if (total > 0 && await engine.freeSpace(engine.support) < 2 * total + 1048576) throw const SyncNoSpace();
    return DevicePlan(missing, (received) async {
      _active();
      Future<File> resolve(String key) async => files[key] ?? received[key] ?? (throw const FormatException());
      final deleted = changes.where((k) => !result.data.containsKey(k)).toSet();
      final ids = await tracks.apply(
        result.data,
        localKeys,
        resolve,
        changed: changes,
        deleted: deleted,
        beforeWrite: () async {
          _active();
          // Don't replace a collection or delete its track under a local edit.
          const related = {
            'list': {'playlists', 'playlist_entries'},
            'fav': {'favorites'},
            'job': {'import_items', 'import_jobs'},
            'lyrics': {'lyrics_cache'},
            'theme': {'saved_themes'},
            'edit': {'track_edits'},
            'smart': {'smart_playlists'},
            'removed': {'removed_tracks'},
          };
          if (dirty.contains('tracks') ||
              changes.any((k) => related[k.split('/').first]?.any(dirty.contains) == true)) {
            throw const LibraryChanged();
          }
        },
        commit: (ids) async {
          await collections.apply(result.data, changes, ids);
          _active();
          if (changes.isEmpty &&
              result.versions.entries.every((e) => index.stamps[e.key]?.first == e.value) &&
              ids.entries.every((e) => index.rows[e.key] == e.value) &&
              tracks.addresses.entries.every((e) => index.addresses[e.key] == e.value)) {
            return;
          }
          index.rows.addAll(ids);
          index.addresses
            ..clear()
            ..addAll(tracks.addresses);
          // Keep the previous profile revisions until preferences have
          // actually been persisted. A failed preference write can retry.
          final dbPart = SyncFrame({
            for (final e in result.versions.entries)
              if (!e.key.startsWith('pref/')) e.key: e.value,
          }, result.data);
          index.commit(dbPart);
          await engine._save(index);
        },
      );
      _active();
      await engine.profile?.apply(result.data, ids, resolve, changed: changes);
      _active();
      if (result.versions.keys.any(
        (key) => key.startsWith('pref/') && index.stamps[key]?.first != result.versions[key],
      )) {
        index.commit(result);
        await engine._save(index);
      }
      await engine._edits?.cancel();
    });
  }
}
