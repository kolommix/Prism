import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'background_effects.dart';

/// The five scenes share a lazily loaded program and own their uniforms.
class ShaderSceneEffect extends BackgroundEffect {
  ShaderSceneEffect(this.scene, super.params, super.color, super.accent);

  final int scene;
  static Future<ui.FragmentProgram?>? _program;
  ui.FragmentShader? _shader;
  final _paint = Paint();
  (Size, Color, Color, double)? _fallbackKey;
  double _clock = 0;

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
    final center = size.center(Offset.zero);
    final look =
        ((pointer ?? center) - center) / size.shortestSide * params.mouse;
    final wave = waves.lastOrNull;
    final waveAt = ((wave?.at ?? center) - center) / size.shortestSide;
    put(size.width);
    put(size.height);
    put(_clock);
    put(scene.toDouble());
    put(bass.clamp(0, 1.5));
    put(levelAt(0.42).clamp(0, 1.5));
    put(levelAt(0.78).clamp(0, 1.5));
    put(look.dx);
    put(look.dy);
    put(waveAt.dx);
    put(waveAt.dy);
    put((wave?.radius ?? 0) / size.shortestSide);
    put((wave?.power ?? 0) * params.mouse);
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
