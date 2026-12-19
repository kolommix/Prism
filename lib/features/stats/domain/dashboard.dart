import '../../../l10n/l10n.dart';
import '../../library/domain/track.dart';
import 'deep_stats.dart';
import 'listening_stats.dart';

enum StatsPeriod {
  week,
  month,
  year,
  allTime,
  today;

  String get label => switch (this) {
    StatsPeriod.today => l10n.statsToday,
    StatsPeriod.week => l10n.week,
    StatsPeriod.month => l10n.month,
    StatsPeriod.year => l10n.year,
    StatsPeriod.allTime => l10n.allTime,
  };
  DateTime startOf(DateTime d, [int offset = 0]) => switch (this) {
    StatsPeriod.today => DateTime(d.year, d.month, d.day + offset),
    StatsPeriod.week => DateTime(d.year, d.month, d.day - d.weekday + 1 + offset * 7),
    StatsPeriod.month => DateTime(d.year, d.month + offset),
    StatsPeriod.year => DateTime(d.year + offset),
    StatsPeriod.allTime => DateTime(1970),
  };
  DateTime? previousStart(DateTime d) => this == allTime ? null : startOf(d, -1);
}

typedef Selection = ({StatsPeriod period, int offset});
typedef Interval = ({DateTime from, DateTime to});
int ordinal(DateTime d) => DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 86400000;

class StatsWindow {
  const StatsWindow(this.range, this.previous, this.current);
  final Interval range;
  final Interval? previous;
  final bool current;
  factory StatsWindow.at(Selection key, DateTime now) {
    final p = key.period, i = key.offset;
    final start = p.startOf(now, i);
    // Drift timestamps have second precision. Include the current second.
    final end = i == 0 ? DateTime.fromMillisecondsSinceEpoch((now.millisecondsSinceEpoch ~/ 1000 + 1) * 1000) : p.startOf(now, i + 1);
    final prev = p.previousStart(start);
    DateTime until = start;
    if (i == 0 && prev != null) {
      final shifted = p == StatsPeriod.year
          ? DateTime(prev.year, end.month, end.day.clamp(1, DateTime(prev.year, end.month + 1, 0).day), end.hour, end.minute, end.second)
          : DateTime(prev.year, prev.month, prev.day + ordinal(end) - ordinal(start), end.hour, end.minute, end.second);
      if (shifted.isBefore(start) && end.isBefore(p.startOf(now, 1))) until = shifted;
    }
    return StatsWindow((from: start, to: end), prev == null ? null : (from: prev, to: until), i == 0);
  }
}

enum RankKind { track, artist, album, genre }

typedef RankRow = ({Track track, String name, String detail, int plays, Duration time, int leader});
typedef Listing = ({Selection key, RankKind? kind, bool time, int page, String query});
const pageSize = 40;

class Dashboard {
  const Dashboard({
    required this.base,
    required this.artists,
    required this.newSongs,
    required this.newArtists,
    required this.streak,
    required this.best,
    required this.bars,
    required this.heat,
    required this.previous,
    required this.years,
    required this.first,
    this.longestRun,
  });
  final ListeningStats base;
  final int artists, newSongs, newArtists, streak;
  final ActivityBar? best;
  final List<ActivityBar> bars;
  final List<double> heat;
  final (int, int)? previous;
  final bool years;
  final DateTime first;
  final (DateTime, DateTime)? longestRun;
}
