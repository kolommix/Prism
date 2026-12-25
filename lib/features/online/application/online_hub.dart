import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/ffmpeg/ffmpeg_runner.dart';
import '../../../core/sources/track_source.dart';
import '../../library/domain/track.dart';
import '../data/oauth.dart';
import '../data/online_config.dart';
import '../data/online_http.dart';
import '../data/stream_cache.dart';
import '../data/stream_proxy.dart';
import '../domain/external_track.dart';
import '../domain/online_error.dart';
import '../services/link_only/link_modules.dart';
import '../services/music_service_module.dart';
import '../services/public_links/public_readers.dart';
import '../services/soundcloud/soundcloud_module.dart';
import '../services/spotify/spotify_module.dart';
import '../services/youtube/data_api_backend.dart';
import '../services/youtube/explode_backend.dart';
import '../services/youtube/youtube_backend.dart';
import '../services/youtube/youtube_module.dart';
import '../services/youtube/ytdlp.dart';
import '../../../l10n/l10n.dart';

import '../services/yandex/yandex_module.dart';
import '../services/audius/audius_module.dart';
import '../../../core/diagnostics/error_log.dart';

/// Feature flags (Settings → Online services). Every service can be switched
/// off on its own; the "personal use only" parts are off by default.
class OnlineFlags {
  const OnlineFlags({
    this.spotify = true,
    this.youtube = true,
    this.youtubeExtractor = false,
    this.soundcloud = true,
    this.audius = false,
    this.deezerLinks = true,
    this.yandex = false,
    this.appleMusicLinks = false,
    this.offlineCache = false,
    this.cacheLimitMb = 2048,
    this.importDownload = false,
    this.audiusImports = false,
  });

  factory OnlineFlags.fromJson(Map<String, dynamic> j) {
    const d = OnlineFlags();
    bool b(String k, bool def) => j[k] is bool ? j[k] as bool : def;
    return OnlineFlags(
      spotify: b('spotify', d.spotify),
      youtube: b('youtube', d.youtube),
      youtubeExtractor: b('youtubeExtractor', d.youtubeExtractor),
      soundcloud: b('soundcloud', d.soundcloud),
      audius: b('audius', d.audius),
      deezerLinks: b('deezerLinks', d.deezerLinks),
      yandex: b('yandex', d.yandex),
      appleMusicLinks: b('appleMusicLinks', d.appleMusicLinks),
      offlineCache: b('offlineCache', d.offlineCache),
      cacheLimitMb: (j['cacheLimitMb'] as num?)?.toInt().clamp(256, 51200) ?? d.cacheLimitMb,
      importDownload: b('importDownload', d.importDownload),
      audiusImports: b('audiusImports', false),
    );
  }

  final bool spotify;
  final bool youtube;

  /// youtube_explode: search/playlists without an API key + playback +
  /// offline copies. Personal use only (against YouTube's Terms).
  final bool youtubeExtractor;
  final bool soundcloud;
  final bool audius;
  final bool deezerLinks;

  /// Yandex Music import: no official API, so off until someone wants it.
  final bool yandex;

  /// Reads public Apple Music web pages (best effort, personal use).
  final bool appleMusicLinks;

  /// Keep a copy of streamed songs after playing them.
  final bool offlineCache;
  final int cacheLimitMb;

  /// Save accepted imports to the library after explicit opt-in.
  final bool importDownload;
  final bool audiusImports;
  bool get saveYoutube => importDownload && youtube && youtubeExtractor;
  bool get saveAudius => audiusImports && audius;
  bool get saveImports => saveYoutube || saveAudius;

  Map<String, Object> toJson() => {
    'spotify': spotify,
    'youtube': youtube,
    'youtubeExtractor': youtubeExtractor,
    'soundcloud': soundcloud,
    'audius': audius,
    'deezerLinks': deezerLinks,
    'yandex': yandex,
    'appleMusicLinks': appleMusicLinks,
    'offlineCache': offlineCache,
    'cacheLimitMb': cacheLimitMb,
    'importDownload': importDownload,
    'audiusImports': audiusImports,
  };

  bool enabled(OnlineService s) => switch (s) {
    OnlineService.spotify => spotify,
    OnlineService.youtube => youtube,
    OnlineService.soundcloud => soundcloud,
    OnlineService.audius => audius,
    OnlineService.deezer => deezerLinks,
    OnlineService.yandex => yandex,
    OnlineService.appleMusic => appleMusicLinks,
    OnlineService.file => true,
  };

  OnlineFlags copyWith({
    bool? spotify,
    bool? youtube,
    bool? youtubeExtractor,
    bool? soundcloud,
    bool? audius,
    bool? deezerLinks,
    bool? yandex,
    bool? appleMusicLinks,
    bool? offlineCache,
    int? cacheLimitMb,
    bool? importDownload,
    bool? audiusImports,
  }) => OnlineFlags(
    spotify: spotify ?? this.spotify,
    youtube: youtube ?? this.youtube,
    youtubeExtractor: youtubeExtractor ?? this.youtubeExtractor,
    soundcloud: soundcloud ?? this.soundcloud,
    audius: audius ?? this.audius,
    deezerLinks: deezerLinks ?? this.deezerLinks,
    yandex: yandex ?? this.yandex,
    appleMusicLinks: appleMusicLinks ?? this.appleMusicLinks,
    offlineCache: offlineCache ?? this.offlineCache,
    cacheLimitMb: cacheLimitMb ?? this.cacheLimitMb,
    importDownload: importDownload ?? this.importDownload,
    audiusImports: audiusImports ?? this.audiusImports,
  );

  OnlineFlags withService(OnlineService s, bool on) => switch (s) {
    OnlineService.spotify => copyWith(spotify: on),
    OnlineService.youtube => copyWith(youtube: on),
    OnlineService.soundcloud => copyWith(soundcloud: on),
    OnlineService.audius => copyWith(audius: on),
    OnlineService.deezer => copyWith(deezerLinks: on),
    OnlineService.yandex => copyWith(yandex: on),
    OnlineService.appleMusic => copyWith(appleMusicLinks: on),
    OnlineService.file => this,
  };
}

enum ModuleState { off, notConfigured, ready, failed }

class ModuleStatus {
  const ModuleStatus(this.state, [this.message]);
  final ModuleState state;
  final String? message;
}

/// Owns the online modules. Each one is built inside its own try/catch from
/// the config file + flags; a module that throws while being built (or later)
/// only marks *itself* as failed. Rebuilt when flags or the config change.
class OnlineHub {
  OnlineHub({
    required this.configLoader,
    required this.prefs,
    required this.tokens,
    required this.http,
    required this.launch,
    required this.cache,
    StreamProxy? proxy,
  }) : proxy = proxy ?? StreamProxy();

  /// Loopback proxy for streams that need chunked range requests (YouTube).
  final StreamProxy proxy;

  final OnlineConfigLoader configLoader;
  final SharedPreferencesAsync prefs;
  final TokenStore tokens;
  final OnlineHttp http;
  final BrowserLauncher launch;
  final StreamCache cache;

  static const _flagsKey = 'online.flags';

  OnlineConfig config = const OnlineConfig();
  OnlineFlags flags = const OnlineFlags();
  final _modules = <OnlineService, MusicServiceModule>{};
  final _status = <OnlineService, ModuleStatus>{};
  final _revisions = StreamController<int>.broadcast();
  int _revision = 0;

  /// Bumps whenever modules, flags or accounts change (UI listens).
  Stream<int> get revisions => _revisions.stream;
  int get revision => _revision;
  void notify() => _revisions.add(++_revision);

  Future<void> init() async {
    // Drop the retired integration's local grant on upgrade. Keep downloaded files.
    const retired = 'prism.oauth.yandexDisk';
    try {
      if (await tokens.read(retired) != null) await tokens.delete(retired);
    } on Object {
      // The OS credential store can be temporarily unavailable. Retry next start.
    }
    try {
      final raw = await prefs.getString(_flagsKey);
      if (raw != null) flags = OnlineFlags.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } on Object catch (e) {
      debugPrint('Online flags unreadable, using defaults: $e');
    }
    config = await configLoader.load();
    _build();
  }

  Future<void> setFlags(OnlineFlags f) async {
    await prefs.setString(_flagsKey, jsonEncode(f.toJson()));
    final old = flags;
    flags = f;
    _build(previous: old);
  }

  Future<void> reloadConfig() async {
    config = await configLoader.load();
    _build();
  }

  ModuleStatus status(OnlineService s) {
    final value = _status[s] ?? const ModuleStatus(ModuleState.off);
    // Messages depend on the active UI language, which can change without
    // interrupting the signed-in modules or current playback.
    if (value.state == ModuleState.ready) return ModuleStatus(ModuleState.ready, _modules[s]?.setupHint);
    if (value.state != ModuleState.notConfigured) return value;
    final key = s == OnlineService.youtube ? l10n.youtubeApikeyOrTurnOnThe : value.message ?? '';
    return ModuleStatus(
      value.state,
      l10n.isMissingIn(key, config.path ?? 'online_config.json', config.error == null ? '' : ' ${config.error}'),
    );
  }

  /// Ready module or null (off / not configured / failed).
  MusicServiceModule? module(OnlineService s) => _modules[s];

  Iterable<MusicServiceModule> get modules => _modules.values;

  /// What opens a pasted link. A public link needs no key, login or switch: a
  /// person pasting it is asking for it. Only reads names, plays nothing.
  /// Throws [OnlineException] when the service can't be read at all yet.
  MusicServiceModule linkReader(OnlineService s) => switch (s) {
    OnlineService.spotify => SpotifyLinkReader(SpotifyPublicReader(http), _modules[s]),
    OnlineService.youtube => _modules[s] ?? YoutubePublicReader(http),
    OnlineService.deezer => _modules[s] ?? DeezerModule(http),
    OnlineService.appleMusic => _modules[s] ?? AppleMusicModule(http),
    OnlineService.yandex => YandexModule(http, MemoryTokenStore()),
    // Its pages hold almost nothing without a key, and that key is not ours to take.
    OnlineService.soundcloud => _modules[s] ?? (throw OnlineException(OnlineErrorKind.notConfigured, service: s)),
    OnlineService.file || OnlineService.audius => throw OnlineException(OnlineErrorKind.unsupported, service: s),
  };

  /// Playback sources approved for import matching. Choosing a source for
  /// manual search doesn't opt it into matching an entire collection.
  List<MusicServiceModule> get playable => [
    if (flags.saveAudius && _modules[OnlineService.audius] is AudiusModule)
      AudiusModule(http, downloadsOnly: true),
    for (final s in const [OnlineService.youtube, OnlineService.soundcloud])
      if (_modules[s] case final m?
          when m.features.contains(ModuleFeature.stream) && m.features.contains(ModuleFeature.search))
        m,
  ];

  List<MusicServiceModule> get searchable => [
    for (final m in _modules.values)
      if (m.features.contains(ModuleFeature.search)) m,
  ];

  Future<Track?> sharedRecording(String raw) async {
    if (raw.length > 1024) return null;
    final page = Uri.tryParse(raw);
    if (page == null || page.scheme != 'https' || page.userInfo.isNotEmpty || page.port != 443 || page.hasQuery) {
      return null;
    }
    final source = switch (page.host) {
      'audius.co' => OnlineService.audius,
      'soundcloud.com' => OnlineService.soundcloud,
      _ => null,
    };
    if (source == null) return null;
    final module = _modules[source];
    if (module == null || !module.features.contains(ModuleFeature.stream)) return null;
    try {
      final track = await module.sharedRecording(page).timeout(const Duration(seconds: 6));
      return identical(module, _modules[source]) ? track : null;
    } on Object {
      // The service may be offline. The session can still match another copy.
      return null;
    }
  }

  void _build({OnlineFlags? previous}) {
    cache.limitBytes = flags.cacheLimitMb * 1024 * 1024;
    if (config.error != null) debugPrint(config.error);
    for (final s in OnlineService.values) {
      if (s == OnlineService.file) continue;
      // Keep other services' in-flight streams and sign-ins alive. Config
      // reloads and explicit retries after a failed setup still rebuild.
      if (previous != null &&
          previous.enabled(s) == flags.enabled(s) &&
          (s != OnlineService.youtube || previous.youtubeExtractor == flags.youtubeExtractor) &&
          status(s).state != ModuleState.failed) {
        continue;
      }
      try {
        _modules.remove(s)?.dispose();
      } on Object {
        // A disposal failure mustn't prevent disabling a module.
      }
      _status.remove(s);
      if (!flags.enabled(s)) {
        _status[s] = const ModuleStatus(ModuleState.off);
        continue;
      }
      try {
        final m = _create(s);
        if (m == null) continue; // _create set notConfigured
        _modules[s] = m;
        _status[s] = const ModuleStatus(ModuleState.ready);
      } on Object catch (e, st) {
        ErrorLog.instance.record(
          e,
          st,
          where: 'online · ${s.name}',
          message: 'Online module ${s.name} failed to start',
        );
        _status[s] = ModuleStatus(ModuleState.failed, describeOnlineError(e));
      }
    }
    notify();
  }

  MusicServiceModule? _create(OnlineService s) {
    void missing(String what) => _status[s] = ModuleStatus(ModuleState.notConfigured, what);
    switch (s) {
      case OnlineService.spotify:
        if (!config.hasSpotify) {
          missing('spotify.clientId');
          return null;
        }
        return SpotifyModule(
          clientId: config.spotifyClientId,
          port: config.spotifyRedirectPort,
          store: tokens,
          http: http,
          launch: launch,
        );
      case OnlineService.youtube:
        final YoutubeBackend? extractor = flags.youtubeExtractor
            ? ExplodeBackend(
                saver: YtDlp.supported
                    ? YtDlp(
                        toolsDir: Directory(p.join(cache.dir.parent.path, 'tools')),
                        ffmpeg: ProcessFfmpegRunner.bundledExecutable(),
                      )
                    : null,
              )
            : null;
        final YoutubeBackend? catalog = config.hasYoutubeApi
            ? DataApiBackend.withKey(config.youtubeApiKey, http)
            : extractor;
        if (catalog == null && (Platform.isAndroid || !config.hasGoogleLogin)) {
          missing('youtube.apiKey');
          return null;
        }
        return YoutubeModule.create(
          catalog: catalog,
          streamer: extractor,
          proxy: extractor == null ? null : proxy,
          googleClientId: Platform.isAndroid ? '' : config.googleClientId,
          googleClientSecret: config.googleClientSecret,
          store: tokens,
          http: http,
          launch: launch,
        );
      case OnlineService.soundcloud:
        if (!config.hasSoundcloud || config.soundcloudClientSecret.isEmpty) {
          missing('soundcloud.clientId / soundcloud.clientSecret');
          return null;
        }
        return SoundcloudModule(
          clientId: config.soundcloudClientId,
          clientSecret: config.soundcloudClientSecret,
          port: config.soundcloudRedirectPort,
          store: tokens,
          http: http,
          launch: launch,
        );
      case OnlineService.deezer:
        return DeezerModule(http);
      case OnlineService.audius:
        return AudiusModule(http);
      case OnlineService.appleMusic:
        return AppleMusicModule(http);
      case OnlineService.yandex:
        return YandexModule(http, MemoryTokenStore());
      case OnlineService.file:
        return null;
    }
  }

  /// One [TrackSource] per streaming service, registered at startup even
  /// when the service is off – so old queue items fail with a clear message
  /// ("YouTube is turned off") instead of "no source registered".
  List<TrackSource> trackSources() => [
    RemoteTrackSource(this, OnlineService.youtube, youtubeSourceId),
    RemoteTrackSource(this, OnlineService.soundcloud, soundcloudSourceId),
    RemoteTrackSource(this, OnlineService.audius, audiusSourceId),
  ];
}

/// Plays tracks of one online service: offline copy first, then the
/// module's stream URL. Optionally saves a copy after a successful resolve.
class RemoteTrackSource extends TrackSource {
  RemoteTrackSource(this._hub, this.service, this.sourceId);

  final OnlineHub _hub;
  final OnlineService service;
  final String sourceId;

  @override
  String get id => sourceId;
  @override
  String get displayName => service.label;
  @override
  Set<TrackSourceCapability> get capabilities => const {
    TrackSourceCapability.search,
    TrackSourceCapability.requiresNetwork,
  };

  MusicServiceModule _module() {
    final m = _hub.module(service);
    if (m == null) {
      final st = _hub.status(service);
      throw OnlineException(
        st.state == ModuleState.notConfigured ? OnlineErrorKind.notConfigured : OnlineErrorKind.disabled,
        service: service,
        message: st.state == ModuleState.failed ? st.message : null,
      );
    }
    return m;
  }

  @override
  Future<Uri> resolvePlaybackUri(Track track) async {
    final cached = await _hub.cache.fileFor(track) ?? await _savedByImport(track);
    if (cached != null) return Uri.file(cached.path);
    final m = _module();
    final uri = await m.streamUri(track);
    if (_hub.flags.offlineCache &&
        service == OnlineService.youtube &&
        m.features.contains(ModuleFeature.stream) &&
        track.id > 0) {
      try {
        unawaited(_hub.cache.download(track, m));
      } on Object {
        // Offline copy is a bonus; never block playback.
      }
    }
    return uri;
  }

  /// The song was saved by an import since it went into the queue (or into
  /// a playlist that still holds the streamed copy): play the file, no
  /// internet needed.
  Future<File?> _savedByImport(Track track) async {
    if (sourceId != youtubeSourceId) return null;
    final id = youtubeIdOf(track);
    if (id == null) return null;
    final dir = Directory(p.join(_hub.cache.dir.parent.path, 'imported_music'));
    try {
      if (!await dir.exists()) return null;
      await for (final e in dir.list()) {
        final name = p.basename(e.path);
        if (e is File &&
            name.contains('[$id].') &&
            const {'.m4a', '.webm', '.opus', '.mp3', '.ogg'}.contains(p.extension(name).toLowerCase())) {
          return e;
        }
      }
    } on FileSystemException {
      // Stream it instead.
    }
    return null;
  }

  @override
  Future<Map<String, String>> playbackHeaders(Track track) async {
    if (await _hub.cache.fileFor(track) != null || await _savedByImport(track) != null) return const {};
    return _module().streamHeaders(track);
  }

  @override
  Future<List<Track>> search(String query, {int limit = 50}) => _module().search(query, limit: limit);
}
