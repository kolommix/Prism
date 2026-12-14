import 'dart:io';

import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/motion/smooth_scroll.dart';
import '../../../core/motion/spring_button.dart';
import '../../../core/theme/prism_theme_extensions.dart';
import '../../../core/widgets/glass.dart';
import '../../../l10n/l10n.dart';
import '../../library/application/library_providers.dart';
import '../../library/domain/track.dart';
import '../../player/presentation/widgets/waveform_seek_bar.dart';
import '../application/editor_controller.dart';
import '../domain/edit_decision_list.dart';
import 'edit_waveform.dart';
import 'export_dialog.dart';
import 'segment_panels.dart';

/// Non-destructive audio editor for one track.
class EditorPage extends ConsumerStatefulWidget {
  const EditorPage({super.key, required this.trackId});
  final int trackId;

  @override
  ConsumerState<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends ConsumerState<EditorPage> {
  WaveView? _view;
  bool _leaving = false;

  Future<bool> _confirm(String title) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.edStay)),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.edExit)),
          ],
        ),
      ) ??
      false;

  Future<void> _exit() async {
    if (_leaving || ModalRoute.of(context)?.isCurrent == false) return;
    _leaving = true;
    try {
      final ctrl = _ctrl;
      if (((_s.busy != null && ctrl.canCancel) || _s.liveRendering) &&
          !await _confirm(_s.liveRendering ? l10n.edAbortLive : l10n.edAbort)) {
        return;
      }
      if (!mounted) return;
      if (!await ctrl.prepareExit() && mounted && !await _confirm(l10n.edSaveError)) return;
      if (!mounted) return;
      final nav = Navigator.of(context, rootNavigator: true);
      if (nav.canPop()) {
        nav.pop();
      } else {
        context.go(Routes.library);
      }
    } finally {
      _leaving = false;
    }
  }

  Widget _shell(EditorState s, Widget body) {
    final compact = MediaQuery.sizeOf(context).width < 540;
    final text = Theme.of(context).textTheme;
    final track = s.track;
    final enabled = s.ready && s.busy == null;
    void export() => showExportDialog(context, _ctrl, s);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _exit();
      },
      child: CallbackShortcuts(
        bindings: {if (enabled) ..._shortcuts, const SingleActivator(LogicalKeyboardKey.escape): _exit},
        child: Focus(
          autofocus: true,
          child: Scaffold(
            appBar: AppBar(
              leading: IconButton(
                key: const Key('editor-exit'),
                tooltip: l10n.edExit,
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: _exit,
              ),
              titleSpacing: 0,
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(track?.title ?? l10n.editor, style: text.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                  if (track != null) Text(track.displayArtist, style: text.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                ],
              ),
              actions: [
                if (s.ready) ...[
                  if (!compact)
                    Tooltip(
                      message: l10n.edAutosave,
                      child: const Padding(padding: EdgeInsets.symmetric(horizontal: 12), child: Icon(Icons.history_rounded, size: 19)),
                    ),
                  IconButton(
                    tooltip: l10n.undoCtrlZ,
                    icon: const Icon(Icons.undo_rounded),
                    onPressed: enabled && s.history.canUndo ? _ctrl.undo : null,
                  ),
                  IconButton(
                    tooltip: l10n.redoCtrlY,
                    icon: const Icon(Icons.redo_rounded),
                    onPressed: enabled && s.history.canRedo ? _ctrl.redo : null,
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 10, left: 4),
                    child: compact
                        ? IconButton.filled(
                            tooltip: l10n.edExport,
                            onPressed: enabled ? export : null,
                            icon: const Icon(Icons.ios_share_rounded, size: 20),
                          )
                        : FilledButton.icon(
                            icon: const Icon(Icons.ios_share_rounded, size: 18),
                            label: Text(l10n.edExport),
                            onPressed: enabled ? export : null,
                          ),
                  ),
                ],
              ],
            ),
            body: SafeArea(top: false, child: body),
          ),
        ),
      ),
    );
  }

  EditorController get _ctrl => ref.read(editorControllerProvider(widget.trackId).notifier);
  EditorState get _s => ref.read(editorControllerProvider(widget.trackId));

  void _snack(String msg) {
    if (mounted) ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(msg)));
  }

  void _setView(WaveView v) {
    if (_view == v) return;
    setState(() => _view = v);
    _ctrl.setView(v.start, v.length);
  }

  WaveView _viewOf(EditorState s) {
    final total = s.timeline!.duration;
    final stored =
        _view ?? (s.restoredViewLength > Duration.zero ? WaveView(start: s.restoredViewStart, length: s.restoredViewLength) : null);
    return (stored ?? WaveView(start: Duration.zero, length: total)).clampTo(total);
  }

  void _zoomBy(double factor) {
    final s = _s;
    if (!s.ready) return;
    final v = _viewOf(s);
    final center = s.previewPlaying ? _ctrl.currentPosition() : s.cursor;
    final len = Duration(microseconds: (v.length.inMicroseconds / factor).round());
    _setView(WaveView(start: center - len ~/ 2, length: len).clampTo(s.timeline!.duration));
  }

  void _zoomToFit() {
    final s = _s;
    if (s.ready) _setView(WaveView(start: Duration.zero, length: s.timeline!.duration));
  }

  void _nudge(int ms) {
    final s = _s;
    if (!s.ready) return;
    final total = s.timeline!.duration;
    final t = (s.previewPlaying ? _ctrl.currentPosition() : s.cursor) + Duration(milliseconds: ms);
    _ctrl.seekPreview(t < Duration.zero ? Duration.zero : (t > total ? total : t));
  }

  /// Keeps the playing position on screen by turning the page.
  void _follow(EditorState s, WaveView v) {
    if (!s.previewPlaying || !s.followPlayhead || s.busy != null) return;
    final pos = s.previewPos;
    if (v.length >= s.timeline!.duration || v.end == s.timeline!.duration && pos >= v.start) return;
    if (pos < v.start || pos > v.start + v.length * 0.92) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _setView(WaveView(start: pos - v.length ~/ 10, length: v.length).clampTo(s.timeline!.duration));
      });
    }
  }

  void _withSelection(void Function(int a, int b) run) {
    final s = _s;
    if (!s.hasSelection) return _snack(l10n.dragOnTheWaveformToSelect);
    run(s.selStart.inMilliseconds, s.selEnd.inMilliseconds);
  }

  void _splitHere() {
    final s = _s;
    if (s.canSplit) _ctrl.apply(EditOp.split(atMs: s.cursor.inMilliseconds));
  }

  Future<void> _askLoop() async {
    if (!_s.hasSelection) return _snack(l10n.dragOnTheWaveformToSelect);
    final v = await askValue(context, l10n.edLoopTitle, 2, 16, 2, (v) => l10n.nTimes(v.round()), divisions: 14);
    if (mounted && v != null) _withSelection((a, b) => _ctrl.apply(EditOp.loop(startMs: a, endMs: b, times: v.round())));
  }

  Future<void> _askMerge() async {
    final picked = await showDialog<List<Track>>(
      context: context,
      builder: (_) => _MergeDialog(excludeId: widget.trackId),
    );
    if (mounted && picked != null && picked.isNotEmpty) await _ctrl.merge(picked);
  }

  Future<void> _ringtone() async {
    try {
      if (RingtoneService.supported && await RingtoneService.needsPermission()) {
        await RingtoneService.openPermission();
        _snack(l10n.edRingtoneAllow);
        return;
      }
      if (!mounted) return;
      final path = await _ctrl.makeRingtone();
      if (path == null || !mounted) return;
      if (RingtoneService.supported) {
        await RingtoneService.set(path, _s.track!.title);
        _snack(l10n.edRingtoneDone);
      } else {
        final uri = await FilePicker.saveFile(
          fileName: '${_s.track!.title} (ringtone).m4a',
          bytes: await File(path).readAsBytes(),
          dialogTitle: l10n.edRingtoneSave,
          mimeType: 'audio/mp4',
        );
        if (uri != null) _snack(l10n.exported);
      }
    } on Object catch (e) {
      _snack(l10n.exportFailed(e));
    }
  }

  void _quick(bool done) {
    if (!done) _snack(l10n.edNothingToDo);
  }

  Future<void> _askLoudness() async {
    final current = _s.timeline?.loudnessLufs;
    final v = await askValue(context, l10n.edLoudnessTitle, -30, -8, current ?? -14, (v) => '${fmtNum(v, 0)} LUFS', divisions: 22);
    if (mounted && v != null) _ctrl.apply(EditOp.loudness(lufs: v.roundToDouble()));
  }

  Map<ShortcutActivator, VoidCallback> get _shortcuts => {
    const SingleActivator(LogicalKeyboardKey.keyZ, control: true): _ctrl.undo,
    const SingleActivator(LogicalKeyboardKey.keyY, control: true): _ctrl.redo,
    const SingleActivator(LogicalKeyboardKey.keyZ, control: true, shift: true): _ctrl.redo,
    const SingleActivator(LogicalKeyboardKey.space): _ctrl.togglePreview,
    const SingleActivator(LogicalKeyboardKey.keyS): _splitHere,
    const SingleActivator(LogicalKeyboardKey.delete): () => _withSelection((a, b) => _ctrl.apply(EditOp.cut(startMs: a, endMs: b))),
    const SingleActivator(LogicalKeyboardKey.delete, shift: true): () =>
        _withSelection((a, b) => _ctrl.apply(EditOp.silence(startMs: a, endMs: b))),
    const SingleActivator(LogicalKeyboardKey.keyT): () => _withSelection((a, b) => _ctrl.apply(EditOp.trim(startMs: a, endMs: b))),
    const SingleActivator(LogicalKeyboardKey.keyD, control: true): () =>
        _withSelection((a, b) => _ctrl.apply(EditOp.duplicate(startMs: a, endMs: b))),
    const SingleActivator(LogicalKeyboardKey.keyA, control: true): _ctrl.selectAll,
    const SingleActivator(LogicalKeyboardKey.keyR): () => _withSelection((a, b) => _ctrl.apply(EditOp.reverse(startMs: a, endMs: b))),
    const SingleActivator(LogicalKeyboardKey.keyL): _ctrl.toggleLoop,
    const SingleActivator(LogicalKeyboardKey.keyB): () => _ctrl.setPreviewB(!_s.previewB),
    const SingleActivator(LogicalKeyboardKey.escape, shift: true): () => _ctrl.setSelection(null, null),
    const SingleActivator(LogicalKeyboardKey.equal, shift: true): () => _zoomBy(1.5),
    const SingleActivator(LogicalKeyboardKey.equal): () => _zoomBy(1.5),
    const SingleActivator(LogicalKeyboardKey.minus): () => _zoomBy(1 / 1.5),
    const SingleActivator(LogicalKeyboardKey.digit0): _zoomToFit,
    const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _nudge(-1000),
    const SingleActivator(LogicalKeyboardKey.arrowRight): () => _nudge(1000),
    const SingleActivator(LogicalKeyboardKey.arrowLeft, shift: true): () => _nudge(-50),
    const SingleActivator(LogicalKeyboardKey.arrowRight, shift: true): () => _nudge(50),
    const SingleActivator(LogicalKeyboardKey.home): () => _ctrl.seekPreview(Duration.zero),
    const SingleActivator(LogicalKeyboardKey.end): () => _ctrl.seekPreview(_s.timeline?.duration ?? Duration.zero),
    const SingleActivator(LogicalKeyboardKey.keyE, control: true): () => showExportDialog(context, _ctrl, _s),
  };

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(editorControllerProvider(widget.trackId));
    final text = Theme.of(context).textTheme;
    final t = s.timeline;

    if (!s.ready || t == null) {
      return _shell(
        s,
        Center(
          child: s.error != null
              ? Text(s.error!)
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [const CircularProgressIndicator(), const SizedBox(height: 12), Text(l10n.readingWaveform)],
                ),
        ),
      );
    }

    ref.listen(editorControllerProvider(widget.trackId).select((s) => s.error), (_, e) {
      if (e != null) _snack(e);
    });
    ref.listen(editorControllerProvider(widget.trackId).select((s) => s.sourceDuration), (_, next) {
      _view = null;
    });
    final view = _viewOf(s);
    _follow(s, view);
    final zoom = t.duration.inMicroseconds / view.length.inMicroseconds;

    final waveColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 32,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  s.previewRendering
                      ? l10n.edRenderingPreview
                      : s.liveRendering
                      ? l10n.edRenderingPreset
                      : s.hasSelection
                      ? l10n.selection(editTime(s.selStart), editTime(s.selEnd))
                      : l10n.editedVsOriginal(formatDuration(t.duration), formatDuration(s.sourceDuration)),
                  style: text.labelMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (s.hasSelection) Text(editTime(s.selEnd - s.selStart), style: text.labelMedium?.copyWith(color: context.look.led)),
              if (s.hasSelection)
                IconButton(
                  tooltip: l10n.edClear,
                  padding: EdgeInsets.zero,
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => _ctrl.setSelection(null, null),
                ),
              if (s.error != null)
                IconButton(
                  tooltip: s.error,
                  padding: EdgeInsets.zero,
                  icon: Icon(Icons.error_outline, color: Theme.of(context).colorScheme.error, size: 19),
                  onPressed: () => _snack(s.error!),
                ),
            ],
          ),
        ),
        Expanded(
          child: GlassPanel(
            padding: const EdgeInsets.all(8),
            child: EditWaveform(
              timeline: t,
              pyramid: s.pyramid,
              others: s.others,
              view: view,
              onViewChanged: _setView,
              selection: s.selA == null || s.selB == null ? null : (s.selA!, s.selB!),
              onSelection: _ctrl.setSelection,
              onSelectionEnd: _ctrl.refineSelection,
              cursor: s.cursor,
              onCursor: _ctrl.seekPreview,
              snapPoints: s.snapPoints,
              position: _ctrl.currentPosition,
              playing: s.previewPlaying,
              beats: s.snapBeats && s.analysis != null ? [for (final b in s.analysis!.beats) t.sourceToOutput(b)] : const [],
            ),
          ),
        ),
        const SizedBox(height: 6),
        if (zoom > 1.001) WaveOverview(timeline: t, pyramid: s.pyramid, others: s.others, view: view, onViewChanged: _setView),
        const SizedBox(height: 6),
        if (t.segments.length > 1)
          SegmentLane(
            timeline: t,
            cursor: s.cursor,
            selection: s.hasSelection ? (s.selStart, s.selEnd) : null,
            onSelect: (a, b) {
              _ctrl.setSelection(a, b);
              _ctrl.seekPreview(a);
            },
            onMove: (from, to) => _ctrl.apply(EditOp.move(from: from, to: to)),
          ),
        const SizedBox(height: 6),
        _PreviewBar(nudge: _nudge, state: s, ctrl: _ctrl, zoom: zoom, onZoom: _zoomBy, onFit: _zoomToFit),
      ],
    );

    final tools = _tools(s);

    return _shell(
      s,
      Stack(
        children: [
          LayoutBuilder(
            builder: (context, c) {
              final wide = c.maxWidth >= 900 || (c.maxWidth >= 680 && c.maxHeight < 480);
              if (wide) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: _workspace(waveColumn, c.maxHeight - 20)),
                      const SizedBox(width: 12),
                      SizedBox(width: c.maxWidth >= 900 ? 328 : 290, child: tools),
                    ],
                  ),
                );
              }
              final short = c.maxHeight < 550;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 6, child: _workspace(waveColumn, short ? c.maxHeight - 52 : c.maxHeight * .6)),
                    const SizedBox(height: 4),
                    if (short)
                      FilledButton.tonalIcon(
                        icon: const Icon(Icons.tune),
                        label: Text(l10n.edTools),
                        onPressed: () => showModalBottomSheet<void>(
                          context: context,
                          isScrollControlled: true,
                          useSafeArea: true,
                          builder: (_) => FractionallySizedBox(
                            heightFactor: .9,
                            child: _SheetTools(id: widget.trackId, builder: (s) => _tools(s)),
                          ),
                        ),
                      )
                    else
                      Expanded(flex: 4, child: tools),
                  ],
                ),
              );
            },
          ),
          if (s.busy != null)
            Positioned.fill(
              child: ColoredBox(
                color: Colors.black45,
                child: Center(
                  child: GlassPanel(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(s.busy!, style: text.titleMedium),
                        const SizedBox(height: 12),
                        SizedBox(width: 260, child: LinearProgressIndicator(value: s.progress)),
                        const SizedBox(height: 12),
                        if (s.progress != null && s.progress! > 0) Text('${(s.progress! * 100).floor()}%'),
                        if (_ctrl.canCancel) TextButton(onPressed: _ctrl.cancelExport, child: Text(l10n.cancel)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _tools(EditorState s) => _ToolsPanel(
    state: s,
    ctrl: _ctrl,
    onSplit: _splitHere,
    onLoop: _askLoop,
    onMerge: _askMerge,
    onRingtone: _ringtone,
    onQuick: _quick,
    onLoudness: _askLoudness,
    withSelection: _withSelection,
  );
  Widget _workspace(Widget child, double height) =>
      height >= 300 ? child : SingleChildScrollView(child: SizedBox(height: 320, child: child));
}

class _SheetTools extends ConsumerWidget {
  const _SheetTools({required this.id, required this.builder});
  final int id;
  final Widget Function(EditorState) builder;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(editorControllerProvider(id).select((s) => s.busy), (_, busy) {
      if (busy != null && ModalRoute.of(context)?.isCurrent == true) Navigator.pop(context);
    });
    return builder(ref.watch(editorControllerProvider(id)));
  }
}

/// Edit / Segment / Quick tabs.
class _ToolsPanel extends StatelessWidget {
  const _ToolsPanel({
    required this.state,
    required this.ctrl,
    required this.onSplit,
    required this.onLoop,
    required this.onMerge,
    required this.onRingtone,
    required this.onQuick,
    required this.onLoudness,
    required this.withSelection,
  });

  final EditorState state;
  final EditorController ctrl;
  final VoidCallback onSplit, onLoop, onMerge, onRingtone, onLoudness;
  final void Function(bool done) onQuick;
  final void Function(void Function(int a, int b)) withSelection;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final selected = state.hasSelection;
    final whole = selected && state.selStart == Duration.zero && state.selEnd >= state.timeline!.duration - const Duration(milliseconds: 1);
    final peaks = state.analysis != null;
    return GlassPanel(
      padding: EdgeInsets.zero,
      child: DefaultTabController(
        length: 3,
        child: Column(
          children: [
            TabBar(
              labelPadding: EdgeInsets.zero,
              tabs: [
                Tab(text: l10n.edTabEdit),
                Tab(text: l10n.edTabSegment),
                Tab(text: l10n.edTabQuick),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  SmoothListView(
                    padding: const EdgeInsets.all(12),
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Tooltip(
                              message: state.canSplit ? l10n.splitAtCursor : l10n.edSplitHint,
                              child: FilledButton.tonalIcon(
                                icon: const Icon(Icons.vertical_split, size: 18),
                                label: Text(l10n.splitAtCursor),
                                onPressed: state.canSplit ? onSplit : null,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: Platform.isAndroid ? l10n.edHelpTouch : l10n.edHelpDesktop,
                            icon: const Icon(Icons.help_outline, size: 20),
                            onPressed: () => showDialog<void>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                scrollable: true,
                                content: Text(Platform.isAndroid ? l10n.edHelpTouch : l10n.edHelpDesktop),
                                actions: [CloseButton(onPressed: () => Navigator.pop(ctx))],
                              ),
                            ),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              selected ? l10n.edRange : l10n.dragOnTheWaveformToSelect,
                              style: text.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ),
                          TextButton(onPressed: ctrl.selectAll, child: Text(l10n.edSelectAll)),
                        ],
                      ),
                      _Tool(
                        Icons.content_cut_rounded,
                        l10n.edCut,
                        !selected || whole ? null : () => withSelection((a, b) => ctrl.apply(EditOp.cut(startMs: a, endMs: b))),
                        'Del',
                      ),
                      _Tool(
                        Icons.crop_rounded,
                        l10n.edTrim,
                        !selected || whole ? null : () => withSelection((a, b) => ctrl.apply(EditOp.trim(startMs: a, endMs: b))),
                        'T',
                      ),
                      _Tool(
                        Icons.volume_off_outlined,
                        l10n.edSilence,
                        !selected ? null : () => withSelection((a, b) => ctrl.apply(EditOp.silence(startMs: a, endMs: b))),
                        'Shift Del',
                      ),
                      _Tool(
                        Icons.content_copy_rounded,
                        l10n.edDuplicate,
                        !selected ? null : () => withSelection((a, b) => ctrl.apply(EditOp.duplicate(startMs: a, endMs: b))),
                        'Ctrl D',
                      ),
                      _Tool(Icons.repeat_rounded, l10n.edLoopN, selected ? onLoop : null),
                      _Tool(
                        Icons.swap_horiz_rounded,
                        l10n.edReverse,
                        !selected ? null : () => withSelection((a, b) => ctrl.apply(EditOp.reverse(startMs: a, endMs: b))),
                        'R',
                      ),
                      const Divider(),
                      _Tool(Icons.playlist_add_rounded, l10n.edMerge, onMerge),
                      _Tool(Icons.restart_alt_rounded, l10n.reset2, state.history.canUndo ? ctrl.resetAll : null),
                      const SizedBox(height: 8),
                      Text(l10n.edAutosave, style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                    ],
                  ),
                  SegmentInspector(state: state, ctrl: ctrl),
                  SmoothListView(
                    padding: const EdgeInsets.all(12),
                    children: [
                      _Tool(Icons.content_cut_rounded, l10n.edAutoTrim, !peaks ? null : () => onQuick(ctrl.autoTrim())),
                      _Tool(Icons.compress_rounded, l10n.edRemoveSilence, !peaks ? null : () => onQuick(ctrl.removeSilence())),
                      _Tool(Icons.equalizer_rounded, l10n.edNormalize, !peaks ? null : () => onQuick(ctrl.normalize())),
                      _Tool(Icons.graphic_eq_rounded, l10n.edLoudness, onLoudness),
                      _Tool(
                        Icons.notifications_active_outlined,
                        RingtoneService.supported ? l10n.edRingtoneSet : l10n.edRingtone,
                        onRingtone,
                      ),
                      const Divider(),
                      const SizedBox(height: 12),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(l10n.playThisEditInThePlayer),
                        subtitle: Text(l10n.livePresetTheOriginalFileIs),
                        value: state.livePreset,
                        onChanged: ctrl.setLivePreset,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tool extends StatelessWidget {
  const _Tool(this.icon, this.label, this.onTap, [this.shortcut]);
  final IconData icon;
  final String label;
  final String? shortcut;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => ListTile(
    dense: true,
    minTileHeight: 48,
    enabled: onTap != null,
    onTap: onTap,
    contentPadding: const EdgeInsets.symmetric(horizontal: 10),
    leading: Icon(icon, size: 20),
    title: Text(label),
    trailing: shortcut == null || Theme.of(context).platform == TargetPlatform.android
        ? null
        : Text(shortcut!, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: Theme.of(context).disabledColor)),
  );
}

/// Play/pause, A/B, loop, snapping and zoom.
class _PreviewBar extends StatelessWidget {
  final ValueChanged<int> nudge;
  const _PreviewBar({
    required this.nudge,
    required this.state,
    required this.ctrl,
    required this.zoom,
    required this.onZoom,
    required this.onFit,
  });
  final EditorState state;
  final EditorController ctrl;
  final double zoom;
  final void Function(double) onZoom;
  final VoidCallback onFit;

  @override
  Widget build(BuildContext context) {
    final pos = state.previewPlaying ? state.previewPos : state.cursor;

    return GlassPanel(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: LayoutBuilder(
        builder: (context, c) {
          final small = c.maxWidth < 650;
          final tight = c.maxWidth < 410;
          Widget button(IconData icon, String tip, VoidCallback? action, {bool active = false}) => IconButton(
            tooltip: tip,
            icon: Icon(icon, size: 21, color: active ? context.look.led : null),
            onPressed: action,
          );
          final options = PopupMenuButton<VoidCallback>(
            tooltip: l10n.edOptions,
            icon: const Icon(Icons.tune),
            onSelected: (f) => f(),
            itemBuilder: (_) => [
              for (final (label, on, action) in [
                (l10n.edFollow, state.followPlayhead, ctrl.toggleFollow),
                (l10n.edSnapZero, state.snapZero, ctrl.toggleSnapZero),
                (l10n.edSnapBeats, state.snapBeats, ctrl.toggleSnapBeats),
                (l10n.edSnapSilence, state.snapSilence, ctrl.toggleSnapSilence),
              ])
                CheckedPopupMenuItem(value: action, checked: on, child: Text(label)),
            ],
          );
          final transport = [
            button(Icons.fast_rewind_rounded, l10n.edBackSec, () => nudge(-1000)),
            SpringIconButton(
              filled: true,
              size: 24,
              tooltip: state.previewRendering
                  ? l10n.cancel
                  : state.previewPlaying
                  ? l10n.pausePreview
                  : l10n.playPreview,
              onPressed: ctrl.togglePreview,
              icon: AnimatedSwitcher(
                duration: context.motion.d(PrismMotion.short),
                child: Icon(
                  state.previewRendering
                      ? Icons.stop_rounded
                      : state.previewPlaying
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  key: ValueKey(state.previewPlaying),
                ),
              ),
            ),
            button(Icons.fast_forward_rounded, l10n.edNextSec, () => nudge(1000)),
            button(
              Icons.repeat_one_rounded,
              l10n.edLoopSel,
              state.hasSelection ? ctrl.toggleLoop : null,
              active: state.loopSelection && state.hasSelection,
            ),
          ];
          final compare = SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: false, label: Text(small ? 'A' : l10n.aOriginal), tooltip: l10n.aOriginal),
              ButtonSegment(value: true, label: Text(small ? 'B' : l10n.bEdited), tooltip: l10n.bEdited),
            ],
            selected: {state.previewB},
            showSelectedIcon: false,
            onSelectionChanged: (v) => ctrl.setPreviewB(v.first),
          );
          final scale = [
            button(Icons.zoom_out_rounded, l10n.edZoomOut, zoom > 1 ? () => onZoom(1 / 1.5) : null),
            Tooltip(
              message: l10n.edFit,
              child: TextButton(onPressed: onFit, child: Text('${fmtNum(zoom, zoom < 10 ? 1 : 0)}×')),
            ),
            button(Icons.zoom_in_rounded, l10n.edZoomIn, () => onZoom(1.5)),
          ];
          final clock = Text(editTime(pos), style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()], fontSize: 13));
          Widget line(List<Widget> items) => FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(mainAxisSize: MainAxisSize.min, children: items),
          );
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              line([
                ...transport,
                if (!tight) ...[clock, const SizedBox(width: 16)],
                compare,
                if (!small) ...[const SizedBox(width: 20), ...scale, options],
              ]),
              if (small) line([if (tight) clock, ...scale, options]),
            ],
          );
        },
      ),
    );
  }
}

/// Picks songs from the library to add to the end of the edit.
class _MergeDialog extends ConsumerStatefulWidget {
  const _MergeDialog({required this.excludeId});
  final int excludeId;

  @override
  ConsumerState<_MergeDialog> createState() => _MergeDialogState();
}

class _MergeDialogState extends ConsumerState<_MergeDialog> {
  final _picked = <Track>[];
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(tracksProvider).value ?? const <Track>[];
    final q = _query.toLowerCase();
    final list = [
      for (final t in all)
        if (t.id != widget.excludeId && (q.isEmpty || t.title.toLowerCase().contains(q) || t.displayArtist.toLowerCase().contains(q))) t,
    ];
    return AlertDialog(
      title: Text(l10n.edMergeTitle),
      content: SizedBox(
        width: 460,
        height: 420,
        child: Column(
          children: [
            TextField(
              autofocus: true,
              decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: l10n.search),
              onChanged: (v) => setState(() => _query = v),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: SmoothScroll(
                builder: (scroll) => ListView.builder(
                  controller: scroll,
                  itemCount: list.length,
                  itemBuilder: (context, i) {
                    final t = list[i];
                    final on = _picked.contains(t);
                    return CheckboxListTile(
                      value: on,
                      dense: true,
                      title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(t.displayArtist, maxLines: 1, overflow: TextOverflow.ellipsis),
                      onChanged: (_) => setState(() => on ? _picked.remove(t) : _picked.add(t)),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
        FilledButton(onPressed: _picked.isEmpty ? null : () => Navigator.pop(context, _picked), child: Text(l10n.edAddN(_picked.length))),
      ],
    );
  }
}
