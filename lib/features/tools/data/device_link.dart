import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../../online/application/import_file_check.dart';
import '../../online/data/oauth.dart';
import 'device_lan.dart';
import 'lan_sync.dart';
import 'sync_engine.dart';
import 'sync_profile.dart';

final deviceLinkProvider = Provider<DeviceLink>((ref) {
  final link = DeviceLink(
    SecureTokenStore(),
    () => SyncEngine(
      ref.read(appDatabaseProvider),
      ref.read(artworkDirProvider).parent,
      ref.read(syncProfileProvider),
      check: ref.read(importFileCheckProvider),
    ),
  );
  ref.onDispose(link.dispose);
  return link;
});

/// One opt-in link per installation. The controller outlives the settings
/// dialog. Only the connecting side schedules rounds, so the two ends never
/// start competing transfers. No LAN broadcasts or unpaired startup listener.
class DeviceLink extends ChangeNotifier {
  DeviceLink(this._store, this._create, {this.port = 47811, this.loopback = false});
  final TokenStore _store;
  final SyncEngine Function() _create;
  final int port;
  final bool loopback;
  static const _key = 'prism.devices.v1';
  SyncEngine? _current;
  SyncEngine get _engine => _current ??= _create();
  Timer? _timer;
  DeviceHost? _host;
  DeviceClient? _client;
  bool _disposed = false, _working = false, _loaded = false;
  bool _paused = false;
  bool _server = false;
  String? _identity, _secret;
  String address = '';
  Object? error;
  DateTime? last;
  int _epoch = 0;
  bool get busy => _working || _host?.busy == true;
  bool get paired => _secret != null;
  bool get paused => _paused;
  bool get server => _server;
  bool get listening => _host != null && !_host!.closed;
  String? get pin => listening && !paired ? _host?.pin : null;
  String? get fingerprint => _host?.fingerprint ?? _client?.fingerprint;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _run(Future<void> Function() task) async {
    if (busy || _disposed) return;
    final epoch = _epoch;
    _working = true;
    error = null;
    _notify();
    try {
      await task();
    } on Object catch (e) {
      if (epoch == _epoch) error = e;
    } finally {
      if (epoch == _epoch) {
        _working = false;
        _notify();
      }
    }
  }

  Future<void> restore() async {
    if (_loaded) return;
    _loaded = true;
    await _run(() async {
      final raw = await _store.read(_key);
      if (raw == null || _disposed) return;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final ip = data['ip'] as String;
      _address(ip);
      _server = data['server'] as bool;
      _paused = data['paused'] as bool;
      address = ip;
      _identity = data['identity'] as String;
      _secret = data['secret'] as String;
      if (data['last'] case final int ms) last = DateTime.fromMillisecondsSinceEpoch(ms);
      _schedule();
    });
    if (paired && !paused) unawaited(sync());
  }

  InternetAddress _address(String ip) {
    final addr = InternetAddress.tryParse(ip.trim());
    if (addr == null || !(isPrivateAddress(addr) || loopback && addr.isLoopback)) throw const FormatException();
    return addr;
  }

  Future<void> _writes = Future.value();
  Future<void> _persist() {
    final raw = jsonEncode({
      'ip': address,
      'server': server,
      'identity': _identity,
      'secret': _secret,
      'paused': paused,
      'last': last?.millisecondsSinceEpoch,
    });
    final next = _writes.then((_) => _store.write(_key, raw));
    _writes = next.catchError((Object e) {
      error = e;
      _notify();
    });
    return next;
  }

  void _schedule() {
    _timer?.cancel();
    if (paired && !paused && !_disposed) {
      _timer = Timer.periodic(const Duration(minutes: 1), (_) {
        if (server && listening) return;
        unawaited(sync());
      });
    }
  }

  Future<void> invite(InternetAddress addr) => _run(() async {
    if (paired) return;
    final epoch = _epoch;
    await _disconnect();
    if (epoch != _epoch) return;
    _server = true;
    address = _address(addr.address).address;
    // Secure storage can be reset independently of SQLite. A new partner
    // must never inherit deletion history from an earlier pairing.
    await _engine.forget();
    if (epoch != _epoch) return;
    await _startHost();
  });

  Future<void> _startHost() async {
    final epoch = _epoch;
    var rounds = 0;
    final host = await DeviceHost.start(
      _address(address),
      _engine.endpoint(host: true),
      port: port,
      identity: _identity,
      secret: _secret,
      changed: () {
        final h = _host;
        if (_disposed || epoch != _epoch || h == null) return;
        if (h.paired && !paired) {
          _identity = h.identity;
          _secret = h.secret;
          _schedule();
          _persist().ignore();
        }
        if (h.rounds > rounds) {
          rounds = h.rounds;
          last = DateTime.now();
          _persist().ignore();
        }
        error = h.error;
        if (h.closed && !paired) error = const SocketException('Expired');
        _notify();
      },
    );
    if (_disposed || epoch != _epoch) {
      await host.close();
    } else {
      _host = host;
    }
  }

  Future<void> inspect(String ip) => _run(() async {
    if (paired) return;
    final epoch = _epoch;
    await _disconnect();
    if (epoch != _epoch) return;
    _server = false;
    address = _address(ip).address;
    final client = await DeviceClient.inspect(address, port: port, loopback: loopback);
    if (_disposed || epoch != _epoch) {
      await client.close();
    } else {
      _client = client;
    }
  });

  Future<void> pair(String pin) => _run(() async {
    final client = _client;
    if (client == null || paired) return;
    await client.pair(pin);
    if (_disposed || client != _client) return;
    await _engine.forget();
    if (_disposed || client != _client) return;
    _identity = client.digest;
    _secret = client.secret;
    _schedule();
    await _persist();
    await _exchange();
  });

  Future<void> _exchange() async {
    final epoch = _epoch;
    if (_server) {
      if (!listening) await _startHost();
      return;
    }
    var client = _client;
    if (client == null || client.closed) {
      client = await DeviceClient.inspect(address, port: port, loopback: loopback, fingerprint: _identity!);
      if (_disposed || epoch != _epoch) return client.close();
      _client = client;
    }
    if (!client.paired) await client.resume(_secret!);
    if (_disposed || epoch != _epoch) return;
    await client.sync(_engine.endpoint(host: false));
    if (_disposed || epoch != _epoch) return;
    last = DateTime.now();
    await _persist();
  }

  Future<void> sync() => _run(() async {
    if (paired && !_paused) await _exchange();
  });

  Future<void> changeAddress(String ip) => _run(() async {
    if (!paired) return;
    final next = _address(ip).address;
    await _disconnect();
    address = next;
    await _persist();
    if (!_paused) await _exchange();
  });

  Future<void> _disconnect() async {
    final host = _host, client = _client;
    _host = null;
    _client = null;
    await _current?.stop();
    await host?.close();
    await client?.close();
  }

  Future<void> cancelInvitation() async {
    if (paired) return;
    _epoch++;
    _working = false;
    error = null;
    await _disconnect();
    _notify();
  }

  Future<void> pause(bool value) async {
    if (!paired || _disposed || paused == value) return;
    _epoch++;
    _working = false;
    _paused = value;
    _schedule();
    await _disconnect();
    await _run(() async {
      await _persist();
      if (!value) await _exchange();
    });
    _notify();
  }

  Future<void> forget() async {
    if (_disposed) return;
    _epoch++;
    _timer?.cancel();
    _working = true;
    _paused = true;
    _notify();
    try {
      await _disconnect();
      await _writes;
      await _store.delete(_key);
      _secret = _identity = null;
      address = '';
      last = null;
      error = null;
      _paused = false;
      await _engine.forget();
    } on Object catch (e) {
      error = e;
    } finally {
      _working = false;
      _notify();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _epoch++;
    _timer?.cancel();
    unawaited(_disconnect());
    super.dispose();
  }
}
