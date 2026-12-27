import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:basic_utils/basic_utils.dart' show CryptoUtils, ECPrivateKey, ECPublicKey, X509Utils;
import 'package:crypto/crypto.dart';

import 'library_sync.dart';

const _port = 47810;
const _deadline = Duration(seconds: 12);
const _idle = Duration(minutes: 10);
final _random = Random.secure();

bool isPrivateAddress(InternetAddress address) {
  if (address.type != InternetAddressType.IPv4) return false;
  final b = address.rawAddress;
  return b[0] == 10 || b[0] == 192 && b[1] == 168 || b[0] == 172 && b[1] >= 16 && b[1] <= 31;
}

Future<List<InternetAddress>> localAddresses() async {
  final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
  return {
    for (final net in interfaces)
      for (final addr in net.addresses)
        if (isPrivateAddress(addr)) addr,
  }.toList()..sort((a, b) => b.rawAddress[0].compareTo(a.rawAddress[0]));
}

String lanFingerprint(String digest) =>
    [for (var i = 0; i < 16; i += 4) digest.substring(i, i + 4)].join(' ').toUpperCase();

/// The manual sender creates a fresh identity for every invitation. A linked
/// device can keep its identity with the pairing secret in secure storage.
class LanIdentity {
  LanIdentity._(this._cert, this._key);
  final String _cert, _key;

  String encode() => jsonEncode([_cert, _key]);

  factory LanIdentity.decode(String encoded) {
    if (jsonDecode(encoded) case [String cert, String key]) {
      return LanIdentity._(cert, key);
    }
    throw const FormatException();
  }

  SecurityContext get context => SecurityContext(withTrustedRoots: false)
    ..useCertificateChainBytes(utf8.encode(_cert))
    ..usePrivateKeyBytes(utf8.encode(_key));

  String get fingerprint => lanFingerprint(digest);
  String get digest {
    final der = base64Decode(_cert.split('\n').where((s) => !s.startsWith('---')).join().replaceAll(RegExp(r'\s'), ''));
    return sha256.convert(der).toString();
  }

  static LanIdentity generate({int days = 1}) {
    final pair = CryptoUtils.generateEcKeyPair();
    final private = pair.privateKey as ECPrivateKey;
    final csr = X509Utils.generateEccCsrPem({'CN': 'Prism local sync'}, private, pair.publicKey as ECPublicKey);
    final cert = X509Utils.generateSelfSignedCertificate(
      private,
      csr,
      days,
      cA: false,
      notBefore: DateTime.now().toUtc().subtract(const Duration(minutes: 10)),
    );
    return LanIdentity._(cert, CryptoUtils.encodeEcPrivateKeyToPem(private));
  }
}

class LanSender {
  LanSender._(this._server, this._snapshot, this._manifest, this.fingerprint, this._changed) {
    _resetTimeout();
    _server.idleTimeout = const Duration(seconds: 30);
    _server.listen((request) => unawaited(_handle(request)), onError: (Object _) {});
  }
  final HttpServer _server;
  final LibrarySnapshot _snapshot;
  final List<int> _manifest;
  final void Function()? _changed;
  final String fingerprint;
  final String pin = _random.nextInt(100000000).toString().padLeft(8, '0');
  InternetAddress get address => _server.address;
  int get port => _server.port;
  String? _bearer;
  InternetAddress? _peer;
  Timer? _timer;
  int _failed = 0;
  bool _sending = false;
  bool _closed = false;
  bool get closed => _closed;
  bool get paired => _bearer != null;
  int sent = 0;

  static Future<LanSender> start(
    InternetAddress address,
    LibrarySnapshot snapshot, {
    void Function()? changed,
    int port = _port,
  }) async {
    if (!isPrivateAddress(address) && !address.isLoopback) throw const FormatException();
    final bytes = utf8.encode(snapshot.encode());
    final id = await Isolate.run(LanIdentity.generate);
    final server = await HttpServer.bindSecure(address, port, id.context);
    return LanSender._(server, snapshot, bytes, id.fingerprint, changed);
  }

  void _resetTimeout() {
    _timer?.cancel();
    if (!_closed) _timer = Timer(_idle, () => unawaited(close()));
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _timer?.cancel();
    _bearer = null;
    _changed?.call();
    await _server.close(force: true);
  }

  Future<void> _handle(HttpRequest request) async {
    final out = request.response;
    var stop = false;
    try {
      out.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
      final peer = request.connectionInfo?.remoteAddress;
      if (_closed ||
          peer == null ||
          !(isPrivateAddress(peer) || peer.isLoopback) ||
          request.headers.value('origin') != null ||
          request.uri.hasQuery ||
          request.contentLength > 0 ||
          request.headers.chunkedTransferEncoding) {
        out.statusCode = HttpStatus.forbidden;
        return;
      }
      final auth = request.headers.value(HttpHeaders.authorizationHeader);
      if (request.method == 'POST' && request.uri.path == '/pair' && !paired) {
        if (auth != 'Prism $pin') {
          out.statusCode = HttpStatus.unauthorized;
          if (++_failed >= 5) stop = true;
          return;
        }
        _peer = peer;
        _bearer = base64Url.encode(List.generate(32, (_) => _random.nextInt(256)));
        _changed?.call();
        _resetTimeout();
        out.headers.set('X-Prism-Session', _bearer!);
        out.headers.contentType = ContentType.json;
        out.contentLength = _manifest.length;
        out.add(_manifest);
        return;
      }
      if (!paired || peer != _peer || auth != 'Bearer $_bearer') {
        out.statusCode = HttpStatus.forbidden;
        return;
      }
      if (request.method == 'POST' && request.uri.path == '/done') {
        stop = true;
        return;
      }
      // Never resolve a supplied path. Only whole files from the explicitly
      // offered snapshot can be served, by their bounded numeric index.
      final number = RegExp(r'^/audio/([0-9]{1,6})$').firstMatch(request.uri.path)?.group(1);
      final source = number == null ? null : _snapshot.audio[int.parse(number)];
      final file = source?.original;
      if (request.method != 'GET' || source == null || file == null) {
        out.statusCode = HttpStatus.notFound;
        return;
      }
      if (_sending) {
        out.statusCode = HttpStatus.conflict;
        return;
      }
      _sending = true;
      try {
        if (await file.length() != source.size ||
            await FileSystemEntity.type(file.path, followLinks: false) != FileSystemEntityType.file) {
          out.statusCode = HttpStatus.gone;
          return;
        }
        _resetTimeout();
        out.contentLength = source.size;
        out.headers.contentType = ContentType.binary;
        await out.addStream(file.openRead(0, source.size)).timeout(_idle);
        sent++;
        _changed?.call();
        _resetTimeout();
      } finally {
        _sending = false;
      }
    } on Object {
      try {
        out.statusCode = HttpStatus.badRequest;
      } on Object {
        /* The socket was closed. */
      }
    } finally {
      try {
        await out.close();
      } on Object {
        /* The receiver left. */
      }
      if (stop) await close();
    }
  }
}

class LanReceiver {
  LanReceiver._(this._address, this._portNumber, String digest) : fingerprint = lanFingerprint(digest) {
    // No HTTP proxy, redirects, DNS, global trust changes or fallback to
    // unpinned certificates. Only this one private IP and certificate qualify.
    _client = HttpClient(context: SecurityContext(withTrustedRoots: false))
      ..connectionTimeout = _deadline
      ..findProxy = ((_) => 'DIRECT')
      ..badCertificateCallback = (cert, host, port) =>
          host == _address.address && port == _portNumber && sha256.convert(cert.der).toString() == digest;
  }
  final InternetAddress _address;
  final int _portNumber;
  final String fingerprint;
  late final HttpClient _client;
  String? _token;
  bool _closed = false;
  bool get paired => _token != null;

  // Fetch only the untrusted peer certificate. Require the user to compare
  // its fingerprint with the sender's screen before submitting the PIN.
  static Future<LanReceiver> inspect(String ip, {int port = _port, bool loopback = false}) async {
    final (address, digest) = await inspectLanCertificate(ip, port, loopback: loopback);
    return LanReceiver._(address, port, digest);
  }

  Future<HttpClientResponse> _request(String path, {String? pin}) async {
    if (_closed) throw const FormatException();
    final method = path.startsWith('/audio/') ? 'GET' : 'POST';
    final request = await _client
        .openUrl(method, Uri(scheme: 'https', host: _address.address, port: _portNumber, path: path))
        .timeout(_deadline);
    request.followRedirects = false;
    request.contentLength = 0;
    request.headers.set(HttpHeaders.authorizationHeader, pin == null ? 'Bearer $_token' : 'Prism $pin');
    final response = await request.close().timeout(_deadline);
    if (response.statusCode != 200) {
      await response.listen(null).cancel();
      throw FormatException('HTTP ${response.statusCode}');
    }
    return response;
  }

  Future<LibrarySnapshot> pair(String pin) async {
    if (paired || !RegExp(r'^[0-9]{8}$').hasMatch(pin)) throw const FormatException();
    final response = await _request('/pair', pin: pin);
    final token = response.headers.value('X-Prism-Session');
    if (token == null ||
        !RegExp(r'^[a-zA-Z0-9_-]{43}=$').hasMatch(token) ||
        response.contentLength < 1 ||
        response.contentLength > LibrarySnapshot.maxBytes) {
      await response.listen(null).cancel();
      throw FormatException('HTTP ${response.statusCode}');
    }
    final bytes = <int>[];
    await for (final part in response.timeout(_deadline)) {
      if (bytes.length + part.length > LibrarySnapshot.maxBytes) throw const FormatException();
      bytes.addAll(part);
    }
    if (bytes.length != response.contentLength) throw const FormatException();
    _token = token;
    return LibrarySnapshot.decode(bytes, receive: _audio);
  }

  Stream<List<int>> _audio(int index) async* {
    if (!paired) throw const FormatException();
    final response = await _request('/audio/$index');
    yield* response.timeout(const Duration(seconds: 45));
  }

  Future<void> close() async {
    if (_closed) return;
    try {
      if (paired) {
        await (await _request('/done').timeout(const Duration(seconds: 2)))
            .drain<void>()
            .timeout(const Duration(seconds: 2));
      }
    } on Object {
      /* The sender may have stopped already. */
    } finally {
      _closed = true;
      _token = null;
      _client.close(force: true);
    }
  }
}

Future<(InternetAddress, String)> inspectLanCertificate(String ip, int port, {bool loopback = false}) async {
  final address = InternetAddress.tryParse(ip.trim());
  if (address == null || !(isPrivateAddress(address) || loopback && address.isLoopback)) {
    throw const FormatException();
  }
  String? digest;
  try {
    final socket = await connectLanTls(address, port, (cert) {
      digest = sha256.convert(cert.der).toString();
      return false;
    });
    socket.destroy();
  } on HandshakeException {
    if (digest != null) return (address, digest!);
  }
  throw const FormatException();
}

/// SecureSocket.connect's timeout covers TCP only. Bound the TLS handshake
/// as well, including when a previously paired IP now belongs to another app.
Future<SecureSocket> connectLanTls(InternetAddress address, int port, bool Function(X509Certificate) check) async {
  final connection = await SecureSocket.startConnect(
    address,
    port,
    context: SecurityContext(withTrustedRoots: false),
    onBadCertificate: check,
  );
  return connection.socket.timeout(
    _deadline,
    onTimeout: () {
      connection.cancel();
      throw TimeoutException('TLS');
    },
  );
}
