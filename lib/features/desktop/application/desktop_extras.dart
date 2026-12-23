import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart';

import '../../../core/app_version.dart';
import '../../library/domain/track.dart';
import '../../player/application/player_providers.dart';
import '../../player/engine/playback_engine.dart';
import '../../settings/application/settings_controller.dart';
import '../../settings/domain/app_settings.dart';
import '../../together/application/together_controller.dart';
import '../data/cover_lookup.dart';
import '../data/discord_ipc.dart';
import '../../../l10n/l10n.dart';

/// The app id in use: your own if set, else the one built into Prism.
String discordIdOf(AppSettings s) =>
    s.discordClientId.trim().isNotEmpty ? s.discordClientId.trim() : prismDiscordClientId;

class _DiscordStatusNotifier extends Notifier<DiscordStatus> {
  @override
  DiscordStatus build() => const DiscordStatus(DiscordLink.off);
  void set(DiscordStatus s) => state = s;
}

/// Connected? As who? For the settings page.
final discordStatusProvider = NotifierProvider<_DiscordStatusNotifier, DiscordStatus>(_DiscordStatusNotifier.new);

/// Public assets and track links must never be signed audio URLs, LAN
/// addresses, credentials or invitations. Only link to canonical pages.
const prismDownloadUrl = 'https://github.com/$githubRepo/releases/latest';
const prismDiscordLogo = 'https://raw.githubusercontent.com/$githubRepo/main/docs/prism-discord-icon.png';

Uri? _public(String? raw) {
  if (raw == null || raw.length > 512) return null;
  final url = Uri.tryParse(raw);
  if (url == null || url.scheme != 'https' || url.port != 443 || url.userInfo.isNotEmpty) return null;
  return url;
}

String? discordCover(String? raw) {
  final uri = _public(raw);
  if (uri == null ||
      uri.hasQuery &&
          uri.queryParameters.keys.any((key) => !const {'width', 'height', 'w', 'h', 'size'}.contains(key))) {
    return null;
  }
  if (!const [
    '.mzstatic.com',
    '.dzcdn.net',
    '.ytimg.com',
    '.ggpht.com',
    '.scdn.co',
    '.sndcdn.com',
    '.audius.co',
    '.audius.org',
  ].any(uri.host.endsWith)) {
    return null;
  }
  return uri.removeFragment().toString();
}

String? _catalogLink(CoverInfo? info) {
  final uri = _public(info?.linkUrl);
  return uri != null && const {'music.apple.com', 'www.deezer.com', 'deezer.com'}.contains(uri.host)
      ? uri.toString()
      : null;
}

List<(String, String)> discordButtons(
  Track t,
  CoverInfo? info,
  String title,
  String artist, {
  bool prismButton = false,
}) {
  final out = <(String, String)>[];
  final page = _public(t.uri);
  final id = page?.queryParameters['v'];
  if (page != null &&
      page.host == 'www.youtube.com' &&
      page.path == '/watch' &&
      id != null &&
      RegExp(r'^[A-Za-z0-9_-]{1,32}$').hasMatch(id)) {
    out.add((l10n.watchOnYoutube, Uri.https(page.host, '/watch', {'v': id}).toString()));
  } else if (page != null &&
      const {'soundcloud.com', 'audius.co'}.contains(page.host) &&
      page.pathSegments.length == 2) {
    out.add((
      page.host == 'audius.co' ? l10n.discordAudius : l10n.openOnSoundcloud,
      page.removeFragment().toString().split('?').first,
    ));
  } else {
    final q = isUnknownArtist(artist) ? title : '$artist $title';
    final url = Uri.https('www.youtube.com', '/results', {'search_query': q});
    if (url.toString().length <= 512) out.add((l10n.findOnYoutube, url.toString()));
  }
  final link = _catalogLink(info);
  if (prismButton) {
    out.add((l10n.discordGetPrism, prismDownloadUrl));
  } else if (link != null) {
    out.add((info!.linkLabel, link));
  }
  return out;
}

/// One opaque id per connection. The room code is a secret, even when shared
/// with a public Relay. A Discord party only needs a size and an unrelated id.
class DiscordRoom {
  String? _id;
  (String, int, int)? party({required bool connected, required int guests}) {
    if (!connected) {
      _id = null;
      return null;
    }
    final random = math.Random.secure();
    _id ??= List.generate(16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
    return (_id!, guests + 1, math.max(guests + 1, 8));
  }
}

/// Shared by IPC and the preview. Rendering this never starts a lookup.
Map<String, Object?>? discordSongFrame(
  Track track,
  AppSettings settings, {
  required bool playing,
  required Duration position,
  required Duration duration,
  double speed = 1,
  CoverInfo? info,
  (String, int, int)? party,
}) {
  if (!settings.discordPresence || (!playing && settings.discordHidePaused)) return null;
  final minimal = settings.discordCardStyle == DiscordCardStyle.minimal;
  final player = settings.discordCardStyle == DiscordCardStyle.player;
  // Only strip file numbering from a fallback filename. A tagged title
  // like "99 Luftballons" must stay exactly as the listener named it.
  final title = track.artist.trim().isEmpty && track.albumArtist.trim().isEmpty
      ? cleanSongTitle(track.title)
      : track.title.trim();
  final artist = track.displayArtist;
  final lookup = settings.discordCovers && !minimal ? info : null;
  final cover = minimal ? null : discordCover(track.artworkPath) ?? discordCover(lookup?.coverUrl);
  final buttons = minimal
      ? const <(String, String)>[]
      : discordButtons(track, lookup, title, artist, prismButton: settings.discordPrismButton);
  final songLink = buttons.isEmpty || buttons.first.$2 == prismDownloadUrl ? null : buttons.first.$2;
  final artistLink = player && !isUnknownArtist(artist)
      ? Uri.https('www.youtube.com', '/results', {'search_query': artist}).toString()
      : null;
  return activityFrame(
    title: title,
    artist: artist,
    album: track.album,
    playing: playing,
    position: position,
    speed: speed,
    duration: duration > Duration.zero ? duration : track.duration,
    nowMs: DateTime.now().millisecondsSinceEpoch,
    pid: pid,
    largeImageKey: prismDiscordLogo,
    coverUrl: cover,
    linkUrl: player ? songLink : _catalogLink(lookup) ?? songLink,
    artistUrl: artistLink != null && artistLink.length <= 512 ? artistLink : null,
    coverLink: cover != null ? _catalogLink(lookup) ?? songLink : null,
    badge: player && cover != null ? prismDiscordLogo : null,
    badgeHint: party != null && playing ? l10n.listeningTogether : null,
    badgeLink: settings.discordPrismButton ? prismDownloadUrl : null,
    buttons: buttons,
    party: party,
    decorated: player,
    minimal: minimal,
  );
}

class _PreviewNotifier extends Notifier<Map<String, Object?>?> {
  @override
  Map<String, Object?>? build() => null;
  void publish(Map<String, Object?>? frame) => state = frame;
}

final discordPreviewProvider = NotifierProvider<_PreviewNotifier, Map<String, Object?>?>(_PreviewNotifier.new);

/// Publish once when the decoder learns the length of a stream. Normal
/// progress and buffering updates must not consume the activity rate limit.
bool discordClockChanged(EngineState? prior, EngineState current, Duration elapsed, double speed) {
  if (prior == null || prior.trackId != current.trackId || prior.playing != current.playing) return true;
  final before = prior.duration?.inSeconds ?? 0, after = current.duration?.inSeconds ?? 0;
  if (after > 0 && (before <= 0 || (after - before).abs() > 1)) return true;
  if (!current.playing) return prior.position.inSeconds != current.position.inSeconds;
  final expected = prior.position + elapsed * speed;
  return (current.position - expected).abs() > const Duration(milliseconds: 1500);
}

/// Discord "Listening to …" status (Windows): clean song name, album art, the
/// real progress bar, link buttons, and who you listen with. Updates on song
/// changes, play/pause and seeks.
final discordPresenceProvider = Provider<void>((ref) {
  if (!Platform.isWindows) return;
  final presence = DiscordPresence(
    onStatus: (s) {
      if (ref.mounted) ref.read(discordStatusProvider.notifier).set(s);
    },
  );
  ref.onDispose(presence.stop);
  final ready = presence.start();
  final covers = CoverLookup();
  ref.onDispose(covers.close);

  final room = DiscordRoom();
  int revision = 0;

  void send(String id, Map<String, Object?>? frame) {
    ref.read(discordPreviewProvider.notifier).publish(frame);
    presence.update(id, frame);
  }

  void sendFor(Track t, CoverInfo? info, String id) {
    final st = ref.read(engineStateProvider).value;
    final together = ref.read(togetherProvider);
    send(
      id,
      discordSongFrame(
        t,
        ref.read(settingsProvider),
        playing: st?.playing ?? false,
        position: st?.position ?? Duration.zero,
        duration: st?.duration ?? t.duration,
        speed: ref.read(tuningProvider).value?.speed ?? 1,
        info: info,
        party: room.party(connected: together.connected, guests: together.people.length),
      ),
    );
  }

  Future<void> push() async {
    final stamp = revision;
    bool current() => ref.mounted && stamp == revision;
    await ready;
    if (!current()) return;
    final s = ref.read(settingsProvider);
    final id = discordIdOf(s);
    if (!s.discordPresence) {
      ref.read(discordStatusProvider.notifier).set(const DiscordStatus(DiscordLink.off));
      return;
    }
    if (id.isEmpty) {
      ref.read(discordStatusProvider.notifier).set(const DiscordStatus(DiscordLink.needsId));
      return;
    }
    final t = ref.read(currentTrackProvider);
    if (t == null || s.discordHidePaused && !ref.read(isPlayingProvider)) {
      send(id, null);
      return;
    }
    // Without an artist a find is a guess ("что" is many songs): no cover then.
    final wantCover =
        s.discordCovers &&
        s.discordCardStyle != DiscordCardStyle.minimal &&
        (t.artist.isNotEmpty || t.albumArtist.isNotEmpty) &&
        discordCover(t.artworkPath) == null;
    final known = wantCover ? covers.cached(t) : null;
    if (wantCover && known == null && !covers.isSettled(t)) {
      // A quick find goes out with the song in one update; a slow one follows.
      final finding = covers.find(t);
      final quick = await finding.timeout(const Duration(milliseconds: 600), onTimeout: () => null);
      if (!current()) return;
      sendFor(t, quick, id);
      if (quick != null) return;
      final found = await finding;
      // Still the same song and still on: show it with its cover now.
      if (found != null && current()) {
        sendFor(t, found, id);
      }
      return;
    }
    sendFor(t, known, id);
  }

  // A song change fires several of the listeners below at once (song, play
  // state, position): one update for all of them.
  Timer? soon;
  ref.onDispose(() => soon?.cancel());
  void schedule() {
    revision++;
    soon?.cancel();
    soon = Timer(const Duration(milliseconds: 80), () => unawaited(push()));
  }

  // Seeks: the progress bar on Discord has to jump too.
  var lastAt = DateTime.now();
  ref.listen(engineStateProvider, (prior, next) {
    final st = next.value;
    if (st == null) return;
    final now = DateTime.now();
    final speed = ref.read(tuningProvider).value?.speed ?? 1;
    final changed = discordClockChanged(prior?.value, st, now.difference(lastAt), speed);
    lastAt = now;
    if (changed) schedule();
  });
  ref.listen(currentTrackProvider, (_, _) => schedule());
  ref.listen(isPlayingProvider, (_, _) => schedule());
  ref.listen(tuningProvider.select((t) => t.value?.speed), (_, _) => schedule());
  ref.listen(togetherProvider.select((s) => (s.connected, s.people.length)), (_, next) {
    if (!next.$1) room.party(connected: false, guests: 0);
    schedule();
  });
  ref.listen(
    settingsProvider.select(
      (s) => (
        s.discordPresence,
        discordIdOf(s),
        s.discordCovers,
        s.discordPrismButton,
        s.discordCardStyle,
        s.discordHidePaused,
        s.localeCode,
      ),
    ),
    (_, v) {
      if (!v.$1) {
        ++revision;
        soon?.cancel();
        ref.read(discordPreviewProvider.notifier).publish(null);
        ready.then((_) {
          if (ref.mounted && !ref.read(settingsProvider).discordPresence) presence.update('', null);
        });
        ref.read(discordStatusProvider.notifier).set(const DiscordStatus(DiscordLink.off));
      } else {
        schedule();
      }
    },
  );
  schedule();
});

/// Windows mini player: a small always-on-top window with just the
/// essentials. The full app stays alive underneath (state is kept).
class MiniModeController extends Notifier<bool> {
  Rect? _saved;

  @override
  bool build() => false;

  Future<void> enter() async {
    if (!Platform.isWindows || state) return;
    _saved = await windowManager.getBounds();
    await windowManager.setTitleBarStyle(TitleBarStyle.hidden);
    await windowManager.setMinimumSize(const Size(320, 104));
    await windowManager.setSize(const Size(380, 112));
    await windowManager.setAlwaysOnTop(true);
    await windowManager.setAlignment(Alignment.bottomRight);
    state = true;
  }

  Future<void> exit() async {
    if (!state) return;
    await windowManager.setAlwaysOnTop(false);
    await windowManager.setTitleBarStyle(TitleBarStyle.hidden, windowButtonVisibility: false);
    await windowManager.setMinimumSize(const Size(420, 640));
    final r = _saved;
    if (r != null) await windowManager.setBounds(r);
    state = false;
  }

  Future<void> toggle() => state ? exit() : enter();
}

final miniModeProvider = NotifierProvider<MiniModeController, bool>(MiniModeController.new);
