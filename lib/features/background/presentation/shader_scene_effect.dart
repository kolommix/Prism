import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'background_effects.dart';

/// The scenes share a lazily loaded program and own their uniforms.
class ShaderSceneEffect extends BackgroundEffect {
  ShaderSceneEffect(this.scene, super.params, super.color, super.accent);

  final int scene;
  static Future<ui.FragmentProgram?>? _program;
  ui.FragmentShader? _shader;
  final _paint = Paint();
  (Size, Color, Color, double)? _fallbackKey;
  double _clock = 0;
  Offset _cursor = Offset.zero;
  final _trail = List<Offset>.filled(4, Offset.zero);
  double _focus = 0, _surfaceBass = 0;

  Offset _point(Offset local) => (local - size.center(Offset.zero)) / size.shortestSide;

  @override
  void burst(Offset at, double strength) {
    if (params.mouse <= 0 || size.isEmpty) return;
    super.burst(at, strength);
    if (_focus < .05) {
      _cursor = _point(at);
      _trail.fillRange(0, _trail.length, _cursor);
    }
  }

  static Future<ui.FragmentProgram?> _load() => _program ??= () async {
    try {
      return await ui.FragmentProgram.fromAsset('shaders/bg_scenes.frag');
    } on Object {
      return null;
    }
  }();

  @override
  Future<void> prepare() async {
    final program = await _load();
    if (disposed || _shader != null) return;
    try {
      _shader = program?.fragmentShader();
    } on Object {
      // The Canvas fallback is also used on unsupported renderers.
    }
  }

  @override
  void resize(Size s) => size = s;

  @override
  void step(double dt) {
    super.step(dt);
    _clock += dt * params.speed;
    // Zoom moves high-contrast contours across the entire scene. Ease it
    // separately from the quick treble highlights, particularly on metal.
    _surfaceBass += (bass - _surfaceBass) * (1 - math.exp(-dt * (scene == 3 ? 6 : 12)));
    if (size.isEmpty) return;
    final at = pointer;
    if (at != null && params.mouse > 0) {
      final target = _point(at);
      if (_focus < .01) {
        _cursor = target;
        _trail.fillRange(0, _trail.length, target);
      }
      _cursor = Offset.lerp(_cursor, target, 1 - math.exp(-dt * (scene == 4 ? 29 : 12)))!;
      _focus += (1 - _focus) * (1 - math.exp(-dt * 10));
    } else {
      _focus *= math.exp(-dt * (scene == 4 ? 2.4 : 4.5));
    }
    // Each point follows the preceding one continuously. The old 85 ms
    // sample-and-hold made the chrome reflection jump even at 120 Hz.
    // Use the midpoint of each segment to avoid shortening the trail on
    // slower displays. Let it settle after a finger is lifted.
    if ((scene == 3 || scene == 4) && _focus > .001) {
      final follow = 1 - math.exp(-dt / .075);
      var head = _cursor;
      for (var i = 0; i < _trail.length; i++) {
        final old = _trail[i];
        final next = _trail[i] = Offset.lerp(old, head, follow)!;
        head = (old + next) * .5;
      }
    }
  }

  @override
  void paint(Canvas canvas) {
    if (size.isEmpty || disposed) return;
    final rect = Offset.zero & size;
    final shader = _shader;
    if (shader == null) {
      final key = (size, color, accent, params.brightness);
      if (key != _fallbackKey) {
        _fallbackKey = key;
        _paint.shader = ui.Gradient.radial(
          size.center(Offset.zero),
          size.longestSide * 0.64,
          [
            color.withValues(alpha: params.brightness * 0.38),
            accent.withValues(alpha: params.brightness * 0.24),
            const Color(0x00000000),
          ],
          const [0, 0.45, 1],
        );
      }
      canvas.drawRect(rect, _paint);
      return;
    }
    var uniform = 0;
    void put(double value) => shader.setFloat(uniform++, value);
    put(size.width);
    put(size.height);
    put(_clock);
    put(scene.toDouble());
    put(_surfaceBass.clamp(0, 1.5));
    put(levelAt(0.42).clamp(0, 1.5));
    put(levelAt(0.78).clamp(0, 1.5));
    put(_cursor.dx);
    put(_cursor.dy);
    put(_focus * params.mouse);
    for (final p in _trail) {
      put(p.dx);
      put(p.dy);
    }
    // The shader receives each tap at its own position and time. Clear unused
    // slots as well so an expired tap cannot reappear on the next frame.
    for (var i = 0; i < BackgroundEffect.maxWaves; i++) {
      final wave = i < waves.length ? waves[i] : null;
      final at = wave == null ? Offset.zero : _point(wave.at);
      put(at.dx);
      put(at.dy);
      put(wave == null ? 1 : wave.age / Shockwave.life);
      final attack = wave == null ? 0.0 : (wave.age / .075).clamp(0.0, 1.0);
      put(wave == null ? 0 : (wave.strength * 2 * params.mouse).clamp(0, 1.6) * wave.gain * attack);
    }
    put(color.r);
    put(color.g);
    put(color.b);
    put(accent.r);
    put(accent.g);
    put(accent.b);
    put(params.brightness);
    put(params.density);
    put(params.size);
    put(params.reach);
    put(lowDetail ? 1 : 0);
    canvas.drawRect(rect, _paint..shader = shader);
  }

  @override
  void dispose() {
    _paint.shader = null;
    _shader?.dispose();
    _shader = null;
    super.dispose();
  }
}
