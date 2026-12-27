import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/motion/smooth_scroll.dart';
import '../../../core/theme/prism_theme_extensions.dart';
import '../../../core/widgets/led_dot.dart';
import '../../../l10n/l10n.dart';
import '../../player/presentation/widgets/waveform_seek_bar.dart' show formatDuration;
import '../data/device_link.dart';
import '../data/pc_remote.dart';

Future<void> showPcRemote(BuildContext context, DeviceLink link) => Navigator.of(
  context,
  rootNavigator: true,
).push<void>(MaterialPageRoute(builder: (_) => PcRemotePage(link: link), fullscreenDialog: true));

/// Deliberately separate from the local PlayerController and audio session.
/// Polls only while visible. User actions are never retried automatically.
class PcRemotePage extends StatefulWidget {
  const PcRemotePage({super.key, required this.link});
  final DeviceLink link;
  @override
  State<PcRemotePage> createState() => _PcRemotePageState();
}

class _PcRemotePageState extends State<PcRemotePage> with WidgetsBindingObserver {
  PcState? state;
  Timer? timer;
  int ticket = 0;
  bool active = true, sending = false, polling = false;
  String? error;
  int? first;
  double? volume, position;
  bool get dragging => volume != null || position != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_request());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    active = lifecycle == AppLifecycleState.resumed;
    if (!active) {
      timer?.cancel();
      position = volume = null;
    } else if (!sending && !polling) {
      unawaited(_request());
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _schedule() {
    timer?.cancel();
    if (active && mounted) {
      timer = Timer(Duration(seconds: error == null ? 1 : 4), () => _request());
    }
  }

  Future<void> _request([PcAction action = PcAction.status, num? value]) async {
    if (!active || sending) return;
    final status = action == PcAction.status;
    if (status && (polling || dragging)) {
      _schedule();
      return;
    }
    final id = ++ticket;
    final previous = state;
    timer?.cancel();
    if (status) {
      polling = true;
    } else {
      polling = false;
      setState(() => sending = true);
    }
    try {
      final result = await widget.link.control(action, status ? first : value, previous);
      if (!mounted || ticket != id || dragging) return;
      if (!status || result.total == 0) first = null;
      state = result;
      error = null;
    } on PcRemoteStale {
      if (!mounted || id != ticket) return;
      first = null;
      if (!status) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(l10n.pcChanged)));
      }
    } on Object catch (e) {
      if (!mounted || id != ticket || dragging) return;
      error = e is PcRemoteDenied ? l10n.pcDenied : l10n.pcOffline;
      state = null;
    } finally {
      if (mounted && ticket == id) {
        setState(() {
          sending = polling = false;
          if (!status) position = volume = null;
        });
        _schedule();
      }
    }
  }

  Widget _button(IconData icon, String name, PcAction action, {bool selected = false}) => IconButton(
    icon: Icon(icon),
    tooltip: name,
    color: selected ? Theme.of(context).colorScheme.primary : null,
    isSelected: selected,
    onPressed: sending ? null : () => _request(action),
  );

  Widget _player(PcState song) {
    final theme = Theme.of(context);
    final max = math.max(1.0, song.durationMs.toDouble());
    final time = (position ?? song.positionMs.toDouble()).clamp(0.0, max);
    final gain = volume ?? song.volume;
    String elapsed(num ms) => formatDuration(Duration(milliseconds: ms.round()));
    final repeat = switch (song.repeat) {
      'one' => l10n.repeatOne,
      'all' => l10n.repeatAll,
      _ => l10n.repeatOff,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(color: theme.colorScheme.surfaceContainer, borderRadius: context.shape.large),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
            child: Column(
              children: [
                Row(
                  children: [
                    LedDot(on: song.playing),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(song.playing ? l10n.pcPlaying : l10n.pcPaused, style: theme.textTheme.labelLarge),
                    ),
                    if (song.canFavorite)
                      _button(
                        song.favorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                        song.favorite ? l10n.removeFromFavorites : l10n.addToFavorites,
                        PcAction.favorite,
                        selected: song.favorite,
                      ),
                  ],
                ),
                if (song.total == 0)
                  Padding(padding: const EdgeInsets.symmetric(vertical: 20), child: Text(l10n.pcEmpty))
                else ...[
                  const SizedBox(height: 14),
                  Text(
                    song.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge,
                  ),
                  if (song.artist.isNotEmpty || song.album.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Text(
                        [song.artist, song.album].where((s) => s.isNotEmpty).join(' · '),
                        style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  const SizedBox(height: 12),
                  Semantics(
                    label: l10n.pcPosition,
                    child: Slider(
                      key: const ValueKey('pc-seek'),
                      value: time,
                      max: max,
                      padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 6),
                      semanticFormatterCallback: elapsed,
                      onChanged: sending || song.durationMs <= 0 ? null : (v) => setState(() => position = v),
                      onChangeEnd: (v) {
                        position = null;
                        unawaited(_request(PcAction.seek, v.round()));
                      },
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(elapsed(time), style: theme.textTheme.labelSmall),
                      Text(elapsed(song.durationMs), style: theme.textTheme.labelSmall),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _button(Icons.skip_previous_rounded, l10n.previous, PcAction.previous),
                      const SizedBox(width: 10),
                      IconButton.filled(
                        tooltip: song.playing ? l10n.pause : l10n.play,
                        iconSize: 36,
                        padding: const EdgeInsets.all(14),
                        onPressed: sending ? null : () => _request(song.playing ? PcAction.pause : PcAction.play),
                        icon: Icon(song.playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
                      ),
                      const SizedBox(width: 10),
                      _button(Icons.skip_next_rounded, l10n.next, PcAction.next),
                    ],
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _button(Icons.shuffle_rounded, l10n.shuffle, PcAction.shuffle, selected: song.shuffled),
                      Flexible(
                        child: Text(
                          '${fmtNum(song.index + 1)} / ${fmtNum(song.total)}',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.labelMedium,
                        ),
                      ),
                      _button(
                        song.repeat == 'one' ? Icons.repeat_one_rounded : Icons.repeat_rounded,
                        repeat,
                        PcAction.repeat,
                        selected: song.repeat != 'off',
                      ),
                    ],
                  ),
                ],
                const Divider(),
                Row(
                  children: [
                    _button(
                      song.muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                      song.muted ? l10n.unmute : l10n.mute((gain * 100).round()),
                      PcAction.mute,
                    ),
                    Expanded(
                      child: Semantics(
                        label: l10n.pcVolume,
                        child: Slider(
                          key: const ValueKey('pc-volume'),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 16),
                          value: gain,
                          onChanged: sending ? null : (v) => setState(() => volume = v),
                          onChangeEnd: (v) {
                            volume = null;
                            unawaited(_request(PcAction.volume, v));
                          },
                        ),
                      ),
                    ),
                    Text('${fmtNum(gain * 100)}%', style: theme.textTheme.labelMedium),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (song.queue.isNotEmpty) ...[
          const SizedBox(height: 16),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            children: [
              Text(l10n.queue, style: theme.textTheme.titleMedium),
              if (song.queue.first.index > 0)
                IconButton(
                  tooltip: l10n.importPrevious,
                  onPressed: sending ? null : () => _page(math.max(0, song.queue.first.index - 31)),
                  icon: const Icon(Icons.chevron_left),
                ),
              if (first != null)
                IconButton(
                  tooltip: l10n.pcCurrent,
                  onPressed: sending ? null : () => _page(null),
                  icon: const Icon(Icons.my_location_rounded),
                ),
              if (song.queue.last.index + 1 < song.total)
                IconButton(
                  tooltip: l10n.importNext,
                  onPressed: sending ? null : () => _page(song.queue.last.index + 1),
                  icon: const Icon(Icons.chevron_right),
                ),
            ],
          ),
          for (final item in song.queue)
            ListTile(
              key: ValueKey('pc-track-${item.index}'),
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              leading: item.index == song.index
                  ? Icon(song.playing ? Icons.equalizer_rounded : Icons.pause_rounded)
                  : Text(fmtNum(item.index + 1)),
              title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: item.artist.isEmpty ? null : Text(item.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
              selected: item.index == song.index,
              onTap: sending ? null : () => _request(PcAction.jump, item.index),
            ),
        ],
      ],
    );
  }

  void _page(int? offset) {
    first = offset;
    if (!polling) unawaited(_request());
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(l10n.pcRemote)),
    body: SafeArea(
      child: SmoothListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: state != null
                  ? _player(state!)
                  : error == null
                  ? const LinearProgressIndicator()
                  : Column(
                      children: [
                        const SizedBox(height: 24),
                        const Icon(Icons.desktop_windows_outlined, size: 40),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 18),
                          child: Text(error!, textAlign: TextAlign.center),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _request(),
                          icon: const Icon(Icons.refresh),
                          label: Text(l10n.tryAgain),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    ),
  );
}
