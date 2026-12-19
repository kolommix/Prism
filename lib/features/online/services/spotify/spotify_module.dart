import '../../data/oauth.dart';
import '../../data/online_http.dart';
import '../../domain/external_track.dart';
import '../../domain/link_parser.dart';
import '../../domain/online_error.dart';
import '../music_service_module.dart';
import '../../../../l10n/l10n.dart';

/// Spotify: login (PKCE, no client secret), then playlists, liked songs and
/// saved albums as *metadata*. Prism never plays or extracts Spotify audio –
/// the account reader only matches tracks in the user's local library.
///
/// Visibility and the app's registered access determine which playlists
/// can be read. Keep these transfers within the user's own library.
class SpotifyModule extends MusicServiceModule {
  SpotifyModule({
    required String clientId,
    required int port,
    required TokenStore store,
    required OnlineHttp http,
    required BrowserLauncher launch,
  }) : _auth = OAuthClient(
         service: OnlineService.spotify,
         authorizeUrl: Uri.parse('https://accounts.spotify.com/authorize'),
         tokenUrl: Uri.parse('https://accounts.spotify.com/api/token'),
         clientId: clientId,
         scopes: const ['playlist-read-private', 'playlist-read-collaborative', 'user-library-read'],
         port: port,
         store: store,
         http: http,
         launch: launch,
       );

  final OAuthClient _auth;
  static final _api = Uri.parse('https://api.spotify.com/v1/');

  String get redirectUri => _auth.redirectUri;

  @override
  OnlineService get service => OnlineService.spotify;

  @override
  Set<ModuleFeature> get features => const {
    ModuleFeature.login,
    ModuleFeature.myPlaylists,
    ModuleFeature.likes,
    ModuleFeature.savedAlbums,
    ModuleFeature.links,
    ModuleFeature.catalogSearch,
  };

  @override
  Future<List<ExternalTrack>> catalogSearch(String query, {int limit = 10}) async {
    if (query.trim().isEmpty || limit < 1) return const [];
    if (!await _auth.isLoggedIn) throw OnlineException(OnlineErrorKind.auth, service: service);
    final size = limit.clamp(1, 10);
    final json = await _get(
      Uri(path: 'search', queryParameters: {'q': query.trim(), 'limit': '$size', 'type': 'track'}).toString(),
    );
    final tracks = json['tracks'];
    if (tracks is! Map || tracks['items'] is! List) {
      throw OnlineException(OnlineErrorKind.badResponse, service: service);
    }
    final songs = <String, ExternalTrack>{};
    for (final row in (tracks['items'] as List).whereType<Map<String, dynamic>>()) {
      try {
        final song = _track(row);
        final id = song?.externalId;
        if (song != null && id != null && RegExp(r'^[a-zA-Z0-9]+$').hasMatch(id)) songs[id] = song;
      } on TypeError {
        continue;
      }
      if (songs.length == size) break;
    }
    return songs.values.toList(growable: false);
  }

  Future<Map<String, dynamic>> _get(String path) {
    final uri = _api.resolve(path);
    if (uri.origin != _api.origin || !uri.path.startsWith('/v1/')) {
      throw OnlineException(OnlineErrorKind.badResponse, service: service);
    }
    return _auth.getJson(uri);
  }

  @override
  Future<AccountInfo?> account() async {
    if (!await _auth.isLoggedIn) return null;
    try {
      final me = await _get('me');
      return AccountInfo(
        name: me['display_name'] as String? ?? me['id'] as String? ?? l10n.spotifyUser,
        avatar: _image(me['images']),
      );
    } on OnlineException catch (e) {
      // Offline: still connected, just can't show the name right now.
      if (e.isTransient) return AccountInfo(name: l10n.connected, detail: 'offline');
      rethrow;
    }
  }

  @override
  Future<AccountInfo> connect() async {
    await _auth.login();
    return (await account())!;
  }

  @override
  Future<void> disconnect() => _auth.logout();

  Stream<List<Map<String, dynamic>>> _pages(String first, {Map<String, dynamic>? initial}) async* {
    String? next = first;
    final seen = <String>{};
    var count = 0;
    int? total;
    while (next != null) {
      if (!seen.add(next) || count >= 10000) throw OnlineException(OnlineErrorKind.badResponse, service: service);
      final page = initial ?? await _get(next);
      initial = null;
      final rows = page['items'];
      total ??= (page['total'] as num?)?.toInt();
      next = page['next'] as String?;
      if (rows is! List || (rows.isEmpty && next != null)) {
        throw OnlineException(OnlineErrorKind.badResponse, service: service);
      }
      count += rows.length;
      if (next == null && total != null && count != total) {
        throw OnlineException(OnlineErrorKind.badResponse, service: service);
      }
      yield rows.cast<Map<String, dynamic>>();
    }
  }

  Future<List<Map<String, dynamic>>> _all(String path) => _pages(path).expand((p) => p).toList();

  @override
  Future<List<RemotePlaylistInfo>> myPlaylists() async => [
    for (final p in await _all('me/playlists?limit=50'))
      RemotePlaylistInfo(
        service: service,
        id: p['id'] as String,
        name: p['name'] as String? ?? l10n.playlist2,
        trackCount: _total(p['items']) ?? _total(p['tracks']),
        owner: (p['owner'] as Map?)?['display_name'] as String?,
        artworkUrl: _image(p['images']),
      ),
  ];

  @override
  Future<List<RemotePlaylistInfo>> savedAlbums() async => [
    for (final row in await _all('me/albums?limit=50'))
      if (row['album'] case final Map<String, dynamic> a)
        RemotePlaylistInfo(
          service: service,
          id: a['id'] as String,
          name: a['name'] as String? ?? l10n.album,
          trackCount: (a['total_tracks'] as num?)?.toInt(),
          owner: _artists(a['artists']).join(', '),
          artworkUrl: _image(a['images']),
        ),
  ];

  @override
  Future<ImportedList> likedSongs() => MusicServiceModule.collect(likesPages());

  @override
  Stream<ImportedList> likesPages() async* {
    await for (final page in _pages('me/tracks?limit=50')) {
      yield ImportedList(
        name: l10n.likedSongsSpotify,
        origin: service,
        sourceUrl: 'https://open.spotify.com/collection/tracks',
        tracks: [for (final row in page) ?_rowTrack(row)],
      );
    }
  }

  @override
  Future<ImportedList> fetchList(RemotePlaylistInfo info, {bool album = false}) =>
      MusicServiceModule.collect(collectionPages(info, album: album));

  @override
  Stream<ImportedList> collectionPages(RemotePlaylistInfo info, {bool album = false}) =>
      album ? _album(info.id) : _playlist(info.id);

  @override
  Stream<ImportedList> linkPages(ParsedLink link) => switch (link.kind) {
    LinkKind.playlist => _playlist(link.id),
    LinkKind.album => _album(link.id),
    LinkKind.likes => likesPages(),
    _ => super.linkPages(link),
  };

  @override
  Future<ImportedList> openLink(ParsedLink link) async {
    switch (link.kind) {
      case LinkKind.playlist:
        return MusicServiceModule.collect(_playlist(link.id));
      case LinkKind.album:
        return MusicServiceModule.collect(_album(link.id));
      case LinkKind.likes:
        return likedSongs();
      case LinkKind.track:
        final t = _track(await _get('tracks/${link.id}'));
        if (t == null) throw OnlineException(OnlineErrorKind.notFound, service: service);
        return ImportedList(name: t.title, origin: service, tracks: [t], sourceUrl: link.url.toString());
      case LinkKind.shortLink:
        throw OnlineException(OnlineErrorKind.unsupported, service: service, message: l10n.openTheSpotifyLinkInA);
    }
  }

  Stream<ImportedList> _playlist(String id) async* {
    try {
      final meta = await _get('playlists/$id?fields=name,owner(display_name)');
      var path = 'playlists/$id/items?limit=50';
      Map<String, dynamic> first;
      try {
        first = await _get(path);
      } on OnlineException catch (e) {
        if (e.kind != OnlineErrorKind.notFound) rethrow;
        path = 'playlists/$id/tracks?limit=50';
        first = await _get(path);
      }
      await for (final page in _pages(path, initial: first)) {
        yield ImportedList(
          name: meta['name'] as String? ?? l10n.spotifyPlaylist,
          origin: service,
          sourceUrl: 'https://open.spotify.com/playlist/$id',
          tracks: [for (final row in page) ?_rowTrack(row)],
        );
      }
    } on OnlineException catch (e) {
      throw _devModeHint(e);
    }
  }

  OnlineException _devModeHint(OnlineException e) =>
      e.kind == OnlineErrorKind.forbidden || e.kind == OnlineErrorKind.notFound
      ? OnlineException(e.kind, service: service, message: l10n.spotifyOnlyLetsSmallDevelopmentMode)
      : e;

  Stream<ImportedList> _album(String id) async* {
    final a = await _get('albums/$id');
    final albumName = a['name'] as String? ?? '';
    final art = _image(a['images']);
    final first = a['tracks'] as Map<String, dynamic>? ?? const {};
    await for (final rows in _pages('albums/$id/tracks', initial: first)) {
      yield ImportedList(
        name: '$albumName – ${_artists(a['artists']).join(', ')}',
        origin: service,
        sourceUrl: 'https://open.spotify.com/album/$id',
        tracks: [for (final t in rows) ?_track(t, albumName: albumName, art: art)],
      );
    }
  }

  /// A playlist / library row: song under `item` (2026) or `track` (older).
  ExternalTrack? _rowTrack(Map<String, dynamic> row) {
    final t = row['item'] is Map ? row['item'] : row['track'];
    if (t is! Map<String, dynamic>) throw OnlineException(OnlineErrorKind.badResponse, service: service);
    if (t['type'] == 'episode') return null;
    return _track(t) ?? (throw OnlineException(OnlineErrorKind.badResponse, service: service));
  }

  ExternalTrack? _track(Map<String, dynamic> t, {String? albumName, String? art}) {
    // Skip podcast episodes and empty rows.
    if (t['type'] != null && t['type'] != 'track') return null;
    final name = t['name'] as String?;
    if (name == null || name.isEmpty) return null;
    final album = t['album'] as Map<String, dynamic>?;
    final id = t['id'] as String?;
    return ExternalTrack(
      service: service,
      libraryOnly: true,
      title: name,
      artists: _artists(t['artists']),
      album: albumName ?? album?['name'] as String? ?? '',
      durationMs: (t['duration_ms'] as num?)?.toInt() ?? 0,
      externalId: id,
      isrc: (t['external_ids'] as Map?)?['isrc'] as String?,
      url: id == null ? null : 'https://open.spotify.com/track/$id',
      artworkUrl: art ?? _image(album?['images']),
    );
  }

  static List<String> _artists(Object? list) => [
    for (final a in (list as List? ?? const []))
      if (a is Map && a['name'] is String) a['name'] as String,
  ];

  static String? _image(Object? images) {
    if (images is! List || images.isEmpty) return null;
    final first = images.first;
    return first is Map ? first['url'] as String? : null;
  }

  static int? _total(Object? o) => o is Map ? (o['total'] as num?)?.toInt() : null;
}
