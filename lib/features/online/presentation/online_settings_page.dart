import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/motion/smooth_scroll.dart';
import '../../../core/widgets/led_dot.dart';
import '../../settings/presentation/settings_widgets.dart';
import '../../library/presentation/widgets/library_widgets.dart';
import '../application/import_flow.dart';
import '../application/online_hub.dart';
import '../application/online_providers.dart';
import '../domain/external_track.dart';
import '../domain/online_error.dart';
import '../services/music_service_module.dart';
import '../services/soundcloud/soundcloud_module.dart';
import '../services/spotify/spotify_module.dart';
import '../services/yandex/yandex_module.dart';
import 'personal_use_chip.dart';
import 'import_saving.dart';
import '../../../l10n/l10n.dart';

final _legacyYandexLogin = FutureProvider.autoDispose<bool>((ref) async {
  final store = ref.watch(onlineHubProvider).tokens;
  return (await store.read(YandexModule.tokenKey))?.isNotEmpty == true;
});

void _toast(BuildContext context, String msg) =>
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(msg), duration: const Duration(seconds: 4)));

/// Keep developer setup and cache management off the main list.
enum _Pane { services, offline, keys }

class OnlineSettingsPage extends ConsumerStatefulWidget {
  const OnlineSettingsPage({super.key, this.initialPanel});
  final String? initialPanel;
  @override
  ConsumerState<OnlineSettingsPage> createState() => _OnlineSettingsState();
}

class _OnlineSettingsState extends ConsumerState<OnlineSettingsPage> {
  late _Pane pane = _Pane.values.where((p) => p.name == widget.initialPanel).firstOrNull ?? _Pane.services;
  late OnlineService? expanded = OnlineService.byName(widget.initialPanel) ?? OnlineService.youtube;

  @override
  Widget build(BuildContext context) {
    ref.watch(onlineRevisionProvider);
    final hub = ref.watch(onlineHubProvider);
    final config = hub.config;
    const services = [
      OnlineService.youtube,
      OnlineService.audius,
      OnlineService.soundcloud,
      OnlineService.deezer,
      OnlineService.appleMusic,
      OnlineService.spotify,
      OnlineService.yandex,
    ];
    // A settings search opens the requested service first, even on a phone.
    final initial = OnlineService.byName(widget.initialPanel);
    final ordered = initial != null && services.contains(initial)
        ? [initial, ...services.where((s) => s != initial)]
        : services;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(backgroundColor: Colors.transparent, title: Text(l10n.onlineServices)),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 840),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 2, 14, 12),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final item in _Pane.values)
                      ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        avatar: item == _Pane.keys && config.error != null
                            ? Icon(Icons.error_outline_rounded, color: Theme.of(context).colorScheme.error, size: 16)
                            : null,
                        label: Text(switch (item) {
                          _Pane.services => l10n.services,
                          _Pane.offline => l10n.offline,
                          _Pane.keys => l10n.servicesKeys,
                        }),
                        showCheckmark: false,
                        selected: item == pane,
                        onSelected: (_) => setState(() => pane = item),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: SmoothListView(
                  key: ValueKey(pane),
                  padding: EdgeInsets.fromLTRB(14, 0, 14, bottomInset(context)),
                  children: [
                    if (pane == _Pane.services)
                      SettingsGroup(
                        children: [
                          for (final s in ordered)
                            _ServiceCard(
                              key: ValueKey(s),
                              service: s,
                              expanded: expanded == s,
                              toggle: () => setState(() => expanded = expanded == s ? null : s),
                              setup: () => setState(() => pane = _Pane.keys),
                            ),
                        ],
                      ),
                    if (pane == _Pane.offline)
                      SettingsGroup(title: l10n.settingsCache, children: const [_CacheSection()]),
                    if (pane == _Pane.keys) ...[
                      SettingsGroup(
                        title: l10n.servicesKeysInfo,
                        children: [
                          ListTile(
                            leading: const Icon(Icons.key_rounded),
                            title: Text(l10n.apiKeysFile),
                            subtitle: SelectableText('${config.path ?? '-'}\n${l10n.keysLocalOnly}'),
                            isThreeLine: true,
                          ),
                          if (config.error != null)
                            ListTile(
                              leading: Icon(Icons.error_outline_rounded, color: Theme.of(context).colorScheme.error),
                              title: Text(config.error!),
                            ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                FilledButton.tonalIcon(
                                  icon: const Icon(Icons.note_add_rounded),
                                  label: Text(l10n.createFile),
                                  onPressed: () async {
                                    try {
                                      final path = await hub.configLoader.createTemplate();
                                      await hub.reloadConfig();
                                      if (context.mounted) _toast(context, l10n.templateAtFillInYourKeys(path));
                                    } on Object catch (e) {
                                      if (context.mounted) _toast(context, describeOnlineError(e));
                                    }
                                  },
                                ),
                                if (Platform.isWindows)
                                  OutlinedButton.icon(
                                    icon: const Icon(Icons.folder_open_rounded),
                                    label: Text(l10n.openFolder),
                                    onPressed: () async {
                                      try {
                                        if (await launchUrl(
                                          Uri.file(File(config.path ?? hub.configLoader.defaultFile.path).parent.path),
                                        )) {
                                          return;
                                        }
                                      } on Object {
                                        /* show the hint below */
                                      }
                                      if (context.mounted) _toast(context, l10n.couldNotOpenTheBrowser);
                                    },
                                  ),
                                OutlinedButton.icon(
                                  icon: const Icon(Icons.refresh_rounded),
                                  label: Text(l10n.reload),
                                  onPressed: () async {
                                    await hub.reloadConfig();
                                    if (context.mounted) _toast(context, l10n.configReloaded);
                                  },
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 12),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _describe(OnlineService s) => switch (s) {
  OnlineService.spotify => l10n.importPlaylistsLikedSongsAndSaved,
  OnlineService.youtube => l10n.searchPlaylistsPlaybackYoutubeYoutubeMusic,
  OnlineService.soundcloud => l10n.searchLikesAndPlaylistsPlaybackWhere,
  OnlineService.audius => l10n.audiusDescribe,
  OnlineService.deezer => l10n.catalogDeezerHint,
  OnlineService.appleMusic => l10n.catalogAppleHint,
  OnlineService.yandex => l10n.yandexDescribe,
  OnlineService.file => '',
};

class _ServiceCard extends ConsumerStatefulWidget {
  const _ServiceCard({
    super.key,
    required this.service,
    required this.expanded,
    required this.toggle,
    required this.setup,
  });
  final bool expanded;
  final VoidCallback toggle, setup;
  final OnlineService service;

  @override
  ConsumerState<_ServiceCard> createState() => _ServiceCardState();
}

class _ServiceCardState extends ConsumerState<_ServiceCard> {
  bool _busy = false;

  Future<void> _connect(MusicServiceModule m) async {
    setState(() => _busy = true);
    _toast(context, l10n.finishTheLoginInYourBrowser(widget.service.label));
    try {
      final a = await m.connect();
      if (mounted) _toast(context, l10n.connectedAs(a.name));
    } on Object catch (e) {
      if (mounted) _toast(context, describeOnlineError(e));
    } finally {
      if (mounted) ref.read(onlineHubProvider).notify();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setExtractor(OnlineHub hub, bool on) async {
    if (on) {
      final ok = await showDialog<bool>(
        context: context,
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
    }
    try {
      await hub.setFlags(hub.flags.copyWith(youtubeExtractor: on));
    } on Object catch (e) {
      if (mounted) _toast(context, describeOnlineError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(onlineRevisionProvider);
    final hub = ref.watch(onlineHubProvider);
    final s = widget.service;
    final status = hub.status(s);
    final m = hub.module(s);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final account =
        s != OnlineService.yandex && m != null && m.features.contains(ModuleFeature.login) && widget.expanded
        ? ref.watch(accountProvider(s))
        : null;
    final personal = const {OnlineService.appleMusic, OnlineService.yandex, OnlineService.spotify}.contains(s);

    final legacy = s == OnlineService.yandex && ref.watch(_legacyYandexLogin).value == true;
    final label = switch (status.state) {
      ModuleState.off => l10n.xOff,
      ModuleState.notConfigured => l10n.servicesSetup,
      ModuleState.failed => l10n.servicesIssue,
      ModuleState.ready => account?.value?.name ?? l10n.ready,
    };
    String? redirect;
    if (m is SpotifyModule) redirect = m.redirectUri;
    if (m is SoundcloudModule) redirect = m.redirectUri;
    final open = widget.expanded || _busy;
    final detail = status.message;
    final enabled = hub.flags.enabled(s);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: _busy ? null : widget.toggle,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(13, 16, 4, 16),
                  child: Row(
                    children: [
                      Icon(
                        open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                        color: scheme.onSurfaceVariant,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 10,
                          runSpacing: 4,
                          children: [
                            Text(s.label, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (status.state == ModuleState.ready) ...[const LedDot(), const SizedBox(width: 5)],
                                if (status.state == ModuleState.notConfigured ||
                                    status.state == ModuleState.failed) ...[
                                  Icon(
                                    status.state == ModuleState.failed
                                        ? Icons.error_outline_rounded
                                        : Icons.key_rounded,
                                    size: 14,
                                    color: status.state == ModuleState.failed ? scheme.error : scheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 4),
                                ],
                                Flexible(
                                  child: Text(
                                    label,
                                    style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Semantics(
                label: s.label,
                child: Switch(
                  value: enabled,
                  onChanged: _busy
                      ? null
                      : (v) async {
                          try {
                            await hub.setFlags(hub.flags.withService(s, v));
                            if (v && mounted && !open) widget.toggle();
                          } on Object catch (e) {
                            if (context.mounted) _toast(context, describeOnlineError(e));
                          }
                        },
                ),
              ),
            ),
          ],
        ),
        if (open) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (personal) const Padding(padding: EdgeInsets.only(bottom: 6), child: PersonalUseChip()),
                Text(_describe(s), style: text.bodyMedium),
                if (detail != null && detail.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  SelectableText(
                    detail,
                    style: text.bodySmall?.copyWith(
                      color: status.state == ModuleState.failed ? scheme.error : scheme.onSurfaceVariant,
                    ),
                  ),
                ],
                if (status.state == ModuleState.notConfigured || redirect != null)
                  TextButton.icon(
                    icon: const Icon(Icons.key_rounded, size: 16),
                    onPressed: widget.setup,
                    label: Text(l10n.servicesKeys),
                  ),
              ],
            ),
          ),
          if (redirect != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
              child: Row(
                children: [
                  Expanded(child: Text(l10n.redirectUriToRegister(redirect), style: text.bodySmall)),
                  IconButton(
                    tooltip: l10n.copy,
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    onPressed: () async {
                      try {
                        await Clipboard.setData(ClipboardData(text: redirect!));
                        if (context.mounted) _toast(context, l10n.copied);
                      } on Object {
                        if (context.mounted) _toast(context, l10n.roomClipboardError);
                      }
                    },
                  ),
                ],
              ),
            ),
          if (s == OnlineService.youtube && hub.flags.youtube)
            SwitchListTile(
              title: Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [Text(l10n.youtubeExtractor), PersonalUseChip()],
              ),
              subtitle: Text(l10n.playbackOfflineCopiesSearchWithoutAn),
              value: hub.flags.youtubeExtractor,
              onChanged: (v) => _setExtractor(hub, v),
            ),
          if (legacy)
            TextButton(
              onPressed: () async {
                try {
                  await hub.tokens.delete(YandexModule.tokenKey);
                  if (mounted) ref.invalidate(_legacyYandexLogin);
                } on Object catch (e) {
                  if (context.mounted) _toast(context, describeOnlineError(e));
                }
              },
              child: Text(l10n.importForgetOldLogin),
            ),
          if (account != null)
            SettingsTile(
              icon: Icons.account_circle_rounded,
              title: switch (account) {
                AsyncValue(:final value?) =>
                  value.detail == null
                      ? l10n.connectedAs(value.name)
                      : l10n.connectedAsWithDetail(value.name, value.detail!),
                AsyncValue(:final error?) => describeOnlineError(error),
                AsyncValue(isLoading: true) => l10n.checking,
                _ => l10n.notConnected,
              },
              trailing: _busy
                  ? const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2.5))
                  : (account.value != null
                        ? TextButton(
                            onPressed: () async {
                              setState(() => _busy = true);
                              try {
                                await ref.read(importFlowProvider).disconnect(m!);
                              } on Object catch (e) {
                                if (context.mounted) _toast(context, describeOnlineError(e));
                              } finally {
                                if (mounted) setState(() => _busy = false);
                              }
                            },
                            child: Text(l10n.disconnect),
                          )
                        : FilledButton(onPressed: () => _connect(m!), child: Text(l10n.connect))),
            ),

          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _CacheSection extends ConsumerStatefulWidget {
  const _CacheSection();

  @override
  ConsumerState<_CacheSection> createState() => _CacheSectionState();
}

class _CacheSectionState extends ConsumerState<_CacheSection> {
  int? _size;
  int? _limit;
  StreamSubscription<String>? _changes;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _refresh();
    _changes = ref.read(streamCacheProvider).changes.listen((_) {
      _timer?.cancel();
      _timer = Timer(const Duration(milliseconds: 250), _refresh);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _changes?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final s = await ref.read(streamCacheProvider).sizeBytes();
    if (mounted) setState(() => _size = s);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(onlineRevisionProvider);
    final hub = ref.watch(onlineHubProvider);
    final f = hub.flags;
    final mb = _size == null ? '…' : fmtNum((_size! / 1024 / 1024), 0);
    final limit = _limit ?? f.cacheLimitMb;
    final cache = ref.watch(streamCacheProvider);
    final transfers = [...cache.pendingTracks, ...cache.failedTracks];
    return Column(
      children: [
        const ImportSavingSwitch(),
        SwitchListTile(
          secondary: const Icon(Icons.download_for_offline_rounded),
          title: Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [Text(l10n.keepPlayedSongsOffline), PersonalUseChip()],
          ),
          subtitle: Text(f.youtubeExtractor ? l10n.savesACopyOfYoutubeSongs : l10n.needsTheYoutubeExtractor),
          value: f.offlineCache,
          onChanged: f.youtubeExtractor ? (v) => hub.setFlags(f.copyWith(offlineCache: v)) : null,
        ),
        ListTile(
          leading: const Icon(Icons.storage_rounded),
          title: Text(l10n.offlineCopiesMbOfGb(mb, fmtNum((limit / 1024), 1))),
          subtitle: Slider(
            value: limit.toDouble().clamp(256, 20480),
            min: 256,
            max: 20480,
            divisions: 79,
            label: l10n.gb(fmtNum((limit / 1024), 1)),
            // Persist on release only.
            onChanged: (v) => setState(() => _limit = v.round()),
            onChangeEnd: (v) => hub.setFlags(hub.flags.copyWith(cacheLimitMb: v.round())),
          ),
          trailing: TextButton(
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: Text(l10n.servicesClear),
                  content: Text(l10n.servicesClearHint),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.cancel)),
                    FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.clear)),
                  ],
                ),
              );
              if (ok != true || !mounted) return;
              try {
                await ref.read(streamCacheProvider).clear();
                if (mounted) await _refresh();
              } on Object catch (e) {
                if (context.mounted) _toast(context, describeOnlineError(e));
              }
            },
            child: Text(l10n.clear),
          ),
        ),
        if (transfers.isNotEmpty)
          ExpansionTile(
            leading: Icon(cache.pendingCount > 0 ? Icons.downloading_rounded : Icons.error_outline_rounded),
            title: Text(
              '${l10n.cacheWaiting} · ${fmtNum(cache.pendingCount)}     ${l10n.cacheFailures} · ${fmtNum(cache.failures)}',
            ),
            subtitle: cache.failures > 0 ? Text(l10n.cacheFailed) : null,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 270),
                child: ListView.builder(
                  primary: false,
                  shrinkWrap: true,
                  itemCount: transfers.length,
                  itemBuilder: (context, index) {
                    final track = transfers[index];
                    final active = cache.isDownloading(track);
                    final service = hub.playable.where((m) => m.playableSourceId == track.sourceId).firstOrNull;
                    return ListTile(
                      dense: true,
                      title: Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(track.displayArtist, maxLines: 1, overflow: TextOverflow.ellipsis),
                      leading: Icon(active ? Icons.downloading_rounded : Icons.error_outline_rounded),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!active && service != null)
                            IconButton(
                              tooltip: l10n.cacheRetry,
                              icon: const Icon(Icons.refresh_rounded),
                              onPressed: () => cache.download(track, service),
                            ),
                          IconButton(
                            tooltip: active ? l10n.cacheCancel : l10n.close,
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => cache.cancelPending(track),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
      ],
    );
  }
}
