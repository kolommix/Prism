import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/stats_providers.dart';
import 'wrapped.dart';
import 'stats_overview.dart';
import '../../../l10n/l10n.dart';
import '../../../core/diagnostics/error_ui.dart';

/// Listening stats: Overview, Top, History, Library and the Wrapped cards,
/// for one period (a week to all time).
class StatsPage extends ConsumerStatefulWidget {
  const StatsPage({super.key});

  @override
  ConsumerState<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends ConsumerState<StatsPage> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 5, vsync: this);
  StatsPeriod _period = StatsPeriod.month;
  int _offset = 0;
  int _tab = 0;
  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The shell retains its inactive branches. Unmount the database consumers
    // (and Wrapped story timer) while this branch is offstage.
    if (!TickerMode.valuesOf(context).enabled) return const SizedBox.shrink();
    ref.watch(overviewCacheProvider);
    final key = (period: _period, offset: _offset);
    final now = DateTime.now();
    final r = StatsWindow.at(key, now).range;
    final end = r.to.subtract(const Duration(microseconds: 1));
    final label = _period == StatsPeriod.allTime
        ? l10n.allTime
        : _period == StatsPeriod.today
        ? fullDate(r.from)
        : '${fullDate(r.from)} – ${fullDate(end)}';
    const options = [StatsPeriod.today, StatsPeriod.week, StatsPeriod.month, StatsPeriod.year, StatsPeriod.allTime];
    void choose(StatsPeriod p) => setState(() {
      _period = p;
      _offset = 0;
    });
    final page = switch (_tab) {
      0 =>
        ref
            .watch(deepStatsProvider(key))
            .when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, st) => ErrorText(e, stack: st, where: 'stats'),
              data: (s) => s.base.isEmpty
                  ? Center(child: Text(l10n.noListensYetInThisPeriod))
                  : StatsOverview(key: ValueKey(key), stats: s, period: _period),
            ),
      1 || 2 => StatsListing(key: ValueKey((key, _tab)), selection: key, history: _tab == 2),
      3 => const StatsLibrary(),
      _ => const WrappedHub(),
    };
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 810 || MediaQuery.textScalerOf(context).scale(14) > 17;
        final picker = compact
            ? DropdownButton<StatsPeriod>(
                underline: const SizedBox.shrink(),
                value: _period,
                items: [for (final p in options) DropdownMenuItem(value: p, child: Text(p.label))],
                onChanged: (v) {
                  if (v != null) choose(v);
                },
              )
            : SegmentedButton<StatsPeriod>(
                segments: [for (final p in options) ButtonSegment(value: p, label: Text(p.label))],
                selected: {_period},
                showSelectedIcon: false,
                onSelectionChanged: (v) => choose(v.first),
              );
        return Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            title: Text(compact ? l10n.stats : l10n.yourListening, maxLines: 1, overflow: TextOverflow.ellipsis),
            actions: [if (_tab < 3) Padding(padding: const EdgeInsets.only(right: 14), child: picker)],
          ),
          body: Column(
            children: [
              TabBar(
                controller: _tabs,
                isScrollable: true,
                labelPadding: compact ? const EdgeInsets.symmetric(horizontal: 10) : null,
                tabAlignment: TabAlignment.start,
                onTap: (i) => setState(() => _tab = i),
                tabs: [
                  for (final label in [l10n.overview, l10n.xTop, l10n.history, l10n.xLibrary, l10n.wrapped])
                    Tab(text: label),
                ],
              ),
              if (_tab < 3 && _period != StatsPeriod.allTime)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      tooltip: l10n.statsPrevious,
                      onPressed: () => setState(() => _offset--),
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    Flexible(
                      child: TextButton(
                        onPressed: _offset == 0 ? null : () => choose(_period),
                        style: TextButton.styleFrom(disabledForegroundColor: Theme.of(context).colorScheme.onSurface),
                        child: Text(label, textAlign: TextAlign.center),
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.statsNext,
                      onPressed: _offset < 0 ? () => setState(() => _offset++) : null,
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                  ],
                ),
              Expanded(child: page),
            ],
          ),
        );
      },
    );
  }
}
