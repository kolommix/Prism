import '../domain/wrapped.dart';

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../domain/dashboard.dart';
import '../../library/domain/track.dart';
import '../../player/application/player_providers.dart';
import '../../player/engine/playback_engine.dart';
import '../data/stats_repository.dart';
import '../domain/deep_stats.dart';
import '../domain/listen_accumulator.dart';
import '../domain/listening_stats.dart';
import '../domain/smart_playlist.dart';
export '../domain/dashboard.dart';

final statsRepositoryProvider = Provider<StatsRepository>((ref) => StatsRepository(ref.watch(appDatabaseProvider)));

final smartPlaylistsProvider = StreamProvider<List<SmartPlaylist>>((ref) => ref.watch(statsRepositoryProvider).watchSmartPlaylists());

final smartTracksProvider = StreamProvider.family<List<Track>, SmartPlaylist>(
  (ref, p) => ref.watch(statsRepositoryProvider).watchSmartTracks(p),
);

// Listen for writes without materialising a count or a track list.
final _changes = StreamProvider.autoDispose.family<int, bool>((ref, library) {
  int revision = 0;
  return ref.watch(statsRepositoryProvider).changes(library: library).map((_) => ++revision);
});

// A single completed overview survives switching tabs. Writes discard the
// result immediately, but only visible consumers request another query.
class _LastOverview {
  (Selection, int, Dashboard)? value;
}

final overviewCacheProvider = Provider.autoDispose((ref) {
  ref.watch(_changes(false));
  return _LastOverview();
});
final deepStatsProvider = FutureProvider.autoDispose.family<Dashboard, Selection>((ref, key) {
  final cache = ref.watch(overviewCacheProvider);
  final now = DateTime.now(), day = ordinal(now);
  final saved = cache.value;
  if (saved != null && saved.$1 == key && saved.$2 == day) return saved.$3;
  return ref.watch(statsRepositoryProvider).dashboard(StatsWindow.at(key, now), key.period).then((value) {
    if (ref.mounted) cache.value = (key, day, value);
    return value;
  });
});
final statsProvider = FutureProvider.autoDispose.family<ListeningStats, StatsPeriod>(
  (ref, period) async => (await ref.watch(deepStatsProvider((period: period, offset: 0)).future)).base,
);

final historyProvider = FutureProvider.autoDispose.family<List<PlayRecord>, Listing>((ref, q) {
  ref.watch(_changes(false));
  return ref.watch(statsRepositoryProvider).history(StatsWindow.at(q.key, DateTime.now()).range, page: q.page, query: q.query);
});
final rankingProvider = FutureProvider.autoDispose.family<List<RankRow>, Listing>((ref, q) {
  ref.watch(_changes(false));
  return ref.watch(statsRepositoryProvider).ranking(StatsWindow.at(q.key, DateTime.now()).range, q.kind!, page: q.page, time: q.time);
});
final libraryStatsProvider = FutureProvider.autoDispose<LibraryStats>((ref) {
  ref.watch(_changes(true));
  return ref.watch(statsRepositoryProvider).librarySummary();
});

/// Records plays: listens to the current track and playing state and writes
/// a row once a listen qualifies (≥ 30 s or half the track).
final playRecorderProvider = Provider<void>((ref) {
  final repo = ref.watch(statsRepositoryProvider);
  final player = ref.watch(playerControllerProvider);
  final acc = ListenAccumulator();
  void save((int, DateTime, Duration)? done) {
    if (done != null) unawaited(repo.recordPlay(done.$1, done.$2, done.$3));
  }

  final cur = player.audibleTrack;
  acc.setTrack(cur?.id, cur?.duration ?? Duration.zero, DateTime.now());
  var lastId = cur?.id;
  var lastPos = Duration.zero;
  final subs = [
    player.stateStream.listen((s) {
      final track = player.audibleTrack;
      if (s.trackId != null && s.trackId != track?.id) return;
      if (track?.id != lastId) {
        lastId = track?.id;
        lastPos = Duration.zero;
        save(acc.setTrack(track?.id, s.duration ?? track?.duration ?? Duration.zero, DateTime.now()));
      }
      // Position jumped back to the start after the song had all but ended:
      // repeat-one. (Dragging the bar back to 0 from the middle is a seek, not
      // a new listen: without the end check it counted a phantom play.)
      final total = s.duration ?? Duration.zero;
      final wrapped = total <= Duration.zero || lastPos >= total - const Duration(seconds: 5);
      if (s.playing && wrapped && lastPos > const Duration(seconds: 10) && s.position < const Duration(seconds: 2)) {
        save(acc.restart(DateTime.now()));
      }
      lastPos = s.position;
      acc.update(playing: s.playing, now: DateTime.now());
    }),
    // The queue is over: no track change follows, so nothing else would save
    // the last listen (it used to be lost every time).
    player.events.listen((e) {
      if (e == EngineEvent.ended) save(acc.flush(DateTime.now()));
    }),
  ];
  ref.onDispose(() {
    save(acc.flush(DateTime.now()));
    for (final s in subs) {
      s.cancel();
    }
  });
});

final editionsProvider = FutureProvider.autoDispose<List<Edition>>((ref) {
  ref.watch(_changes(false));
  return ref.watch(statsRepositoryProvider).editions(DateTime.now());
});

// Only the featured edition asks for metadata. Scrolling the archive should
// never run a ranking query per card or build dozens of full dashboards.
final editionLeaderProvider = FutureProvider.autoDispose.family<RankRow?, Edition>((ref, edition) async {
  ref.watch(_changes(false));
  final now = DateTime.now();
  final range = StatsWindow.at(edition.selection(now), now).range;
  final songs = await ref.watch(statsRepositoryProvider).ranking(range, RankKind.track, limit: 1);
  return songs.firstOrNull;
});
