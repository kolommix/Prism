import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/motion/smooth_scroll.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/artwork.dart';
import '../../../core/theme/prism_theme_extensions.dart';
import '../../library/data/search_text.dart';
import '../../library/domain/library_models.dart';
import '../../library/application/library_providers.dart';
import '../../library/presentation/removed_songs.dart';
import '../../library/presentation/widgets/library_widgets.dart';
import '../../library/presentation/widgets/track_tile.dart';
import '../../stats/application/stats_providers.dart';
import '../../stats/presentation/smart_playlist_page.dart';
import '../application/playlist_providers.dart';
import 'playlist_dialogs.dart';
import '../../../l10n/l10n.dart';

enum _Order {
  name,
  time,
  count;

  String get label => switch (this) {
    name => l10n.playlistByName,
    time => l10n.playlistByTime,
    count => l10n.playlistByCount,
  };
}

class PlaylistsPage extends ConsumerStatefulWidget {
  const PlaylistsPage({super.key});
  @override
  ConsumerState<PlaylistsPage> createState() => _PlaylistsPageState();
}

class _PlaylistsPageState extends ConsumerState<PlaylistsPage> {
  _Order _order = _Order.name;
  final _filter = TextEditingController();
  bool _searching = false;

  @override
  void dispose() {
    _filter.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final name = await showPlaylistNameDialog(context);
    if (name == null || !mounted) return;
    final id = await ref.read(playlistRepositoryProvider).create(name);
    if (mounted) context.go(Routes.playlist(id));
  }

  List<PlaylistSummary> _sorted(List<PlaylistSummary> source, String query) {
    final list = source.where((p) => query.isEmpty || normalizeForSearch(p.name).contains(query)).toList();
    list.sort((a, b) {
      final order = switch (_order) {
        _Order.time => b.updatedAt.compareTo(a.updatedAt),
        _Order.count => b.trackCount.compareTo(a.trackCount),
        _Order.name => 0,
      };
      if (order != 0) return order;
      final names = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      return names != 0 ? names : a.id.compareTo(b.id);
    });
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final playlists = ref.watch(playlistsProvider);
    final smart = ref.watch(smartPlaylistsProvider);
    final favCount = ref.watch(favoriteIdsProvider.select((s) => s.value?.length ?? 0));
    final repo = ref.read(playlistRepositoryProvider);
    final query = normalizeForSearch(_filter.text);
    final rules =
        smart.value
            ?.where((p) => query.isEmpty || normalizeForSearch(smartPlaylistLabel(p.name)).contains(query))
            .toList() ??
        const [];
    final titleStyle = Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600);
    void stopSearch() => setState(() {
      _searching = false;
      _filter.clear();
    });
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: _searching
            ? TextField(
                key: const Key('playlist-filter'),
                autofocus: true,
                controller: _filter,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: const Icon(Icons.search_rounded, size: 19),
                  hintText: l10n.playlistFilter,
                ),
              )
            : Text(l10n.playlists2, style: const TextStyle(fontWeight: FontWeight.w600)),
        actions: [
          if (!_searching && (ref.watch(trashCountProvider).value ?? 0)>0) const TrashButton(compact:true),
          IconButton(
            tooltip: _searching ? l10n.playlistClearFilter : l10n.playlistFilter,
            icon: Icon(_searching ? Icons.close_rounded : Icons.search_rounded),
            onPressed: _searching ? stopSearch : () => setState(() => _searching = true),
          ),
          if (!_searching)
            IconButton(tooltip: l10n.newPlaylist, icon: const Icon(Icons.add_rounded), onPressed: _create),
        ],
      ),
      body: SmoothCustomScrollView(
        slivers: [
          if (query.isEmpty) SliverToBoxAdapter(child: _Shortcuts(count: favCount)),
          asyncSliver(playlists, (all) {
            final list = _sorted(all, query);
            if (list.isEmpty) {
              if (query.isNotEmpty && rules.isEmpty && !smart.isLoading && !smart.hasError) {
                return SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 40, 20, 20),
                    child: Column(
                      children: [
                        Text(l10n.playlistNoneFound, style: titleStyle),
                        const SizedBox(height: 8),
                        TextButton(onPressed: stopSearch, child: Text(l10n.playlistClearFilter)),
                      ],
                    ),
                  ),
                );
              }
              return const SliverToBoxAdapter(child: SizedBox.shrink());
            }
            return SliverMainAxisGroup(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 8, 2),
                    child: Row(
                      children: [
                        Expanded(child: Text('${l10n.playlistMine}  ·  ${fmtNum(list.length)}', style: titleStyle)),
                        if (all.length > 1)
                          PopupMenuButton<_Order>(
                            tooltip: l10n.playlistSortMenu,
                            icon: const Icon(Icons.sort_rounded),
                            initialValue: _order,
                            onSelected: (v) => setState(() => _order = v),
                            itemBuilder: (_) => [
                              for (final o in _Order.values)
                                CheckedPopupMenuItem(value: o, checked: _order == o, child: Text(o.label)),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
                SliverList.builder(
                  itemCount: list.length,
                  itemBuilder: (context, i) {
                    final p = list[i];
                    return StaggeredAppear(
                      key: ValueKey(p.id),
                      index: i,
                      child: ListTile(
                        leading: Artwork(path: p.artworkPath, size: 52, seed: p.name, icon: Icons.queue_music_rounded),
                        title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(l10n.nSongs(p.trackCount)),
                        onTap: () => context.go(Routes.playlist(p.id)),
                        trailing: PopupMenuButton<String>(
                          onSelected: (v) async {
                            if (v == 'rename') {
                              final name = await showPlaylistNameDialog(
                                context,
                                initial: p.name,
                                title: l10n.renamePlaylist,
                              );
                              if (name != null) await repo.rename(p.id, name);
                            } else if (v == 'delete' && await confirmDelete(context, '"${p.name}"')) {
                              await repo.delete(p.id);
                            }
                          },
                          itemBuilder: (_) => [
                            PopupMenuItem(value: 'rename', child: Text(l10n.rename)),
                            PopupMenuItem(value: 'delete', child: Text(l10n.delete)),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
            );
          }),
          if (query.isEmpty || rules.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 2),
                child: Row(
                  children: [
                    Expanded(child: Text(l10n.smartPlaylists, style: titleStyle)),
                    if (query.isEmpty)
                      TextButton.icon(
                        onPressed: () => showSmartPlaylistEditor(context, ref),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: Text(l10n.xNew),
                      ),
                  ],
                ),
              ),
            ),
          if (smart.hasError)
            asyncSliver(smart, (_) => const SliverToBoxAdapter())
          else
            SliverList.list(
              children: [
                for (final sp in rules)
                  SmartPlaylistTile(playlist: sp, onTap: () => context.go(Routes.smartPlaylist(sp.id))),
              ],
            ),
          SliverPadding(padding: EdgeInsets.only(bottom: bottomInset(context))),
        ],
      ),
    );
  }
}

class _Shortcuts extends StatelessWidget {
  const _Shortcuts({required this.count});
  final int count;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
      child: LayoutBuilder(
        builder: (context, c) {
          final small = c.maxWidth < 500 || MediaQuery.textScalerOf(context).scale(14) > 17;
          Widget shortcut(String label, IconData icon, String route, {String? subtitle}) => Expanded(
            child: Material(
              color: scheme.onSurface.withValues(alpha: .055),
              borderRadius: context.shape.medium,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => context.go(route),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: small ? 6 : 14, vertical: 12),
                  child: Flex(
                    direction: small ? Axis.vertical : Axis.horizontal,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 22, color: scheme.onSurface),
                      SizedBox(width: small ? 0 : 10, height: small ? 7 : 0),
                      if (small)
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(label, style: theme.labelMedium),
                        )
                      else
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(label, style: theme.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                              if (subtitle != null)
                                Text(
                                  subtitle,
                                  style: theme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
          return Row(
            children: [
              shortcut(l10n.favorites, Icons.favorite_rounded, Routes.favorites, subtitle: l10n.nSongs(count)),
              const SizedBox(width: 8),
              shortcut(
                l10n.xImport,
                Icons.playlist_add_rounded,
                Routes.importPlaylists,
                subtitle: l10n.playlistImportShort,
              ),
              const SizedBox(width: 8),
              shortcut(l10n.stats, Icons.insights_rounded, Routes.stats, subtitle: l10n.playlistStatsShort),
            ],
          );
        },
      ),
    );
  }
}
