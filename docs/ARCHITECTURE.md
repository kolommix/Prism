# Prism – Architecture

Cross-platform music player (Android + Windows), Flutter + Dart.

## Layers

Every feature folder uses the same layout. Dependencies only point *down*:

```
presentation/   widgets & pages (Riverpod ConsumerWidgets)
      │
application/    Riverpod providers, controllers (state + use-cases)
      │
domain/         pure Dart models & rules (freezed), no Flutter, no IO
      │
data/           repositories, scanners, IO (drift/SQLite, files)
```

```
lib/
  main.dart                 bootstrap: init backends, DB, player, OS integrations
  app.dart                  MaterialApp.router + theme from settings/cover colors
  core/
    db/                     drift schema (tables, migrations)
    router/                 go_router (StatefulShellRoute + full-screen player)
    theme/                  ThemeConfig (freezed), theme builder, ThemeExtensions,
                            album palette extraction
    motion/                 page transitions, SpringButton
    widgets/                GlassPanel, AmbientBackdrop, Artwork, LedDot
    sources/track_source.dart   ← main plug-in point (see below)
    providers.dart          app-wide singletons (overridden in bootstrap)
  features/
    library/                scan folders, tags, search, albums/artists/folders, favorites
    playlists/              playlists CRUD + ordering
    player/
      domain/playback_queue.dart    pure queue rules (shuffle/repeat/move…)
      engine/                       PlaybackEngine interface + just_audio impl
      application/                  PlayerController, sleep timer, persistence
      platform/                     Android audio_service, Windows SMTC + tray
      presentation/                 mini player, player bar, full player, queue
    settings/               AppSettings, theme editor, settings page
    shell/                  responsive scaffold (bottom nav ↔ sidebar)
    audio_fx/ editor/       equalizer, non-destructive editor (below)
    stats/                  play history, smart playlists, Wrapped cards
    lyrics/                 LRC parser, lyrics sources, karaoke view
    visualizer/             spectrum analysis + painters
    tools/                  tag writer, duplicates, backup/restore
    together/               listen-together relay, protocol, controller
    online/                 Spotify, YouTube, SoundCloud, Audius, Deezer, Apple Music, Yandex, imports (below)
    desktop/                Windows mini player + Discord (status, album art), Android widget sync
    background/             animated backgrounds: config, effects, PrismBackground, settings page
windows/runner/
  smtc_bridge.cpp           media keys + Windows media overlay (C++/WinRT)
  tray_bridge.cpp           notification-area icon + menu (Win32)
tool/
  relay.dart                standalone listen-together relay (dart run)
  build_release.ps1         installer + APKs into dist/
installer/prism.iss         Inno Setup script
```

## State management

* **Riverpod 3** (`flutter_riverpod`), hand-written providers (no generator).
* Things that need async setup (DB, player, settings) are created in
  `main.dart` and injected with `overrideWithValue` – every provider is then
  synchronous and trivially replaceable in tests.
* Lists come from drift `watch()` streams → `StreamProvider`, so the UI updates
  live while a scan is running.

## Library

* `LibraryScanner` walks folders, keeps only `.mp3 .flac .m4a .ogg .wav`,
  and is **incremental**: file size + mtime are stored, unchanged files are
  skipped. Tag parsing runs in a background isolate (`Isolate.run` per batch).
* `TagReader` interface; current impl = `audio_metadata_reader` (pure Dart,
  no native code). Covers are written once per album into
  `<app support>/artwork/<md5>.jpg`.
* SQLite tables: `tracks`, `library_folders`, `favorites`, `playlists`,
  `playlist_entries`, `saved_themes`. Favorites/playlists reference track ids;
  rescans upsert by path so ids (and therefore favorites) are stable.
* Search: pre-normalised `search_text` column (lower-case, accents stripped),
  every query token must match (`LIKE`). Fast enough for tens of thousands of
  songs; upgrade path is an FTS5 virtual table behind the same `search()` API.

## Playback

```
UI / Android notification / Windows SMTC & tray
                    │
             PlayerController  ── owns ──> PlaybackQueue (pure, tested)
                    │  feeds "current + next"
             PlaybackEngine (interface)
                    │
          JustAudioDeckEngine (two just_audio players)
           Android: ExoPlayer      Windows: libmpv via media_kit
```

* **Gapless**: the active player holds a 2-item playlist `[current, next]`;
  the backend pre-buffers `next` and switches without a gap. After the switch
  the engine drops item 0 and the controller appends the new next.
* **Crossfade** (setting 1–12 s): the idle player starts `next` at volume 0
  near the end, volumes ramp in opposite directions, then the players swap.
* Queue edits (play next, reorder, shuffle, remove) never interrupt the song –
  only the pre-buffered "next" is replaced.
* Last queue + position saved (shared_preferences) every 5 s and on pause;
  restored on start without auto-play.
* Sleep timer: fixed minutes or "end of song", with an 8 s fade-out.
* Android: `audio_service` foreground service → notification, lock screen,
  headset/Bluetooth buttons. `MainActivity` extends `AudioServiceActivity`.
* Windows: native C++ bridges (no extra packages, no Rust toolchain):
  `prism/smtc` (media keys + system media overlay with cover) and
  `prism/tray` (tray icon + Play/Pause/Next/Previous/Quit). Closing the window
  hides to tray (setting).

## Theme engine

* `ThemeConfig` (freezed + json) is the single source: colors, brightness
  (system/light/dark/AMOLED), corner radius, font, glass intensity, animation
  speed, dynamic color on/off. Export/import = the same JSON wrapped as
  `{"format":"prism-theme","version":1,"theme":{…}}` (values are clamped on
  import, so hand-edited files can't break the UI).
* `buildPrismTheme()` turns it into `ThemeData` + three `ThemeExtension`s:
  `PrismMotion` (speed, reduce motion), `PrismGlass` (blur/opacity),
  `PrismShape` (radius scale). Widgets read them via `context.motion`,
  `context.glass`, `context.shape` – nothing hard-codes durations or radii.
* **Black & white (default since 2026-11-02, `monochrome: true`)**: `monochromeScheme()`
  (greys only; white on black / black on white), selected states inverted
  (white pill, black text), `PrismLook.monochrome` (`context.look`) for widgets
  that adapt. Covers stay in color. No palette extraction and no theme lerp on
  track changes. Old settings on a built-in color preset are moved to it once
  (`SettingsStore.upgradeTheme`, font kept); own themes and theme files without
  the key stay colored (`ThemeConfig.upgradeJson`).
* Dynamic color (color themes): `AlbumPaletteExtractor` (palette_generator on a 96 px
  thumbnail) → seed color for `ColorScheme.fromSeed` + 3 gradient colors.
  `MaterialApp` lerps between themes, so a song change smoothly re-tints the app.

## Motion

* All durations go through `context.motion.d(...)` (speed multiplier, zero when
  *reduce motion* is on – app setting or the OS accessibility flag).
* Hero: the cover in the mini-player / desktop bar flies into the full player
  (route on the root navigator, custom slide-up transition).
* Backgrounds go through `PrismBackground`: `AmbientBackdrop` by default (cover decoded at 64 px, blurred + greyed
  once into a 48 px image, cached, stretched; cross-fades on track change, no timer; `isComplex` so the raster cache
  keeps it as a texture), or a `LiveBackground` (see Animated backgrounds).
* Design rules (unslop pass 2026-11-04): no hue gradients or colored glows,
  headings weight 600 max, one curve `PrismMotion.curve` (critically damped
  springs, no overshoot), selected = one surface step + hairline, and the one
  accent is the amber `LedDot` (`context.look.led`) on things that are live.
  Settings rows are `SettingsGroup` / `SettingsTile` (settings_widgets.dart).
  Visualizer styles live in `VisualizerPainter` (one ink color, LED peaks).
* Desktop player bar: favorite, full screen, `PlayerMoreButton` (MenuAnchor with the rarer tools and
  their state, dot when one is on), `VolumeSlider` (`playerVolumeProvider`). `ImmersivePlayerPage`
  (root navigator): lyrics left, cover right, Hero `panelArtHeroTag` from the side panel.
  `Routes.immersive` (click on the panel cover) fills the app window and leaves the window as it is;
  `Routes.immersiveWindow` (the bar's button) also makes the Windows window full screen (`WindowsFullScreen`, own code in `flutter_window.cpp`). F11 toggles either way.
* Seek bar: `SeekBarStyle` (Waveform, Ribbon, LED blocks, Tuner, Live spectrum) in `seek_bar_painters.dart`, all
  fed by one `SeekPaintData`. With `liveSeekBar` on (default) every style moves with the song (`musicAt`: spectrum if
  analysed, a gentle wobble if not) and gets a frame per refresh while playing; off, they only update when the playhead
  moves a pixel. Right-click to switch.
* `PrismLogo`: the mark tilts towards the mouse, a click spins it and sends rings + a background shockwave,
  right-click switches the background.
* `BeatPulse` (full player cover): bass from the precomputed spectrum scales the
  cover a little and a blurred halo glows with the level; ticker only while
  playing. Cover / lyrics / visualizer cross-fade. Sidebar selection is one
  pill that glides (`AnimatedPositioned`). Album/artist cards lift on hover and
  show a play button.
* Wheel scrolling: `_WheelGlide`, one activity following a moving target by real time.
* `SpringButton`: real spring simulation (`SpringSimulation`) on release.
* Waveform seek bar: the big one (full player) interpolates every frame with a
  `Ticker`; small ones (player bar, mini player) use a timer paced to one
  physical pixel of progress (a running ticker re-renders the window 60x/s).
  Time labels rebuild once per second. A seek ignores the engine's stale
  position for up to 1.5 s (no jump back). Peaks are pseudo-random per track for now; the
  painter accepts any `List<double>` so real peaks can be plugged in.
* Reorderable queue/playlists with lifted, scaled drag proxy; staggered list
  entrance (only on first appearance, not for items scrolled back into view);
  cross-fading tab switches with state kept per tab.

## Responsive layout

`AppShell` (width-based):
* `< 760 px` – content, glass mini-player, glass bottom `NavigationBar`.
* `≥ 760 px` – sidebar (collapses to icons below 980 px) + content + full-width
  player bar; from `1180 px` a now-playing panel (cover + queue) on the right.

## How future features plug in

### Streaming integrations → `TrackSource` (implemented, see "Online services")
A new source implements `TrackSource` (resolve URI + headers, search) and is
registered in `TrackSourceRegistry`; its tracks carry `sourceId`. The engine
resolves every track through the registry, so queue, gapless, crossfade,
notification and media keys work unchanged. Tokens live in secure storage.

## Import from a photo

`PhotoReader` ("prism/ocr") reads the text on the device: Windows `ocr_bridge.cpp` (Windows.Media.Ocr, every installed
language once, on its own thread), Android `OcrPlugin.kt` (Tesseract4Android from JitPack, `rus+eng` tessdata_fast
4.1.0 fetched by Gradle with SHA-256 pins into assets; upright, small pictures doubled, dark ones inverted).
`ocrPageFromNative` merges Windows' readers (Russian base, the English reading on mostly-English rows), then
`songsFromPhoto` pairs a name with the smaller line under it (left-aligned or centered), drops buttons, headings,
counts and the status bar, keeps the column most songs start in, falls back to "Artist - Song" lines, adds lengths on the
same row. Several pictures = one list (`dedupeSongs`), then the usual `ImportFlow` (no preview). Entry points: Photo
button, dropped pictures, Android share sheet (`MainActivity` copies them to the cache), a picture path on the command line.

## Online services (implemented)

```
features/online/
  domain/      ExternalTrack (metadata only), MatchScorer, link parser,
               file parsers (CSV/JSON/M3U), OnlineException   ← pure, tested
  data/        OnlineHttp (retries/429/offline), OAuthClient (PKCE, loopback),
               OnlineConfig (local keys file), RemoteTrackStore, StreamCache,
               StreamProxy, ImportRepository (schema v10)
  services/    one folder per service, all `MusicServiceModule`:
               spotify/  youtube/ (YoutubeBackend: DataApi | Explode, +web reader)
               soundcloud/  audius/  link_only/ (Deezer, Apple Music)
  application/ OnlineHub (flags, builds modules), MatchService, ImportRunner
  presentation/ settings, import, import job (review + fix), terms notes
```

* **Isolation**: `OnlineHub` builds each module in its own try/catch from
  `online_config.json` + feature flags (prefs `online.flags`); a module that is
  off / not configured / throws only marks itself (`ModuleStatus`). Every
  network error becomes an `OnlineException` with a plain message;
  `isTransient` (offline, 429, 5xx) means "pause and retry later".
* **Search** has separate providers for playable sources and catalog metadata.
  The selected scope survives navigation alongside the query. A local lookup
  from a catalog clears the online scope before changing the text.
  `OnlineHub.playable` includes Audius in import matching only with separate
  opt-in. The import module filters on free download access, checks permission
  again before fetching the file and uses the API's download endpoint.
  The import queue runs independently of the player cache. It relinks accepted
  matches only while the original remote track ID still matches the item.
  Paused imports and account-only metadata never trigger online saves.
  The services list ends at the last provider. The same personal-use badges
  and per-feature confirmations apply in the compact layout.
* **Offline library.** `StreamCache.watchKeys` reads completed entries without
  touching LRU timestamps and emits on publication, removal, clear and eviction.
  `offlineSongsProvider` joins keys to the original database IDs. Library views
  and search include those IDs and prefer a previous file import of the exact
  recording. Scans, editing, import matching and device exports stay file-only.
  Queue and playlist entries keep their original identity when a copy expires.
* **Playback**: `RemoteTrackSource` (`youtube`, `soundcloud`, `audius`) is always
  registered; it serves the offline copy if there is one, else asks the
  module. Disabled service → clear error → engine emits `failed` (the engine
  now catches resolve errors, keeps `lastError`, and retries an unresolvable
  *next* track when the current one ends) → controller skips, app shows a snackbar.
* **StreamProxy**: googlevideo answers 403 to open-ended range requests
  (what mpv/ExoPlayer send). YouTube URLs are served through a loopback
  proxy that fetches bounded 1 MB ranges, honours player seeks and
  re-resolves an expired URL once. Android allows cleartext only to 127.0.0.1
  (`res/xml/network_security_config.xml`).
* **Remote tracks in the DB**: `RemoteTrackStore` upserts them into `tracks`
  (`source_id` = service, `uri` = canonical URL, `artwork_path` = https URL),
  so favorites, playlists, history and queue restore work. Library views
  (songs/albums/artists/folders/search) filter `source_id = 'local'`.
* **Import 2.0** uses the existing `ImportFlow` and `ImportRunner`. A new
  source commits its playlist and first items together. The import page observes
  up to 60 items at once. Each item retains its original position, including
  repeated songs. Only matched tracks with a score of at least 0.7 or a manual
  confirmation enter the new playlist. The player resolves the URI on demand.
* **Matching** starts with saved decisions, exact paths, direct identifiers and
  an indexed title lookup. The next step uses the library search and
  `MatchScorer`, then eligible catalogs. The scorer compares title, artist,
  duration, recording variants and numbered titles. Only local candidates are
  eligible for official Spotify and YouTube API imports.
* **Scheduling** separates the page reader, a local pass in batches of 64
  and two catalog workers. A play request takes priority over background
  matches and optional retries. Duplicate lookups share an in-flight future.
  `OnlineHttp` has independent limits and cooldowns per service.
* **Persistence** keeps the original `import_jobs` and `import_items`.
  Schema v10 adds `import_progress`, a bounded `import_cache` and indexes.
  After an interrupted page fetch the app rereads a complete snapshot.
  Reconciliation consumes each occurrence once, previews removals and moves
  and preserves manual decisions. The common append path uses INSERT SELECT.
* **File imports** use `AudioFileSource` and the session-scoped
  `FileTransferQueue` for explicitly selected files. A temporary file in a
  unique directory is renamed on success and passed to Smart Library.
  See [Music Import 2.0](MUSIC_IMPORT.md) for measurements and limits.
* **YouTube extractor** pieces are unofficial and break when YouTube changes:
  `ExplodeBackend` (youtube_explode_dart, searches spaced 1.5 s, bot check →
  rate limit), `YtMusicSongs` (music.youtube.com song search, spaced 0.7 s)
  and `WebPlaylistReader` (own reader for the 2026
  `lockupViewModel` playlist layout the library can't parse yet).
* **Spotify** uses the playlist items endpoint with a compatibility fallback
  for older responses. Visibility and permissions determine access.
* **Yandex Music** supports file imports and best-effort public links.
  The legacy reader has an empty in-memory token store. Settings can remove
  a previously saved login. No account login is offered.

## Audio effects (implemented)

```
EqController (Riverpod) ──> AudioEffectsBackend (interface)
                              ├─ MpvAudioEffects      Windows: libmpv `af` = one FFmpeg graph
                              └─ AndroidAudioEffects  Android: AudioFxPlugin.kt per audio session
```
* **Shared model** `audio_fx/domain/eq_settings.dart`: 10 bands (31 Hz–16 kHz,
  Q 1.41), preamp, bass boost, 12 built-in + custom presets (prefs JSON).
  `eq_math.dart` = RBJ biquads, identical to FFmpeg's `equalizer`/`bass`, so the
  drawn curve is the processed sound (verified to 0.01 dB, see Testing).
* **Windows**: `buildMpvAudioFilter()` → `@fx:lavfi=[pitch…,equalizer…,bass…,alimiter]`,
  set on every player through the patched `third_party/just_audio_media_kit`
  (`setGlobalProperty`). Needs the *full* libmpv in `windows/third_party`
  (media-kit's own libmpv has no FFmpeg filters).
  `initializeWindowsAudio` applies the same filters and player defaults in
  the app and engine tests. The demuxer buffers in memory. Prism's
  `StreamCache` manages offline copies independently of this buffer.
* **Android**: `Equalizer` + `BassBoost` + `LoudnessEnhancer` attached to each
  ExoPlayer session; the 10-band curve is sampled at the device's native band
  centres (`mapEqToNativeBands`).
* **Gain path** (preamp, loudness normalisation, edit clip gain, edit fades):
  the engine's player volume; positive gain above 1.0 → mpv volume (Windows,
  linear→cubic mapped in the plugin patch) or LoudnessEnhancer (Android).
* **Speed** = just_audio `setSpeed` (pitch preserved). **Pitch** = effects
  backend (Windows: asetrate+atempo in the graph; Android: `setPitch`).
* **A-B loop**: engine, output time, 50 ms ticker.
* **Loudness normalisation**: ReplayGain tags (MP3 TXXX, Vorbis) or FFmpeg
  `ebur128` measurement (−18 LUFS, peak-limited), `PlaybackPlanService`.

## Playback plans + live edit presets

Every track is played through a `PlaybackPlan` (`player/domain/playback_plan.dart`):
clips (`ClippingAudioSource`, per-clip speed/pitch/gain), fades and a track
gain. Plain tracks are one identity clip. `PlaybackPlanService.planFor()` =
live edit preset (if enabled for the track) + normalisation gain. The engine
keeps the gapless window in *clips* and applies clip params on index changes.

## Audio editor (implemented, non-destructive)

`features/editor`. The audio file is only read; an edit is a list of `EditOp`s saved per track (`track_edits`), with
redo steps, cursor and zoom, after every change, so a session continues where it stopped.

* **`domain/timeline.dart`** replays the ops into a `Timeline` of `Segment`s: source range, speed (optionally a ramp),
  pitch, gain, reverse, silence, a merged file, per-segment fades + curve, crossfade into the next, 3-band EQ, gate. All time
  mapping lives here (`locate`, `sourceToOutput`). Ops use output time, so they mean what the user saw when they were made.
* **`domain/export_command.dart`** turns the same `Timeline` into an FFmpeg filter graph. A ramp is made of steady steps
  (`Segment.steps`, FFmpeg has no gliding tempo filter) and the timeline computes length from those same steps, so the
  file length always matches the screen. Tested against real FFmpeg in `test/platform/editor_v2_export_test.dart`.
* **`data/peak_cache.dart`** decodes once into `peak_cache/<hash>.peaks` (200 values/s); `PeakPyramid` builds coarser levels
  (each 4x) so a whole song and a close-up cost the same to draw. Beats and silences come from this data.
* **Preview**: "B" plays the clip plan when `Timeline.isLiveCompatible` (cuts, speed, pitch, gain, fades), otherwise a WAV
  rendered by FFmpeg with the same graph as the export. "A" plays the file. **Live presets** work the same way: the player
  gets clips, or `PlaybackPlan.renderedFile` (`edit_renders/`) for edits clips can't do. Until that file exists the song
  plays unedited.
* **Quick tools** (`domain/editor_tools.dart`) only look at the waveform and produce normal ops, so they undo like any edit.

**Why FFmpeg**: it is the only option that does all of this on both platforms with the same arguments. Windows runs the
bundled `ffmpeg.exe` (full build, has rubberband; a separate process, so a crash or Cancel can't hurt the app). Android runs
FFmpegKit in-process (`ffmpeg_kit_flutter_new_audio`: lame + AAC + FLAC, no rubberband, so pitch falls back to
`asetrate` + `atempo`). Android has no usable native API for filter graphs or MP3 encoding; writing DSP in Dart would be
slower and worse.

Ringtones: `RingtonePlugin.kt` (MediaStore + `RingtoneManager`, the user allows "modify system settings" once).

## Play history, smart playlists, stats

* `plays` table (schema v3): one row per *listen*. `ListenAccumulator` counts
  real listening time (pauses and seeks don't count, gaps ≥ 5 s ignored); a
  listen = 30 s or half the song. `playRecorderProvider` is watched in `app.dart`.
* `SmartPlaylist` = rules (`SmartRule` union: mostPlayed, recentlyAdded, genre,
  year, notPlayedFor) + sort + limit, stored as JSON in `smart_playlists`.
  `buildSmartQuery()` (pure, tested) turns it into one SQL query with a
  `LEFT JOIN` on play counts; the page watches it via `customSelect(readsFrom:)`.
  Three built-ins have negative ids and are not stored.
* Stats 2.0 uses local calendar windows with exclusive end times. Current periods compare
  with the same portion of the previous calendar period. SQLite groups plays by local
  day and weekday/hour, and computes rankings, first listens and library totals.
  The query layer in `dashboard_queries.dart` uses the existing time and track indexes.
* Wrapped 2.0 indexes occupied weeks, months and years in local time. Each preview
  keeps its calendar start so the selection survives a rollover. Opening an edition
  takes a snapshot via the same dashboard query and adds album ranks and the track
  heard on the most distinct dates. A story keeps this snapshot until it closes.
  No separate play log, persisted report cache or background scheduler is used.
* The full-screen route owns the presentation clock. Inactivity, hidden routes and
  export pause it. Posters use a 480-unit canvas with local artwork and one optional
  palette per presentation. PNG capture renders one boundary at a time at 2.25x.
  Android shares temporary PNGs through a scoped FileProvider. Saving a series
  uses MediaStore on Android 10+ or a folder picker on desktop.
* Overview uses a single invalidated summary. History and
  rankings fetch 40 records plus one lookahead. Library reads indexed metadata only.
  Auto-disposed providers observe Drift writes while the branch is visible. The shell
  keeps branches mounted, so StatsPage releases consumers when TickerMode is disabled.
* `computeStats`, `computeDeepStats` and `computeLibraryStats` remain pure helpers
  for callers with in-memory records. The dashboard does not load all PlayRecords.
  The charts in `stats_charts.dart` support hover and touch.

## Lyrics

`LyricsFiller` queues new scan IDs from `LibraryAdditions` and accepted playlist tracks from
`ImportRepository.acceptedTrackIds`. The latter uses the same eligibility query as playlist creation.
One paced worker handles manual, automatic and whole-library searches. Cancellation stops further
requests, including fallback searches. Retry ignores cached misses but preserves successful entries.

`LyricsRepository.lyricsFor()` tries, in order: `lyrics_cache` table →
`<song>.lrc` next to the file → embedded lyrics tag → LRCLIB (only when *Online lyrics* is on). LRCLIB asks for the song
as `songAsNamed` (`online/domain/song_identity.dart`) names it: "Artist - Song (Official Video)" by "ArtistVEVO" and
untagged "03. Artist - Song" files are split, no "Unknown artist" is sent. `/api/get` first, then up to three searches
(title + artist, free text, title only); every answer is scored by `lyricsCandidateScore` (the import's `MatchScorer`,
length penalty, timed lyrics win a tie), the best at 0.7 or more wins. "Not found" is cached 7 days as `none2` (old
`none` rows from the simpler lookup are asked again once); server errors (5xx) stop at once and are not cached. `parseLrc()` handles offsets, several time
stamps per line and word tags. `LyricsView`: only the current line repaints
(`ShaderMask` wipe driven by `LivePosition`), auto-follow pauses 4 s after the
user scrolls, tap a line to seek.

**Smoothness** (what made it jump and what fixed it): the engine reports the position about 4 times a second with up to
~50 ms of noise, and every report used to overwrite the clock, so the highlight hopped back and forth. `PlayheadEstimator`
now works small errors off by running slightly fast or slow (never backwards) and only takes big differences (seeks) at once;
`LivePosition` shares it, so seek bars and the visualizer gain too. Scrolling was `ensureVisible` on a lazy list, which did
nothing for lines not built yet and restarted its animation on every line; it is now a critically damped spring on a real
column (exact solution, same motion at any frame rate, no overshoot). `KaraokeLine` paints the sung characters from the
text's real boxes, also across wrapped lines, on its own layer; `parseLrc` reads enhanced word tags and `cleanLines` repairs
bad files (order, duplicates, two lines on one stamp, words outside their line). A long gap doesn't make the wipe crawl. Per-
song offset: `lyrics_cache.offset_ms` (schema v6), tune button on the lyrics.

## Visualizer

No microphone / loopback permission: `SpectrumService` decodes the song once
with FFmpeg (22 kHz mono), runs a 2048-point FFT in an isolate → 48 log bands
× 30 fps, cached as a small `.spc` file per song (key = path + size + mtime).
`Visualizer` samples the live position for Vinyl, Spectrum and Wave. The player
and Settings share `VisualizerPicker` and persist `visualizerStyle`. Saved streams
are analysed only when the offline index and a published file exist. The lookup
does not touch the cache eviction date. File analysis precedes EQ. On Android,
the optional live FFT can supply all three modes.

## Tools

* `TagWriter`: `audio_metadata_reader` writer in an isolate, after copying the
  original to `<support>/tag-backups` (last 30 kept); reads the file back and
  restores the copy if the title didn't stick. mp3/m4a/flac/wav (no OGG).
* `findDuplicates()`: normalized title + artist, length within 2 s.
* `BackupService`: one JSON file (`prism-backup` v1) with settings, EQ, themes,
  playlists, favorites, smart playlists and edits. Songs are stored as
  `TrackRef` (path + title + artist + length) and matched again on restore by
  `TrackMatcher`, so a backup works on another device with the same music.

## Song info fixer

`features/metadata`, route `/metadata?ids=`. From a song's menu, an album or a folder. MusicBrainz + iTunes searched together
(a dead service only costs its own results), ranked with the import `MatchScorer`. MusicBrainz goes through `RateLimiter`
(one request per 1.1 s, their rule) with the `Prism/<version> ( url )` user agent; a 503 backs off once. Covers: Cover Art
Archive release, then release group, then iTunes. In a batch, `preferCommonAlbum` nudges songs to the album most of them
agree on. Saving goes through `TagWriter` (backup, verify) and rescans the folder, so the database says what the files say;
formats it can't write (OGG) change the database only. AcoustID needs `fpcalc.exe` beside the app and
`acoustid.apiKey` in the online config: neither FFmpeg build here has Chromaprint.

## Listen together

```
host app ─┬─ RelayLink ──> relay inside the host app <── RelayLink ── guests on the same network (found by UDP beacon)
          └─ CloudLink ──> public MQTT broker        <── CloudLink ── guests anywhere (or your own relay, Settings)
```
* `TogetherLink` hides how people are reached: `RelayLink` (`relay.dart`, `dart:io` WebSockets, rooms by code, in the
  app on port 47800 or `tool/relay.dart`) or `CloudLink` (`mqtt_lite.dart`: own small MQTT 3.1.1 client over TLS;
  brokers in `cloudBrokers`; host publishes on `…/h`, guests on `…/g`; topic = hash of the code). The host takes the
  first broker that answers and picks a code that names it (`randomRoomOn`), guests read it (`brokerOfRoom`).
* Public brokers are free and open, so messages are scrambled with the code (`scramble`: SHA-256 in counter mode). That
  keeps strangers from reading along, it isn't security: nothing in a session is secret. Last will: broker says "ended".
* A dropped connection comes back by itself on the same server (`_keepHostLink`, `_addGuestLink`); a guest gives up
  after a minute without the host.
* `NearbyBeacon` / `NearbyScanner`: UDP broadcast on 47801 every 2 s, the sheet lists sessions on this network.
* Host: `SharedState` on every jump and every 5 s, carrying only `queueVersion`; the queue (a window of 5 back, 40
  ahead) only when it changes or a guest sends `need`. Guests ping with id + name every 8 s: that is how the host knows
  who is there on any link (silent for 28 s = gone). Guests estimate the clock offset with ping/pong, match songs in
  their own library (`TrackMatcher`) and look up a missing song through enabled providers. For a public Audius or
  SoundCloud reference, `OnlineHub.sharedRecording` checks the original ID via that provider's API before trying
  a YouTube match or `MatchService`. The client never fetches a peer-supplied media URL. A guest corrects drift
  above 700 ms during playback and 100 ms while paused. A guest tries the network first, then the internet.
  No audio is streamed. Code: 5 letters (`K7QXA`); `ROOM-HEXIP` only when the internet is off.

## Frame rate

Flutter on Windows starts frames from a timer on the system tick (15.6 ms): 64 fps at most on any screen, out of step
with it. `windows/runner/frame_pump.cpp` waits for each display refresh (`DwmFlush`) on its own thread and posts `WM_NULL`
to the engine's `FlutterTaskRunnerWindow`, so a due frame starts right then (64 → 120 fps on a 119 Hz screen). Idle when
the window is hidden. No effect on Android. `FrameProbe` (compiled out without `PRISM_FPS_PROBE`) measures delivery.
So nothing may assume a frame rate: per-frame smoothing uses elapsed time.

## Missing info

`AutoTagger` (`features/library/application`) walks `tracksMissingInfo()` one song at a time (Apple allows ~20 searches a
minute) through `CoverLookup`, saves the cover in the artwork folder and calls `applyAutoTag`. `autoTagChangeFor` (pure)
only fills what is missing. Schema v5: `info_checked_ms` (don't search twice), `info_original` (JSON for undo); a rescan
of a changed file clears both. Services not answering says nothing about a song: it stays on the list.
`CoverLookup.find` searches with `songAsNamed` + `cleanTitleText` (real spelling: Apple's Russian store matches
"Трудный", not "трудныи"): artist + title, Deezer's `artist:"" track:""`, title alone; Cyrillic names that Apple's
default store doesn't know are asked in the Russian store. An artist read out of a title needs a score of 0.7.

## Animated backgrounds

`features/background`: `BackgroundConfig` (in `AppSettings`, one `BgParams` per style), `BackgroundEffect` (Matrix,
Constellation, Ripple), `LiveBackground` (runs one), `BackgroundPage`.
* Input: one translucent `Listener` around the app (`app.dart`) writes the pointer to `BackgroundInput` and sends
  clicks as bursts: no rebuilds, no cost when nothing listens.
* Ticker, stepping by real time, capped in Settings if wanted (a timer beats against the screen and judders). Only the
  newest full-window instance runs; it stops on `TickerMode` off, hidden window, mini mode, reduced motion, optionally
  paused music. Bass from the precomputed spectrum, like `BeatPulse`.
* Sits behind the UI: effect drawn into a blurred, dimmed layer (`softness`, `strength`), a radial wash over it, frosted
  panels (`GlassPanel` + `PrismGlass.frosted`, one shared `BackdropGroup`).
* Drawing: one `drawRawAtlas` (Matrix: symbol sheet; Ripple: dot/dash/plus sprites) or `drawRawPoints` batch from
  preallocated lists. Measured at 120 fps (mouse moving, 1384×821, frosted): build 0.2 to 0.7 ms, raster 2.2 to 3 ms, 0 missed.
* Panels get see-through while one runs: `PrismGlass.panelOverride`, set in `buildPrismTheme(panelOpacity:)`.

### More styles (shaders, own files)

`shaders/bg_field.frag` does mesh, aurora, blobs and grain in one draw call (falls back to a plain gradient where shaders
can't load). Starfield, rain and snow are batched points and lines. Gradient and own picture are `isStatic`: no ticker at all
unless parallax is on. Own video: FFmpeg extracts the first 30 s at 12 fps, 720 px wide, into `bg_video/<hash>/`, and
`VideoFramesEffect` decodes only the next JPEG, so no video player plugin and no audio. A saved or exported theme carries
the background (`ThemeConfig.background`) and embeds the picture as base64. Video falls back to the cover.

`BackgroundCollection` groups 24 stable style IDs into four sets and keeps album art, images and video separate.
`bg_scenes.frag` renders seven scenes including Afterglow and Silk. The gallery uses 640×360 WebP stills on phones
and for fixed default palettes on desktop. Desktop thumbnails that use custom settings or theme colors render one
frame at a time after a short debounce. The live preview uses `PrismBackground` and releases the active animation
when the settings branch goes offstage. The window underneath defers effect changes until it becomes visible.

To refresh the bundled frames, run `flutter test integration_test/background_gallery_test.dart -d windows --dart-define=PRISM_POSTERS=true`,
then `tool/background_posters.ps1`. The two lyric frames use the English and Russian demo songs.

## Desktop and widget extras

* **Mini player** (Windows): `MiniModeController` uses `window_manager`
  (380×112, always on top, no title bar, restores old bounds); `app.dart`
  keeps the router offstage and shows `MiniOverlay`.
* **Discord** (Windows): `DiscordIpc` talks to `\\.\pipe\discord-ipc-N` through own `kernel32` FFI bindings in a
  background isolate, checks the pipe every 4 s and reports back (`discordStatusProvider`). The application id is built in
  (`prismDiscordClientId`), Settings can override it. Status = clean title, cover + link from `CoverLookup` (iTunes, then Deezer,
  scored with `MatchScorer`, untagged songs with `fileNameMatches`), real timestamps, buttons, party while listening together. If Discord refuses the extras,
  it resends without them (`plainActivity`). The player card adds linked fields and a badge. Classic keeps the
  undecorated title. Private mode omits the track, timestamps and party and skips artwork lookup. The party ID
  is random and unrelated to the room code. The settings preview reads the outgoing activity payload.
* **Hotkeys** (Windows): `windows/runner/hotkey_bridge.cpp` registers each combination with `RegisterHotKey`
  ("prism/hotkeys"; ids refused by Windows come back and show as taken). `HotkeyController`
  (`features/hotkeys`) saves one key per `HotkeyAction` in prefs, runs the action (volume through
  `playerVolumeProvider`), and is off while a new key is chosen. `InAppPlayerKeys` (around the shell): Space, Ctrl +
  arrows inside the window.
* **Floating lyrics** (Windows): `windows/runner/lyrics_window.cpp`, a layered top-most tool window not owned by the
  main one (stays while Prism is hidden), drawn with GDI+ into a premultiplied DIB (`UpdateLayeredWindow`): see-through
  background, white text with a dark edge, next line dimmer. Drag = move, sides = width, right-click = menu, locked =
  `WS_EX_TRANSPARENT`, never activates. `LyricsWindowController` sends only changed lines (`lyricsWindowLines`, pure)
  and sets one timer for the next line start: nothing ticks.
* **Android widget**: `PrismWidgetProvider.kt` (home_widget) shows title,
  artist, cover; its buttons send media-button intents to audio_service.
  `androidWidgetSyncProvider` pushes the current song.

## Releases

`tool/build_release.ps1` → `dist/`: Inno Setup installer (per user, no admin)
and APKs (universal + arm64 + armv7). The release keystore and passwords live
in `%USERPROFILE%\.prism-signing\` (or `PRISM_KEY_PROPERTIES`), never in the
project; without them release builds use the debug key.

## Testing

`flutter test --exclude-tags audio` – pure Dart/drift tests, no device needed:
* `playback_queue_test.dart` – shuffle/repeat/move/remove rules.
* `player_controller_test.dart` – controller ↔ engine contract with a fake engine
  (gapless feed, repeat-one, skip broken files, restore session).
* `library_test.dart` – in-memory SQLite: search, upsert/favorites, aggregates,
  incremental scanner with a fake tag reader, playlists CRUD/ordering/cascade.
* `theme_config_test.dart` – export/import round trip, clamping, bad files.
* `eq_test.dart` – biquad math, presets, mpv filter builder, Android mapping.
* `edit_decision_list_test.dart` – every edit op, output-time semantics,
  clamping, fades, A/B mapping, plan conversion, undo/redo, JSON.
* `export_command_test.dart` – FFmpeg graph/args per format.
* `stats_test.dart` – listen rule, smart playlist SQL on real SQLite, stats.
* `lyrics_test.dart` – LRC parsing, source order, LRCLIB via `MockClient`.
* `visualizer_test.dart` – FFT, band mapping, `.spc` round trip.
* `tools_test.dart` – track matching, duplicates, backup round trip, real MP3 tag write.
* `together_test.dart` – protocol, drift math, real relay over WebSockets.
* `discord_test.dart` – frames + a fake Discord named pipe (PowerShell).
* `online_matching_test.dart` – title cleaning, scoring (YouTube titles, VEVO /
  Topic channels, karaoke/nightcore/live, covers, typos, Cyrillic), import
  duplicates, link parser, CSV/JSON/M3U parsers.
* `online_services_test.dart` – match pipeline with fake services, HTTP
  retries / 429 / offline, OAuth refresh, Spotify/Deezer/YouTube/Apple parsing
  (mocked), YouTube web playlist reader, stream proxy vs a fake googlevideo,
  remote tracks + import jobs on SQLite.
* `extras_widgets_test.dart` – Wrapped cards, karaoke line, visualizer styles, together sheet.

`flutter test --tags audio` – **real audio** on Windows (needs the binaries in
`windows/third_party`). Signals are generated, rendered, then measured with
Goertzel (`test/support/wav.dart`):
* `platform/windows_engine_test.dart` – the real `JustAudioDeckEngine` +
  `MpvAudioEffects` on the full libmpv, output captured with `ao=pcm`: EQ
  matches the model, pitch, speed, live-preset clips + gain.
* `platform/ffmpeg_export_test.dart` – real exports: length, pitch (both
  engines), segment gain, fades, mp3/m4a, ebur128 parsing.
* `platform/mpv_probe_test.dart` – which FFmpeg filters a libmpv build has.

`flutter test --tags network` – **live services** (internet needed):
* `platform/youtube_stream_test.dart` – YouTube search → proxy → real engine →
  audible WAV; removed video → `failed` with a reason.
* `platform/live_matching_test.dart` – public Deezer playlist matched on YouTube.

## Performance

Benchmark: `integration_test/perf_test.dart` (real app + library, profile
mode) records frame build/raster times for idle, fling + wheel scrolling, tab
switching and a theme re-tint:

```
flutter drive --profile -d windows --driver=test_driver/perf_driver.dart --target=integration_test/perf_test.dart
```

Rules that came out of profiling (2026-11-01, raster avg went 7.3 → 2.5 ms idle,
9.2 → 3.0 ms scrolling, 0 missed frames):
* **No `BackdropFilter` by default.** `GlassPanel(backdrop: true)` only where
  real content scrolls under the glass (phone mini-player, nav bar). Blur over
  the soft background gradient is invisible but costs ~5 ms/frame.
* **Background** (`AnimatedGradientBackground`): ~20 fps timer instead of a
  per-frame ticker, paused when hidden, drawn at 1/8 size and upscaled, in its
  own `RepaintBoundary` next to (not around) the content.
* **No idle work**: the engine's 50 ms timer stops when paused and identical
  states are not re-emitted; the seek bar ticker runs only while playing.
* **Theme animation** rebuilds the whole tree each frame (~4 ms) → kept short.
* **Smooth wheel scrolling**: `SmoothScrollController` animates wheel notches;
  use `SmoothCustomScrollView` / `SmoothListView` / `SmoothScroll` for new
  vertical lists.
* Scanner writes 200 rows per batch (every batch re-runs the library queries).

## Code generation

```
dart run build_runner build
```
(freezed, json_serializable, drift). Generated files (`*.g.dart`,
`*.freezed.dart`) live next to their sources – regenerate after changing a
model or table.
