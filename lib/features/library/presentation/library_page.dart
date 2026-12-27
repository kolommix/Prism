import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;

import '../../../core/motion/smooth_scroll.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/prism_theme_extensions.dart';
import '../../player/application/player_providers.dart';
import '../../lyrics/presentation/lyrics_batch_bar.dart';
import '../../stats/application/stats_providers.dart';
import '../../stats/domain/smart_playlist.dart';
import '../../tools/application/tools_providers.dart';
import '../application/library_providers.dart';
import '../data/library_repository.dart';
import '../domain/track.dart';
import 'removed_songs.dart';
import 'widgets/library_widgets.dart';
import 'widgets/track_tile.dart';
import 'widgets/song_scroll_view.dart';
import '../../../l10n/l10n.dart';

/// Library home: Songs / Albums / Artists / Folders tabs.
enum _Shelf { all, favorites, frequent }

class LibraryPage extends ConsumerStatefulWidget {
  const LibraryPage({super.key, this.offlineOnly = false});
  final bool offlineOnly;

  @override
  ConsumerState<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends ConsumerState<LibraryPage> {
  _Shelf _shelf = _Shelf.all;
  bool _playlistOrder = false;

  @override
  Widget build(BuildContext context) {
    final count = ref.watch(librarySongsProvider.select((v) => v.value?.length));
    final favorites = ref.watch(favoriteTracksProvider);
    final frequent = ref.watch(smartTracksProvider(builtInSmartPlaylists.first));
    if (count == 0 &&
        ref.watch(scanControllerProvider) == null &&
        (favorites.value?.isEmpty ?? true) &&
        (frequent.value?.isEmpty ?? true)) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(backgroundColor: Colors.transparent,actions:const [TrashButton()]),
        body: const SafeArea(child: Center(child: SingleChildScrollView(child: EmptyLibrary()))),
      );
    }
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          title: Text(l10n.xLibrary, style: TextStyle(fontWeight: FontWeight.w600)),
          actions: [
            const TrashButton(),
            PopupMenuButton<TrackSort>(
              tooltip: l10n.sortSongs,
              icon: const Icon(Icons.sort_rounded),
              onSelected: (sort) {
                setState(() => _playlistOrder = false);
                ref.read(trackSortProvider.notifier).set(sort);
              },
              itemBuilder: (_) => [
                for (final s in TrackSort.values)
                  CheckedPopupMenuItem(
                    value: s,
                    checked: !_playlistOrder && ref.read(trackSortProvider) == s,
                    child: Text(switch (s) {
                      TrackSort.title => l10n.title,
                      TrackSort.artist => l10n.artist,
                      TrackSort.album => l10n.album,
                      TrackSort.recentlyAdded => l10n.recentlyAdded,
                      TrackSort.duration => l10n.longestFirst,
                    }),
                  ),
              ],
            ),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelPadding: EdgeInsets.symmetric(horizontal: MediaQuery.sizeOf(context).width < 400 ? 10 : 16),
            tabs: [
              Tab(text: l10n.songs),
              Tab(text: l10n.albums),
              Tab(text: l10n.artists),
              Tab(text: l10n.folders),
            ],
          ),
        ),
        body: Column(
          children: [
            const ScanBanner(),
            Expanded(
              child: TabBarView(
                children: [
                  _SongsTab(
                    key: ValueKey(widget.offlineOnly),
                    offlineOnly: widget.offlineOnly,
                    shelf: _shelf,
                    favorites: favorites,
                    frequent: frequent,
                    playlistOrder: _playlistOrder,
                    onShelf: (selection) => setState(() {
                      _shelf = selection;
                      _playlistOrder = selection != _Shelf.all;
                    }),
                  ),
                  const _AlbumsTab(),
                  const _ArtistsTab(),
                  const _FoldersTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SongsTab extends ConsumerStatefulWidget {
  const _SongsTab({
    super.key,
    required this.offlineOnly,
    required this.shelf,
    required this.favorites,
    required this.frequent,
    required this.playlistOrder,
    required this.onShelf,
  });
  final bool offlineOnly, playlistOrder;
  final _Shelf shelf;
  final AsyncValue<List<Track>> favorites, frequent;
  final ValueChanged<_Shelf> onShelf;

  @override
  ConsumerState<_SongsTab> createState() => _SongsTabState();
}

class _SongsTabState extends ConsumerState<_SongsTab> with AutomaticKeepAliveClientMixin {
  late bool offlineOnly = widget.offlineOnly;

  @override
  bool get wantKeepAlive => true;

  // Preserve the playlist ranking by default. Sorting inside a collection
  // changes the play order of this view only, including streamed favorites.
  List<Track> _sorted(List<Track> items, TrackSort sort) {
    final ordered = [...items];
    ordered.sort((a, b) {
      final result = switch (sort) {
        TrackSort.title => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        TrackSort.album => a.displayAlbum.toLowerCase().compareTo(b.displayAlbum.toLowerCase()),
        TrackSort.artist => a.displayArtist.toLowerCase().compareTo(b.displayArtist.toLowerCase()),
        TrackSort.duration => b.durationMs.compareTo(a.durationMs),
        TrackSort.recentlyAdded => (b.addedAt?.millisecondsSinceEpoch ?? 0).compareTo(
          a.addedAt?.millisecondsSinceEpoch ?? 0,
        ),
      };
      return result == 0 ? a.id.compareTo(b.id) : result;
    });
    return ordered;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final all = ref.watch(librarySongsProvider);
    final sort = ref.watch(trackSortProvider);
    final offline = ref.watch(offlineSongsProvider).value ?? const OfflineSongs();
    final selected = widget.shelf;
    final ids = selected == _Shelf.all ? offline.visible : offline.cached;
    final filtered = offlineOnly && offline.cached.isNotEmpty;
    final sources = {_Shelf.all: all, _Shelf.favorites: widget.favorites, _Shelf.frequent: widget.frequent};
    final source = sources[selected]!;
    int count(_Shelf shelf) {
      final items = sources[shelf]!.value ?? const <Track>[];
      if (!filtered) return items.length;
      final cached = shelf == _Shelf.all ? offline.visible : offline.cached;
      return items.where((t) => cached.contains(t.id)).length;
    }

    final original = source.value ?? const <Track>[];
    final tracks = filtered ? original.where((t) => ids.contains(t.id)).toList() : original;
    final list = selected == _Shelf.all || widget.playlistOrder ? tracks : _sorted(tracks, sort);
    final empty = filtered
        ? l10n.libraryNoOfflineMatch
        : selected == _Shelf.favorites
        ? l10n.libraryNoHearts
        : l10n.libraryNoFrequent;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 2),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 578),
              child: LayoutBuilder(
                builder: (context, c) {
                  final compact = c.maxWidth < 464 || MediaQuery.textScalerOf(context).scale(14) > 16;
                  return Material(
                    color: scheme.onSurface.withValues(alpha: .05),
                    borderRadius: context.shape.medium,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Row(
                        children: [
                          for (final shelf in _Shelf.values)
                            Expanded(
                              flex: shelf == _Shelf.all ? 8 : 12,
                              child: Semantics(
                                selected: selected == shelf,
                                child: TextButton(
                                  key: ValueKey('songs-${shelf.name}'),
                                  onPressed: () => widget.onShelf(shelf),
                                  style: TextButton.styleFrom(
                                    shape: RoundedRectangleBorder(borderRadius: context.shape.small),
                                    foregroundColor: selected == shelf ? scheme.onSurface : scheme.onSurfaceVariant,
                                    backgroundColor: selected == shelf ? scheme.surfaceContainerHighest : null,
                                    padding: EdgeInsets.symmetric(horizontal: 3, vertical: compact ? 7 : 10),
                                    minimumSize: const Size(0, 40),
                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  child: Flex(
                                    direction: compact ? Axis.vertical : Axis.horizontal,
                                    mainAxisSize: MainAxisSize.min,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      if (!compact) ...[
                                        Icon(switch (shelf) {
                                          _Shelf.all => Icons.library_music_rounded,
                                          _Shelf.favorites => Icons.favorite_rounded,
                                          _Shelf.frequent => Icons.graphic_eq_rounded,
                                        }, size: 16),
                                        const SizedBox(width: 7),
                                      ],
                                      Flexible(
                                        fit: FlexFit.loose,
                                        child: Text(
                                          switch (shelf) {
                                            _Shelf.all => l10n.libraryAll,
                                            _Shelf.favorites => l10n.favorites,
                                            _Shelf.frequent => l10n.libraryFrequent,
                                          },
                                          style: TextStyle(fontSize: compact ? 12 : 14),
                                          textAlign: TextAlign.center,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      SizedBox(width: compact ? 0 : 7, height: compact ? 2 : 0),
                                      Text(
                                        fmtNum(count(shelf)),
                                        style: Theme.of(context).textTheme.labelSmall
                                            ?.copyWith(color: scheme.onSurfaceVariant),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
        Expanded(
          child: source.hasError || !source.hasValue
              ? SmoothCustomScrollView(slivers: [asyncSliver(source, (_) => const SliverToBoxAdapter())])
              : SongScrollView(
                  key: PageStorageKey(
                    'songs-${selected.name}-$filtered-${widget.playlistOrder ? 'playlist' : sort.name}',
                  ),
                  songs: list,
                  sort: widget.playlistOrder ? null : sort,
                  header: Padding(
                    padding: EdgeInsets.fromLTRB(16, 8, list.length >= 40 ? 36 : 16, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const LyricsBatchBar(),
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 10,
                          runSpacing: 4,
                          children: [
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              children: [
                                Text(l10n.nSongs(list.length), style: Theme.of(context).textTheme.labelLarge),
                                if (offline.cached.isNotEmpty)
                                  FilterChip(
                                    key: const ValueKey('library-offline'),
                                    selected: filtered,
                                    showCheckmark: false,
                                    label: Text(
                                      '${l10n.cachedLibraryFilter} · ${fmtNum(original.where((t) => ids.contains(t.id)).length)}',
                                    ),
                                    tooltip: l10n.cachedFilterHint,
                                    onSelected: (on) => setState(() => offlineOnly = on),
                                  ),
                                if (!filtered && selected == _Shelf.all) const _DuplicatesHint(),
                              ],
                            ),
                            if (list.isNotEmpty) PlayShuffleButtons(tracks: list),
                          ],
                        ),
                      ],
                    ),
                  ),
                  empty: selected == _Shelf.all && !filtered
                      ? const EmptyLibrary()
                      : Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(empty, textAlign: TextAlign.center),
                          ),
                        ),
                ),
        ),
      ],
    );
  }
}

/// "3 duplicates" next to the song count, only when there are some: one tap
/// to the cleanup.
class _DuplicatesHint extends ConsumerWidget {
  const _DuplicatesHint();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groups = ref.watch(duplicatesProvider).value ?? const [];
    final extras = groups.fold<int>(0, (n, g) => n + g.length - 1);
    if (extras == 0) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 8),
      child: TextButton.icon(
        onPressed: () => context.go(Routes.duplicates),
        icon: const Icon(Icons.layers_outlined, size: 16),
        label: Text(l10n.dupInLibrary(extras)),
      ),
    );
  }
}

/// Quick play from a grid card (first snapshot of the collection).
Future<void> _play(WidgetRef ref, Future<List<Track>> tracks) async {
  final context = ref.context;
  final list = await tracks;
  if (context.mounted && list.isNotEmpty) await ref.read(playerControllerProvider).playTracks(list);
}

SliverGridDelegate _gridDelegate() => const SliverGridDelegateWithMaxCrossAxisExtent(
  maxCrossAxisExtent: 190,
  mainAxisSpacing: 16,
  crossAxisSpacing: 16,
  childAspectRatio: 0.78,
);

class _AlbumsTab extends ConsumerWidget {
  const _AlbumsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final albums = ref.watch(albumsProvider);
    return SmoothCustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, bottomInset(context)),
          sliver: asyncSliver(
            albums,
            (list) => SliverGrid.builder(
              gridDelegate: _gridDelegate(),
              itemCount: list.length,
              itemBuilder: (context, i) {
                final a = list[i];
                return StaggeredAppear(
                  index: i,
                  child: CoverCard(
                    title: a.name.isEmpty ? l10n.unknownAlbum : a.name,
                    subtitle: albumSubtitle(a),
                    artworkPath: a.artworkPath,
                    onTap: () => context.go(Routes.album(a.name, a.artist)),
                    onPlay: () => _play(
                      ref,
                      ref
                          .read(libraryRepositoryProvider)
                          .watchAlbumTracks(
                            a.name,
                            a.artist,
                            offlineIds: ref.read(offlineSongsProvider).value?.visible ?? const <int>{},
                          )
                          .first,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _ArtistsTab extends ConsumerWidget {
  const _ArtistsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final artists = ref.watch(artistsProvider);
    return SmoothCustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, bottomInset(context)),
          sliver: asyncSliver(
            artists,
            (list) => SliverGrid.builder(
              gridDelegate: _gridDelegate(),
              itemCount: list.length,
              itemBuilder: (context, i) {
                final a = list[i];
                return StaggeredAppear(
                  index: i,
                  child: CoverCard(
                    circle: true,
                    title: a.name.isEmpty ? l10n.unknownArtist : a.name,
                    subtitle: '${l10n.nAlbums(a.albumCount)} · ${l10n.nSongs(a.trackCount)}',
                    artworkPath: a.artworkPath,
                    onTap: () => context.go(Routes.artist(a.name)),
                    onPlay: () => _play(
                      ref,
                      ref
                          .read(libraryRepositoryProvider)
                          .watchArtistTracks(
                            a.name,
                            offlineIds: ref.read(offlineSongsProvider).value?.visible ?? const <int>{},
                          )
                          .first,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _FoldersTab extends ConsumerWidget {
  const _FoldersTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final folders = ref.watch(folderSummariesProvider);
    return SmoothCustomScrollView(
      slivers: [
        asyncSliver(
          folders,
          (list) => SliverList.builder(
            itemCount: list.length,
            itemBuilder: (context, i) {
              final f = list[i];
              return StaggeredAppear(
                index: i,
                child: ListTile(
                  leading: const Icon(Icons.folder_rounded),
                  title: Text(p.basename(f.path)),
                  subtitle: Text(f.path, maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: Text('${f.trackCount}'),
                  onTap: () => context.go(Routes.folder(f.path)),
                ),
              );
            },
          ),
        ),
        SliverPadding(padding: EdgeInsets.only(bottom: bottomInset(context))),
      ],
    );
  }
}

/// Shared scaffold for album/artist/folder detail pages.
class CollectionPage extends StatelessWidget {
  const CollectionPage({super.key, required this.header, required this.tracks, this.numbered = false});

  final Widget Function(List<Track> tracks) header;
  final AsyncValue<List<Track>> tracks;
  final bool numbered;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(backgroundColor: Colors.transparent),
      body: SmoothCustomScrollView(
        slivers: [
          asyncSliver(tracks, (list) => SliverToBoxAdapter(child: header(list))),
          asyncSliver(tracks, (list) => TrackSliverList(tracks: list, numbered: numbered)),
          SliverPadding(padding: EdgeInsets.only(bottom: bottomInset(context))),
        ],
      ),
    );
  }
}
