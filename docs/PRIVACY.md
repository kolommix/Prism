# Privacy

**Prism does not read your location.** It has no analytics, no telemetry, no ads and no crash reporting. It sends no
device id or advertising id, and it has no account or server of its own.

The same text is in the app: Settings → Privacy. `tool/privacy_check.dart` fails the build if this list stops being true.

## The location report (fixed in 1.2.0)
Versions before 1.2.0 could show up in Windows as using location. The cause was a library, `permission_handler_windows`:
as soon as the app started, it created a Windows `Geolocator` and subscribed to its position updates. Prism never read
the result and never sent it anywhere, but Windows counted it as location use. Prism only needs that library's Android
half, so the Windows part is gone.

## Android permissions
| Permission | Why | When |
|---|---|---|
| `READ_MEDIA_AUDIO` (Android 13+), `READ_EXTERNAL_STORAGE` (Android 12 and older) | Reads your music files | Asked when you add a folder |
| `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`, `WAKE_LOCK` | Keeps music playing with the screen off | Granted at install |
| `POST_NOTIFICATIONS` | The player notification | Asked by Android |
| `INTERNET`, `ACCESS_NETWORK_STATE` | The requests listed below; the audio player and background work check whether you are online | Granted at install |
| `RECORD_AUDIO`, `MODIFY_AUDIO_SETTINGS` | Live visualizer and audio effects. Android files its Visualizer API under the microphone. Prism records nothing | Asked, with an explanation, when you turn on the live visualizer |
| `WRITE_SETTINGS` | Sets a ringtone made in the editor | You allow it on a system screen when you use it |
| `CAMERA` | Scans the PC pairing code on the phone. The scanner processes frames locally without saving or uploading them | Only when you choose Scan QR code. Manual entry works without this permission |

Pictures for "import from a photo" come through the share sheet or the system picker, which hand over only the
pictures you chose. Photo import requires no camera permission.

Trash holds local recovery records for songs and playlists, including listening history, edits and playlist order. Removing a recovery record from Trash is local to this device. Prism keeps the original music file and its scan exclusion.

Removed on purpose, also if a library asks for them: all location permissions, Bluetooth, Wi-Fi state, phone state,
contacts, accounts, advertising id, start at boot.

## Windows
The installer asks for no capabilities and needs no admin rights. The app does not use the Windows location API.
Prism runs at "above normal" priority so music doesn't stutter on a busy PC (Settings → Windows → Smooth when the PC is
busy). That changes nothing about what Prism can read or send.
Hotkeys (Settings → Windows → Hotkeys) are registered with Windows one combination at a time: Prism hears only those
combinations, never other keys you type.

## What leaves the device
Every server below sees your IP address, as with any internet request. Prism never looks up where that address is and
never sends it anywhere itself.

### Automatic, can be turned off
| Where | What is sent | Why | Turn off |
|---|---|---|---|
| `api.github.com` | App version | Update check | Settings → About |
| `www.msftconnecttest.com`, `connectivitycheck.gstatic.com` | Nothing: the addresses Windows and Android themselves use for their own "am I online" check | Only after an online service failed, to say "the internet works, but this service can't be reached" instead of "offline". Both are asked, one answer is enough | Not switchable (only happens after a failure) |
| The failed service's own address (for YouTube also `redirector.googlevideo.com`) | Nothing: an empty request | Only after that service failed during an import, to see whether it is blocked on your network, so the import says so at once instead of after minutes | Not switchable (only happens after a failure) |
| `itunes.apple.com`, `api.deezer.com` | Song title and artist (Russian names also to Apple's Russian store) | Finds missing covers and artists | Settings → Library → Missing info |
| `lrclib.net` | Title, artist, album, length | Lyrics of the song you play | Don't open lyrics |
| `fonts.gstatic.com` (Google Fonts) | Nothing but the font request | Downloads the app font once | Not switchable |

### Only when you use the feature
| Feature | Where | What is sent |
|---|---|---|
| Import from a photo | Nothing: the song names are read on the device (Windows' own text recognition; on Android, Tesseract inside the app) | The names found are then matched like any import (see the next rows) |
| Import from a link | `open.spotify.com`, `api.spotify.com`, `youtube.com`, `googleapis.com`, `soundcloud.com`, `api.deezer.com`, `music.apple.com`, `api.music.yandex.net` | The link you import |
| Device sync | One explicitly paired device on your private network | Local audio, artwork, public service references, playlists, favorites, listens, lyrics, edits, durable import decisions, themes, backgrounds, portable settings and playback state. Pairing keys and the selected local address are stored in OS secure storage. Pause stops the connection. Unlink on both devices to remove the pairing. |
| PC remote | The same encrypted paired connection, only after enabling phone control on Windows | The phone can request the current song, a page of the queue, playback status, volume and favorite status and send player commands. Camera pairing uses the PC address, certificate digest and a short-lived code. Keep the QR private. |
| One-time transfer | Your chosen file, directory or one authorized device on the local network | Track metadata, playlists, favorites and hashed path references. Optional audio includes file names, sizes, hashes and requested audio. Keep snapshots private. A cloud folder may upload them through its own client. |
| Wi-Fi pairing | Private IPv4 address you choose, TCP 47810 | A temporary TLS certificate, fingerprint comparison and one-time code. The receiver pins that certificate. Session credentials stay in memory. Closing the dialog ends sharing. No public relay. |
| Listen Together EQ (optional) | Other participants via the session transport | Numeric equalizer settings and enabled status. Personal preset names and volume are excluded. |
| Listen Together online matches | Other participants, Audius or SoundCloud if enabled | The public track reference identifies the original recording. If a local match is missing, Prism can request that recording by ID from its provider. No account tokens or private URL parameters are shared with other participants. |
| Matching and playing online songs (if enabled) | YouTube, SoundCloud, Audius and their media hosts | Title and artist searches, playback and requested downloads. Audius receives import queries only when selected for imports. Official Spotify and YouTube API imports match locally only. |
| Sources selected in Search | YouTube, SoundCloud, `api.audius.co`, `itunes.apple.com`, `api.deezer.com`, `api.spotify.com` and their media hosts | The text you search for, artwork requests and the songs you stream. Only selected sources receive your search terms. Looking up a catalog result in the library switches to local search. |
| Search on a website | Yandex Music, Spotify, SoundCloud or YouTube | When you choose a site, the browser opens its search page with your query. |
| Saving songs on Windows (if you turn it on) | `api.github.com`, `github.com` (yt-dlp's official release) | Nothing about you: Prism fetches a newer yt-dlp when there is none or saving fails and the copy is over a day old, and checks it against the release's SHA-256 list |
| Updating from inside Prism | `github.com` (Prism's own release) | Nothing about you: the installer or APK of the new version, checked against GitHub's size and SHA-256 before it runs |
| Accounts (optional) | Spotify, Google on Windows, SoundCloud | Browser sign-in. Tokens stay in the system keychain. [Disconnecting and data retention](ONLINE_SERVICES.md) |
| Files selected in Import | Your system file picker and selected provider | Only the files you select are copied to Prism. The provider may download a temporary copy. |
| Song info fixer | `musicbrainz.org`, `coverartarchive.org`, `itunes.apple.com`, `api.acoustid.org` (only with your own key) | Title, artist, album; an audio fingerprint for AcoustID |
| Listen together, by code | `broker.emqx.io`, `broker.hivemq.com` (public servers) | Scrambled with the session code: what is playing (with its YouTube video id when known), position, the name you typed, whether you have the song, and what a friend asks the host to play. Without a name you appear as "Someone", never your computer's name. Never file paths |
| Listen together, same Wi-Fi | Your local network | Session code, name, song name |
| Discord status (if enabled) | Discord on this computer | Player and classic modes share playback details, public artwork and links where available. Group activity can include a random ID and party size. The room code and participant names stay out of the status. Private mode shares only the app and playback state. |
| Discord cover lookup (if enabled) | Apple, Deezer | Title and artist to look up artwork. Private mode skips this lookup. |
| Shared playlists | Nothing is uploaded | The `liner://` link holds song names and public links, never file paths |

### Clipboard
The Import screen looks at your clipboard while it is open, on this device only, to offer a copied playlist link.
Nothing is sent until you tap Import. On Android, the system shows its usual "pasted" notice.
On Windows, when Prism comes to the front it also looks for a copied listen-together invite (a message with "Prism"
and a session code) and asks whether to join. Nothing is sent unless you click Join.

### Proxy
Prism's web requests go the way your browser's do: through the proxy set in Windows (Settings → Network → Proxy) or in
`HTTPS_PROXY`, if there is one. Home network addresses always go direct.

## Stored on your device
Library, playlists, settings and stats stay in the app's own folder. Keys you add stay in a local `online_config.json`.
