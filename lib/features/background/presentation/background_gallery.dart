import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/motion/smooth_scroll.dart';
import '../../../core/theme/prism_theme_extensions.dart';
import '../../../core/widgets/led_dot.dart';
import '../../../l10n/l10n.dart';
import '../../library/presentation/widgets/library_widgets.dart';
import '../domain/background_config.dart';
import 'live_background.dart';

/// The picker keeps its position when the user changes styles or tunes a slider.
/// Only a change of collection takes it back to the top.
class BackgroundGallery extends StatefulWidget {
  const BackgroundGallery({super.key, required this.config, required this.onSelect, required this.showMedia});

  final BackgroundConfig config;
  final ValueChanged<BackgroundStyle> onSelect;
  final bool showMedia;

  @override
  State<BackgroundGallery> createState() => _BackgroundGalleryState();
}

class _BackgroundGalleryState extends State<BackgroundGallery> {
  BackgroundCollection? _filter;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final cfg = widget.config;
    final groups = _filter == null ? BackgroundCollection.values : [_filter!];
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final compact = w < 580;
        final pad = compact ? 14.0 : 22.0;
        final gap = compact ? 10.0 : 14.0;
        final columns = w < 300
            ? 1
            : w < 668 || (_filter != null && w < 1120)
            ? 2
            : 3;
        final width = (w - 2 * pad - gap * (columns - 1)) / columns;
        final rowHeight = (constraints.maxHeight - 60 - 2 * gap - bottomInset(context)) / 3;
        final height = _filter != null && columns == 2 && !compact
            ? rowHeight.clamp(width * .46, width * .59)
            : (width * .56).clamp(112.0, 268.0);
        final tabs = [null, ...BackgroundCollection.values];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(pad, 4, pad, 10),
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final group in tabs)
                    Padding(
                      padding: EdgeInsets.only(right: compact ? 0 : 6),
                      child: Semantics(
                        selected: _filter == group,
                        child: TextButton(
                          key: ValueKey('bg-filter-${group?.name ?? 'all'}'),
                          style: TextButton.styleFrom(
                            minimumSize: Size(compact ? 38 : 46, 40),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 16),
                            backgroundColor: group == _filter ? scheme.onSurface.withValues(alpha: .10) : null,
                            foregroundColor: group == _filter ? scheme.onSurface : scheme.onSurfaceVariant,
                            textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
                              fontSize: compact ? 12 : 14,
                              fontWeight: group == _filter ? FontWeight.w600 : FontWeight.w500,
                            ),
                          ),
                          onPressed: () => setState(() => _filter = group),
                          child: Text(group?.label ?? l10n.bgAll),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: SmoothCustomScrollView(
                key: ValueKey(_filter),
                slivers: [
                  if (widget.showMedia)
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(pad, 4, pad, 12),
                      sliver: SliverToBoxAdapter(
                        child: BackgroundSources(config: cfg, onSelect: widget.onSelect),
                      ),
                    ),
                  for (final group in groups) ...[
                    if (_filter == null)
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(pad + 2, group == groups.first ? 6 : 24, pad, 12),
                        sliver: SliverToBoxAdapter(
                          child: Semantics(
                            header: true,
                            child: Text(
                              group.label,
                              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                      ),
                    SliverPadding(
                      padding: EdgeInsets.symmetric(horizontal: pad),
                      sliver: SliverGrid.builder(
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          mainAxisExtent: height,
                          mainAxisSpacing: gap,
                          crossAxisSpacing: gap,
                        ),
                        itemCount: group.styles.length,
                        itemBuilder: (_, i) {
                          final style = group.styles[i];
                          return _StyleCard(
                            key: ValueKey(style),
                            style: style,
                            params: cfg.paramsFor(style),
                            selected: cfg.current == style,
                            onTap: () => widget.onSelect(style),
                          );
                        },
                      ),
                    ),
                  ],
                  SliverToBoxAdapter(child: SizedBox(height: bottomInset(context))),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Files have a dedicated place. An unconfigured slot opens the picker first.
class BackgroundSources extends StatelessWidget {
  const BackgroundSources({super.key, required this.config, required this.onSelect});
  final BackgroundConfig config;
  final ValueChanged<BackgroundStyle> onSelect;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final selected = config.current;
    return Semantics(
      container: true,
      label: l10n.bgSources,
      child: Material(
        color: scheme.onSurface.withValues(alpha: .04),
        borderRadius: context.shape.medium,
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            for (final style in BackgroundCollection.media)
              Expanded(
                child: Semantics(
                  selected: selected == style,
                  child: InkWell(
                    key: ValueKey(style),
                    onTap: () => onSelect(style),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 3),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            switch (style) {
                              BackgroundStyle.image =>
                                config.imagePath.isEmpty ? Icons.add_photo_alternate_outlined : Icons.photo_outlined,
                              BackgroundStyle.video =>
                                config.videoDir.isEmpty ? Icons.video_call_outlined : Icons.movie_outlined,
                              _ => Icons.album_outlined,
                            },
                            size: 22,
                            color: selected == style ? scheme.onSurface : scheme.onSurfaceVariant,
                          ),
                          const SizedBox(height: 5),
                          Text(
                            style.label,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(color: selected == style ? scheme.onSurface : scheme.onSurfaceVariant),
                          ),
                          const SizedBox(height: 6),
                          LedDot(on: selected == style, size: 5),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StyleCard extends StatelessWidget {
  const _StyleCard({super.key, required this.style, required this.params, required this.selected, required this.onTap});
  final BackgroundStyle style;
  final BgParams params;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final radius = context.shape.medium;
    final scheme = Theme.of(context).colorScheme;
    final mobile = Platform.isAndroid || Platform.isIOS;
    return Semantics(
      selected: selected,
      button: true,
      label: style.label,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: scheme.surfaceContainerLow,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // A phone only decodes flat posters. Rendering many shader programs at
            // once here previously crashed a number of Exynos devices.
            if (mobile || (!params.followTheme && params == BackgroundConfig.defaultsFor(style)))
              Image.asset(backgroundPosterAsset(style), fit: BoxFit.cover, filterQuality: FilterQuality.medium)
            else
              LiveBackground(style: style, params: params, preview: true, still: true),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x00000000), Color(0x08000000), Color(0xC4000000)],
                  stops: [0, .51, 1],
                ),
              ),
            ),
            AnimatedContainer(
              duration: context.motion.d(PrismMotion.short),
              curve: PrismMotion.curve,
              decoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(
                  color: selected ? scheme.onSurface : scheme.onSurface.withValues(alpha: .10),
                  width: selected ? 2 : 1,
                ),
              ),
            ),
            Material(
              type: MaterialType.transparency,
              child: InkWell(
                hoverColor: Colors.white.withValues(alpha: .075),
                focusColor: Colors.white.withValues(alpha: .14),
                onTap: onTap,
                child: Stack(
                  children: [
                    Positioned(
                      left: 13,
                      bottom: 11,
                      right: 12,
                      child: Text(
                        style.label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall
                            ?.copyWith(color: Colors.white, fontWeight: FontWeight.w500, height: 1.17),
                      ),
                    ),
                    if (selected)
                      const Positioned(
                        right: 10,
                        top: 10,
                        child: DecoratedBox(
                          decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                          child: Padding(
                            padding: EdgeInsets.all(4),
                            child: Icon(Icons.check_rounded, color: Colors.black, size: 16),
                          ),
                        ),
                      ),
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
