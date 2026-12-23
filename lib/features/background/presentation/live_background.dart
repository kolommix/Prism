import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/prism_theme_extensions.dart';
import '../../desktop/application/desktop_extras.dart';
import '../../desktop/data/cover_lookup.dart';
import '../../lyrics/application/lyrics_providers.dart';
import '../../lyrics/domain/lrc.dart';
import '../../../l10n/l10n.dart';
import '../../player/application/player_providers.dart';
import '../../settings/application/settings_controller.dart';
import '../../../core/motion/busy_pc.dart';
import '../../visualizer/domain/spectrum.dart';
import '../../visualizer/presentation/visualizer.dart';
import '../application/background_crash_guard.dart';
import '../application/background_input.dart';
import '../domain/background_config.dart';
import 'background_effects.dart';

/// Keep the fractional remainder between display refreshes. Starting a fresh
/// interval at every paint turns a 60 fps limit into 48 on a 144 Hz display.
class BackgroundFrameClock {
  int _lastUs = 0, _cap = 0, _due = 0;

  void reset() {
    _lastUs = _cap = _due = 0;
  }

  double? advance(Duration elapsed, int cap) {
    final now = elapsed.inMicroseconds;
    final delta = now - _lastUs;
    if (delta <= 0) return null;
    if (cap > 0) {
      // One frame costs a million units of (microseconds * fps). Permit
      // small scheduling jitter and discard accumulated debt after a stall.
      const interval = Duration.microsecondsPerSecond;
      if (cap != _cap) {
        _cap = cap;
        _due = _lastUs * cap + interval;
      }
      final phase = now * cap;
      if (phase + 2000 * cap < _due) return null;
      _due = (phase - _due >= interval ~/ 2 ? phase : _due) + interval;
    } else {
      _cap = 0;
    }
    _lastUs = now;
    return math.min(.1, delta / 1e6);
  }
}

/// Runs one [BackgroundEffect].
///
/// Moves once per screen refresh, every step by the real time passed: that is
/// what makes it flow (a timer beats against the screen and judders). It can be
/// capped in Settings. Only the top full-window instance runs (the shell's stops
/// while a full player covers it), and it also stops when the window is hidden,
/// in mini mode, when motion is reduced and (optional) while the music is paused.
class LiveBackground extends StatelessWidget {
  const LiveBackground({
    super.key,
    required this.style,
    required this.params,
    this.preview = false,
    this.demoLyrics = false,
    this.fps,
    this.still = false,
  });

  /// One frame only for tiles in the gallery.
  final bool still;
  final bool demoLyrics;

  final BackgroundStyle style;
  final BgParams params;

  /// A small sample in the settings: no music, only local clicks.
  final bool preview;
  final int? fps;

  @override
  Widget build(BuildContext context) {
    final useSnapshot = preview && still && !BackgroundCollection.media.contains(style);
    if (useSnapshot) return _StillPreview(style: style, params: params);
    return _LiveBackground(
      style: style,
      params: params,
      preview: preview,
      fps: fps,
      still: still,
      demoLyrics: demoLyrics,
    );
  }
}

(Color, Color) _effectColors(BuildContext context, BgParams params) {
  if (!params.followTheme) return (Color(params.color), Color(params.accent));
  final scheme = Theme.of(context).colorScheme;
  if (context.look.monochrome) return (scheme.onSurface, scheme.onSurface);
  return (scheme.primary, scheme.tertiary);
}

/// Small pre-rendered frames are also available on phones where drawing the
/// whole grid in shaders can crash the renderer. The original effect (with
/// user settings) still drives the active preview.
String backgroundPosterAsset(BackgroundStyle style) {
  final lang = style.showsLyrics ? '_${l10n.localeName}' : '';
  return 'assets/backgrounds/${style.name}$lang.webp';
}

Lyrics? _demoLyrics;
SongText demoBackgroundSong(String? font) {
  final lines = [l10n.bgLyricsDemo1, l10n.bgLyricsDemo2, l10n.bgLyricsDemo3, l10n.bgLyricsDemo4];
  final have = _demoLyrics;
  final lyrics = have != null && have.lines.map((l) => l.text).join() == lines.join()
      ? have
      : _demoLyrics = Lyrics(
          lines: [for (var i = 0; i < lines.length; i++) LyricLine(Duration(milliseconds: 2500 + i * 3500), lines[i])],
          source: 'demo',
        );
  return SongText(
    title: 'Prism',
    artist: l10n.bgLyrics,
    lyrics: lyrics,
    duration: const Duration(seconds: 17),
    fontFamily: font,
  );
}

/// Single source for the live gallery thumbnails and their bundled stills.
/// Render at a fixed logical size so character effects have enough cells,
/// and dragging the window corner doesn't invalidate all the thumbnails.
Future<ui.Image> renderBackgroundPoster(
  BackgroundStyle style,
  BgParams params,
  Color color,
  Color accent, {
  String gradient = 'dusk',
  SongText? song,
}) async {
  const size = Size(640, 360);
  final effect = BackgroundEffect.create(
    style,
    params.sanitized(),
    color,
    accent,
    config: BackgroundConfig(gradientPreset: gradient),
  );
  try {
    effect.resize(size);
    await effect.prepare();
    if (style.showsLyrics) {
      effect.song = song ?? demoBackgroundSong(null);
      effect.songPosition = const Duration(milliseconds: 5400);
      effect.step(.05);
      effect.step(1.0);
    } else if (!effect.isStatic) {
      final time = switch (style) {
        BackgroundStyle.starfield => 12.62,
        BackgroundStyle.asciiDonut => 1.65,
        BackgroundStyle.matrix => 0.26,
        BackgroundStyle.ripple => .65,
        BackgroundStyle.silk => 3.8,
        _ => 1.2,
      };
      if (style == BackgroundStyle.ripple) effect.burst(const Offset(355, 167), 1.2);
      effect.step(time / effect.params.speed);
    }
    return await renderSprites(640, 360, effect.paint);
  } finally {
    effect.dispose();
  }
}

class _StillPreview extends ConsumerWidget {
  const _StillPreview({required this.style, required this.params});

  final BackgroundStyle style;
  final BgParams params;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (color, accent) = _effectColors(context, params);
    final gradient = style == BackgroundStyle.gradient
        ? ref.watch(settingsProvider.select((s) => s.background.gradientPreset))
        : 'dusk';
    final song = style.showsLyrics ? demoBackgroundSong(Theme.of(context).textTheme.titleLarge?.fontFamily) : null;
    return _Snapshot(request: (style, params, color, accent, gradient, song));
  }
}

typedef _SnapshotRequest = (BackgroundStyle, BgParams, Color, Color, String, SongText?);

class _Snapshot extends StatefulWidget {
  const _Snapshot({required this.request});
  final _SnapshotRequest request;

  @override
  State<_Snapshot> createState() => _SnapshotState();
}

class _SnapshotState extends State<_Snapshot> {
  ui.Image? _image;
  static Future<void> _queue = Future.value();
  Timer? _settle;
  int _revision = 0;

  void _schedule() {
    final current = ++_revision;
    _queue = _queue.then((_) async {
      if (mounted && current == _revision) await _render(current);
    });
  }

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(_Snapshot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.request == widget.request) return;
    // The inspector responds immediately. Rebuild a still only once the
    // slider settles so a drag doesn't keep allocating new GPU surfaces.
    _settle?.cancel();
    _revision++;
    _settle = Timer(PrismMotion.short, _schedule);
  }

  Future<void> _render(int current) async {
    final (style, params, color, accent, gradient, song) = widget.request;
    try {
      final image = await renderBackgroundPoster(style, params, color, accent, gradient: gradient, song: song);
      if (!mounted || current != _revision) {
        image.dispose();
        return;
      }
      final previous = _image;
      setState(() => _image = image);
      previous?.dispose();
    } on Object catch (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack, library: 'Prism background preview'),
      );
    }
  }

  @override
  Widget build(BuildContext context) => RawImage(image: _image, fit: BoxFit.cover, filterQuality: FilterQuality.medium);

  @override
  void dispose() {
    _settle?.cancel();
    _image?.dispose();
    super.dispose();
  }
}

class _LiveBackground extends ConsumerStatefulWidget {
  const _LiveBackground({
    required this.style,
    required this.params,
    required this.preview,
    required this.demoLyrics,
    required this.fps,
    required this.still,
  });
  final BackgroundStyle style;
  final BgParams params;
  final bool preview, still, demoLyrics;
  final int? fps;

  @override
  ConsumerState<_LiveBackground> createState() => _LiveBackgroundState();
}

class _LiveBackgroundState extends ConsumerState<_LiveBackground> with SingleTickerProviderStateMixin {
  static final _windowStack = <_LiveBackgroundState>[];

  BackgroundEffect? _effect;
  // Keep the covered window's last frame while a user auditions backgrounds.
  // Only the visible preview should build textures for each selection.
  Widget? _surface;
  bool _deferred = false;
  final _repaint = ValueNotifier<int>(0);
  late final Ticker _ticker = createTicker(_onTick);
  final _clock = BackgroundFrameClock();
  StreamSubscription<BackgroundBurst>? _bursts;
  AppLifecycleListener? _life;
  bool _windowVisible = true;

  final _raw = Float32List(256);
  Duration _basePos = Duration.zero;
  DateTime _baseAt = DateTime.now();
  bool _playing = false;
  double _speed = 1;
  double _bass = 0;
  Spectrum? _spectrum;

  bool get _isTop => widget.preview || (_windowStack.isNotEmpty && identical(_windowStack.last, this));

  @override
  void initState() {
    super.initState();
    if (!widget.preview) {
      final below = _windowStack.lastOrNull;
      _windowStack.add(this);
      below?._syncTimer();
    }
    _source = _sourceKey(_config);
    _windowVisible = _isVisible(WidgetsBinding.instance.lifecycleState);
    _life = AppLifecycleListener(
      onStateChange: (s) {
        final visible = _isVisible(s);
        if (visible != _windowVisible) {
          _windowVisible = visible;
          _syncTimer();
        }
      },
    );
    _bursts = ref.read(backgroundInputProvider).bursts.listen(_onBurst);
    _create();
  }

  bool _isVisible(AppLifecycleState? state) =>
      state != AppLifecycleState.hidden && state != AppLifecycleState.paused && state != AppLifecycleState.detached;

  void _onBurst(BackgroundBurst b) {
    final effect = _effect;
    final box = context.findRenderObject();
    if (effect == null || box is! RenderBox || !box.hasSize || !_isTop) return;
    if (widget.style.isShaderScene && (!_shouldRun || widget.params.mouse <= 0)) return;
    final local = box.globalToLocal(b.at);
    if (!(Offset.zero & box.size).contains(local)) return;
    effect.burst(local, widget.style.isShaderScene ? b.strength : b.strength * math.max(0.3, widget.params.mouse));
    _ensureFrame();
  }

  BackgroundConfig get _config => ref.read(settingsProvider).background;

  /// What makes a new effect necessary besides the style.
  (String?, bool) _sourceKey(BackgroundConfig c) => (
    switch (widget.style) {
      BackgroundStyle.gradient => c.gradientPreset,
      BackgroundStyle.image => c.imagePath,
      BackgroundStyle.video => c.videoDir,
      _ => null,
    },
    c.batterySaver,
  );
  late (String?, bool) _source;

  void _create() {
    final old = _effect;
    final effect = BackgroundEffect.create(
      widget.style,
      widget.params.sanitized(),
      Colors.white,
      Colors.white,
      config: _config,
    );
    effect.song = _song;
    effect.onSpritesReady = () {
      if (mounted && identical(_effect, effect) && !_ticker.isActive) _repaint.value++;
    };
    _effect = effect;
    old?.dispose();
    if (!widget.preview) BackgroundCrashGuard.drawing(widget.style.name);
    unawaited(
      effect.prepare().then((_) {
        if (mounted && identical(_effect, effect)) {
          // A moment in, so a still frame isn't an empty one.
          if (widget.still && !effect.isStatic) effect.step(1.2);
          _repaint.value++;
        }
      }),
    );
  }

  @override
  void didUpdateWidget(_LiveBackground old) {
    super.didUpdateWidget(old);
    final source = _sourceKey(_config);
    if (_deferred) return;
    if (!_isTop &&
        _surface != null &&
        (old.style != widget.style || old.params != widget.params || source != _source)) {
      _deferred = true;
      return;
    }
    if (old.style != widget.style || source != _source) {
      _source = source;
      _create();
      return;
    }
    if (old.params != widget.params) {
      final effect = _effect;
      if (effect == null) return;
      final glyphsChanged =
          old.params.glyphs != widget.params.glyphs || old.params.customGlyphs != widget.params.customGlyphs;
      effect.params = widget.params.sanitized();
      if (old.params.density != widget.params.density || old.params.size != widget.params.size) {
        if (effect.size != Size.zero) effect.resize(effect.size);
      }
      if (glyphsChanged) {
        unawaited(
          effect.prepare().then((_) {
            if (mounted && identical(_effect, effect)) _repaint.value++;
          }),
        );
      }
      _repaint.value++;
    }
  }

  /// One step while stopped (paused music, reduced motion) after a click.
  void _ensureFrame() {
    if (!_ticker.isActive) SchedulerBinding.instance.scheduleFrameCallback((_) => _step(1 / 60));
  }

  bool get _shouldRun {
    if (!mounted || !_isTop || _deferred || !_windowVisible || widget.still) return false;
    final cfg = ref.read(settingsProvider).background;
    if (!context.motion.decorative) return false;
    if (ref.read(miniModeProvider)) return false;
    if (!widget.preview && cfg.onlyWhilePlaying && !_playing) return false;
    // A still picture only needs frames to follow the mouse.
    if ((_effect?.isStatic ?? false) && (widget.preview || !cfg.parallax)) return false;
    return true;
  }

  void _syncTimer() {
    final run = _shouldRun;
    if (run && !_ticker.isActive) {
      _clock.reset();
      unawaited(_ticker.start());
    } else if (!run && _ticker.isActive) {
      _ticker.stop();
    }
  }

  void _onTick(Duration now) {
    var cap = widget.fps ?? ref.read(settingsProvider).background.effectiveFrameRate;
    // A busy PC: 30 frames a second at most (see BusyMeter).
    if (!widget.preview && ref.read(busyPcProvider) && (cap <= 0 || cap > 30)) cap = 30;
    final dt = _clock.advance(now, cap);
    if (dt != null) _step(dt);
  }

  void _step(double dt) {
    final effect = _effect;
    if (effect == null || !mounted) return;
    final box = context.findRenderObject();
    if (box is RenderBox && box.hasSize) {
      final global = ref.read(backgroundInputProvider).pointer;
      final local = global == null ? null : box.globalToLocal(global);
      effect.pointer = local != null && (Offset.zero & box.size).contains(local) ? local : null;
    }
    _updateParallax(dt);
    _updateBass(effect, dt);
    _updateSongPosition(effect, dt);
    effect.step(dt);
    _repaint.value++;
  }

  /// Follows the mouse softly, by real time. Touch screens have no pointer to
  /// follow, so nothing moves there.
  void _updateParallax(double dt) {
    final cfg = ref.read(settingsProvider).background;
    final box = context.findRenderObject();
    var want = Offset.zero;
    final local = _effect?.pointer;
    if (cfg.parallax && !widget.preview && local != null && box is RenderBox && box.hasSize && !box.size.isEmpty) {
      final c = box.size.center(Offset.zero);
      final d = local - c;
      want = Offset(d.dx / c.dx, d.dy / c.dy) * -_parallaxReach;
    }
    _parallax.value = Offset.lerp(_parallax.value, want, 1 - math.exp(-dt * 5))!;
  }

  static const _parallaxReach = 14.0;
  final _parallax = ValueNotifier<Offset>(Offset.zero);

  /// The spectrum the effect sees, smoothed (rises fast, falls slower).
  final _levels = Float32List(BackgroundEffect.levelBands);

  void _updateBass(BackgroundEffect effect, double dt) {
    final s = _spectrum;
    final strength = effect.params.music;
    final live = s != null && !widget.preview && strength > 0 && _playing && s.bands > 0 && s.frames > 0;
    if (widget.preview && !widget.still && strength > 0) {
      _demoMusic(effect, dt);
      return;
    }
    if (!live) {
      _bass *= math.pow(0.9, dt * 30);
      final fall = math.pow(0.88, dt * 30).toDouble();
      for (var i = 0; i < _levels.length; i++) {
        _levels[i] *= fall;
        effect.levels[i] = _levels[i] * strength;
      }
    } else {
      final elapsed = DateTime.now().difference(_baseAt);
      s.sample(_basePos + elapsed * _speed, _raw);
      final lows = math.max(1, s.bands ~/ 8);
      var sum = 0.0;
      for (var i = 0; i < lows; i++) {
        sum += _raw[i];
      }
      final b = ((sum / lows - 0.45) / 0.55).clamp(0.0, 1.0);
      // Rises quickly but not in one frame: the whole picture doesn't jump.
      final toward = b > _bass ? 1 - math.pow(0.55, dt * 30) : 1 - math.pow(0.86, dt * 30);
      _bass += (b - _bass) * toward;
      _spread(s.bands, dt);
      for (var i = 0; i < _levels.length; i++) {
        effect.levels[i] = _levels[i] * strength;
      }
    }
    effect.bass = _bass * strength;
  }

  /// [_raw] (the analysis bands) into [_levels], quiet parts cut so the
  /// shapes move instead of sitting half-lit.
  void _spread(int bands, double dt) {
    final n = _levels.length;
    final up = 1 - math.pow(0.45, dt * 30).toDouble(), down = 1 - math.pow(0.84, dt * 30).toDouble();
    for (var i = 0; i < n; i++) {
      final from = i * bands ~/ n, to = math.max(from + 1, (i + 1) * bands ~/ n);
      var sum = 0.0;
      for (var b = from; b < to; b++) {
        sum += _raw[b];
      }
      final v = ((sum / (to - from) - 0.38) / 0.55).clamp(0.0, 1.0);
      _levels[i] += (v - _levels[i]) * (v > _levels[i] ? up : down);
    }
  }

  /// The selected sample in the picker: made-up music (a beat and a moving
  /// melody), so the styles that react to songs show how.
  double _demoTime = 0;
  void _demoMusic(BackgroundEffect effect, double dt) {
    _demoTime += dt;
    final t = _demoTime;
    final beat = math.pow(math.max(0.0, math.cos(t * math.pi * 2)), 6).toDouble();
    final strength = effect.params.music;
    effect.bass = beat * 0.8 * strength;
    final melody = 0.5 + 0.35 * math.sin(t * 0.9);
    for (var i = 0; i < _levels.length; i++) {
      final f = i / (_levels.length - 1);
      final v =
          beat * math.max(0.0, 1 - f * 3) * 0.9 +
          0.55 * math.exp(-math.pow((f - melody) / 0.12, 2)) * (0.6 + 0.4 * math.sin(t * 5 + i)) +
          0.15 * (0.5 + 0.5 * math.sin(t * 3.1 + i * 1.7)) * (1 - f * 0.5);
      effect.levels[i] = v * strength;
    }
  }

  @override
  void dispose() {
    final wasTop = _isTop;
    _windowStack.remove(this);
    _ticker.dispose();
    _bursts?.cancel();
    _life?.dispose();
    _effect?.dispose();
    _repaint.dispose();
    _parallax.dispose();
    // The one underneath takes over.
    if (wasTop && _windowStack.isNotEmpty) {
      final below = _windowStack.last;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!below.mounted || !below._isTop) return;
        if (below._deferred) {
          below.setState(() {});
        } else {
          below._syncTimer();
        }
      });
    }
    super.dispose();
  }

  // ----------------------------------------------------- song for the words

  SongText? _song;
  Duration _lyricsOffset = Duration.zero;
  bool _demo = false;
  double _demoClock = 5.4;
  static const _demoLength = 17.0;

  /// The playing song and its lyrics. The picker sample with nothing playing
  /// gets a made-up one; the app background then only shows Prism's name.
  void _watchSong(BuildContext context) {
    final font = Theme.of(context).textTheme.titleLarge?.fontFamily;
    final track = ref.watch(currentTrackProvider);
    SongText song;
    if (track == null) {
      _demo = widget.preview || widget.demoLyrics;
      song = _demo ? demoBackgroundSong(font) : SongText(title: 'Prism', fontFamily: font);
    } else {
      _demo = false;
      final lyrics = ref.watch(currentLyricsProvider).value;
      _lyricsOffset = ref.watch(effectiveLyricsOffsetProvider);
      song = SongText(
        title: cleanSongTitle(track.title),
        artist: track.displayArtist,
        lyrics: lyrics == null || lyrics.isEmpty ? null : lyrics,
        duration: track.duration,
        fontFamily: font,
      );
    }
    if (song != _song) {
      _song = song;
      _effect?.song = song;
      if (_effect != null) _updateSongPosition(_effect!, 0);
      _repaint.value++;
    }
  }

  void _updateSongPosition(BackgroundEffect effect, double dt) {
    if (!widget.style.showsLyrics) return;
    if (_demo) {
      _demoClock = (_demoClock + dt) % _demoLength;
      effect.songPosition = Duration(microseconds: (_demoClock * 1e6).round());
      return;
    }
    final at = _playing ? _basePos + DateTime.now().difference(_baseAt) * _speed : _basePos;
    effect.songPosition = at + _lyricsOffset;
  }

  @override
  Widget build(BuildContext context) {
    if (_deferred && !_isTop) return _surface!;
    final p = widget.params;
    final (color, accent) = _effectColors(context, p);
    final source = ref.watch(settingsProvider.select((s) => _sourceKey(s.background)));
    if (_deferred || source != _source) {
      _deferred = false;
      _source = source;
      _create();
    }
    final effect = _effect;
    if (effect != null) {
      effect.color = color;
      effect.accent = accent;
    }

    if (!widget.preview || widget.style.showsLyrics) {
      final st = ref.watch(engineStateProvider).value;
      if (st != null) {
        _basePos = st.position;
        _baseAt = DateTime.now();
        _playing = st.playing;
      }
      _speed = ref.watch(tuningProvider.select((t) => t.value?.speed ?? 1));
    }
    if (widget.style.showsLyrics) _watchSong(context);
    if (!widget.preview) {
      final track = ref.watch(currentTrackProvider);
      final wantsSpectrum = p.music > 0 && track != null && track.sourceId == 'local' && context.motion.decorative;
      _spectrum = wantsSpectrum ? ref.watch(spectrumProvider(track)).value : null;
      ref.watch(miniModeProvider);
      ref.watch(settingsProvider.select((s) => s.background.onlyWhilePlaying));
    }
    final bg = ref.watch(
      settingsProvider.select(
        (s) => (s.background.softness, s.background.dim, s.background.batterySaver, s.background.parallax),
      ),
    );
    final soft = widget.preview || bg.$3 ? 0.0 : bg.$1;
    final dim = widget.preview ? 0.0 : bg.$2;
    // Pictures take far more blur than small moving dots before it shows.
    final blurReach = switch (widget.style) {
      BackgroundStyle.image || BackgroundStyle.video || BackgroundStyle.gradient => 26.0,
      // Words must stay readable.
      BackgroundStyle.lyrics ||
      BackgroundStyle.matrix ||
      BackgroundStyle.asciiSmoke ||
      BackgroundStyle.asciiDonut ||
      BackgroundStyle.ridges => 1.0,
      _ => 3.5,
    };
    final strength = widget.preview ? 1.0 : ref.watch(settingsProvider.select((s) => s.background.strength));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncTimer();
    });

    return _surface = RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        willChange: true,
        painter: _EffectPainter(
          effect,
          _repaint,
          blur: soft.clamp(0.0, 1.0) * soft.clamp(0.0, 1.0) * blurReach,
          strength: strength.clamp(0.1, 1.0),
          dim: dim.clamp(0.0, 0.9),
          parallax: bg.$4 && !widget.preview && !widget.style.isShaderScene ? _parallax : null,
        ),
      ),
    );
  }
}

class _EffectPainter extends CustomPainter {
  _EffectPainter(
    this.effect,
    Listenable repaint, {
    required this.blur,
    required this.strength,
    this.dim = 0,
    this.parallax,
  }) : colors = (effect?.color, effect?.accent),
       super(repaint: repaint);

  final (Color?, Color?) colors;

  final double dim;
  final ValueNotifier<Offset>? parallax;

  final BackgroundEffect? effect;

  /// Out of focus and dimmed, the way things far behind look.
  final double blur;
  final double strength;

  @override
  void paint(Canvas canvas, Size size) {
    final e = effect;
    if (e == null || size.isEmpty) return;
    if (e.size != size) e.resize(size);
    final rect = Offset.zero & size;
    canvas.save();
    canvas.clipRect(rect);
    final layer = blur > 0.05 || strength < 1;
    if (layer) {
      canvas.saveLayer(
        rect,
        Paint()
          ..color = Color.fromRGBO(0, 0, 0, strength)
          ..imageFilter = blur > 0.05
              ? ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur, tileMode: TileMode.clamp)
              : null,
      );
    }
    final shift = parallax?.value;
    if (shift != null) {
      // A little larger than the window, so the edges never show when it moves.
      final c = size.center(Offset.zero);
      canvas.save();
      canvas.translate(c.dx + shift.dx, c.dy + shift.dy);
      canvas.scale(1 + 2 * _LiveBackgroundState._parallaxReach / size.shortestSide);
      canvas.translate(-c.dx, -c.dy);
    }
    e.paint(canvas);
    if (shift != null) canvas.restore();
    if (layer) canvas.restore();
    if (dim > 0) canvas.drawRect(rect, Paint()..color = Color.fromRGBO(0, 0, 0, dim));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_EffectPainter old) =>
      !identical(old.effect, effect) ||
      old.colors != colors ||
      old.blur != blur ||
      old.strength != strength ||
      old.dim != dim ||
      old.parallax != parallax;
}
