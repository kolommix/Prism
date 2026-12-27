# Changelog

Every Prism version, newest first. The section of a version is also its GitHub release notes
(`.github/workflows/release.yml` reads it), so add one before tagging.

## 2.3.0 (2026-12-27)

- **Phone and PC.** Open Playlists → Import → Phone and PC. Show the QR code on Windows and scan it inside Prism on Android. Check the fingerprint and confirm. Manual pairing stays available without camera permission.
- **PC remote.** Enable phone control on the paired computer. The phone shows the current song, position and queue. Control playback, volume, mute, shuffle, repeat and favorites from Import or the full player.
- **Trash.** Restore songs, playlists and smart playlists from Library. Prism keeps the original files in place and recovers saved history, favorites, edits and playlist entries for new removals. Older exclusions can be rescanned.
- **Menus and fixes.** Import hides empty review, completed transfers and unavailable account actions. Removed repeated personal-use badges, offline checkmarks and redundant saved labels. Mini players hide skip buttons for a single song. Playlist management is grouped under More. Fixed stale clipboard offers, duplicate submission while importing and interrupted pairing on dialog dismissal.

## 2.2.0 (2026-12-25)

- **Phone and PC sync.** Link two devices in Settings → Backup → Device sync. While both apps are open on your trusted network, Prism exchanges local music, covers, playlists, favorites, listening history, lyrics, edits, import decisions, portable preferences and the playback queue. You can pause, update the address or unlink. The old one-time transfer remains available.
- **Library and playback.** Empty playlists survive a one-time transfer. A stale selection can no longer change another playlist. Large queues load in batches. Restoring a queue with missing songs keeps the right track and position, and a failed paused load no longer starts the next song.
- **Import.** Removed Yandex Disk integration. Existing files stay in your library. Yandex Music links and the system file picker are still available.

## 2.1.0 (2026-12-23)

- **Playlist and screenshot import.** Turn on **Download songs** on the import screen to save confirmed matches. Audius offers free downloads enabled by the artist. The optional personal YouTube extractor requires separate consent. Availability varies by track and service. Open an earlier import to save existing matches or retry a failed transfer. Private account lists stay local.
- **Interactive backgrounds.** Split a light beam, tilt an accretion disk, fly into a fractal, pull a bead from liquid chrome, wipe mist from glass, move the setting sun or pluck the folds of silk. Refreshed scene detail and gallery previews.
- **Rapid clicks.** Right-clicking the logo repeatedly keeps it spinning smoothly. Background changes blend together and earlier ripples fade out.
- **Smoother movement.** Liquid Chrome reflections and the trail on Rainy Window now follow the cursor every frame. Frame limits work more evenly on high-refresh displays.
- **Song details.** Closer checks of the artist, recording version, album and duration reduce incorrect tags and covers. Ambiguous results wait for a choice.
- **Discord.** Classic is the default again, with cleaner titles, album art and playback timing. The 2.0 Player layout is still available in settings. Private mode stays private.
- **Mobile.** More consistent spacing and text sizes. Long song titles have two lines in the player. Library rows and navigation adapt to larger system text.

## 2.0.1 (2026-12-20)

- Fixed an Android Back error when two navigation handlers overlapped. The active page now keeps its layout context when switching between phone and tablet views.
- Short landscape screens keep the phone controls so the sidebar and desktop player no longer overflow.
- Reports now distinguish errors caught by Flutter from uncaught exceptions. Silent Flutter errors stay in the local log without a popup.

## 2.0.0 (2026-12-20)

Prism 2.0 brings offline songs, favorites and listening history together in the library. Your existing playlists and settings carry over. [Русское руководство](https://github.com/kolommix/Prism/blob/v2.0.0/docs/PRISM_2_RU.md)

Choose **Prism-Setup-2.0.0.exe** for Windows or **Prism-2.0.0.apk** for Android. Smaller Android packages are available for ARM64 and ARMv7. All three APKs now use the same build number so you can switch between compatible packages on update.

- **Music import.** Choose a playlist, screenshot, audio files or Yandex Disk on one screen. Find local copies of previous imports without losing manual choices. Stalled pages, searches and transfers time out. Retry failed copies or cancel individual items in the offline queue.
- **Accounts and files.** Paste a shared Yandex Disk file or folder link, or connect a personal Disk with a configured OAuth app and a browser code. Yandex Music supports public links and more JSON formats. Music subscriptions do not export audio. Mixed Russian and English screenshots get spelling fixes and alternative searches.
- **Device sync.** In Settings → Backup, pair two devices over your home network or move a snapshot by file. Preview and merge local playlists and favorites without deleting local entries. Optionally transfer missing audio. Start a session in each direction to exchange changes.
- **Local saves.** File lookup now works with uppercase Cyrillic names. Cancelling an unresponsive document provider releases the queue. PCM recordings with long silent passages pass the audio check.
- **Library.** Find music in Music, Downloads and OneDrive Music and optionally monitor changes.
- **Songs.** Switch between All, Favorites and On repeat. Drag the scroll handle to jump through long lists. The hint follows the current sort order. Filter any of the three views by offline availability.
- **Shuffle.** A random song starts each shuffle. Tapping a song still plays it first. While repeating the queue, the next pass starts with a different song when possible.
- **Visualizer.** Choose Vinyl, Spectrum or Wave in the player or Settings. Prism remembers the style and can also analyse saved offline copies.
- **Lyrics.** Find missing lyrics for newly added files or a finished playlist import. Track progress, cancel or retry missing songs. Automatic lookup for new songs is optional.
- **Offline library.** Previously saved copies now appear in Songs, albums, artists and local search. Filter by offline copies and see which tracks in a photo import are local files, cached or only available online. Clearing the cache preserves playlist entries.
- **Search.** Choose where to search. Play public Audius tracks, browse Apple Music and Deezer, and search Spotify with a configured account. Open results on Yandex Music and other sites with one menu. A library lookup from a catalog stays on this device.
- **SoundCloud.** Recognize current track identifiers and use AAC streams when available. Listen Together can find the original public recording on SoundCloud or Audius by ID.
- **Settings and playlists.** Find settings by name. Open advanced controls and service details as needed. Your playlists come first, with search and sorting by name, size or last edit.
- **Online services.** Removed the repeated terms summary from the services list and connected accounts. Enabling the YouTube extractor still asks for confirmation.
- **Listen Together.** Create a room over Wi-Fi or the internet, paste an invitation and see who has the song. Use the room player, follow playback speed and save available tracks to a playlist. Both people opt into sharing the host’s equalizer. Improved clock compensation and handling of late messages.
- **Wrapped.** Filter issues by period, see the leading song, jump to a chapter or play up to 25 favorites. Explore the opening and closing songs, dates of your longest streak and listening time across the week.
- **Equalizer.** Every handle follows the combined frequency response, including bass, preamp, bypass and animated changes. Dragging starts from the saved gain.
- **Playback.** A temporary zero duration during startup no longer triggers an early crossfade. Windows uses an in-memory playback buffer so it does not need to create a second disk cache. Offline copies stay in Prism's cache.
- **Backgrounds.** Browse 24 built-in backgrounds in Scenery, Abstract, Space and Digital, including Afterglow and Silk. The gallery has sharper previews, with a separate row for album art, photos and videos. Check your changes in the live preview or expand it to full screen. Reworked the lighting, motion and detail in the landscapes, star fields, reflections and character effects.
- **Appearance.** A shaded EQ graph, three Windows mini player layouts, single-line floating lyrics, wheel controls and a refreshed tray progress indicator.
- **Windows.** Restore the tray icon after Explorer restarts. Discord progress and floating lyrics account for playback speed. Preview a player, classic or private Discord activity, see the position on pause or hide paused sessions.

## 1.8.0 (2026-12-15)

- **Music Import 2.0.** Open a new playlist after the first page arrives. Tap a waiting song to prioritize it, pause an import and resume later.
- **Matching and sync.** Reuse verified matches, review uncertain recordings and preview removals or changes in order. Incomplete responses leave existing playlists intact.
- **Connected accounts.** Browse supported collections, search and select multiple playlists. Google sign-in is available on Windows with a configured desktop client.
- **Your audio files.** Copy selected local or cloud files into Smart Library with progress, cancellation and retry. Automatic YouTube downloads and startup removal of older downloads are disabled.

## 1.7.5 (2026-12-14)

- **Wrapped 2.0.** Revisit weekly, monthly, yearly and all-time listening stories. Choose a palette and export individual cards or a whole story as vertical or square PNGs.
- **Stats 2.0.** Explore calendar periods, listening activity, streaks and discoveries. Sort rankings by plays or listening time and search paged history.
- **Library statistics.** See local storage, played songs and format breakdowns without a file scan.
- **Audio editor.** Return to the previous screen, compare edits, adjust selections and export with a backup before replacing the original.

## 1.7.2 (2026-12-14)

- **Smart Library.** Opt in to automatic music-folder updates in Settings → Library.
- **Refresh any folder.** Scan a single folder from Settings or its library page.
- **Keep song data across moves.** When Prism identifies a rename or move, favorites, playlists, history and edits stay with the same track.
- **Unavailable files retain their library records.** Reconnect a drive or restore a file to make its songs available again.

## 1.7.1 (2026-12-13)

- **Smoother track changes.** Settings → Playback has a Smooth transitions switch. Automatic transitions use the selected
  crossfade duration, and manual track changes during playback fade over about 300 ms.
- **Remembered song volumes work during crossfade.** Each song fades at its own level, and mute stays on when the track changes.
- **More reliable playback on Windows.** The player handles fast track changes, short tracks and slow source loads more reliably.

## 1.7.0 (2026-11-30)

Everything since 1.6.6. Fixes first (found in the error log and a full code audit), then what was in the works.

### Fixes
- **Save a song from search into your library**: the menu now has "Save to library". It downloads the song, writes its
  names into the file and it shows up in Songs. "Save for offline" stays what it was: a copy for listening without the
  internet, not a library song.
- **The mini player no longer breaks** with "No Overlay widget found" (its tooltips).
- **Stats keep the last song of every session.** A repeat-one replay counts as a play, and dragging the bar back to the
  start no longer adds a phantom one. "vs before" compares the same stretch of time (month-to-date against the same days
  of last month, not against a whole month).
- **A rescan no longer removes songs** when a folder can't be read for a moment (an unplugged drive, a cloud folder, a
  permission problem) - and with them their plays, likes and playlist places.
- **Imports keep songs you added by hand** to a playlist made by an older version when that playlist is re-synced.
- **YouTube's "slow down" is handled better.** The import remembers the wait across restarts instead of asking again at
  every start, waits 2 to 60 minutes by itself, and the message is a note now, not an error.
- **Age-restricted videos are named as such** instead of looking like a rate limit; for saving, another upload of the
  same song is tried, and that often works.
- **The sleep timer is respected.** Pausing while a slow song opens (also "stop after this song") no longer lets playback
  start again behind your back.
- **A song that can't be played** stops the previous one instead of leaving it audible under the new song's name, and a
  dead connection can't hold every later play or seek any more.
- **Smart playlists** with two "Most played" rules no longer break.
- **Safety:** the yt-dlp updater only downloads from yt-dlp's own GitHub releases, and a Windows update without a
  checksum opens the release page instead of running the file. Text shared to Prism on Android is read with a size limit.

### Also in this update (finished after 1.6.6)
- **Error log** (Settings, About): copy all, save a .txt, open the folder, clear, so a broken song or import can be
  sent for a look.
- **Imports save whole songs again** (YouTube's visionOS client serves the whole file, Android too), and edited song info
  no longer comes back after a restart.
- **Lyrics follow the voice** (each song's own pace, the line switches 120 ms early, a timing setting for Bluetooth).
- **New backgrounds**: Galaxy redone in 3D, Holiday and Halloween.
- **The full player fits the window at any size**, one new visualizer (spinning cover + spectrum), an easier volume
  control with three looks and an optional volume for each song.

## 1.6.6 (2026-11-17)

- **Discord shows the song you see in Prism.** It always uses the song's own title, artist and album (also right after you
  fix them), never a name found online. Songs without an artist get no guessed cover.
- After saving song info, the player, tray menu and Windows media overlay show the new info right away.

## 1.6.5 (2026-11-17)

- **Lyrics for the whole library** (Settings, Lyrics, off by default): Prism saves lyrics for every song in the
  background, one at a time, so Search can find any of your songs by a line. Shows its progress there.

## 1.6.4 (2026-11-17)

- **Find a song by a line of its words.** Type a line you remember in Search: songs whose saved lyrics have it show up
  with that line, and with YouTube switched on, YouTube Music suggests songs that have it too.

## 1.6.3 (2026-11-17)

- **The tray menu shows more**: a bigger cover, the album, a progress bar with played and total time, and the next song.
- **Space in a search box types a space** instead of pausing the music (the same for Ctrl + arrows in any text field).

## 1.6.2 (2026-11-17)

- **Fix song info finds more songs**: Deezer is a new source, and Russian songs are also looked up in the Russian
  iTunes store.
- **No more "MusicBrainz: HTTP 503"** when the service is busy: Prism waits and asks again, and other sources still
  show their results.
- **Saving song info no longer fails** when another program holds the file for a moment. If it stays busy, Prism says
  so and the file is left untouched.

## 1.6.1 (2026-11-17)

- **Clicking the artist name next to the playing song opens their page again.** It did nothing while a song was
  playing.
- **Shuffle feels more random**: a new order every time the list starts over and every time Prism starts (it used to
  play the same shuffled order again).

## 1.6.0 (2026-11-17)

### Imports find the right songs
- **A new place to look: YouTube Music's song list.** Prism checks the official song uploads first (real song name,
  artists, album and exact length) and only then ordinary YouTube videos. Songs that used to be missed or wrong are now
  found: in a test with 16 songs earlier imports got wrong, 14 are now found for sure.
- **Fewer wrong picks**: a short piece of a song, or another song by the same artist that just shares a few words, is no
  longer taken. Titles with "(из фильма …)" or soundtrack notes are still found.
- **Photo imports read English names right**: "CUPSIZE" no longer turns into "СИРЫЕ", and "Meller" no longer into
  "MeIler". Once a song is found, it is saved under its real name.

### Player
- **No more freeze when you play a song the moment it is saved.** Prism could get stuck until you restarted it when a
  song couldn't be opened for a moment (for example while an antivirus checked the new file). Now it tries again a
  moment later, and a song that really can't be played is skipped.

### Discord
- **"Get Prism" button** on your Discord status, so friends can download Prism. Turn it off in Settings → Discord.

## 1.5.0 (2026-11-13)

### Import from a photo
- **Send Prism a screenshot or a photo of a playlist** and it finds and saves the songs in it. Import → **Photo**, drag
  the picture onto the window, or on Android share it to Prism (several screenshots of one long list work too).
- The picture is read on your device (Windows' own text recognition; on Android a reader built into Prism), in English
  and Russian. It is never sent anywhere; only the song names found are looked up, like any import.

### Better at finding things
- **Lyrics are found for more songs and fit better**: video titles like "Artist - Song (Official Video)", channel names
  and files without tags are understood, Prism tries several searches and takes the one that really is your song.
  Songs that had no lyrics before are looked up again once.
- **Covers are found for more songs**, Russian ones especially.
- **Imports no longer save something that isn't a song**: films, interviews, reviews, reactions or hour-long videos
  that share a song's name are skipped (one friend got a documentary instead of Дора's "Трудный возраст").

### Windows
- **Hotkeys** that work everywhere, also in games and while Prism is hidden: Ctrl+Alt+P play/pause, Ctrl+Alt+→/← next and
  previous, Ctrl+Alt+↑/↓ volume, Ctrl+Alt+End mute, Ctrl+Alt+Shift+→/← 10 seconds, Ctrl+Alt+L floating lyrics,
  Ctrl+Alt+O show Prism. Change them in Settings → Windows → Hotkeys. Inside Prism also Space and Ctrl+arrows.
- **Floating lyrics**: a small see-through window with the line being sung, always on top. Drag it anywhere, make it
  wider, choose how see-through it is, or lock it so clicks go through. Button on the lyrics, Ctrl+Alt+L, or Settings →
  Windows → Floating lyrics.

### Also
- Lyrics background: Russian letters are no longer cut (Й, Ё, р, у, щ, ц).
- Imports where YouTube is blocked say so within seconds and carry on by themselves as soon as a VPN is switched on.

## 1.4.0 (2026-11-11)
- The Prism icon is the dot sphere again.
- Samsung phones: Backgrounds no longer draws every style at once; if a background ever closes Prism, the next start goes back to Cover and says which one.
- Equalizer: the points on the curve move together with it, dragging has no lag, sliders react to a tap at once; the playing sign calms down when paused.
- Discord shows the new song faster.
- Four new backgrounds that move with the whole song, not just the bass: ASCII smoke, ASCII donut, Sound landscape and Galaxy. Film grain is gone.
- New background, Lyrics: the words of the song as they are sung, letter by letter, dancing with the music; sung lines float away.

## 1.3.0 (2026-11-11)

### Updating is one click now
- **Windows: "Update now"** downloads the new version from Prism's GitHub, checks it, installs it over the old one and
  opens Prism again. Nothing to uninstall. (This once, install 1.3.0 by hand: older versions only open the page.)
- Running a newer installer over Prism is always an update: it skips the questions and keeps everything.
- Android: "Download update" gets the right APK for your phone.

### Imports
- **No more empty songs.** Some saved songs showed their full length but played a few seconds or nothing (YouTube
  stopped sending them part way). Every saved song is now checked, broken ones are thrown away and saved again from
  another upload. Broken songs from older versions are found and fixed by themselves after the update.
- **No more "you seem to be offline" while the internet works.** Prism now goes through the Windows proxy like your
  browser (VPN apps), retries a slow answer before pausing, and says when YouTube itself can't be reached on your
  network. Paused downloads carry on by themselves.

### Listen together, reworked
- Friends can play, pause, skip, seek and add songs for everyone (the host can turn that off).
- Everyone plays the very same YouTube upload for a song someone doesn't have.
- "Copy invite" message, and Prism offers to join when it finds a copied invite.
- You see who is listening, who is finding the song and who doesn't have it.

### Equalizer, reworked
- Its own place in the sidebar.
- One big curve with the song's spectrum behind it: drag points, scroll, double-click for 0 dB.
- Simple view (Bass, Mids, Treble) or Detailed view (10 bands, exact values), hold to compare, presets with pictures,
  one click to stop distortion.

### More
- **Drag songs or folders onto Prism** and they are in your library right away.
- **Prism colors** are the default look (black & white is still in the theme list).
- **New icon**: Prism's own blue prism.
- **Smoother on a busy PC**: Prism asks Windows for a little more processor time (Settings, Windows) and lightens its
  animations while the PC is overloaded.
- Plain-text copies of every info file for reading in Notepad.

## 1.2.5 (2026-11-10)

### Smoother
- **No more freezes when the next song starts.** Prism started its helper tools (FFmpeg, yt-dlp) in a way that made
  the whole app wait about half a second each time; they now start in the background.
- The "Up next" list follows the song that is playing.

### Imports
- **Work with an antivirus on.** Prism now ships the unpacked yt-dlp (the one-file version unpacks itself into Temp
  on every run, which antivirus programs often block) and checks secure connections with Windows' own certificates.
  If an antivirus still blocks it, Prism says so and names the folder to allow.

### Player
- **Volume is remembered** between starts. The sleep timer no longer puts it back to 100 %.

### Windows
- New installer: dark, in English and Russian, explains what is installed and where your data lives, and asks before
  deleting your library when you uninstall.
- Prism has its own icon everywhere (it still had Flutter's), sharp in the tray at any display scaling.
- The title bar no longer flashes white.

### New here
- A short tour on the first start: adding music, the player, playlists and imports. Settings, Welcome tour shows it again.

### Android
- Samsung phones with Exynos chips: Prism uses another graphics mode there, which should stop the crash in Backgrounds.

### Security and privacy
- Listen together no longer sends your songs' file paths (they contain your Windows user name) to the room.
- The local stream server only answers Prism itself; listen together ignores malformed messages.

## 1.2.4 (2026-11-09)

- **Sharper covers**: each cover is drawn at the size it is shown (the big player cover was stuck at 600 px),
  and online covers come in the largest size the service has (YouTube, Deezer, SoundCloud, Apple Music).
- **Duplicates, the easy way**: the Library shows how many duplicate songs you have; one tap opens them. Prism
  marks the best copy of each (lossless, then quality, then cover and tags), you can pick another, and one
  button cleans up: playlists, likes and listens move to the copy you keep, and the extra files can go to the
  Recycle Bin. It also finds copies named like "Artist - Song (Official Video)" without tags.
- **Artists are links**: tap a name under the song ("Rat Boy, IBDY" is two links) to see every song in your
  library with that artist, also songs they share with others.

## 1.2.3 (2026-11-09)

### Imports
- Imported songs really download again on Windows. YouTube now gives apps like Prism only the first part of most
  music videos, so Prism saves through yt-dlp (shipped with Prism, and it updates itself from its official page,
  checked against the official checksum). Songs that got stuck before are saved by themselves.
- Faster matching (two songs at a time), and no "Check" step: every found song is saved; a wrong one can still be fixed.
- When one upload is blocked, another upload of the same song is tried. Blocked songs no longer stop the rest.
- Cut-off downloads are cleaned up instead of staying as empty files.
- Android: saving still uses the old way, which YouTube mostly blocks.

### Windows
- Only one Prism at a time: starting it again brings the open window forward, also from the tray.
- The title bar is part of the app now (one surface, own minimize / maximize / close).
- New tray popup: cover, song, artist, previous / play / next, Show Prism, Quit.
- Quitting takes about a tenth of a second instead of several seconds.

### Player
- Visualizer reworked: three styles (Bars, Wave, Ring), and every bar now moves with the music.
- New volume control: rising bars, click / drag / wheel / arrow keys, shows the percent on hover.

### Android
- The media notification works again in release builds (its icon was stripped from the app, so Android
  refused it: no lock-screen controls, and some phones close such apps).
- Prism's own app icon and start screen instead of Flutter's logo.
- The background screen talks about touch and taps on phones, not the mouse.

### Fixes
- "Try it" on the background screen: Close no longer sits under the window buttons.
- Style chips with an icon no longer draw a checkmark on top of it (visualizer, own EQ presets).
- Quitting while songs are saving stops yt-dlp too, and cut-off yt-dlp files are never taken for a saved song.

## 1.2.1 (2026-11-07)
- Imports can save the songs they find as real files in your library (asked once, off by default).
- Discord shows a still bar when paused.
- Seek bar options: color, height, bars, thickness, brightness, reaction, playhead, times.
- Listen together: now-playing row, find missing songs on YouTube in one tap.

## 1.2.0 (2026-11-07)
- Privacy: removed a Windows plugin that started the system location watcher at every launch (nothing was ever
  read or sent). Settings → Privacy, `docs/PRIVACY.md`, and a check in every build.
- One Import screen: paste a link or drop a file, songs arrive while matching runs, re-import syncs.
- Real full screen on Windows.
- Remove a song from Prism without deleting the file (with undo).

## 1.1.2 (2026-11-07)
- Release build fix (Android SDK on the build server).

## 1.1.1 (2026-11-07)
- Release build fix (checks run on Windows).

## 1.1.0 (2026-11-07)
- First public release: English and Russian, rebuilt editor, lyrics timing, visualizer, song info fixer, Yandex
  import, playlist sharing, drag-and-drop order, statistics with story mode, backgrounds, update check.
