import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/motion/spring_button.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/prism_theme_extensions.dart';
import '../../../core/widgets/artwork.dart';
import '../../background/presentation/prism_background.dart';
import '../../library/presentation/widgets/track_actions.dart';
import '../application/player_providers.dart';
import 'player_extras.dart';
import 'queue_list.dart';
import 'tuning_controls.dart';
import '../../together/presentation/together_sheet.dart';
import '../../tools/data/device_link.dart';
import '../../tools/presentation/pc_remote_page.dart';
import '../../lyrics/presentation/lyrics_view.dart';
import '../../visualizer/presentation/visualizer.dart';
import 'widgets/track_text.dart';
import 'widgets/transport_controls.dart';
import 'widgets/waveform_seek_bar.dart';
import '../../../l10n/l10n.dart';

/// Full-screen player.
///
/// * Background: animated gradient from the cover's palette.
/// * Cover: shared [Hero] with the mini-player/player bar; it breathes
///   (scales down a bit) when paused.
/// * Drag down to dismiss (phone). On wide windows the queue is shown on the
///   right instead of in a sheet.
class NowPlayingPage extends ConsumerStatefulWidget {
  const NowPlayingPage({super.key});

  @override
  ConsumerState<NowPlayingPage> createState() => _NowPlayingPageState();
}

class _NowPlayingPageState extends ConsumerState<NowPlayingPage> {
  double _drag = 0;
  bool _closing = false;

  void _close() {
    // Once only: a rebuild while the page is already leaving must not pop
    // the page underneath as well.
    if (_closing || !mounted) return;
    if (context.canPop()) {
      _closing = true;
      context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final track = ref.watch(currentTrackProvider);
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 900;

    if (track == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _close());
      return const SizedBox.shrink();
    }

    final content = SafeArea(
      child: Column(
        children: [
          _TopBar(onClose: _close, onMore: () => showTrackActions(context, ref, track)),
          Expanded(
            child: wide
                ? Row(
                    children: [
                      Expanded(flex: 5, child: _PlayerColumn(maxArt: size.height * 0.5)),
                      const SizedBox(width: 24),
                      Expanded(
                        flex: 4,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 24, bottom: 24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(l10n.upNext, style: Theme.of(context).textTheme.titleMedium),
                              const SizedBox(height: 8),
                              const Expanded(child: QueueList()),
                            ],
                          ),
                        ),
                      ),
                    ],
                  )
                : _PlayerColumn(maxArt: size.width - 56),
          ),
        ],
      ),
    );

    return GestureDetector(
      onVerticalDragUpdate: wide ? null : (d) => setState(() => _drag = (_drag + d.delta.dy).clamp(0, size.height)),
      onVerticalDragEnd: wide
          ? null
          : (d) {
              if (_drag > 140 || (d.primaryVelocity ?? 0) > 700) {
                _close();
              } else {
                setState(() => _drag = 0);
              }
            },
      child: AnimatedContainer(
        duration: _drag == 0 ? context.motion.d(PrismMotion.medium) : Duration.zero,
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(0, _drag, 0),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(_drag > 0 ? context.shape.radius * 1.5 : 0),
          child: Material(
            color: Theme.of(context).colorScheme.surface,
            child: PrismBackground(artworkPath: track.artworkPath, child: content),
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.onClose, required this.onMore});

  final VoidCallback onClose;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          SpringIconButton(
            icon: const Icon(Icons.keyboard_arrow_down_rounded),
            size: 30,
            tooltip: l10n.close,
            onPressed: onClose,
          ),
          Expanded(
            child: Text(
              l10n.nowPlaying,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ),
          Consumer(builder: (context, ref, _) {
            final link = ref.watch(deviceLinkProvider);
            return ListenableBuilder(
              listenable: link,
              builder: (context, _) => link.paired && !link.server && !link.paused
                  ? SpringIconButton(
                      icon: const Icon(Icons.settings_remote_rounded),
                      tooltip: l10n.pcRemote,
                      onPressed: () => showPcRemote(context, link),
                    )
                  : const SizedBox.shrink(),
            );
          }),
          SpringIconButton(icon: const Icon(Icons.more_horiz_rounded), tooltip: l10n.more, onPressed: onMore),
        ],
      ),
    );
  }
}

class _PlayerColumn extends ConsumerWidget {
  const _PlayerColumn({required this.maxArt});

  final double maxArt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final track = ref.watch(currentTrackProvider)!;
    final playing = ref.watch(isPlayingProvider);
    final motion = context.motion;
    final art = maxArt.clamp(160.0, 520.0);
    final stage = ref.watch(playerStageProvider);

    // Cover, lyrics and visualizer cross-fade (with a little zoom) instead
    // of jumping. The cover is as big as the room it gets allows.
    final stageView = LayoutBuilder(
      builder: (context, box) {
        final side = math.min(art, math.min(box.maxWidth, box.maxHeight));
        return AnimatedSwitcher(
          duration: motion.d(PrismMotion.long),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          layoutBuilder: (current, previous) => Stack(
            alignment: Alignment.center,
            children: [
              for (final p in previous) Positioned.fill(child: p),
              if (current != null) Positioned.fill(child: current),
            ],
          ),
          transitionBuilder: (child, a) => FadeTransition(
            opacity: a,
            child: ScaleTransition(scale: Tween(begin: 0.94, end: 1.0).animate(a), child: child),
          ),
          child: switch (stage) {
            PlayerStage.lyrics => const LyricsView(key: ValueKey('lyrics')),
            PlayerStage.visualizer => const Visualizer(key: ValueKey('viz')),
            PlayerStage.cover => Center(
              key: const ValueKey('cover'),
              child: AnimatedScale(
                scale: playing ? 1 : 0.88,
                duration: motion.d(PrismMotion.long),
                curve: playing ? PrismMotion.curve : Curves.easeOutCubic,
                child: AnimatedContainer(
                  duration: motion.d(PrismMotion.long),
                  width: side,
                  height: side,
                  decoration: BoxDecoration(
                    borderRadius: context.shape.large,
                    boxShadow: [
                      BoxShadow(
                        // Black & white: a real drop shadow (the halo
                        // behind the cover is the light).
                        color: Colors.black.withValues(alpha: playing ? 0.5 : 0.25),
                        blurRadius: playing ? 60 : 30,
                        offset: const Offset(0, 24),
                      ),
                    ],
                  ),
                  child: BeatPulse(
                    radius: context.shape.large,
                    child: Hero(
                      tag: nowPlayingArtHeroTag,
                      child: AnimatedSwitcher(
                        duration: motion.d(PrismMotion.long),
                        child: Artwork(
                          key: ValueKey(track.artworkPath ?? track.id),
                          path: track.artworkPath,
                          size: side,
                          borderRadius: context.shape.large,
                          seed: track.album,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          },
        );
      },
    );

    final controls = <Widget>[
      const SizedBox(height: 20),
      Row(
        children: [
          Expanded(
            child: TrackText(track: track, titleLines: MediaQuery.sizeOf(context).width < 600 ? 2 : 1),
          ),
          const FavoriteButton(size: 26),
        ],
      ),
      const SizedBox(height: 14),
      const WaveformSeekBar(height: 56),
      const SizedBox(height: 12),
      LayoutBuilder(builder: (context, box) => TransportControls(big: box.maxWidth >= 332)),
      const SizedBox(height: 12),
      SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceEvenly,
          children: [
            const SleepTimerButton(),
            const TuningButton(),
            const AbLoopButton(),
            const EqButton(),
            const TogetherButton(),
            SpringIconButton(
              icon: const Icon(Icons.content_cut_rounded),
              tooltip: l10n.editThisSong,
              onPressed: () => context.push(Routes.editor(track.id)),
            ),
            if (MediaQuery.sizeOf(context).width < 900)
              SpringIconButton(
                icon: const Icon(Icons.queue_music_rounded),
                tooltip: l10n.queue,
                onPressed: () => _showQueueSheet(context),
              ),
          ],
        ),
      ),
    ];

    return LayoutBuilder(
      builder: (context, c) {
        final padding = EdgeInsets.symmetric(horizontal: c.maxWidth < 400 ? 12 : 28, vertical: 12);
        final scaler = MediaQuery.textScalerOf(context);
        final extra =
            (c.maxWidth < 600 ? 28 : 0) +
            math.max(0, scaler.scale(22) - 22) * 2.6 +
            math.max(0, scaler.scale(16) - 16) * 4 +
            (c.maxWidth - padding.horizontal < 336 ? 48 : 0);
        // The controls take about 420 px. With room for a 180 px stage on top
        // the stage takes whatever is left, so nothing is ever pushed off the
        // bottom; in a really short window the column scrolls instead.
        if (c.maxHeight >= _minStage + _controlsRoom + extra) {
          return Padding(
            padding: padding,
            child: Column(
              children: [
                const _StageSwitch(),
                const SizedBox(height: 12),
                Expanded(child: stageView),
                ...controls,
              ],
            ),
          );
        }
        return SingleChildScrollView(
          clipBehavior: Clip.none, // the cover halo and shadow reach past the edges
          padding: padding,
          child: Column(
            children: [
              const _StageSwitch(),
              const SizedBox(height: 12),
              SizedBox(height: math.min(art, 260), child: stageView),
              ...controls,
            ],
          ),
        );
      },
    );
  }

  static const _minStage = 180.0;
  static const _controlsRoom = 420.0;

  void _showQueueSheet(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      builder: (context, scroll) => Column(
        children: [
          Text(l10n.upNext, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          const Expanded(child: QueueList()),
        ],
      ),
    ),
  );
}

/// What the big area of the full player shows.
enum PlayerStage { cover, lyrics, visualizer }

class PlayerStageNotifier extends Notifier<PlayerStage> {
  @override
  PlayerStage build() => PlayerStage.cover;
  void set(PlayerStage s) => state = s;
}

final playerStageProvider = NotifierProvider<PlayerStageNotifier, PlayerStage>(PlayerStageNotifier.new);

class _StageSwitch extends ConsumerWidget {
  const _StageSwitch();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stage = ref.watch(playerStageProvider);
    return LayoutBuilder(
      builder: (context, box) {
        final stages = [
          (PlayerStage.cover, Icons.album_rounded, l10n.cover),
          (PlayerStage.lyrics, Icons.lyrics_rounded, l10n.lyrics),
          (PlayerStage.visualizer, Icons.graphic_eq_rounded, l10n.visualizer),
        ];
        final style = Theme.of(context).textTheme.labelLarge!;
        final painter = TextPainter(
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        );
        var widest = 0.0;
        for (final (_, _, name) in stages) {
          painter.text = TextSpan(text: name, style: style);
          painter.layout();
          widest = math.max(widest, painter.width);
        }
        painter.dispose();
        final room = box.maxWidth / stages.length - 14;
        final names = room >= widest;
        final icons = !names || room >= widest + 30;
        return SegmentedButton<PlayerStage>(
          style: SegmentedButton.styleFrom(textStyle: style, padding: const EdgeInsets.symmetric(horizontal: 6)),
          segments: [
            for (final (value, icon, name) in stages)
              ButtonSegment(
                value: value,
                icon: icons ? Icon(icon, semanticLabel: names ? null : name) : null,
                label: names ? Text(name, maxLines: 1) : null,
                tooltip: names ? null : name,
              ),
          ],
          selected: {stage},
          showSelectedIcon: false,
          onSelectionChanged: (s) => ref.read(playerStageProvider.notifier).set(s.first),
        );
      },
    );
  }
}
