import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;

import '../domain/background_config.dart';
import 'background_effects.dart';

/// Mesh gradient, aurora and liquid blobs: one fragment shader, one draw
/// call, nothing per frame on the CPU beyond the uniforms.
class ShaderFieldEffect extends BackgroundEffect {
  ShaderFieldEffect(this.mode, super.params, super.color, super.accent);

  /// 0 mesh, 1 aurora, 2 blobs (see shaders/bg_field.frag).
  final int mode;

  static Future<ui.FragmentProgram?>? _program;
  ui.FragmentShader? _shader;
  bool _ready = false;
  final _paint = Paint();

  static Future<ui.FragmentProgram?> _load() => _program ??= () async {
        try {
          return await ui.FragmentProgram.fromAsset('shaders/bg_field.frag');
        } on Object {
          return null; // Plain gradient instead.
        }
      }();

  @override
  Future<void> prepare() async {
    final program = await _load();
    if (disposed || _ready) return;
    try {
      _shader = program?.fragmentShader();
    } on Object {
      _shader = null;
    }
    _ready = true;
  }

  @override
  void resize(Size s) => size = s;

  @override
  void step(double dt) {
    // Slower than the others: these are large, calm shapes.
    time += dt * params.speed;
  }

  @override
  void paint(Canvas canvas) {
    if (size.isEmpty || !_ready) return;
    final rect = Offset.zero & size;
    final f = _shader;
    if (f == null) {
      canvas.drawRect(
        rect,
        Paint()
          ..shader = ui.Gradient.linear(rect.topLeft, rect.bottomRight, [
            color.withValues(alpha: params.brightness * 0.5),
            accent.withValues(alpha: params.brightness * 0.3),
          ]),
      );
      return;
    }
    var u = 0;
    void put(double v) => f.setFloat(u++, v);
    put(size.width);
    put(size.height);
    put(time);
    put(mode.toDouble());
    put(bass.clamp(0.0, 1.5));
    final pt = pointer;
    final reacts = params.mouse > 0 && pt != null;
    put(reacts ? pt.dx / size.width : -1);
    put(reacts ? pt.dy / size.height : -1);
    put(color.r);
    put(color.g);
    put(color.b);
    put(accent.r);
    put(accent.g);
    put(accent.b);
    put(params.brightness);
    put(params.density);
    put(params.size);
    canvas.drawRect(rect, _paint..shader = f);
  }

  @override
  void dispose() {
    _paint.shader = null;
    _shader?.dispose();
    _shader = null;
    super.dispose();
  }
}

/// Three reusable point or line buffers, one draw call per depth layer.
class _DepthBatches {
  _DepthBatches(int capacity, this.stride)
    : points = List.generate(3, (_) => Float32List(capacity * stride));

  final int stride;
  final List<Float32List> points;
  final counts = Uint32List(3);
  final _paint = Paint()..strokeCap = StrokeCap.round;

  void reset() => counts.fillRange(0, 3, 0);

  void add(int layer, double x, double y, [double endX = 0, double endY = 0]) {
    final at = counts[layer];
    final list = points[layer];
    list[at] = x;
    list[at + 1] = y;
    if (stride == 4) {
      list[at + 2] = endX;
      list[at + 3] = endY;
    }
    counts[layer] += stride;
  }

  void draw(Canvas canvas, int layer, Color color, double alpha, double width) {
    final end = counts[layer];
    if (end == 0) return;
    canvas.drawRawPoints(
      stride == 4 ? ui.PointMode.lines : ui.PointMode.points,
      Float32List.sublistView(points[layer], 0, end),
      _paint..color = color.withValues(alpha: alpha.clamp(0, 1))..strokeWidth = width,
    );
  }
}

/// Stars drift at different depths, with occasional foreground meteors.
class StarfieldEffect extends BackgroundEffect {
  StarfieldEffect(super.params, super.color, super.accent);
  Float32List _stars = Float32List(0);
  _DepthBatches _batches = _DepthBatches(0, 2);
  final _meteor = Paint()..strokeWidth = 1.4;
  double _travel = 0, _drift = 0;

  @override
  Future<void> prepare() async {}

  @override
  void resize(Size s) {
    size = s;
    final area = (s.width * s.height / (1280 * 720)).clamp(0.25, 2.0);
    final count = (420 * params.density * area * (lowDetail ? 0.48 : 1)).round();
    if (_stars.length == count * 4) return;
    _stars = Float32List(count * 4);
    _batches = _DepthBatches(count, 2);
    final random = math.Random(5);
    for (var i = 0; i < _stars.length; i++) {
      _stars[i] = random.nextDouble();
    }
  }

  @override
  void step(double dt) {
    super.step(dt);
    final advance = dt * params.speed;
    _travel += advance;
    _drift += advance * (0.008 + 0.003 * bass);
  }

  @override
  void paint(Canvas canvas) {
    if (size.isEmpty) return;
    _batches.reset();
    final offset = (pointer ?? size.center(Offset.zero)) - size.center(Offset.zero);
    // A small subset of stars twinkle. The rest make a stable distant field.
    for (var i = 0; i < _stars.length; i += 4) {
      final depth = _stars[i + 2];
      final seed = _stars[i + 3];
      final pull = (0.015 + depth * 0.075) * params.mouse;
      final x = (_stars[i] * size.width + _drift * size.shortestSide * depth - offset.dx * pull) % size.width;
      final y = (_stars[i + 1] * size.height + _drift * 80 * depth - offset.dy * pull) % size.height;
      final flicker = seed < 0.19 ? math.sin(time * (1.4 + seed * 12) + seed * 150) * 0.18 : 0.0;
      final layer = ((depth + flicker) * 3).floor().clamp(0, 2);
      _batches.add(layer, x, y);
    }
    for (var layer = 0; layer < 3; layer++) {
      _batches.draw(canvas, layer, layer == 2 ? accent : color,
        params.brightness * (0.28 + layer * 0.31), (0.9 + layer * 0.8) * params.size);
    }
    final clock = _travel + 3;
    final progress = (clock % 15) / 1.35;
    if (progress < 1) {
      final seed = ((clock ~/ 15) * 0.618) % 1;
      final head = Offset(size.width * (0.25 + 0.35 * seed + 0.39 * progress),
        size.height * (0.12 + seed * 0.36 + progress * 0.38));
      final tail = head - Offset(size.shortestSide * 0.17, size.shortestSide * 0.085);
      canvas.drawLine(tail, head, _meteor..shader = ui.Gradient.linear(
        tail, head, [accent.withValues(alpha: 0),
          accent.withValues(alpha: math.sin(progress * math.pi) * params.brightness)]));
    }
  }
}

/// Rain and snow share the particle state, with their own depth, wind and fall.
class PrecipitationEffect extends BackgroundEffect {
  PrecipitationEffect(this.snow, super.params, super.color, super.accent);
  final bool snow;
  final _random = math.Random(9);
  Float32List _particles = Float32List(0);
  _DepthBatches? _batches;
  double _wind = 0, _intensity = 0.83;

  @override
  Future<void> prepare() async {}

  @override
  void resize(Size s) {
    size = s;
    final area = (s.width * s.height / (1280 * 720)).clamp(0.25, 2.4);
    final count = ((snow ? 240 : 330) * params.density * area * (lowDetail ? 0.5 : 1)).round();
    _particles = Float32List(count * 4);
    _batches = _DepthBatches(count, snow ? 2 : 4);
    for (var i = 0; i < _particles.length; i += 4) {
      _particles[i] = _random.nextDouble() * s.width;
      _particles[i + 1] = _random.nextDouble() * s.height;
      _particles[i + 2] = _random.nextDouble();
      _particles[i + 3] = _random.nextDouble();
    }
  }

  @override
  void step(double dt) {
    super.step(dt);
    if (size.isEmpty) return;
    final pointerWind = ((pointer?.dx ?? size.width / 2) / size.width - 0.5) * 100 * params.mouse;
    final breeze = 18 * math.sin(time * 0.43) + 10 * math.sin(time * 0.17);
    _wind += ((snow ? 11 : 95) + breeze + pointerWind - _wind) * (1 - math.exp(-dt * 2));
    final intensity = 0.83 + 0.12 * math.sin(time * 0.32) + 0.14 * bass;
    _intensity += (intensity - _intensity) * (1 - math.exp(-dt));
    for (var i = 0; i < _particles.length; i += 4) {
      final depth = 0.22 + 0.78 * _particles[i + 2];
      final seed = _particles[i + 3];
      final fall = (snow ? 48 : 730) * depth * (0.75 + seed * 0.48) * params.speed * (0.88 + 0.2 * _intensity);
      final swirl = snow ? (math.sin(time * (0.8 + seed) + seed * 92) * 20 + breeze * 0.45) * depth : 0.0;
      final margin = snow ? 12.0 : 80.0;
      _particles[i] = (_particles[i] + (swirl + _wind * depth) * dt + margin) % (size.width + 2 * margin) - margin;
      _particles[i + 1] = (_particles[i + 1] + fall * dt + margin) % (size.height + 2 * margin) - margin;
    }
  }

  @override
  void paint(Canvas canvas) {
    final batches = _batches;
    if (size.isEmpty || batches == null) return;
    batches.reset();
    for (var i = 0; i < _particles.length; i += 4) {
      final depth = _particles[i + 2];
      final seed = _particles[i + 3];
      final layer = (depth * 3).floor().clamp(0, 2);
      final x = _particles[i], y = _particles[i + 1];
      final trail = (9 + 29 * depth) * (0.7 + seed * 0.6) * params.reach;
      batches.add(layer, x, y, x - trail * _wind / (610 * params.speed), y - trail);
    }
    for (var layer = 0; layer < 3; layer++) {
      batches.draw(canvas, layer, layer == 2 ? accent : color,
        params.brightness * _intensity * (0.28 + layer * 0.27),
        (snow ? 1.05 + layer * 1.8 : 0.65 + layer * 0.45) * params.size);
    }
  }
}

/// A still gradient: it never ticks, so it costs nothing after the first frame.
class GradientEffect extends BackgroundEffect {
  GradientEffect(this.preset, super.params, super.color, super.accent);

  final GradientPreset preset;

  @override
  bool get isStatic => true;

  @override
  Future<void> prepare() async {}

  @override
  void resize(Size s) => size = s;

  @override
  void paint(Canvas canvas) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          rect.topLeft,
          rect.bottomRight,
          [for (final c in preset.colors) Color(c).withValues(alpha: params.brightness)],
          [for (var i = 0; i < preset.colors.length; i++) i / (preset.colors.length - 1)],
        ),
    );
  }
}

void _paintCover(Canvas canvas, Size size, ui.Image image, double opacity) {
  final src = Offset.zero & Size(image.width.toDouble(), image.height.toDouble());
  final scale = math.max(size.width / src.width, size.height / src.height);
  final dst = Rect.fromCenter(center: size.center(Offset.zero), width: src.width * scale, height: src.height * scale);
  canvas.drawImageRect(image, src, dst, Paint()
    ..filterQuality = FilterQuality.medium
    ..color = Color.fromRGBO(0, 0, 0, opacity));
}

/// The user's own picture.
class ImageEffect extends BackgroundEffect {
  ImageEffect(this.path, super.params, super.color, super.accent);

  final String path;
  ui.Image? _image;

  @override
  bool get isStatic => true;

  @override
  Future<void> prepare() async {
    if (path.isEmpty) return;
    try {
      final codec = await ui.instantiateImageCodec(await File(path).readAsBytes(), targetWidth: 2200, allowUpscaling: false);
      _image = (await codec.getNextFrame()).image;
      codec.dispose();
    } on Object {
      _image = null; // Gone or not a picture: the page behind just shows.
    }
  }

  @override
  void resize(Size s) => size = s;

  @override
  void paint(Canvas canvas) {
    final img = _image;
    if (img != null && !size.isEmpty) _paintCover(canvas, size, img, params.brightness);
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }
}

/// The user's own video as a soundless loop: frames were extracted once with
/// FFmpeg (see `BackgroundVideo`) and only the next one is decoded at a time, so
/// it works where no video player exists and stays light. It sits blurred behind
/// the app, where 12 frames a second are plenty.
class VideoFramesEffect extends BackgroundEffect {
  VideoFramesEffect(this.dir, super.params, super.color, super.accent);

  final String dir;
  static const fps = 12;
  List<File> _files = const [];
  ui.Image? _current;
  int _shown = -1;
  bool _decoding = false;

  @override
  Future<void> prepare() async {
    if (dir.isEmpty) return;
    try {
      _files = Directory(dir).listSync().whereType<File>().where((f) => p.extension(f.path) == '.jpg').toList()
        ..sort((a, b) => a.path.compareTo(b.path));
    } on Object {
      _files = const [];
    }
    await _decode(0);
  }

  Future<void> _decode(int index) async {
    if (_decoding || _files.isEmpty) return;
    _decoding = true;
    try {
      final codec = await ui.instantiateImageCodec(await _files[index].readAsBytes());
      final next = (await codec.getNextFrame()).image;
      codec.dispose();
      _current?.dispose();
      _current = next;
      _shown = index;
    } on Object {
      // A missing frame: keep showing the last one.
    } finally {
      _decoding = false;
    }
  }

  @override
  void resize(Size s) => size = s;

  @override
  void step(double dt) {
    time += dt * params.speed;
    if (_files.isEmpty) return;
    final want = (time * fps).floor() % _files.length;
    if (want != _shown) _decode(want);
  }

  @override
  void paint(Canvas canvas) {
    final img = _current;
    if (img != null && !size.isEmpty) _paintCover(canvas, size, img, params.brightness);
  }

  @override
  void dispose() {
    _current?.dispose();
    _current = null;
    super.dispose();
  }
}
