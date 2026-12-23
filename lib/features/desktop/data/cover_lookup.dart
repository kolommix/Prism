import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../library/data/search_text.dart';
import '../../library/domain/track.dart';
import '../../online/domain/external_track.dart';
import '../../online/domain/matching.dart';
import '../../online/domain/song_identity.dart';
import '../../../l10n/l10n.dart';

/// What the public catalogues know about a song, for the Discord status.
class CoverInfo {
  CoverInfo({
    this.coverUrl,
    this.title,
    this.artist,
    this.album,
    this.linkUrl,
    String? linkLabel,
    this.genre,
    this.year,
  }) : linkLabel = linkLabel ?? l10n.open;
  final String? coverUrl;
  final String? title;
  final String? artist;
  final String? album;
  final String? genre;
  final int? year;
  final String? linkUrl;
  final String linkLabel;
}

/// `19_Sunset_of_Seven_Suns.mp3` → `Sunset of Seven Suns`. File names used as
/// titles shouldn't reach a public profile as they are.
String cleanSongTitle(String title) {
  var s = title.replaceAll('_', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
  s = s.replaceFirst(RegExp(r'\.(mp3|flac|m4a|ogg|wav)$', caseSensitive: false), '');
  final noNumber = s.replaceFirst(RegExp(r'^\d{1,3}[\s.\-]+'), '');
  return noNumber.length >= 2 ? noNumber : s;
}

Set<String> _words(String s) =>
    normalizeForSearch(s).split(RegExp(r'[^\p{L}\p{N}]+', unicode: true)).where((w) => w.isNotEmpty).toSet();

/// For a song without tags all we have is its file name, so a guess must not
/// put a wrong artist on someone's profile. A result counts only when the file
/// name holds its whole title and artist ("Black Knife" by "Toby Fox" in
/// `Black_Knife_DELTARUNE_Soundtrack_Toby_Fox`), or when the name is exactly its
/// title. Either way the length has to fit: other versions usually differ.
bool fileNameMatches(String fileTitle, int durationMs, Track candidate) {
  if (durationMs > 0 && candidate.durationMs > 0 && (durationMs - candidate.durationMs).abs() > 6000) return false;
  final name = _words(fileTitle);
  final title = _words(candidate.title);
  if (title.isEmpty) return false;
  if (variantsOf(fileTitle).difference(variantsOf(candidate.title)).isNotEmpty) return false;
  if (name.length == title.length && name.containsAll(title)) {
    return durationMs > 0 && candidate.durationMs > 0 && (durationMs - candidate.durationMs).abs() <= 2500 &&
        cleanTitle(fileTitle) == cleanTitle(candidate.title);
  }
  final artist = _words(candidate.artist);
  return artist.isNotEmpty && name.containsAll(title) && name.containsAll(artist);
}

/// The first words of a long file name: catalogues find "Black Knife Deltarune"
/// where "… Chapter 3+4 Soundtrack Toby Fox" gives nothing.
String shortQuery(String title, {int words = 4}) =>
    title.split(RegExp(r'[^\p{L}\p{N}]+', unicode: true)).where((w) => w.isNotEmpty).take(words).join(' ');

/// Parses an iTunes Search API answer into candidate tracks + their info.
List<(Track, CoverInfo)> parseITunes(String body) {
  final json = jsonDecode(body);
  if (json is! Map || json['results'] is! List) return const [];
  return [
    for (final r in (json['results'] as List).whereType<Map<String, dynamic>>())
      if (r['trackName'] is String && r['artworkUrl100'] is String)
        (
          Track(
            id: 0,
            uri: '',
            title: r['trackName'] as String,
            artist: r['artistName'] as String? ?? '',
            album: r['collectionName'] as String? ?? '',
            durationMs: (r['trackTimeMillis'] as num?)?.toInt() ?? 0,
          ),
          CoverInfo(
            // The API offers 100 px; the same URL serves any size.
            coverUrl: (r['artworkUrl100'] as String).replaceFirst('100x100bb', '1200x1200bb'),
            title: r['trackName'] as String,
            artist: r['artistName'] as String?,
            album: r['collectionName'] as String?,
            linkUrl: r['trackViewUrl'] as String?,
            linkLabel: l10n.openInAppleMusic,
            genre: r['primaryGenreName'] as String?,
            year: int.tryParse(((r['releaseDate'] as String?) ?? '').split('-').first),
          ),
        ),
  ];
}

/// Parses a Deezer search answer the same way.
List<(Track, CoverInfo)> parseDeezer(String body) {
  final json = jsonDecode(body);
  if (json is! Map || json['data'] is! List) return const [];
  return [
    for (final r in (json['data'] as List).whereType<Map<String, dynamic>>())
      if (r['title'] is String && r['album'] is Map && (r['album'] as Map)['cover_big'] is String)
        (
          Track(
            id: 0,
            uri: '',
            title: r['title'] as String,
            artist: (r['artist'] as Map?)?['name'] as String? ?? '',
            album: (r['album'] as Map)['title'] as String? ?? '',
            durationMs: ((r['duration'] as num?)?.toInt() ?? 0) * 1000,
          ),
          CoverInfo(
            coverUrl: ((r['album'] as Map)['cover_xl'] ?? (r['album'] as Map)['cover_big']) as String,
            title: r['title'] as String,
            artist: (r['artist'] as Map?)?['name'] as String?,
            album: (r['album'] as Map)['title'] as String?,
            linkUrl: r['link'] as String?,
            linkLabel: l10n.openOnDeezer,
          ),
        ),
  ];
}

/// Finds album art through Apple's and Deezer's public search (no key).
/// Local covers can't go on Discord: it only shows images from a web address.
/// Only title + artist leave the PC, and only while the Discord status is on.
class CoverLookup {
  CoverLookup({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  final _cache = <String, CoverInfo?>{};

  /// Per song *and* its current name: after the user fixes the info, the
  /// old answer (maybe another song) is never used again.
  static String _key(Track t) => '${t.id}|${t.title}|${t.artist}|${t.albumArtist}|${t.album}|${t.durationMs}';

  /// The last search couldn't reach a service or was refused: no answer says
  /// nothing about the song.
  bool lastFailed = false;

  void forget(Track t) => _cache.remove(_key(t));

  CoverInfo? cached(Track t) => _cache[_key(t)];

  /// Already looked up (found or not).
  bool isSettled(Track t) => _cache.containsKey(_key(t));

  Future<CoverInfo?> find(Track t) async {
    if (_cache.containsKey(_key(t))) return _cache[_key(t)];
    // The song as people name it: no "(Official Video)", no "ArtistVEVO",
    // "Artist - Song" titles of videos and untagged files split.
    final named = songAsNamed(t.copyWith(title: t.artist.isEmpty ? cleanSongTitle(t.title) : t.title));
    final title = named.title;
    final hasArtist = named.artists.isNotEmpty;
    final guessedArtist = artistFromTitle(t, named);
    final wanted = named;
    final artist = hasArtist ? named.artists.first : '';
    final clean = cleanTitleText(title);
    // Most precise first; Deezer also understands fields.
    final queries = <(String, bool)>[
      if (hasArtist) ('$artist $clean', false),
      if (hasArtist) ('artist:"$artist" track:"$clean"', true),
      if (hasArtist) (clean, false),
      if (!hasArtist) (title, false),
      if (!hasArtist) (shortQuery(title), false),
    ];
    CoverInfo? found;
    final pool = <(Track, CoverInfo)>[];
    var answered = false, failed = false;
    final asked = <String>{};
    search:
    for (final (query, deezerOnly) in queries) {
      if (query.trim().isEmpty || !asked.add(query)) continue;
      for (final source in [if (!deezerOnly) _itunes, _deezer]) {
        try {
          pool.addAll(await source(query));
          found = _best(wanted, pool, strict: guessedArtist);
          answered = true;
        } on Object {
          failed = true;
          continue; // offline or the service is down: no cover, no problem
        }
        if (found != null && (hasArtist || _words(title).containsAll(_words(found.artist ?? '')))) break search;
      }
    }
    lastFailed = found == null && failed && !answered;
    _cache[_key(t)] = found;
    return found;
  }

  CoverInfo? _best(ExternalTrack wanted, List<(Track, CoverInfo)> results, {bool strict = false}) {
    if (results.isEmpty) return null;
    if (wanted.artists.isEmpty) {
      final matches = results.where((r) => fileNameMatches(wanted.title, wanted.durationMs, r.$1) &&
          r.$1.artist.isNotEmpty).toList();
      if (matches.isEmpty || matches.map((r) => normalizeForSearch(r.$1.artist)).toSet().length > 1) return null;
      matches.sort((a, b) => (a.$1.durationMs - wanted.durationMs).abs()
          .compareTo((b.$1.durationMs - wanted.durationMs).abs()));
      return matches.first.$2;
    }
    final matches = [for (final r in results) (r.$2, MatchScorer.metadata(wanted, r.$1))]
      ..sort((a, b) => b.$2.compareTo(a.$2));
    final (best, score) = matches.first;
    if (score < (strict ? .88 : .84)) return null;
    for (final (other, otherScore) in matches.skip(1)) {
      if (score - otherScore > .025) break;
      if (cleanTitle(best.title ?? '') != cleanTitle(other.title ?? '')) return null;
    }
    return best;
  }

  /// Apple's catalogue differs per country: Russian songs are often only in
  /// the Russian store, so a Cyrillic name is looked up there too.
  Future<List<(Track, CoverInfo)>> _itunes(String q) async {
    final cyrillic = RegExp(r'[Ѐ-ӿ]').hasMatch(q);
    final results = await _itunesIn(q, cyrillic ? 'RU' : null);
    if (!cyrillic || results.isNotEmpty) return results;
    return _itunesIn(q, null);
  }

  Future<List<(Track, CoverInfo)>> _itunesIn(String q, String? country) async {
    final uri = Uri.https('itunes.apple.com', '/search', {
      'term': q,
      'entity': 'song',
      'limit': '8',
      'country': ?country,
    });
    final res = await _client.get(uri).timeout(const Duration(seconds: 6));
    if (res.statusCode != 200) throw http.ClientException('Apple: ${res.statusCode}');
    return parseITunes(utf8.decode(res.bodyBytes));
  }

  Future<List<(Track, CoverInfo)>> _deezer(String q) async {
    final uri = Uri.https('api.deezer.com', '/search', {'q': q, 'limit': '8'});
    final res = await _client.get(uri).timeout(const Duration(seconds: 6));
    if (res.statusCode != 200) throw http.ClientException(l10n.deezer(res.statusCode));
    return parseDeezer(utf8.decode(res.bodyBytes));
  }

  void close() => _client.close();
}
