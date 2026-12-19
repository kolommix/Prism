import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p_;

import '../../../core/diagnostics/error_ui.dart';
import '../../../core/motion/smooth_scroll.dart';
import '../../../core/theme/prism_theme_extensions.dart';
import '../../../core/widgets/led_dot.dart';
import '../../../l10n/l10n.dart';
import '../../library/presentation/widgets/library_widgets.dart';
import '../../player/application/player_providers.dart';
import '../../settings/application/settings_controller.dart';
import '../../settings/presentation/color_picker.dart';
import '../../settings/presentation/settings_widgets.dart';
import '../domain/background_config.dart';
import 'background_gallery.dart';
import 'prism_background.dart';

/// The preview and the editor stay in reach while the gallery scrolls.
class BackgroundPage extends ConsumerStatefulWidget {
  const BackgroundPage({super.key});

  @override
  ConsumerState<BackgroundPage> createState() => _BackgroundPageState();
}

class _BackgroundPageState extends ConsumerState<BackgroundPage> {
  bool _editing = false;
  bool _picking = false;

  void _update(BackgroundConfig Function(BackgroundConfig) change) =>
      ref.read(settingsProvider.notifier).update((s) => s.copyWith(background: change(s.background)));

  Future<void> _pick(BackgroundStyle style) async {
    if (_picking) return;
    final video = style == BackgroundStyle.video;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final oldStyle = ref.read(settingsProvider).background.current;
    _picking = true;
    try {
      final file = await FilePicker.pickFile(
        type: video ? FileType.video : FileType.image,
        dialogTitle: video ? l10n.bgChooseVideo : l10n.bgChooseImage,
      );
      final path = file?.path;
      if (path == null || !mounted) return;
      final files = ref.read(backgroundFilesProvider);
      if (video) messenger?.showSnackBar(SnackBar(content: Text(l10n.bgPreparingVideo)));
      final copy = video ? await files.addVideo(path) : await files.addImage(path);
      if (!mounted) return;
      _update(
        (c) => c.copyWith(
          // Finishing a slow video import mustn't override a more recent selection.
          style: c.current == oldStyle ? style.name : c.style,
          imagePath: video ? c.imagePath : copy,
          videoDir: video ? copy : c.videoDir,
        ),
      );
    } on Object catch (e, st) {
      if (mounted) {
        messenger?.showSnackBar(
          errorSnackBar(
            video ? l10n.bgVideoFailed : l10n.bgMissingImage,
            error: e,
            stack: st,
            where: 'background ${style.name}',
            messenger: messenger,
          ),
        );
      }
    } finally {
      _picking = false;
    }
  }

  void _choose(BackgroundStyle style) {
    final cfg = ref.read(settingsProvider).background;
    if (style == BackgroundStyle.image && cfg.imagePath.isEmpty ||
        style == BackgroundStyle.video && cfg.videoDir.isEmpty) {
      _pick(style);
    } else {
      _update((c) => c.copyWith(style: style.name));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cfg = ref.watch(settingsProvider.select((s) => s.background));
    final scheme = Theme.of(context).colorScheme;
    final style = cfg.current;
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 940;
        final editing = !wide && _editing && cfg.isLive;
        final gallery = BackgroundGallery(config: cfg, onSelect: _choose, showMedia: !wide);
        final panel = _BackgroundPanel(config: cfg, wide: wide, onSelect: _choose, onPick: () => _pick(style));
        return PopScope(
          canPop: !editing,
          onPopInvokedWithResult: (popped, _) {
            if (!popped && editing) setState(() => _editing = false);
          },
          child: Scaffold(
            backgroundColor: scheme.surface,
            appBar: AppBar(
              backgroundColor: scheme.surface,
              scrolledUnderElevation: 0,
              leading: editing ? BackButton(onPressed: () => setState(() => _editing = false)) : null,
              title: !wide && !editing && cfg.isLive
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.background,
                          style: Theme.of(context).textTheme.titleMedium,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          style.label,
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    )
                  : Text(editing ? style.label : l10n.background, overflow: TextOverflow.ellipsis),
              actions: [
                if (cfg.isLive && !wide && !editing)
                  IconButton(
                    icon: const Icon(Icons.tune_rounded),
                    tooltip: l10n.bgCustomize,
                    onPressed: () => setState(() => _editing = true),
                  ),
                if (cfg.isLive && wide)
                  TextButton.icon(
                    onPressed: () => showBackgroundPreview(context),
                    icon: const Icon(Icons.fullscreen_rounded),
                    label: Text(l10n.bgFullScreen),
                  )
                else if (cfg.isLive)
                  IconButton(
                    icon: const Icon(Icons.fullscreen_rounded),
                    tooltip: l10n.bgFullScreen,
                    onPressed: () => showBackgroundPreview(context),
                  ),
                const SizedBox(width: 8),
              ],
            ),
            body: wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: gallery),
                      VerticalDivider(width: 1, color: scheme.onSurface.withValues(alpha: .08)),
                      SizedBox(width: (constraints.maxWidth * .32).clamp(354.0, 462.0), child: panel),
                    ],
                  )
                : IndexedStack(
                    index: editing ? 1 : 0,
                    children: [gallery, if (editing) panel else const SizedBox.shrink()],
                  ),
          ),
        );
      },
    );
  }
}

class _BackgroundPanel extends ConsumerWidget {
  const _BackgroundPanel({required this.config, required this.wide, required this.onSelect, required this.onPick});
  final BackgroundConfig config;
  final bool wide;
  final ValueChanged<BackgroundStyle> onSelect;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cfg = config;
    final style = cfg.current;
    final p = cfg.paramsFor(style);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final artwork = ref.watch(currentTrackProvider.select((t) => t?.artworkPath));
    void setCfg(BackgroundConfig Function(BackgroundConfig c) f) =>
        ref.read(settingsProvider.notifier).update((s) => s.copyWith(background: f(s.background)));
    void setP(BgParams Function(BgParams p) f) => setCfg((c) => c.withParams(style, f(c.paramsFor(style))));

    final reachLabel = switch (style) {
      BackgroundStyle.matrix || BackgroundStyle.rain => l10n.trailLength,
      BackgroundStyle.constellation => l10n.lineLength,
      BackgroundStyle.ripple => l10n.waveWidth,
      BackgroundStyle.asciiSmoke => l10n.bgTurbulence,
      BackgroundStyle.ridges => l10n.bgPerspective,
      BackgroundStyle.galaxy => l10n.bgGalacticTilt,
      BackgroundStyle.prismatic => l10n.bgDispersion,
      BackgroundStyle.blackHole => l10n.bgDiskWidth,
      BackgroundStyle.fractalDream => l10n.bgFractalWarp,
      BackgroundStyle.liquidChrome => l10n.bgReflectivity,
      BackgroundStyle.rainyWindow => l10n.bgRefraction,
      BackgroundStyle.afterglow || BackgroundStyle.silk => l10n.bgWaveHeight,
      _ => l10n.lineLength,
    };
    final densityLabel = switch (style) {
      BackgroundStyle.matrix => l10n.amountOfRain,
      BackgroundStyle.constellation || BackgroundStyle.starfield => l10n.numberOfStars,
      BackgroundStyle.ripple => l10n.dotsPerArea,
      BackgroundStyle.galaxy => l10n.numberOfStars,
      BackgroundStyle.ridges => l10n.bgNumberOfRidges,
      _ => l10n.bgDensity,
    };
    final sizeLabel = switch (style) {
      BackgroundStyle.matrix => l10n.symbolSize,
      BackgroundStyle.constellation || BackgroundStyle.starfield => l10n.starSize,
      BackgroundStyle.ripple => l10n.dotSize,
      BackgroundStyle.asciiSmoke || BackgroundStyle.asciiDonut => l10n.symbolSize,
      BackgroundStyle.galaxy => l10n.starSize,
      BackgroundStyle.lyrics => l10n.bgTextSize,
      BackgroundStyle.ridges => l10n.bgWaveHeight,
      BackgroundStyle.blackHole => l10n.bgHorizonSize,
      BackgroundStyle.fractalDream => l10n.bgFractalZoom,
      BackgroundStyle.rainyWindow => l10n.bgDropSize,
      _ => l10n.bgSize,
    };

    // Each style only shows the settings that change something for it.
    final detail = style.hasDetailSettings;
    const flowing = {BackgroundStyle.starfield, BackgroundStyle.rain, BackgroundStyle.snow};
    final usesDensity =
        detail ||
        flowing.contains(style) ||
        style == BackgroundStyle.aurora ||
        style == BackgroundStyle.galaxy ||
        style == BackgroundStyle.ridges ||
        style == BackgroundStyle.holiday ||
        style == BackgroundStyle.halloween ||
        style == BackgroundStyle.blobs ||
        style == BackgroundStyle.asciiSmoke ||
        style.isShaderScene;
    final usesSize = detail || flowing.contains(style) || style == BackgroundStyle.blobs || style.showsSpectrum;
    final usesReach =
        detail ||
        style == BackgroundStyle.rain ||
        style == BackgroundStyle.asciiSmoke ||
        style == BackgroundStyle.ridges ||
        style == BackgroundStyle.galaxy ||
        style.isShaderScene;
    final moves = style != BackgroundStyle.gradient && style != BackgroundStyle.image;
    final reacts = moves && style != BackgroundStyle.video;

    final preview = Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 14),
      child: ClipRRect(
        borderRadius: context.shape.medium,
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // A settings branch stays mounted off stage. Give the app shell
              // its animation back as soon as the user switches tabs.
              if (!TickerMode.valuesOf(context).enabled)
                const SizedBox.shrink()
              else if (!cfg.isLive && (artwork == null || artwork.isEmpty))
                ColoredBox(
                  color: scheme.surfaceContainer,
                  child: CustomPaint(painter: _VinylPainter(scheme.onSurface)),
                )
              else
                FittedBox(
                  fit: BoxFit.cover,
                  child: SizedBox(
                    width: 640,
                    height: 360,
                    child: PrismBackground(artworkPath: artwork, demoLyrics: true),
                  ),
                ),
              if (cfg.isLive)
                Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    onTap: () => showBackgroundPreview(context),
                    child: Align(
                      alignment: Alignment.topRight,
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Icon(
                          Icons.open_in_full_rounded,
                          size: 18,
                          color: Colors.white,
                          semanticLabel: l10n.bgFullScreen,
                          shadows: const [Shadow(blurRadius: 5)],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    final details = <Widget>[
      if (wide)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              const LedDot(size: 7),
              const SizedBox(width: 9),
              Expanded(
                child: Text(style.label, style: text.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ),
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Text(style.description, style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant, height: 1.4)),
      ),
      if (wide)
        Padding(
          padding: const EdgeInsets.only(bottom: 18),
          child: BackgroundSources(config: cfg, onSelect: onSelect),
        ),
      if (style.hasGlyphs)
        SettingsGroup(
          title: l10n.symbols,
          children: [
            _Chips<MatrixGlyphs>(
              values: MatrixGlyphs.values,
              label: (g) => g.label,
              selected: MatrixGlyphs.parse(p.glyphs),
              onSelected: (g) => setP((x) => x.copyWith(glyphs: g.name)),
            ),
            if (MatrixGlyphs.parse(p.glyphs) == MatrixGlyphs.custom)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: TextFormField(
                  initialValue: p.customGlyphs,
                  maxLength: 96,
                  decoration: InputDecoration(
                    labelText: l10n.yourSymbols,
                    hintText: l10n.anyLettersOrSymbolsEG,
                    isDense: true,
                  ),
                  onChanged: (v) => setP((x) => x.copyWith(customGlyphs: v)),
                ),
              ),
          ],
        ),
      if (style == BackgroundStyle.gradient)
        SettingsGroup(
          title: l10n.bgPresets,
          children: [
            _Chips<GradientPreset>(
              values: gradientPresets,
              label: (g) => g.label,
              selected: GradientPreset.parse(cfg.gradientPreset),
              onSelected: (g) => setCfg((c) => c.copyWith(gradientPreset: g.id)),
            ),
          ],
        ),
      if (style == BackgroundStyle.image || style == BackgroundStyle.video)
        SettingsGroup(
          children: [
            SettingsTile(
              icon: style == BackgroundStyle.image ? Icons.add_photo_alternate_outlined : Icons.video_library_outlined,
              title: style == BackgroundStyle.image ? l10n.bgChooseImage : l10n.bgChooseVideo,
              subtitle: style == BackgroundStyle.image && cfg.imagePath.isNotEmpty ? p_.basename(cfg.imagePath) : null,
              chevron: true,
              onTap: onPick,
            ),
          ],
        ),
      if (style == BackgroundStyle.ripple)
        SettingsGroup(
          title: l10n.shape,
          children: [
            _Chips<RippleShape>(
              values: RippleShape.values,
              label: (s) => s.label,
              selected: RippleShape.parse(p.shape),
              onSelected: (s) => setP((x) => x.copyWith(shape: s.name)),
            ),
          ],
        ),
      if (cfg.isLive) ...[
        if (style.usesPalette)
          SettingsGroup(
            title: l10n.colors,
            children: [
              SettingsSwitch(
                icon: Icons.palette_outlined,
                title: l10n.useTheThemeColors,
                value: p.followTheme,
                onChanged: (v) => setP((x) => x.copyWith(followTheme: v)),
              ),
              if (!p.followTheme) ...[
                ColorPickerTile(
                  title: l10n.mainColor,
                  color: Color(p.color),
                  onChanged: (c) => setP((x) => x.copyWith(color: c.toARGB32())),
                ),
                ColorPickerTile(
                  title: l10n.highlightColor,
                  color: Color(p.accent),
                  onChanged: (c) => setP((x) => x.copyWith(accent: c.toARGB32())),
                ),
              ],
            ],
          ),
        SettingsGroup(
          title: l10n.look,
          children: [
            _SliderRow(
              icon: Icons.brightness_6_outlined,
              title: l10n.brightness,
              value: p.brightness,
              min: 0.1,
              max: 1,
              percent: true,
              onChanged: (v) => setP((x) => x.copyWith(brightness: v)),
            ),
            if (moves)
              _SliderRow(
                icon: Icons.speed_rounded,
                title: l10n.speed,
                value: p.speed,
                min: 0.2,
                max: 3,
                onChanged: (v) => setP((x) => x.copyWith(speed: v)),
              ),
            if (usesDensity)
              _SliderRow(
                icon: Icons.grain_rounded,
                title: densityLabel,
                value: p.density,
                min: 0.3,
                max: 2,
                onChanged: (v) => setP((x) => x.copyWith(density: v)),
              ),
            if (usesSize)
              _SliderRow(
                icon: Icons.format_size_rounded,
                title: sizeLabel,
                value: p.size,
                min: 0.5,
                max: 2,
                onChanged: (v) => setP((x) => x.copyWith(size: v)),
              ),
            if (usesReach)
              _SliderRow(
                icon: Icons.linear_scale_rounded,
                title: reachLabel,
                value: p.reach,
                min: 0.2,
                max: 2,
                onChanged: (v) => setP((x) => x.copyWith(reach: v)),
              ),
          ],
        ),
        if (reacts)
          SettingsGroup(
            title: l10n.reactions,
            footer: style.showsSpectrum
                ? l10n.bgSpectrumNote
                : (_touch ? l10n.tapsAlsoSendAWaveMusic : l10n.clicksAlsoSendAWaveMusic),
            children: [
              _SliderRow(
                icon: _touch ? Icons.touch_app_outlined : Icons.mouse_outlined,
                title: _touch ? l10n.bgTouch : l10n.mouse,
                value: p.mouse,
                min: 0,
                max: 2,
                onChanged: (v) => setP((x) => x.copyWith(mouse: v)),
              ),
              _SliderRow(
                icon: Icons.graphic_eq_rounded,
                title: l10n.music,
                value: p.music,
                min: 0,
                max: 2,
                onChanged: (v) => setP((x) => x.copyWith(music: v)),
              ),
            ],
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => setCfg((c) {
              final reset = c.withParams(style, BackgroundConfig.defaultsFor(style));
              return style == BackgroundStyle.gradient
                  ? reset.copyWith(gradientPreset: gradientPresets.first.id)
                  : reset;
            }),
            icon: const Icon(Icons.restart_alt_rounded),
            label: Text(l10n.reset(style.label)),
          ),
        ),
        const SizedBox(height: 12),
        SettingsGroup(
          title: l10n.bgCommon,
          children: [
            _SliderRow(
              icon: Icons.opacity_rounded,
              title: l10n.strength,
              value: cfg.strength,
              min: 0.2,
              max: 1,
              percent: true,
              onChanged: (v) => setCfg((c) => c.copyWith(strength: v)),
            ),
            _SliderRow(
              icon: Icons.blur_on_rounded,
              title: l10n.outOfFocus,
              value: cfg.softness,
              min: 0,
              max: 1,
              percent: true,
              onChanged: (v) => setCfg((c) => c.copyWith(softness: v)),
            ),
            _SliderRow(
              icon: Icons.brightness_low_rounded,
              title: l10n.bgDim,
              value: cfg.dim,
              min: 0,
              max: 0.9,
              percent: true,
              onChanged: (v) => setCfg((c) => c.copyWith(dim: v)),
            ),
            SettingsSwitch(
              icon: Icons.open_with_rounded,
              title: l10n.bgParallax,
              subtitle: l10n.bgParallaxHint,
              value: cfg.parallax,
              onChanged: (v) => setCfg((c) => c.copyWith(parallax: v)),
            ),
            SettingsSwitch(
              icon: Icons.filter_drama_outlined,
              title: l10n.frostedPanels,
              subtitle: l10n.panelsBlurWhatIsBehindThem,
              value: cfg.frosted,
              onChanged: (v) => setCfg((c) => c.copyWith(frosted: v)),
            ),
            _SliderRow(
              icon: Icons.layers_outlined,
              title: l10n.solidPanels,
              value: cfg.panelOpacity,
              min: 0.15,
              max: 1,
              percent: true,
              onChanged: (v) => setCfg((c) => c.copyWith(panelOpacity: v)),
            ),
            SettingsSwitch(
              icon: Icons.image_outlined,
              title: l10n.keepTheCoverUnderneath,
              value: cfg.showCover,
              onChanged: (v) => setCfg((c) => c.copyWith(showCover: v)),
            ),
          ],
        ),
        SettingsGroup(
          title: l10n.bgPlayback,
          children: [
            SettingsSwitch(
              icon: Icons.battery_saver_outlined,
              title: l10n.bgBatterySaver,
              subtitle: l10n.bgBatterySaverHint,
              value: cfg.batterySaver,
              onChanged: (v) => setCfg((c) => c.copyWith(batterySaver: v)),
            ),
            SettingsSwitch(
              icon: Icons.pause_circle_outline_rounded,
              title: l10n.stopWhileTheMusicIsPaused,
              subtitle: l10n.savesPower,
              value: cfg.onlyWhilePlaying,
              onChanged: (v) => setCfg((c) => c.copyWith(onlyWhilePlaying: v)),
            ),
            SettingsTile(icon: Icons.av_timer_rounded, title: l10n.framesPerSecond, subtitle: l10n.lowerSavesPower),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: SegmentedButton<int>(
                segments: [
                  for (final value in [30, 60, 0])
                    ButtonSegment(value: value, label: Text(value == 0 ? l10n.screen : fmtNum(value))),
                ],
                selected: {cfg.frameRate},
                showSelectedIcon: false,
                onSelectionChanged: cfg.batterySaver ? null : (s) => setCfg((c) => c.copyWith(frameRate: s.first)),
              ),
            ),
          ],
        ),
      ],
    ];
    return LayoutBuilder(
      builder: (context, c) {
        final pad = wide ? 20.0 : 14.0;
        final pinned = c.maxHeight > 500 && (c.maxWidth - 2 * pad) * 9 / 16 < c.maxHeight * .42;
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: pad),
          child: Column(
            children: [
              if (pinned) preview,
              Expanded(
                child: SmoothListView(
                  key: ValueKey('bg-settings-${style.name}'),
                  padding: EdgeInsets.only(bottom: bottomInset(context)),
                  children: [if (!pinned) preview, ...details],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// A quiet record when there is no album artwork to sample.
class _VinylPainter extends CustomPainter {
  const _VinylPainter(this.ink);
  final Color ink;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.height * .41;
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = SweepGradient(
          colors: [
            for (final a in const [.03, .15, .02, .04, .16, .02, .03]) ink.withValues(alpha: a),
          ],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
    final groove = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .7
      ..color = ink.withValues(alpha: .14);
    for (var i = 9; i <= 24; i++) {
      if (i != 16 && i != 21) canvas.drawCircle(c, r * i / 24, groove);
    }
    canvas.drawCircle(
      c,
      r * .27,
      Paint()
        ..color = ink.withValues(alpha: .46)
        ..strokeWidth = r * .32
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(_VinylPainter old) => ink != old.ink;
}

/// Phones and tablets: no mouse, no Esc key; the words say touch and tap.
bool get _touch => Platform.isAndroid || Platform.isIOS;

/// Only the background, with no panels on top. Esc or a button closes it.
Future<void> showBackgroundPreview(BuildContext context) => Navigator.of(context, rootNavigator: true).push(
  PageRouteBuilder<void>(
    transitionDuration: context.motion.d(PrismMotion.medium),
    reverseTransitionDuration: context.motion.d(PrismMotion.medium),
    transitionsBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
    pageBuilder: (_, _, _) => const _FullPreview(),
  ),
);

class _FullPreview extends ConsumerWidget {
  const _FullPreview();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cfg = ref.watch(settingsProvider.select((s) => s.background));
    final artwork = ref.watch(currentTrackProvider.select((t) => t?.artworkPath));
    final scheme = Theme.of(context).colorScheme;
    void close() => Navigator.of(context).maybePop();
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): close},
      child: Focus(
        autofocus: true,
        child: Material(
          color: scheme.surface,
          child: Stack(
            fit: StackFit.expand,
            children: [
              PrismBackground(artworkPath: artwork, demoLyrics: true),
              // Below the status bar on phones and below the window buttons on Windows.
              Positioned(
                top: 12 + MediaQuery.paddingOf(context).top,
                right: 12,
                child: FilledButton.tonalIcon(
                  onPressed: close,
                  icon: const Icon(Icons.close_rounded),
                  label: Text(_touch ? l10n.close : l10n.closeEsc),
                ),
              ),
              if (cfg.current.usesPalette)
                Positioned(
                  bottom: 20,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: Text(
                      _touch ? l10n.touchAndTapTheScreen : l10n.moveTheMouseAndClick,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Chips<T> extends StatelessWidget {
  const _Chips({required this.values, required this.label, required this.selected, required this.onSelected});

  final List<T> values;
  final String Function(T) label;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(12),
    child: Align(
      alignment: Alignment.centerLeft,
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final v in values)
            ChoiceChip(label: Text(label(v)), selected: v == selected, onSelected: (_) => onSelected(v)),
        ],
      ),
    ),
  );
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.icon,
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    this.percent = false,
  });

  final IconData icon;
  final String title;
  final double value, min, max;
  final ValueChanged<double> onChanged;
  final bool percent;

  @override
  Widget build(BuildContext context) {
    final v = value.clamp(min, max);
    final shown = percent ? '${fmtNum(v * 100)} %' : (v == 0 ? l10n.xOff : '${fmtNum(v, 1)}x');
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 4),
      child: Column(
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: Theme.of(context).colorScheme.onSurfaceVariant),
              const SizedBox(width: 10),
              Expanded(child: Text(title, style: Theme.of(context).textTheme.bodyMedium)),
              const SizedBox(width: 8),
              SettingsValue(shown),
            ],
          ),
          Slider(
            value: v,
            min: min,
            max: max,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 15),
            semanticFormatterCallback: (_) => '$title $shown',
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
