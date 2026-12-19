import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prism/features/library/data/library_repository.dart';
import 'package:prism/features/library/presentation/library_page.dart';
import 'package:prism/features/library/presentation/widgets/song_scroll_view.dart';
import 'package:prism/features/library/presentation/widgets/track_tile.dart';
import 'package:prism/l10n/l10n.dart';

import 'feedback_fixture.dart';

void main() {
  test('fast scroll labels follow the library sort in Russian', () {
    setAppLocale(const Locale('ru'));
    addTearDown(() => setAppLocale(const Locale('en')));
    final song = FeedbackFixture().tracks.last;
    expect(songScrollHint(song, TrackSort.title, 0), 'Я');
    expect(songScrollHint(song, TrackSort.artist, 0), 'T');
    expect(songScrollHint(song, TrackSort.album, 0), 'О');
    expect(songScrollHint(song, TrackSort.recentlyAdded, 0), monthYear(song.addedAt!));
    expect(songScrollHint(song, TrackSort.duration, 0), contains(':'));
    expect(songScrollHint(song, null, 2), '#3');
  });

  for (final compact in [true, false]) {
    testWidgets('browse, fast drag, restore and filter offline lists, compact=$compact', (tester) async {
      final fixture = FeedbackFixture();
      addTearDown(fixture.player.dispose);
      tester.view.physicalSize = compact ? const Size(344, 760) : const Size(1140, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      setAppLocale(Locale(compact ? 'ru' : 'en'));
      addTearDown(() => setAppLocale(const Locale('en')));
      await tester.pumpWidget(fixture.app(const LibraryPage(), scale: compact ? 1.27 : 1, mono: compact));
      await tester.pumpAndSettle();
      Finder key(String id) => find.byKey(ValueKey(id));
      final rail = key('songs-scroll-rail');
      expect(rail, findsOneWidget);
      final rect = tester.getRect(rail);
      final gesture = await tester.startGesture(Offset(rect.center.dx, rect.top + 16));
      await tester.pump(const Duration(milliseconds: 130));
      await gesture.moveTo(Offset(rect.center.dx, rect.bottom - 1));
      await tester.pump();
      expect(find.text('Я'), findsOneWidget);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.text(fixture.tracks.last.title).hitTestable(), findsOneWidget);
      Future<void> tap(String id) async {
        await tester.tap(key(id));
        await tester.pumpAndSettle();
      }

      await tap('songs-favorites');
      expect(rail, findsNothing);
      expect(find.byType(TrackTile), findsNWidgets(3));
      await tap('library-offline');
      expect(find.byType(TrackTile), findsOneWidget);
      expect(tester.widget<TrackTile>(find.byType(TrackTile)).track.id, 4);
      await tap('songs-frequent');
      expect(tester.widget<TrackTile>(find.byType(TrackTile)).track.id, 6);
      await tester.tap(find.text(l10n.shuffle));
      await tester.pumpAndSettle();
      expect(fixture.player.queue.tracks.single.id, 6);
      await tap('library-offline');
      expect(find.byType(TrackTile), findsNWidgets(2));
      await tap('songs-all');
      expect(find.text(fixture.tracks.last.title).hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
