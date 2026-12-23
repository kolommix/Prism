import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/prism_theme_extensions.dart';
import '../../../core/widgets/ambient_backdrop.dart';
import '../application/background_input.dart';
import '../../settings/application/settings_controller.dart';
import 'live_background.dart';

/// The app background in every theme: the current cover, blurred and grey
/// under a wash, or the animated background chosen in Settings → Appearance.
///
/// The child always stays in the same slot, so switching backgrounds never
/// rebuilds (or loses the state of) what is on top.
class PrismBackground extends ConsumerWidget {
  const PrismBackground({
    super.key,
    required this.artworkPath,
    this.intensity = 1,
    this.child,
    this.nested = false,
    this.plain = false,
    this.demoLyrics = false,
  });

  final String? artworkPath;
  final double intensity;
  final Widget? child;

  /// Inside the shell (album page): lets the live background show through.
  final bool nested;

  /// Always the cover (mini player: no room or need for an animation).
  final bool plain;

  /// The editor can demonstrate synced words even before a track is loaded.
  final bool demoLyrics;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final style = ref.watch(settingsProvider.select((s) => s.background.current));
    final params = ref.watch(settingsProvider.select((s) => s.background.paramsFor(s.background.current)));
    final showCover = ref.watch(settingsProvider.select((s) => s.background.showCover));
    final live = !plain && ref.watch(settingsProvider.select((s) => s.background.isLive));
    if (live && nested) return child ?? const SizedBox.shrink();
    final background = Stack(
      fit: StackFit.expand,
      children: [
        if (!nested) ColoredBox(color: Theme.of(context).colorScheme.surface),
        Positioned.fill(
          child: live && !showCover
              ? const SizedBox.shrink()
              : AmbientBackdrop(artworkPath: artworkPath, strength: intensity),
        ),
        Positioned.fill(
          child: live
              ? IgnorePointer(
                  child: LiveBackground(style: style, params: params, demoLyrics: demoLyrics),
                )
              : const SizedBox.shrink(),
        ),
        // Darker towards the edges: the animation sinks into the page.
        Positioned.fill(
          child: live
              ? IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        radius: 1.05,
                        colors: [
                          Theme.of(context).colorScheme.surface.withValues(alpha: 0.05),
                          Theme.of(context).colorScheme.surface.withValues(alpha: 0.55),
                        ],
                      ),
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          child: _CycleFade(
            cycle: ref.read(backgroundInputProvider).logoCycles,
            duration: plain || nested || !TickerMode.valuesOf(context).enabled
                ? Duration.zero
                : context.motion.d(const Duration(milliseconds: 220)),
            child: background,
          ),
        ),
        if (child != null) RepaintBoundary(child: child),
      ],
    );
  }
}

/// Finish the current blend before picking up the latest logo selection.
/// At most two scenes are mounted and the outgoing scene's ticker sleeps.
class _CycleFade extends StatefulWidget {
  const _CycleFade({required this.cycle, required this.duration, required this.child});
  final int cycle;
  final Duration duration;
  final Widget child;

  @override
  State<_CycleFade> createState() => _CycleFadeState();
}

class _CycleFadeState extends State<_CycleFade> with SingleTickerProviderStateMixin {
  late final _fade = AnimationController(vsync: this, value: 1)..addStatusListener(_finish);
  late int _cycle;
  late Widget _current = widget.child;
  Widget? _previous;
  int _slot = 0;

  @override
  void initState() {
    super.initState();
    _cycle = widget.cycle;
  }

  void _switch() {
    _previous = _current;
    _current = widget.child;
    _cycle = widget.cycle;
    _slot++;
    _fade.duration = widget.duration;
    _fade.forward(from: 0);
  }

  void _finish(AnimationStatus status) {
    if (status != AnimationStatus.completed || _previous == null) return;
    setState(() {
      _previous = null;
      if (_cycle != widget.cycle) _switch();
    });
  }

  @override
  void didUpdateWidget(_CycleFade oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.duration == Duration.zero) {
      _previous = null;
      _cycle = widget.cycle;
      _current = widget.child;
      _fade.value = 1;
    } else if (_cycle == widget.cycle) {
      _current = widget.child;
    } else if (_previous == null) {
      _switch();
    }
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      if (_previous != null)
        FadeTransition(key: ValueKey(_slot - 1), opacity: kAlwaysCompleteAnimation, child: _previous),
      FadeTransition(key: ValueKey(_slot), opacity: _fade, child: _current),
    ],
  );
}
