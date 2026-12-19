import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/theme/prism_theme_extensions.dart';
import '../../../core/widgets/artwork.dart';
import '../../audio_fx/application/loudness_controller.dart';
import '../../library/domain/track.dart';
import '../../library/application/library_providers.dart';
import '../../online/application/online_providers.dart';
import '../../online/data/stream_cache.dart';
import '../../player/application/player_providers.dart';
import '../../player/presentation/widgets/live_position.dart';
import '../../settings/application/settings_controller.dart';
import '../../../core/motion/busy_pc.dart';
import '../data/live_fft.dart';
import '../data/spectrum_service.dart';
import '../domain/spectrum.dart';
import 'visualizer_painter.dart';
import '../../../l10n/l10n.dart';

final spectrumServiceProvider = FutureProvider<SpectrumService>((ref) async {
  final cache = await getApplicationCacheDirectory();
  return SpectrumService(ffmpeg: ref.watch(ffmpegRunnerProvider), cacheDir: Directory(p.join(cache.path, 'spectrum')));
});

final spectrumProvider = FutureProvider.autoDispose.family<Spectrum?, Track>((ref, t) async {
  // Share an in-flight decode across quick stage changes. Once finished,
  // leave older songs in the bounded disk cache instead of retaining every FFT.
  final decoding = ref.keepAlive();
  try {
    if (t.sourceId == 'local') {
      final service = await ref.watch(spectrumServiceProvider.future);
      return await service.spectrumFor(t);
    }
    final key = StreamCache.keyFor(t.sourceId, t.uri);
    final cached = ref.watch(offlineFileKeysProvider.select((keys) => keys.value?.contains(key) ?? false));
    if (!cached) return null;
    final cache = ref.watch(streamCacheProvider);
    final service = await ref.watch(spectrumServiceProvider.future);
    // Only an existing copy can be analysed. Never pass a streaming URL to FFmpeg.
    final file = await cache.fileFor(t, touch: false);
    if (file == null) return null;
    return await service.spectrumFor(t.copyWith(uri: file.path, sourceId: 'local'));
  } finally {
    decoding.close();
  }
});

/// The visualizer, synced to playback: the cover turns slowly in the middle
/// like a record and swells on the beat, the spectrum fans out around it
/// (see [VisualizerPainter]). Frames are only made while playing; the low
/// power mode (or a busy PC) moves it at most 30 times a second.
class Visualizer extends ConsumerStatefulWidget {
  const Visualizer({super.key});

  @override
  ConsumerState<Visualizer> createState() => _VisualizerState();
}

class _VisualizerState extends ConsumerState<Visualizer> with SingleTickerProviderStateMixin {
  late final LivePosition _pos = LivePosition(this)..addListener(_onPos);
  final _viz = VizAnalyser();
  final _sinceStep = Stopwatch()..start();
  LiveFft? _live;
  bool _liveFailed = false;

  // What the next step reads (set by build).
  BandSource? _source;
  double _sensitivity = 1;
  bool _lowPower = false;
  bool _still = false;

  void _onPos({bool force = false}) {
    final source = _source;
    if (source == null) return;
    if (!force && _lowPower && _sinceStep.elapsedMilliseconds < 32) return;
    _sinceStep.reset();
    _viz.update(source, _pos.value, sensitivity: _sensitivity, still: _still);
  }

  @override
  void dispose() {
    _pos.dispose();
    _viz.dispose();
    _live?.stop();
    super.dispose();
  }

  /// Starts or stops Android's live FFT to match the setting.
  void _syncLive(bool want) {
    if (!LiveFft.supported || _liveFailed) return;
    if (want && _live == null) {
      final live = LiveFft();
      _live = live;
      live.start().then((ok) {
        if (!mounted) return;
        if (!ok) _liveFailed = true;
        setState(() {});
      });
    } else if (!want && _live != null) {
      _live?.stop();
      _live = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final track = ref.watch(currentTrackProvider);
    final state = ref.watch(engineStateProvider).value;
    final speed = ref.watch(tuningProvider.select((t) => t.value?.speed ?? 1));
    final spectrum = track == null ? null : ref.watch(spectrumProvider(track));
    final scheme = Theme.of(context).colorScheme;
    final muted = TextStyle(color: scheme.onSurfaceVariant);
    final picked = ref.watch(
      settingsProvider.select((s) => (s.visualizerSensitivity, s.visualizerLowPower, s.visualizerLive)),
    );
    final style = ref.watch(settingsProvider.select((s) => VisualizerStyle.parse(s.visualizerStyle)));
    final refresh = picked.$1 != _sensitivity || _still != !context.motion.decorative;
    _sensitivity = picked.$1;
    // A busy PC gets the light mode too (see BusyMeter).
    _lowPower = picked.$2 || ref.watch(busyPcProvider);
    _still = !context.motion.decorative;
    _syncLive(picked.$3);

    final live = _live;
    final BandSource? source = live != null && live.running ? live : spectrum?.value;
    final first = source != null && !identical(source, _source);
    _source = source;
    if (state != null || first || refresh) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return; // may be gone by then (stage switch)
        if (state != null) _pos.sync(state, speed: speed);
        // Draw something right away, also when paused.
        if (first || refresh) _onPos(force: true);
      });
    }

    if (source != null && track != null) {
      return LayoutBuilder(
        builder: (context, box) {
          final scene = ClipRect(child: _scene(track, scheme.primary, style));
          // During a resize the controls can be larger than the entire stage.
          if (box.maxWidth < 180 || box.maxHeight < 120) return SizedBox.expand(child: scene);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [Expanded(child: scene), const VisualizerPicker()],
          );
        },
      );
    }
    if (track != null && track.sourceId != 'local' && !(spectrum?.isLoading ?? false)) {
      return Center(
        child: Text(l10n.theVisualizerWorksWithSongsFrom, style: muted, textAlign: TextAlign.center),
      );
    }
    return spectrum?.when(
          loading: () => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [const CircularProgressIndicator(), const SizedBox(height: 12), Text(l10n.analysingTheSong)],
            ),
          ),
          error: (e, _) => Center(
            child: Text(l10n.couldNotAnalyseThisSong, style: muted, textAlign: TextAlign.center),
          ),
          data: (_) => Center(
            child: Text(l10n.theVisualizerNeedsFfmpegWhichIs, style: muted, textAlign: TextAlign.center),
          ),
        ) ??
        const SizedBox.shrink();
  }

  Widget _scene(Track track, Color ink, VisualizerStyle style) {
    return LayoutBuilder(
      builder: (context, c) {
        final side = math.min(c.maxWidth, c.maxHeight);
        final d = side * VisualizerPainter.coverShare * 2;
        return Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: VisualizerPainter(
                    viz: _viz,
                    ink: ink,
                    led: context.look.led,
                    lowPower: _lowPower,
                    style: style,
                  ),
                ),
              ),
            ),
            // The cover turns like a record; only the layer moves, the
            // picture is not drawn again.
            if (style == VisualizerStyle.vinyl)
              AnimatedBuilder(
                animation: _viz,
                builder: (context, child) => Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.rotationZ(_viz.spin)
                    ..scaleByDouble(1 + 0.04 * _viz.pulse, 1 + 0.04 * _viz.pulse, 1, 1),
                  child: child,
                ),
                child: RepaintBoundary(
                  child: SizedBox.square(
                    dimension: d,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Artwork(
                          path: track.artworkPath,
                          size: d,
                          borderRadius: BorderRadius.circular(d / 2),
                          seed: track.album,
                        ),
                        // The record's hole.
                        Container(
                          width: d * 0.09,
                          height: d * 0.09,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Theme.of(context).colorScheme.surface,
                            border: Border.all(color: ink.withValues(alpha: 0.35), width: 1),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// The chooser is shared by the player and Settings. On small stages the
/// icons keep a full hit target and the names stay available to screen readers.
class VisualizerPicker extends ConsumerWidget {
  const VisualizerPicker({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(settingsProvider.select((s) => VisualizerStyle.parse(s.visualizerStyle)));
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      container: true,
      label: l10n.vizMode,
      child: LayoutBuilder(
        builder: (context, c) {
          final available = c.maxWidth * 13 / MediaQuery.textScalerOf(context).scale(13);
          final names = available >= 252;
          final roomy = available >= 320;
          return Center(
            heightFactor: 1,
            child: Material(
              color: scheme.onSurface.withValues(alpha: .055),
              borderRadius: context.shape.medium,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final (style, label, icon) in [
                      (VisualizerStyle.vinyl, l10n.vizVinyl, Icons.album_outlined),
                      (VisualizerStyle.spectrum, l10n.vizSpectrum, Icons.equalizer_rounded),
                      (VisualizerStyle.wave, l10n.vizWave, Icons.waves_rounded),
                    ])
                      Flexible(
                        child: Tooltip(
                          message: label,
                          excludeFromSemantics: true,
                          child: Semantics(
                            selected: current == style,
                            child: TextButton(
                              key: ValueKey('viz-${style.name}'),
                              style: TextButton.styleFrom(
                                backgroundColor: current == style ? scheme.surfaceContainerHighest : null,
                                foregroundColor: current == style ? scheme.onSurface : scheme.onSurfaceVariant,
                                shape: RoundedRectangleBorder(borderRadius: context.shape.small),
                                padding: EdgeInsets.symmetric(horizontal: names ? (roomy ? 12 : 5) : 14),
                                minimumSize: const Size(52, 40),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: () => ref
                                  .read(settingsProvider.notifier)
                                  .update((s) => s.copyWith(visualizerStyle: style.name)),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(icon, size: 19, semanticLabel: names ? null : label),
                                  if (names) ...[
                                    SizedBox(width: roomy ? 7 : 4),
                                    Flexible(
                                      child: Text(
                                        label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 13),
                                      ),
                                    ),
                                  ],
                                ],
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
        },
      ),
    );
  }
}

/// Makes the big cover breathe with the music: it swells a little on bass
/// hits and a soft halo behind it glows with the overall level.
///
/// Uses the same pre-computed spectrum as the visualizer. Frames are only
/// produced while playing (the position ticker stops on pause); songs
/// without a spectrum (streamed, still analysing) show the plain child.
class BeatPulse extends ConsumerStatefulWidget {
  const BeatPulse({super.key, required this.child, required this.radius});

  final Widget child;
  final BorderRadius radius;

  @override
  ConsumerState<BeatPulse> createState() => _BeatPulseState();
}

class _BeatPulseState extends ConsumerState<BeatPulse> with SingleTickerProviderStateMixin {
  late final LivePosition _pos = LivePosition(this)..addListener(_update);
  final _bass = ValueNotifier<double>(0);
  final _level = ValueNotifier<double>(0);
  final _raw = Float32List(256);
  final _clock = Stopwatch()..start();
  Spectrum? _spectrum;

  void _update() {
    final s = _spectrum;
    if (s == null || s.bands == 0) return;
    s.sample(_pos.value, _raw);
    final lows = math.max(1, s.bands ~/ 8);
    var bass = 0.0, all = 0.0;
    for (var i = 0; i < s.bands; i++) {
      if (i < lows) bass += _raw[i];
      all += _raw[i];
    }
    bass /= lows;
    all /= s.bands;
    // Only the part above a floor counts, so quiet passages stay calm; fast
    // attack, slow release like a VU meter.
    final b = ((bass - 0.45) / 0.55).clamp(0.0, 1.0);
    final l = ((all - 0.25) / 0.6).clamp(0.0, 1.0);
    // Settles by time, not by frame: the same at 60 or 120 fps.
    final frames = math.min(0.1, _clock.elapsedMicroseconds / 1e6) * 60;
    _clock
      ..reset()
      ..start();
    final keepBass = math.pow(0.85, frames).toDouble(), keepLevel = math.pow(0.92, frames).toDouble();
    _bass.value = b > _bass.value ? b : _bass.value * keepBass + b * (1 - keepBass);
    _level.value = l > _level.value ? l : _level.value * keepLevel + l * (1 - keepLevel);
  }

  @override
  void dispose() {
    _pos.dispose();
    _bass.dispose();
    _level.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final track = ref.watch(currentTrackProvider);
    final decorative = context.motion.decorative;
    final spectrum = track == null || !decorative ? null : ref.watch(spectrumProvider(track)).value;
    if (!identical(spectrum, _spectrum)) {
      _spectrum = spectrum;
      if (spectrum == null) {
        _bass.value = 0;
        _level.value = 0;
      }
    }
    final state = ref.watch(engineStateProvider).value;
    final speed = ref.watch(tuningProvider.select((t) => t.value?.speed ?? 1));
    // Settle back when paused (the ticker stops, so decay here once).
    if (state != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _pos.sync(state, speed: speed);
        if (!state.playing) {
          _bass.value = 0;
          _level.value = 0;
        }
      });
    }
    final glow = Theme.of(context).colorScheme.onSurface;
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _HaloPainter(level: _level, color: glow, radius: widget.radius),
              ),
            ),
          ),
        ),
        ValueListenableBuilder<double>(
          valueListenable: _bass,
          builder: (context, b, child) => Transform.scale(scale: 1 + 0.035 * b, child: child),
          child: RepaintBoundary(child: widget.child),
        ),
      ],
    );
  }
}

class _HaloPainter extends CustomPainter {
  _HaloPainter({required this.level, required this.color, required this.radius}) : super(repaint: level);

  final ValueNotifier<double> level;
  final Color color;
  final BorderRadius radius;

  @override
  void paint(Canvas canvas, Size size) {
    final v = level.value;
    if (v <= 0.01) return;
    final rect = Offset.zero & size;
    final spread = size.shortestSide * (0.06 + 0.12 * v);
    // Rounded light behind the cover; the blur makes it a soft halo.
    canvas.drawRRect(
      radius.toRRect(rect.inflate(spread * 0.4)),
      Paint()
        ..color = color.withValues(alpha: 0.04 + 0.12 * v)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, spread),
    );
  }

  @override
  bool shouldRepaint(_HaloPainter old) => old.color != color || old.radius != radius;
}
