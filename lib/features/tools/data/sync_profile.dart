import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../../core/theme/theme_config.dart';
import '../../audio_fx/application/eq_controller.dart';
import '../../audio_fx/domain/eq_settings.dart';
import '../../background/domain/background_config.dart';
import '../../library/application/library_providers.dart';
import '../../player/application/playback_state_store.dart';
import '../../player/application/player_providers.dart';
import '../../settings/application/settings_controller.dart';
import '../../settings/domain/app_settings.dart';

final syncProfileProvider = Provider<SyncProfile>(SyncProfile.new);

typedef ProfileRecords = Map<String, Map<String, dynamic>>;
typedef CaptureProfileFile = Future<String> Function(File);
typedef ResolveProfileFile = Future<File> Function(String);

/// User preferences are independent records. An untouched installation has
/// none, so its defaults won't win over customizations during the first merge.
/// Never enumerate the preferences store: service switches, consent, secrets,
/// desktop integrations and the hardware's master volume stay local.
class SyncProfile {
  SyncProfile(this._ref);
  final Ref _ref;

  static const _fields = {
    'localeCode',
    'reduceMotion',
    'crossfadeSeconds',
    'smoothTransitions',
    'normalization',
    'autoAnalyzeLoudness',
    'visualizerSensitivity',
    'visualizerStyle',
    'visualizerLowPower',
    'volumeStyle',
    'volumePerSong',
    'seekBarStyle',
    'liveSeekBar',
    'seekBarColor',
    'seekBarSize',
    'seekBarDensity',
    'seekBarThickness',
    'seekBarDim',
    'seekBarReact',
    'seekBarHead',
    'seekBarTimes',
    'togetherName',
    'eqDetailed',
    'errorPopups',
    'lyricsOffsetMs',
  };
  static const _bg = 'pref/background';
  static const _theme = 'pref/theme';
  static const _eq = 'pref/eq';
  static const _preset = 'pref/eqPreset/';
  static const _volume = 'pref/volume/';
  static const _playback = 'pref/playback';
  static const _maxFrames = 360; // 30 seconds at 12 FPS
  static const _maxImage = 64 * 1024 * 1024;
  static const _maxVideo = 512 * 1024 * 1024;
  static final _hash = RegExp(r'^[0-9a-f]{64}$');
  static String _digest(String input) => sha256.convert(utf8.encode(input)).toString();
  static String _presetKey(EqPreset preset) => '$_preset${_digest(preset.name)}';

  Directory get _root => _ref.read(backgroundFilesProvider).supportDir;
  AppSettings? _capturedSettings;
  EqState? _capturedEq;
  Map<int, double>? _capturedLevels;
  int? _capturedActivity;

  Future<ProfileRecords> capture(Map<int, String> tracks, CaptureProfileFile blob) async {
    const defaults = AppSettings();
    final settings = _ref.read(settingsProvider);
    final current = settings.toJson();
    final baseline = defaults.toJson();
    final eq = _ref.read(eqControllerProvider);
    _capturedSettings = settings;
    _capturedEq = eq;
    final out = <String, Map<String, dynamic>>{
      for (final field in _fields)
        if (current[field] != baseline[field]) 'pref/$field': {'value': current[field]},
      if (settings.theme != defaults.theme) _theme: portableTheme(settings.theme).toJson(),
      if (settings.background != defaults.background) _bg: await _captureBackground(settings.background, blob),
      if (eq.settings != const EqSettings()) _eq: eq.settings.toJson(),
      for (final preset in eq.customPresets) _presetKey(preset): preset.toJson(),
    };

    final player = _ref.read(playerControllerProvider);
    final levels = player.songVolumes;
    if (levels != null) {
      await levels.load();
      final snapshot = _capturedLevels = levels.snapshot;
      for (final entry in snapshot.entries) {
        final key = tracks[entry.key];
        if (key != null) out['$_volume$key'] = {'value': double.parse(entry.value.toStringAsFixed(3))};
      }
    }
    final queue = player.queue;
    _capturedActivity = player.sessionUpdatedMs;
    final order = remapPlayback(queue.tracks, queue.index, player.state.position, (t) => tracks[t.id]);
    if (order.ids.isNotEmpty) {
      out[_playback] = {
        'ids': order.ids,
        'orig': [for (final track in queue.originalOrder) ?tracks[track.id]],
        'index': order.index,
        'posMs': order.position.inMilliseconds,
        'repeat': queue.repeatMode.name,
        'shuffled': queue.shuffled,
        'updatedMs': player.sessionUpdatedMs,
      };
    }
    return out;
  }

  /// [records] is the merged state. [changed] also includes deleted keys,
  /// allowing a preference to return to its default on both devices.
  Future<void> apply(
    ProfileRecords records,
    Map<String, int> tracks,
    ResolveProfileFile blob, {
    Set<String>? changed,
  }) async {
    // Media can take minutes to transfer. Preserve edits made during that
    // time so the next capture can propagate them as a new revision.
    final previous = _capturedSettings;
    final previousEq = _capturedEq;
    final previousLevels = _capturedLevels;
    final previousActivity = _capturedActivity;
    _capturedSettings = null;
    _capturedEq = null;
    _capturedLevels = null;
    _capturedActivity = null;
    if (changed != null && !changed.any((key) => key.startsWith('pref/'))) return;
    bool touched(String key) => changed == null || changed.contains(key);
    bool group(String prefix) => changed == null || changed.any((key) => key.startsWith(prefix));
    final bg = touched(_bg) ? await _background(records[_bg], blob) : null;
    final settings = _ref.read(settingsProvider);
    final values = settings.toJson();
    final old = previous?.toJson();
    for (final field in _fields) {
      if (touched('pref/$field') && (old == null || values[field] == old[field])) {
        values[field] = records['pref/$field']?['value'];
      }
    }
    final updateTheme = touched(_theme) && (previous == null || previous.theme == settings.theme);
    if (updateTheme) values['theme'] = records[_theme];
    if (bg != null && (previous == null || previous.background == settings.background)) {
      values['background'] = bg.toJson();
    }
    final next = _sanitize(AppSettings.fromJson(values), sanitizeTheme: updateTheme);

    final eq = _ref.read(eqControllerProvider);
    final presets = {for (final p in eq.customPresets) _presetKey(p): p};
    if (group(_preset)) {
      final before = {for (final preset in previousEq?.customPresets ?? const <EqPreset>[]) _presetKey(preset): preset};
      final localChanges = {
        if (previousEq != null)
          for (final k in {...before.keys, ...presets.keys})
            if (before[k] != presets[k]) k,
      };
      presets.removeWhere((key, _) => touched(key) && !localChanges.contains(key));
      for (final entry in records.entries) {
        if (!entry.key.startsWith(_preset) || !touched(entry.key) || localChanges.contains(entry.key)) continue;
        final preset = EqPreset.fromJson(entry.value);
        if (_presetKey(preset) != entry.key || preset.name.trim().isEmpty) throw const FormatException();
        final safe = const EqSettings().applyPreset(preset).sanitized();
        presets[entry.key] = preset.copyWith(
          builtIn: false,
          gainsDb: safe.gainsDb,
          preampDb: safe.preampDb,
          bassBoost: safe.bassBoost,
        );
      }
    }
    final equalizer = touched(_eq) && (previousEq == null || eq.settings == previousEq.settings)
        ? EqSettings.fromJson(records[_eq] ?? const {}).sanitized()
        : eq.settings;
    final player = _ref.read(playerControllerProvider);
    final levels = player.songVolumes;
    final volumes = <int, double?>{};
    if (levels != null && group(_volume)) {
      for (final key in changed ?? tracks.keys.map((key) => '$_volume$key')) {
        if (!key.startsWith(_volume)) continue;
        final id = tracks[key.substring(_volume.length)];
        if (id == null) continue;
        final value = records[key]?['value'];
        if (value != null && (value is! num || !value.isFinite || value <= 0 || value > 1)) {
          throw const FormatException();
        }
        volumes[id] = (value as num?)?.toDouble();
      }
    }
    final playback = touched(_playback) ? records[_playback] : null;
    final session = playback == null ? null : _session(playback, tracks);

    final custom = presets.values.toList();
    await Future.wait([
      if (settings != next) _ref.read(settingsProvider.notifier).restore(next),
      if (eq.settings != equalizer || !listEquals(eq.customPresets, custom))
        _ref.read(eqControllerProvider.notifier).sync(EqState(settings: equalizer, customPresets: custom)),
    ]);
    if (levels != null && volumes.isNotEmpty) {
      await levels.load();
      for (final entry in volumes.entries) {
        final value = entry.value;
        if (previousLevels != null && levels.of(entry.key) != previousLevels[entry.key]) continue;
        if (value == levels.of(entry.key)) continue;
        value == null ? levels.forget(entry.key) : levels.remember(entry.key, value);
      }
      await levels.flush();
    }
    if (touched(_playback) &&
        (playback == null || session != null) &&
        (previousActivity == null || player.sessionUpdatedMs == previousActivity)) {
      await player.syncSession(session, (ids) => _ref.read(libraryRepositoryProvider).tracksByIds(ids));
    }
  }

  static SavedPlayback? _session(Map<String, dynamic> record, Map<String, int> tracks) {
    final ids = (record['ids'] as List).cast<String>();
    final original = (record['orig'] as List).cast<String>();
    final position = record['posMs'] as int;
    final index = record['index'] as int;
    if (ids.length > 300000 ||
        original.length > 300000 ||
        index < 0 ||
        index >= ids.length ||
        position < 0 ||
        position > const Duration(days: 365).inMilliseconds) {
      throw const FormatException();
    }
    final order = remapPlayback(ids, index, Duration(milliseconds: position), (id) => tracks[id]);
    if (order.ids.isEmpty) return null;
    final orig = [for (final key in original) ?tracks[key]];
    final counts = <int, int>{};
    for (final id in order.ids) {
      counts[id] = (counts[id] ?? 0) + 1;
    }
    for (final id in orig) {
      counts[id] = (counts[id] ?? 0) - 1;
    }
    return SavedPlayback.fromJson({
      'ids': order.ids,
      'orig': counts.values.every((n) => n == 0) ? orig : order.ids,
      'posMs': order.position.inMilliseconds,
      'index': order.index,
      'repeat': record['repeat'],
      'shuffled': record['shuffled'],
      'updatedMs': (record['updatedMs'] as int? ?? 0).clamp(0, DateTime.now().millisecondsSinceEpoch),
    });
  }

  static AppSettings _sanitize(AppSettings s, {required bool sanitizeTheme}) => s.copyWith(
    theme: sanitizeTheme ? portableTheme(s.theme) : s.theme,
    localeCode: const {'', 'en', 'ru'}.contains(s.localeCode) ? s.localeCode : '',
    crossfadeSeconds: s.crossfadeSeconds.clamp(0, 12),
    lyricsOffsetMs: s.lyricsOffsetMs.clamp(-1000, 1000),
    visualizerSensitivity: s.visualizerSensitivity.clamp(.5, 2),
    seekBarSize: s.seekBarSize.clamp(.6, 1.6),
    seekBarDensity: s.seekBarDensity.clamp(.5, 2),
    seekBarThickness: s.seekBarThickness.clamp(.5, 2),
    seekBarDim: s.seekBarDim.clamp(.05, .6),
    seekBarReact: s.seekBarReact.clamp(0, 2),
  );

  /// Saved themes use the portable image format. Discard unknown fields
  /// from imported JSON, including any external path inside a theme.
  static ThemeConfig portableTheme(ThemeConfig theme) {
    final clean = theme.sanitized().copyWith(
      fontFamily: availableFonts.contains(theme.fontFamily) ? theme.fontFamily : null,
    );
    final body = theme.background;
    if (body == null) return clean;
    final map = _clean(BackgroundConfig.fromJson(body)).toJson();
    if (body['imageData'] case final String bytes) {
      if (bytes.length > 8 * 1024 * 1024) throw const FormatException();
      map['imageData'] = bytes;
      map['imageExt'] = _extension(body['imageExt']);
    }
    return clean.copyWith(background: map);
  }

  static BackgroundConfig _clean(BackgroundConfig cfg) => cfg.copyWith(
    imagePath: '',
    videoDir: '',
    matrix: cfg.matrix.sanitized(),
    constellation: cfg.constellation.sanitized(),
    ripple: cfg.ripple.sanitized(),
    extra: {
      for (final e in cfg.extra.entries)
        if (BackgroundStyle.values.asNameMap().containsKey(e.key)) e.key: e.value.sanitized(),
    },
    frameRate: const {0, 20, 30, 60}.contains(cfg.frameRate) ? cfg.frameRate : 0,
    softness: cfg.softness.clamp(0, 1),
    dim: cfg.dim.clamp(0, .9),
    strength: cfg.strength.clamp(.2, 1),
    panelOpacity: cfg.panelOpacity.clamp(.15, 1),
  );

  static String _extension(Object? value) =>
      const {'.png', '.webp', '.jpeg', '.jpg', '.gif', '.bmp', '.avif', '.heic', '.heif'}.contains(value)
      ? value as String
      : '.jpg';

  Future<bool> _owned(FileSystemEntity entity, String folder) async {
    final base = p.join(_root.path, folder);
    if (!p.isWithin(base, entity.path) || !await entity.exists()) return false;
    final dir = Directory(base);
    final canonical = await dir.resolveSymbolicLinks();
    return p.isWithin(await _root.resolveSymbolicLinks(), canonical) &&
        p.isWithin(canonical, await entity.resolveSymbolicLinks());
  }

  Future<Map<String, dynamic>> _captureBackground(BackgroundConfig cfg, CaptureProfileFile blob) async {
    final map = _clean(cfg).toJson();
    final image = File(cfg.imagePath);
    if (cfg.imagePath.isNotEmpty && await _owned(image, 'bg_images') && await image.length() <= _maxImage) {
      map['image'] = await blob(image);
      map['ext'] = _extension(p.extension(image.path).toLowerCase());
    } else if (cfg.current == BackgroundStyle.image) {
      map['style'] = BackgroundStyle.cover.name;
    }
    final video = Directory(cfg.videoDir);
    if (cfg.videoDir.isNotEmpty && await _owned(video, 'bg_video')) {
      final frames = await video
          .list(followLinks: false)
          .where((e) => e is File && RegExp(r'^\d{5}\.jpg$').hasMatch(p.basename(e.path)))
          .cast<File>()
          .toList();
      frames.sort((a, b) => a.path.compareTo(b.path));
      if (frames.length > _maxFrames) throw const FormatException();
      if (frames.isNotEmpty) map['frames'] = [for (final frame in frames) await blob(frame)];
    }
    if (!map.containsKey('frames') && cfg.current == BackgroundStyle.video) map['style'] = BackgroundStyle.cover.name;
    return map;
  }

  /// The transport uses these references to request only missing files.
  static Iterable<String> blobs(ProfileRecords records) sync* {
    final background = records[_bg];
    if (background == null) return;
    final frames = background['frames'] as List? ?? const [];
    if (frames.length > _maxFrames) throw const FormatException();
    for (final id in [if (background['image'] != null) background['image'], ...frames]) {
      if (id is! String || !_hash.hasMatch(id)) throw const FormatException();
      yield id;
    }
  }

  Future<BackgroundConfig> _background(Map<String, dynamic>? record, ResolveProfileFile blob) async {
    if (record == null) return const BackgroundConfig();
    blobs({_bg: record}).toList(); // Validate the entire list before writing anything.
    var cfg = _clean(BackgroundConfig.fromJson(record));
    if (record['image'] case final String hash) {
      final image = await blob(hash);
      if (await image.length() > _maxImage) throw const FormatException();
      final dir = await _directory('bg_images');
      final target = File(p.join(dir.path, '$hash${_extension(record['ext'])}'));
      await _copy(image, target, hash);
      cfg = cfg.copyWith(imagePath: target.path);
    }
    final frames = (record['frames'] as List? ?? const []).cast<String>();
    if (frames.isNotEmpty) {
      final video = await _directory('bg_video');
      final dir = await _directory(p.join(p.basename(video.path), _digest(frames.join())));
      var total = 0;
      for (var i = 0; i < frames.length; i++) {
        final src = await blob(frames[i]);
        final length = await src.length();
        total += length;
        if (length > _maxImage || total > _maxVideo) throw const FormatException();
        final target = File(p.join(dir.path, '${(i + 1).toString().padLeft(5, '0')}.jpg'));
        await _copy(src, target, frames[i]);
      }
      cfg = cfg.copyWith(videoDir: dir.path);
    }
    return cfg;
  }

  Future<Directory> _directory(String folder) async {
    final dir = Directory(p.join(_root.path, folder));
    await dir.create(recursive: true);
    if (!p.isWithin(await _root.resolveSymbolicLinks(), await dir.resolveSymbolicLinks())) {
      throw const FormatException();
    }
    return dir;
  }

  static Future<void> _copy(File src, File target, String hash) async {
    final type = await FileSystemEntity.type(target.path, followLinks: false);
    if (type == FileSystemEntityType.file && (await sha256.bind(target.openRead()).first).toString() == hash) return;
    if (type != FileSystemEntityType.notFound && type != FileSystemEntityType.file) throw const FormatException();
    final temp = await target.parent.createTemp('sync-');
    try {
      final part = await src.copy(p.join(temp.path, 'media.part'));
      if ((await sha256.bind(part.openRead()).first).toString() != hash) throw const FormatException();
      await part.rename(target.path);
    } finally {
      await temp.delete(recursive: true);
    }
  }
}
