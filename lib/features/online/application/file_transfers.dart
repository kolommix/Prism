import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../../core/ffmpeg/ffmpeg_runner.dart';
import '../../../l10n/l10n.dart';
import '../../library/application/library_providers.dart';
import '../../library/data/library_scanner.dart';
import 'import_file_check.dart';
import 'online_providers.dart';

/// Only files explicitly selected through a document provider are accepted.
/// A future authorized source can supply a fresh stream on retry.
abstract interface class AudioFileSource {
  String get name;
  Future<int> length();
  Stream<List<int>> open();
}

abstract interface class VerifiedAudio {
  String? get sha256Hex;
}

class SelectedAudio implements AudioFileSource {
  SelectedAudio(this.file);
  final File file;
  @override
  String get name => p.basename(file.path);
  @override
  Future<int> length() => file.length();
  @override
  Stream<List<int>> open() => file.openRead();
}

Future<int> availableSpace(Directory dir) async {
  if (Platform.isAndroid) {
    return await const MethodChannel('prism/deeplink').invokeMethod<int>('importFreeSpace') ?? 0;
  }
  if (!Platform.isWindows) throw UnsupportedError(Platform.operatingSystem);
  final free = DynamicLibrary.open('kernel32.dll')
      .lookupFunction<
        Int32 Function(Pointer<Utf16>, Pointer<Uint64>, Pointer<Uint64>, Pointer<Uint64>),
        int Function(Pointer<Utf16>, Pointer<Uint64>, Pointer<Uint64>, Pointer<Uint64>)
      >('GetDiskFreeSpaceExW');
  return using((arena) {
    final bytes = arena<Uint64>();
    if (free(dir.path.toNativeUtf16(allocator: arena), bytes, nullptr, nullptr) == 0) {
      throw FileSystemException(l10n.importNoSpace);
    }
    return bytes.value;
  });
}

enum TransferPhase { queued, copying, indexing, done, failed, cancelled }

class FileTransfer {
  FileTransfer(this.source, {this.readTimeout = const Duration(seconds: 60)});
  final Duration readTimeout;
  final AudioFileSource source;
  TransferPhase phase = TransferPhase.queued;
  int bytes = 0, total = 0, speed = 0;
  String? error;
  File? saved;
  bool _cancelled = false;
  bool get cancelled => _cancelled;
  StreamIterator<List<int>>? _reader;
  FfmpegCancel? _decoder;
  set cancelled(bool value) {
    _cancelled = value;
    if (value) {
      _stopReading();
      _decoder?.cancel();
    }
  }

  void _stopReading() {
    final reader = _reader;
    _reader = null;
    if (reader != null) unawaited(reader.cancel().catchError((Object _) {}));
  }

  bool get canRetry => !_copying && (phase == TransferPhase.cancelled || phase == TransferPhase.failed);
  bool _copying = false;

  Future<void> copy(
    Directory base,
    Future<int> Function(Directory) free,
    void Function() notify, {
    ImportFileCheck? check,
  }) async {
    phase = TransferPhase.copying;
    error = null;
    bytes = speed = 0;
    final name = p.basename(source.name);
    if (!isSupportedAudioFile(name)) throw FormatException(name);
    total = await source.length().timeout(const Duration(seconds: 30));
    await base.create(recursive: true);
    if (total <= 0) throw FormatException(l10n.importScanFailed);
    if (await free(base) < total + 1024 * 1024) throw FileSystemException(l10n.importNoSpace);
    // Exclusive directory, so an identical filename can never overwrite a song.
    final digest = switch (source) {
      VerifiedAudio(:final sha256Hex) => sha256Hex?.toLowerCase(),
      _ => null,
    };
    final prefix = digest != null && RegExp(r'^[0-9a-f]{64}$').hasMatch(digest)
        ? 'audio-${digest.substring(0, 32)}-'
        : 'audio-';
    final dir = await base.createTemp(prefix);
    final part = File(p.join(dir.path, 'audio.part'));
    final clock = Stopwatch()..start();
    var last = 0;
    try {
      final output = await part.open(mode: FileMode.write);
      try {
        if (cancelled) return;
        final reader = _reader = StreamIterator(source.open());
        while (!cancelled && await reader.moveNext().timeout(readTimeout)) {
          if (cancelled) return;
          final block = reader.current;
          if (bytes + block.length > total) throw FileSystemException(l10n.importScanFailed);
          await output.writeFrom(block);
          bytes += block.length;
          final ms = clock.elapsedMilliseconds;
          if (ms - last >= 200) {
            speed = (bytes * 1000) ~/ ms;
            last = ms;
            notify();
          }
        }
        await output.flush();
      } finally {
        _stopReading();
        await output.close();
      }
      if (cancelled) return;
      if (bytes != total) throw FileSystemException(l10n.importScanFailed);
      if (source case VerifiedAudio(:final sha256Hex)) {
        if (sha256Hex != null && (await sha256.bind(part.openRead()).first).toString() != sha256Hex.toLowerCase()) {
          throw FormatException(l10n.transferChanged);
        }
        if (check == null) throw FormatException(l10n.importScanFailed);
      }
      if (cancelled) return;
      if (check != null && !(await check.checkTransfer(part, name, cancel: _decoder = FfmpegCancel())).ok) {
        throw FormatException(l10n.importScanFailed);
      }
      if (cancelled) return;
      saved = part.renameSync(p.join(dir.path, name));
    } finally {
      _decoder = null;
      if (saved == null) {
        if (await part.exists()) await part.delete();
        await dir.delete();
      }
    }
  }
}

class FileTransferQueue extends Notifier<List<FileTransfer>> {
  bool _running = false;
  int _completed = 0;
  int get completed => _completed;
  @override
  List<FileTransfer> build() {
    final transfers = <FileTransfer>[];
    ref.onDispose(() {
      for (final t in transfers) {
        t.cancelled = true;
      }
    });
    _all = transfers;
    return const [];
  }

  late List<FileTransfer> _all;
  void _emit() {
    if (ref.mounted) state = List.unmodifiable(_all);
  }

  void add(Iterable<AudioFileSource> sources) {
    _all.addAll(sources.map(FileTransfer.new));
    _emit();
    unawaited(_pump());
  }

  void cancel(FileTransfer t) {
    if (t.phase != TransferPhase.copying && t.phase != TransferPhase.queued) return;
    t.cancelled = true;
    t.phase = TransferPhase.cancelled;
    _emit();
  }

  void retry(FileTransfer t) {
    if (!t.canRetry) return;
    t.cancelled = false;
    t.phase = TransferPhase.queued;
    t.error = null;
    _emit();
    unawaited(_pump());
  }

  void retryFailed() {
    for (final t in _all.where((item) => item.phase == TransferPhase.failed && item.canRetry)) {
      t.phase = TransferPhase.queued;
      t.error = null;
      t.cancelled = false;
    }
    _emit();
    unawaited(_pump());
  }

  void dismissFinished() {
    _completed = 0;
    _all.removeWhere(
      (task) =>
          !task._copying &&
          (task.phase == TransferPhase.done ||
              task.phase == TransferPhase.cancelled ||
              task.phase == TransferPhase.failed),
    );
    _emit();
  }

  Future<void> _pump() async {
    if (_running) return;
    _running = true;
    try {
      final base = Directory(p.join(ref.read(onlineHubProvider).cache.dir.parent.path, 'my_music'));
      while (ref.mounted) {
        final t = _all.where((t) => t.phase == TransferPhase.queued).firstOrNull;
        if (t == null) break;
        try {
          if (t.saved != null && !await t.saved!.exists()) t.saved = null;
          if (t.saved == null) {
            t._copying = true;
            final pending = t.copy(base, availableSpace, _emit, check: ref.read(importFileCheckProvider));
            _emit();
            await pending;
          }
          if (!ref.mounted || t.cancelled) continue;
          t.phase = TransferPhase.indexing;
          _emit();
          final path = t.saved!.path;
          final library = ref.read(libraryRepositoryProvider);
          await ref.read(scanControllerProvider.notifier).addFiles([path]);
          if (await library.trackByUri(path) == null) throw FormatException(l10n.importScanFailed);
          t.phase = TransferPhase.done;
          _completed++;
        } on Object catch (e) {
          if (!t.cancelled) {
            t.phase = TransferPhase.failed;
            t.error = e is FormatException ? e.message : e.toString();
          }
        } finally {
          t._copying = false;
          while (_all.where((t) => t.phase == TransferPhase.done).length > 10) {
            _all.remove(_all.firstWhere((t) => t.phase == TransferPhase.done));
          }
          _emit();
        }
      }
    } finally {
      _running = false;
    }
  }
}

final fileTransferProvider = NotifierProvider<FileTransferQueue, List<FileTransfer>>(FileTransferQueue.new);
