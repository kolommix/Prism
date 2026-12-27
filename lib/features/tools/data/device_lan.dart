import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../../online/application/file_transfers.dart' show availableSpace;
import 'lan_sync.dart';
import 'library_sync.dart' show SyncNoSpace;
import 'pc_remote.dart';

const _port = 47811;
const _authTimeout = Duration(seconds: 12);
const _stall = Duration(seconds: 45);
// A peer may need to hash a large library or check incoming audio with FFmpeg.
const _processing = Duration(minutes: 30);
const _maxManifest = 64 * 1024 * 1024;
const _maxFiles = 300000;
const _requestLimit = 1024;
const _stateLimit = 128 * 1024;
const _maxFileBytes = 64 * 1024 * 1024 * 1024;
final _random = Random.secure();
final _hash = RegExp(r'^[0-9a-f]{64}$');
final _token = RegExp(r'^[a-zA-Z0-9_-]{43}=$');

/// One local snapshot. Only these files (addressed by SHA-256) can be sent.
class DeviceOffer {
  const DeviceOffer(this.manifest, this.files);
  final Uint8List manifest;
  final Map<String, File> files;
}

class DevicePlan {
  const DevicePlan(this.needed, this.apply);
  final Map<String, int> needed;

  /// Both sides have verified all requested bytes before either side applies.
  /// Move/copy files out of staging here. A disconnect after the first commit
  /// is possible, so the merge must tolerate retries.
  final Future<void> Function(Map<String, File> received) apply;
}

class DeviceEndpoint {
  const DeviceEndpoint({required this.offer, required this.plan, required this.temp, this.freeSpace = availableSpace});
  final Future<DeviceOffer> Function() offer;
  final Future<DevicePlan> Function(Uint8List remote) plan;
  final Directory temp;
  final Future<int> Function(Directory) freeSpace;
}

/// A single paired device. No broadcast, public interfaces or HTTP proxy.
/// Only the caller persists [identity] and [secret], both in secure storage.
class DeviceHost {
  DeviceHost._(this._server, this._endpoint, this._id, this._secret, this._changed, this._remote) {
    if (!paired) _expiry = Timer(const Duration(minutes: 10), () => unawaited(close()));
    _server.listen(
      _accept,
      onError: (Object _) {
        // Failed TLS handshakes include intentional certificate inspections.
      },
    );
  }
  final SecureServerSocket _server;
  final DeviceEndpoint _endpoint;
  final LanIdentity _id;
  final void Function()? _changed;
  final PcRemote? Function()? _remote;
  final _sockets = <SecureSocket>{};
  final pin = _random.nextInt(100000000).toString().padLeft(8, '0');
  String get identity => _id.encode();
  String get fingerprint => _id.fingerprint;
  String get digest => _id.digest;
  String? _secret;
  String? get secret => _secret;
  bool get paired => _secret != null;
  bool get busy => _busy;
  bool get closed => _closed;
  int get port => _server.port;
  InternetAddress get address => _server.address;
  int get rounds => _rounds;
  Object? get error => _error;
  Object? _error;
  bool _closed = false, _busy = false;
  int _failed = 0, _rounds = 0;
  Timer? _expiry;

  static Future<DeviceHost> start(
    InternetAddress address,
    DeviceEndpoint endpoint, {
    int port = _port,
    void Function()? changed,
    String? identity,
    String? secret,
    PcRemote? Function()? remote,
  }) async {
    if (!isPrivateAddress(address) && !address.isLoopback ||
        secret != null && (identity == null || !_token.hasMatch(secret))) {
      throw const FormatException();
    }
    final id = identity == null
        ? await Isolate.run(() => LanIdentity.generate(days: 3650))
        : LanIdentity.decode(identity);
    final server = await SecureServerSocket.bind(address, port, id.context);
    return DeviceHost._(server, endpoint, id, secret, changed, remote);
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _expiry?.cancel();
    // destroy() may complete a pending read and synchronously remove the socket.
    for (final socket in _sockets.toList()) {
      socket.destroy();
    }
    _changed?.call();
    await _server.close();
  }

  void _accept(SecureSocket socket) {
    if (_closed ||
        _sockets.length >= 8 ||
        !(isPrivateAddress(socket.remoteAddress) || socket.remoteAddress.isLoopback)) {
      socket.destroy();
      return;
    }
    _sockets.add(socket);
    unawaited(_handle(_Channel(socket)));
  }

  Future<void> _handle(_Channel channel) async {
    var syncing = false;
    try {
      final command = await channel.control().timeout(_authTimeout);
      if (_closed) return;
      if (command.startsWith('pair ') && !paired) {
        if (command != 'pair $pin') {
          if (++_failed >= 5) await close();
          return;
        }
        _secret = base64Url.encode(List.generate(32, (_) => _random.nextInt(256)));
        _expiry?.cancel();
        _changed?.call();
        await channel.sendText(_secret!);
        return;
      }
      if (!paired) return;
      if (command == 'resume $_secret') {
        await channel.sendText('ok');
        return;
      }
      if (command == 'player $_secret') {
        await _player(channel);
        return;
      }
      if (command != 'sync $_secret' || _busy) return;
      _busy = syncing = true;
      _error = null;
      _changed?.call();
      await channel.sendText('ok');
      await channel.exchange(_endpoint, host: true, cancelled: () => _closed);
      _rounds++;
    } on Object catch (e) {
      if (syncing && !_closed) _error = e;
    } finally {
      if (syncing) {
        _busy = false;
        if (!_closed) _changed?.call();
      }
      _sockets.remove(channel.socket);
      channel.close();
    }
  }

  Future<void> _player(_Channel channel) async {
    final request = await channel._receive(_requestLimit).timeout(_authTimeout);
    try {
      if (_closed) return;
      final remote = _remote?.call();
      if (remote == null) throw const PcRemoteDenied();
      bool allowed() => !_closed && identical(_remote?.call(), remote);
      final state = await remote.handle(jsonDecode(utf8.decode(request)) as Map<String, dynamic>, allowed);
      if (!allowed()) throw const PcRemoteDenied();
      final bytes = utf8.encode(jsonEncode(state.toJson()));
      if (bytes.length > _stateLimit) throw const FormatException();
      await channel._send(bytes);
    } on PcRemoteDenied {
      await channel.sendText('denied');
    } on PcRemoteStale {
      await channel.sendText('stale');
    }
  }
}

class DeviceClient {
  DeviceClient._(this._address, this._portNumber, this.digest);
  final InternetAddress _address;
  final int _portNumber;
  final String digest;
  String get fingerprint => lanFingerprint(digest);
  String? _secret;
  String? get secret => _secret;
  bool get paired => _secret != null;
  bool _closed = false, _busy = false;
  bool get closed => _closed;
  SecureSocket? _socket;

  /// For a first pairing the user compares [fingerprint] before entering the
  /// PIN. For reconnects [fingerprint] here must be the full saved [digest].
  static Future<DeviceClient> inspect(String ip, {int port = _port, bool loopback = false, String? fingerprint}) async {
    final (address, digest) = await inspectLanCertificate(ip, port, loopback: loopback);
    if (fingerprint != null && fingerprint != digest) throw const HandshakeException();
    return DeviceClient._(address, port, digest);
  }

  Future<void> pair(String pin) async {
    if (paired || !RegExp(r'^[0-9]{8}$').hasMatch(pin)) throw const FormatException();
    await _connect('pair $pin', (channel) async {
      final value = await channel.control().timeout(_authTimeout);
      if (!_token.hasMatch(value)) throw const FormatException();
      _secret = value;
    });
  }

  Future<void> resume(String secret) async {
    if (paired || !_token.hasMatch(secret)) throw const FormatException();
    await _connect('resume $secret', (channel) async {
      await channel.expect('ok').timeout(_authTimeout);
      _secret = secret;
    });
  }

  Future<void> sync(DeviceEndpoint endpoint) async {
    if (!paired) throw const FormatException();
    await _connect('sync $_secret', (channel) async {
      await channel.expect('ok').timeout(_authTimeout);
      await channel.exchange(endpoint, host: false, cancelled: () => _closed);
    });
  }

  /// Use an independent, pinned TLS connection. A long-running library sync
  /// must not block a request to pause or adjust volume.
  static DeviceClient player(InternetAddress address, int port, String digest) => DeviceClient._(address, port, digest);

  Future<PcState> control(String secret, PcAction action, num? value, PcState? expected) async {
    if (!_token.hasMatch(secret) || !_hash.hasMatch(digest)) throw const FormatException();
    final bytes = utf8.encode(
      jsonEncode({
        'action': action.name,
        'value': value,
        'revision': expected?.revision,
        'favorite': expected?.favorite,
        'muted': expected?.muted,
      }),
    );
    if (bytes.length > _requestLimit) throw const FormatException();
    late PcState state;
    await _connect('player $secret', (channel) async {
      await channel._send(bytes);
      final raw = utf8.decode(await channel._receive(_stateLimit));
      if (raw == 'denied') throw const PcRemoteDenied();
      if (raw == 'stale') throw const PcRemoteStale();
      state = PcState.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    });
    return state;
  }

  Future<void> _connect(String command, Future<void> Function(_Channel) run) async {
    if (_closed || _busy) throw const FormatException();
    _busy = true;
    _Channel? channel;
    try {
      final socket = _socket = await connectLanTls(
        _address,
        _portNumber,
        (cert) => sha256.convert(cert.der).toString() == digest,
      );
      channel = _Channel(socket);
      if (_closed || sha256.convert(socket.peerCertificate!.der).toString() != digest) throw const HandshakeException();
      await channel.sendText(command);
      await run(channel);
    } finally {
      channel?.close();
      _socket = null;
      _busy = false;
    }
  }

  Future<void> close() async {
    _closed = true;
    _socket?.destroy();
  }
}

/// One TLS connection per command. Length-prefixed control/manifest frames
/// and streamed files keep memory bounded even for lossless libraries.
class _Channel {
  _Channel(this.socket) : _reader = StreamIterator(socket) {
    socket.done.ignore();
  }
  final SecureSocket socket;
  final StreamIterator<Uint8List> _reader;
  Uint8List _pending = Uint8List(0);

  void close() {
    _reader.cancel().ignore();
    socket.destroy();
  }

  Future<Uint8List> _take(int max, Duration wait) async {
    while (_pending.isEmpty) {
      if (!await _reader.moveNext().timeout(wait)) throw const FormatException();
      _pending = _reader.current;
    }
    final count = min(max, _pending.length);
    final data = Uint8List.sublistView(_pending, 0, count);
    _pending = Uint8List.sublistView(_pending, count);
    return data;
  }

  Future<Uint8List> _read(int size, {Duration wait = _stall}) async {
    final data = Uint8List(size);
    for (var offset = 0; offset < size;) {
      final chunk = await _take(size - offset, offset == 0 ? wait : _stall);
      data.setRange(offset, offset + chunk.length, chunk);
      offset += chunk.length;
    }
    return data;
  }

  Future<Uint8List> _receive(int limit) async {
    final n = ByteData.sublistView(await _read(4, wait: _processing)).getUint32(0);
    if (n > limit) throw const FormatException();
    return _read(n);
  }

  Future<void> _send(List<int> data) async {
    socket.add((ByteData(4)..setUint32(0, data.length)).buffer.asUint8List());
    if (data.isNotEmpty) socket.add(data);
    await socket.flush().timeout(_stall);
  }

  Future<String> control() async => ascii.decode(await _receive(64));
  Future<void> sendText(String text) => _send(ascii.encode(text));
  Future<void> expect(String text) async {
    if (await control() != text) throw const FormatException();
  }

  Future<void> exchange(DeviceEndpoint endpoint, {required bool host, required bool Function() cancelled}) async {
    final local = await endpoint.offer();
    if (cancelled() || local.manifest.isEmpty || local.manifest.length > _maxManifest) throw const FormatException();
    // Neither side should block on a large manifest write while its peer is
    // still hashing files and cannot yet start reading.
    await sendText('snapshot');
    await expect('snapshot');
    Directory? stage;
    late DevicePlan plan;
    final files = <String, File>{};
    Future<void> receive() async {
      final manifest = await _receive(_maxManifest);
      if (manifest.isEmpty || cancelled()) throw const FormatException();
      plan = await endpoint.plan(manifest);
      final needed = plan.needed;
      if (needed.length > _maxFiles || cancelled()) throw const FormatException();
      var total = 0;
      for (final entry in needed.entries) {
        if (!_hash.hasMatch(entry.key) || entry.value < 1 || entry.value > _maxFileBytes) throw const FormatException();
        total += entry.value;
      }
      if (total > 0) {
        await endpoint.temp.create(recursive: true);
        if (await endpoint.freeSpace(endpoint.temp) < total + 1024 * 1024) throw const SyncNoSpace();
        stage = await endpoint.temp.createTemp('prism-sync-');
      }
      await _send(ascii.encode(needed.keys.join()));
      for (final entry in needed.entries) {
        final file = File(p.join(stage!.path, '${entry.key}.part'));
        await _receiveFile(file, entry.key, entry.value);
        files[entry.key] = file;
      }
    }

    try {
      if (host) {
        await _offer(local);
        await receive();
        await sendText('ready');
        await expect('applied');
      } else {
        await receive();
        await _offer(local);
        await expect('ready');
      }
      if (cancelled()) throw const FormatException();
      await plan.apply(files);
    } finally {
      if (stage != null && await stage!.exists()) await stage!.delete(recursive: true);
    }
    if (host) {
      await sendText('done');
    } else {
      await sendText('applied');
      await expect('done');
    }
  }

  Future<void> _offer(DeviceOffer local) async {
    await _send(local.manifest);
    final wanted = ascii.decode(await _receive(min(local.files.length, _maxFiles) * 64));
    if (wanted.length % 64 != 0) throw const FormatException();
    final seen = <String>{};
    for (var i = 0; i < wanted.length; i += 64) {
      final key = wanted.substring(i, i + 64);
      final file = local.files[key];
      if (!_hash.hasMatch(key) ||
          !seen.add(key) ||
          file == null ||
          await FileSystemEntity.type(file.path, followLinks: false) != FileSystemEntityType.file) {
        throw const FormatException();
      }
      final size = await file.length();
      if (size < 1 || size > _maxFileBytes) throw const FormatException();
      socket.add((ByteData(8)..setUint64(0, size)).buffer.asUint8List());
      var queued = 0;
      await for (final chunk in file.openRead(0, size)) {
        socket.add(chunk);
        queued += chunk.length;
        if (queued >= 256 * 1024) {
          await socket.flush().timeout(_stall);
          queued = 0;
        }
      }
      await socket.flush().timeout(_stall);
    }
  }

  Future<void> _receiveFile(File file, String hash, int size) async {
    if (ByteData.sublistView(await _read(8)).getUint64(0) != size) throw const FormatException();
    final out = await file.open(mode: FileMode.write);
    Stream<Uint8List> writeChunks() async* {
      var remaining = size;
      while (remaining > 0) {
        final chunk = await _take(remaining, _stall);
        await out.writeFrom(chunk);
        remaining -= chunk.length;
        yield chunk;
      }
    }

    try {
      if ((await sha256.bind(writeChunks()).first).toString() != hash) throw const FormatException();
    } finally {
      await out.close();
    }
  }
}
