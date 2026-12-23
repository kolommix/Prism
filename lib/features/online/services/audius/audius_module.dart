import 'dart:async';
import 'dart:io';

import '../../../library/domain/track.dart';
import '../../data/online_http.dart';
import '../../domain/external_track.dart';
import '../../domain/online_error.dart';
import '../music_service_module.dart';

const audiusSourceId = 'audius';

/// Only public, unrestricted streams. Do not retain signed playback URLs.
/// The public page remains shareable. Its fragment identifies the recording.
class AudiusModule extends MusicServiceModule {
  AudiusModule(this.http, {this.downloadsOnly = false});
  final OnlineHttp http;
  final bool downloadsOnly;
  static const host = 'api.audius.co';
  static final _id = RegExp(r'^[A-Za-z0-9]{1,40}$');
  @override
  OnlineService get service => OnlineService.audius;
  @override
  String get playableSourceId => audiusSourceId;
  @override
  Set<ModuleFeature> get features => const {ModuleFeature.search, ModuleFeature.stream};

  @override
  Future<List<Track>> search(String query, {int limit = 15}) async {
    if (query.trim().isEmpty || limit < 1) return const [];
    final count = limit.clamp(1, 40);
    final json = await http.getJson(
      Uri.https(host, '/v1/tracks/search', {'query': query.trim(), 'limit': '$count'}),
      service: service,
    );
    final rows = json['data'];
    if (rows is! List) throw OnlineException(OnlineErrorKind.badResponse, service: service);
    final found = <String, Track>{};
    for (final row in rows.whereType<Map>()) {
      if (downloadsOnly && !canDownload(row)) continue;
      final track = _publicTrack(row);
      if (track == null) continue;
      found[row['id'] as String] = track;
      if (found.length == count) break;
    }
    return found.values.toList(growable: false);
  }

  // is_downloadable alone includes purchases and follower-only downloads.
  static bool canDownload(Map row) {
    final access = row['access'];
    return row['is_downloadable'] == true &&
        row['is_download_gated'] == false &&
        row['download_conditions'] == null &&
        access is Map &&
        access['download'] == true;
  }

  /// Always resolve permission again. The API sends us to a current replica.
  /// Do not save the preview stream or retain the signed URL.
  @override
  Future<String> download(Track track, String targetPathWithoutExt) async {
    final page = Uri.tryParse(track.uri);
    final denied = OnlineException(OnlineErrorKind.notFound, service: service);
    if (!downloadsOnly ||
        track.sourceId != audiusSourceId ||
        page == null ||
        page.scheme != 'https' ||
        page.host != 'audius.co' ||
        !_id.hasMatch(page.fragment)) {
      throw denied;
    }
    final path = '/v1/tracks/${page.fragment}';
    final meta = await http.getJson(Uri.https(host, path), service: service);
    final row = meta['data'];
    if (row is! Map || row['id'] != page.fragment || !canDownload(row) || _publicTrack(row) == null) throw denied;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    final part = File('$targetPathWithoutExt.part');
    const maxBytes = 256 * 1024 * 1024;
    try {
      final request = await client.getUrl(Uri.https(host, '$path/download'));
      final response = await request.close().timeout(const Duration(seconds: 25));
      if (response.statusCode == 429) throw OnlineException(OnlineErrorKind.rateLimited, service: service);
      if (response.statusCode >= 500) throw OnlineException(OnlineErrorKind.server, service: service);
      if (response.statusCode != 200 || response.contentLength > maxBytes) throw denied;
      final sink = part.openWrite();
      var received = 0;
      final header = <int>[];
      try {
        await sink.addStream(
          response.timeout(const Duration(seconds: 25)).map((bytes) {
            received += bytes.length;
            if (received > maxBytes) throw denied;
            if (header.length < 16) header.addAll(bytes.take(16 - header.length));
            return bytes;
          }),
        );
      } finally {
        await sink.close();
      }
      if (header.length < 12 || response.contentLength >= 0 && received != response.contentLength) throw denied;
      // Some hosts label a WAV as .mp3. Trust the file signature.
      final start = String.fromCharCodes(header);
      final ext = switch (start) {
        _ when start.startsWith('RIFF') && start.startsWith('WAVE', 8) => 'wav',
        _ when start.startsWith('fLaC') => 'flac',
        _ when start.startsWith('OggS') => 'ogg',
        _ when start.startsWith('ftyp', 4) => 'm4a',
        _ when start.startsWith('ID3') || header.first == 255 && (header[1] & 224) == 224 => 'mp3',
        _ => throw denied,
      };
      await part.rename('$targetPathWithoutExt.$ext');
      return ext;
    } on TimeoutException {
      throw OnlineException(OnlineErrorKind.offline, service: service);
    } on SocketException {
      throw OnlineException(OnlineErrorKind.offline, service: service);
    } on HttpException {
      throw OnlineException(OnlineErrorKind.badResponse, service: service);
    } finally {
      client.close(force: true);
      if (await part.exists()) await part.delete();
    }
  }

  Track? _publicTrack(Map row) {
    final id = row['id'], title = row['title'], slug = row['permalink'];
    if (id is! String ||
        !_id.hasMatch(id) ||
        title is! String ||
        title.trim().isEmpty ||
        slug is! String ||
        !slug.startsWith('/') ||
        slug.startsWith('//') ||
        slug.contains('?') ||
        slug.contains('#') ||
        row['is_streamable'] != true ||
        row['is_available'] == false ||
        row['is_stream_gated'] != false ||
        row['is_unlisted'] == true ||
        row['is_delete'] == true ||
        row['is_scheduled_release'] == true ||
        row['stream_conditions'] != null) {
      return null;
    }
    final user = row['user'], images = row['artwork'];
    final name = user is Map ? user['name'] : null;
    final thumb = images is Map ? images['480x480'] : null;
    final art = thumb is String ? Uri.tryParse(thumb) : null;
    final duration = row['duration'];
    return Track(
      id: 0,
      sourceId: audiusSourceId,
      uri: Uri.https('audius.co', slug).replace(fragment: id).toString(),
      title: title.trim(),
      artist: name is String ? name.trim() : '',
      durationMs: duration is num && duration.isFinite && duration > 0 ? (duration * 1000).round() : 0,
      genre: row['genre'] is String ? row['genre'] as String : '',
      artworkPath:
          art != null &&
              art.scheme == 'https' &&
              art.port == 443 &&
              art.userInfo.isEmpty &&
              art.host.contains('.') &&
              InternetAddress.tryParse(art.host) == null &&
              !art.host.endsWith('.local') &&
              !art.host.endsWith('.localhost') &&
              art.path.startsWith('/content/')
          ? art.toString()
          : null,
    );
  }

  @override
  Future<Track?> sharedRecording(Uri page) async {
    if (page.scheme != 'https' ||
        page.host != 'audius.co' ||
        page.userInfo.isNotEmpty ||
        page.port != 443 ||
        page.hasQuery ||
        page.pathSegments.length < 2 ||
        !_id.hasMatch(page.fragment)) {
      return null;
    }
    final json = await http.getJson(Uri.https(host, '/v1/tracks/${page.fragment}'), service: service);
    final row = json['data'];
    return row is Map && row['id'] == page.fragment ? _publicTrack(row) : null;
  }

  @override
  Future<Uri> streamUri(Track track) async {
    final page = Uri.tryParse(track.uri);
    if (track.sourceId != audiusSourceId ||
        page == null ||
        page.scheme != 'https' ||
        page.host != 'audius.co' ||
        page.userInfo.isNotEmpty ||
        page.port != 443 ||
        !_id.hasMatch(page.fragment)) {
      throw OnlineException(OnlineErrorKind.notFound, service: service);
    }
    return Uri.https(host, '/v1/tracks/${page.fragment}/stream');
  }
}
