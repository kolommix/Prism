import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/motion/smooth_scroll.dart';
import '../../../../core/theme/prism_theme_extensions.dart';
import '../../../../l10n/l10n.dart';
import '../../../player/presentation/widgets/waveform_seek_bar.dart';
import '../../data/library_repository.dart';
import '../../domain/track.dart';
import 'library_widgets.dart';

/// A null sort is the original order of a playlist, e.g. most plays first.
String songScrollHint(Track song, TrackSort? sort, int index) {
  String letter(String value) {
    final text = value.trim();
    return text.isEmpty ? '#' : text.characters.first.toUpperCase();
  }

  return switch (sort) {
    TrackSort.title => letter(song.title),
    TrackSort.artist => letter(song.displayArtist),
    TrackSort.album => letter(song.displayAlbum),
    TrackSort.duration => formatDuration(song.duration),
    TrackSort.recentlyAdded when song.addedAt != null => monthYear(song.addedAt!.toLocal()),
    _ => '#${fmtNum(index + 1)}',
  };
}

class SongScrollView extends StatelessWidget {
  const SongScrollView({super.key, required this.songs, required this.sort, required this.header, required this.empty});

  final List<Track> songs;
  final TrackSort? sort;
  final Widget header;
  final Widget empty;

  @override
  Widget build(BuildContext context) {
    final fast = songs.length >= 40;
    final bottom = bottomInset(context);
    final text = Theme.of(context).textTheme;
    final scale = MediaQuery.textScalerOf(context);
    double line(TextStyle style) => scale.scale(style.fontSize!) * (style.height ?? 1.4);
    // The title and subtitle grow at different rates on recent Android.
    final extent = math.max(72.0, (line(text.bodyLarge!) + line(text.bodySmall!) + 32).ceilToDouble());
    return SmoothScroll(
      builder: (controller) {
        final list = CustomScrollView(
          controller: controller,
          slivers: [
            SliverToBoxAdapter(child: header),
            if (songs.isEmpty)
              SliverFillRemaining(hasScrollBody: false, child: empty)
            else
              SliverPadding(
                padding: EdgeInsets.only(right: fast ? 24 : 0, bottom: bottom),
                sliver: TrackSliverList(tracks: songs, itemExtent: fast ? extent : null),
              ),
          ],
        );
        if (!fast) return list;
        return Stack(
          fit: StackFit.expand,
          children: [
            ScrollConfiguration(behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false), child: list),
            Positioned.fill(
              top: 6,
              bottom: bottom,
              child: _SongRail(controller: controller, songs: songs, sort: sort, extent: extent, bottom: bottom),
            ),
          ],
        );
      },
    );
  }
}

class _SongRail extends StatefulWidget {
  const _SongRail({
    required this.controller,
    required this.songs,
    required this.sort,
    required this.extent,
    required this.bottom,
  });
  final ScrollController controller;
  final List<Track> songs;
  final TrackSort? sort;
  final double extent, bottom;

  @override
  State<_SongRail> createState() => _SongRailState();
}

class _SongRailState extends State<_SongRail> {
  bool _dragging = false;
  bool _hover = false;
  double _grab = 0;

  @override
  void initState() {
    super.initState();
    // The restored offset becomes available once the slivers have been laid out.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  ScrollPosition? get _position {
    if (!widget.controller.hasClients) return null;
    final p = widget.controller.position;
    return p.hasContentDimensions ? p : null;
  }

  void _jump(double fraction) {
    final p = _position;
    if (p != null) p.jumpTo(fraction.clamp(0.0, 1.0) * p.maxScrollExtent);
  }

  void _end() {
    if (_dragging) setState(() => _dragging = false);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      if (c.maxHeight < 80) return const SizedBox.shrink();
      final h = c.maxHeight;
      final thumb = (h * .115).clamp(48.0, 82.0);
      final travel = h - thumb;
      final scheme = Theme.of(context).colorScheme;
      final active = _dragging || _hover;
      return AnimatedBuilder(
        animation: widget.controller,
        builder: (context, _) {
          final p = _position;
          final max = p?.maxScrollExtent ?? 0;
          final offset = (p?.pixels ?? 0).clamp(0.0, max);
          final fraction = max > 0 ? offset / max : 0.0;
          final top = fraction * travel;
          final header = max + (p?.viewportDimension ?? 0) - widget.bottom - widget.songs.length * widget.extent;
          int indexAt(double f) => f >= 1
              ? widget.songs.length - 1
              : ((f * max - header) / widget.extent).round().clamp(0, widget.songs.length - 1);
          final index = indexAt(fraction);
          final song = widget.songs[index];
          final hint = songScrollHint(song, widget.sort, index);
          final name = switch (widget.sort) {
            TrackSort.artist => song.displayArtist,
            TrackSort.album => song.displayAlbum,
            _ => song.title,
          };
          String describe(double f) {
            final i = indexAt(f);
            final item = widget.songs[i];
            return '${songScrollHint(item, widget.sort, i)} · ${item.title}';
          }

          return Stack(
            children: [
              if (_dragging)
                Positioned(
                  right: 40,
                  top: (top + thumb / 2 - 30).clamp(0.0, h - 68),
                  child: IgnorePointer(
                    child: Material(
                      color: scheme.surfaceContainerHighest,
                      elevation: 5,
                      borderRadius: context.shape.medium,
                      child: Container(
                        constraints: BoxConstraints(maxWidth: math.min(324, c.maxWidth - 52)),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              flex: 2,
                              child: Text(
                                hint,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
                              ),
                            ),
                            const SizedBox(width: 14),
                            Flexible(flex: 3, child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                key: const ValueKey('songs-drag-region'),
                top: 0,
                bottom: 0,
                right: 0,
                width: 32,
                child: Semantics(
                  label: l10n.libraryFastScroll,
                  value: describe(fraction),
                  increasedValue: describe(fraction + .1),
                  decreasedValue: describe(fraction - .1),
                  onIncrease: () => _jump(fraction + .1),
                  onDecrease: () => _jump(fraction - .1),
                  child: MouseRegion(
                    cursor: _dragging ? SystemMouseCursors.grabbing : SystemMouseCursors.grab,
                    onEnter: (_) => setState(() => _hover = true),
                    onExit: (_) => setState(() => _hover = false),
                    child: GestureDetector(
                      key: const ValueKey('songs-scroll-rail'),
                      behavior: HitTestBehavior.opaque,
                      onVerticalDragDown: (d) {
                        final y = d.localPosition.dy;
                        _grab = y >= top && y <= top + thumb ? y - top : thumb / 2;
                      },
                      onTapDown: (d) {
                        setState(() => _dragging = true);
                        _jump((d.localPosition.dy - _grab) / travel);
                      },
                      onTapUp: (_) => _end(),
                      onTapCancel: _end,
                      onVerticalDragStart: (d) {
                        setState(() => _dragging = true);
                        _jump((d.localPosition.dy - _grab) / travel);
                      },
                      onVerticalDragUpdate: (d) => _jump((d.localPosition.dy - _grab) / travel),
                      onVerticalDragEnd: (_) => _end(),
                      onVerticalDragCancel: _end,
                      child: Stack(
                        alignment: Alignment.topCenter,
                        children: [
                          if (active) Container(width: 2, height: h, color: scheme.onSurface.withValues(alpha: .1)),
                          Positioned(
                            top: top,
                            child: AnimatedContainer(
                              duration: context.motion.d(PrismMotion.short),
                              curve: PrismMotion.curve,
                              width: active ? 12 : 7,
                              height: thumb,
                              decoration: BoxDecoration(
                                color: active ? scheme.primary : scheme.onSurface.withValues(alpha: .42),
                                borderRadius: context.shape.small,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      );
    },
  );
}
