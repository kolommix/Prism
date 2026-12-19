import 'dart:async';
import 'dart:collection';

import 'package:drift/drift.dart' show Variable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../../../l10n/l10n.dart';
import '../../library/application/library_providers.dart';
import '../../player/application/player_providers.dart';
import '../../settings/application/settings_controller.dart';
import 'lyrics_providers.dart';

class LyricsFillState {
  const LyricsFillState({
    this.running = false,
    this.done = 0,
    this.total = 0,
    this.found = 0,
    this.note,
    this.offered = 0,
    this.targeted = false,
    this.canRetry = false,
    this.jobId,
  });

  final bool running, targeted, canRetry;
  final int done, total, found, offered;
  final String? note;
  final int? jobId;
}

/// Library scans and playlist imports share a single paced worker. Only the
/// whole-library option may start a lookup without an explicit set of IDs.
class LyricsFiller extends Notifier<LyricsFillState> {
  int _run = 0;
  static const _pace = Duration(milliseconds: 1500);
  final _offered = <int>{};
  final _missed = <int>{};
  final _scheduled = <int>{};
  final _queue = Queue<int>();
  Timer? _startup;

  bool get _online => ref.read(settingsProvider).onlineLyrics;

  @override
  LyricsFillState build() {
    ref.onDispose(() {
      _run++;
      _startup?.cancel();
    });
    ref.listen(settingsProvider.select((s) => (s.onlineLyrics, s.lyricsForLibrary, s.lyricsForNewTracks)), (old, next) {
      final (online, all, auto) = next;
      if (!online || old?.$2 != all || old?.$3 != auto) {
        _startup?.cancel();
        cancel();
      }
      if (!online) {
        _offered.clear();
        state = const LyricsFillState();
      } else if (all) {
        _offered.clear();
        unawaited(start());
      } else if (auto && _offered.isNotEmpty) {
        unawaited(findOffered());
      }
    });
    ref.listen(libraryAdditionsProvider, (_, added) {
      if (_online && added.ids.isNotEmpty) unawaited(_newSongs(added.ids, jobId: added.jobId));
    });
    final s = ref.read(settingsProvider);
    if (s.onlineLyrics && s.lyricsForLibrary) {
      _startup = Timer(const Duration(seconds: 20), () {
        if (ref.mounted) unawaited(start());
      });
    }
    return const LyricsFillState();
  }

  Future<void> _newSongs(List<int> ids, {int? jobId}) async {
    final s = ref.read(settingsProvider);
    if (s.lyricsForLibrary || s.lyricsForNewTracks) {
      await _lookup(ids.toSet(), automatic: true, jobId: jobId);
      return;
    }
    final run = _run;
    try {
      final missing = await ref.read(lyricsRepositoryProvider).missingIds(within: ids.toSet());
      if (!ref.mounted || !_online || run != _run) return;
      _offered.addAll(missing);
      if (!state.running && _offered.isNotEmpty) state = LyricsFillState(offered: _offered.length);
    } on Object {
      if (ref.mounted && run == _run && !state.running) {
        state = LyricsFillState(targeted: true, note: l10n.lyricsBatchFailed);
      }
    }
  }

  Future<void> start({Duration? pace}) async {
    if (!ref.read(settingsProvider).lyricsForLibrary) return;
    await _lookup(null, pace: pace, automatic: true);
  }

  Future<void> findOffered({Duration? pace}) => findIn(_offered.toList(), pace: pace);

  Future<void> findIn(List<int> ids, {int? jobId, Duration? pace}) =>
      _lookup(ids.toSet(), jobId: jobId, pace: pace, retryMissing: true);

  Future<void> retry({Duration? pace}) => _lookup({..._missed}, jobId: state.jobId, pace: pace, retryMissing: true);

  void cancel() {
    _run++;
    _queue.clear();
    _scheduled.clear();
    _missed.clear();
    state = LyricsFillState(offered: _offered.length);
  }

  void dismiss() {
    if (state.running) return;
    if (!state.targeted && state.offered > 0) _offered.clear();
    cancel();
  }

  Future<void> _lookup(
    Set<int>? ids, {
    int? jobId,
    Duration? pace,
    bool automatic = false,
    bool retryMissing = false,
  }) async {
    if (!_online || (state.running && !automatic)) return;
    final run = _run;
    final targeted = ids != null;
    final wait = pace ?? _pace;
    final repo = ref.read(lyricsRepositoryProvider);
    final library = ref.read(libraryRepositoryProvider);
    bool active() => ref.mounted && run == _run && _online;
    final starting = !state.running;
    if (starting) {
      _scheduled.clear();
      _missed.clear();
      state = LyricsFillState(running: true, targeted: targeted, jobId: jobId);
    }
    try {
      final missing = await repo.missingIds(within: ids, includeMisses: retryMissing);
      if (!active()) return;
      if (ids != null) _offered.removeAll(ids);
      if (!starting && state.running) {
        // A second file can arrive while a batch is downloading. Append it
        // without starting another worker or fetching the first file again.
        _queue.addAll(missing.where(_scheduled.add));
        return;
      }
      if (!starting) {
        _scheduled.clear();
        _missed.clear();
      }
      _queue.addAll(missing.where(_scheduled.add));
      if (_queue.isEmpty) {
        state = LyricsFillState(
          targeted: targeted && !automatic,
          jobId: jobId,
          note: targeted && !automatic ? l10n.lyricsNoneMissing : null,
          offered: _offered.length,
        );
        return;
      }
      var done = 0, found = 0, troubles = 0;
      void progress({bool running = true, String? note}) {
        state = LyricsFillState(
          running: running,
          total: _scheduled.length,
          done: done,
          found: found,
          note: note,
          targeted: targeted,
          jobId: jobId,
          canRetry: _missed.isNotEmpty,
          offered: _offered.length,
        );
      }

      progress();
      while (_queue.isNotEmpty && active()) {
        final id = _queue.removeFirst();
        final track = await library.trackById(id);
        if (!active()) return;
        if (track != null) {
          final lyrics = await repo.lyricsFor(track, online: true, retryMissing: retryMissing, stillOnline: active);
          if (!active()) return;
          if (lyrics != null) {
            if (ref.exists(currentLyricsProvider) && ref.read(currentTrackProvider)?.id == id) {
              ref.invalidate(currentLyricsProvider);
            }
            found++;
            troubles = 0;
          } else {
            _missed.add(id);
            if (await _hasRow(id)) {
              troubles = 0;
            } else {
              troubles++;
            }
            if (!active()) return;
            if (troubles >= 3) {
              _missed.addAll(_queue);
              _queue.clear();
              done++;
              progress(running: false, note: l10n.pausedTheSearchServicesAreNot);
              return;
            }
          }
        }
        done++;
        progress();
        if (_queue.isNotEmpty) await Future<void>.delayed(wait);
      }
      if (active()) progress(running: false);
    } on Object {
      if (!active()) return;
      if (!starting && state.running) return;
      _missed.addAll(_scheduled);
      _missed.addAll(ids ?? const <int>{});
      _queue.clear();
      state = LyricsFillState(
        targeted: targeted,
        jobId: jobId,
        canRetry: _missed.isNotEmpty,
        note: l10n.lyricsBatchFailed,
        offered: _offered.length,
      );
    }
  }

  Future<bool> _hasRow(int id) async =>
      (await ref
              .read(appDatabaseProvider)
              .customSelect('SELECT 1 FROM lyrics_cache WHERE track_id = ?', variables: [Variable.withInt(id)])
              .get())
          .isNotEmpty;
}

final lyricsFillerProvider = NotifierProvider<LyricsFiller, LyricsFillState>(LyricsFiller.new);
