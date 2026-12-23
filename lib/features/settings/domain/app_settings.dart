import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../core/theme/theme_config.dart';
import '../../audio_fx/domain/loudness.dart';
import '../../background/domain/background_config.dart';

part 'app_settings.freezed.dart';
part 'app_settings.g.dart';

enum DiscordCardStyle { player, classic, minimal }

/// All user preferences (persisted as one JSON blob).
@freezed
abstract class AppSettings with _$AppSettings {
  const AppSettings._();

  const factory AppSettings({
    @Default(defaultTheme) ThemeConfig theme,

    /// Asks GitHub for a newer version when the app starts, at most once a day.
    @Default(true) bool autoCheckUpdates,

    /// App language: '' = same as the system, 'en', 'ru'.
    @Default('') String localeCode,

    /// Turns most animations off (also honoured: the OS accessibility flag).
    @Default(false) bool reduceMotion,

    /// Automatic overlap in seconds when transitions are enabled.
    @Default(0) int crossfadeSeconds,

    /// Null for older settings, which used the duration as the on/off switch.
    bool? smoothTransitions,

    /// Windows: closing the window keeps playing in the tray.
    @Default(true) bool closeToTray,

    /// Windows: a little more processor time than normal programs, so music
    /// and the screen don't stutter when the PC is busy (ProcessPriority).
    @Default(true) bool highPriority,

    /// Loudness normalisation (ReplayGain tags or Prism's own measurement).
    @Default(NormalizationMode.off) NormalizationMode normalization,

    /// Measure loudness in the background for tracks without ReplayGain tags.
    @Default(true) bool autoAnalyzeLoudness,

    /// Look up lyrics on lrclib.net (sends title/artist/album/duration only).
    @Default(true) bool onlineLyrics,

    /// Save lyrics for every song in the background (needs [onlineLyrics]),
    /// so Search can find any song by a line.
    @Default(false) bool lyricsForLibrary,

    /// Fetch only newly added songs, without a backfill of old tracks.
    @Default(false) bool lyricsForNewTracks,

    /// Find missing covers, artists and albums online (sends title and artist
    /// to Apple's and Deezer's public search). Files are never changed.
    @Default(true) bool autoFindInfo,

    /// How strongly the visualizer reacts, 0.5..2.
    @Default(1.0) double visualizerSensitivity,

    /// Saved visualizer view. Unknown values fall back to the record.
    @Default('vinyl') String visualizerStyle,

    /// 30 fps and fewer details.
    @Default(false) bool visualizerLowPower,

    /// Android: real-time FFT of what is playing (needs the microphone
    /// permission). Off = analysis of the file, which needs no permission.
    @Default(false) bool visualizerLive,

    /// A `VolumeStyle` name: the volume control in the player bar.
    @Default('line') String volumeStyle,

    /// Each song starts at the volume last set while it played (others keep
    /// the volume as it is).
    @Default(false) bool volumePerSong,

    @Default(false) bool autoUpdateMusicFolders,

    /// A `SeekBarStyle` name.
    @Default('waveform') String seekBarStyle,

    /// Every seek bar style moves with the music (analyses each song once).
    @Default(true) bool liveSeekBar,

    /// Seek bar look, for every style: own color (null = theme), size, number
    /// and thickness of the bars, brightness of the unplayed part, how much
    /// it moves with the music, the playhead and the time labels.
    int? seekBarColor,
    @Default(1.0) double seekBarSize,
    @Default(1.0) double seekBarDensity,
    @Default(1.0) double seekBarThickness,
    @Default(0.18) double seekBarDim,
    @Default(1.0) double seekBarReact,
    @Default(true) bool seekBarHead,
    @Default(true) bool seekBarTimes,

    /// Cover or animated background, all of its settings.
    @Default(BackgroundConfig()) BackgroundConfig background,

    /// Listen together through your own relay: `ws://` / `wss://` URL
    /// (`dart run tool/relay.dart`). Empty = the free public server.
    @Default('') String relayUrl,

    /// Sessions also work over the internet (song names pass through a free
    /// public message server, scrambled with the session code). Off = same
    /// Wi-Fi only, nothing leaves the network.
    @Default(true) bool togetherInternet,

    /// Name friends see in a session; empty = the computer's name.
    @Default('') String togetherName,

    /// Listen together: friends may play, pause, skip, seek and add songs.
    @Default(true) bool togetherGuestControl,

    /// Equalizer page: all 10 bands instead of Bass / Mids / Treble.
    @Default(false) bool eqDetailed,

    /// Windows: show "Listening to …" on Discord.
    @Default(false) bool discordPresence,

    /// Overrides the app id built into Prism; empty = the built-in one.
    @Default('') String discordClientId,

    /// Look up album art and links for the status (sends title + artist to
    /// Apple's and Deezer's public search).
    @Default(true) bool discordCovers,

    /// A "Get Prism" button on the status (Prism's download page).
    @Default(true) bool discordPrismButton,

    /// Minimal shares playback state only. It also suppresses cover lookups.
    @Default(DiscordCardStyle.classic) DiscordCardStyle discordCardStyle,
    @Default(false) bool discordHidePaused,

    /// Unexpected errors show a short message with a Copy button (they are
    /// always written to the error log in Settings → About).
    @Default(true) bool errorPopups,

    /// Lyrics of every song shift by this much (ms, + = lyrics earlier), for
    /// headphones that play late (Bluetooth). Each song's own offset adds to it.
    @Default(0) int lyricsOffsetMs,
  }) = _AppSettings;

  factory AppSettings.fromJson(Map<String, dynamic> json) => _$AppSettingsFromJson(json);

  bool get transitionsEnabled => smoothTransitions ?? crossfadeSeconds > 0;
  Duration get crossfade => Duration(seconds: transitionsEnabled ? crossfadeSeconds.clamp(0, 12) : 0);
}
