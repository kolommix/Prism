import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/motion/smooth_scroll.dart';
import '../../../core/theme/prism_theme_extensions.dart';
import '../../../core/widgets/artwork.dart';
import '../../lyrics/application/lyrics_providers.dart';
import '../../online/application/online_providers.dart';
import '../../online/domain/external_track.dart';
import '../../online/domain/online_error.dart';
import '../../online/services/music_service_module.dart';
import '../../player/application/player_providers.dart';
import '../../player/presentation/widgets/waveform_seek_bar.dart' show formatDuration;
import '../application/library_providers.dart';
import '../domain/track.dart';
import 'widgets/library_widgets.dart';
import 'widgets/track_tile.dart';
import '../../../l10n/l10n.dart';

/// Keep the same scope as the retained query, including on route changes.
/// Otherwise revisiting a library-only lookup would send it to the network.
final _hiddenSearchSources = Provider<Set<OnlineService?>>(
  (ref) => {OnlineService.appleMusic, OnlineService.deezer, OnlineService.spotify, OnlineService.audius},
);

/// One search box with independent results and failures for each source.
class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  final _controller = TextEditingController();
  Timer? _debounce;

  late final _hidden = ref.read(_hiddenSearchSources);
  final _expanded = <OnlineService?>{};
  bool _enabling = false;

  Future<void> _toggle(OnlineService? service, bool on) async {
    if (_enabling) return;
    final hub = ref.read(onlineHubProvider);
    if (service != null && on && !hub.flags.enabled(service)) {
      _enabling = true;
      try {
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(l10n.catalogEnable(service.label)),
            content: Text(
              '${service == OnlineService.audius
                  ? l10n.audiusDescribe
                  : service == OnlineService.appleMusic
                  ? l10n.catalogAppleHint
                  : l10n.catalogSourceHint}\n\n${l10n.catalogSearchSource}',
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.cancel)),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.catalogActivate)),
            ],
          ),
        );
        if (ok != true || !mounted) return;
        await hub.setFlags(hub.flags.withService(service, true));
      } on Object catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(describeOnlineError(e))));
        return;
      } finally {
        _enabling = false;
      }
    }
    if (!mounted) return;
    setState(() {
      _expanded.clear();
      if (on) {
        _hidden.remove(service);
      } else {
        _hidden.add(service);
      }
    });
  }

  void _local(ExternalTrack song) {
    _debounce?.cancel();
    final query = song.title;
    setState(() {
      _hidden
        ..clear()
        ..addAll(OnlineService.values);
      _expanded.clear();
      _controller.value = TextEditingValue(
        text: query,
        selection: TextSelection.collapsed(offset: query.length),
      );
    });
    ref.read(searchQueryProvider.notifier).set(query);
  }

  Future<void> _open(Uri url) async {
    try {
      if (await ref.read(onlineHubProvider).launch(url)) return;
    } on Object {
      /* The browser could not be opened. */
    }
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(l10n.couldNotOpenTheBrowser)));
  }

  void _web(OnlineService s) {
    final q = _controller.text.trim();
    if (q.isEmpty) return;
    final url = switch (s) {
      OnlineService.yandex => Uri.https('music.yandex.ru', '/search', {'text': q}),
      OnlineService.spotify => Uri(scheme: 'https', host: 'open.spotify.com', pathSegments: ['search', q]),
      OnlineService.soundcloud => Uri.https('soundcloud.com', '/search/sounds', {'q': q}),
      OnlineService.youtube => Uri.https('www.youtube.com', '/results', {'search_query': q}),
      _ => null,
    };
    if (url != null) unawaited(_open(url));
  }

  @override
  void initState() {
    super.initState();
    _controller.text = ref.read(searchQueryProvider);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String q) {
    _debounce?.cancel();
    _expanded.clear();
    _debounce = Timer(const Duration(milliseconds: 150), () => ref.read(searchQueryProvider.notifier).set(q));
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final results = ref.watch(searchResultsProvider);
    final query = ref.watch(searchQueryProvider);
    ref.watch(onlineRevisionProvider);
    final hub = ref.watch(onlineHubProvider);
    final streaming = hub.searchable.map((m) => m.service).toSet();
    final sources = <OnlineService>{
      ...streaming,
      OnlineService.audius,
      OnlineService.deezer,
      OnlineService.appleMusic,
      if (hub.module(OnlineService.spotify) != null) OnlineService.spotify,
    };
    final showLocal = !_hidden.contains(null);
    final online = sources.where((s) => !_hidden.contains(s) && hub.module(s) != null).toList();
    final multi = online.length + (showLocal ? 1 : 0) > 1;
    final theme = Theme.of(context);
    final text = theme.textTheme;
    final scheme = theme.colorScheme;
    Widget note(String msg) => SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 8),
        child: Text(msg, style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
      ),
    );
    Widget header(String title, IconData icon, {bool catalog = false}) => SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 6),
        child: Row(
          children: [
            Icon(icon, size: 17, color: scheme.onSurfaceVariant),
            const SizedBox(width: 8),
            Expanded(
              child: Text(title, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
            ),
            if (catalog) Text(l10n.catalogMode, style: text.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
          ],
        ),
      ),
    );
    void expand(OnlineService? source) => setState(() {
      if (!_expanded.remove(source)) _expanded.add(source);
    });
    final canBrowse = _controller.text.trim().isNotEmpty;
    final linkColor = canBrowse ? scheme.onSurface : theme.disabledColor;
    final sites = PopupMenuButton<OnlineService>(
      tooltip: l10n.catalogOnWeb,
      position: PopupMenuPosition.under,
      borderRadius: context.shape.medium,
      enabled: canBrowse,
      onSelected: _web,
      itemBuilder: (_) => [
        for (final s in const [
          OnlineService.yandex,
          OnlineService.spotify,
          OnlineService.soundcloud,
          OnlineService.youtube,
        ])
          PopupMenuItem(
            value: s,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.open_in_new_rounded, size: 17),
                const SizedBox(width: 9),
                Flexible(child: Text(s == OnlineService.yandex ? l10n.catalogOpenYandex : l10n.catalogOpen(s.label))),
              ],
            ),
          ),
      ],
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: scheme.outlineVariant),
          borderRadius: context.shape.medium,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: IconTheme.merge(
            data: IconThemeData(size: 17, color: linkColor),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.open_in_new_rounded),
                const SizedBox(width: 7),
                Text(l10n.catalogOnSite, style: text.labelLarge?.copyWith(color: linkColor)),
                const SizedBox(width: 3),
                const Icon(Icons.expand_more_rounded),
              ],
            ),
          ),
        ),
      ),
    );
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: SmoothCustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: LayoutBuilder(
                builder: (context, c) {
                  final compact = c.maxWidth < 520 * MediaQuery.textScalerOf(context).scale(14) / 14;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _controller,
                                onChanged: _onChanged,
                                textInputAction: TextInputAction.search,
                                onSubmitted: (q) {
                                  _debounce?.cancel();
                                  ref.read(searchQueryProvider.notifier).set(q);
                                },
                                decoration: InputDecoration(
                                  hintText: compact ? l10n.catalogSearchHint : l10n.songsArtistsAlbums,
                                  prefixIcon: const Icon(Icons.search_rounded),
                                  suffixIcon: _controller.text.isEmpty
                                      ? null
                                      : IconButton(
                                          tooltip: l10n.close,
                                          icon: const Icon(Icons.close_rounded),
                                          onPressed: () {
                                            _controller.clear();
                                            _onChanged('');
                                          },
                                        ),
                                ),
                              ),
                            ),
                            if (!compact) ...[const SizedBox(width: 10), sites],
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            for (final s in <OnlineService?>[null, ...sources])
                              FilterChip(
                                showCheckmark: false,
                                visualDensity: VisualDensity.compact,
                                label: Text(s?.label ?? l10n.xLibrary),
                                selected: s == null ? showLocal : online.contains(s),
                                onSelected: (on) => _toggle(s, on),
                                tooltip: s == null
                                    ? l10n.yourLibrary
                                    : s == OnlineService.audius || streaming.contains(s)
                                    ? l10n.catalogOnline
                                    : l10n.catalogSourceHint,
                              ),
                            if (compact) sites,
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            if (!showLocal && online.isEmpty)
              note(l10n.catalogChoose)
            else if (query.trim().isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.manage_search_rounded, size: 46, color: scheme.onSurfaceVariant),
                        const SizedBox(height: 12),
                        Text(
                          online.isEmpty
                              ? l10n.typeToSearchYourLibrary
                              : showLocal
                              ? l10n.typeToSearchYourLibraryAnd
                              : l10n.catalogEnterOnline,
                          textAlign: TextAlign.center,
                          style: text.titleMedium,
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else ...[
              if (showLocal) ...[
                if (online.isNotEmpty) header(l10n.yourLibrary, Icons.library_music_rounded),
                switch (results) {
                  AsyncValue(:final value?) when value.isEmpty => note(l10n.nothingFoundInYourLibrary),
                  AsyncValue(:final value?) => SliverAnimatedOpacity(
                    opacity: results.isLoading ? .6 : 1,
                    duration: context.motion.d(PrismMotion.short),
                    sliver: SliverMainAxisGroup(
                      slivers: [
                        TrackSliverList(tracks: value, visibleLimit: multi && !_expanded.contains(null) ? 5 : null),
                        if (multi && value.length > 5)
                          _More(onTap: () => expand(null), expanded: _expanded.contains(null)),
                      ],
                    ),
                  ),
                  AsyncValue(:final error?) => note('$error'),
                  _ => const SliverToBoxAdapter(child: LinearProgressIndicator()),
                },
              ],
              if (query.trim().length < 2 && online.isNotEmpty)
                note(l10n.catalogMinChars)
              else
                for (final s in online) ...[
                  header(
                    s.label,
                    hub.module(s)!.features.contains(ModuleFeature.stream)
                        ? Icons.headphones_rounded
                        : Icons.album_outlined,
                    catalog: !hub.module(s)!.features.contains(ModuleFeature.stream),
                  ),
                  _SearchHits(
                    key: ValueKey(s),
                    service: s,
                    query: query,
                    catalog: !streaming.contains(s),
                    canPlay: hub.module(s)!.features.contains(ModuleFeature.stream),
                    limit: multi ? 5 : 100,
                    expanded: _expanded.contains(s),
                    onExpand: () => expand(s),
                    onLocal: _local,
                    onOpen: _open,
                  ),
                ],
              if (showLocal) _LyricsResults(query: query, online: online.contains(OnlineService.youtube)),
            ],
            SliverPadding(padding: EdgeInsets.only(bottom: bottomInset(context))),
          ],
        ),
      ),
    );
  }
}

class _More extends StatelessWidget {
  const _More({required this.onTap, required this.expanded});
  final VoidCallback onTap;
  final bool expanded;
  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(
    child: Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(left: 12),
        child: TextButton.icon(
          onPressed: onTap,
          icon: Icon(expanded ? Icons.expand_less : Icons.expand_more, size: 18),
          label: Text(expanded ? l10n.catalogFewer : l10n.catalogMore),
        ),
      ),
    ),
  );
}

class _SearchHits extends ConsumerWidget {
  const _SearchHits({
    super.key,
    required this.service,
    required this.query,
    required this.catalog,
    required this.canPlay,
    required this.limit,
    required this.expanded,
    required this.onExpand,
    required this.onLocal,
    required this.onOpen,
  });
  final OnlineService service;
  final String query;
  final bool catalog, canPlay, expanded;
  final int limit;
  final VoidCallback onExpand;
  final ValueChanged<ExternalTrack> onLocal;
  final ValueChanged<Uri> onOpen;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final request = (service: service, query: query);
    final stream = catalog ? null : ref.watch(onlineSearchProvider(request));
    final links = catalog ? ref.watch(catalogSearchProvider(request)) : null;
    final response = stream ?? links!;
    if (response.isLoading) {
      return const SliverToBoxAdapter(
        child: Padding(padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12), child: LinearProgressIndicator()),
      );
    }
    if (response.error case final error?) {
      return SliverToBoxAdapter(
        child: ListTile(
          leading: Icon(Icons.cloud_off_rounded, color: Theme.of(context).colorScheme.error),
          title: Text(describeOnlineError(error)),
          trailing: IconButton(
            tooltip: l10n.tryAgain,
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () {
              if (catalog) {
                ref.invalidate(catalogSearchProvider(request));
              } else {
                ref.invalidate(onlineSearchProvider(request));
              }
            },
          ),
        ),
      );
    }
    final tracks = stream?.value ?? const <Track>[];
    final songs = links?.value ?? const <ExternalTrack>[];
    final length = catalog ? songs.length : tracks.length;
    if (length == 0) {
      return SliverToBoxAdapter(
        child: Padding(padding: const EdgeInsets.fromLTRB(17, 8, 17, 8), child: Text(l10n.nothingFound)),
      );
    }
    return SliverMainAxisGroup(
      slivers: [
        SliverList.builder(
          itemCount: expanded ? length : length.clamp(0, limit),
          itemBuilder: (_, i) {
            if (canPlay && !catalog) {
              return TrackTile(
                track: tracks[i],
                onTap: () => playTracksAnywhere(ref, tracks, startIndex: i),
              );
            }
            final item = catalog
                ? songs[i]
                : ExternalTrack(
                    service: service,
                    title: tracks[i].title,
                    artists: [tracks[i].displayArtist],
                    url: tracks[i].uri,
                    durationMs: tracks[i].durationMs,
                    artworkUrl: tracks[i].artworkPath,
                  );
            return _CatalogTile(item: item, open: onOpen, local: () => onLocal(item));
          },
        ),
        if (length > limit) _More(onTap: onExpand, expanded: expanded),
      ],
    );
  }
}

class _CatalogTile extends StatelessWidget {
  const _CatalogTile({required this.item, required this.open, required this.local});
  final ExternalTrack item;
  final ValueChanged<Uri> open;
  final VoidCallback local;

  @override
  Widget build(BuildContext context) {
    final url = Uri.tryParse(item.url ?? '');
    final art = Uri.tryParse(item.artworkUrl ?? '');
    final allowed =
        url != null &&
        url.scheme == 'https' &&
        url.port == 443 &&
        url.userInfo.isEmpty &&
        (switch (item.service) {
          OnlineService.deezer => url.host == 'www.deezer.com',
          OnlineService.appleMusic => url.host == 'music.apple.com',
          OnlineService.spotify => url.host == 'open.spotify.com',
          OnlineService.youtube => url.host == 'www.youtube.com',
          _ => false,
        });
    final image =
        art != null &&
            art.scheme == 'https' &&
            art.port == 443 &&
            art.userInfo.isEmpty &&
            ['.mzstatic.com', '.dzcdn.net', '.scdn.co', '.ytimg.com'].any(art.host.endsWith)
        ? art.toString()
        : null;
    return ListTile(
      leading: Artwork(path: image, size: 44, seed: item.album),
      title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [
          if (item.durationMs > 0) formatDuration(Duration(milliseconds: item.durationMs)),
          if (item.artist.isNotEmpty) item.artist,
          if (item.album.isNotEmpty) item.album,
        ].join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: allowed ? () => open(url) : null,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (allowed)
            IconButton(
              icon: const Icon(Icons.open_in_new_rounded, size: 19),
              tooltip: l10n.catalogOpen(item.service.label),
              onPressed: () => open(url),
            ),
          PopupMenuButton<int>(
            tooltip: l10n.more,
            onSelected: (choice) async {
              if (choice == 1) {
                local();
                return;
              }
              if (!allowed) return;
              final messenger = ScaffoldMessenger.maybeOf(context);
              var message = l10n.copied;
              try {
                await Clipboard.setData(ClipboardData(text: url.toString()));
              } on Object {
                message = l10n.roomClipboardError;
              }
              if (messenger?.mounted == true) messenger!.showSnackBar(SnackBar(content: Text(message)));
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 1, child: Text(l10n.catalogLocal)),
              if (allowed) PopupMenuItem(value: 2, child: Text(l10n.catalogCopy)),
            ],
          ),
        ],
      ),
    );
  }
}

/// Songs that have the typed line in their words: saved lyrics of the library
/// first, then (with YouTube on) YouTube Music, which searches lyrics too.
/// Shows nothing for short queries or when nothing has the line.
class _LyricsResults extends ConsumerWidget {
  const _LyricsResults({required this.query, required this.online});
  final String query;
  final bool online;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final local = ref.watch(lyricsMatchesProvider).value ?? const <(Track, String)>[];
    final remote = online ? ref.watch(onlineLyricsMatchesProvider(query)).value ?? const <Track>[] : const <Track>[];
    if (local.isEmpty && remote.isEmpty) return const SliverToBoxAdapter(child: SizedBox.shrink());
    final text = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final localTracks = [for (final (t, _) in local) t];
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Row(
              children: [
                Icon(Icons.lyrics_rounded, size: 18, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(child: Text(l10n.songsWithThisLine, style: text.titleSmall)),
              ],
            ),
          ),
        ),
        SliverList.builder(
          itemCount: local.length,
          itemBuilder: (_, i) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              TrackTile(
                track: local[i].$1,
                onTap: () => ref.read(playerControllerProvider).playTracks(localTracks, startIndex: i),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(84, 0, 16, 8),
                child: Text(
                  '« ${local[i].$2} »',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall?.copyWith(color: muted, fontStyle: FontStyle.italic),
                ),
              ),
            ],
          ),
        ),
        if (remote.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 2),
              child: Text(l10n.songsWithThisLineOnline, style: text.labelMedium?.copyWith(color: muted)),
            ),
          ),
          SliverList.builder(
            itemCount: remote.length,
            itemBuilder: (_, i) => TrackTile(
              track: remote[i],
              onTap: () => playTracksAnywhere(ref, remote, startIndex: i),
            ),
          ),
        ],
      ],
    );
  }
}
