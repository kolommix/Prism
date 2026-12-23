import 'package:flutter_test/flutter_test.dart';
import 'package:prism/features/desktop/application/desktop_extras.dart';
import 'package:prism/features/desktop/data/cover_lookup.dart';
import 'package:prism/features/desktop/data/discord_ipc.dart';
import 'package:prism/features/library/domain/track.dart';
import 'package:prism/features/player/engine/playback_engine.dart';
import 'package:prism/features/settings/domain/app_settings.dart';

void main() {
  test('late duration, pause scrubbing and seeks update the clock without publishing normal ticks', () {
    const time = Duration(milliseconds: 500);
    const start = EngineState(playing: true, trackId: 7);
    final moved = start.copyWith(position: const Duration(seconds: 1));
    final measured = moved.copyWith(duration: const Duration(minutes: 4));
    expect(discordClockChanged(start, moved, time, 2), isFalse);
    expect(discordClockChanged(moved, measured, time, 1), isTrue);
    expect(discordClockChanged(measured, measured.copyWith(position: const Duration(seconds: 8)), time, 1), isTrue);
    final paused = measured.copyWith(playing: false);
    expect(discordClockChanged(paused, paused.copyWith(position: const Duration(seconds: 2)), time, 1), isTrue);
    expect(
      discordClockChanged(paused, paused.copyWith(bufferedPosition: const Duration(seconds: 20)), time, 1),
      isFalse,
    );
  });
  const song = Track(id: 1, uri: r'C:\Music\song.mp3', title: 'Song', artist: 'Band');
  final info = CoverInfo(linkUrl: 'https://music.apple.com/x', linkLabel: 'Apple Music');

  test('new card, clickable fields and actual badge above art, with a fallback', () {
    const prefs = AppSettings(discordPresence: true, discordCardStyle: DiscordCardStyle.player);
    final art = CoverInfo(coverUrl: 'https://is1-ssl.mzstatic.com/image.jpg', linkUrl: 'https://music.apple.com/song');
    final frame = discordSongFrame(
      song,
      prefs,
      playing: true,
      position: Duration.zero,
      duration: const Duration(minutes: 3),
      speed: 1.25,
      info: art,
    )!;
    final a = (frame['args'] as Map)['activity'] as Map;
    expect(a['details'], '▶  Song');
    expect(a['state'], contains('1.25×'));
    expect(a['state_url'], endsWith('Band'));
    final assets = a['assets'] as Map;
    expect(assets['large_url'], art.linkUrl);
    expect(assets['small_image'], prismDiscordLogo);
    expect(assets['small_url'], prismDownloadUrl);
    final plain = (plainActivity(frame)['args'] as Map)['activity'] as Map;
    expect(plain['state_url'], isNull);
    expect((plain['assets'] as Map).keys, unorderedEquals(['large_image', 'large_text']));
    expect(plain['timestamps'], a['timestamps']);
  });

  test('no metadata, clock or room in minimal status, optionally hide pauses', () {
    const prefs = AppSettings(
      discordPresence: true,
      discordCardStyle: DiscordCardStyle.minimal,
      discordHidePaused: true,
    );
    final room = DiscordRoom();
    final party = room.party(connected: true, guests: 1)!;
    expect(room.party(connected: true, guests: 2)!.$1, party.$1);
    expect(room.party(connected: false, guests: 2), isNull);
    expect(room.party(connected: true, guests: 1)!.$1, isNot(party.$1));
    Map<String, Object?>? render(bool playing) => discordSongFrame(
      song,
      prefs,
      playing: playing,
      position: const Duration(seconds: 2),
      duration: const Duration(seconds: 10),
      party: party,
      info: info,
    );
    final act = (render(true)!['args'] as Map)['activity'] as Map;
    expect(act.keys, unorderedEquals(['type', 'status_display_type', 'state', 'details', 'assets']));
    for (final value in ['Song', 'Band', party.$1, 'apple.com', song.uri]) {
      expect(act.toString(), isNot(contains(value)));
    }
    expect(render(false), isNull);
    expect(AppSettings.fromJson(prefs.toJson()), prefs);
    expect(AppSettings.fromJson({}).discordCardStyle, DiscordCardStyle.classic);
  });

  test('classic preserves tagged numbers, uses album art and links to the recording', () {
    final frame = discordSongFrame(
      song.copyWith(title: '99 Luftballons', artist: 'Nena', album: 'Nena'),
      const AppSettings(discordPresence: true),
      playing: true, position: const Duration(seconds: 10), duration: const Duration(minutes: 3),
      speed: 1.5, info: CoverInfo(title: 'Other song', artist: 'Other artist',
        coverUrl: 'https://is1-ssl.mzstatic.com/image.jpg', linkUrl: 'https://music.apple.com/song'),
    )!;
    final a = (frame['args'] as Map)['activity'] as Map;
    expect(a['details'], '99 Luftballons');
    expect(a['state'], 'Nena');
    expect(a['details_url'], 'https://music.apple.com/song');
    expect(a['assets']['large_text'], 'Nena');
    expect(a['assets']['small_image'], isNull);
    expect(a['timestamps']['end'] - a['timestamps']['start'], 120000);
  });

  test('strip private queries and reject deceptive hosts', () {
    const uri = 'https://audius.co/artist/song';
    expect(discordButtons(song.copyWith(uri: '$uri?token=sample#123'), null, 'Song', 'Band').single.$2, uri);
    expect(
      discordButtons(song.copyWith(uri: 'https://www.youtube.com.example/watch?v=a'), null, 'Song', 'Band').single.$2,
      startsWith('https://www.youtube.com/results'),
    );
    expect(discordCover('https://127.0.0.1/image'), isNull);
    expect(discordCover('https://i.ytimg.com/image?token=example'), isNull);
  });

  test('"Get Prism" takes the second button, the song link stays first', () {
    final buttons = discordButtons(song, info, 'Song', 'Band', prismButton: true);
    expect(buttons.length, 2);
    expect(buttons.first.$2, startsWith('https://www.youtube.com/results?search_query='));
    expect(buttons.last.$2, 'https://github.com/kolommix/Prism/releases/latest');
    final frame = activityFrame(
      title: 'Song',
      artist: 'Band',
      album: '',
      playing: true,
      position: Duration.zero,
      duration: const Duration(minutes: 3),
      nowMs: 1700000000000,
      pid: 7,
      buttons: buttons,
    );
    final sent = ((frame['args'] as Map)['activity'] as Map)['buttons'] as List;
    expect(sent.length, 2);
    expect((sent.last as Map)['url'], prismDownloadUrl);
  });

  test('switched off: the Apple Music / Deezer link as before', () {
    final buttons = discordButtons(song, info, 'Song', 'Band');
    expect(buttons.last.$2, 'https://music.apple.com/x');
  });
}
