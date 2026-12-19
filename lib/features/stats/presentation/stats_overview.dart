import 'dart:async';

import '../domain/deep_stats.dart';
import '../../../core/theme/prism_theme_extensions.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/motion/smooth_scroll.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/artwork.dart';
import '../../library/presentation/widgets/library_widgets.dart';
import '../../player/application/player_providers.dart';
import '../application/stats_providers.dart';

import 'stats_charts.dart';
import '../../../l10n/l10n.dart';
import '../../../core/diagnostics/error_ui.dart';

String longTime(Duration d) {
  if (d.inMinutes == 0) return l10n.secondsValue(d.inSeconds);
  final h = d.inHours;
  final m = d.inMinutes.remainder(60);
  if (h == 0) return l10n.minutesValue(m);
  return m == 0 ? l10n.hoursValue(h) : l10n.hoursMinutesValue(h, m);
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.note});

  final String title;
  final String? note;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
          if (note != null) ...[
            const SizedBox(height: 2),
            Text(note!, style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
          ],
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.label, required this.value, this.note, this.change});

  final String label;
  final String value;
  final String? note;

  /// e.g. +0.25; shown as "+25 %" with an arrow.
  final double? change;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final c = (change == null || (change! * 100).round() == 0) ? null : change;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: context.shape.medium,
        border: Border.all(
          color: Color.alphaBlend(scheme.onSurface.withValues(alpha: .09), scheme.surfaceContainerLow),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.titleLarge?.copyWith(
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 2),
          SizedBox(
            height: MediaQuery.textScalerOf(context).scale(18),
            child: c != null
                ? Row(
                    children: [
                      Icon(
                        c >= 0 ? Icons.north_east_rounded : Icons.south_east_rounded,
                        size: 13,
                        color: scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 3),
                      Expanded(
                        child: Text(
                          '${c > 0 ? "+" : ""}${(c * 100).round()} %',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ),
                    ],
                  )
                : (note == null
                      ? null
                      : Text(
                          note!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                        )),
          ),
        ],
      ),
    );
  }
}

class _Tiles extends StatelessWidget {
  const _Tiles({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      if (children.isEmpty) return const SizedBox.shrink();
      final maxColumns = (c.maxWidth / (162 * scale)).floor().clamp(
        math.min(children.length, c.maxWidth >= 280 && scale < 1.3 ? 2 : 1),
        children.length,
      );
      // Balance the final row using the panel's width (not the whole window).
      // Six numbers at desktop sidebar width become two rows of three.
      final rows = (children.length / maxColumns).ceil();
      final perRow = (children.length / rows).ceil();
      return Column(
        children: [
          for (var i = 0; i < children.length; i += perRow) ...[
            if (i > 0) const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var j = i; j < math.min(i + perRow, children.length); j++) ...[
                  if (j > i) const SizedBox(width: 10),
                  Expanded(child: children[j]),
                ],
              ],
            ),
          ],
        ],
      );
    },
  );
}

class StatsOverview extends StatefulWidget {
  const StatsOverview({super.key, required this.stats, required this.period});
  final Dashboard stats;
  final StatsPeriod period;
  @override
  State<StatsOverview> createState() => _OverviewState();
}

class _OverviewState extends State<StatsOverview> {
  bool time = true;
  @override
  Widget build(BuildContext context) {
    final d = widget.stats, b = d.base, p = widget.period, bars = d.bars;
    final song = b.topTracks.firstOrNull, artist = b.topArtists.firstOrNull;
    final end = b.to.subtract(const Duration(seconds: 1));
    final title = Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600);
    double? change(int n, int? old) => old == null || old == 0 ? null : (n - old) / old;
    String label(DateTime date, {bool axis = false}) => switch (p) {
      StatsPeriod.today => timeShort(date),
      StatsPeriod.month ||
      StatsPeriod.week => axis && p == StatsPeriod.week ? weekdayShort(date.weekday) : dateShort(date),
      StatsPeriod.year => monthShort(date.month),
      StatsPeriod.allTime => d.years ? '${date.year}' : monthYear(date),
    };
    final parts = List.filled(4, 0.0);
    for (var i = 0; i < 168; i++) {
      parts[DayPart.of(i % 24).index] += d.heat[i];
    }
    final peak = DayPart.values[parts.indexOf(parts.reduce(math.max))];
    return SmoothListView(
      padding: EdgeInsets.fromLTRB(18, 8, 18, bottomInset(context) + 16),
      children: [
        if (p == StatsPeriod.allTime)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Text('${fullDate(d.first)} – ${fullDate(end)}', style: title),
          ),
        _Tiles(
          children: [
            _Tile(
              label: l10n.listeningTime,
              value: longTime(b.listened),
              change: change(b.listened.inMilliseconds, d.previous?.$2),
            ),
            _Tile(label: l10n.plays, value: fmtNum(b.plays), change: change(b.plays, d.previous?.$1)),
            _Tile(
              label: l10n.differentSongs,
              value: fmtNum(b.distinctTracks),
              note: d.newSongs == 0 ? null : '${l10n.statsFirst} · ${d.newSongs}',
            ),
            _Tile(
              label: l10n.artists,
              value: fmtNum(d.artists),
              note: d.newArtists == 0 ? null : l10n.nNewArtists(d.newArtists),
            ),
            _Tile(
              label: l10n.daysWithMusic,
              value: fmtNum(b.activeDays),
              note: l10n.aboutADay(longTime(b.listened ~/ b.activeDays)),
            ),
            _Tile(label: l10n.currentStreak, value: l10n.nDays(d.streak), note: l10n.best(b.longestStreakDays)),
          ],
        ),
        const SizedBox(height: 18),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(l10n.statsActivity, style: title),
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(value: true, label: Text(l10n.statsMinutes)),
                ButtonSegment(value: false, label: Text(l10n.plays)),
              ],
              selected: {time},
              showSelectedIcon: false,
              onSelectionChanged: (v) => setState(() => time = v.first),
            ),
          ],
        ),
        const SizedBox(height: 14),
        RepaintBoundary(
          child: LayoutBuilder(
            builder: (context, c) {
              final step = math.max(1, (bars.length * 76 / c.maxWidth).ceil());
              return BarChart(
                key: ValueKey(time),
                height: c.maxWidth > 680 ? 190 : 148,
                values: [for (final bar in bars) time ? bar.listened.inMilliseconds / 60000 : bar.plays.toDouble()],
                axisLabel: (i) => i % step == 0 ? label(bars[i].start, axis: true) : null,
                tooltip: (i) =>
                    '${label(bars[i].start)}\n${exactTime(bars[i].listened)} · ${l10n.nPlays(bars[i].plays)}',
              );
            },
          ),
        ),
        const SizedBox(height: 22),
        LayoutBuilder(
          builder: (context, c) {
            final heat = _Section(
              title: l10n.yourWeek,
              child: RepaintBoundary(child: WeekHourHeatmap(minutes: d.heat)),
            );
            final facts = _Section(
              title: l10n.statsInsights,
              note: l10n.statsNewVsRepeatNote(d.newSongs),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (song != null)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Artwork(path: song.item.artworkPath, size: 46, seed: song.item.album),
                      title: Text(song.item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(
                        '${song.item.displayArtist} · ${l10n.nPlays(song.plays)}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  if (artist != null)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.person_outline_rounded),
                      title: Text(artist.item, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text('${l10n.topArtists} · ${longTime(artist.listened)}'),
                    ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.schedule_rounded),
                    title: Text(peak.label),
                    subtitle: Text('${peak.hours} · ${longTime(Duration(seconds: (parts[peak.index] * 60).round()))}'),
                  ),
                ],
              ),
            );
            return c.maxWidth >= 760
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 3, child: heat),
                      const SizedBox(width: 32),
                      Expanded(flex: 2, child: facts),
                    ],
                  )
                : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [heat, facts]);
          },
        ),
        _Section(
          title: l10n.records,
          child: _Tiles(
            children: [
              _Tile(label: l10n.currentStreak, value: l10n.nDays(d.streak)),
              _Tile(label: l10n.longestListeningStreak, value: l10n.nDays(b.longestStreakDays)),
              if (d.best case final a?)
                _Tile(label: l10n.biggestDay, value: longTime(a.listened), note: fullDate(a.start)),
            ],
          ),
        ),
        _Section(
          title: l10n.newToYou,
          child: Text('${l10n.statsNewVsRepeatNote(d.newSongs)} · ${l10n.nNewArtists(d.newArtists)}'),
        ),
      ],
    );
  }
}

String fullDate(DateTime d) => '${dateShort(d)} ${d.year}';
String exactTime(Duration d) =>
    '${d.inHours}:${(d.inMinutes % 60).toString().padLeft(2, "0")}:${(d.inSeconds % 60).toString().padLeft(2, "0")}';

class StatsListing extends ConsumerStatefulWidget {
  const StatsListing({super.key, required this.selection, required this.history});
  final Selection selection;
  final bool history;
  @override
  ConsumerState<StatsListing> createState() => _ListingState();
}

class _ListingState extends ConsumerState<StatsListing> {
  RankKind kind = RankKind.track;
  int page = 0;
  bool time = false;
  String query = '';
  Timer? debounce;
  @override
  void dispose() {
    debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final history = widget.history;
    final q = (key: widget.selection, kind: history ? null : kind, time: time, page: page, query: query);
    final labels = [l10n.songs, l10n.artists, l10n.albums, l10n.genres];
    final scheme = Theme.of(context).colorScheme;
    void update(VoidCallback f) => setState(() {
      page = 0;
      f();
    });
    Widget list(int length, IndexedWidgetBuilder item) {
      final count = math.min(pageSize, length);
      return Column(
        children: [
          Expanded(
            child: count == 0
                ? Center(child: Text(l10n.nothingHereYet))
                : SmoothScroll(
                    key: ValueKey(q),
                    builder: (ctrl) => ListView.builder(
                      controller: ctrl,
                      itemCount: count,
                      padding: EdgeInsets.fromLTRB(6, 0, 6, bottomInset(context)),
                      itemBuilder: item,
                    ),
                  ),
          ),
          if (page > 0 || length > pageSize)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: l10n.previous,
                  onPressed: page == 0 ? null : () => setState(() => page--),
                  icon: const Icon(Icons.chevron_left),
                ),
                Text('${page * pageSize + 1} – ${page * pageSize + count}'),
                IconButton(
                  tooltip: l10n.next,
                  onPressed: length <= pageSize ? null : () => setState(() => page++),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
        ],
      );
    }

    Widget loading() => const Center(child: CircularProgressIndicator());
    Widget error(Object e, StackTrace st) => ErrorText(e, stack: st, where: 'stats');
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: history
              ? TextField(
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: l10n.statsSearch,
                    isDense: true,
                  ),
                  onChanged: (v) {
                    debounce?.cancel();
                    debounce = Timer(const Duration(milliseconds: 260), () => update(() => query = v.trim()));
                  },
                )
              : Wrap(
                  spacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    DropdownButton<RankKind>(
                      value: kind,
                      underline: const SizedBox.shrink(),
                      items: [
                        for (final k in RankKind.values) DropdownMenuItem(value: k, child: Text(labels[k.index])),
                      ],
                      onChanged: (v) => update(() => kind = v!),
                    ),
                    Tooltip(
                      message: l10n.statsSort,
                      child: SegmentedButton<bool>(
                        showSelectedIcon: false,
                        segments: [
                          ButtonSegment(value: false, label: Text(l10n.plays)),
                          ButtonSegment(value: true, label: Text(l10n.statsClock)),
                        ],
                        selected: {time},
                        onSelectionChanged: (v) => update(() => time = v.first),
                      ),
                    ),
                  ],
                ),
        ),
        Expanded(
          child: history
              ? ref
                    .watch(historyProvider(q))
                    .when(
                      loading: loading,
                      error: error,
                      data: (rows) => list(rows.length, (ctx, i) {
                        final r = rows[i], t = r.track;
                        final repeated = i + 1 < rows.length && rows[i + 1].track.id == t.id;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (i == 0 || !DateUtils.isSameDay(rows[i - 1].playedAt, r.playedAt))
                              Padding(
                                padding: const EdgeInsets.fromLTRB(16, 14, 12, 6),
                                child: Text(fullDate(r.playedAt), style: Theme.of(ctx).textTheme.titleSmall),
                              ),
                            ListTile(
                              leading: Artwork(path: t.artworkPath, size: 42, seed: t.album),
                              title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                              subtitle: Text(t.displayArtist, maxLines: 1, overflow: TextOverflow.ellipsis),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (repeated)
                                    Tooltip(message: l10n.statsRepeat, child: const Icon(Icons.repeat_one, size: 18)),
                                  Text(
                                    '${timeShort(r.playedAt)}\n${exactTime(r.listened)}',
                                    textAlign: TextAlign.end,
                                    style: Theme.of(ctx).textTheme.labelSmall,
                                  ),
                                ],
                              ),
                              onTap: () => ref.read(playerControllerProvider).playTracks([t]),
                            ),
                          ],
                        );
                      }),
                    )
              : ref
                    .watch(rankingProvider(q))
                    .when(
                      loading: loading,
                      error: error,
                      data: (rows) => list(rows.length, (ctx, i) {
                        final r = rows[i], t = r.track;
                        return ListTile(
                          leading: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 34,
                                child: FittedBox(fit: BoxFit.scaleDown, child: Text('${page * pageSize + i + 1}')),
                              ),
                              Artwork(path: t.artworkPath, size: 42, seed: r.name),
                            ],
                          ),
                          title: Text(
                            [r.name, if (r.detail.isNotEmpty) r.detail].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${l10n.nPlays(r.plays)} · ${exactTime(r.time)}'),
                              const SizedBox(height: 5),
                              LinearProgressIndicator(
                                minHeight: 3,
                                backgroundColor: scheme.onSurface.withValues(alpha: .07),
                                value: (time ? r.time.inMilliseconds : r.plays) / math.max(1, r.leader),
                              ),
                            ],
                          ),
                          onTap: switch (kind) {
                            RankKind.track => () => ref.read(playerControllerProvider).playTracks([
                              for (final row in rows.take(pageSize)) row.track,
                            ], startIndex: i),
                            RankKind.album => () => context.go(Routes.album(r.name, r.detail)),
                            RankKind.artist => () => context.go(Routes.artist(r.name)),
                            RankKind.genre => null,
                          },
                        );
                      }),
                    ),
        ),
      ],
    );
  }
}

/// Library tab: what you own, whatever you listened to.
class StatsLibrary extends ConsumerWidget {
  const StatsLibrary({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(libraryStatsProvider);
    return stats.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, st) => ErrorText(e, stack: st, where: 'stats'),
      data: (s) {
        final maxDecade = s.decades.fold<int>(1, (m, e) => math.max(m, e.value));
        final maxGenre = s.genres.fold<int>(1, (m, e) => math.max(m, e.value));
        final maxFormat = s.formats.fold<int>(1, (m, e) => math.max(m, e.value));
        String percent(int part) => s.songs == 0 ? '–' : '${(part / s.songs * 100).round()} %';
        final days = s.totalLength.inHours / 24;
        return SmoothListView(
          padding: EdgeInsets.fromLTRB(20, 20, 20, bottomInset(context)),
          children: [
            _Section(
              title: l10n.yourLibrary,
              child: _Tiles(
                children: [
                  _Tile(label: l10n.songs, value: '${s.songs}'),
                  _Tile(
                    label: l10n.totalLength,
                    value: longTime(s.totalLength),
                    note: days >= 1 ? l10n.daysNonstop(fmtNum(days, 1)) : null,
                  ),
                  _Tile(label: l10n.artists, value: '${s.artists}'),
                  _Tile(label: l10n.albums, value: '${s.albums}'),
                  _Tile(
                    label: l10n.statsHeard,
                    value: '${s.songs - s.neverPlayed}',
                    note: percent(s.songs - s.neverPlayed),
                  ),
                  if (s.bytes > 0)
                    _Tile(
                      label: l10n.statsStorage,
                      value: s.bytes < 1073741824
                          ? l10n.mb(fmtNum(s.bytes / 1048576, 1))
                          : l10n.gb(fmtNum(s.bytes / 1073741824, 2)),
                    ),
                  _Tile(label: l10n.averageSong, value: longTime(s.averageLength)),
                  _Tile(label: l10n.favorites, value: '${s.favorites}', note: percent(s.favorites)),
                  _Tile(label: l10n.neverPlayed, value: '${s.neverPlayed}', note: percent(s.neverPlayed)),
                  _Tile(label: l10n.withACover, value: percent(s.withCover), note: l10n.fullyTagged(s.withTags)),
                ],
              ),
            ),
            if (s.longest != null)
              _Section(
                title: l10n.extremes,
                child: _Tiles(
                  children: [
                    _Tile(
                      label: l10n.longest(s.longest!.title),
                      value: longTime(s.longest!.duration),
                      note: s.longest!.displayArtist,
                    ),
                    _Tile(
                      label: l10n.shortest(s.shortest!.title),
                      value: l10n.secondsValue(s.shortest!.duration.inSeconds),
                      note: s.shortest!.displayArtist,
                    ),
                  ],
                ),
              ),
            if (s.formats.isNotEmpty)
              _Section(
                title: l10n.fileTypes,
                child: ShareBars(
                  rows: [for (final e in s.formats.take(8)) (e.key.toUpperCase(), e.value / maxFormat, '${e.value}')],
                ),
              ),
            if (s.genres.isNotEmpty)
              _Section(
                title: l10n.genres,
                child: ShareBars(rows: [for (final e in s.genres.take(12)) (e.key, e.value / maxGenre, '${e.value}')]),
              ),
            if (s.decades.isNotEmpty)
              _Section(
                title: l10n.decades,
                child: ShareBars(
                  rows: [for (final e in s.decades) (l10n.decade(e.key), e.value / maxDecade, '${e.value}')],
                ),
              ),
          ],
        );
      },
    );
  }
}
