# Online services and music import

Prism works with local files without any online account. Open **Import** and
select a CSV, JSON, M3U/M3U8 or .liner file, read a playlist screenshot,
paste a link or select your own audio files. A system file provider such as
Drive or OneDrive must already be available on the device. Prism copies only
selected files. The provider may stage them first.

For a new playlist you can start using the first matches while other pages
arrive. Tap a waiting row to give it priority. Low-confidence results stay in
Review. Pause stops the next batch. A request already in progress may finish.
If a page fails, retry sync to read a complete list. You can decline removals
and reordering. See [measurements and limitations](MUSIC_IMPORT.md).

## Choosing where to search

Select one or more sources in **Search**. Only selected online sources receive
the query. The library searches local names and saved lyrics. A service can
return an error while the remaining sources keep working.

- YouTube and SoundCloud depend on your settings and keys. **Audius** uses
  its [public API](https://docs.audius.co/api/) to play open, streamable songs
  on request. Enabling Audius does not add it to automatic import matching.
- Apple Music and Deezer provide catalog entries. Spotify requires a configured
  client and a connected account. Open a track on its service, copy its link or
  look for the title in your library. The local lookup deselects online sources.
- Use the button next to the search field to open Yandex Music, YouTube,
  SoundCloud or Spotify in your browser. This sends the query to the chosen
  site only after you select it from the menu.

In **Listen Together**, Prism checks your library first. For a public Audius
or SoundCloud track it can then ask the enabled service for the same recording
by ID before looking for a title match. Each participant uses their own access.
SoundCloud accepts both legacy IDs and track URNs. Prism prefers HLS AAC when
available and can also use the MP3 streams returned by the service.

## Saving files and connecting an import

Paste a shared Yandex Disk file or folder URL into Import. Only the files you
select are copied. The folder view lists its immediate audio files. A public
link is sent to Yandex only when submitted. Private Disk access is separate.
For a private library, register your own app at [Yandex OAuth](https://oauth.yandex.ru/)
with read-only Disk access (`cloud_api:disk.read`). Fill in `yandexDisk.clientId`
and `yandexDisk.clientSecret` in a private copy of the config template.
In **Import → Yandex Disk**, select that file with the system picker or use
the configuration from Online services. The picker reads only the Yandex Disk
section for this sign-in. It works even when Android hides Prism's app folder.
Choose Connect and use the [device code](https://yandex.ru/dev/id/doc/ru/codes/screen-code-oauth)
on Yandex ID. Do not send your password or authorization code to anyone.

The local library holds your own audio files. A matched online track is a
playlist entry. Playback cache copies can expire. After copying files from
Disk or your device, open a completed import and select **Find local copies**.
High-confidence matches can replace online entries. Manual choices stay intact.
You can retry failed file transfers together. In **Online services → Offline**,
expand the queue to see which temporary saves are pending or failed. You can
cancel a stalled item or retry a failed one without clearing other songs.

## Device sync

Open **Settings → Backup → Device sync** on both devices. A transfer adds
favorites and playlist entries for your local songs. Streaming-only tracks,
account credentials, play history and settings stay on each device.

### Wi-Fi

1. Connect the devices to the same trusted private network. Keep both windows
   open. On the first device select **Send library**. Optionally enable audio
   first. This makes all local songs available to the paired device for this
   session. Only transfer audio you have permission to share.
2. Select your home network address if there are multiple adapters. On the
   second device select **Receive**, then enter the IP shown by the sender.
3. Check all four groups of the fingerprint on both screens. If they differ,
   close the dialog. If they match, enter the eight-digit one-time code.
4. Review the counts and select whether to copy missing files before merging.
   The receiver checks the size, SHA-256 and audio. Existing songs are reused.

The sender listens on the selected private IPv4 address on TCP port 47810.
If the network isolates clients, use the file option below. Closing the
dialog, five incorrect codes or ten minutes of inactivity ends the session.
To send changes back, start another transfer in the opposite direction.

### Files

Choose **Files** and create a JSON snapshot or include all local audio.
For audio, choose a private writable folder outside any music
roots you monitor. Transfer the entire new Prism folder to the second device,
then select **Open snapshot folder** there. With metadata only, open the JSON.
Review the counts before applying. Missing files can be copied from the folder
before the final playlist merge. Counts in the preview reflect files already
on this device. Ambiguous playlist names are skipped. Existing song order,
manual additions and duplicate occurrences are preserved. No deletions propagate.
Repeat in reverse for changes on the second device. This is a manual transfer.
Cloud providers without a writable filesystem path may require the JSON method
and separate audio selection through Import. Account tokens are not exported.

## Account setup

In Settings → **Online services**, choose **Create file**. Edit the local
`online_config.json` at the displayed path, then choose **Reload**.
Use the [empty template](../online_config.example.json) for the field names.
The configuration is a local plain-text file. Keep it private. Do not bundle
credentials with a build or commit them. Sign in through the browser from
**Import**. Each platform controls registration, approvals and quotas.

| Service | Local configuration | Collections and limits |
|---|---|---|
| Spotify | Register a Web API app in the [dashboard](https://developer.spotify.com/dashboard). Set `spotify.clientId` and register `http://127.0.0.1:43821/callback`. PKCE, no secret. | Your playlists, liked tracks and saved albums. Only transfer your own data within the [developer policy](https://developer.spotify.com/personal/documentation/policy). Visibility and [API access](https://developer.spotify.com/business/documentation/web-api/references/changes/december-2026) matter. |
| Google / YouTube | Enable YouTube Data API v3 and configure consent in [Google Cloud](https://console.cloud.google.com/). For Windows use a Desktop OAuth client with `youtube.oauthClientId` and the local `youtube.oauthClientSecret` if issued. The callback uses port 43823. An optional `youtube.apiKey` enables public API requests. | Your playlists and liked videos. The [native OAuth flow](https://developers.google.com/identity/protocols/oauth2/native-app) used here is desktop only. Android needs a separate native integration. |
| SoundCloud | Use your own registered app and local `soundcloud.clientId`, `soundcloud.clientSecret` and `http://127.0.0.1:43822/callback`. See the [API guide](https://developers.soundcloud.com/docs/api/guide). | Playlists, likes, links and permitted streaming. The file queue does not save SoundCloud streams. See the [API terms](https://developers.soundcloud.com/docs/api/terms-of-use). |
| Apple Music | File or public link where accessible. | No account login. [MusicKit](https://developer.apple.com/documentation/applemusicapi/user-authentication-for-musickit) requires a developer setup and user authorization. |
| Deezer | File or accessible public playlist or album link. | No registered account integration in this build. Check the [Deezer community discussion](https://en.deezercommunity.com/features-feedback-44/api-auth-impossible-80857?postid=254887) for registration context. |
| Yandex Music | Export file or accessible [shared playlist](https://yandex.ru/support/music/ru/collection/playlists-and-uploading). | Experimental public links. No verified delegated account API is configured. Settings can remove login data left by an older version. |

Spotify requests the [read scopes](https://developer.spotify.com/personal/documentation/web-api/concepts/scopes)
`playlist-read-private`, `playlist-read-collaborative` and `user-library-read`.
YouTube uses `youtube.readonly` and [pages of up to 50 entries](https://developers.google.com/youtube/data/reference/rest/v3/playlistItems/list).
The earlier public web readers are best effort. A Spotify embed may expose only
100 entries. Use an authorized account or a file for a complete collection.
Legacy optional playback features are separate from file import. The official
YouTube Data API provides metadata. Import does not download streaming audio.

## Disconnecting and data retention

Use **Disconnect** to remove Prism's local token. The system keychain stores
tokens separately from configuration and the matching cache. You can also
revoke access at the provider, for example in [Google account permissions](https://security.google.com/settings/security/permissions).
Official Spotify and YouTube API imports only search local music. Their track
metadata is excluded from the reusable match cache. On disconnect, detected
account authorization failure or startup after 28 days, Prism clears temporary
metadata for those new imports. The source link and default playlist title are
removed or replaced. Local files, playlist entries and user-renamed playlists
remain. See [YouTube developer policies](https://developers.google.com/youtube/terms/developer-policies).
The cleanup runs on the device, so it cannot run while Prism is closed.
