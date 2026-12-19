import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'background_effects.dart';

// Backgrounds made for the music: they draw the song's whole spectrum
// ([BackgroundEffect.levels]), not only the bass. Every one also moves calmly
// without music, so a paused or streamed song still has a living background.

/// Characters from light to heavy. Index 0 is empty space.
const _smokeRamp = ' .:-=+*#%@';
const _donutRamp = ' .,-~:;=!*#\$@';

double _dpr() => ui.PlatformDispatcher.instance.views.firstOrNull?.devicePixelRatio ?? 1;

/// One sheet with every character of a ramp, made at the size it is shown
/// (no shimmer from shrinking), drawn in one `drawRawAtlas` batch.
class _GlyphSheet {
  _GlyphSheet(String chars) : chars = chars.runes.map(String.fromCharCode).toList();
  final List<String> chars;
  static const _perRow = 16;

  ui.Image? image;
  double sprite = 24;
  double _built = 0;
  Future<void>? _pending;
  int _request = 0;
  bool _disposed = false;

  int get count => chars.length;

  Future<void> build(double want) async {
    if (_disposed) return;
    if (want == _built) {
      await _pending;
      return;
    }
    _built = want;
    final pending = _rasterize(want, ++_request);
    _pending = pending;
    await pending;
    if (identical(_pending, pending)) _pending = null;
  }

  Future<void> _rasterize(double want, int request) async {
    final rows = (chars.length / _perRow).ceil();
    final img = await renderSprites((_perRow * want).round(), (rows * want).round(), (c) {
      for (var i = 0; i < chars.length; i++) {
        final tp = TextPainter(
          text: TextSpan(
            text: chars[i],
            style: TextStyle(
              color: Colors.white,
              fontSize: want * 0.82,
              fontWeight: FontWeight.w600,
              height: 1,
              fontFamily: 'Consolas',
              fontFamilyFallback: const ['Cascadia Mono', 'Courier New', 'monospace'],
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final x = (i % _perRow) * want + want / 2, y = (i ~/ _perRow) * want + want / 2;
        tp.paint(c, Offset(x - tp.width / 2, y - tp.height / 2));
        tp.dispose();
      }
    });
    if (_disposed || request != _request) {
      img.dispose(); // a newer size was asked for meanwhile
      return;
    }
    image?.dispose();
    image = img;
    sprite = want;
  }

  void add(SpriteBatch batch, int index, double x, double y, double cell, int argb) {
    final l = (index % _perRow) * sprite, t = (index ~/ _perRow) * sprite;
    batch.add(cell / sprite, x, y, 0, l, t, l + sprite, t + sprite, argb);
  }

  void dispose() {
    _disposed = true;
    image?.dispose();
    image = null;
  }
}

/// Mouse glow and click rings, shared by the ASCII styles: how much brighter
/// the cell at (x, y) gets.
double _touchLight(BackgroundEffect e, double x, double y) {
  var add = 0.0;
  final p = e.pointer;
  if (p != null && e.params.mouse > 0) {
    final dx = x - p.dx, dy = y - p.dy;
    final d2 = dx * dx + dy * dy;
    const r = 140.0;
    if (d2 < r * r) {
      final f = 1 - math.sqrt(d2) / r;
      add += f * f * 0.55 * e.params.mouse;
    }
  }
  for (final w in e.waves) {
    final dx = x - w.at.dx, dy = y - w.at.dy;
    final off = (math.sqrt(dx * dx + dy * dy) - w.radius).abs();
    if (off < 60) add += (1 - off / 60) * w.power * 0.6;
  }
  return add;
}

// --------------------------------------------------------------- ASCII smoke

/// Turbulent plumes sampled on a glyph grid. The field is already fully
/// populated at t=0, so a stopped frame still reads as smoke.
class AsciiSmokeEffect extends BackgroundEffect {
  AsciiSmokeEffect(super.params, super.color, super.accent);

  _GlyphSheet? _sheet;
  String _ramp = '';
  final _batch = SpriteBatch();
  double _cell = 14;
  double _travel = 0;

  @override
  Future<void> prepare() async {
    if (disposed) return;
    final ramp = params.glyphs == 'ascii' ? _smokeRamp : ' ${matrixSymbols(params).join()}';
    if (_ramp != ramp) {
      _ramp = ramp;
      _sheet?.dispose();
      _sheet = _GlyphSheet(ramp);
    }
    await _sheet!.build((_cell * _dpr()).ceilToDouble().clamp(10.0, 64.0));
  }

  @override
  void resize(Size s) {
    size = s;
    _cell = math.max(10 * params.size, math.sqrt(s.width * s.height / 6800)) * (lowDetail ? 1.45 : 1);
    unawaited(prepare().then((_) {
      if (!disposed) onSpritesReady?.call();
    }));
  }

  @override
  void step(double dt) {
    super.step(dt);
    _travel += dt * params.speed * (0.34 + 0.09 * bass);
  }

  @override
  void paint(Canvas canvas) {
    final sheet = _sheet;
    final atlas = sheet?.image;
    if (sheet == null || atlas == null || size.isEmpty) return;
    paintAtmosphere(canvas, y: .83, glow: .22);
    final density = params.density;
    final turbulence = params.reach;
    final short = size.shortestSide;
    final bassLift = 1 + bass * 0.20;
    final cols = (size.width / _cell).ceil();
    final rows = (size.height / _cell).ceil();
    for (var row = 0; row < rows; row++) {
      final y = (row + 0.5) * _cell;
      final height = (1 - y / size.height).clamp(0.0, 1.0);
      final age = height * 6.5 - _travel;
      final roll = math.sin(age * 2.4) * 0.069 * turbulence;
      final curl = math.sin(age * 3.8 + 1.3) * 0.064 * turbulence;
      final center = 0.5 + math.sin(age * 0.91) * (0.024 + height * 0.094) * turbulence;
      final width = (0.246 + height * 0.48) * density * bassLift;
      final decay = (1 - height * 0.58) * (1 - height * 0.35);
      for (var col = 0; col < cols; col++) {
        final x = (col + 0.5) * _cell;
        final local = (x - center * size.width) / short;
        final detail = math.sin(local * 17 - age * 2.7 + .7 * math.cos(local * 24 + age));
        final bend = local + roll * detail;
        final l = (bend - curl) / width;
        final r = (bend + curl - 0.30 * height) / (width * 0.66);
        final eddy = (bend + .12 + .22 * height - roll) / (width * .53);
        final mass = 0.96 / (1 + 7 * l * l) + 0.73 / (1 + 9 * r * r) + 0.59 / (1 + 9 * eddy * eddy);
        final band = levelAt((local.abs() * 1.65 + height * 0.26).clamp(0.0, 1.0));
        final value = mass * decay * (0.82 + 0.29 * detail + band * 0.45) +
          _touchLight(this, x, y) * 0.65;
        if (value < 0.065) continue;
        final glyph = (value * (sheet.count - 1)).round().clamp(1, sheet.count - 1);
        sheet.add(_batch, glyph, x, y, _cell,
          mixArgb(color, accent, value * 0.98, params.brightness * math.sqrt(value) * 1.38));
      }
    }
    _batch.flush(canvas, atlas);
  }

  @override
  void dispose() {
    _sheet?.dispose();
    super.dispose();
  }
}

// --------------------------------------------------------------- ASCII donut

/// A torus drawn in ASCII characters, lit from the top left. It spins faster
/// with the bass, its tube swells where the spectrum is loud (bass on one side
/// of the ring, treble on the other), it leans towards the mouse and a click
/// gives it a spin. Faint sparks around it twinkle with the treble.
class AsciiDonutEffect extends BackgroundEffect {
  AsciiDonutEffect(super.params, super.color, super.accent);

  final _sheet = _GlyphSheet(_donutRamp);
  final _batch = SpriteBatch();
  double _cell = 12;
  int _cols = 0, _rows = 0;
  Float32List _depth = Float32List(0);
  Float32List _light = Float32List(0);
  double _a = 0.4, _b = 0;
  double _spin = 0;
  Offset _lean = Offset.zero;

  @override
  Future<void> prepare() => _sheet.build((_cell * _dpr()).ceilToDouble().clamp(10.0, 64.0));

  @override
  void resize(Size s) {
    size = s;
    _cell = math.max(8.0, s.shortestSide / 67) * params.size * (lowDetail ? 1.42 : 1);
    _cols = math.max(1, (s.width / _cell).ceil());
    _rows = math.max(1, (s.height / _cell).ceil());
    _depth = Float32List(_cols * _rows);
    _light = Float32List(_cols * _rows);
    unawaited(prepare().then((_) {
      if (!disposed) onSpritesReady?.call();
    }));
  }

  @override
  void burst(Offset at, double strength) {
    super.burst(at, strength);
    _spin += strength * 2.2;
  }

  @override
  void step(double dt) {
    super.step(dt);
    final sp = params.speed;
    _spin *= math.exp(-dt * 1.5);
    _a += dt * sp * (0.55 + bass * 1.1 + _spin);
    _b += dt * sp * (0.3 + bass * 0.5 + _spin * 0.5);
    var want = Offset.zero;
    final p = pointer;
    if (p != null && params.mouse > 0 && !size.isEmpty) {
      want = Offset(p.dx / size.width - 0.5, p.dy / size.height - 0.5) * (0.9 * params.mouse);
    }
    _lean = Offset.lerp(_lean, want, 1 - math.exp(-dt * 3))!;
  }

  @override
  void paint(Canvas canvas) {
    final atlas = _sheet.image;
    if (atlas == null || _depth.isEmpty) return;
    paintAtmosphere(canvas, y: .42, glow: .19);
    _depth.fillRange(0, _depth.length, 0);
    const r1 = 1.0, r2 = 2.0, k2 = 10.0;
    // Fits the screen at any angle, also swollen by loud music.
    const reachOut = r2 + r1 * 1.4;
    final k1 = math.min(size.width, size.height) * 0.67 * (k2 - reachOut) / reachOut * (1 + bass * 0.06);
    final cx = size.width / 2, cy = size.height / 2;
    final a = _a + _lean.dy, b = _b + _lean.dx;
    final ca = math.cos(a), sa = math.sin(a), cb = math.cos(b), sb = math.sin(b);
    // Enough steps that no cell is skipped, no more.
    final reach = k1 / k2 / _cell;
    final detail = lowDetail ? 0.6 : 1.0;
    final np = (2 * math.pi * (r1 + r2) * reach * 1.7 * detail).clamp(60, 520).round();
    final nt = (2 * math.pi * r1 * reach * 2.0 * detail).clamp(24, 200).round();
    for (var j = 0; j < np; j++) {
      final phi = j / np * 2 * math.pi;
      final cp = math.cos(phi), spp = math.sin(phi);
      // Around the ring: bass at phi 0, treble at the far side, both halves.
      final band = levelAt(1 - (phi / math.pi - 1).abs());
      final tube = r1 * (1 + 0.32 * math.min(1.2, band));
      for (var i = 0; i < nt; i++) {
        final th = i / nt * 2 * math.pi;
        final ct = math.cos(th), st = math.sin(th);
        final ox = r2 + tube * ct, oy = tube * st;
        final x = ox * (cb * cp + sa * sb * spp) - oy * ca * sb;
        final y = ox * (sb * cp - sa * cb * spp) + oy * ca * cb;
        final z = k2 + ca * ox * spp + oy * sa;
        final ooz = 1 / z;
        final col = ((cx + k1 * ooz * x) / _cell).floor();
        final row = ((cy - k1 * ooz * y) / _cell).floor();
        if (col < 0 || row < 0 || col >= _cols || row >= _rows) continue;
        final at = row * _cols + col;
        if (ooz > _depth[at]) {
          _depth[at] = ooz;
          _light[at] = cp * ct * sb - ca * ct * spp - sa * st + cb * (ca * st - ct * sa * spp);
        }
      }
    }
    final bright = params.brightness;
    final n = _sheet.count;
    final treble = levelAt(0.8);
    for (var row = 0; row < _rows; row++) {
      final y = (row + 0.5) * _cell;
      for (var col = 0; col < _cols; col++) {
        final at = row * _cols + col;
        final x = (col + 0.5) * _cell;
        if (_depth[at] == 0) {
          // Sparks: a few fixed cells that twinkle, more with the treble.
          final h = ((col * 73856093) ^ (row * 19349663)) & 1023;
          if (h > 14) continue;
          final tw = 0.5 + 0.5 * math.sin(time * (1.5 + h * 0.2) + h);
          final v = (0.1 + treble * 0.5) * tw + _touchLight(this, x, y) * 0.5;
          if (v < 0.05) continue;
          _sheet.add(_batch, 1 + h % 3, x, y, _cell, mixArgb(color, accent, v, v * bright));
          continue;
        }
        final l = (_light[at] / 1.4142).clamp(0.0, 1.0);
        final v = .13 + .87 * l + _touchLight(this, x, y) * 0.4;
        final idx = (1 + v * (n - 2)).round().clamp(1, n - 1);
        final alpha = (0.35 + 0.65 * math.min(1.0, v)) * bright;
        _sheet.add(_batch, idx, x, y, _cell, mixArgb(color, accent, v * v + bass * 0.2, alpha));
      }
    }
    _batch.flush(canvas, atlas);
  }

  @override
  void dispose() {
    _sheet.dispose();
    super.dispose();
  }
}

// --------------------------------------------------------------------- Ridges

/// A moving wireframe valley. Each row samples the already smoothed spectrum
/// once; projection and depth fog make the grid recede into the horizon.
class RidgesEffect extends BackgroundEffect {
  RidgesEffect(super.params, super.color, super.accent);

  static const _points = 65;
  static const _interval = 0.075;
  Float32List _heights = Float32List(0);
  Float32List _projected = Float32List(0);
  int _rows = 0, _head = 0;
  double _fraction = 0;
  final _ridge = Path(), _grid = Path();
  final _stroke = Paint()..style = PaintingStyle.stroke..strokeJoin = StrokeJoin.round;

  @override
  Future<void> prepare() async {}

  @override
  void resize(Size s) {
    size = s;
    final rows = (32 * params.density * (lowDetail ? 0.57 : 1)).round().clamp(10, 64);
    if (_rows == rows) return;
    _rows = rows;
    _head = 0;
    _heights = Float32List(rows * _points);
    _projected = Float32List(rows * _points);
    for (var k = rows - 1; k >= 0; k--) {
      _sample(k, time - k * _interval);
    }
  }

  void _sample(int row, double clock) {
    final mouse = pointer;
    final cursor = mouse != null && !size.isEmpty ? mouse.dx / size.width : -5.0;
    for (var i = 0; i < _points; i++) {
      final x = i / (_points - 1);
      final edge = (x - 0.5).abs() * 2;
      final hills = math.sin(x * 13 + clock * 1.8) * 0.14 +
        math.cos(x * 22 - clock * 1.1 + 1.3) * 0.09;
      final valley = edge * edge * 0.32;
      final band = levelAt(edge) * (0.32 + 0.22 * edge);
      final bump = 0.02 * params.mouse / (0.05 + 50 * (x - cursor) * (x - cursor));
      var pulse = 0.0;
      for (final wave in waves) {
        final distance = (x * size.width - wave.at.dx).abs();
        final off = (distance - wave.radius).abs() / 60;
        pulse += wave.power * 0.26 / (1 + off * off);
      }
      _heights[row * _points + i] = valley + hills + band + bass * (1 - edge) * 0.16 + bump + pulse;
    }
  }

  @override
  void step(double dt) {
    super.step(dt);
    if (_rows == 0) return;
    _fraction += dt * params.speed / _interval;
    while (_fraction >= 1) {
      _fraction--;
      _head = (_head + _rows - 1) % _rows;
      _sample(_head, time - _fraction * _interval / params.speed);
    }
  }

  @override
  void paint(Canvas canvas) {
    if (_rows == 0 || size.isEmpty) return;
    paintAtmosphere(canvas, y: .48, glow: .24);
    final w = size.width, h = size.height;
    final perspective = 1.45 + params.reach * 2.4;
    final horizon = h * 0.34;
    final left = w * 0.5;
    final spread = w * 1.2;
    for (var k = _rows - 1; k >= 0; k--) {
      final depth = (k + _fraction) / _rows;
      final zoom = 1 / (1 + perspective * depth);
      final ground = horizon + h * 0.66 * (zoom - 0.12);
      final source = ((_head + k) % _rows) * _points;
      _ridge.reset();
      for (var i = 0; i < _points; i++) {
        final x = left + (i / (_points - 1) - 0.5) * spread * zoom;
        final y = ground - _heights[source + i] * h * 0.63 * zoom * params.size;
        _projected[k * _points + i] = y;
        if (i == 0) {
          _ridge.moveTo(x, y);
        } else {
          _ridge.lineTo(x, y);
        }
      }
      final fog = (1 - depth) * (1 - depth);
      final fade = k == 0 ? _fraction : 1.0;
      _stroke
        ..strokeWidth = 0.65 + 1.1 * zoom
        ..color = Color(mixArgb(color, accent, fog, params.brightness * fade * (0.31 + 0.69 * fog)));
      canvas.drawPath(_ridge, _stroke);
    }
    _grid.reset();
    for (var i = 0; i < _points; i += (lowDetail ? 8 : 4)) {
      for (var k = 1; k < _rows; k++) {
        final zoom = 1 / (1 + perspective * (k + _fraction) / _rows);
        final x = left + (i / (_points - 1) - 0.5) * spread * zoom;
        final y = _projected[k * _points + i];
        if (k == 1) {
          _grid.moveTo(x, y);
        } else {
          _grid.lineTo(x, y);
        }
      }
    }
    _stroke..strokeWidth = 0.75..color = color.withValues(alpha: params.brightness * 0.20);
    canvas.drawPath(_grid, _stroke);
  }
}
