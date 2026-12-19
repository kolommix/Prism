import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:prism/core/theme/theme_config.dart';
import 'package:prism/features/background/data/background_files.dart';
import 'package:prism/features/background/domain/background_config.dart';
import 'package:prism/features/background/presentation/background_effects.dart';
import 'package:prism/features/background/presentation/live_background.dart';
import 'package:prism/l10n/l10n.dart';

void main() {
  group('config', () {
    test('every saved ID has exactly one place in the gallery or personal media', () {
      final styles = [
        ...BackgroundCollection.media,
        for (final section in BackgroundCollection.values) ...section.styles,
      ];
      expect(styles, unorderedEquals(BackgroundStyle.values));
      for (final style in styles) {
        expect(BackgroundConfig.fromJson({'style': style.name}).current, style);
      }
    });

    test('every style has its own settings, saved separately', () {
      var c = const BackgroundConfig();
      for (final s in BackgroundStyle.values) {
        if (s == BackgroundStyle.cover) continue;
        c = c.withParams(s, BackgroundConfig.defaultsFor(s).copyWith(speed: 2));
      }
      for (final s in BackgroundStyle.values) {
        if (s == BackgroundStyle.cover) continue;
        expect(c.paramsFor(s).speed, 2, reason: s.name);
      }
      final other = c.withParams(BackgroundStyle.aurora, const BgParams(speed: 0.5));
      expect(other.paramsFor(BackgroundStyle.aurora).speed, 0.5);
      expect(other.paramsFor(BackgroundStyle.snow).speed, 2);
    });

    test('JSON round trip, also the per-style map', () {
      final c = const BackgroundConfig(style: 'aurora', dim: 0.3, parallax: true, batterySaver: true, gradientPreset: 'ember')
          .withParams(BackgroundStyle.mesh, const BgParams(speed: 1.5));
      final back = BackgroundConfig.fromJson(jsonDecode(jsonEncode(c.toJson())) as Map<String, dynamic>);
      expect(back, c);
      expect(back.current, BackgroundStyle.aurora);
    });

    test('settings saved before this version still load', () {
      final old = BackgroundConfig.fromJson(const {'style': 'matrix', 'strength': 0.5});
      expect(old.current, BackgroundStyle.matrix);
      expect(old.dim, 0);
      expect(old.parallax, isFalse);
      expect(BackgroundStyle.parse('gone'), BackgroundStyle.cover);
    });

    test('presets are all there, an unknown one falls back', () {
      expect(gradientPresets.length, greaterThanOrEqualTo(6));
      expect(GradientPreset.parse('nope'), gradientPresets.first);
      for (final g in gradientPresets) {
        expect(g.colors.length, greaterThanOrEqualTo(2), reason: g.id);
      }
    });

    test('the battery saver caps the frame rate', () {
      expect(const BackgroundConfig(batterySaver: true).effectiveFrameRate, 20);
      expect(const BackgroundConfig(batterySaver: true, frameRate: 60).effectiveFrameRate, 20);
      expect(const BackgroundConfig(frameRate: 60).effectiveFrameRate, 60);
      expect(const BackgroundConfig().effectiveFrameRate, 0);
    });
  });

  group('overhaul settings and rendering', () {
    test('bundled mobile posters decode, including both lyric languages', () async {
      final original = Locale(l10n.localeName);
      addTearDown(() => setAppLocale(original));
      final paths = <String>{};
      for (final locale in AppLocalizations.supportedLocales) {
        setAppLocale(locale);
        for (final section in BackgroundCollection.values) {
          paths.addAll(section.styles.map(backgroundPosterAsset));
        }
      }
      expect(paths, hasLength(25));
      for (final path in paths) {
        final codec = await ui.instantiateImageCodec(await File(path).readAsBytes());
        try {
          final image = (await codec.getNextFrame()).image;
          final size = (image.width, image.height);
          image.dispose();
          expect(size, (640, 360), reason: path);
        } finally {
          codec.dispose();
        }
      }
    });

    test('all built-in posters contain visible detail at gallery resolution', () async {
      for (final section in BackgroundCollection.values) {
        for (final style in section.styles) {
          final p = BackgroundConfig.defaultsFor(style);
          final image = await renderBackgroundPoster(style, p,
              p.followTheme ? const Color(0xFFB2CDFF) : Color(p.color),
              p.followTheme ? const Color(0xFF66F7EE) : Color(p.accent));
          try {
            expect((image.width, image.height), (640, 360));
            final rgba = (await image.toByteData())!.buffer.asUint8List();
            var min = 765, max = 0, visible = 0;
            for (var i = 0; i < rgba.length; i += 4) {
              final light = rgba[i] + rgba[i + 1] + rgba[i + 2];
              if (light < min) min = light;
              if (light > max) max = light;
              if (light > 100) visible++;
            }
            expect(max - min, greaterThan(65), reason: style.name);
            expect(visible, greaterThan(200), reason: style.name);
          } finally {
            image.dispose();
          }
        }
      }
    });

    const newStyles = [
      BackgroundStyle.prismatic, BackgroundStyle.blackHole, BackgroundStyle.fractalDream,
      BackgroundStyle.liquidChrome, BackgroundStyle.rainyWindow,
      BackgroundStyle.afterglow, BackgroundStyle.silk,
    ];

    test('new settings survive theme export and import without altering older styles', () async {
      final dir = await Directory.systemTemp.createTemp('prism_new_styles_');
      addTearDown(() => dir.delete(recursive: true));
      final files = BackgroundFiles(dir, null);
      const old = BgParams(speed: 1.7, color: 0xFFAADD00);
      for (final style in newStyles) {
        final tuned = BackgroundConfig.defaultsFor(style).copyWith(reach: 1.8, size: 0.6, music: 1.7);
        final config = BackgroundConfig(style: style.name)
          .withParams(BackgroundStyle.aurora, old)
          .withParams(style, tuned);
        final payload = await files.toThemeJson(config);
        final restored = await files.fromThemeJson(jsonDecode(jsonEncode(payload)) as Map<String, dynamic>);
        expect(restored?.current, style);
        expect(restored?.paramsFor(style), tuned);
        expect(restored?.paramsFor(BackgroundStyle.aurora), old);
      }
    });

    test('the scene shader loads and all frames are distinct with no spectrum', () async {
      await ui.FragmentProgram.fromAsset('shaders/bg_scenes.frag');
      final signatures = <int>{};
      for (final style in newStyles) {
        final params = BackgroundConfig.defaultsFor(style);
        final effect = BackgroundEffect.create(style, params, const Color(0xFF72B8EA), const Color(0xFFE6BA97));
        effect.resize(const Size(192, 120));
        await effect.prepare();
        effect.step(1.2);
        final image = await renderSprites(192, 120, effect.paint);
        final pixels = (await image.toByteData())!.buffer.asUint8List();
        var minLight = 765, maxLight = 0, signature = 31;
        for (var i = 0; i < pixels.length; i += 4) {
          final light = pixels[i] + pixels[i + 1] + pixels[i + 2];
          if (light < minLight) minLight = light;
          if (light > maxLight) maxLight = light;
          signature = (signature * 37 + light) & 0x7fffffff;
        }
        expect(maxLight - minLight, greaterThan(70), reason: style.name);
        expect(signatures.add(signature), isTrue, reason: style.name);
        image.dispose();
        effect.dispose();
      }
    });

    test('Prismatic keeps achromatic theme colors monochrome', () async {
      final effect = BackgroundEffect.create(BackgroundStyle.prismatic,
        BackgroundConfig.defaultsFor(BackgroundStyle.prismatic),
        const Color(0xFFDEDEDE), const Color(0xFFA8A8A8));
      effect.resize(const Size(180, 90));
      await effect.prepare();
      final image = await renderSprites(180, 90, effect.paint);
      final pixels = (await image.toByteData())!.buffer.asUint8List();
      var channelDelta = 0;
      for (var i = 0; i < pixels.length; i += 4) {
        channelDelta += (pixels[i] - pixels[i + 1]).abs() + (pixels[i + 1] - pixels[i + 2]).abs();
      }
      expect(channelDelta, 0);
      image.dispose();
      effect.dispose();
    });

    test('static ASCII smoke has visible glyphs with default and custom ramps', () async {
      final defaults = BackgroundConfig.defaultsFor(BackgroundStyle.asciiSmoke);
      for (final params in [defaults, defaults.copyWith(glyphs: 'custom', customGlyphs: '░▒▓😀')]) {
        final effect = BackgroundEffect.create(BackgroundStyle.asciiSmoke, params, Colors.white, Colors.amber);
        effect.resize(const Size(240, 110));
        await effect.prepare();
        final image = await renderSprites(240, 110, effect.paint);
        final pixels = (await image.toByteData())!.buffer.asUint8List();
        expect(pixels.where((value) => value > 32).length, greaterThan(200));
        image.dispose();
        effect.dispose();
      }
    });

    test('switching away during prepare releases the effect after completion', () async {
      for (final style in [...newStyles, BackgroundStyle.asciiSmoke, BackgroundStyle.matrix,
        BackgroundStyle.galaxy, BackgroundStyle.holiday, BackgroundStyle.halloween]) {
        final effect = BackgroundEffect.create(style, BackgroundConfig.defaultsFor(style), Colors.white, Colors.amber);
        effect.resize(const Size(320, 160));
        final pending = effect.prepare();
        effect.dispose();
        await pending;
        expect(effect.disposed, isTrue, reason: style.name);
      }
    });
  });

  group('every style paints', () {
    for (final style in BackgroundStyle.values) {
      if (style == BackgroundStyle.cover) continue;
      test(style.name, () async {
        final params = BackgroundConfig.defaultsFor(style);
        final e = BackgroundEffect.create(style, params, Colors.white, Colors.amber, config: const BackgroundConfig());
        await e.prepare();
        e.resize(const Size(400, 300));
        for (var i = 0; i < 5; i++) {
          e.step(1 / 60);
        }
        e.bass = 0.8;
        e.pointer = const Offset(100, 100);
        e.step(1 / 60);
        e.update(params.copyWith(speed: 2.4, density: 1.2), Colors.amber, Colors.white);
        e.resize(const Size(517, 233));
        e.step(1 / 60);
        final rec = ui.PictureRecorder();
        e.paint(Canvas(rec));
        rec.endRecording().dispose();
        e.dispose();
      });
    }

    test('the same motion at any frame rate (starfield)', () {
      double run(int fps) {
        final e = BackgroundEffect.create(BackgroundStyle.starfield, const BgParams(), Colors.white, Colors.white, config: const BackgroundConfig());
        e.resize(const Size(400, 300));
        for (var i = 0; i < fps; i++) {
          e.step(1 / fps);
        }
        return e.time;
      }

      expect(run(30), closeTo(run(120), 1e-6));
    });

    test('low detail draws fewer', () {
      final a = BackgroundEffect.create(BackgroundStyle.snow, const BgParams(), Colors.white, Colors.white, config: const BackgroundConfig());
      final b = BackgroundEffect.create(BackgroundStyle.snow, const BgParams(), Colors.white, Colors.white, config: const BackgroundConfig(batterySaver: true));
      expect(b.lowDetail, isTrue);
      expect(a.lowDetail, isFalse);
    });
  });

  group('files', () {
    late Directory dir;
    setUp(() async => dir = await Directory.systemTemp.createTemp('prism_bg_'));
    tearDown(() => dir.delete(recursive: true));

    test('video frames command', () {
      final a = videoFrameArgs('in.mp4', 'out');
      expect(a, containsAllInOrder(['-i', 'in.mp4', '-an', '-t', '30']));
      expect(a, contains('fps=12,scale=720:-2'));
      expect(a.last, p.join('out', '%05d.jpg'));
    });

    test('a theme file carries a picture inside, no path', () async {
      final img = File(p.join(dir.path, 'pic.png'))..writeAsBytesSync(Uint8List.fromList([1, 2, 3]));
      final files = BackgroundFiles(dir, null);
      final copy = await files.addImage(img.path);
      final json = await files.toThemeJson(BackgroundConfig(style: 'image', imagePath: copy));
      expect(jsonEncode(json), isNot(contains(dir.path.replaceAll(r'\', r'\\'))));
      expect(json['imageData'], isNotNull);
      final other = BackgroundFiles(Directory(p.join(dir.path, 'other'))..createSync(), null);
      final back = (await other.fromThemeJson(json))!;
      expect(back.current, BackgroundStyle.image);
      expect(File(back.imagePath).readAsBytesSync(), [1, 2, 3]);
      expect(p.isWithin(p.join(dir.path, 'other'), back.imagePath), isTrue);
    });

    test('a video can not travel in a theme: it becomes the cover', () async {
      final json = await BackgroundFiles(dir, null).toThemeJson(const BackgroundConfig(style: 'video', videoDir: 'x'));
      expect(json['style'], 'cover');
      expect(json['videoDir'], '');
    });

    test('a theme with a broken background still gives no crash', () async {
      expect(await BackgroundFiles(dir, null).fromThemeJson(const {'frameRate': 'no'}), isNull);
      expect(await BackgroundFiles(dir, null).fromThemeJson(const {'imageData': '!!!'}), isNull);
    });
  });

  test('a theme file with a background survives export and import', () {
    final theme = const ThemeConfig().copyWith(name: 'T', background: {'style': 'aurora', 'dim': 0.2});
    final back = ThemeConfig.fromShareableJson(theme.toShareableJson());
    expect(back.background?['style'], 'aurora');
  });

  test('themes from before still import, without a background', () {
    final back = ThemeConfig.fromShareableJson(jsonEncode({'format': 'prism-theme', 'version': 1, 'theme': {'name': 'Old'}}));
    expect(back.name, 'Old');
    expect(back.background, isNull);
  });
}
