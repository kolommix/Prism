import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../../l10n/l10n.dart';
import '../../library/application/library_providers.dart';
import '../../library/data/library_scanner.dart';
import 'online_providers.dart';

/// Only files explicitly selected through a document provider are accepted.
/// A future authorized source can supply a fresh stream on retry.
abstract interface class AudioFileSource {
  String get name;
  Future<int> length();
  Stream<List<int>> open();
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
  FileTransfer(this.source);
  final AudioFileSource source;
  TransferPhase phase = TransferPhase.queued;
  int bytes = 0, total = 0, speed = 0;
  String? error;
  File? saved;
  bool cancelled = false;
  bool _copying = false;

  Future<void> copy(Directory base, Future<int> Function(Directory) free, void Function() notify) async {
    phase = TransferPhase.copying;
    error = null;
    bytes = speed = 0;
    final name = p.basename(source.name);
    if (!isSupportedAudioFile(name)) throw FormatException(name);
    total = await source.length();
    await base.create(recursive: true);
    if (total <= 0) throw FormatException(l10n.importScanFailed);
    if (await free(base) < total + 1024 * 1024) throw FileSystemException(l10n.importNoSpace);
    // Exclusive directory, so an identical filename can never overwrite a song.
    final dir = await base.createTemp('audio-');
    final part = File(p.join(dir.path, 'audio.part'));
    final clock = Stopwatch()..start();
    var last = 0;
    try {
      final output = await part.open(mode: FileMode.write);
      try {
        await for (final block in source.open()) {
          if (cancelled) return;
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
        await output.close();
      }
      if (cancelled) return;
      if (bytes != total) throw FileSystemException(l10n.importScanFailed);
      saved = await part.rename(p.join(dir.path, name));
    } finally {
      if (saved == null) {
        if (await part.exists()) await part.delete();
        await dir.delete();
      }
    }
  }
}

class FileTransferQueue extends Notifier<List<FileTransfer>> {
  bool _running = false;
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
    if (t._copying) return;
    if (t.phase != TransferPhase.failed && t.phase != TransferPhase.cancelled) return;
    t.cancelled = false;
    t.phase = TransferPhase.queued;
    t.error = null;
    _emit();
    unawaited(_pump());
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
          if (t.saved == null) {
            t._copying = true;
            final pending = t.copy(base, availableSpace, _emit);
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
        } on Object catch (e) {
          if (!t.cancelled) {
            t.phase = TransferPhase.failed;
            t.error = e.toString();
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
