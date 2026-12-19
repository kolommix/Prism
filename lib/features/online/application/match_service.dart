import 'dart:math' as math;

import '../../library/data/search_text.dart';
import '../../library/domain/track.dart';
import '../domain/external_track.dart';
import '../domain/matching.dart';
import '../domain/online_error.dart';
import '../services/music_service_module.dart';
import '../services/soundcloud/soundcloud_module.dart';
import '../services/youtube/youtube_module.dart';
import '../../../l10n/l10n.dart';

class MatchResult {
  const MatchResult({this.track, required this.score, this.source, this.note, this.wanted});

  /// The song with its names corrected (see [MatchService._respelled]); null
  /// when they stay as they were.
  final ExternalTrack? wanted;

  static const none = MatchResult(score: MatchScore.zero);

  /// Null when nothing reached [MatchScorer.acceptThreshold].
  final Track? track;
  final MatchScore score;

  /// `local`, `direct`, `youtube`, `soundcloud`.
  final String? source;
  final String? note;

  bool get matched => track != null;
}

class ScoredCandidate {
  const ScoredCandidate(this.track, this.score);
  final Track track;
  final MatchScore score;
}

/// Finds a playable track for an imported song:
///
/// 1. the exact local file (M3U paths),
/// 2. the local library (title search, scored) – wins when it's at least
///    "medium", or close to the best online result,
/// 3. the linked video/track itself for YouTube / SoundCloud imports,
/// 4. search on each playable service (YouTube, then SoundCloud) with
///    "artist title", stopping early on a "high" match.
///
/// Online errors propagate as [OnlineException] so the import can pause and
/// resume later; a failing service never hides local matches.
class MatchService {
  MatchService({required this.localSearch, required this.localByUri, required this.playable, this.exists,
    this.requestTimeout = const Duration(seconds: 20)});
  final Duration requestTimeout;
  final Future<bool> Function(Track)? exists;
  final _inFlight = <String, Future<MatchResult>>{};

  final Future<List<Track>> Function(String query) localSearch;
  final Future<Track?> Function(String uri) localByUri;
  final List<MusicServiceModule> Function() playable;

  /// Local wins ties within this margin ("local file first").
  static const localPreference = 0.1;

  Future<MatchResult> match(ExternalTrack wanted) {
    final key = '${wanted.libraryOnly}:${recordingKey(wanted)}';
    return _inFlight[key] ??= _match(wanted).whenComplete(() {
      _inFlight.remove(key);
    });
  }

  /// A fast local pass runs independently of the catalog workers.
  Future<MatchResult?> localOnly(ExternalTrack wanted, List<Track> indexed) async {
    final url = wanted.url;
    if (url != null && wanted.service == OnlineService.file && !url.contains('://')) {
      final exact = await localByUri(url);
      if (exact != null && exact.sourceId == 'local' && (exists == null || await exists!(exact))) {
        return MatchResult(
          track: exact,
          score: const MatchScore(value: 1, title: 1, artist: 1, duration: 1),
          source: 'local',
          note: l10n.sameFile,
        );
      }
    }

    final exact = MatchScorer.best(wanted, indexed);
    if (exact != null && exact.score.value >= 0.85 && (exists == null || await exists!(exact.track))) {
      return MatchResult(track: exact.track, score: exact.score, source: 'local');
    }
    final direct = wanted.libraryOnly ? null : _direct(wanted, playable());
    if (direct != null) {
      return MatchResult(
        track: direct,
        score: const MatchScore(value: 1, title: 1, artist: 1, duration: 1),
        source: 'direct',
        note: l10n.linkedVideo,
      );
    }
    return null;
  }

  Future<MatchResult> _match(ExternalTrack wanted) async {
    final quick = await localOnly(wanted, const []);
    if (quick != null) return quick;
    final candidates = await _localCandidates(wanted);
    var local = MatchScorer.best(wanted, candidates);
    while (local != null && exists != null && !await exists!(local.track)) {
      candidates.remove(local.track);
      local = MatchScorer.best(wanted, candidates);
    }
    if (local != null && local.score.value >= 0.7) {
      return MatchResult(track: local.track, score: local.score, source: 'local', note: local.score.note);
    }
    final services = wanted.libraryOnly ? const <MusicServiceModule>[] : playable();
    OnlineException? transient;
    ({Track track, MatchScore score})? online;
    String? onlineSource;
    OnlineException? lastError;
    bool sure() => online != null && online!.score.confidence == MatchConfidence.high;
    void consider(List<Track> found, MusicServiceModule m) {
      final best = MatchScorer.best(wanted, found);
      if (best != null && (online == null || best.score.value > online!.score.value)) {
        online = best;
        onlineSource = m.playableSourceId;
      }
    }

    services:
    for (final m in services) {
      Future<List<Track>> bounded(Future<List<Track>> request) => request.timeout(
        requestTimeout,
        onTimeout: () => throw OnlineException(OnlineErrorKind.server, service: m.service),
      );
      try {
        // The song as it was named, then its other readings (a picture).
        for (final q in MatchScorer.queriesFor(wanted).take(3)) {
          // The music catalogue first (official audio, exact names and
          // lengths), plain video search when that isn't sure.
          consider(await bounded(m.searchSongs(q, limit: 6)), m);
          if (sure()) break services;
          consider(await bounded(m.search(q, limit: 8)), m);
          if (sure()) break services;
        }
      } on OnlineException catch (e) {
        // Transient problems pause the import (retry later); a broken
        // service is skipped so the others still get a chance.
        if (e.isTransient) transient ??= e;
        lastError = e;
      }
    }

    final localScore = local?.score.value ?? 0;
    final onlineScore = online?.score.value ?? 0;
    if (local != null && localScore >= MatchScorer.acceptThreshold && localScore >= onlineScore - localPreference) {
      return MatchResult(
        track: local.track,
        score: local.score,
        source: 'local',
        note: local.score.note,
        wanted: _respelled(wanted, local.track, local.score),
      );
    }
    final found = online;
    if (found != null && onlineScore >= MatchScorer.acceptThreshold) {
      return MatchResult(
        track: found.track,
        score: found.score,
        source: onlineSource,
        note: found.score.note,
        wanted: _respelled(wanted, found.track, found.score),
      );
    }
    if (transient != null) throw transient;
    final note = wanted.libraryOnly
        ? l10n.noGoodMatchFound
        : services.isEmpty
        ? l10n.notInYourLibraryTurnOn
        : lastError?.message;
    return MatchResult(
      score: math.max(localScore, onlineScore) > 0 ? (online ?? local)!.score : MatchScore.zero,
      note: note,
      source: lastError == null && services.isNotEmpty
          ? 'miss:${services.map((m) => m.playableSourceId).join(",")}'
          : lastError == null
          ? null
          : 'error',
    );
  }

  /// Names read off a picture may be misspelled ("СИРЫЕ" for CUPSIZE, "statbn"
  /// for station): once a match is sure, the spelling that matched wins, and
  /// a catalogue song's own names win over that. Null when nothing changes.
  static ExternalTrack? _respelled(ExternalTrack wanted, Track match, MatchScore score) {
    if (!wanted.guessed || score.value < 0.7) return null;
    final catalogue = match.sourceId == youtubeSourceId && match.album.isNotEmpty && match.artist.isNotEmpty;
    final next = catalogue
        ? wanted.copyWith(title: match.title, artists: splitArtists(match.artist), noAlts: true)
        : MatchScorer.scoreSpelling(wanted, match).$1.copyWith(noAlts: true);
    final same =
        next.title == wanted.title &&
        next.artist == wanted.artist &&
        next.altTitle == wanted.altTitle &&
        next.altArtists.length == wanted.altArtists.length;
    return same ? null : next;
  }

  /// Candidates for the "fix match" sheet: local + every playable service,
  /// best first. Service errors are returned per service, not thrown.
  Future<(List<ScoredCandidate>, Map<String, String>)> candidates(ExternalTrack wanted, String query) async {
    final out = <ScoredCandidate>[];
    final errors = <String, String>{};
    final q = query.trim().isEmpty ? MatchScorer.queryFor(wanted) : query;
    for (final t in await localSearch(q)) {
      out.add(ScoredCandidate(t, MatchScorer.score(wanted, t)));
    }
    void add(List<Track> found) {
      for (final t in found) {
        out.add(ScoredCandidate(t, MatchScorer.score(wanted, t)));
      }
    }

    await Future.wait([
      for (final m in playable())
        if (!wanted.libraryOnly) ...[
          m.searchSongs(q, limit: 6).timeout(requestTimeout).then(add).catchError((Object e) {
            errors[m.service.label] = describeOnlineError(e);
          }),
          m.search(q, limit: 10).timeout(requestTimeout).then(add).catchError((Object e) {
            errors[m.service.label] = describeOnlineError(e);
          }),
        ],
    ]);
    // A catalogue song and a video can be the same upload: keep the first.
    final seen = <String>{};
    out
      ..retainWhere((c) => c.track.sourceId == 'local' || seen.add(c.track.uri))
      ..sort((a, b) => b.score.value.compareTo(a.score.value));
    return (out, errors);
  }

  Future<List<Track>> _localCandidates(ExternalTrack w) async {
    final title = cleanTitle(w.title);
    if (title.isEmpty) return const [];
    final seen = <int>{};
    final out = <Track>[];
    void add(List<Track> list) {
      for (final t in list) {
        if (seen.add(t.id)) out.add(t);
      }
    }

    add(await localSearch(title));
    if (out.isEmpty && title.isNotEmpty) {
      // Tolerate small differences: search by the two longest title words.
      final words = title.split(' ').where((x) => x.length >= 3).toList()..sort((a, b) => b.length.compareTo(a.length));
      final fallback = words.take(2).join(' ');
      if (fallback.isNotEmpty && fallback != title) add(await localSearch(fallback));
      if (out.isEmpty && w.artists.isNotEmpty) add(await localSearch(normalizeForSearch(w.artists.first)));
    }
    return out;
  }

  /// The imported YouTube video / SoundCloud track itself, when playable.
  Track? _direct(ExternalTrack w, List<MusicServiceModule> services) {
    final id = w.externalId;
    if (id == null || w.url == null) return null;
    final sourceId = switch (w.service) {
      OnlineService.youtube => youtubeSourceId,
      OnlineService.soundcloud => soundcloudSourceId,
      _ => null,
    };
    if (sourceId == null || !services.any((m) => m.playableSourceId == sourceId)) return null;
    return Track(
      id: 0,
      sourceId: sourceId,
      uri: sourceId == soundcloudSourceId ? '${w.url}#sc=$id' : 'https://www.youtube.com/watch?v=$id',
      title: sourceId == youtubeSourceId && w.artists.isNotEmpty ? '${w.artist} - ${w.title}' : w.title,
      artist: w.artist,
      album: w.album,
      durationMs: w.durationMs,
      artworkPath: w.artworkUrl,
    );
  }
}
