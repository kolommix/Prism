part of 'stats_repository.dart';

const _artist = "coalesce(nullif(artist,''),album_artist)";
const _albumArtist = "coalesce(nullif(album_artist,''),artist)";
const _where = 'played_at>=? AND played_at<?';
const _local = "source_id='local' AND file_missing=0";

extension DashboardQueries on StatsRepository {
  List<Variable> _args(Interval r) => [Variable.withDateTime(r.from), Variable.withDateTime(r.to)];
  Future<List<QueryRow>> _rows(String sql, Interval r) => _db.customSelect(sql, variables: _args(r)).get();
  Track _track(QueryRow row) => LibraryRepository.rowToTrack(_db.tracks.map(row.data));
  Stream<void> changes({bool library = false}) =>
      _db.tableUpdates(TableUpdateQuery.onAllTables([_db.plays, _db.tracks, if (library) _db.favorites])).map((_) {});

  // One aggregate per occupied calendar period. No track metadata in the index.
  Future<List<Edition>> editions(DateTime now) async {
    final result = <Edition>[];
    for (final e in const {
      StatsPeriod.week: "'-6 days','weekday 1'",
      StatsPeriod.month: "'start of month'",
      StatsPeriod.year: "'start of year'",
    }.entries) {
      final rows = await _db
          .customSelect(
            """SELECT date(played_at,'unixepoch','localtime',${e.value}) AS start,
      count(*) n,sum(listened_ms) ms FROM plays WHERE played_at<=? GROUP BY start ORDER BY start DESC""",
            variables: [Variable.withDateTime(now)],
          )
          .get();
      for (final r in rows) {
        result.add((
          period: e.key,
          start: DateTime.parse(r.read<String>('start')),
          plays: r.read<int>('n'),
          time: Duration(milliseconds: r.read<int>('ms')),
        ));
      }
    }
    if (result.isNotEmpty) {
      final years = result.where((e) => e.period == StatsPeriod.year);
      result.add((
        period: StatsPeriod.allTime,
        start: DateTime(1970),
        plays: years.fold<int>(0, (n, e) => n + e.plays),
        time: years.fold(Duration.zero, (d, e) => d + e.time),
      ));
    }
    return result;
  }

  Future<WrappedReport> wrapped(Edition edition, DateTime now) async {
    final window = StatsWindow.at(edition.selection(now), now);
    final d = await dashboard(window, edition.period);
    final albums = await ranking(window.range, RankKind.album, limit: 5);
    // Keep unavailable songs in the story, but don't start a queue with them.
    final mix = await _rows("""
      SELECT t.* FROM plays p JOIN tracks t ON p.track_id=t.id
      WHERE $_where AND t.file_missing=0
      GROUP BY t.id ORDER BY count(*) DESC, sum(p.listened_ms) DESC, t.id LIMIT 25
    """, window.range);
    Future<PlayRecord?> edge({required bool first}) async {
      final order = first ? 'ASC' : 'DESC';
      final row = (await _rows("""
        SELECT t.*, p.played_at, p.listened_ms FROM plays p JOIN tracks t ON p.track_id=t.id
        WHERE $_where ORDER BY p.played_at $order, p.id $order LIMIT 1
      """, window.range)).firstOrNull;
      if (row == null) return null;
      return PlayRecord(
        _track(row),
        row.read<DateTime>('played_at').toLocal(),
        Duration(milliseconds: row.read<int>('listened_ms')),
      );
    }

    final first = d.base.activeDays > 1 ? await edge(first: true) : null;
    final last = first == null ? null : await edge(first: false);
    final repeats = d.base.activeDays < 3
        ? <QueryRow>[]
        : await _rows("""
    WITH leader AS (SELECT track_id,count(DISTINCT date(played_at,'unixepoch','localtime')) days
    FROM plays WHERE $_where GROUP BY track_id ORDER BY days DESC,count(*) DESC,track_id LIMIT 1)
    SELECT t.*,days FROM leader JOIN tracks t ON track_id=t.id""", window.range);
    return WrappedReport(
      edition.period,
      d.base,
      dashboard: d,
      mix: mix.map(_track).toList(growable: false),
      bookends: first != null && last != null ? (first, last) : null,
      preview: edition.preview(now),
      albums: albums,
      returning: repeats.isEmpty ? null : (_track(repeats.single), repeats.single.read<int>('days')),
    );
  }

  Future<List<PlayRecord>> history(Interval range, {int page = 0, String query = ''}) async {
    final q = normalizeForSearch(query);
    final rows = await _db
        .customSelect(
          '''SELECT t.*,p.played_at,p.listened_ms
 FROM plays p JOIN tracks t ON p.track_id=t.id WHERE $_where
 ${q.isEmpty ? '' : 'AND instr(t.search_text,?)>0'}
 ORDER BY p.played_at DESC,p.id DESC LIMIT ? OFFSET ?''',
          variables: [
            ..._args(range),
            if (q.isNotEmpty) Variable.withString(q),
            Variable.withInt(pageSize + 1),
            Variable.withInt(page * pageSize),
          ],
        )
        .get();
    return [
      for (final r in rows)
        PlayRecord(
          _track(r),
          r.read<DateTime>('played_at').toLocal(),
          Duration(milliseconds: r.read<int>('listened_ms')),
        ),
    ];
  }

  Future<List<RankRow>> ranking(
    Interval range,
    RankKind kind, {
    bool time = false,
    int page = 0,
    int limit = pageSize + 1,
  }) async {
    final (group, filter) = switch (kind) {
      RankKind.track => ('t.id', '1'),
      RankKind.album => ('album,$_albumArtist', "trim(album)<>''"),
      RankKind.artist => (_artist, "trim($_artist)<>''"),
      RankKind.genre => ('trim(genre)', "trim(genre)<>''"),
    };
    final sort = time ? 'ms DESC,n DESC' : 'n DESC,ms DESC';
    final rows = await _db
        .customSelect(
          '''
 WITH counts AS (SELECT track_id,count(*) AS hits,sum(listened_ms) AS total FROM plays WHERE $_where GROUP BY track_id),
 ranked AS (SELECT coalesce(min(t.id) FILTER(WHERE artwork_path IS NOT NULL),min(t.id)) AS sample,
 sum(hits) AS n,sum(total) AS ms FROM counts JOIN tracks t ON t.id=track_id WHERE $filter GROUP BY $group),
 slice AS (SELECT *,max(${time ? 'ms' : 'n'}) OVER () AS leader FROM ranked ORDER BY $sort,sample LIMIT ? OFFSET ?)
 SELECT t.*,n,ms,leader FROM slice JOIN tracks t ON t.id=sample ORDER BY $sort,sample''',
          variables: [..._args(range), Variable.withInt(limit), Variable.withInt(page * pageSize)],
        )
        .get();
    return rows.map((r) {
      final t = _track(r);
      final (name, detail) = switch (kind) {
        RankKind.track => (t.title, t.displayArtist),
        RankKind.album => (t.album, t.albumArtist.isEmpty ? t.artist : t.albumArtist),
        RankKind.artist => (t.displayArtist, ''),
        RankKind.genre => (t.genre.trim(), ''),
      };
      return (
        track: t,
        name: name,
        detail: detail,
        plays: r.read<int>('n'),
        time: Duration(milliseconds: r.read<int>('ms')),
        leader: r.read<int>('leader'),
      );
    }).toList();
  }

  Future<Dashboard> dashboard(StatsWindow window, StatsPeriod period) async {
    final range = window.range;
    final days = await _rows("""SELECT date(played_at,'unixepoch','localtime') AS day,
 count(*) AS n,sum(listened_ms) AS ms FROM plays WHERE $_where GROUP BY day ORDER BY day""", range);
    final hours = await _rows("""SELECT strftime('%w%H',played_at,'unixepoch','localtime') AS slot,
 count(*) AS n,sum(listened_ms) AS ms FROM plays WHERE $_where GROUP BY slot""", range);
    final heat = List.filled(168, 0.0), byHour = List.filled(24, 0), hourMs = List.filled(24, 0);
    for (final r in hours) {
      final key = int.parse(r.read<String>('slot')), h = key % 100, ms = r.read<int>('ms');
      heat[((key ~/ 100 + 6) % 7) * 24 + h] = ms / 60000;
      byHour[h] += r.read<int>('n');
      hourMs[h] += ms;
    }
    final first = days.isEmpty ? range.from : DateTime.parse(days.first.read<String>('day'));
    final last = range.to.subtract(const Duration(microseconds: 1));
    final years = period == StatsPeriod.allTime && (last.year - first.year) * 12 + last.month - first.month >= 48;
    final monthly = period == StatsPeriod.year || period == StatsPeriod.allTime;
    DateTime bucket(DateTime d) => years
        ? DateTime(d.year)
        : monthly
        ? DateTime(d.year, d.month)
        : d;
    final grouped = <DateTime, ActivityBar>{};
    int run = 0, longest = 0, plays = 0, ms = 0;
    (DateTime, DateTime)? longestRun;
    int? prev;
    ActivityBar? best;
    for (final r in days) {
      final d = DateTime.parse(r.read<String>('day')), day = ordinal(d);
      final n = r.read<int>('n'), m = r.read<int>('ms'), duration = Duration(milliseconds: m);
      plays += n;
      ms += m;
      run = prev == day - 1 ? run + 1 : 1;
      if (run > longest) {
        longest = run;
        longestRun = (DateTime(d.year, d.month, d.day - run + 1), d);
      }
      prev = day;
      if (best == null || duration > best.listened) best = ActivityBar(d, duration, n);
      final b = bucket(d), old = grouped[b];
      grouped[b] = ActivityBar(b, (old?.listened ?? Duration.zero) + duration, (old?.plays ?? 0) + n);
    }
    final bars = <ActivityBar>[];
    if (period == StatsPeriod.today) {
      for (var i = 0; i <= last.hour; i++) {
        bars.add(
          ActivityBar(
            DateTime.utc(first.year, first.month, first.day, i),
            Duration(milliseconds: hourMs[i]),
            byHour[i],
          ),
        );
      }
    } else if (days.isNotEmpty) {
      var d = bucket(period == StatsPeriod.allTime ? first : range.from);
      final end = range.to;
      while (d.isBefore(end)) {
        bars.add(grouped[d] ?? ActivityBar(d, Duration.zero, 0));
        d = years
            ? DateTime(d.year + 1)
            : monthly
            ? DateTime(d.year, d.month + 1)
            : DateTime(d.year, d.month, d.day + 1);
      }
    }
    final counts = await _db
        .customSelect(
          """
 WITH heard AS (SELECT DISTINCT track_id FROM plays WHERE $_where),
 artists AS (SELECT t.id AS song,$_artist AS name,
 (SELECT min(played_at) FROM plays WHERE track_id=t.id) AS debut
 FROM tracks t WHERE t.id IN (SELECT track_id FROM heard)),
 known AS (SELECT DISTINCT $_artist AS name FROM tracks t WHERE EXISTS
 (SELECT 1 FROM plays WHERE track_id=t.id AND played_at<?))
 SELECT count(*) AS songs,count(DISTINCT nullif(name,'')) AS artists,
 count(*) FILTER(WHERE debut>=?) AS fresh,count(DISTINCT nullif(name,'')) FILTER(WHERE name NOT IN known) AS discoveries FROM artists""",
          variables: [..._args(range), Variable.withDateTime(range.from), Variable.withDateTime(range.from)],
        )
        .getSingle();
    (int, int)? comparison;
    if (window.previous case final p?) {
      final r = (await _rows('SELECT count(*) n,coalesce(sum(listened_ms),0) ms FROM plays WHERE $_where', p)).single;
      if (r.read<int>('n') > 0) comparison = (r.read<int>('n'), r.read<int>('ms'));
    }
    Future<List<RankRow>> leaders(RankKind k) async => plays == 0 ? [] : ranking(range, k, limit: 5);
    Future<List<Ranked<String>>> names(RankKind k) async => [
      for (final r in await leaders(k)) Ranked(r.name, r.plays, r.time),
    ];
    final base = ListeningStats(
      from: range.from,
      to: range.to,
      plays: plays,
      listened: Duration(milliseconds: ms),
      topTracks: [for (final r in await leaders(RankKind.track)) Ranked(r.track, r.plays, r.time)],
      topArtists: await names(RankKind.artist),
      topGenres: await names(RankKind.genre),
      byHour: byHour,
      activeDays: days.length,
      longestStreakDays: longest,
      distinctTracks: counts.read<int>('songs'),
    );
    return Dashboard(
      base: base,
      artists: counts.read<int>('artists'),
      newSongs: counts.read<int>('fresh'),
      newArtists: counts.read<int>('discoveries'),
      streak: prev != null && ordinal(last) - prev <= (window.current ? 1 : 0) ? run : 0,
      best: best,
      bars: bars,
      heat: heat,
      previous: comparison,
      years: years,
      first: first,
      longestRun: longestRun,
    );
  }

  Future<LibraryStats> librarySummary() async {
    final r = await _db.customSelect(
      """SELECT count(*) songs,count(DISTINCT nullif($_artist,'')) artists,
 (SELECT count(*) FROM (SELECT album FROM tracks WHERE $_local AND album<>'' GROUP BY album,$_albumArtist)) albums,
 coalesce(sum(duration_ms),0) total,coalesce(sum(file_size),0) bytes,
 count(*) FILTER(WHERE EXISTS(SELECT 1 FROM favorites WHERE track_id=t.id)) liked,
 count(*) FILTER(WHERE NOT EXISTS(SELECT 1 FROM plays WHERE track_id=t.id)) unheard,
 count(artwork_path) covers,count(*) FILTER(WHERE artist<>'' AND album<>'') tagged FROM tracks t WHERE $_local""",
    ).getSingle();
    Future<Track?> extreme(String order) async {
      final row = await _db
          .customSelect('SELECT * FROM tracks WHERE $_local AND duration_ms>0 ORDER BY duration_ms $order LIMIT 1')
          .getSingleOrNull();
      return row == null ? null : _track(row);
    }

    Future<List<MapEntry<String, int>>> groups(String field, String condition) async => [
      for (final row
          in await _db
              .customSelect(
                'SELECT $field k,count(*) n FROM tracks WHERE $_local AND $condition GROUP BY k ORDER BY n DESC,k LIMIT 12',
              )
              .get())
        MapEntry(row.read<String>('k'), row.read<int>('n')),
    ];
    final ext =
        "CASE ${[for (var i = 2; i <= 6; i++) "WHEN substr(uri,-$i,1)='.' THEN lower(substr(uri,-${i - 1}))"].join(' ')} ELSE '—' END";
    return LibraryStats(
      songs: r.read<int>('songs'),
      artists: r.read<int>('artists'),
      albums: r.read<int>('albums'),
      totalLength: Duration(milliseconds: r.read<int>('total')),
      bytes: r.read<int>('bytes'),
      favorites: r.read<int>('liked'),
      neverPlayed: r.read<int>('unheard'),
      withCover: r.read<int>('covers'),
      withTags: r.read<int>('tagged'),
      formats: await groups(ext, '1'),
      genres: await groups('trim(genre)', "trim(genre)<>''"),
      decades: [
        for (final d
            in await _db
                .customSelect(
                  'SELECT year/10*10 k,count(*) n FROM tracks WHERE $_local AND year BETWEEN 1000 AND 2999 GROUP BY k ORDER BY k',
                )
                .get())
          MapEntry(d.read<int>('k'), d.read<int>('n')),
      ],
      longest: await extreme('DESC'),
      shortest: await extreme('ASC'),
    );
  }
}
