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
