import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart' hide Ink;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/providers.dart';
import '../../../core/motion/smooth_scroll.dart';
import '../../../core/widgets/artwork.dart';
import '../../player/application/player_providers.dart';
import '../../playlists/presentation/playlist_dialogs.dart';
import '../../../core/theme/prism_theme_extensions.dart';
import '../../../core/diagnostics/error_ui.dart';
import '../../../l10n/l10n.dart';
import '../domain/wrapped.dart';
import '../data/stats_repository.dart';
import '../application/stats_providers.dart';
import 'stats_overview.dart';

part 'wrapped_poster.dart';
part 'wrapped_export.dart';

String _date(StatsPeriod p, DateTime d) => switch (p) {
  StatsPeriod.year => d.year.toString(),
  StatsPeriod.month => monthYear(d),
  StatsPeriod.week =>
    '${dateShort(d)} – ${fullDate(DateTime(d.year, d.month, d.day + 6))}',
  _ => p.label,
};
Widget _styles(Ink ink, ValueChanged<Ink> change) => SizedBox(
  width: 220,
  child: DropdownButton<Ink>(
    isExpanded: true,
    value: ink,
    underline: const SizedBox.shrink(),
    isDense: true,
    items: [
      for (final i in Ink.values)
        DropdownMenuItem(
          value: i,
          child: Text(
            _inkLabel(i),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
    ],
    onChanged: (v) {
      if (v != null) change(v);
    },
  ),
);

class WrappedHub extends ConsumerStatefulWidget {
  const WrappedHub({super.key});
  @override
  ConsumerState<WrappedHub> createState() => _Hub();
}

class _Hub extends ConsumerState<WrappedHub> {
  Ink ink = Ink.mono;
  void open(Edition e) {
    final repo = ref.read(statsRepositoryProvider);
    final future = repo.wrapped(e, DateTime.now());
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => FutureBuilder<WrappedReport>(
          future: future,
          builder: (context, s) {
            if (s.hasData && s.data!.slides.isNotEmpty) {
              return WrappedCards(report: s.data!, style: ink);
            }
            return Scaffold(
              appBar: AppBar(),
              body: Center(
                child: s.hasError
                    ? ErrorText(s.error!, stack: s.stackTrace, where: 'wrapped')
                    : s.hasData
                    ? Text(l10n.noListensYetInThisPeriod)
                    : const CircularProgressIndicator(),
              ),
            );
          },
        ),
      ),
    );
  }

  StatsPeriod? filter;

  @override
  Widget build(BuildContext context) => ref
      .watch(editionsProvider)
      .when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, st) => ErrorText(e, stack: st, where: 'wrapped'),
        data: (entries) {
          if (entries.isEmpty) {
            return Center(child: Text(l10n.noListensYetInThisPeriod));
          }
          final now = DateTime.now();
          final periods = entries.map((e) => e.period).toSet();
          final selected = periods.contains(filter) ? filter : null;
          final visible = entries
              .where((e) => selected == null || e.period == selected)
              .toList();
          final live = visible.where((e) => e.preview(now)).toList();
          final allTime = visible
              .where((e) => e.period == StatsPeriod.allTime)
              .toList();
          final archive =
              visible
                  .where(
                    (e) => e.period != StatsPeriod.allTime && !e.preview(now),
                  )
                  .toList()
                ..sort((a, b) => b.start.compareTo(a.start));
          final latest = <Edition>[];
          final seen = <StatsPeriod>{};
          archive.removeWhere((e) {
            if (!seen.add(e.period)) return false;
            latest.add(e);
            return true;
          });
          // Lead with a completed edition when available. Previews change as the user listens.
          final featured = latest.isNotEmpty
              ? latest.removeAt(0)
              : live.isNotEmpty
              ? live.removeAt(0)
              : allTime.removeAt(0);
          final theme = Theme.of(context);
          final text = theme.textTheme;
          return LayoutBuilder(
            builder: (context, c) {
              final width = math.max(1.0, math.min(1080.0, c.maxWidth - 32));
              final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
              final columns = (width / (230 * scale)).floor().clamp(1, 4);
              return Center(
                child: SizedBox(
                  width: width,
                  child: SmoothCustomScrollView(
                    slivers: [
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 14, bottom: 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      l10n.wrapped,
                                      style: text.headlineSmall?.copyWith(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  PopupMenuButton<Ink>(
                                    tooltip: l10n.wrapAppearance,
                                    initialValue: ink,
                                    icon: const Icon(Icons.palette_outlined),
                                    onSelected: (v) => setState(() => ink = v),
                                    itemBuilder: (_) => [
                                      for (final v in Ink.values)
                                        CheckedPopupMenuItem(
                                          value: v,
                                          checked: ink == v,
                                          child: Text(_inkLabel(v)),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  for (final p in <StatsPeriod?>[
                                    null,
                                    ...periods,
                                  ])
                                    ChoiceChip(
                                      showCheckmark: false,
                                      visualDensity: VisualDensity.compact,
                                      label: Text(
                                        p?.label ?? l10n.wrapAllEditions,
                                      ),
                                      selected: selected == p,
                                      onSelected: (_) =>
                                          setState(() => filter = p),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: _EditionCover(
                          entry: featured,
                          featured: true,
                          wide: width >= 580,
                          preview: featured.preview(now),
                          onTap: () => open(featured),
                        ),
                      ),
                      for (final group in [
                        (l10n.wrapCurrentEdition, live),
                        (l10n.wrapLatest, latest),
                        (l10n.wrapEntireHistory, allTime),
                        (l10n.wrapArchive, archive),
                      ])
                        if (group.$2.isNotEmpty) ...[
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: const EdgeInsets.only(
                                top: 22,
                                bottom: 10,
                              ),
                              child: Text(group.$1, style: text.titleMedium),
                            ),
                          ),
                          SliverGrid.builder(
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: columns,
                                  mainAxisExtent: 126 * scale.clamp(1, 1.8),
                                  crossAxisSpacing: 10,
                                  mainAxisSpacing: 10,
                                ),
                            itemCount: group.$2.length,
                            itemBuilder: (context, i) {
                              final e = group.$2[i];
                              return _EditionCover(
                                entry: e,
                                preview: e.preview(now),
                                onTap: () => open(e),
                              );
                            },
                          ),
                        ],
                      const SliverToBoxAdapter(child: SizedBox(height: 28)),
                    ],
                  ),
                ),
              );
            },
          );
        },
      );
}

String _inkLabel(Ink i) =>
    [l10n.wrapMono, l10n.wrapCover, l10n.wrapTheme][i.index];

class _EditionCover extends ConsumerWidget {
  const _EditionCover({
    required this.entry,
    required this.onTap,
    required this.preview,
    this.featured = false,
    this.wide = false,
  });
  final Edition entry;
  final VoidCallback onTap;
  final bool preview, featured, wide;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final fg = featured ? scheme.surface : scheme.onSurface;
    final date = _date(entry.period, entry.start);
    final lead = featured
        ? ref.watch(editionLeaderProvider(entry)).value
        : null;
    final art = lead?.track.artworkPath;
    final hasArt = art != null && _local(art);
    final coverSize = wide ? 108.0 : 38.0;
    Widget cover() => ClipOval(
      child: Artwork(
        path: hasArt ? art : null,
        size: coverSize,
        seed: lead?.track.album ?? date,
      ),
    );
    return Material(
      color: featured ? scheme.onSurface : scheme.surfaceContainerHigh,
      borderRadius: featured ? context.shape.large : context.shape.medium,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          children: [
            Positioned(
              right: wide
                  ? -32
                  : featured
                  ? -108
                  : -48,
              top: wide
                  ? -46
                  : featured
                  ? -67
                  : -34,
              child: CustomPaint(
                size: Size.square(
                  wide
                      ? 348
                      : featured
                      ? 262
                      : 172,
                ),
                painter: _Grooves(
                  fg.withValues(alpha: wide ? .22 : .10),
                  featured ? 0 : entry.period.index,
                ),
              ),
            ),
            if (wide && lead != null)
              Positioned(
                right: 142 - coverSize / 2,
                top: 128 - coverSize / 2,
                child: hasArt
                    ? cover()
                    : Icon(Icons.album_rounded, size: coverSize, color: fg),
              ),
            Padding(
              padding: wide
                  ? const EdgeInsets.fromLTRB(24, 22, 242, 22)
                  : EdgeInsets.all(featured ? 20 : 14),
              child: DefaultTextStyle(
                style: TextStyle(color: fg),
                child: Column(
                  mainAxisSize: featured ? MainAxisSize.min : MainAxisSize.max,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _line(
                            [
                              if (entry.period != StatsPeriod.allTime)
                                entry.period.label.toUpperCase(),
                              if (preview) l10n.wrapPreview,
                              if (entry.period == StatsPeriod.allTime)
                                l10n.wrapped,
                            ].join('   /   '),
                            14,
                          ),
                        ),
                        if (!featured)
                          Icon(Icons.north_east_rounded, size: 17, color: fg),
                      ],
                    ),
                    if (featured)
                      const SizedBox(height: 20)
                    else
                      const Spacer(),
                    _line(date, featured ? 40 : 23),
                    const SizedBox(height: 7),
                    _line(
                      '${longTime(entry.time)}    /    ${l10n.nPlays(entry.plays)}',
                      featured ? 16 : 13,
                      weight: FontWeight.w500,
                    ),
                    if (featured) ...[
                      if (lead != null) ...[
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            if (!wide && hasArt) ...[
                              cover(),
                              const SizedBox(width: 10),
                            ],
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _line(
                                    '${l10n.yourTopSong}   /   ${l10n.nPlays(lead.plays)}',
                                    12,
                                    weight: FontWeight.w500,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${lead.track.title} · ${lead.track.displayArtist}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: fg,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 22),
                      Row(
                        children: [
                          Icon(
                            Icons.play_circle_fill_rounded,
                            color: fg,
                            size: 27,
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: _line(l10n.wrapShow, 16)),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class WrappedCards extends ConsumerStatefulWidget {
  const WrappedCards({
    super.key,
    required this.report,
    this.style = Ink.mono,
    this.autoplay = true,
  });
  final WrappedReport report;
  final Ink style;
  final bool autoplay;
  @override
  ConsumerState<WrappedCards> createState() => _Story();
}

class _Story extends ConsumerState<WrappedCards>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final clock =
      AnimationController(
        vsync: this,
        animationBehavior: AnimationBehavior.preserve,
        duration: const Duration(seconds: 7),
      )..addStatusListener((s) {
        if (s == AnimationStatus.completed) {
          if (index + 1 < slides.length) {
            go(index + 1);
          } else {
            setState(() => playing = false);
          }
        }
      });
  late Ink ink = widget.style;
  late bool playing = widget.autoplay;
  int index = 0;
  bool busy = false;
  late final List<Spread> slides = widget.report.slides;
  late final Future<Color?> palette = _seed();
  Future<Color?> _seed() async {
    final path = widget.report.stats.topTracks
        .map((t) => t.item.artworkPath)
        .whereType<String>()
        .where(_local)
        .firstOrNull;
    if (path == null) return null;
    return (await ref.read(albumPaletteExtractorProvider).fromFile(path))?.seed;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!TickerMode.valuesOf(context).enabled ||
        !(ModalRoute.isCurrentOf(context) ?? true)) {
      _holdResume = false;
      playing = false;
      clock.stop();
    } else if (playing && !clock.isAnimating) {
      clock.forward();
    }
  }

  void pause() {
    _holdResume = false;
    clock.stop();
    if (playing) setState(() => playing = false);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) pause();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    clock.dispose();
    super.dispose();
  }

  void go(int i) {
    if (busy || i < 0 || i >= slides.length) return;
    _holdResume = false;
    clock.reset();
    setState(() => index = i);
    if (playing) clock.forward();
  }

  void toggle() {
    if (playing) {
      pause();
      return;
    }
    if (clock.isCompleted) go(0);
    setState(() => playing = true);
    clock.forward();
  }

  String _chapterName(Spread slide) => switch (slide) {
    Spread.total => l10n.wrapTime,
    Spread.song => l10n.yourTopSong,
    Spread.artists => l10n.topArtists,
    Spread.rhythm => l10n.whenYouListen,
    Spread.streak => l10n.longestListeningStreak,
    Spread.bookends => l10n.wrapStartEnd,
    Spread.tracks => l10n.topSongs,
    Spread.albums => l10n.topAlbums,
    Spread.genres => l10n.topGenres,
    Spread.day => l10n.biggestDay,
    Spread.discoveries => l10n.wrapDiscoveries,
    Spread.repeat => l10n.wrapRepeat,
    Spread.comparison => l10n.wrapChange,
    Spread.evolution =>
      widget.report.period == StatsPeriod.month
          ? l10n.wrapDailyChart
          : widget.report.dashboard?.years == true
          ? l10n.wrapYearlyChart
          : l10n.wrapMonthlyChart,
    Spread.badges => l10n.wrapStyle,
    Spread.finale => l10n.wrapSummary,
  };

  Future<void> chapters() async {
    pause();
    final active = GlobalKey();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final row = active.currentContext;
      if (row != null && row.mounted) {
        Scrollable.ensureVisible(row, alignment: .45);
      }
    });
    final selected = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(l10n.wrapChapters),
        insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
        children: [
          for (final (i, slide) in slides.indexed)
            ListTile(
              key: index == i ? active : null,
              selected: index == i,
              leading: Text(
                fmtNum(i + 1).padLeft(2, '0'),
                style: Theme.of(ctx).textTheme.labelLarge,
              ),
              title: Text(_chapterName(slide)),
              trailing: index == i ? const Icon(Icons.equalizer_rounded) : null,
              onTap: () => Navigator.pop(ctx, i),
            ),
        ],
      ),
    );
    if (selected != null && mounted) go(selected);
  }

  Future<void> mix() async {
    pause();
    final songs = widget.report.mix;
    if (songs.isEmpty) return;
    final choice = await showDialog<int>(
      context: context,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(14),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 510, maxHeight: 600),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 8, 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.wrapMix,
                            style: Theme.of(ctx).textTheme.titleLarge,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            l10n.nSongs(songs.length),
                            style: Theme.of(ctx).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.addToPlaylist2,
                      onPressed: () => Navigator.pop(ctx, -1),
                      icon: const Icon(Icons.playlist_add_rounded),
                    ),
                    const CloseButton(),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => Navigator.pop(ctx, 0),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: Text(
                      l10n.wrapPlayMix,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ),
              Flexible(
                child: SmoothListView(
                  shrinkWrap: songs.length < 7,
                  padding: const EdgeInsets.only(bottom: 10),
                  children: [
                    for (final (i, t) in songs.indexed)
                      ListTile(
                        leading: Artwork(
                          path: t.artworkPath,
                          size: 42,
                          seed: t.album,
                        ),
                        title: Text(
                          t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          t.displayArtist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: const Icon(Icons.play_arrow_rounded),
                        onTap: () => Navigator.pop(ctx, i),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice < 0) {
      await showAddToPlaylistDialog(context, ref, [
        for (final t in songs) t.id,
      ]);
    } else {
      await ref
          .read(playerControllerProvider)
          .playTracks(songs, startIndex: choice, shuffle: false);
    }
  }

  Widget _mixButton() => FilledButton.tonalIcon(
    icon: const Icon(Icons.queue_music_rounded, size: 19),
    onPressed: mix,
    label: Text(l10n.wrapMix, maxLines: 1, overflow: TextOverflow.ellipsis),
  );

  bool _holdResume = false;
  void _release() {
    final resume = _holdResume;
    _holdResume = false;
    if (resume &&
        !busy &&
        mounted &&
        (ModalRoute.isCurrentOf(context) ?? true) &&
        TickerMode.valuesOf(context).enabled) {
      toggle();
    }
  }

  double drag = 0;
  final capture = GlobalKey();
  final _posterKey = GlobalKey();
  (Spread, double, Ink, Color?)? printing;
  Future<void> export() async {
    if (busy) return;
    pause();
    setState(() => busy = true);
    try {
      final choice = await _options(context, ink);
      if (choice == null || !mounted) return;
      setState(() => ink = choice.style);
      final seed = ink == Ink.cover ? await palette : null;
      if (!mounted) return;
      final list = switch (choice.scope) {
        0 => [slides[index]],
        1 => [Spread.finale],
        _ => slides,
      };
      await _save(
        list,
        choice.share,
        (slide) async {
          if (!mounted) throw StateError('disposed');
          for (final path in _images(widget.report, slide)) {
            await precacheImage(_image(path), context, onError: (_, _) {});
            if (!mounted) throw StateError('disposed');
          }
          setState(
            () => printing = (
              slide,
              choice.square ? 480.0 : 480 * 16 / 9,
              ink,
              seed,
            ),
          );
          await WidgetsBinding.instance.endOfFrame;
          if (!mounted) throw StateError('disposed');
          return wrappedPng(capture);
        },
        () {
          if (mounted) {
            ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text(l10n.statsImageSaved)));
          }
        },
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.exportFailed(e.toString()))),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          printing = null;
          busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.report;
    if (slides.isEmpty) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(child: Text(l10n.noListensYetInThisPeriod)),
      );
    }
    final title = _date(r.period, r.stats.from);
    final size = MediaQuery.sizeOf(context);
    final wide = size.aspectRatio > 1.21 && size.width >= 550;
    final posterHeight = wide
        ? 646.0
        : ((size.height - 160) / size.width * 480).clamp(580.0, 820.0);
    final done = clock.isCompleted;
    final buttons = FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: l10n.statsPrevious,
            onPressed: index > 0 ? () => go(index - 1) : null,
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          IconButton.filled(
            tooltip: done
                ? l10n.wrapReplay
                : playing
                ? l10n.pause
                : l10n.statsStoryPlay,
            onPressed: toggle,
            icon: Icon(
              done
                  ? Icons.replay
                  : playing
                  ? Icons.pause_rounded
                  : Icons.play_arrow_rounded,
            ),
          ),
          IconButton(
            tooltip: l10n.statsNext,
            onPressed: index + 1 < slides.length ? () => go(index + 1) : null,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
          IconButton(
            tooltip: l10n.wrapSave,
            onPressed: export,
            icon: const Icon(Icons.ios_share_rounded),
          ),
        ],
      ),
    );
    final poster = GestureDetector(
      key: _posterKey,
      behavior: HitTestBehavior.opaque,
      onLongPressStart: (_) {
        final resume = playing;
        pause();
        _holdResume = resume;
      },
      onLongPressEnd: (_) => _release(),
      onLongPressCancel: _release,
      onTapUp: (details) {
        final dx = details.localPosition.dx;
        final box = _posterKey.currentContext?.findRenderObject() as RenderBox?;
        if (box == null) return;
        if (dx < box.size.width * .3) {
          go(index - 1);
        } else if (dx > box.size.width * .7) {
          go(index + 1);
        } else {
          toggle();
        }
      },
      onHorizontalDragStart: (_) => drag = 0,
      onHorizontalDragUpdate: (d) => drag += d.delta.dx,
      onHorizontalDragEnd: (d) {
        final dx = d.velocity.pixelsPerSecond.dx;
        if (dx.abs() > 260 || drag.abs() > 36) {
          go(index + ((dx.abs() > 260 ? dx : drag) < 0 ? 1 : -1));
        }
      },
      child: Center(
        child: FutureBuilder<Color?>(
          future: ink == Ink.cover ? palette : null,
          builder: (context, s) => AnimatedSwitcher(
            duration: context.motion.d(PrismMotion.short),
            child: _frame(
              r,
              slides[index],
              ink,
              s.data,
              posterHeight,
              ValueKey(index),
              null,
            ),
          ),
        ),
      ),
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (!busy) Navigator.maybePop(context);
        },
        const SingleActivator(LogicalKeyboardKey.home): () => go(0),
        const SingleActivator(LogicalKeyboardKey.end): () =>
            go(slides.length - 1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            go(index + 1),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            go(index - 1),
        const SingleActivator(LogicalKeyboardKey.space): () {
          if (!busy) toggle();
        },
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: SafeArea(
            child: Stack(
              fit: StackFit.expand,
              children: [
                AbsorbPointer(
                  absorbing: busy,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${fmtNum(index + 1)} / ${fmtNum(slides.length)}   ${r.preview ? l10n.wrapPreview : l10n.wrapped}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (!wide && r.mix.isNotEmpty)
                              IconButton(
                                tooltip: l10n.wrapMix,
                                onPressed: mix,
                                icon: const Icon(Icons.queue_music_rounded),
                              ),
                            IconButton(
                              tooltip: l10n.wrapChapters,
                              onPressed: chapters,
                              icon: const Icon(Icons.grid_view_rounded),
                            ),
                            PopupMenuButton<Ink>(
                              tooltip: l10n.wrapAppearance,
                              initialValue: ink,
                              onOpened: pause,
                              icon: const Icon(Icons.palette_outlined),
                              onSelected: (v) => setState(() => ink = v),
                              itemBuilder: (_) => [
                                for (final v in Ink.values)
                                  CheckedPopupMenuItem(
                                    value: v,
                                    checked: ink == v,
                                    child: Text(_inkLabel(v)),
                                  ),
                              ],
                            ),
                            CloseButton(
                              onPressed: () => Navigator.maybePop(context),
                            ),
                          ],
                        ),
                        AnimatedBuilder(
                          animation: clock,
                          builder: (context, _) => Row(
                            children: [
                              for (int i = 0; i < slides.length; i++)
                                Expanded(
                                  child: Semantics(
                                    button: true,
                                    selected: i == index,
                                    label: _chapterName(slides[i]),
                                    child: MouseRegion(
                                      cursor: SystemMouseCursors.click,
                                      child: GestureDetector(
                                        key: ValueKey('chapter-$i'),
                                        behavior: HitTestBehavior.opaque,
                                        onTap: () => go(i),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 2,
                                            vertical: 10,
                                          ),
                                          child: LinearProgressIndicator(
                                            borderRadius: context.shape.small,
                                            minHeight: 4,
                                            value: i < index
                                                ? 1
                                                : i == index
                                                ? (playing || clock.value > 0
                                                      ? clock.value
                                                      : 1)
                                                : 0,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Expanded(
                          child: wide
                              ? Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Flexible(
                                      flex: 4,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 25,
                                        ),
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: SizedBox(
                                            width: 335,
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                _line(
                                                  'PRISM    /    ${r.period.label.toUpperCase()}',
                                                  18,
                                                ),
                                                const SizedBox(height: 22),
                                                Text(
                                                  title,
                                                  style: const TextStyle(
                                                    fontSize: 52,
                                                    height: 1,
                                                    fontWeight: FontWeight.w600,
                                                    letterSpacing: -2,
                                                  ),
                                                ),
                                                const SizedBox(height: 36),
                                                buttons,
                                                if (r.mix.isNotEmpty) ...[
                                                  const SizedBox(height: 18),
                                                  _mixButton(),
                                                ],
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    Flexible(flex: 6, child: poster),
                                  ],
                                )
                              : poster,
                        ),
                        if (!wide) buttons,
                        if (ink == Ink.cover)
                          FutureBuilder<Color?>(
                            future: palette,
                            builder: (context, s) =>
                                s.connectionState == ConnectionState.done &&
                                    s.data == null
                                ? Text(
                                    l10n.wrapFallback,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  )
                                : const SizedBox.shrink(),
                          ),
                      ],
                    ),
                  ),
                ),
                if (printing case final p?) ...[
                  _frame(r, p.$1, p.$3, p.$4, p.$2, null, capture),
                  const ColoredBox(
                    color: Colors.black54,
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
