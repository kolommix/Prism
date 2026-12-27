import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../../library/application/library_providers.dart';
import '../../online/application/import_file_check.dart';
import '../../online/data/oauth.dart';
import '../../player/application/player_providers.dart';
import 'device_lan.dart';
import 'lan_sync.dart';
import 'pc_remote.dart';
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
    remote: Platform.isWindows
        ? () => PcRemote(ref.read(playerControllerProvider), ref.read(libraryRepositoryProvider))
        : null,
  );
  ref.onDispose(link.dispose);
  return link;
});

/// One opt-in link per installation. The controller outlives the settings
/// dialog. Only the connecting side schedules rounds, so the two ends never
/// start competing transfers. No LAN broadcasts or unpaired startup listener.
class DeviceLink extends ChangeNotifier {
  DeviceLink(this._store, this._create, {this.port = 47811, this.loopback = false, this.remote});
  final TokenStore _store;
  final SyncEngine Function() _create;
  final int port;
  final bool loopback;
  final PcRemote Function()? remote;
  PcRemote? _player;
  final _requests = <DeviceClient>{};
  bool _remoteEnabled = false;
  static const _key = 'prism.devices.v1';
  SyncEngine? _current;
  SyncEngine get _engine => _current ??= _create();
  Timer? _timer;
  DeviceHost? _host;
  DeviceClient? _client;
  bool _disposed = false, _working = false, _loaded = false;
  bool _restoring = false, _pairing = false, _forgetting = false;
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
  String? get fingerprint => listening ? _host?.fingerprint : _client?.fingerprint;
  String? get inviteDigest => pin == null ? null : _host?.digest;
  bool get canHostRemote => server && paired && remote != null;
  bool get remoteEnabled => canHostRemote && _remoteEnabled;

  Future<void> setRemoteEnabled(bool enabled) async {
    if (_disposed || !canHostRemote || paused || enabled == _remoteEnabled) return;
    _remoteEnabled = enabled;
    _player = null;
    final epoch = _epoch;
    _notify();
    try {
      await _persist();
    } on Object {
      if (_epoch == epoch) {
        _remoteEnabled = false;
        _player = null;
        _notify();
      }
    }
  }

  /// No replay on reconnection. A newer queue or playback target requires
  /// a fresh snapshot and another tap from the user.
  Future<PcState> control([PcAction action = PcAction.status, num? value, PcState? expected]) async {
    if (_disposed || server || !paired || paused) throw const PcRemoteDenied();
    if (_requests.length >= 2) throw const PcRemoteStale();
    final client = DeviceClient.player(_address(address), port, _identity!);
    _requests.add(client);
    try {
      final result = await client.control(_secret!, action, value, expected).timeout(const Duration(seconds: 6));
      if (client.closed || _disposed || paused || !paired) throw const PcRemoteDenied();
      return result;
    } finally {
      _requests.remove(client);
      await client.close();
    }
  }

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
    if (_loaded || busy || _disposed) return;
    _loaded = true;
    _restoring = true;
    final epoch = _epoch;
    await _run(() async {
      final raw = await _store.read(_key);
      if (raw == null || _disposed || epoch != _epoch) return;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final ip = data['ip'] as String;
      _address(ip);
      _server = data['server'] as bool;
      _remoteEnabled = _server && remote != null && data['remote'] == true;
      _paused = data['paused'] as bool;
      address = ip;
      _identity = data['identity'] as String;
      _secret = data['secret'] as String;
      if (data['last'] case final int ms) last = DateTime.fromMillisecondsSinceEpoch(ms);
      _schedule();
    });
    _restoring = false;
    if (epoch == _epoch && paired && !paused) unawaited(sync());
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
      'remote': remoteEnabled,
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
      remote: () {
        if (_disposed || epoch != _epoch || !listening || paused || !remoteEnabled) return null;
        return _player ??= remote!();
      },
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

  Future<void> inspect(String ip) => _run(() => _inspect(ip));

  Future<void> pairQr(String ip, String digest, String pin) => _run(() async {
    if (paired) return;
    final epoch = _epoch;
    try {
      if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(digest) || !RegExp(r'^\d{8}$').hasMatch(pin)) {
        throw const FormatException();
      }
      await _inspect(ip, fingerprint: digest);
      if (!_disposed && epoch == _epoch) await _pair(pin);
    } finally {
      // Scanning a bad/expired invitation must not leave the manual PIN form
      // attached to the wrong host. A completed pairing survives sync errors.
      if (epoch == _epoch && !paired) {
        address = '';
        await _disconnect();
      }
    }
  });

  Future<void> _inspect(String ip, {String? fingerprint}) async {
    if (paired) return;
    final epoch = _epoch;
    await _disconnect();
    if (epoch != _epoch) return;
    _server = false;
    address = _address(ip).address;
    final client = await DeviceClient.inspect(address, port: port, loopback: loopback, fingerprint: fingerprint);
    if (_disposed || epoch != _epoch) {
      await client.close();
    } else {
      _client = client;
    }
  }

  Future<void> pair(String pin) => _run(() => _pair(pin));

  Future<void> _pair(String pin) async {
    final client = _client;
    if (client == null || paired) return;
    final epoch = _epoch;
    _pairing = true;
    try {
      await client.pair(pin);
      if (_disposed || client != _client) return;
      await _engine.forget();
      if (_disposed || client != _client) return;
      _identity = client.digest;
      _secret = client.secret;
      _schedule();
      _notify();
    } finally {
      _pairing = false;
    }
    if (epoch != _epoch) return;
    await _persist();
    if (epoch == _epoch && !paused) await _exchange();
  }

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
    final epoch = _epoch;
    final next = _address(ip).address;
    await _disconnect();
    if (epoch != _epoch) return;
    address = next;
    await _persist();
    if (epoch == _epoch && !_paused) await _exchange();
  });

  Future<void> _disconnect() async {
    final host = _host, client = _client;
    _host = null;
    _client = null;
    _player = null;
    await Future.wait<void>([
      if (host != null) host.close(),
      if (client != null) client.close(),
      for (final request in _requests.toList()) request.close(),
      if (_current case final engine?) engine.stop(),
    ]);
  }

  Future<void> cancelInvitation() async {
    // Dismissing a dialog cannot interrupt startup or discard the returned
    // secret after the user has submitted a code and the host accepted it.
    if (paired || _disposed || _restoring || _pairing || _forgetting) return;
    _epoch++;
    _working = false;
    error = null;
    address = '';
    await _disconnect();
    _notify();
  }

  Future<void> pause(bool value) async {
    if (!paired || _disposed || _forgetting || paused == value) return;
    final epoch = ++_epoch;
    _working = true;
    _paused = value;
    _schedule();
    _notify();
    await _disconnect();
    if (epoch != _epoch) return;
    _working = false;
    await _run(() async {
      await _persist();
      if (epoch == _epoch && !value) await _exchange();
    });
    _notify();
  }

  Future<void> forget() async {
    if (_disposed || _forgetting) return;
    _forgetting = true;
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
      _remoteEnabled = false;
      address = '';
      last = null;
      error = null;
      _paused = false;
      await _engine.forget();
    } on Object catch (e) {
      error = e;
    } finally {
      _forgetting = false;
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
