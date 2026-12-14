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
  StatsPeriod.week => '${dateShort(d)} – ${fullDate(DateTime(d.year, d.month, d.day + 6))}',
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
          child: Text([l10n.wrapMono, l10n.wrapCover, l10n.wrapTheme][i.index], maxLines: 1, overflow: TextOverflow.ellipsis),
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
            if (s.hasData && s.data!.slides.isNotEmpty) return WrappedCards(report: s.data!, style: ink);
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

  @override
  Widget build(BuildContext context) => ref
      .watch(editionsProvider)
      .when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, st) => ErrorText(e, stack: st, where: 'wrapped'),
        data: (entries) {
          if (entries.isEmpty) return Center(child: Text(l10n.noListensYetInThisPeriod));
          final now = DateTime.now(), latest = <StatsPeriod>{};
          final current = <Edition>[], recent = <Edition>[], archive = <Edition>[];
          for (final e in entries) {
            if (e.preview(now) || e.period == StatsPeriod.allTime) {
              current.add(e);
            } else if (latest.add(e.period)) {
              recent.add(e);
            } else {
              archive.add(e);
            }
          }
          archive.sort((a, b) => b.start.compareTo(a.start));
          final scheme = Theme.of(context).colorScheme;
          return LayoutBuilder(
            builder: (context, c) {
              final width = math.min(1080.0, c.maxWidth - 32), scale = MediaQuery.textScalerOf(context).scale(14) / 14;
              final columns = (width / (245 * scale)).floor().clamp(1, 4);
              return Center(
                child: SizedBox(
                  width: width,
                  child: CustomScrollView(
                    slivers: [
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 20),
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 20,
                            runSpacing: 12,
                            children: [
                              Text(
                                'Prism  /  ${l10n.wrapped}',
                                style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w900, letterSpacing: -1),
                              ),
                              _styles(ink, (v) => setState(() => ink = v)),
                            ],
                          ),
                        ),
                      ),
                      for (final group in [(l10n.wrapped, current), (l10n.wrapLatest, recent), (l10n.wrapArchive, archive)])
                        if (group.$2.isNotEmpty) ...[
                          if (group.$2 != current)
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: const EdgeInsets.only(top: 10, bottom: 12),
                                child: Text(group.$1, style: Theme.of(context).textTheme.titleMedium),
                              ),
                            ),
                          SliverGrid.builder(
                            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: columns,
                              mainAxisExtent: (group.$2 == archive ? 110 : 151) * scale.clamp(1.0, 1.65),
                              crossAxisSpacing: 10,
                              mainAxisSpacing: 10,
                            ),
                            itemCount: group.$2.length,
                            itemBuilder: (context, i) {
                              final e = group.$2[i], light = e.preview(now);
                              final fg = light ? scheme.surface : scheme.onSurface;
                              return Material(
                                color: light ? scheme.onSurface : scheme.surfaceContainerHigh,
                                clipBehavior: Clip.hardEdge,
                                child: InkWell(
                                  onTap: () => open(e),
                                  child: Stack(
                                    children: [
                                      Positioned(
                                        right: -44,
                                        top: -36,
                                        child: CustomPaint(
                                          size: const Size.square(156),
                                          painter: _Grooves(fg.withValues(alpha: .17), e.period.index),
                                        ),
                                      ),
                                      Positioned.fill(
                                        child: Padding(
                                          padding: const EdgeInsets.all(14),
                                          child: DefaultTextStyle(
                                            style: TextStyle(color: fg, fontWeight: FontWeight.w600, fontSize: 14),
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Expanded(child: _line(e.period.label.toUpperCase(), 13)),
                                                    Icon(Icons.north_east, size: 17, color: fg),
                                                  ],
                                                ),
                                                if (light)
                                                  Padding(
                                                    padding: const EdgeInsets.only(top: 6),
                                                    child: _line(l10n.wrapPreview, 13, weight: FontWeight.w400),
                                                  ),
                                                const Spacer(),
                                                _line(_date(e.period, e.start), 23),
                                                const SizedBox(height: 4),
                                                _line('${longTime(e.time)}   /   ${l10n.nPlays(e.plays)}', 13),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      const SliverToBoxAdapter(child: SizedBox(height: 30)),
                    ],
                  ),
                ),
              );
            },
          );
        },
      );
}

class WrappedCards extends ConsumerStatefulWidget {
  const WrappedCards({super.key, required this.report, this.style = Ink.mono, this.autoplay = true});
  final WrappedReport report;
  final Ink style;
  final bool autoplay;
  @override
  ConsumerState<WrappedCards> createState() => _Story();
}

class _Story extends ConsumerState<WrappedCards> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final clock = AnimationController(vsync: this, animationBehavior: AnimationBehavior.preserve, duration: const Duration(seconds: 7))
    ..addStatusListener((s) {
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
    final path = widget.report.stats.topTracks.map((t) => t.item.artworkPath).whereType<String>().where(_local).firstOrNull;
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
    if (!TickerMode.valuesOf(context).enabled || !(ModalRoute.isCurrentOf(context) ?? true)) {
      playing = false;
      clock.stop();
    } else if (playing && !clock.isAnimating) {
      clock.forward();
    }
  }

  void pause() {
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

  double drag = 0;
  final capture = GlobalKey();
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
          setState(() => printing = (slide, choice.square ? 480.0 : 480 * 16 / 9, ink, seed));
          await WidgetsBinding.instance.endOfFrame;
          if (!mounted) throw StateError('disposed');
          return wrappedPng(capture);
        },
        () {
          if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.statsImageSaved)));
        },
      );
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.exportFailed(e.toString()))));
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
    final title = _date(r.period, r.stats.from);
    final size = MediaQuery.sizeOf(context);
    final wide = size.aspectRatio > 1.21 && size.width >= 550;
    final posterHeight = wide ? 646.0 : ((size.height - 160) / size.width * 480).clamp(580.0, 820.0);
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
          IconButton(tooltip: l10n.wrapSave, onPressed: export, icon: const Icon(Icons.ios_share_rounded)),
        ],
      ),
    );
    final poster = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: (_) => drag = 0,
      onHorizontalDragUpdate: (d) => drag += d.delta.dx,
      onHorizontalDragEnd: (d) {
        final dx = d.velocity.pixelsPerSecond.dx;
        if (dx.abs() > 260 || drag.abs() > 36) go(index + ((dx.abs() > 260 ? dx : drag) < 0 ? 1 : -1));
      },
      child: Center(
        child: FutureBuilder<Color?>(
          future: ink == Ink.cover ? palette : null,
          builder: (context, s) => AnimatedSwitcher(
            duration: context.motion.d(PrismMotion.short),
            child: _frame(r, slides[index], ink, s.data, posterHeight, ValueKey(index), null),
          ),
        ),
      ),
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (!busy) Navigator.maybePop(context);
        },
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => go(index + 1),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => go(index - 1),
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
                                '${index + 1}  /  ${slides.length}    ${r.preview ? l10n.wrapPreview : l10n.wrapped}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            CloseButton(onPressed: () => Navigator.maybePop(context)),
                          ],
                        ),
                        AnimatedBuilder(
                          animation: clock,
                          builder: (context, _) => Row(
                            children: [
                              for (int i = 0; i < slides.length; i++)
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 2),
                                    child: LinearProgressIndicator(
                                      minHeight: 3,
                                      value: i < index
                                          ? 1
                                          : i == index
                                          ? clock.value
                                          : 0,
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
                                        padding: const EdgeInsets.symmetric(horizontal: 25),
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: SizedBox(
                                            width: 335,
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                _line('PRISM    /    ${r.period.label.toUpperCase()}', 18),
                                                const SizedBox(height: 22),
                                                Text(
                                                  title,
                                                  style: const TextStyle(
                                                    fontSize: 52,
                                                    height: 1,
                                                    fontWeight: FontWeight.w900,
                                                    letterSpacing: -2,
                                                  ),
                                                ),
                                                const SizedBox(height: 36),
                                                buttons,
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
                            builder: (context, s) => s.connectionState == ConnectionState.done && s.data == null
                                ? Text(l10n.wrapFallback, maxLines: 1, overflow: TextOverflow.ellipsis)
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
