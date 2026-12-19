import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/motion/spring_button.dart';
import '../../../core/motion/smooth_scroll.dart';
import '../../../core/widgets/glass.dart';
import '../../player/presentation/widgets/waveform_seek_bar.dart' show formatDuration;
import '../../../core/theme/prism_theme_extensions.dart';
import '../../../core/widgets/led_dot.dart';
import '../../settings/application/settings_controller.dart';
import '../application/together_controller.dart';
import '../data/nearby.dart';
import '../domain/together_protocol.dart';
import '../../../core/widgets/artwork.dart';
import '../../online/application/online_providers.dart';
import '../../player/application/player_providers.dart';
import '../../playlists/presentation/playlist_dialogs.dart';
import '../../../l10n/l10n.dart';

/// Player-bar button; lit while a session is active.
class TogetherButton extends ConsumerWidget {
  const TogetherButton({super.key, this.size = 24});
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(togetherProvider);
    final scheme = Theme.of(context).colorScheme;
    return SpringIconButton(
      tooltip: l10n.listenTogether,
      size: size,
      color: s.connected ? scheme.primary : scheme.onSurfaceVariant,
      onPressed: () => showTogetherSheet(context),
      icon: Icon(s.connected ? Icons.groups_rounded : Icons.group_add_outlined),
    );
  }
}

Future<void> showTogetherSheet(BuildContext context) {
  if (MediaQuery.sizeOf(context).width >= 740) {
    return showDialog<void>(
      context: context,
      useRootNavigator: true,
      builder: (context) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 22),
        shape: RoundedRectangleBorder(borderRadius: context.shape.large),
        clipBehavior: Clip.antiAlias,
        child: const SizedBox(width: 780, child: TogetherSheet()),
      ),
    );
  }
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const TogetherSheet(),
  );
}

class TogetherSheet extends ConsumerStatefulWidget {
  const TogetherSheet({super.key});
  @override
  ConsumerState<TogetherSheet> createState() => _TogetherSheetState();
}

class _TogetherSheetState extends ConsumerState<TogetherSheet> {
  final _code = TextEditingController();
  Timer? _copiedTimer;
  String? _copied;
  bool? _allowInternet;
  String? _inputError;

  Future<void> _paste() async {
    try {
      final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim();
      if (!mounted) return;
      final code = text != null && parseJoinCode(text) != null ? text : findJoinCode(text);
      if (code == null) {
        setState(() => _inputError = l10n.roomNoInvite);
      } else {
        _code.text = code.toUpperCase();
        setState(() => _inputError = null);
      }
    } on Object {
      if (mounted) setState(() => _inputError = l10n.roomClipboardError);
    }
  }

  Future<void> _copy(String text, String kind) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
      if (!mounted) return;
      setState(() => _copied = kind);
      _copiedTimer?.cancel();
      _copiedTimer = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _copied = null);
      });
    } on Object {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(l10n.roomClipboardError)));
      }
    }
  }

  void _join() {
    final raw = _code.text.trim();
    final code = parseJoinCode(raw) != null ? raw : findJoinCode(raw);
    if (code == null) {
      setState(() => _inputError = l10n.thatCodeDoesNotLookRight);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _inputError = null);
    ref.read(togetherProvider.notifier).join(code);
  }

  @override
  void dispose() {
    _copiedTimer?.cancel();
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(togetherProvider);
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final guest = s.role == TogetherRole.guest;
    final lobby = s.role == TogetherRole.none;
    final title = guest && (s.hostName ?? '').isNotEmpty ? l10n.xWith(s.hostName!) : l10n.listenTogether;
    final caption = lobby
        ? l10n.roomLobby
        : guest
        ? (s.status ?? l10n.followingTheHost)
        : (s.overInternet ? l10n.roomOnline : l10n.roomWifi);
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= 630;
            final pad = wide ? 24.0 : 14.0;
            return SmoothScroll(
              key: ValueKey(s.role),
              builder: (scroll) => SingleChildScrollView(
                controller: scroll,
                padding: EdgeInsets.fromLTRB(pad, wide ? 22 : 6, pad, pad),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        if (wide) ...[
                          CircleAvatar(
                            radius: 25,
                            backgroundColor: scheme.surfaceContainerHighest,
                            foregroundColor: scheme.onSurface,
                            child: const Icon(Icons.headphones_rounded, size: 27),
                          ),
                          const SizedBox(width: 14),
                        ],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: (wide ? text.headlineSmall : text.titleLarge)?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Row(
                                children: [
                                  if (!lobby && s.connected) ...[const LedDot(on: true), const SizedBox(width: 7)],
                                  Expanded(
                                    child: Text(
                                      caption,
                                      style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.maybePop(context),
                          tooltip: l10n.close,
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    if (lobby) ..._lobby(s, wide) else ..._room(s, wide),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  List<Widget> _lobby(TogetherState s, bool wide) {
    final ctrl = ref.read(togetherProvider.notifier);
    final settings = ref.watch(settingsProvider);
    final internet = _allowInternet ?? (settings.togetherInternet || settings.relayUrl.trim().isNotEmpty);
    final scheme = Theme.of(context).colorScheme;
    final muted = Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final create = _Panel(
      icon: Icons.podcasts_rounded,
      title: l10n.roomStart,
      children: [
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          dense: true,
          visualDensity: VisualDensity.compact,
          secondary: Icon(internet ? Icons.public_rounded : Icons.wifi_rounded, size: 20),
          title: Text(internet ? l10n.roomOnline : l10n.roomWifi),
          value: internet,
          onChanged: s.busy ? null : (v) => setState(() => _allowInternet = v),
        ),
        Text(internet ? l10n.roomServer : l10n.roomLocal, style: muted),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: s.busy
              ? null
              : () {
                  FocusScope.of(context).unfocus();
                  setState(() => _inputError = null);
                  ctrl.host(allowInternet: internet);
                },
          icon: const Icon(Icons.headphones_rounded, size: 20),
          label: Text(l10n.startASession),
        ),
      ],
    );
    final join = _Panel(
      icon: Icons.group_add_outlined,
      title: l10n.togetherJoinTitle,
      children: [
        TextField(
          key: const Key('room-code'),
          controller: _code,
          enabled: !s.busy,
          textCapitalization: TextCapitalization.characters,
          autocorrect: false,
          enableSuggestions: false,
          onSubmitted: (_) => _join(),
          onChanged: (v) {
            final invite = findJoinCode(v);
            if (invite != null && parseJoinCode(v) == null) _code.text = invite;
            setState(() => _inputError = null);
          },
          decoration: InputDecoration(
            hintText: l10n.friendSCode,
            isDense: true,
            errorText: _inputError,
            errorMaxLines: 2,
            suffixIcon: IconButton(
              tooltip: l10n.roomPaste,
              onPressed: s.busy ? null : _paste,
              icon: const Icon(Icons.content_paste_rounded, size: 18),
            ),
          ),
        ),
        const SizedBox(height: 14),
        FilledButton.tonalIcon(
          onPressed: s.busy || _code.text.trim().isEmpty ? null : _join,
          label: Text(l10n.join),
          icon: const Icon(Icons.arrow_forward_rounded, size: 18),
        ),
        if (!s.busy) const _NearbyList(),
      ],
    );
    return [
      if (s.busy || s.status != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Row(
            children: [
              if (s.busy) ...[
                const SizedBox.square(dimension: 17, child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Text(s.status ?? l10n.starting, style: muted?.copyWith(color: s.error ? scheme.error : null)),
              ),
              if (s.busy) TextButton(onPressed: ctrl.leave, child: Text(l10n.cancel)),
            ],
          ),
        ),
      if (!s.busy) ...[const _NameField(), const SizedBox(height: 14)],
      _Columns(wide: wide, left: create, right: join),
      const SizedBox(height: 14),
      Row(
        children: [
          Icon(Icons.info_outline_rounded, color: scheme.onSurfaceVariant, size: 17),
          const SizedBox(width: 9),
          Expanded(child: Text(l10n.roomSource, style: muted)),
        ],
      ),
    ];
  }

  List<Widget> _room(TogetherState s, bool wide) {
    final ctrl = ref.read(togetherProvider.notifier);
    final host = s.role == TogetherRole.host;
    final code = s.code ?? '';
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final who = [
      if (host)
        SessionPerson('${l10n.roomYou} · ${l10n.togetherHostLabel}', PersonStatus.listening)
      else
        SessionPerson('${s.hostName ?? l10n.friend} · ${l10n.togetherHostLabel}', PersonStatus.listening),
      ...s.who,
    ];
    final people = _Panel(
      icon: Icons.people_alt_outlined,
      title: l10n.roomPeople,
      trailing: Text(fmtNum(who.length), style: text.titleMedium),
      children: [
        for (final p in who) _Person(person: p),
        if (host && s.who.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(l10n.waitingForFriends, style: muted),
          ),
      ],
    );
    final left = host
        ? _Panel(
            icon: Icons.key_rounded,
            title: l10n.roomCode,
            children: [
              Row(
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: SelectableText(
                        code,
                        style: text.displaySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          letterSpacing: 2,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: _copied == 'code' ? l10n.copied : l10n.copy,
                    onPressed: code.isEmpty ? null : () => _copy(code, 'code'),
                    icon: Icon(_copied == 'code' ? Icons.check_rounded : Icons.copy_rounded, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              FilledButton.tonalIcon(
                onPressed: code.isEmpty ? null : () => _copy(ctrl.inviteText(), 'invite'),
                icon: Icon(_copied == 'invite' ? Icons.check_rounded : Icons.ios_share_rounded, size: 18),
                label: Text(_copied == 'invite' ? l10n.copied : l10n.togetherCopyInvite, textAlign: TextAlign.center),
              ),
            ],
          )
        : _Panel(
            icon: Icons.tune_rounded,
            title: l10n.roomControls,
            children: [
              Row(
                children: [
                  Icon(
                    s.control ? Icons.touch_app_rounded : Icons.lock_outline_rounded,
                    size: 19,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      s.control ? l10n.togetherYouCanControl : l10n.togetherOnlyHostControls(s.hostName ?? l10n.friend),
                      style: text.bodyMedium,
                    ),
                  ),
                ],
              ),
              if (s.eqOffered)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.followSessionEq),
                  subtitle: Text(l10n.followSessionEqHint),
                  value: s.syncEq,
                  onChanged: s.connected ? ctrl.setSyncEq : null,
                ),
              if (s.connected) ...[
                const SizedBox(height: 16),
                FilledButton.tonalIcon(
                  icon: const Icon(Icons.playlist_add_rounded),
                  label: Text(l10n.keepQueue, textAlign: TextAlign.center),
                  onPressed: () {
                    final ids = ctrl.matchedQueueIds;
                    if (ids.isNotEmpty) {
                      showAddToPlaylistDialog(context, ref, ids);
                    } else {
                      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(l10n.nothingPlaying)));
                    }
                  },
                ),
              ],
            ],
          );
    return [
      if (s.missingSong == null)
        _NowPlaying(canControl: s.connected && (host || s.control), wide: wide)
      else ...[
        Text(l10n.missing(s.missingSong!), style: text.bodyMedium?.copyWith(color: scheme.error)),
        const SizedBox(height: 6),
        _missingAction(ctrl),
      ],
      const SizedBox(height: 14),
      _Columns(wide: wide, left: left, right: people),
      if (host) ...[
        const SizedBox(height: 14),
        _Columns(
          wide: wide,
          left: SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.togetherFriendsControl, style: text.titleSmall),
            subtitle: Text(l10n.togetherFriendsControlHint, style: muted),
            value: s.control,
            onChanged: ctrl.setGuestControl,
          ),
          right: SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.shareSessionEq, style: text.titleSmall),
            subtitle: Text(l10n.roomEqHint, style: muted),
            value: s.syncEq,
            onChanged: ctrl.setSyncEq,
          ),
        ),
      ],
      const SizedBox(height: 12),
      Align(
        alignment: Alignment.centerRight,
        child: TextButton.icon(
          style: TextButton.styleFrom(foregroundColor: scheme.error),
          onPressed: ctrl.leave,
          icon: Icon(host ? Icons.stop_circle_outlined : Icons.logout_rounded, size: 18),
          label: Text(host ? l10n.endSession : l10n.leave),
        ),
      ),
    ];
  }

  Widget _missingAction(TogetherController ctrl) {
    if (ref.watch(onlineHubProvider).playable.isNotEmpty) {
      return Text(l10n.addTheSongToYourLibrary);
    }
    return FilledButton.tonalIcon(
      icon: const Icon(Icons.travel_explore_rounded),
      label: Text(l10n.togetherFindOnYoutube),
      onPressed: () async {
        final hub = ref.read(onlineHubProvider);
        final ok = await showDialog<bool>(
          context: context,
          useRootNavigator: true,
          builder: (c) => AlertDialog(
            title: Text(l10n.turnOnTheYoutubeExtractor),
            content: Text(l10n.thisPlaysYoutubeAudioInsidePrism),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: Text(l10n.cancel)),
              FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(l10n.iUnderstandTurnOn)),
            ],
          ),
        );
        if (ok != true || !mounted) return;
        await hub.setFlags(hub.flags.copyWith(youtubeExtractor: true));
        if (mounted) ctrl.findMissingOnline();
      },
    );
  }
}

class _Columns extends StatelessWidget {
  const _Columns({required this.wide, required this.left, required this.right});
  final bool wide;
  final Widget left, right;
  @override
  Widget build(BuildContext context) => wide
      ? Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: left),
            const SizedBox(width: 16),
            Expanded(child: right),
          ],
        )
      : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [left, const SizedBox(height: 12), right]);
}

class _Panel extends StatelessWidget {
  const _Panel({required this.icon, required this.title, required this.children, this.trailing});
  final IconData icon;
  final String title;
  final List<Widget> children;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GlassPanel(
      color: theme.colorScheme.surfaceContainerLow,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(width: 9),
              Expanded(
                child: Text(title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    );
  }
}

class _NowPlaying extends ConsumerWidget {
  const _NowPlaying({required this.canControl, required this.wide});
  final bool canControl, wide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(currentTrackProvider);
    final playing = ref.watch(isPlayingProvider);
    final theme = Theme.of(context);
    if (current == null) {
      return Text(l10n.roomEmpty, style: theme.textTheme.bodyMedium);
    }
    final controls = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: l10n.previous,
          icon: const Icon(Icons.skip_previous_rounded),
          onPressed: () => ref.read(playerControllerProvider).skipPrevious(),
        ),
        IconButton.filled(
          tooltip: playing ? l10n.pause : l10n.play,
          icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
          onPressed: () => ref.read(playerControllerProvider).togglePlay(),
        ),
        IconButton(
          tooltip: l10n.next,
          icon: const Icon(Icons.skip_next_rounded),
          onPressed: () => ref.read(playerControllerProvider).skipNext(),
        ),
      ],
    );
    return GlassPanel(
      color: theme.colorScheme.surfaceContainerHigh,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      child: Column(
        children: [
          Row(
            children: [
              Artwork(path: current.artworkPath, size: wide ? 72 : 54, seed: current.album),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      current.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: (wide ? theme.textTheme.titleLarge : theme.textTheme.titleMedium)?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      current.displayArtist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              if (canControl && wide) controls,
            ],
          ),
          const SizedBox(height: 10),
          Consumer(
            builder: (context, ref, _) {
              final engine = ref.watch(engineStateProvider).value;
              final decoded = engine?.duration ?? Duration.zero;
              final duration = decoded > Duration.zero ? decoded : current.duration;
              final pos = engine?.position ?? Duration.zero;
              if (duration <= Duration.zero) return const SizedBox.shrink();
              final style = theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              );
              return Row(
                children: [
                  Text(formatDuration(pos), style: style),
                  const SizedBox(width: 10),
                  Expanded(
                    child: LinearProgressIndicator(
                      minHeight: 3,
                      borderRadius: context.shape.small,
                      value: (pos.inMilliseconds / duration.inMilliseconds).clamp(0, 1),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(formatDuration(duration), style: style),
                ],
              );
            },
          ),
          if (canControl && !wide) Padding(padding: const EdgeInsets.only(top: 6), child: controls),
        ],
      ),
    );
  }
}

class _Person extends StatelessWidget {
  const _Person({required this.person});
  final SessionPerson person;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final name = person.name.trim().isEmpty ? l10n.friend : person.name;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          CircleAvatar(
            radius: 15,
            backgroundColor: scheme.surfaceContainerHighest,
            foregroundColor: scheme.onSurface,
            child: Text(name.characters.first.toUpperCase(), style: theme.textTheme.labelMedium),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyMedium),
          ),
          const SizedBox(width: 8),
          switch (person.status) {
            PersonStatus.listening => Semantics(label: l10n.roomPeopleActive, child: const LedDot(on: true)),
            PersonStatus.finding => const SizedBox.square(
              dimension: 12,
              child: CircularProgressIndicator(strokeWidth: 1.5),
            ),
            PersonStatus.missing => Icon(Icons.music_off_rounded, size: 16, color: scheme.error),
          },
          if (person.status != PersonStatus.listening) ...[
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                person.status == PersonStatus.missing ? l10n.togetherStatusMissing : l10n.togetherStatusFinding,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: person.status == PersonStatus.missing ? scheme.error : scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// "Your name" right where it matters: friends see it in their list.
class _NameField extends ConsumerWidget {
  const _NameField();

  @override
  Widget build(BuildContext context, WidgetRef ref) => TextFormField(
    initialValue: ref.read(settingsProvider).togetherName,
    maxLength: 32,
    decoration: InputDecoration(
      labelText: l10n.yourNameInASession,
      hintText: l10n.theNameOfThisDevice,
      isDense: true,
      counterText: '',
      prefixIcon: const Icon(Icons.badge_outlined, size: 20),
    ),
    onChanged: (v) => ref.read(settingsProvider.notifier).update((s) => s.copyWith(togetherName: v.trim())),
  );
}

/// Sessions on this network: one click, no code.
class _NearbyList extends ConsumerWidget {
  const _NearbyList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(nearbySessionsProvider).value ?? const <NearbySession>[];
    if (list.isEmpty) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.onThisNetwork, style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
          for (final n in list)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.podcasts_rounded),
              title: Text(n.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: n.song.isEmpty
                  ? null
                  : Text(
                      n.song,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
              trailing: IconButton(
                tooltip: l10n.join,
                onPressed: () => ref.read(togetherProvider.notifier).join(n.room, direct: n.address),
                icon: const Icon(Icons.arrow_forward_rounded),
              ),
            ),
        ],
      ),
    );
  }
}
