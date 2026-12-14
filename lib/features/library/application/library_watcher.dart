import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../data/library_scanner.dart';

typedef WatchedScan = Future<void> Function({
  required List<String> roots,
  required Set<String> directories,
  required Set<String> files,
  required Set<String> retry,
  required bool Function() active,
});

/// Coalesces filesystem notifications into work for ScanController.
class LibraryWatcher with WidgetsBindingObserver {
  LibraryWatcher(this._folders, this._refresh);

  final Stream<List<String>> Function() _folders;
  final WatchedScan _refresh;
  static const _queueLimit = 2048;
  static const _watchLimit = 384;
  static const _debounce = Duration(seconds: 2);
  static const _fallbackInterval = Duration(minutes: 5);
  static const _maxAttempts = 3;

  StreamSubscription<List<String>>? _foldersSub;
  final _watches = <String, (int, StreamSubscription<FileSystemEvent>)>{};
  final _files = <String>{};
  final _directories = <String>{};
  final _attempts = <String, int>{};
  List<String> _roots = const [];
  Timer? _timer;
  Timer? _fallback;
  int _epoch = 0;
  bool _enabled = false;
  bool _disposed = false;
  bool _scanAll = false;
  bool _busy = false;
  bool _rebind = false;
  bool _fallbackNeeded = false;

  void setEnabled(bool enabled) {
    if (_disposed || enabled == _enabled) return;
    _enabled = enabled;
    _epoch++;
    if (enabled) {
      WidgetsBinding.instance.addObserver(this);
      _foldersSub = _folders().listen(
        _setFolders,
        onError: (Object error) {
          debugPrint('Prism library folders: $error');
        },
      );
    } else {
      WidgetsBinding.instance.removeObserver(this);
      unawaited(_foldersSub?.cancel());
      _foldersSub = null;
      for (final watch in _watches.values) {
        unawaited(watch.$2.cancel());
      }
      _watches.clear();
      _timer?.cancel();
      _fallback?.cancel();
      _timer = _fallback = null;
      _roots = const [];
      _files.clear();
      _directories.clear();
      _attempts.clear();
      _scanAll = _rebind = _fallbackNeeded = false;
    }
  }

  void _setFolders(List<String> paths) {
    if (!_enabled || listEquals(_roots, paths)) return;
    _roots = List.unmodifiable(paths);
    _epoch++;
    _scanAll = _rebind = true;
    _schedule(immediate: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_enabled || state != AppLifecycleState.resumed || (!Platform.isAndroid && !_fallbackNeeded)) return;
    _rebind = _scanAll = true;
    _schedule(immediate: true);
  }

  void _schedule({bool immediate = false, Duration? delay}) {
    if (!_enabled || _busy) return;
    _timer?.cancel();
    _timer = Timer(immediate ? Duration.zero : delay ?? _debounce, () {
      _timer = null;
      unawaited(_flush());
    });
  }

  void _onEvent(int epoch, FileSystemEvent event) {
    if (!_enabled || epoch != _epoch) return;
    final structural = event is! FileSystemModifyEvent;
    void collect(String path) {
      if (!_roots.any((root) => withinMusicFolder(root, path))) return;
      if (structural && (event.isDirectory || !isSupportedAudioFile(path))) {
        _directories.add(path);
        if (!Platform.isWindows && event.isDirectory) _rebind = true;
      } else if (!event.isDirectory && isSupportedAudioFile(path)) {
        _files.add(path);
        _attempts.remove(path);
      }
    }

    collect(event.path);
    if (event case FileSystemMoveEvent(:final destination?)) collect(destination);
    if (_files.length + _directories.length > _queueLimit) {
      _scanAll = true;
      _files.clear();
      _directories.clear();
      _attempts.clear();
    }
    if (_scanAll || _files.isNotEmpty || _directories.isNotEmpty) _schedule();
  }

  void _ensureFallbackTimer() {
    if (!_enabled || !_fallbackNeeded || _roots.isEmpty) {
      _fallback?.cancel();
      _fallback = null;
      return;
    }
    _fallback ??= Timer.periodic(_fallbackInterval, (_) {
      _scanAll = _rebind = true;
      _schedule(immediate: true);
    });
  }

  Future<void> _bind(int epoch) async {
    final want = <String, String>{};
    _fallbackNeeded = false;
    final recursive = Platform.isWindows || Platform.isMacOS;
    for (final root in distinctMusicRoots(_roots)) {
      if (epoch != _epoch) return;
      if (!await Directory(root).exists() || want.length >= _watchLimit) {
        _fallbackNeeded = true;
        continue;
      }
      want[libraryPathKey(root)] = root;
      if (recursive) continue;
      try {
        await for (final entity in Directory(root).list(recursive: true, followLinks: false)) {
          if (epoch != _epoch) return;
          if (entity is! Directory) continue;
          if (want.length >= _watchLimit) {
            _fallbackNeeded = true;
            break;
          }
          want[libraryPathKey(entity.path)] = entity.path;
        }
      } on FileSystemException {
        _fallbackNeeded = true;
      }
    }
    if (epoch != _epoch) return;
    for (final old in _watches.keys.toList()) {
      // Folder-list changes invalidate callbacks from the previous epoch.
      if (!want.containsKey(old) || _watches[old]!.$1 != epoch) {
        await _watches.remove(old)!.$2.cancel();
      }
    }
    if (epoch != _epoch) return;
    for (final entry in want.entries) {
      if (epoch != _epoch) return;
      if (_watches.containsKey(entry.key)) continue;
      void lost() {
        if (!_enabled || epoch != _epoch) return;
        unawaited(_watches.remove(entry.key)?.$2.cancel());
        _fallbackNeeded = true;
        _ensureFallbackTimer();
      }

      try {
        _watches[entry.key] = (
          epoch,
          Directory(entry.value)
              .watch(recursive: recursive)
              .listen((event) => _onEvent(epoch, event), onError: (Object _) => lost(), onDone: lost),
        );
      } on FileSystemException {
        _fallbackNeeded = true;
      } on UnsupportedError {
        _fallbackNeeded = true;
      }
    }
    _ensureFallbackTimer();
  }

  Future<void> _flush() async {
    if (_busy || !_enabled) return;
    _busy = true;
    final epoch = _epoch;
    final full = _scanAll;
    final bind = _rebind;
    _scanAll = _rebind = false;
    final roots = _roots;
    final dirs = full ? roots.toSet() : Set.of(_directories);
    final files = Set.of(_files);
    _directories.clear();
    _files.clear();
    final retry = <String>{};
    try {
      if (bind) await _bind(epoch);
      if (epoch != _epoch || (dirs.isEmpty && files.isEmpty)) return;
      await _refresh(
        roots: roots,
        directories: dirs,
        files: files,
        retry: retry,
        active: () => _enabled && _epoch == epoch,
      );
      if (epoch != _epoch) return;
      for (final file in files.difference(retry)) {
        _attempts.remove(file);
      }
      for (final file in retry.take(_queueLimit - _files.length)) {
        final attempts = (_attempts[file] ?? 0) + 1;
        if (attempts <= _maxAttempts) {
          _attempts[file] = attempts;
          _files.add(file);
        } else {
          _attempts.remove(file);
        }
      }
    } on Object catch (error) {
      debugPrint('Prism library watch refresh: $error');
      if (_enabled && epoch == _epoch) {
        _fallbackNeeded = true;
        _ensureFallbackTimer();
      }
    } finally {
      _busy = false;
      if (_scanAll || _directories.isNotEmpty || _files.isNotEmpty) {
        _schedule(delay: retry.isEmpty ? _debounce : const Duration(seconds: 4));
      }
    }
  }

  void dispose() {
    setEnabled(false);
    _disposed = true;
  }
}
