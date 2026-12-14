import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/ffmpeg/ffmpeg_runner.dart';
import '../../../core/providers.dart';
import '../../../l10n/l10n.dart';
import '../../audio_fx/application/eq_controller.dart';
import '../../audio_fx/application/loudness_controller.dart';
import '../../audio_fx/domain/eq_math.dart';
import '../../audio_fx/domain/eq_settings.dart';
import '../../library/application/library_providers.dart';
import '../../library/domain/track.dart';
import '../../player/application/player_providers.dart';
import '../../player/application/player_controller.dart';
import '../../player/domain/playback_plan.dart';
import '../../player/engine/just_audio_deck_engine.dart';
import '../../player/engine/playback_engine.dart';
import '../data/edit_repository.dart';
import '../data/peak_cache.dart';
import '../domain/audio_analysis.dart';
import '../domain/edit_decision_list.dart';
import '../domain/editor_tools.dart';
import '../domain/export_command.dart';
import '../domain/timeline.dart';
import 'edit_exporter.dart';

final editExporterProvider = Provider<EditExporter>(
  (ref) => EditExporter(
    ffmpeg: ref.watch(ffmpegRunnerProvider),
    repo: ref.watch(libraryRepositoryProvider),
    scanner: ref.watch(libraryScannerProvider),
  ),
);

/// Android ringtone calls; everywhere else [supported] is false.
class RingtoneService {
  static const _channel = MethodChannel('prism/ringtone');
  static bool get supported => Platform.isAndroid;
  static Future<bool> needsPermission() async => await _channel.invokeMethod<bool>('needsPermission') ?? true;
  static Future<void> openPermission() => _channel.invokeMethod<void>('openPermission');
  static Future<void> set(String path, String title) => _channel.invokeMethod<void>('set', {'path': path, 'title': title});
}

/// Where the export goes.
enum ExportTarget { newTrack, file, overwrite }

/// Everything the editor screen shows.
class EditorState {
  const EditorState({
    this.track,
    this.sourceDuration = Duration.zero,
    this.history = const EditHistory(),
    this.timeline,
    this.livePreset = false,
    this.liveRendering = false,
    this.analysis,
    this.others = const {},
    this.error,
    this.selA,
    this.selB,
    this.cursor = Duration.zero,
    this.previewB = true,
    this.previewPlaying = false,
    this.previewPos = Duration.zero,
    this.previewAt,
    this.previewRendering = false,
    this.loopSelection = false,
    this.followPlayhead = true,
    this.snapBeats = false,
    this.snapSilence = false,
    this.snapZero = true,
    this.busy,
    this.progress,
    this.restoredViewStart = Duration.zero,
    this.restoredViewLength = Duration.zero,
  });

  final Track? track;
  final Duration sourceDuration;
  final EditHistory history;
  final Timeline? timeline;
  final bool livePreset, liveRendering;
  bool get canSplit {
    if (!ready) return false;
    final t = timeline!;
    final i = t.locate(cursor).$1;
    final delta = cursor - t.segmentStarts[i];
    return delta >= minSegment && t.segments[i].outputLength - delta >= minSegment;
  }

  /// The track's waveform, beats and silences.
  final AudioAnalysis? analysis;

  /// Waveforms of merged songs, by path.
  final Map<String, PeakPyramid> others;
  final String? error;

  /// Selection and cursor in output (edited) time.
  final Duration? selA, selB;
  final Duration cursor;

  /// A/B preview: false = original file, true = edited version.
  final bool previewB;
  final bool previewPlaying;

  /// Playhead in output time (mapped when previewing the original), as of
  /// [previewAt]; the screen moves it on between updates.
  final Duration previewPos;
  final DateTime? previewAt;

  /// Rendering a preview of an edit the player can't do on the fly.
  final bool previewRendering;
  final bool loopSelection;
  final bool followPlayhead;
  final bool snapBeats, snapSilence, snapZero;

  /// Non-null while exporting/rendering ("Exporting…").
  final String? busy;
  final double? progress;
  final Duration restoredViewStart, restoredViewLength;

  bool get ready => track != null && timeline != null;
  bool get hasSelection => selA != null && selB != null && (selB! - selA!).abs() >= minSegment;
  Duration get selStart => selA! < selB! ? selA! : selB!;
  Duration get selEnd => selA! < selB! ? selB! : selA!;

  PeakPyramid get pyramid => analysis?.pyramid ?? PeakPyramid.empty;

  /// Range the tools act on: the selection, or the segment under the cursor.
  (Duration, Duration) get targetRange {
    if (hasSelection) return (selStart, selEnd);
    final t = timeline!;
    final (i, _) = t.locate(cursor);
    final start = t.segmentStarts[i];
    return (start, start + t.segments[i].outputLength);
  }

  /// Snap targets in output time, sorted (only the kinds that are on).
  List<Duration> snapPoints() {
    final t = timeline;
    final a = analysis;
    if (t == null) return const [];
    final out = <Duration>[...t.segmentStarts, t.duration];
    if (a != null && snapBeats) {
      for (final b in a.beats) {
        out.add(t.sourceToOutput(b));
      }
    }
    if (a != null && snapSilence) {
      for (final (from, to) in a.silences) {
        out
          ..add(t.sourceToOutput(from))
          ..add(t.sourceToOutput(to));
      }
    }
    return out..sort();
  }

  static const _keep = Object();

  EditorState copyWith({
    Track? track,
    Duration? sourceDuration,
    EditHistory? history,
    Timeline? timeline,
    bool? livePreset,
    bool? liveRendering,
    AudioAnalysis? analysis,
    Map<String, PeakPyramid>? others,
    Object? error = _keep,
    Object? selA = _keep,
    Object? selB = _keep,
    Duration? cursor,
    bool? previewB,
    bool? previewPlaying,
    Duration? previewPos,
    DateTime? previewAt,
    bool? previewRendering,
    bool? loopSelection,
    bool? followPlayhead,
    bool? snapBeats,
    bool? snapSilence,
    bool? snapZero,
    Object? busy = _keep,
    Object? progress = _keep,
    Duration? restoredViewStart,
    Duration? restoredViewLength,
  }) => EditorState(
    track: track ?? this.track,
    sourceDuration: sourceDuration ?? this.sourceDuration,
    history: history ?? this.history,
    timeline: timeline ?? this.timeline,
    livePreset: livePreset ?? this.livePreset,
    liveRendering: liveRendering ?? this.liveRendering,
    analysis: analysis ?? this.analysis,
    others: others ?? this.others,
    error: identical(error, _keep) ? this.error : error as String?,
    selA: identical(selA, _keep) ? this.selA : selA as Duration?,
    selB: identical(selB, _keep) ? this.selB : selB as Duration?,
    cursor: cursor ?? this.cursor,
    previewB: previewB ?? this.previewB,
    previewPlaying: previewPlaying ?? this.previewPlaying,
    previewPos: previewPos ?? this.previewPos,
    previewAt: previewAt ?? this.previewAt,
    previewRendering: previewRendering ?? this.previewRendering,
    loopSelection: loopSelection ?? this.loopSelection,
    followPlayhead: followPlayhead ?? this.followPlayhead,
    snapBeats: snapBeats ?? this.snapBeats,
    snapSilence: snapSilence ?? this.snapSilence,
    snapZero: snapZero ?? this.snapZero,
    busy: identical(busy, _keep) ? this.busy : busy as String?,
    progress: identical(progress, _keep) ? this.progress : progress as double?,
    restoredViewStart: restoredViewStart ?? this.restoredViewStart,
    restoredViewLength: restoredViewLength ?? this.restoredViewLength,
  );
}

/// Non-destructive editor for one track (keyed by track id).
///
/// * Every change pushes an [EditOp] into the [EditHistory] and the session is
///   saved right away (`track_edits`), redo steps and zoom included, so nothing
///   is lost; the audio file is only written by an explicit "overwrite".
/// * Preview runs its own [JustAudioDeckEngine]. "B" plays the edit through the
///   clip plan the main player uses for live presets, or a rendered WAV when
///   the edit has things clips can't do. "A" plays the original. Switching
///   keeps the musical position.
class EditorController extends Notifier<EditorState> {
  EditorController(this.trackId, {this.createPreview});
  final PlaybackEngine Function()? createPreview;

  final int trackId;
  PlaybackEngine? _preview;
  StreamSubscription<EngineState>? _previewSub;
  Timer? _loopTimer;
  Timer? _liveRender;
  FfmpegCancel? _previewCancel;
  FfmpegCancel? _exportCancel;
  int _viewStartMs = 0, _viewLengthMs = 0;
  Timer? _viewSave;

  EditRepository get _edits => ref.read(editRepositoryProvider);
  EditExporter get _exporter => ref.read(editExporterProvider);

  @override
  EditorState build() {
    ref.onDispose(_onDispose);
    Future.microtask(() async {
      if (!ref.mounted) return;
      try {
        await _load();
      } on Object catch (e) {
        if (ref.mounted) state = state.copyWith(error: '$e');
      }
    });
    return const EditorState();
  }

  Future<void> _onDispose() async {
    _zeroCancel?.cancel();
    _analysisCancel.cancel();
    _liveCancel?.cancel();
    _exportCancel?.cancel();
    _pendingView?.call();
    _viewSave?.cancel();
    _liveRender?.cancel();
    _loopTimer?.cancel();
    _previewCancel?.cancel();
    await _disposePreview();
  }

  Future<PeakCache> _peakCache() async {
    final ff = ref.read(ffmpegRunnerProvider);
    final dir = await getApplicationSupportDirectory();
    return PeakCache(Directory(p.join(dir.path, 'peak_cache')), ff);
  }

  Future<void> _load() async {
    final track = await ref.read(libraryRepositoryProvider).trackById(trackId);
    if (!ref.mounted) return;
    if (track == null) {
      state = state.copyWith(error: l10n.trackNotFound);
      return;
    }
    final stored = await _edits.load(trackId);
    if (!ref.mounted) return;
    final exporter = _exporter;
    AudioAnalysis? analysis;
    String? error;
    try {
      if (exporter.available) analysis = await (await _peakCache()).load(track.uri, cancel: _analysisCancel);
    } on Object catch (e) {
      error = '$e';
    }
    if (!ref.mounted) return;
    // Decoded length is the most reliable duration (tags can be wrong).
    final decoded = analysis?.pyramid.duration;
    final duration = decoded != null && decoded > Duration.zero ? decoded : track.duration;
    if (duration <= Duration.zero) {
      state = state.copyWith(error: error ?? l10n.trackNotFound);
      return;
    }
    final same = stored != null && stored.edl.sourceUri == track.uri;
    final ops = same ? stored.edl.ops : const <EditOp>[];
    final redo = same ? stored.edl.redoOps : const <EditOp>[];
    final history = EditHistory(ops: List.unmodifiable([...ops, ...redo]), cursor: ops.length);
    final timeline = Timeline.fromOps(duration, history.applied);
    _viewStartMs = same ? stored.edl.viewStartMs : 0;
    _viewLengthMs = same ? stored.edl.viewLengthMs : 0;
    final cursorMs = same ? stored.edl.cursorMs : 0;
    state = EditorState(
      track: track,
      sourceDuration: duration,
      history: history,
      timeline: timeline,
      livePreset: same && stored.livePreset,
      analysis: analysis,
      cursor: Duration(milliseconds: cursorMs) > timeline.duration ? Duration.zero : Duration(milliseconds: cursorMs),
      error: exporter.available ? error : l10n.ffmpegIsNotAvailableWaveformAnd,
      restoredViewStart: Duration(milliseconds: _viewStartMs),
      restoredViewLength: Duration(milliseconds: _viewLengthMs),
    );
    if (state.livePreset && !timeline.isLiveCompatible) {
      state = state.copyWith(liveRendering: true);
      _liveJob = _renderLive(_revision);
    }
    if (timeline.segments.any((s) => s.input != null)) await _loadMerged(timeline);
  }

  /// Waveforms for songs merged in an earlier session.
  Future<void> _loadMerged(Timeline t) async {
    final cache = await _peakCache();
    for (final s in t.segments) {
      if (!ref.mounted) return;
      final uri = s.input;
      if (uri == null || state.others.containsKey(uri)) continue;
      try {
        final a = await cache.load(uri, cancel: _analysisCancel);
        if (!ref.mounted) return;
        if (a != null) state = state.copyWith(others: {...state.others, uri: a.pyramid});
      } on Object {
        // The waveform stays flat; the song still exports.
      }
    }
  }

  EditDecisionList _edl({EditorState? snapshot}) {
    final session = snapshot ?? state;
    final hist = session.history;
    return EditDecisionList(
      version: 2,
      sourceUri: session.track!.uri,
      sourceDurationMs: session.sourceDuration.inMilliseconds,
      ops: hist.applied,
      redoOps: hist.ops.sublist(hist.cursor),
      cursorMs: session.cursor.inMilliseconds,
      viewStartMs: _viewStartMs,
      viewLengthMs: _viewLengthMs,
    );
  }

  // ------------------------------------------------------------- editing

  void apply(EditOp op) {
    if (!state.ready) return;
    final t = state.timeline!;
    final next = t.apply(op);
    if (identical(t, next)) return;
    if (op is TrimOp && op.startMs == 0 && op.endMs == t.duration.inMilliseconds) return;
    _setHistory(state.history.push(op), result: next);
  }

  void undo() => _setHistory(state.history.undo());
  void redo() => _setHistory(state.history.redo());

  /// Back to the original; every op stays in history, so "redo" brings the
  /// edits back one by one.
  void resetAll() => _setHistory(EditHistory(ops: state.history.applied, cursor: 0));

  void _setHistory(EditHistory h, {Timeline? result}) {
    if (!state.ready || identical(h, state.history)) return;
    final t = result ?? Timeline.fromOps(state.sourceDuration, h.applied);
    final pos = state.previewPlaying ? currentPosition() : state.cursor;
    final cursor = pos > t.duration ? t.duration : pos;
    state = state.copyWith(
      history: h,
      timeline: t,
      selA: null,
      selB: null,
      loopSelection: false,
      cursor: cursor,
      previewPos: cursor,
      previewPlaying: false,
    );
    unawaited(_persist());
    _loaded = false;
    if (_wanted) unawaited(_reloadPreview());
  }

  Future<void> _writes = Future.value();
  bool _saveFailed = false;
  Future<void> Function()? _pendingView;
  FfmpegCancel? _liveCancel;
  Future<void>? _liveJob;
  int _revision = 0;
  final _analysisCancel = FfmpegCancel();
  Completer<void>? _busyDone;
  bool _committing = false;
  bool get canCancel => !_committing;

  Future<void> _queueSave() {
    final repo = _edits, edl = _edl(), live = state.livePreset;
    _viewSave?.cancel();
    _pendingView = null;
    return _writes = _writes.then((_) async {
      try {
        await repo.save(trackId, edl, livePreset: live);
        _saveFailed = false;
      } on Object catch (e) {
        _saveFailed = true;
        if (ref.mounted) state = state.copyWith(error: '$e');
      }
    });
  }

  Future<bool> prepareExit() async {
    if (canCancel) cancelExport();
    await _busyDone?.future;
    if (!ref.mounted) return true;
    if (_wanted) await togglePreview();
    await _operations;
    if (!ref.mounted) return true;
    if (_pendingView != null || _saveFailed) await _queueSave();
    await _writes;
    if (!ref.mounted) return true;
    if (_saveFailed) return false;
    if (state.liveRendering) {
      // An explicit exit cancellation disables the unfinished preset only.
      await setLivePreset(false);
    }
    await _liveJob;
    return !_saveFailed;
  }

  Future<void> _persist() async {
    final rev = ++_revision;
    _liveRender?.cancel();
    _liveCancel?.cancel();
    _liveJob = null;
    final live = state.livePreset;
    state = state.copyWith(liveRendering: live && !state.timeline!.isLiveCompatible);
    await _queueSave();
    if (!ref.mounted || rev != _revision || _saveFailed) return;
    if (live) {
      if (state.timeline!.isLiveCompatible) {
        await _refreshMainPlayer();
      } else {
        _liveRender = Timer(const Duration(milliseconds: 600), () {
          _liveJob = _renderLive(rev);
        });
      }
    }
  }

  Future<void> _refreshMainPlayer() async {
    final main = ref.read(playerControllerProvider);
    if (main.current?.id == trackId) await main.reloadCurrent();
  }

  Future<void> _renderLive(int rev) async {
    if (!ref.mounted || rev != _revision || !state.livePreset) return;
    final edl = _edl();
    final cancel = _liveCancel = FfmpegCancel();
    try {
      final path = EditRepository.renderPath(trackId, edl);
      if (path == null) throw ExportException(l10n.edNothingToDo);
      await _exporter.renderWav(edl, path, cancel: cancel);
      if (cancel.isCancelled || !ref.mounted || rev != _revision) return;
      await _refreshMainPlayer();
      await _dropOldRenders(path, cancel);
    } on Object catch (e) {
      if (!ref.mounted || rev != _revision || cancel.isCancelled) return;
      state = state.copyWith(livePreset: false, error: '$e');
      await _queueSave();
    } finally {
      if (ref.mounted && rev == _revision) state = state.copyWith(liveRendering: false);
    }
  }

  Future<void> _dropOldRenders(String keep, FfmpegCancel cancel) async {
    final dir = Directory(p.dirname(keep));
    try {
      await for (final f in dir.list()) {
        if (cancel.isCancelled || !ref.mounted) return;
        if (f is File && p.basename(f.path).startsWith('$trackId-') && f.path != keep && !f.path.endsWith('.part.wav')) {
          await f.delete();
        }
      }
    } on FileSystemException {
      // A deck may still hold the previous file. Retry on the next render.
    }
  }

  Future<void> setLivePreset(bool on) async {
    state = state.copyWith(livePreset: on);
    await _persist();
    if (ref.mounted && !on && !state.livePreset) await _refreshMainPlayer();
  }

  void setSelection(Duration? a, Duration? b) {
    state = state.copyWith(selA: a, selB: b, loopSelection: a != null && b != null && state.loopSelection);
    _syncLoopTimer();
  }

  void selectAll() => setSelection(Duration.zero, state.timeline?.duration);
  void setCursor(Duration t) {
    state = state.copyWith(cursor: t);
    _saveSessionSoon();
  }

  void setView(Duration start, Duration length) {
    _viewStartMs = start.inMilliseconds;
    _viewLengthMs = length.inMilliseconds;
    _saveSessionSoon();
  }

  void _saveSessionSoon() {
    if (!state.ready) return;
    _viewSave?.cancel();
    final repo = _edits, snapshot = state;
    _pendingView = () =>
        _writes = _writes.then((_) => repo.save(trackId, _edl(snapshot: snapshot), livePreset: snapshot.livePreset)).catchError((Object e) {
          _saveFailed = true;
          if (ref.mounted) state = state.copyWith(error: '$e');
        });
    _viewSave = Timer(const Duration(milliseconds: 500), () {
      unawaited(_queueSave());
    });
  }

  void toggleSnapBeats() => state = state.copyWith(snapBeats: !state.snapBeats);
  void toggleSnapSilence() => state = state.copyWith(snapSilence: !state.snapSilence);
  void toggleSnapZero() => state = state.copyWith(snapZero: !state.snapZero);
  void toggleFollow() => state = state.copyWith(followPlayhead: !state.followPlayhead);

  /// Moves the selection's edges onto the nearest zero crossings, so cuts don't
  /// click. Runs after a drag ends: it reads a few milliseconds of the file.
  Future<void> refineSelection() async {
    _zeroCancel?.cancel();
    final cancel = _zeroCancel = FfmpegCancel();
    if (!state.snapZero || !state.hasSelection || !_exporter.available) return;
    final a = state.selA!, b = state.selB!;
    final na = await _zeroNear(a, cancel);
    if (!ref.mounted || cancel.isCancelled) return;
    final nb = await _zeroNear(b, cancel);
    if (!ref.mounted || cancel.isCancelled) return;
    if (state.selA == a && state.selB == b && (na - nb).abs() >= minSegment) setSelection(na, nb);
  }

  FfmpegCancel? _zeroCancel;
  Future<Duration> _zeroNear(Duration t, FfmpegCancel cancel) async {
    final tl = state.timeline!;
    final (i, src) = tl.locate(t);
    final s = tl.segments[i];
    if (s.silent || tl.segmentStarts.contains(t) || t == tl.duration) return t;
    final zero = await _exporter.nearestZero(s.input ?? state.track!.uri, src, cancel: cancel);
    final deltaUs = (zero - src).inMicroseconds * (s.reverse ? -1 : 1);
    final result = t + Duration(microseconds: (deltaUs / s.speed).round());
    return result < Duration.zero || result > tl.duration ? t : result;
  }

  // --------------------------------------------------------- quick tools

  SegmentPeak get _peak => peakReader(state.pyramid, state.others);

  /// Returns false when there was nothing to do.
  bool autoTrim() {
    final op = autoTrimOp(state.timeline!, _peak);
    if (op == null) return false;
    apply(op);
    return true;
  }

  bool removeSilence() {
    final op = removeSilenceOp(state.timeline!, _peak);
    if (op == null) return false;
    apply(op);
    return true;
  }

  bool normalize() {
    final db = normalizeGainDb(state.timeline!, _peak);
    if (db == null) return false;
    apply(EditOp.masterGain(db: state.timeline!.masterGainDb + db));
    return true;
  }

  /// Adds songs at the end of the edit.
  Future<void> merge(List<Track> tracks) async {
    await _busy<void>(l10n.readingWaveform, (progress, cancel) async {
      final cache = await _peakCache();
      for (final t in tracks) {
        AudioAnalysis? a;
        try {
          a = await cache.load(t.uri, cancel: cancel);
        } on Object {
          a = null;
        }
        if (!ref.mounted || cancel.isCancelled) return;
        final len = a?.pyramid.duration ?? t.duration;
        if (len <= Duration.zero) continue;
        if (a != null) state = state.copyWith(others: {...state.others, t.uri: a.pyramid});
        apply(EditOp.merge(uri: t.uri, durationMs: len.inMilliseconds));
      }
    });
  }

  // ------------------------------------------------------------- preview

  bool get _needsRender => state.previewB && !state.timeline!.isLiveCompatible;

  bool _wanted = false, _loaded = false, _switching = false;
  int _request = 0;
  Future<void> _operations = Future.value();
  PlayerController? _main;
  int? _resumeRevision;
  int? _resumeTrack;
  StreamSubscription<EngineState>? _mainSub;
  StreamSubscription<EngineEvent>? _events;
  Directory? _previewDir;
  bool _valid(int id) => ref.mounted && id == _request;

  Future<PlaybackEngine> _engine() async {
    if (_preview != null) return _preview!;
    final engine = _preview =
        createPreview?.call() ??
        JustAudioDeckEngine(
          sources: ref.read(trackSourcesProvider),
          effects: ref.read(audioEffectsProvider),
          ownsEffects: false,
          planFor: (_) async => ref.mounted && state.previewB && !_needsRender ? state.timeline!.toPlan() : PlaybackPlan.plain,
        );
    if (createPreview == null) {
      final eq = ref.read(eqControllerProvider).settings;
      await engine.setPreampDb(eq.enabled ? eq.preampDb : 0);
      if (ref.mounted) await engine.setVolume(ref.read(playerControllerProvider).volume);
    }
    if (!ref.mounted) return engine;
    _events = engine.events.listen((event) {
      if (!ref.mounted || _switching || !_wanted) return;
      if (event == EngineEvent.failed) {
        state = state.copyWith(error: '${engine.lastError}');
        _loaded = false;
        unawaited(togglePreview());
      } else if (event == EngineEvent.ended) {
        if (state.hasSelection && state.loopSelection) {
          _loaded = false;
          state = state.copyWith(cursor: state.selStart);
          unawaited(_reloadPreview());
        } else {
          _wanted = false;
          state = state.copyWith(previewPlaying: false, cursor: state.hasSelection ? state.selStart : Duration.zero);
          _syncLoopTimer();
          _saveSessionSoon();
        }
      }
    });
    _previewSub = engine.stateStream.listen((s) {
      if (!ref.mounted || _switching || !_wanted || !s.playing) return;
      final pos = state.previewB ? s.position : _originalPosition(s.position);
      state = state.copyWith(previewPlaying: true, previewPos: pos, previewAt: DateTime.now());
      _syncLoopTimer();
    });
    return engine;
  }

  Duration _originalPosition(Duration src) {
    final t = state.timeline!;
    // Keep the selected occurrence when comparing a duplicated passage.
    final i = t.locate(state.previewPos).$1;
    final seg = t.segments[i];
    if (!seg.silent && seg.input == null && src >= seg.sourceStart && src <= seg.sourceEnd) {
      return t.segmentStarts[i] + seg.outputAt(src);
    }
    return t.sourceToOutput(src);
  }

  Duration _toEngine(Duration out) => state.previewB ? out : state.timeline!.outputToSource(out);

  Future<Track?> _previewTrack(int id) async {
    final track = state.track!;
    if (!_needsRender) return track;
    final cancel = _previewCancel = FfmpegCancel();
    final edl = _edl();
    state = state.copyWith(previewRendering: true);
    try {
      _previewDir ??= await (await getTemporaryDirectory()).createTemp('prism_preview_');
      if (!_valid(id)) return null;
      final name = EditRepository.renderPath(trackId, edl);
      final path = p.join(_previewDir!.path, p.basename(name ?? '$trackId-$id.wav'));
      await _exporter.renderWav(edl, path, cancel: cancel);
      await _dropOldRenders(path, cancel);
      if (!_valid(id)) return null;
      return track.copyWith(uri: path, durationMs: state.timeline!.duration.inMilliseconds);
    } finally {
      if (_valid(id)) state = state.copyWith(previewRendering: false);
    }
  }

  Future<void> togglePreview() async {
    if (!state.ready) return;
    _wanted = !_wanted;
    var start = state.previewPlaying ? currentPosition() : state.cursor;
    if (_wanted) {
      if (state.hasSelection && (start < state.selStart || start >= state.selEnd)) start = state.selStart;
      if (start >= state.timeline!.duration) start = Duration.zero;
    }
    state = state.copyWith(cursor: start, previewPos: start, previewPlaying: false);
    _saveSessionSoon();
    await _reloadPreview();
  }

  Future<void> setPreviewB(bool b) async {
    if (b == state.previewB || !state.ready) return;
    final pos = state.previewPlaying ? currentPosition() : state.cursor;
    state = state.copyWith(previewB: b, cursor: pos, previewPos: pos, previewPlaying: false);
    _loaded = false;
    _saveSessionSoon();
    await _reloadPreview();
  }

  Future<void> seekPreview(Duration out) async {
    if (!state.ready) return;
    state = state.copyWith(cursor: out, previewPos: out, previewAt: DateTime.now());
    _saveSessionSoon();
    if (_wanted) await _reloadPreview(seekOnly: true);
  }

  // Serialise native deck operations. Only the newest request may start sound.
  Future<void> _reloadPreview({bool seekOnly = false}) {
    final id = ++_request;
    _previewCancel?.cancel();
    _loopTimer?.cancel();
    _loopTimer = null;
    _switching = true;
    if (state.previewRendering) state = state.copyWith(previewRendering: false);
    return _operations = _operations.then((_) async {
      if (!_valid(id)) return;
      try {
        if (!_wanted) {
          await _preview?.pause();
          return;
        }
        final main = ref.read(playerControllerProvider);
        _main = main;
        _mainSub ??= main.stateStream.listen((event) {
          if (ref.mounted && event.playing && main.state.playing) {
            _resumeRevision = null;
            if (_wanted) unawaited(togglePreview());
          }
        });
        if (main.state.playing) {
          _resumeTrack = main.current?.id;
          final paused = main.local.pause();
          _resumeRevision = main.transportRevision;
          await paused;
        }
        if (!_valid(id)) return;
        final engine = await _engine();
        if (!_valid(id)) return;
        if (!_loaded) {
          await engine.pause();
          if (!_valid(id)) return;
          final track = await _previewTrack(id);
          if (track == null || !_valid(id)) return;
          await engine.load(track, position: _toEngine(state.cursor), play: false);
          if (!_valid(id)) return;
          if (engine.lastError != null && engine.state.status == EngineStatus.idle) throw engine.lastError!;
          _loaded = true;
        } else {
          await engine.seek(_toEngine(state.cursor));
        }
        if (!_valid(id)) return;
        if (main.state.playing) {
          _wanted = false;
          return;
        }
        if (!seekOnly || !engine.state.playing) await engine.play();
        if (!_valid(id)) return;
        state = state.copyWith(previewPos: state.cursor, previewPlaying: true, previewAt: DateTime.now());
      } on Object catch (e) {
        if (_valid(id)) {
          _wanted = false;
          _loaded = false;
          state = state.copyWith(previewPlaying: false, error: '$e');
          await _preview?.pause();
        }
      } finally {
        if (_valid(id)) {
          _switching = false;
          _syncLoopTimer();
        }
      }
    });
  }

  Duration currentPosition() {
    if (!state.previewPlaying || state.previewAt == null) return state.previewPos;
    final moved = DateTime.now().difference(state.previewAt!);
    if (!state.previewB) return _originalPosition((_preview?.state.position ?? Duration.zero) + moved);
    final t = state.previewPos + moved;
    return t > state.timeline!.duration ? state.timeline!.duration : t;
  }

  void toggleLoop() {
    if (!state.hasSelection) return;
    state = state.copyWith(loopSelection: !state.loopSelection);
    _syncLoopTimer();
  }

  void _syncLoopTimer() {
    if (!state.hasSelection || !state.previewPlaying || _switching) {
      _loopTimer?.cancel();
      _loopTimer = null;
    } else {
      _loopTimer ??= Timer.periodic(const Duration(milliseconds: 20), (_) {
        if (!ref.mounted || !state.hasSelection || !_wanted) return;
        final pos = currentPosition();
        if (pos >= state.selEnd || pos < state.selStart - const Duration(milliseconds: 100)) {
          if (state.loopSelection) {
            unawaited(seekPreview(state.selStart));
          } else {
            unawaited(togglePreview());
            if (ref.mounted && state.hasSelection) setCursor(state.selStart);
          }
        }
      });
    }
  }

  Future<void> _disposePreview({bool resume = true}) async {
    ++_request;
    _wanted = false;
    _loaded = false;
    _previewCancel?.cancel();
    _loopTimer?.cancel();
    _loopTimer = null;
    await _operations;
    await _mainSub?.cancel();
    _mainSub = null;
    await _previewSub?.cancel();
    await _events?.cancel();
    final engine = _preview;
    _preview = null;
    final main = _main;
    try {
      await engine?.dispose();
      if (engine != null) await main?.reapplyEffects();
      if (resume && main != null && _resumeRevision == main.transportRevision && _resumeTrack == main.current?.id && !main.state.playing) {
        await main.local.play();
      }
    } finally {
      _resumeRevision = null;
      try {
        await _previewDir?.delete(recursive: true);
      } on FileSystemException {
        /* OS cache cleanup */
      }
      _previewDir = null;
    }
  }

  // ---- export

  List<String> _eqFilters(bool on) {
    if (!on) return const [];
    final EqSettings eq = ref.read(eqControllerProvider).settings;
    if (!eq.enabled) return const [];
    return eqExportFilters(
      frequencies: eqBandFrequencies,
      gainsDb: eq.gainsDb,
      q: eqBandQ,
      bassDb: eq.bassBoostDb,
      bassFrequency: bassBoostFrequency,
      bassQ: bassShelfQ,
      preampDb: eq.preampDb,
    );
  }

  void cancelExport() {
    if (canCancel) _exportCancel?.cancel();
  }

  Future<String?> saveAsNewTrack(ExportFormat format, ExportSettings settings) => _busy(
    l10n.savingNewTrack,
    (onProgress, cancel) => _exporter.saveAsNewTrack(
      state.track!,
      _edl(),
      format,
      onCommit: () {
        _committing = true;
        if (ref.mounted) state = state.copyWith(busy: l10n.edFinalizing, progress: null);
      },
      settings: settings,
      globalFilters: _eqFilters(settings.applyGlobalEq),
      onProgress: onProgress,
      cancel: cancel,
    ),
  );

  Future<String?> exportToPath(String path, ExportFormat format, ExportSettings settings) => _busy(
    l10n.exporting,
    (progress, cancel) => _exporter.renderNewFile(
      state.track!,
      _edl(),
      format,
      path,
      settings: settings,
      globalFilters: _eqFilters(settings.applyGlobalEq),
      onProgress: progress,
      cancel: cancel,
    ),
  );

  Future<(String, Uint8List)?> renderForFile(ExportFormat format, ExportSettings settings) =>
      _busy(l10n.exporting, (onProgress, cancel) async {
        final (name, bytes) = await _exporter.renderToBytes(
          state.track!,
          _edl(),
          format,
          settings: settings,
          globalFilters: _eqFilters(settings.applyGlobalEq),
          onProgress: onProgress,
          cancel: cancel,
        );
        return (name, bytes);
      });

  /// Writes over the song's file (backup first) and clears the edit, which is
  /// now part of the file. Returns the backup's path.
  Future<String?> overwriteOriginal(ExportSettings settings) => _busy(l10n.exporting, (onProgress, cancel) async {
    // Windows won't replace a file that is open.
    final player = ref.read(playerControllerProvider);
    final repo = _edits, exporter = _exporter, track = state.track!, edl = _edl();
    final filters = _eqFilters(settings.applyGlobalEq);
    final cache = await _peakCache();
    if (!ref.mounted || cancel.isCancelled) throw const ExportCancelled();
    if (player.current?.id == trackId) await player.local.pause();
    await _disposePreview(resume: player.current?.id != trackId);
    if (!ref.mounted || cancel.isCancelled) throw const ExportCancelled();
    state = state.copyWith(previewPlaying: false, previewRendering: false);
    await _writes;
    final dir = await getApplicationSupportDirectory();
    final backup = await exporter.overwriteWithBackup(
      track,
      edl,
      Directory(p.join(dir.path, 'tag-backups')),
      settings: settings,
      globalFilters: filters,
      onProgress: onProgress,
      cancel: cancel,
      onCommit: () {
        _committing = true;
        _revision++;
        _liveRender?.cancel();
        _liveCancel?.cancel();
        _viewSave?.cancel();
        _pendingView = null;
        if (ref.mounted) state = state.copyWith(busy: l10n.edFinalizing, progress: null);
      },
    );
    await _writes;
    await repo.delete(trackId);
    if (!ref.mounted) return backup;
    _viewStartMs = _viewLengthMs = 0;
    final len = state.timeline!.duration;
    state = EditorState(track: track, sourceDuration: len, timeline: Timeline.initial(len), busy: l10n.edFinalizing);
    try {
      final fresh = await cache.load(track.uri, cancel: _analysisCancel);
      if (ref.mounted && fresh != null) {
        final duration = fresh.pyramid.duration;
        state = state.copyWith(analysis: fresh, sourceDuration: duration, timeline: Timeline.initial(duration));
      }
    } on Object catch (e) {
      if (ref.mounted) state = state.copyWith(error: '$e');
    }
    return backup;
  });

  /// The selection (or the whole edit) as a file for a ringtone: Android sets
  /// it right away if allowed; returns the rendered path. Null = no permission
  /// yet (the system screen was opened) or cancelled.
  Future<String?> makeRingtone() => _busy(l10n.edMakingRingtone, (onProgress, cancel) async {
    final s = state;
    final ops = s.hasSelection ? ringtoneOps(s.selStart, s.selEnd) : const <EditOp>[];
    final edl = EditDecisionList(
      sourceUri: s.track!.uri,
      sourceDurationMs: s.sourceDuration.inMilliseconds,
      ops: [...s.history.applied, ...ops],
    );
    final exporter = _exporter;
    final dir = await getTemporaryDirectory();
    final path = p.join(dir.path, 'prism_ringtone_$trackId.m4a');
    await exporter.render(
      edl,
      path,
      ExportFormat.m4a,
      settings: const ExportSettings(keepMetadata: false, removeCover: true),
      onProgress: onProgress,
      cancel: cancel,
    );
    return path;
  });

  Future<T?> _busy<T>(String label, Future<T> Function(void Function(double), FfmpegCancel) work) async {
    if (state.busy != null || !state.ready) return null;
    final cancel = FfmpegCancel();
    _busyDone = Completer<void>();
    _exportCancel = cancel;
    state = state.copyWith(busy: label, progress: null);
    try {
      return await work((p) {
        if (ref.mounted) state = state.copyWith(progress: p);
      }, cancel);
    } on ExportCancelled {
      return null;
    } finally {
      _committing = false;
      _busyDone?.complete();
      _busyDone = null;
      _exportCancel = null;
      if (ref.mounted) state = state.copyWith(busy: null, progress: null);
    }
  }
}

final editorControllerProvider = NotifierProvider.autoDispose.family<EditorController, EditorState, int>(EditorController.new);
