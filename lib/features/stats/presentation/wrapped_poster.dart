part of 'wrapped.dart';

bool _local(String path) =>
    path.startsWith('/') && !path.startsWith('//') ||
    RegExp(r'^[A-Za-z]:[\\/]').hasMatch(path);
ImageProvider _image(String path) => ResizeImage(
  FileImage(File(path)),
  width: 720,
  height: 720,
  policy: ResizeImagePolicy.fit,
);
Iterable<String> _images(WrappedReport r, Spread slide) {
  final songs = r.stats.topTracks.map((t) => t.item.artworkPath);
  return (switch (slide) {
    Spread.song || Spread.finale => songs.take(1),
    Spread.tracks => songs,
    Spread.albums => r.albums.map((a) => a.track.artworkPath),
    Spread.repeat => [r.returning?.$1.artworkPath],
    Spread.bookends => [
      r.bookends?.$1.track.artworkPath,
      r.bookends?.$2.track.artworkPath,
    ],
    _ => const <String>[],
  }).whereType<String>().where(_local);
}

Widget _line(String text, double size, {FontWeight weight = FontWeight.w600}) =>
    FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        text.length > 90 ? "${text.characters.take(78)}…" : text,
        maxLines: 1,
        softWrap: false,
        style: TextStyle(
          height: 1.09,
          fontSize: size,
          letterSpacing: size > 32 ? -size * .042 : 0,
          fontWeight: weight,
        ),
      ),
    );

class _Grooves extends CustomPainter {
  const _Grooves(this.color, this.variant);
  final Color color;
  final int variant;
  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width / 230
      ..color = color;
    canvas.translate(size.width / 2, size.height / 2);
    for (int i = 0; i < 24; i++) {
      final k = size.width * (.106 + i * .016);
      if (variant % 3 == 0) {
        canvas.drawCircle(Offset.zero, k, pen);
      } else if (variant % 3 == 1) {
        canvas.rotate(.033);
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset.zero,
            width: k * 1.52,
            height: k * 1.52,
          ),
          pen,
        );
      } else {
        canvas.rotate(.075);
        canvas.drawOval(
          Rect.fromCenter(center: Offset.zero, width: k * 2, height: k),
          pen,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Grooves old) =>
      old.variant != variant || old.color != color;
}

Widget _frame(
  WrappedReport r,
  Spread slide,
  Ink ink,
  Color? seed,
  double height,
  Key? key,
  GlobalKey? boundary,
) => FittedBox(
  key: key,
  child: RepaintBoundary(
    key: boundary,
    child: SizedBox(
      width: 480,
      height: height,
      child: MediaQuery.withNoTextScaling(
        child: _Poster(r, slide, ink, seed, boundary == null, height),
      ),
    ),
  ),
);

class _Poster extends StatelessWidget {
  const _Poster(
    this.report,
    this.slide,
    this.ink,
    this.seed,
    this.animate,
    this.height,
  );
  final double height;
  final WrappedReport report;
  final Spread slide;
  final Ink ink;
  final Color? seed;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final r = report, s = r.stats, d = r.dashboard;
    final scheme = Theme.of(context).colorScheme;
    final reverse = const {
      Spread.song,
      Spread.streak,
      Spread.albums,
      Spread.day,
      Spread.repeat,
      Spread.badges,
    }.contains(slide);
    final palette = switch (ink) {
      Ink.theme => (scheme.surface, scheme.primary),
      Ink.cover when seed != null => (() {
        final colors = ColorScheme.fromSeed(
          seedColor: seed!,
          brightness: Brightness.dark,
        );
        return (colors.surface, colors.primary);
      })(),
      _ => (const Color(0xff111113), const Color(0xfff1f0eb)),
    };
    final (bg, fg) = reverse ? (palette.$2, palette.$1) : palette;
    Widget grooves(double width, int variant, [double alpha = 1]) =>
        CustomPaint(
          size: Size.square(width),
          painter: _Grooves(fg.withValues(alpha: alpha), variant),
        );
    Widget art(String? path, double width) {
      Widget fallback() => ColoredBox(
        color: fg.withValues(alpha: .09),
        child: grooves(width, 0),
      );
      return SizedBox.square(
        dimension: width,
        child: path != null && _local(path)
            ? Image(
                image: _image(path),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallback(),
              )
            : fallback(),
      );
    }

    Widget rule() => Container(height: 1, color: fg.withValues(alpha: .42));
    Widget label(String t) => _line(t, 19, weight: FontWeight.w500);
    Widget number(int value) => !animate
        ? _line(fmtNum(value), 154, weight: FontWeight.w600)
        : TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: value.toDouble()),
            duration: context.motion.d(const Duration(milliseconds: 890)),
            curve: PrismMotion.curve,
            builder: (context, n, _) =>
                _line(fmtNum(n.round()), 154, weight: FontWeight.w600),
          );
    Widget bars(List<int> values, {double height = 130}) {
      final max = math.max<int>(1, values.reduce(math.max));
      return SizedBox(
        height: height,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final v in values)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 3),
                  child: ColoredBox(
                    color: v == max ? fg : fg.withValues(alpha: .58),
                    child: SizedBox(height: 2 + (height - 2) * v / max),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    Widget proportion(double fraction) => ClipRRect(
      borderRadius: context.shape.small,
      child: LinearProgressIndicator(
        minHeight: 12,
        value: fraction.clamp(0, 1),
        color: fg,
        backgroundColor: fg.withValues(alpha: .15),
      ),
    );
    Widget row(String left, String right) => Row(
      children: [
        Expanded(child: label(left)),
        const SizedBox(width: 12),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: _line(right, 27),
          ),
        ),
      ],
    );
    Widget title(String t) => _line(t, 41, weight: FontWeight.w600);
    const gap = SizedBox(height: 14);
    final tall = height > 592;
    List<Widget> body() {
      switch (slide) {
        case Spread.total:
          final m = s.listened.inMinutes;
          return [
            title(l10n.wrapTime),
            const Spacer(),
            if (m > 0) number(m) else _line(longTime(s.listened), 118),
            if (m > 0) _line(l10n.statsMinutesUnit(m), 46),
            gap,
            label(
              m > 0
                  ? '${longTime(s.listened)}    /    ${l10n.nPlays(s.plays)}'
                  : l10n.nPlays(s.plays),
            ),
            const Spacer(),
            rule(),
            gap,
            row(l10n.wrapDays, fmtNum(s.activeDays)),
            if (tall && s.activeDays > 0) ...[
              gap,
              row(l10n.wrapAvgDay, longTime(s.listened ~/ s.activeDays)),
              gap,
              row(l10n.wrapUnique, fmtNum(s.distinctTracks)),
            ],
          ];
        case Spread.song:
        case Spread.repeat:
          final repeat = slide == Spread.repeat;
          final top = s.topTracks.first;
          final t = repeat ? r.returning!.$1 : top.item;
          return [
            title(repeat ? l10n.wrapRepeat : l10n.yourTopSong),
            gap,
            Expanded(
              child: Align(
                alignment: repeat
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                child: FittedBox(child: art(t.artworkPath, 330)),
              ),
            ),
            gap,
            title(t.title),
            label(t.displayArtist),
            gap,
            label(
              repeat
                  ? l10n.nDays(r.returning!.$2)
                  : '${l10n.nPlays(top.plays)}   /   ${longTime(top.listened)}',
            ),
            if (!repeat && tall && s.plays > 0) ...[
              gap,
              proportion(top.plays / s.plays),
              row(
                l10n.wrapArtistShare,
                '${fmtNum(top.plays * 100 / s.plays, 1)}%',
              ),
            ],
          ];
        case Spread.artists:
        case Spread.tracks:
        case Spread.albums:
        case Spread.genres:
          final entries = switch (slide) {
            Spread.tracks => [
              for (final t in s.topTracks)
                (
                  t.item.title,
                  t.item.displayArtist,
                  t.plays,
                  t.item.artworkPath,
                ),
            ],
            Spread.albums => [
              for (final a in r.albums)
                (a.name, a.detail, a.plays, a.track.artworkPath),
            ],
            _ => [
              for (final t
                  in slide == Spread.artists ? s.topArtists : s.topGenres)
                (t.item, '', t.plays, null as String?),
            ],
          };
          return [
            title(switch (slide) {
              Spread.tracks => l10n.topSongs,
              Spread.artists => l10n.topArtists,
              Spread.albums => l10n.topAlbums,
              _ => l10n.topGenres,
            }),
            gap,
            for (final (i, e) in entries.indexed) ...[
              rule(),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox(
                    width: 424,
                    child: Row(
                      children: [
                        if (slide == Spread.artists || slide == Spread.tracks)
                          SizedBox(width: 47, child: _line('0${i + 1}', 22)),
                        if (slide == Spread.tracks) ...[
                          art(e.$4, 55),
                          const SizedBox(width: 14),
                        ],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _line(
                                e.$1,
                                slide == Spread.artists ? 46 - i * 4 : 26,
                              ),
                              if (e.$2.isNotEmpty)
                                _line(e.$2, 16, weight: FontWeight.w400),
                              if (slide == Spread.genres) ...[
                                const SizedBox(height: 6),
                                FractionallySizedBox(
                                  widthFactor: e.$3 / entries.first.$3,
                                  child: Container(height: 8, color: fg),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 14),
                        _line(fmtNum(e.$3), 21),
                        if (slide == Spread.albums) ...[
                          const SizedBox(width: 16),
                          art(e.$4, 56),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
            gap,
            label(l10n.nPlays(s.plays)),
          ];
        case Spread.streak:
          return [
            title(l10n.longestListeningStreak),
            const Spacer(),
            number(s.longestStreakDays),
            label(l10n.wrapStreakDaily),
            const Spacer(),
            if (d?.longestRun case final run?) ...[
              rule(),
              gap,
              row(fullDate(run.$1), fullDate(run.$2)),
            ],
            if (tall) ...[
              gap,
              proportion(s.longestStreakDays / math.max(1, s.activeDays)),
              gap,
              row(l10n.wrapDayCount, fmtNum(s.activeDays)),
            ],
          ];
        case Spread.bookends:
          final ends = r.bookends!;
          return [
            title(l10n.wrapStartEnd),
            gap,
            for (final (i, record) in [ends.$1, ends.$2].indexed) ...[
              rule(),
              Expanded(
                child: Row(
                  children: [
                    art(record.track.artworkPath, tall ? 128 : 94),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _line(
                            (i == 0 ? l10n.wrapOpening : l10n.wrapClosing)
                                .toUpperCase(),
                            15,
                            weight: FontWeight.w500,
                          ),
                          const SizedBox(height: 8),
                          _line(record.track.title, 32),
                          label(record.track.displayArtist),
                          const SizedBox(height: 8),
                          _line(
                            '${fullDate(record.playedAt)}    /    ${timeShort(record.playedAt)}',
                            17,
                            weight: FontWeight.w500,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ];
        case Spread.rhythm:
          final weekdays = [
            if (d != null)
              for (int i = 0; i < 7; i++)
                d.heat.skip(i * 24).take(24).reduce((a, b) => a + b),
          ];
          return [
            title(l10n.whenYouListen),
            const Spacer(),
            _line('${s.peakHour.toString().padLeft(2, '0')}:00', 77),
            gap,
            bars(s.byHour, height: tall ? 104 : 80),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final hour in ['00', '06', '12', '18', '24']) label(hour),
              ],
            ),
            const Spacer(),
            if (weekdays.isNotEmpty && d != null && tall) ...[
              label(l10n.wrapHeat),
              gap,
              SizedBox(
                height: 112,
                child: CustomPaint(
                  painter: _WeekMap(d.heat, fg),
                  child: const SizedBox.expand(),
                ),
              ),
              gap,
            ],
            if (weekdays.isNotEmpty)
              row(
                l10n.wrapMost,
                weekdayShort(weekdays.indexOf(weekdays.reduce(math.max)) + 1),
              ),
          ];
        case Spread.day:
          return [
            title(l10n.biggestDay),
            const Spacer(),
            _line(weekdayShort(d!.best!.start.weekday).toUpperCase(), 94),
            title(fullDate(d.best!.start)),
            const Spacer(),
            rule(),
            gap,
            row(longTime(d.best!.listened), l10n.nPlays(d.best!.plays)),
          ];
        case Spread.discoveries:
          return [
            title(l10n.wrapDiscoveries),
            const Spacer(),
            number(d!.newSongs),
            label(l10n.statsNewVsRepeatNote(d.newSongs)),
            gap,
            rule(),
            gap,
            Align(
              alignment: Alignment.centerRight,
              child: _line(l10n.nNewArtists(d.newArtists), 35),
            ),
            const Spacer(),
          ];
        case Spread.evolution:
          final daily = r.period == StatsPeriod.month;
          final peak = d!.bars.reduce(
            (a, b) => a.listened >= b.listened ? a : b,
          );
          String axis(DateTime dt) => daily
              ? dateShort(dt)
              : d.years
              ? '${dt.year}'
              : monthYear(dt);
          return [
            title(
              daily
                  ? l10n.wrapDailyChart
                  : d.years
                  ? l10n.wrapYearlyChart
                  : l10n.wrapMonthlyChart,
            ),
            const Spacer(),
            label(daily || d.years ? l10n.wrapMost : l10n.wrapPeak),
            row(axis(peak.start), longTime(peak.listened)),
            gap,
            bars([for (final b in d.bars) b.listened.inMilliseconds]),
            gap,
            row(axis(d.bars.first.start), axis(d.bars.last.start)),
            const Spacer(),
          ];
        case Spread.comparison:
          final prev = Duration(milliseconds: d!.previous!.$2);
          final diff =
              (s.listened.inMilliseconds / prev.inMilliseconds - 1) * 100;
          return [
            title(l10n.wrapChange),
            const Spacer(),
            _line('${diff > 0 ? "+" : ""}${fmtNum(diff, 1)}%', 105),
            const Spacer(),
            row(l10n.wrapNow, longTime(s.listened)),
            gap,
            proportion(
              s.listened.inMilliseconds /
                  math.max(prev.inMilliseconds, s.listened.inMilliseconds),
            ),
            gap,
            row(l10n.statsPrevious, longTime(prev)),
            gap,
            proportion(
              prev.inMilliseconds /
                  math.max(prev.inMilliseconds, s.listened.inMilliseconds),
            ),
          ];
        case Spread.badges:
          return [
            title(l10n.wrapStyle),
            gap,
            for (final m in r.merits) ...[
              rule(),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox(
                    width: 424,
                    child: Row(
                      children: [
                        grooves(54, m.index),
                        const SizedBox(width: 15),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _line(
                                [
                                  l10n.wrapNight,
                                  l10n.wrapExplorer,
                                  l10n.wrapDaily,
                                  l10n.wrapRepeat,
                                ][m.index],
                                26,
                              ),
                              Text(
                                [
                                  l10n.wrapNightRule,
                                  l10n.wrapExplorerRule,
                                  l10n.wrapDailyRule,
                                  l10n.wrapRepeatRule,
                                ][m.index],
                                style: const TextStyle(
                                  fontSize: 15,
                                  height: 1.1,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ];
        case Spread.finale:
          final top = s.topTracks.firstOrNull?.item;
          return [
            title(l10n.wrapSummary),
            const Spacer(),
            _line(longTime(s.listened), 74),
            label(
              '${l10n.nPlays(s.plays)}    /    ${l10n.nDifferentSongs(s.distinctTracks)}',
            ),
            gap,
            if (d != null) row(l10n.wrapArtists, fmtNum(d.artists)),
            const Spacer(),
            rule(),
            gap,
            if (top != null)
              Row(
                children: [
                  art(top.artworkPath, 96),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        label('01   /   ${l10n.yourTopSong}'),
                        _line(top.title, 32),
                        label(top.displayArtist),
                      ],
                    ),
                  ),
                ],
              ),
            if (s.topArtists.isNotEmpty) ...[
              gap,
              row(l10n.wrapMainArtist, s.topArtists.first.item),
            ],
          ];
      }
    }

    return ColoredBox(
      color: bg,
      child: DefaultTextStyle(
        style: TextStyle(color: fg, fontWeight: FontWeight.w500),
        child: Stack(
          children: [
            if (!const {
              Spread.artists,
              Spread.tracks,
              Spread.albums,
              Spread.genres,
              Spread.badges,
              Spread.evolution,
              Spread.rhythm,
              Spread.bookends,
            }.contains(slide))
              Positioned(
                top: 55,
                right: -157,
                child: grooves(445, slide.index + 1, .22),
              ),
            Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CustomPaint(
                        size: const Size(24, 22),
                        painter: _Grooves(fg, 0),
                      ),
                      const SizedBox(width: 7),
                      _line('Prism', 18),
                      const SizedBox(width: 18),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: _line(
                            '${r.preview ? "${l10n.wrapPreview}   /   " : ""}${_date(r.period, s.from)}',
                            16,
                          ),
                        ),
                      ),
                    ],
                  ),
                  gap,
                  rule(),
                  gap,
                  ...body(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

@visibleForTesting
Widget exportProof(
  WrappedReport r,
  Spread slide,
  GlobalKey boundary,
  bool square,
) => _frame(
  r,
  slide,
  Ink.mono,
  null,
  square ? 480 : 480 * 16 / 9,
  null,
  boundary,
);

/// Each cell is listening time in that local weekday/hour, shared with Stats.
class _WeekMap extends CustomPainter {
  const _WeekMap(this.values, this.color);
  final List<double> values;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final peak = values.fold<double>(0, math.max);
    final pen = Paint();
    final day = TextPainter(textDirection: TextDirection.ltr);
    final width = (size.width - 36) / 24, height = size.height / 7;
    for (var i = 0; i < 7; i++) {
      day.text = TextSpan(
        text: weekdayShort(i + 1),
        style: TextStyle(color: color, fontSize: 12),
      );
      day.layout();
      day.paint(canvas, Offset(0, i * height + (height - day.height) / 2));
      for (var h = 0; h < 24; h++) {
        final amount = values[i * 24 + h];
        final strength = peak > 0 ? math.sqrt(amount / peak) : 0.0;
        pen.color = color.withValues(alpha: .09 + .91 * strength);
        canvas.drawRect(
          Rect.fromLTWH(36 + h * width, i * height, width - 2, height - 2),
          pen,
        );
      }
    }
    day.dispose();
  }

  @override
  bool shouldRepaint(_WeekMap old) =>
      values != old.values || color != old.color;
}
