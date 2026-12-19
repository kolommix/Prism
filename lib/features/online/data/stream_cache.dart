import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../../library/domain/track.dart';
import '../services/music_service_module.dart';
import '../application/import_file_check.dart';
import '../../../core/ffmpeg/ffmpeg_runner.dart';

/// Offline copies of streamed songs in `<app support>/stream_cache/`.
///
/// One file per track (`<source>_<hash>.<ext>`), oldest-used files are
/// deleted when the cache grows past [limitBytes]. Downloads run one at a
/// time in the background; a failed download just leaves no file.
class StreamCache {
  StreamCache(
    this.dir, {
    this.limitBytes = 2 * 1024 * 1024 * 1024,
    this.timeout = const Duration(minutes: 4),
    ImportFileCheck? check,
  }) : _check = check ?? ImportFileCheck(ffmpeg: FfmpegRunner.forPlatform());
  final Duration timeout;
  final ImportFileCheck _check;

  final Directory dir;
  int limitBytes;

  final _queue = <(Track, MusicServiceModule, Completer<bool>)>[];
  final _pending = <String, Completer<bool>>{};
  int get pendingCount => _pending.length;
  final _inQueue = <String, Track>{};
  final _failed = <String, Track>{};
  List<Track> get pendingTracks => List.unmodifiable(_inQueue.values);
  List<Track> get failedTracks => List.unmodifiable(_failed.values);
  int get failures => _failed.length;
  bool _working = false;
  final _changes = StreamController<String>.broadcast();

  /// Emits the uri of a track whose cached state changed.
  Stream<String> get changes => _changes.stream;

  static String keyFor(String sourceId, String uri) =>
      '${sourceId}_${sha1.convert(utf8.encode(uri)).toString().substring(0, 20)}';

  String _base(Track t) => p.join(dir.path, keyFor(t.sourceId, t.uri));

  // Only fully published files affect the library. Queue progress and LRU
  // touches do not require a disk scan or a rebuild of every song row.
  final _contents = StreamController<void>.broadcast();
  static final _audioName = RegExp(
    r'^[a-z0-9_]+_[a-f0-9]{20}\.(m4a|webm|opus|mp3|ogg|aac|flac|wav|mp4)$',
    caseSensitive: false,
  );

  /// Index old copies on startup as well. Unlike fileFor(), scanning must not
  /// change last-use times. Only one scan runs at once, even during a clear.
  Stream<Set<String>> watchKeys() => Stream.multi((sink) {
    var stopped = false, running = false, dirty = false;
    Future<void> refresh() async {
      dirty = true;
      if (running) return;
      running = true;
      try {
        while (!stopped && dirty) {
          dirty = false;
          final keys = <String>{};
          try {
            if (await dir.exists()) {
              await for (final entity in dir.list(followLinks: false)) {
                if (stopped || dirty) break;
                if (entity is! File || !_audioName.hasMatch(p.basename(entity.path))) continue;
                final stat = await entity.stat();
                if (stat.type == FileSystemEntityType.file && stat.size > 0) {
                  keys.add(p.basenameWithoutExtension(entity.path));
                }
              }
            }
          } on FileSystemException {
            // Offline storage may disappear. Regular local songs stay visible.
          }
          if (!dirty && !stopped) sink.add(Set.unmodifiable(keys));
        }
      } finally {
        running = false;
      }
    }

    final sub = _contents.stream.listen((_) => unawaited(refresh()));
    sink.onCancel = () {
      stopped = true;
      return sub.cancel();
    };
    unawaited(refresh());
  });

  /// The cached file, if there is a complete one.
  Future<File?> fileFor(Track t, {bool touch = true}) async {
    if (!await dir.exists()) return null;
    final base = p.basename(_base(t));
    await for (final e in dir.list(followLinks: false)) {
      if (e is File && p.basenameWithoutExtension(e.path) == base && !e.path.endsWith('.part')) {
        // Touch so eviction keeps recently played songs.
        if (touch) unawaited(e.setLastModified(DateTime.now()).catchError((Object _) {}));
        return e;
      }
    }
    return null;
  }

  bool isDownloading(Track t) => _pending.containsKey(t.uri);

  /// Queues a download (no-op when cached or already queued).
  Future<bool> download(Track t, MusicServiceModule module) {
    final existing = _pending[t.uri];
    if (existing != null) return existing.future;
    _failed.remove(t.uri);
    _inQueue[t.uri] = t;
    final ticket = _pending[t.uri] = Completer<bool>();
    _queue.add((t, module, ticket));
    _changes.add(t.uri);
    unawaited(_pump());
    return ticket.future;
  }

  // Each attempt owns its staging directory. A late provider completion
  // cannot publish over a retry or resurrect a cache cleared by the user.
  Future<bool> _fetch(Track t, MusicServiceModule module, Completer<bool> ticket) async {
    bool active() => identical(_pending[t.uri], ticket) && !ticket.isCompleted;
    if (await fileFor(t) != null) return true;
    if (!active()) return false;
    await dir.create(recursive: true);
    final work = await dir.createTemp('pending-');
    try {
      final base = p.join(work.path, 'audio');
      final ext = await module.download(t, base);
      if (!active() || !RegExp(r'^[a-zA-Z0-9]{1,8}$').hasMatch(ext)) return false;
      final staged = File('$base.$ext');
      if (await staged.length() > limitBytes ||
          !(await _check.check(staged, expectedMs: t.durationMs)).ok ||
          !active()) {
        return false;
      }
      // One local rename is the commit point. Never yield between the
      // ownership check and publication or delete the next attempt's file.
      staged.renameSync('${_base(t)}.$ext');
      _contents.add(null);
      _pending.remove(t.uri);
      _inQueue.remove(t.uri);
      ticket.complete(true);
      return true;
    } finally {
      try {
        await work.delete(recursive: true);
      } on FileSystemException {
        /* A decoder may still hold the file. */
      }
    }
  }

  Future<void> _pump() async {
    if (_working) return;
    _working = true;
    try {
      while (_queue.isNotEmpty) {
        final (t, module, ticket) = _queue.removeAt(0);
        if (ticket.isCompleted) continue;
        var saved = false;
        try {
          saved = await Future.any([_fetch(t, module, ticket), ticket.future]).timeout(timeout, onTimeout: () => false);
        } on Object {
          saved = false;
        } finally {
          if (identical(_pending[t.uri], ticket)) {
            _pending.remove(t.uri);
            _inQueue.remove(t.uri);
          }
          if (!ticket.isCompleted) {
            if (!saved) {
              _failed[t.uri] = t;
              if (_failed.length > 100) _failed.remove(_failed.keys.first);
            }
            ticket.complete(saved);
          }
          _changes.add(t.uri);
        }
        if (saved) {
          try {
            await _evict();
          } on FileSystemException {
            /* The cache was cleared. */
          }
        }
      }
    } finally {
      _working = false;
    }
  }

  void cancelPending(Track t) {
    final ticket = _pending.remove(t.uri);
    _inQueue.remove(t.uri);
    _failed.remove(t.uri);
    if (ticket != null && !ticket.isCompleted) ticket.complete(false);
    _changes.add(t.uri);
  }

  Future<void> remove(Track t) async {
    cancelPending(t);
    final f = await fileFor(t);
    await f?.delete();
    _contents.add(null);
    _changes.add(t.uri);
  }

  Future<List<File>> _files() async => await dir.exists()
      ? [
          await for (final e in dir.list())
            if (e is File) e,
        ]
      : const [];

  Future<int> sizeBytes() async {
    var total = 0;
    for (final f in await _files()) {
      final stat = await f.stat();
      if (stat.type == FileSystemEntityType.file) total += stat.size;
    }
    return total;
  }

  Future<void> clear() async {
    for (final ticket in _pending.values) {
      if (!ticket.isCompleted) ticket.complete(false);
    }
    _pending.clear();
    _queue.clear();
    _inQueue.clear();
    _failed.clear();
    for (final f in await _files()) {
      await f.delete().catchError((Object _) => f);
    }
    _contents.add(null);
    _changes.add('');
  }

  /// Deletes least recently used files until the cache fits the limit.
  Future<void> _evict() async {
    final files = [for (final f in await _files()) (f, await f.stat())]
      ..sort((a, b) => a.$2.modified.compareTo(b.$2.modified));
    var total = files.fold<int>(0, (n, e) => n + e.$2.size);
    var changed = false;
    for (final (f, s) in files) {
      if (total <= limitBytes) break;
      try {
        await f.delete();
        total -= s.size;
        changed = true;
      } on FileSystemException {
        // A locked file still occupies space. Continue with the next oldest.
      }
    }
    if (changed) _contents.add(null);
  }
}
