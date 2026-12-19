import 'dashboard.dart';
import 'listening_stats.dart';
import '../../library/domain/track.dart';

typedef Edition = ({
  StatsPeriod period,
  DateTime start,
  int plays,
  Duration time,
});

extension EditionWindow on Edition {
  bool preview(DateTime now) =>
      period != StatsPeriod.allTime && start == period.startOf(now);
  Selection selection(DateTime now) => (
    period: period,
    offset: switch (period) {
      StatsPeriod.week => (ordinal(start) - ordinal(period.startOf(now))) ~/ 7,
      StatsPeriod.month =>
        (start.year - now.year) * 12 + start.month - now.month,
      StatsPeriod.year => start.year - now.year,
      _ => 0,
    },
  );
}

enum Spread {
  total,
  song,
  artists,
  rhythm,
  streak,
  bookends,
  tracks,
  albums,
  genres,
  day,
  discoveries,
  repeat,
  evolution,
  comparison,
  badges,
  finale,
}

enum Merit { night, explorer, daily, repeat }

enum Ink { mono, cover, theme }

class WrappedReport {
  WrappedReport(
    this.period,
    this.stats, {
    this.dashboard,
    this.albums = const [],
    this.returning,
    this.preview = false,
    this.bookends,
    this.mix = const [],
  });
  final StatsPeriod period;
  final ListeningStats stats;
  final Dashboard? dashboard;
  final List<RankRow> albums;
  final (Track, int)? returning;
  final bool preview;
  final (PlayRecord, PlayRecord)? bookends;
  final List<Track> mix;

  late final merits = <Merit>[
    if (stats.plays >= 10 &&
        stats.byHour.take(6).fold<int>(0, (a, b) => a + b) * 2 > stats.plays)
      Merit.night,
    if ((dashboard?.newSongs ?? 0) >= 20) Merit.explorer,
    if (stats.longestStreakDays >= 7) Merit.daily,
    if ((returning?.$2 ?? 0) >= 5) Merit.repeat,
  ];
  late final slides = <Spread>[
    if (!stats.isEmpty) ...[
      Spread.total,
      if (stats.topTracks.isNotEmpty) Spread.song,
      if (stats.topArtists.isNotEmpty) Spread.artists,
      if (stats.plays > 1) Spread.rhythm,
      if (stats.longestStreakDays > 1) Spread.streak,
      if (bookends != null) Spread.bookends,
      if (stats.topTracks.length > 1) Spread.tracks,
      if (albums.isNotEmpty) Spread.albums,
      if (stats.topGenres.length >= 2) Spread.genres,
      if (dashboard?.best != null && stats.activeDays > 1) Spread.day,
      if (dashboard != null &&
          (dashboard!.newSongs > 0 || dashboard!.newArtists > 0))
        Spread.discoveries,
      if ((returning?.$2 ?? 0) >= 3) Spread.repeat,
      if (period != StatsPeriod.week &&
          dashboard != null &&
          dashboard!.bars.where((b) => b.plays > 0).length > 1)
        Spread.evolution,
      if (period != StatsPeriod.allTime && (dashboard?.previous?.$2 ?? 0) > 0)
        Spread.comparison,
      if (merits.isNotEmpty) Spread.badges,
      Spread.finale,
    ],
  ];
}
