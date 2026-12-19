import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../../../l10n/l10n.dart';
import '../../library/data/library_scanner.dart';
import '../application/file_transfers.dart';
import 'oauth.dart';
import 'online_config.dart';

typedef DiskChallenge = ({String code, String device, int interval, int lifetime});
typedef DiskPage = ({List<DiskAudio> files, int? next});

/// Independent from Yandex Music. The OAuth token never reaches the file host.
class YandexDisk {
  YandexDisk(this.config, this.tokens, {http.Client Function()? client}) : _client = client ?? http.Client.new;
  final OnlineConfig config;
  final TokenStore tokens;
  final http.Client Function() _client;
  static const _timeout = Duration(seconds: 25);
  static const _key = 'prism.oauth.yandexDisk';
  static const pageSize = 100;
  static final verification = Uri.https('oauth.yandex.ru', '/device');
  bool get configured => config.diskClientId.isNotEmpty && config.diskClientSecret.isNotEmpty;
  Future<bool> connected() async => (await tokens.read(_key))?.isNotEmpty == true;
  Future<void> disconnect() => tokens.delete(_key);

  // Android app storage is normally hidden. Accept a user-selected OAuth
  // configuration for this sign-in only, without copying unrelated keys.
  static const configLimit = 64 * 1024;
  YandexDisk withClientFile(List<int> bytes) {
    if (bytes.length > configLimit) throw const FormatException();
    final json = jsonDecode(utf8.decode(bytes));
    if (json is! Map<String, dynamic>) throw const FormatException();
    final settings = OnlineConfig.fromJson({'yandexDisk': json['yandexDisk']});
    final instance = YandexDisk(settings, tokens, client: _client);
    if (!instance.configured) throw const FormatException();
    return instance;
  }

  Future<Map<String, dynamic>> _json(http.Request request, {bool polling = false}) async {
    final client = _client();
    request.followRedirects = false;
    try {
      final response = await client.send(request).timeout(_timeout);
      if (response.statusCode == 401 &&
          request.url.host == 'cloud-api.yandex.net' &&
          request.headers.containsKey('Authorization')) {
        final current = await tokens.read(_key);
        if (current != null && request.headers['Authorization'] == 'OAuth $current') {
          await disconnect();
        }
      }
      if (response.statusCode != 200 && !(polling && response.statusCode == 400)) {
        throw FormatException(l10n.diskError);
      }
      final bytes = await response.stream.toBytes().timeout(_timeout);
      final result = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      if (response.statusCode != 200 && result['error'] != 'authorization_pending') {
        throw FormatException(l10n.diskError);
      }
      return result;
    } finally {
      client.close();
    }
  }

  Future<DiskChallenge> start() async {
    if (!configured) throw FormatException(l10n.diskSetup);
    final data = await _json(
      http.Request('POST', Uri.https('oauth.yandex.ru', '/device/code'))
        ..bodyFields = {'client_id': config.diskClientId, 'scope': 'cloud_api:disk.read'},
    );
    return (
      code: data['user_code'] as String,
      device: data['device_code'] as String,
      interval: (data['interval'] as int? ?? 5).clamp(1, 600),
      lifetime: (data['expires_in'] as int).clamp(1, 600),
    );
  }

  Future<bool> poll(DiskChallenge challenge, {required bool Function() active}) async {
    final data = await _json(
      http.Request('POST', Uri.https('oauth.yandex.ru', '/token'))
        ..bodyFields = {
          'grant_type': 'device_code',
          'code': challenge.device,
          'client_id': config.diskClientId,
          'client_secret': config.diskClientSecret,
        },
      polling: true,
    );
    if (!active() || data['error'] == 'authorization_pending') return false;
    final token = data['access_token'] as String;
    if (token.isEmpty) throw FormatException(l10n.diskError);
    await tokens.write(_key, token);
    return true;
  }

  Future<Map<String, dynamic>> _get(String endpoint, Map<String, String> params, {String? session}) async {
    final token = await tokens.read(_key);
    if (token == null ||
        token.isEmpty ||
        (session != null && session != sha256.convert(utf8.encode(token)).toString())) {
      throw FormatException(l10n.diskError);
    }
    return _json(
      http.Request('GET', Uri.https('cloud-api.yandex.net', '/v1/disk/resources/$endpoint', params))
        ..headers['Authorization'] = 'OAuth $token',
    );
  }

  static bool publicLink(String text) {
    final link = Uri.tryParse(text.trim());
    if (link == null ||
        link.scheme != 'https' ||
        link.port != 443 ||
        link.userInfo.isNotEmpty ||
        !const {
          'disk.yandex.ru',
          'disk.yandex.com',
          'disk.yandex.kz',
          'disk.yandex.by',
          'yadi.sk',
          'disk.360.yandex.ru',
        }.contains(link.host)) {
      return false;
    }
    return link.pathSegments.length >= 2 &&
        const {'d', 'i'}.contains(link.pathSegments.first) &&
        link.pathSegments[1].isNotEmpty;
  }

  Future<Map<String, dynamic>> _shared(String key, String endpoint, Map<String, String> params) {
    if (!publicLink(key)) throw FormatException(l10n.diskError);
    return _json(
      http.Request(
        'GET',
        Uri.https('cloud-api.yandex.net', '/v1/disk/public/resources$endpoint', {'public_key': key, ...params}),
      ),
    );
  }

  Future<DiskPage> list(int offset, {String? publicKey}) async {
    final params = {'offset': '$offset', 'limit': '$pageSize'};
    final List rows;
    String? session;
    var single = false;
    if (publicKey != null) {
      final page = await _shared(publicKey, '', params);
      if (page['type'] == 'file') {
        rows = [
          {...page, 'path': '/'},
        ];
        single = true;
      } else {
        rows = page['_embedded']['items'] as List;
      }
    } else {
      final token = await tokens.read(_key);
      if (token == null) throw FormatException(l10n.diskError);
      session = sha256.convert(utf8.encode(token)).toString();
      final page = await _get('files', {
        ...params,
        'media_type': 'audio',
        'fields': 'items.name,items.path,items.size,items.sha256',
      }, session: session);
      rows = page['items'] as List;
    }
    final files = <DiskAudio>[];
    for (final row in rows.whereType<Map>()) {
      final name = row['name'], path = row['path'], size = row['size'];
      if (name is! String ||
          path is! String ||
          size is! int ||
          size <= 0 ||
          !path.startsWith(publicKey == null ? 'disk:/' : '/') ||
          !isSupportedAudioFile(name) ||
          name != p.windows.basename(name) ||
          name.contains(':') ||
          name.contains('\u0000')) {
        continue;
      }
      files.add(
        DiskAudio._(this, name, single ? '/$name' : path, size, row['sha256'] as String?, publicKey, single, session),
      );
    }
    return (files: files, next: rows.length < pageSize ? null : offset + rows.length);
  }

  static bool _trusted(Uri u) =>
      u.scheme == 'https' &&
      u.userInfo.isEmpty &&
      u.port == 443 &&
      ['yandex.net', 'yandex.ru', 'yandex.com', 'yandexcloud.net'].any((host) => u.host.endsWith('.$host'));

  Stream<List<int>> _download(DiskAudio file) async* {
    final client = _client();
    try {
      final key = file._publicKey;
      final data = key == null
          ? await _get('download', {'path': file.path}, session: file._session)
          : await _shared(key, '/download', {if (!file._single) 'path': file.path});
      var uri = Uri.parse(data['href'] as String);
      for (var hop = 0; hop < 5; hop++) {
        if (!_trusted(uri)) throw FormatException(l10n.diskError);
        final response = await client.send(http.Request('GET', uri)..followRedirects = false).timeout(_timeout);
        if (response.isRedirect && response.headers['location'] != null) {
          uri = uri.resolve(response.headers['location']!);
          await response.stream.listen(null).cancel();
          continue;
        }
        if (response.statusCode != 200 || (response.contentLength != null && response.contentLength != file._size)) {
          throw FormatException(l10n.diskChanged);
        }
        yield* response.stream.timeout(_timeout);
        return;
      }
    } finally {
      client.close();
    }
    throw FormatException(l10n.diskError);
  }
}

class DiskAudio implements AudioFileSource, VerifiedAudio {
  DiskAudio._(
    this._disk,
    this.name,
    this.path,
    this._size,
    this.sha256Hex,
    this._publicKey,
    this._single,
    this._session,
  );
  final String? _publicKey, _session;
  final bool _single;
  final YandexDisk _disk;
  @override
  final String name;
  final String path;
  final int _size;
  @override
  final String? sha256Hex;
  @override
  Future<int> length() async => _size;
  @override
  Stream<List<int>> open() async* {
    try {
      yield* _disk._download(this);
    } on Object {
      // A transport exception may include a signed URL. Never surface it.
      throw FormatException(l10n.diskError);
    }
  }
}
