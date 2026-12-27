import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart';

import '../../../core/motion/spring_button.dart';
import '../../../core/providers.dart';
import '../../../core/widgets/artwork.dart';
import '../../background/presentation/prism_background.dart';
import '../../player/application/player_providers.dart';
import '../../player/presentation/widgets/play_pause_button.dart';
import '../../player/presentation/widgets/track_text.dart';
import '../../player/presentation/widgets/waveform_seek_bar.dart';
import '../application/desktop_extras.dart';
import '../../../l10n/l10n.dart';

/// The mini player with an [Overlay] of its own.
///
/// The router's Overlay is inside the offstage full window, a *sibling* of the
/// mini player, so a [Tooltip] (or any [OverlayPortal]) in here found no
/// Overlay above it and the frame failed with "No Overlay widget found"
/// (seen in the error log).
class MiniOverlayHost extends StatefulWidget {
  const MiniOverlayHost({super.key});

  @override
  State<MiniOverlayHost> createState() => _MiniOverlayHostState();
}

class _MiniOverlayHostState extends State<MiniOverlayHost> {
  late final OverlayEntry _entry = OverlayEntry(builder: (_) => const MiniOverlay());

  @override
  Widget build(BuildContext context) => Overlay(initialEntries: [_entry]);
}

/// Compact always-on-top player (Windows mini mode). Drag anywhere to move.
class MiniOverlay extends ConsumerStatefulWidget {
  const MiniOverlay({super.key});
  @override
  ConsumerState<MiniOverlay> createState() => _MiniOverlayState();
}

enum _Layout { cover, clock, wave }

class _MiniOverlayState extends ConsumerState<MiniOverlay> {
  static const _key = 'mini.layout';
  _Layout layout = _Layout.cover;
  bool touched = false;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    try {
      final name = await ref.read(prefsProvider).getString(_key);
      if (!mounted || touched) return;
      setState(() => layout = _Layout.values.where((v) => v.name == name).firstOrNull ?? _Layout.cover);
    } on Object {
      /* Mini mode also works without persistent settings. */
    }
  }

  Future<void> _cycle() async {
    touched = true;
    setState(() => layout = _Layout.values[(layout.index + 1) % _Layout.values.length]);
    try {
      await ref.read(prefsProvider).setString(_key, layout.name);
    } on Object {
      /* Keep the current session's choice. */
    }
  }

  @override
  Widget build(BuildContext context) {
    final track = ref.watch(currentTrackProvider);
    final multiple = ref.watch(queueProvider.select((q) => (q.value?.length ?? 0) > 1));
    final player = ref.read(playerControllerProvider);
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: PrismBackground(
        artworkPath: track?.artworkPath,
        intensity: layout == _Layout.clock ? 0.2 : 0.75,
        plain: layout == _Layout.clock,
        child: DragToMoveArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 6, 6),
            child: Column(
              children: [
                Expanded(
                  child: Row(
                    children: [
                      if (layout == _Layout.cover && MediaQuery.sizeOf(context).width >= 350) ...[
                        Artwork(path: track?.artworkPath, size: 52, seed: track?.album),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: track == null
                            ? Text(l10n.nothingPlaying)
                            : TrackText(track: track, dense: true, linkArtists: false),
                      ),
                      if (multiple)
                        SpringIconButton(
                          icon: const Icon(Icons.skip_previous_rounded),
                          padding: 6,
                          size: 22,
                          onPressed: player.skipPrevious,
                        ),
                      if (track != null) const PlayPauseButton(size: 22, filled: true),
                      if (multiple)
                        SpringIconButton(
                          icon: const Icon(Icons.skip_next_rounded),
                          padding: 6,
                          size: 22,
                          onPressed: player.skipNext,
                        ),
                      SpringIconButton(
                        tooltip: l10n.miniLayout,
                        padding: 6,
                        size: 18,
                        icon: Icon(switch (layout) {
                          _Layout.cover => Icons.timer_outlined,
                          _Layout.clock => Icons.graphic_eq_rounded,
                          _Layout.wave => Icons.album_outlined,
                        }),
                        onPressed: _cycle,
                      ),
                      SpringIconButton(
                        tooltip: l10n.backToFullWindow,
                        icon: const Icon(Icons.open_in_full_rounded),
                        size: 18,
                        onPressed: () => ref.read(miniModeProvider.notifier).exit(),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  height: layout == _Layout.wave ? 30 : 22,
                  child: Center(
                    child: WaveformSeekBar(
                      height: 18,
                      compact: layout != _Layout.wave,
                      showTimes: layout == _Layout.clock,
                      inlineTimes: layout == _Layout.clock,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Player-bar button that switches to mini mode.
class MiniModeButton extends ConsumerWidget {
  const MiniModeButton({super.key, this.size = 22});
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) => SpringIconButton(
    tooltip: l10n.miniPlayerAlwaysOnTop,
    size: size,
    icon: const Icon(Icons.picture_in_picture_alt_rounded),
    onPressed: () => ref.read(miniModeProvider.notifier).enter(),
  );
}
