import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/prism_theme_extensions.dart';
import '../../../core/widgets/artwork.dart';
import '../../../core/widgets/led_dot.dart';
import '../../../l10n/l10n.dart';
import '../../library/domain/track.dart';
import '../../player/application/player_providers.dart';
import '../../settings/application/settings_controller.dart';
import '../../settings/domain/app_settings.dart';
import '../../settings/presentation/settings_widgets.dart';
import '../application/desktop_extras.dart';
import '../data/discord_ipc.dart';

/// All rich presence controls live together. No background clipboard watcher.
class DiscordSettings extends ConsumerWidget {
  const DiscordSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final ctrl = ref.read(settingsProvider.notifier);
    final status = ref.watch(discordStatusProvider);
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final (statusText, on) = switch (status.link) {
      DiscordLink.connected => (
        status.user == null ? l10n.connectedToDiscord : l10n.connectedAs(status.user ?? ''),
        true,
      ),
      DiscordLink.basic => (l10n.discordBasic, true),
      DiscordLink.refused => (l10n.discordRefused, false),
      DiscordLink.notRunning => (l10n.discordIsnTRunningItConnects, false),
      DiscordLink.badId => (l10n.discordDidnTAcceptThisApplication, false),
      DiscordLink.needsId => (l10n.oneSetupStepLeft, false),
      DiscordLink.off => (l10n.connecting, false),
    };
    final minimal = settings.discordCardStyle == DiscordCardStyle.minimal;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsSwitch(
          icon: Icons.discord_outlined,
          title: l10n.discordStatus,
          subtitle: settings.discordPresence ? null : l10n.discordStatusHint,
          value: settings.discordPresence,
          onChanged: (v) => ctrl.update((s) => s.copyWith(discordPresence: v)),
        ),
        if (settings.discordPresence) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Row(
              children: [
                LedDot(on: on),
                const SizedBox(width: 8),
                Expanded(child: Text(statusText, style: muted)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final style in const [DiscordCardStyle.classic, DiscordCardStyle.player, DiscordCardStyle.minimal])
                  ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(switch (style) {
                      DiscordCardStyle.player => l10n.discordPlayerStyle,
                      DiscordCardStyle.classic => l10n.discordClassicStyle,
                      DiscordCardStyle.minimal => l10n.discordMinimalStyle,
                    }),
                    selected: style == settings.discordCardStyle,
                    showCheckmark: false,
                    onSelected: (_) => ctrl.update((s) => s.copyWith(discordCardStyle: style)),
                  ),
              ],
            ),
          ),
          const Padding(padding: EdgeInsets.fromLTRB(14, 10, 14, 6), child: _DiscordPreview()),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(minimal ? l10n.discordMinimalHint : l10n.discordPreviewHint, style: muted),
          ),
          SettingsSwitch(
            icon: Icons.pause_circle_outline_rounded,
            title: l10n.discordHidePaused,
            value: settings.discordHidePaused,
            onChanged: (v) => ctrl.update((s) => s.copyWith(discordHidePaused: v)),
          ),
          if (!minimal) ...[
            SettingsSwitch(
              icon: Icons.image_search_rounded,
              title: l10n.findAlbumArt,
              subtitle: l10n.sendsTitleAndArtistToApple,
              value: settings.discordCovers,
              onChanged: (v) => ctrl.update((s) => s.copyWith(discordCovers: v)),
            ),
            SettingsSwitch(
              icon: Icons.download_rounded,
              title: l10n.discordPrismButton,
              subtitle: l10n.discordPrismButtonHint,
              value: settings.discordPrismButton,
              onChanged: (v) => ctrl.update((s) => s.copyWith(discordPrismButton: v)),
            ),
          ],
          SettingsTile(
            title: settings.discordClientId.isEmpty ? l10n.useMyOwnApplication : l10n.discordSetupTitle,
            subtitle: settings.discordClientId.isEmpty ? null : settings.discordClientId,
            icon: Icons.tune_rounded,
            chevron: true,
            onTap: () async {
              final value = await showDialog<String>(
                context: context,
                builder: (_) => _IdDialog(initial: settings.discordClientId),
              );
              if (value != null && context.mounted) ctrl.update((s) => s.copyWith(discordClientId: value));
            },
          ),
        ],
      ],
    );
  }
}

/// Reads the same sanitized fields as SET_ACTIVITY. The example is local only.
class _DiscordPreview extends ConsumerWidget {
  const _DiscordPreview();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final current = ref.watch(currentTrackProvider);
    final sample = current == null;
    final track =
        current ??
        const Track(id: 0, uri: '', title: 'Afterglow', artist: 'Prism', album: 'Night Drive', durationMs: 201000);
    final state = sample
        ? null
        : ref.watch(
            engineStateProvider.select(
              (s) => (s.value?.playing ?? false, s.value?.position.inSeconds ?? 0, s.value?.duration?.inSeconds ?? 0),
            ),
          );
    final position = Duration(seconds: state?.$2 ?? 54);
    final length = (state?.$3 ?? 0) > 0 ? Duration(seconds: state!.$3) : track.duration;
    final playing = state?.$1 ?? true;
    final minimal = settings.discordCardStyle == DiscordCardStyle.minimal;
    final sent = ref.watch(discordPreviewProvider);
    final frame = sample || minimal || sent == null
        ? discordSongFrame(track, settings, playing: playing, position: position, duration: length)
        : sent;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    if (frame == null || !playing && settings.discordHidePaused) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Text(l10n.discordPausedHidden, style: muted),
      );
    }
    final activity = (frame['args'] as Map)['activity'] as Map;
    final assets = activity['assets'] as Map;
    final image = assets['large_image'] as String?;
    final buttons = (activity['buttons'] as List?) ?? const [];
    final clock = activity.containsKey('timestamps') && length > Duration.zero;
    final basic = ref.watch(discordStatusProvider).link == DiscordLink.basic;
    final sampleLabel = sample ? l10n.discordExample : l10n.discordPreview;
    final lines = <String>[
      activity['details'] as String,
      activity['state'] as String,
      if (!minimal && assets['large_text'] != 'Prism') assets['large_text'] as String,
    ];
    Widget logo(double size) => ClipRRect(
      borderRadius: context.shape.small,
      child: Image.asset(
        'docs/prism-discord-icon.png',
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => Icon(Icons.graphic_eq_rounded, size: size),
      ),
    );
    return Semantics(
      label: sampleLabel,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: context.shape.medium,
          color: scheme.surfaceContainerHigh,
          border: Border.all(color: scheme.outlineVariant.withValues(alpha: .5)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final narrow = constraints.maxWidth < 320;
              final art = narrow ? 52.0 : 74.0;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(l10n.discordListenLabel, style: theme.textTheme.labelMedium)),
                      if (sample) Text(sampleLabel, style: muted),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          if (image == null || image == prismDiscordLogo)
                            logo(art)
                          else
                            Artwork(path: image, size: art, seed: track.album),
                          if (!basic && assets.containsKey('small_image'))
                            Positioned(
                              bottom: -4,
                              right: -4,
                              child: DecoratedBox(
                                decoration: BoxDecoration(color: scheme.surfaceContainerHigh, shape: BoxShape.circle),
                                child: Padding(
                                  padding: const EdgeInsets.all(3),
                                  child: ClipOval(child: logo(22)),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (var i = 0; i < lines.length; i++)
                              Text(
                                lines[i],
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: i == 0
                                    ? theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)
                                    : muted,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (clock) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Text(discordTime(position > length ? length : position), style: muted),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: LinearProgressIndicator(
                              value: (position.inMilliseconds / length.inMilliseconds).clamp(0, 1),
                              minHeight: 3,
                              borderRadius: context.shape.small,
                              color: scheme.onSurface,
                              backgroundColor: scheme.outlineVariant,
                            ),
                          ),
                        ),
                        Text(discordTime(length), style: muted),
                      ],
                    ),
                  ],
                  if (!basic && buttons.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final button in buttons.whereType<Map>())
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: scheme.onSurface.withValues(alpha: .07),
                              borderRadius: context.shape.small,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              child: Text(button['label'] as String, style: theme.textTheme.labelMedium),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _IdDialog extends StatefulWidget {
  const _IdDialog({required this.initial});
  final String initial;

  @override
  State<_IdDialog> createState() => _IdDialogState();
}

class _IdDialogState extends State<_IdDialog> {
  late final _id = TextEditingController(text: widget.initial);
  bool _error = false;
  void _save() {
    final value = _id.text.trim();
    if (value.isNotEmpty && !RegExp(r'^\d{17,20}$').hasMatch(value)) {
      setState(() => _error = true);
      return;
    }
    Navigator.pop(context, value);
  }

  @override
  void dispose() {
    _id.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(l10n.discordSetupTitle),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.discordIdHint),
        const SizedBox(height: 12),
        TextField(
          controller: _id,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(labelText: l10n.applicationId, errorText: _error ? l10n.discordIdInvalid : null),
          onChanged: (_) {
            if (_error) setState(() => _error = false);
          },
          onSubmitted: (_) => _save(),
        ),
        TextButton.icon(
          icon: const Icon(Icons.open_in_new_rounded, size: 16),
          label: Text(l10n.openTheDiscordPage),
          onPressed: () async {
            try {
              if (await launchUrl(Uri.parse('https://discord.com/developers/applications'))) return;
            } on Object {
              /* show the hint below */
            }
            if (context.mounted) {
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(l10n.couldNotOpenTheBrowser)));
            }
          },
        ),
      ],
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
      FilledButton(onPressed: _save, child: Text(l10n.apply)),
    ],
  );
}
