// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get libraryAll => 'All';

  @override
  String get libraryFrequent => 'On repeat';

  @override
  String get libraryFastScroll => 'Jump through songs';

  @override
  String get libraryNoHearts => 'Tap the heart on a song to see it here.';

  @override
  String get libraryNoFrequent =>
      'Songs you play at least twice will appear here.';

  @override
  String get libraryNoOfflineMatch => 'No offline copies in this selection.';

  @override
  String get libraryFavoriteSaved => 'Saved to favorites';

  @override
  String get libraryFavoriteRemoved => 'Removed from favorites';

  @override
  String get libraryFavoriteFailed => 'Could not update favorites';

  @override
  String get vizMode => 'Visualizer style';

  @override
  String get vizVinyl => 'Vinyl';

  @override
  String get vizSpectrum => 'Spectrum';

  @override
  String get vizWave => 'Wave';

  @override
  String get lyricsAutoNew => 'Lyrics for new songs';

  @override
  String get lyricsAutoNewHint =>
      'Find lyrics after adding files or importing a playlist. Existing songs are skipped.';

  @override
  String get lyricsAutoAllHint =>
      'Already included in the whole library search';

  @override
  String get lyricsFindAdded => 'Find lyrics';

  @override
  String lyricsNewOffer(Object count) {
    return 'New songs without lyrics · $count';
  }

  @override
  String lyricsBatchResult(Object found, Object total) {
    return 'Lyrics found · $found of $total';
  }

  @override
  String get lyricsRetryMissing => 'Retry missing';

  @override
  String get lyricsNoneMissing => 'All songs already have lyrics';

  @override
  String get lyricsBatchFailed => 'Could not finish lyrics lookup. Try again.';

  @override
  String get lyricsForImport => 'Find lyrics for this playlist';

  @override
  String get cachedInLibrary => 'Available offline';

  @override
  String get cachedLibraryFilter => 'Offline copies';

  @override
  String get cachedFilterHint => 'Show only downloaded streaming tracks';

  @override
  String importStorageSummary(Object cached, Object local, Object online) {
    return '$local local · $cached offline · $online online only';
  }

  @override
  String get importCachedNote =>
      'Offline copies appear in Library → Songs. Freeing the cache removes them from the device.';

  @override
  String get importOfflineAction => 'Show in library';

  @override
  String get cacheRemoveFailed =>
      'Could not remove the offline copy. Stop playback and try again.';

  @override
  String get catalogOpenYandex => 'Open in Yandex Music';

  @override
  String get wrapMainArtist => 'Top artist';

  @override
  String get playlistImportShort => 'Link or file';

  @override
  String get playlistStatsShort => 'History and Wrapped';

  @override
  String get playlistMine => 'My playlists';

  @override
  String get playlistFilter => 'Find a playlist';

  @override
  String get playlistSortMenu => 'Sort playlists';

  @override
  String get playlistByTime => 'Recently updated';

  @override
  String get playlistByName => 'By name';

  @override
  String get playlistByCount => 'Most songs first';

  @override
  String get playlistNoneFound => 'No matching playlists';

  @override
  String get playlistClearFilter => 'Clear search';

  @override
  String get catalogOnSite => 'On the web';

  @override
  String get catalogSearchHint => 'Song or artist';

  @override
  String get wrapEntireHistory => 'Your whole history';

  @override
  String get servicesKeys => 'API keys';

  @override
  String get servicesSetup => 'Set up';

  @override
  String get servicesIssue => 'Check settings';

  @override
  String get servicesKeysInfo =>
      'Only needed for services that require your own keys.';

  @override
  String get servicesCacheHint => 'Manage saved copies and storage';

  @override
  String get servicesClear => 'Clear offline copies?';

  @override
  String get servicesClearHint =>
      'Your original files and playlists will stay on this device.';

  @override
  String get settingsFind => 'Search settings';

  @override
  String get settingsFindNone => 'No matching settings';

  @override
  String get settingsFindHint => 'Try “volume”, “Discord” or “theme”.';

  @override
  String get settingsLibraryCare => 'Library maintenance';

  @override
  String get settingsVisualExtras => 'Player controls';

  @override
  String get settingsSystem => 'App and devices';

  @override
  String get settingsMusic => 'Music';

  @override
  String get settingsServices => 'Services';

  @override
  String get settingsWindowsGeneral => 'Window and performance';

  @override
  String get settingsWindowsHint => 'Tray, Discord and shortcuts';

  @override
  String get settingsSeekHint => 'Style, color and motion';

  @override
  String get settingsOnlineHint => 'Search, accounts and offline files';

  @override
  String get settingsServicesHint => 'Search, sign-in and cache';

  @override
  String get settingsImportHint => 'From a link, account or file';

  @override
  String get settingsPrivacyHint => 'Permissions and data sharing';

  @override
  String get settingsBackupHint => 'Save, restore or sync';

  @override
  String get settingsAboutHint => 'Updates and diagnostics';

  @override
  String get settingsAccount => 'Accounts and access';

  @override
  String get settingsCache => 'Offline files';

  @override
  String get settingsNetworkTerms => 'login stream download streaming cache';

  @override
  String get settingsDiscordTerms => 'rich presence activity rpc';

  @override
  String get settingsHotkeyTerms => 'keys shortcuts keyboard';

  @override
  String get settingsSeekTerms => 'progress waveform timeline';

  @override
  String get settingsFxTerms => 'eq bass fade gapless';

  @override
  String get settingsLookTerms => 'color dark light language';

  @override
  String get settingsSoundTerms => 'normalization volume replaygain';

  @override
  String get settingsSongWords => 'subtitles lyrics text offset';

  @override
  String get settingsFilesTerms => 'scan folders files duplicates';

  @override
  String get settingsRoomTerms => 'party listen together session room relay';

  @override
  String get settingsBackupTerms => 'backup transfer device export import';

  @override
  String get settingsPrivacyTerms => 'privacy microphone data permissions';

  @override
  String get discordMusic => 'Music';

  @override
  String get discordPlayerStyle => 'Player';

  @override
  String get discordClassicStyle => 'Classic';

  @override
  String get discordMinimalStyle => 'Private';

  @override
  String get discordHidePaused => 'Hide when paused';

  @override
  String get discordPausedHidden => 'Hidden until playback resumes';

  @override
  String get discordMinimalHint =>
      'Only playback status is shared. Song, time and room stay private.';

  @override
  String get discordBasic =>
      'Discord accepted a simplified card without links.';

  @override
  String get discordRefused =>
      'Discord rejected this activity. Try a different style.';

  @override
  String get discordPreview => 'Profile preview';

  @override
  String get discordExample => 'Sample song';

  @override
  String get discordPreviewHint =>
      'Discord sets the layout. Only others see the buttons.';

  @override
  String get discordSetupTitle => 'Application ID';

  @override
  String get discordIdHint => 'Leave empty to use Prism.';

  @override
  String get discordIdInvalid => 'Use the 17–20 digits of the application ID.';

  @override
  String get discordAudius => 'Open in Audius';

  @override
  String get discordStatusHint => 'Show what’s playing on your profile.';

  @override
  String get discordListenLabel => 'Listening to Prism';

  @override
  String get catalogEnterOnline => 'Type to search the selected services';

  @override
  String get audiusDescribe =>
      'Search and stream public tracks. No account needed.';

  @override
  String get catalogSourceHint =>
      'Search the catalog and open songs in the service.';

  @override
  String catalogOpen(Object service) {
    return 'Open in $service';
  }

  @override
  String catalogEnable(Object service) {
    return 'Enable $service?';
  }

  @override
  String get catalogActivate => 'Enable';

  @override
  String get catalogSearchSource =>
      'Your query goes to the selected service. You can turn it off in Online services.';

  @override
  String get catalogLocal => 'Look in my library';

  @override
  String get catalogCopy => 'Copy song link';

  @override
  String get catalogOnWeb => 'Search on the web';

  @override
  String get catalogMore => 'Show all results';

  @override
  String get catalogFewer => 'Show fewer';

  @override
  String get catalogMinChars =>
      'Type at least two characters to search online.';

  @override
  String get catalogMode => 'Catalog';

  @override
  String get catalogChoose => 'Choose a search source';

  @override
  String get catalogOnline => 'Play in Prism';

  @override
  String get catalogAppleHint =>
      'Search for songs and open Apple Music. Shared playlists are read from public web pages.';

  @override
  String get catalogDeezerHint =>
      'Find songs and open public tracks, albums and playlists.';

  @override
  String get wrapAllEditions => 'All editions';

  @override
  String get wrapChapters => 'Chapters';

  @override
  String get wrapStartEnd => 'From first to last';

  @override
  String get wrapOpening => 'First listen';

  @override
  String get wrapClosing => 'Last listen';

  @override
  String get wrapMix => 'Your top tracks';

  @override
  String get wrapPlayMix => 'Play top tracks';

  @override
  String get wrapAvgDay => 'Per listening day';

  @override
  String get wrapArtistShare => 'Share of your plays';

  @override
  String get wrapChange => 'Listening time change';

  @override
  String get wrapShow => 'Open story';

  @override
  String get wrapAppearance => 'Card colors';

  @override
  String get wrapHeat => 'Listening time by day and hour';

  @override
  String get wrapCurrentEdition => 'Current editions';

  @override
  String get wrapStreakDaily => 'Days in a row';

  @override
  String get wrapUnique => 'Different songs';

  @override
  String get wrapDayCount => 'Days with music';

  @override
  String get roomLobby => 'Pick a host or join with a code.';

  @override
  String get roomStart => 'Your room';

  @override
  String get roomSource =>
      'Each person plays their own copy. Only the queue and playback controls are shared.';

  @override
  String get roomWifi => 'Wi-Fi only';

  @override
  String get roomOnline => 'Internet + Wi-Fi';

  @override
  String get roomServer =>
      'For this session, track titles and names go through the relay. Share the code only with friends.';

  @override
  String get roomLocal =>
      'Friends on this network can see the room and join directly.';

  @override
  String get roomPaste => 'Paste code or invitation';

  @override
  String get roomPeople => 'In the room';

  @override
  String get roomCode => 'Room code';

  @override
  String get roomPeopleActive => 'Listening';

  @override
  String get roomControls => 'Playback and sound';

  @override
  String get roomYou => 'You';

  @override
  String get roomNoInvite => 'No Prism invitation in the clipboard';

  @override
  String get roomClipboardError => 'Clipboard unavailable';

  @override
  String get roomEqHint =>
      'Guests can choose to use these settings until they leave.';

  @override
  String get roomEmpty => 'Choose a song in the player to start.';

  @override
  String get importApiNotice =>
      'Matches against local files only. Imported service metadata expires after 28 days or on disconnect. Your files and playlist entries stay.';

  @override
  String get importForgetOldLogin => 'Remove previous Yandex Music login';

  @override
  String get importResume => 'Resume import';

  @override
  String get importIncomplete =>
      'Only part of this collection arrived. Sync to retry.';

  @override
  String get importAccounts => 'Connected accounts';

  @override
  String get importLinksOnly => 'Links and exports only';

  @override
  String get importDesktopOnly => 'Google login on Windows only';

  @override
  String get importReconnect => 'Reconnect';

  @override
  String get importReadingPages => 'Receiving tracks…';

  @override
  String get importLooking => 'Searching…';

  @override
  String get importAvailable => 'Online · no local file';

  @override
  String get bgAfterglow => 'Afterglow';

  @override
  String get bgAfterglowDesc =>
      'Move the sun across the sky. Tap the water to break up its reflection.';

  @override
  String get bgSilk => 'Silk';

  @override
  String get bgSilkDesc =>
      'Part the silk folds or pluck the ribbons to send a wave along each one.';

  @override
  String get miniLayout => 'Change mini player layout';

  @override
  String get lyricsShowNext => 'Show the next line';

  @override
  String get shareSessionEq => 'Share my equalizer';

  @override
  String get followSessionEq => 'Use the host’s equalizer';

  @override
  String get followSessionEqHint =>
      'Only for this session. You control your volume.';

  @override
  String get keepQueue => 'Save available tracks to a playlist';

  @override
  String get syncWifi => 'Wi-Fi';

  @override
  String get syncFiles => 'Files';

  @override
  String get syncWifiGuide =>
      'Connect both devices to the same trusted network. Send from one, receive on the other. Keep both windows open.';

  @override
  String get syncSend => 'Send library';

  @override
  String get syncReceive => 'Receive';

  @override
  String get syncWifiAudio =>
      'The other device can request any local song until you close this window. Only share files you have permission to transfer.';

  @override
  String get syncNetwork => 'Network address';

  @override
  String get syncNetworkHelp =>
      'Choose the address on your home Wi-Fi network.';

  @override
  String get syncAddress => 'Sender IP address';

  @override
  String get syncPin => 'One-time code';

  @override
  String get syncFingerprint => 'Fingerprint';

  @override
  String get syncCompare => 'The fingerprints on both screens match';

  @override
  String get syncPairHint =>
      'Compare the fingerprints before entering the code. If they differ, close this window.';

  @override
  String get syncWait =>
      'On your other device choose Receive, enter this address and compare fingerprints. The session closes after 10 minutes of inactivity.';

  @override
  String get syncLinked => 'Device connected';

  @override
  String get syncSent => 'Files sent';

  @override
  String get syncEnded => 'Transfer session closed';

  @override
  String get syncLanError =>
      'Could not connect. Check the address, code and local network access. The sender may need to start a new session.';

  @override
  String get syncScan => 'Preparing the library…';

  @override
  String get syncNoSpace => 'Not enough space for the selected files.';

  @override
  String get syncLocalOnly =>
      'Only favorites, playlists and song information will be sent.';

  @override
  String get syncReady => 'Available files';

  @override
  String get syncReviewFiles =>
      'The counts below refer to songs already on this device. Choose to copy missing files to include them in the merge.';

  @override
  String get syncPrivacy =>
      'When paired, Prism exchanges your library, local files, plays, playlists, edits, lyrics, themes, queue and portable settings directly over the local network. Pairing keys stay in secure storage until you unlink. Account credentials stay on this device.';

  @override
  String get sourcePlaylist => 'Playlist';

  @override
  String get sourcePhoto => 'Screenshot';

  @override
  String get sourceAudio => 'Audio files';

  @override
  String get sourceDevice => 'Device or cloud';

  @override
  String get sourceHint => 'A link adds a track list.';

  @override
  String get transferTitle => 'File transfers';

  @override
  String get transferSaved => 'Saved';

  @override
  String get transferRetry => 'Retry failed files';

  @override
  String get transferClear => 'Dismiss finished transfers';

  @override
  String get cacheRetry => 'Retry';

  @override
  String get cacheCancel => 'Cancel saving';

  @override
  String get trashEmpty => 'Trash is empty';

  @override
  String get trashForget => 'Remove from trash';

  @override
  String get trashForgetHint =>
      'You won\'t be able to restore this data from Trash. Files stay on disk.';

  @override
  String get trashRescan => 'Scan again';

  @override
  String get deviceHub => 'Phone and PC';

  @override
  String get deviceHint => 'QR pairing, sync and remote control';

  @override
  String get deviceScan => 'Scan QR code';

  @override
  String get devicePrompt =>
      'Point the camera at the QR code in Prism on your PC';

  @override
  String get deviceManualDetails => 'Manual pairing details';

  @override
  String get deviceMore => 'Connection settings';

  @override
  String get deviceQrWrong =>
      'Use the QR code from Prism on your PC. Show a new code and try again.';

  @override
  String get deviceQrDenied =>
      'Camera access is off. Allow it in Android settings or enter the address and code manually.';

  @override
  String get deviceQrUnavailable =>
      'Scanner unavailable. Enter the address and code manually.';

  @override
  String get deviceConfirm => 'Link to this PC?';

  @override
  String get deviceQrCompare =>
      'Check that this address and fingerprint match your PC.';

  @override
  String get deviceSearch => 'sync link computer phone pair wifi remote qr';

  @override
  String get privacyPermCamera => 'Camera';

  @override
  String get privacyPermCameraWhy =>
      'Only when you choose to scan a pairing QR code. Frames are processed on the phone and never saved.';

  @override
  String get pcRemote => 'PC remote';

  @override
  String get pcAllow => 'Allow phone control';

  @override
  String get pcAllowHint =>
      'Your paired phone can control playback, Prism volume and favorites on this PC.';

  @override
  String get pcDenied =>
      'Open Import → Phone and PC on your PC and enable Allow phone control.';

  @override
  String get pcOffline =>
      'Can\'t reach the player. Open Prism 2.3 or later on your PC on the same network.';

  @override
  String get pcEmpty => 'Start a song on your PC to control playback.';

  @override
  String get pcChanged => 'The PC queue changed. Choose again.';

  @override
  String get pcVolume => 'PC player volume';

  @override
  String get pcPosition => 'Track position';

  @override
  String get pcCurrent => 'Go to current song';

  @override
  String get pcPlaying => 'Playing on PC';

  @override
  String get pcPaused => 'Paused on PC';

  @override
  String get pcPrivacy =>
      'If enabled, the paired phone can view the current song and queue and control Prism on your PC.';

  @override
  String get syncDevices => 'Device sync';

  @override
  String get syncDevicesHint =>
      'Link your phone and computer for automatic two-way sync, or transfer a library once.';

  @override
  String get deviceGuide =>
      'Use the same home network. Open Import → Phone and PC on both devices.';

  @override
  String get deviceScope =>
      'Prism will merge music, playlists, history, queue, edits and settings.';

  @override
  String get deviceWarning =>
      'Removals sync too. Files stay on disk. Only pair your own devices.';

  @override
  String get deviceShow => 'Show QR code';

  @override
  String get deviceEnter => 'Enter address and code';

  @override
  String get deviceManual => 'One-time transfer';

  @override
  String get deviceIp => 'Computer IP address';

  @override
  String get deviceInvite =>
      'On your phone, open Import → Phone and PC → Scan QR code in Prism. This code is valid for 10 minutes. Keep it private.';

  @override
  String get devicePair => 'Link and sync';

  @override
  String get devicePaired => 'Devices linked';

  @override
  String get deviceAuto =>
      'Syncs every minute while Prism is open on both devices.';

  @override
  String get deviceSyncing => 'Syncing both libraries…';

  @override
  String get deviceNow => 'Sync now';

  @override
  String get deviceLast => 'Last sync';

  @override
  String get deviceWaiting => 'Waiting for the other device';

  @override
  String get deviceReconnect => 'Change address';

  @override
  String get deviceForget => 'Unlink this device';

  @override
  String get deviceForgetHint =>
      'Sync will stop here. Both copies of your library will stay. Before pairing again, unlink the other device too.';

  @override
  String get deviceResume => 'Resume sync';

  @override
  String get deviceOffline =>
      'Could not finish syncing. Keep both apps open on the same network and check the address. Prism will retry automatically.';

  @override
  String get deviceChanged =>
      'The library changed during transfer. Prism will try again.';

  @override
  String get deviceSaveFailed =>
      'Could not save this pairing. Check your device’s secure storage.';

  @override
  String get deviceConnecting => 'Connecting…';

  @override
  String get syncGuide =>
      'Create a snapshot and move it to the other device via USB or cloud. Repeat in reverse for two-way sync. Settings and accounts stay on each device.';

  @override
  String get syncAudio => 'Include all local audio files';

  @override
  String get syncAudioHint =>
      'Allow space for a library copy. Choose a private writable folder. Only transfer files you have permission to share.';

  @override
  String get syncExport => 'Create snapshot';

  @override
  String get syncOpen => 'Open JSON file';

  @override
  String get syncFolder => 'Open snapshot folder';

  @override
  String get syncMerge => 'Add missing items';

  @override
  String get syncReview =>
      'Local entries and order will stay intact. Playlists with the same name merge. Ambiguous names are skipped.';

  @override
  String get syncLists => 'Playlists with additions';

  @override
  String get syncEntries => 'New playlist entries';

  @override
  String get syncLikes => 'New favorites';

  @override
  String get syncMissing => 'Missing on this device';

  @override
  String get syncSkipped => 'Ambiguous playlists';

  @override
  String get syncCopyAudio => 'Copy missing audio files';

  @override
  String get syncFinished => 'Sync complete';

  @override
  String get syncError =>
      'Could not finish. Check the snapshot, folder permissions and free space. Files already added are kept.';

  @override
  String get syncCancel => 'Stop after this file';

  @override
  String get discoverMusic => 'Find music';

  @override
  String get discoverMusicHint =>
      'Scan Music, Downloads and OneDrive Music if available on your PC.';

  @override
  String get transferChanged =>
      'The file changed or is incomplete. Select it again.';

  @override
  String get importDevice => 'On this device';

  @override
  String get importReviewNeeded => 'Review match';

  @override
  String get importActive => 'Active imports';

  @override
  String get importCloud => 'Cloud & audio files';

  @override
  String get importCloudHint =>
      'Add your audio files from this device or cloud storage. For tracks from a link, enable downloads above.';

  @override
  String get importNoSpace => 'Not enough free space';

  @override
  String get importSyncChanges => 'Sync changes?';

  @override
  String get importAdded => 'Added';

  @override
  String get importRemoved => 'Removed';

  @override
  String get importMoved => 'Moved';

  @override
  String get importQueued => 'Queued';

  @override
  String get importCancelled => 'Cancelled';

  @override
  String get importMore => 'More';

  @override
  String get importRecheck => 'Search again';

  @override
  String get importCheckAccess => 'Check app access in Online services';

  @override
  String get importSourceLink => 'Open original';

  @override
  String get importPrevious => 'Previous page';

  @override
  String get importNext => 'Next page';

  @override
  String get importScanFailed => 'The library could not read this file';

  @override
  String get importSyncNotice =>
      'The playlist will follow the source order. Your added tracks will be kept.';

  @override
  String get bgPrismatic => 'Prismatic';

  @override
  String get bgPrismaticDesc =>
      'Tilt the prism to steer the beam. Tap to fan out the spectrum.';

  @override
  String get bgBlackHole => 'Black Hole';

  @override
  String get bgBlackHoleDesc =>
      'Tilt the disk. Tap the sky to send a star spiraling in.';

  @override
  String get bgFractalDream => 'Fractal Dream';

  @override
  String get bgFractalDreamDesc =>
      'Steer through the fractal and tap a branch to zoom in.';

  @override
  String get bgLiquidChrome => 'Liquid Chrome';

  @override
  String get bgLiquidChromeDesc =>
      'Drag the metal with you or tap to lift a silver bead.';

  @override
  String get bgRainyWindow => 'Rainy Window';

  @override
  String get bgRainyWindowDesc =>
      'Wipe the mist off the glass to reveal the city lights.';

  @override
  String get bgAsciiGlyphs => 'ASCII shading';

  @override
  String get bgTurbulence => 'Turbulence';

  @override
  String get bgPerspective => 'Perspective';

  @override
  String get bgWaveHeight => 'Wave height';

  @override
  String get bgGalacticTilt => 'Disk tilt';

  @override
  String get bgDispersion => 'Dispersion';

  @override
  String get bgDiskWidth => 'Disk width';

  @override
  String get bgFractalWarp => 'Fractal deformation';

  @override
  String get bgReflectivity => 'Reflectivity';

  @override
  String get bgRefraction => 'Refraction';

  @override
  String get bgHorizonSize => 'Event horizon size';

  @override
  String get bgFractalZoom => 'Camera zoom';

  @override
  String get bgDropSize => 'Drop size';

  @override
  String nSongs(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count songs',
      one: '$count song',
    );
    return '$_temp0';
  }

  @override
  String nAlbums(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count albums',
      one: '$count album',
    );
    return '$_temp0';
  }

  @override
  String nPlaylists(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count playlists',
      one: '$count playlist',
    );
    return '$_temp0';
  }

  @override
  String nFolders(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count folders',
      one: '$count folder',
    );
    return '$_temp0';
  }

  @override
  String nDays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count days',
      one: '$count day',
    );
    return '$_temp0';
  }

  @override
  String nTimes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count times',
      one: '$count time',
    );
    return '$_temp0';
  }

  @override
  String nPlays(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count plays',
      one: '$count play',
    );
    return '$_temp0';
  }

  @override
  String nDuplicates(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count duplicates',
      one: '$count duplicate',
    );
    return '$_temp0';
  }

  @override
  String nGroups(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count groups',
      one: '$count group',
    );
    return '$_temp0';
  }

  @override
  String nCopies(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count copies',
      one: '$count copy',
    );
    return '$_temp0';
  }

  @override
  String nNewArtists(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count new artists',
      one: '$count new artist',
    );
    return '$_temp0';
  }

  @override
  String nListening(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count listening',
    );
    return '$_temp0';
  }

  @override
  String undoFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Put $count songs back as they were',
      one: 'Put $count song back as it was',
    );
    return '$_temp0';
  }

  @override
  String foundInfoFor(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Found info for $count songs',
      one: 'Found info for $count song',
    );
    return '$_temp0';
  }

  @override
  String skipDuplicates(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Skip $count duplicates',
      one: 'Skip $count duplicate',
    );
    return '$_temp0';
  }

  @override
  String matchNSongs(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Match $count songs',
      one: 'Match $count song',
    );
    return '$_temp0';
  }

  @override
  String createPlaylistN(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Create playlist ($count songs)',
      one: 'Create playlist ($count song)',
    );
    return '$_temp0';
  }

  @override
  String notMeasuredYet(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count songs not measured yet',
      one: '$count song not measured yet',
    );
    return '$_temp0';
  }

  @override
  String songsNotInLibrary(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count songs not in this library',
      one: '$count song not in this library',
    );
    return '$_temp0';
  }

  @override
  String readingNAlbums(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Reading $count albums…',
      one: 'Reading $count album…',
    );
    return '$_temp0';
  }

  @override
  String readingNPlaylists(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Reading $count playlists…',
      one: 'Reading $count playlist…',
    );
    return '$_temp0';
  }

  @override
  String previewNPlaylists(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Preview · $count playlists',
      one: 'Preview · $count playlist',
    );
    return '$_temp0';
  }

  @override
  String songsFromOrigin(int count, Object origin) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count songs from $origin',
      one: '$count song from $origin',
    );
    return '$_temp0';
  }

  @override
  String musicFoldersIntro(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count songs. Prism reads mp3, flac, m4a, ogg and wav files in these folders.',
      one:
          '$count song. Prism reads mp3, flac, m4a, ogg and wav files in these folders.',
    );
    return '$_temp0';
  }

  @override
  String versionAndSongs(int count, Object version) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Version $version · $count songs in your library',
      one: 'Version $version · $count song in your library',
    );
    return '$_temp0';
  }

  @override
  String minutesValue(Object m) {
    return '$m min';
  }

  @override
  String hoursMinutesValue(Object h, Object m) {
    return '$h h $m min';
  }

  @override
  String secondsValue(Object s) {
    return '$s s';
  }

  @override
  String dbValue(Object sign, Object value) {
    return '$sign$value dB';
  }

  @override
  String stValue(Object sign, Object value) {
    return '$sign$value st';
  }

  @override
  String get notAValidJsonFile => 'Not a valid JSON file';

  @override
  String get themeFileMustContainAJson =>
      'Theme file must contain a JSON object';

  @override
  String unknownFileFormat(Object format) {
    return 'Unknown file format \"$format\"';
  }

  @override
  String themeWasMadeWithANewer(Object v) {
    return 'Theme was made with a newer Prism (v$v)';
  }

  @override
  String get missingThemeObject => 'Missing \"theme\" object';

  @override
  String invalidThemeValues(Object e) {
    return 'Invalid theme values: $e';
  }

  @override
  String get audioEffectsAreNotAvailableOn =>
      'Audio effects are not available on this platform.';

  @override
  String get equalizer => 'Equalizer';

  @override
  String get resetToFlat => 'Reset to flat';

  @override
  String get saveAsPreset => 'Save as preset';

  @override
  String get saveEqPreset => 'Save EQ preset';

  @override
  String get myPreset => 'My preset';

  @override
  String boostOfDbMayClipLower(Object db) {
    return 'Boost of $db dB may clip – lower the preamp. ';
  }

  @override
  String get aLimiterCatchesPeaksOnWindows =>
      '(A limiter catches peaks on Windows.)';

  @override
  String preset(Object name) {
    return 'preset \"$name\"';
  }

  @override
  String get preamp => 'Preamp';

  @override
  String get bassBoost => 'Bass boost';

  @override
  String get xOff => 'Off';

  @override
  String get xOn => 'On';

  @override
  String get cover => 'Cover';

  @override
  String get theCurrentCoverBlurredAndGrey =>
      'The current cover, blurred and grey. Uses no power at all.';

  @override
  String get matrix => 'Matrix';

  @override
  String get fallingSymbolsTheyLightUpAnd =>
      'Falling symbols. They light up and bend around the mouse, a click sends a shockwave.';

  @override
  String get constellation => 'Constellation';

  @override
  String get driftingStarsJoinedByLinesThe =>
      'Drifting stars joined by lines. The mouse pulls them in, a click scatters them.';

  @override
  String get ripple => 'Ripple';

  @override
  String get aGridOfDotsLikeA =>
      'A grid of dots like a water surface. The mouse leaves waves, the bass makes drops.';

  @override
  String get katakana => 'Katakana';

  @override
  String get x0And1 => '0 and 1';

  @override
  String get hex => 'Hex';

  @override
  String get letters => 'Letters';

  @override
  String get musicNotes => 'Music notes';

  @override
  String get myOwnText => 'My own text';

  @override
  String get dots => 'Dots';

  @override
  String get dashes => 'Dashes';

  @override
  String get plusSigns => 'Plus signs';

  @override
  String get trailLength => 'Trail length';

  @override
  String get lineLength => 'Line length';

  @override
  String get waveWidth => 'Wave width';

  @override
  String get amountOfRain => 'Amount of rain';

  @override
  String get numberOfStars => 'Number of stars';

  @override
  String get dotsPerArea => 'Dots per area';

  @override
  String get symbolSize => 'Symbol size';

  @override
  String get starSize => 'Star size';

  @override
  String get dotSize => 'Dot size';

  @override
  String get background => 'Background';

  @override
  String get bgAll => 'All';

  @override
  String get bgScenes => 'Scenery';

  @override
  String get bgAbstract => 'Abstract';

  @override
  String get bgSpace => 'Space';

  @override
  String get bgDigital => 'Digital';

  @override
  String get bgCustomize => 'Customize';

  @override
  String get bgSources => 'Your media';

  @override
  String get bgCommon => 'Shared settings';

  @override
  String get bgPlayback => 'Motion and power';

  @override
  String get bgFullScreen => 'Full screen';

  @override
  String get bgMissingImage => 'Could not open this picture.';

  @override
  String get symbols => 'Symbols';

  @override
  String get yourSymbols => 'Your symbols';

  @override
  String get anyLettersOrSymbolsEG => 'Any letters or symbols, e.g. your name';

  @override
  String get shape => 'Shape';

  @override
  String get colors => 'Colors';

  @override
  String get useTheThemeColors => 'Use the theme colors';

  @override
  String get mainColor => 'Main color';

  @override
  String get highlightColor => 'Highlight color';

  @override
  String get look => 'Look';

  @override
  String get brightness => 'Brightness';

  @override
  String get speed => 'Speed';

  @override
  String get reactions => 'Reactions';

  @override
  String get clicksAlsoSendAWaveMusic =>
      'Clicks also send a wave. Music reaction analyses each song once, the first time it plays.';

  @override
  String get mouse => 'Mouse';

  @override
  String get music => 'Music';

  @override
  String get strength => 'Strength';

  @override
  String get outOfFocus => 'Out of focus';

  @override
  String get frostedPanels => 'Frosted panels';

  @override
  String get panelsBlurWhatIsBehindThem => 'Panels blur what is behind them';

  @override
  String get solidPanels => 'Solid panels';

  @override
  String get keepTheCoverUnderneath => 'Keep the cover underneath';

  @override
  String get stopWhileTheMusicIsPaused => 'Stop while the music is paused';

  @override
  String get savesPower => 'Saves power';

  @override
  String get framesPerSecond => 'Frames per second';

  @override
  String get lowerSavesPower => 'Lower saves power';

  @override
  String get screen => 'Screen';

  @override
  String reset(Object style) {
    return 'Reset $style';
  }

  @override
  String get closeEsc => 'Close (Esc)';

  @override
  String get moveTheMouseAndClick => 'Move the mouse and click';

  @override
  String get watchOnYoutube => 'Watch on YouTube';

  @override
  String get openOnSoundcloud => 'Open on SoundCloud';

  @override
  String get findOnYoutube => 'Find on YouTube';

  @override
  String get connectedToDiscord => 'Connected to Discord';

  @override
  String connectedAs(Object user) {
    return 'Connected as $user';
  }

  @override
  String get discordIsnTRunningItConnects =>
      'Discord isn\'t running. It connects by itself when you open it.';

  @override
  String get discordDidnTAcceptThisApplication =>
      'Discord didn\'t accept this application ID.';

  @override
  String get oneSetupStepLeft => 'One setup step left';

  @override
  String get connecting => 'Connecting…';

  @override
  String get discordStatus => 'Discord status';

  @override
  String get songAlbumArtProgressLinksAnd =>
      'Song, album art, progress, links and who you listen with';

  @override
  String get findAlbumArt => 'Find album art';

  @override
  String get discordGetPrism => 'Get Prism';

  @override
  String get discordPrismButton => '\"Get Prism\" button';

  @override
  String get discordPrismButtonHint =>
      'Replaces the second link with the Prism download page.';

  @override
  String get sendsTitleAndArtistToApple =>
      'Searches Apple and Deezer by song title and artist.';

  @override
  String get discordNeedsAnApplicationToShow =>
      'Discord needs an application to show a status, and only a logged-in person can create one. Once, 30 seconds: New Application → name it Prism → Create → copy Application ID. Prism picks it up from the clipboard by itself.';

  @override
  String get openTheDiscordPage => 'Open the Discord page';

  @override
  String get applicationId => 'Application ID';

  @override
  String get useMyOwnApplication => 'Use my own application';

  @override
  String get nothingPlaying => 'Nothing playing';

  @override
  String get backToFullWindow => 'Back to full window';

  @override
  String get miniPlayerAlwaysOnTop => 'Mini player (always on top)';

  @override
  String get trackNotFound => 'Track not found';

  @override
  String get ffmpegIsNotAvailableWaveformAnd =>
      'FFmpeg is not available – waveform and export are disabled.';

  @override
  String get savingNewTrack => 'Saving new track…';

  @override
  String get exporting => 'Exporting…';

  @override
  String get ffmpegIsNotAvailableOnThis =>
      'FFmpeg is not available on this device';

  @override
  String ffmpegFailed(Object code, Object tail) {
    return 'FFmpeg failed ($code):\n$tail';
  }

  @override
  String xEdit(Object title) {
    return '$title (edit)';
  }

  @override
  String couldNotDecodeAudio(Object tail) {
    return 'Could not decode audio:\n$tail';
  }

  @override
  String get pausedTheSearchServicesAreNot =>
      'Paused: the search services are not answering';

  @override
  String get prismNeedsPermissionToReadYour =>
      'Prism needs permission to read your music';

  @override
  String get settings => 'Settings';

  @override
  String get chooseAMusicFolder => 'Choose a music folder';

  @override
  String get unknownArtist => 'Unknown artist';

  @override
  String get unknownAlbum => 'Unknown album';

  @override
  String get xLibrary => 'Library';

  @override
  String get sortSongs => 'Sort songs';

  @override
  String get title => 'Title';

  @override
  String get artist => 'Artist';

  @override
  String get album => 'Album';

  @override
  String get recentlyAdded => 'Recently added';

  @override
  String get longestFirst => 'Longest first';

  @override
  String get songs => 'Songs';

  @override
  String get albums => 'Albums';

  @override
  String get artists => 'Artists';

  @override
  String get folders => 'Folders';

  @override
  String get songsArtistsAlbums => 'Songs, artists, albums';

  @override
  String get songsArtistsAlbumsHereAndOnline =>
      'Songs, artists, albums – here and online';

  @override
  String get typeToSearchYourLibrary => 'Type to search your library';

  @override
  String get typeToSearchYourLibraryAnd =>
      'Type to search your library and online';

  @override
  String get yourLibrary => 'Your library';

  @override
  String get nothingFoundInYourLibrary => 'Nothing found in your library';

  @override
  String get nothingFound => 'Nothing found';

  @override
  String get tryAgain => 'Try again';

  @override
  String get play => 'Play';

  @override
  String get shuffle => 'Shuffle';

  @override
  String get yourLibraryIsEmpty => 'Your library is empty';

  @override
  String get addAFolderWithMusicMp3 =>
      'Add a folder with music (mp3, flac, m4a, ogg, wav).';

  @override
  String add(Object name) {
    return 'Add $name';
  }

  @override
  String get chooseFolder => 'Choose folder…';

  @override
  String lookingForMusicFiles(Object found) {
    return 'Looking for music… $found files';
  }

  @override
  String readingTags(Object done, Object total) {
    return 'Reading tags $done / $total';
  }

  @override
  String error(Object e) {
    return 'Error: $e';
  }

  @override
  String get playNext => 'Play next';

  @override
  String get playingNext => 'Playing next';

  @override
  String get addToQueue => 'Add to queue';

  @override
  String get addedToQueue => 'Added to queue';

  @override
  String get removeFromFavorites => 'Remove from favorites';

  @override
  String get addToFavorites => 'Add to favorites';

  @override
  String get addToPlaylist => 'Add to playlist…';

  @override
  String get removeOfflineCopy => 'Remove offline copy';

  @override
  String get saveForOffline => 'Save for offline';

  @override
  String get saveToLibrary => 'Save to library';

  @override
  String get saveToLibraryHint =>
      'Downloads the song into Prism: it plays without the internet and shows up in Songs';

  @override
  String get savingToLibrary => 'Saving to the library…';

  @override
  String get savedToLibrary => 'Saved to the library';

  @override
  String get personalUseOnlySeeSettingsOnline =>
      'Personal use only – see Settings → Online services';

  @override
  String get offlineCopyRemoved => 'Offline copy removed';

  @override
  String get savingForOffline => 'Saving for offline…';

  @override
  String openOn(Object service) {
    return 'Open on $service';
  }

  @override
  String get theWeb => 'the web';

  @override
  String get xEdit2 => 'Edit…';

  @override
  String get trimCutSpeedPitchFadesOriginal =>
      'Trim, cut, speed, pitch, fades – original stays untouched';

  @override
  String get editTags => 'Edit tags…';

  @override
  String get removeFromThisPlaylist => 'Remove from this playlist';

  @override
  String get goToAlbum => 'Go to album';

  @override
  String get goToArtist => 'Go to artist';

  @override
  String get more => 'More';

  @override
  String notSynced(Object source) {
    return 'Not synced · $source';
  }

  @override
  String get sameFile => 'same file';

  @override
  String get linkedVideo => 'linked video';

  @override
  String get notInYourLibraryTurnOn =>
      'Not in your library. Turn on YouTube playback or SoundCloud to look online.';

  @override
  String isMissingIn(Object what, Object path, Object error) {
    return '$what is missing in $path.$error';
  }

  @override
  String get youtubeApikeyOrTurnOnThe =>
      'youtube.apiKey (or turn on the YouTube extractor)';

  @override
  String pausedSongsLeft(Object left) {
    return 'Paused – $left songs left.';
  }

  @override
  String get importedPlaylist => 'Imported playlist';

  @override
  String portIsBusyCloseTheOther(Object port) {
    return 'Port $port is busy. Close the other app using it or change redirectPort in the config file.';
  }

  @override
  String get couldNotOpenTheBrowser => 'Could not open the browser.';

  @override
  String loginTimedOut(Object service) {
    return '$service login timed out.';
  }

  @override
  String get loginWasCancelled => 'Login was cancelled.';

  @override
  String loginFailed(Object service, Object error) {
    return '$service login failed: $error';
  }

  @override
  String connectFirstSettingsOnlineServices(Object service) {
    return 'Connect $service first (Settings → Online services).';
  }

  @override
  String didNotAnswerInTimeCheck(Object service) {
    return '$service did not answer in time. Check your connection.';
  }

  @override
  String secureConnectionToFailedCheckThe(Object service) {
    return 'Secure connection to $service failed (check the PC clock or a proxy).';
  }

  @override
  String get xFile => 'File';

  @override
  String get high => 'High';

  @override
  String get medium => 'Medium';

  @override
  String get lowCheckIt => 'Low – check it';

  @override
  String get noMatch => 'No match';

  @override
  String notThe(Object v) {
    return 'not the $v';
  }

  @override
  String get theService => 'The service';

  @override
  String get youSeemToBeOfflineLocal =>
      'You seem to be offline. Local songs still play; online parts resume when you are back.';

  @override
  String isLimitingRequestsRightNowTry(Object name) {
    return '$name is limiting requests right now. Try again in a few minutes.';
  }

  @override
  String yourLoginExpiredConnectTheAccount(Object name) {
    return 'Your $name login expired. Connect the account again in Settings → Online services.';
  }

  @override
  String refusedTheRequest(Object name) {
    return '$name refused the request.';
  }

  @override
  String notFoundOnDeletedPrivateOr(Object name) {
    return 'Not found on $name (deleted, private or a wrong link).';
  }

  @override
  String hasServerProblemsTryAgainLater(Object name) {
    return '$name has server problems. Try again later.';
  }

  @override
  String needsAnApiKeyInThe(Object name) {
    return '$name needs an API key in the online config file (Settings → Online services).';
  }

  @override
  String isTurnedOffInSettingsOnline(Object name) {
    return '$name is turned off in Settings → Online services.';
  }

  @override
  String canNotDoThis(Object name) {
    return '$name can not do this.';
  }

  @override
  String sentSomethingUnexpectedItMayHave(Object name) {
    return '$name sent something unexpected (it may have changed). Try again later.';
  }

  @override
  String somethingWentWrong(Object e) {
    return 'Something went wrong: $e';
  }

  @override
  String get youtube => 'YouTube';

  @override
  String get playlistCreated => 'Playlist created';

  @override
  String get playlistUpdated => 'Playlist updated';

  @override
  String get open => 'Open';

  @override
  String get thisImportWasDeleted => 'This import was deleted';

  @override
  String get openPlaylist => 'Open playlist';

  @override
  String matchedOf(Object matched, Object total) {
    return '$matched of $total matched';
  }

  @override
  String nToCheck(Object n) {
    return '$n to check';
  }

  @override
  String nNotFound(Object n) {
    return '$n not found';
  }

  @override
  String matchingLocalFilesFirstThenOnline(Object done, Object total) {
    return 'Matching $done / $total… (local files first, then online)';
  }

  @override
  String get pause => 'Pause';

  @override
  String resumeMatchingLeft(Object left) {
    return 'Resume matching ($left left)';
  }

  @override
  String get updatePlaylistWithFixes => 'Update playlist with fixes';

  @override
  String xAll(Object n) {
    return 'All $n';
  }

  @override
  String check(Object n) {
    return 'Check $n';
  }

  @override
  String notFound(Object n) {
    return 'Not found $n';
  }

  @override
  String matched(Object n) {
    return 'Matched $n';
  }

  @override
  String duplicates(Object n) {
    return 'Duplicates $n';
  }

  @override
  String get waiting => 'Waiting…';

  @override
  String duplicateOfSkipped(Object n) {
    return 'Duplicate of #$n – skipped';
  }

  @override
  String get skipped => 'Skipped';

  @override
  String get noGoodMatchFound => 'No good match found';

  @override
  String get fix => 'Fix';

  @override
  String get fixMatch => 'Fix match';

  @override
  String get markedAsNoMatch => 'Marked as no match';

  @override
  String get nothingFoundTryOtherWords => 'Nothing found – try other words';

  @override
  String get listen => 'Listen';

  @override
  String get pasteAPlaylistAlbumOrLikes =>
      'Paste a playlist, album or likes link from Spotify, YouTube, SoundCloud, Apple Music or Deezer';

  @override
  String isTurnedOff(Object service) {
    return '$service is turned off';
  }

  @override
  String get notAvailable => 'not available';

  @override
  String get setUp => 'Set up';

  @override
  String reading(Object service) {
    return 'Reading $service…';
  }

  @override
  String get importAPlaylistFile => 'Import a playlist file';

  @override
  String get playlist => 'playlist';

  @override
  String get album2 => 'album';

  @override
  String get song => 'song';

  @override
  String get likes => 'likes';

  @override
  String get link => 'link';

  @override
  String get playlistAlbumAndLikesLinksWork =>
      'Playlist, album and likes links work';

  @override
  String get notALinkPrismCanRead => 'Not a link Prism can read';

  @override
  String needsToBeSetUpFirst(Object what, Object service) {
    return '$what · $service needs to be set up first';
  }

  @override
  String get fromYourClipboard => ' · from your clipboard';

  @override
  String get importPlaylists => 'Import playlists';

  @override
  String get bringYourPlaylistsFromSpotifyYoutube =>
      'Bring your playlists from Spotify, YouTube and other apps. Prism finds each song in your library first, then online, and shows how sure each match is.';

  @override
  String get pasteALink => 'Paste a link';

  @override
  String get clear => 'Clear';

  @override
  String get xImport => 'Import';

  @override
  String get orAFileCsvFromExportify =>
      'Or a file: CSV from Exportify or TuneMyMusic, JSON, M3U';

  @override
  String get chooseFile => 'Choose file';

  @override
  String get setUpServices => 'Set up services';

  @override
  String get fromYourAccounts => 'From your accounts';

  @override
  String get yourImports => 'Your imports';

  @override
  String loading(Object service) {
    return 'Loading $service…';
  }

  @override
  String get notConnectedSettingsOnlineServices =>
      'Not connected – Settings → Online services';

  @override
  String get likedVideos => 'Liked videos';

  @override
  String get likedSongs => 'Liked songs';

  @override
  String get readingLikes => 'Reading likes…';

  @override
  String get savedAlbums => 'Saved albums…';

  @override
  String get savedAlbums2 => 'Saved albums';

  @override
  String get playlists => 'Playlists…';

  @override
  String get playlists2 => 'Playlists';

  @override
  String xImport2(Object n) {
    return 'Import $n';
  }

  @override
  String get nothingHere => 'Nothing here';

  @override
  String matching(Object done, Object total) {
    return 'Matching $done / $total…';
  }

  @override
  String pausedLeft(Object n) {
    return 'Paused · $n left';
  }

  @override
  String stoppedLeftTapToResume(Object n) {
    return 'Stopped · $n left – tap to resume';
  }

  @override
  String ofMatchedReadyToSave(Object matched, Object total) {
    return '$matched of $total matched · review';
  }

  @override
  String ofMatchedSaved(Object matched, Object total) {
    return '$matched of $total matched · playlist ready';
  }

  @override
  String get thisImportThePlaylistStays => 'this import (the playlist stays)';

  @override
  String get deleteImport => 'Delete import';

  @override
  String get preview => 'Preview';

  @override
  String get onlyYourLibraryWillBeSearched =>
      'Only your library will be searched';

  @override
  String get turnOnYoutubePlaybackOrSoundcloud =>
      'Turn on YouTube playback or SoundCloud in Settings → Online services to also match songs you don\'t have.';

  @override
  String get sameSongTwiceInOneList =>
      'Same song twice in one list (also different \"remaster\" tags)';

  @override
  String get playlistName => 'Playlist name';

  @override
  String get importedBefore => 'Imported before';

  @override
  String ofMatchedImportingAgainMakesA(
    Object name,
    Object matched,
    Object total,
  ) {
    return '\"$name\" – $matched of $total matched. Importing again makes a new playlist.';
  }

  @override
  String duplicateOf(Object n) {
    return 'duplicate of #$n';
  }

  @override
  String get onlineServices => 'Online services';

  @override
  String get apiKeysFile => 'API keys file';

  @override
  String get keysAreReadOnlyFromThis =>
      'Keys are read only from this local file (never stored in the app or the repo). See README → Online services.';

  @override
  String get createFile => 'Create file';

  @override
  String templateAtFillInYourKeys(Object path) {
    return 'Template at $path – fill in your keys, then tap Reload.';
  }

  @override
  String get openFolder => 'Open folder';

  @override
  String get reload => 'Reload';

  @override
  String get configReloaded => 'Config reloaded';

  @override
  String get services => 'Services';

  @override
  String get offline => 'Offline';

  @override
  String get terms => 'Terms';

  @override
  String get importPlaylistsLikedSongsAndSaved =>
      'Search the catalog or import playlists, likes and albums.';

  @override
  String get searchPlaylistsPlaybackYoutubeYoutubeMusic =>
      'Search, playlists, playback (YouTube + YouTube Music links)';

  @override
  String get searchLikesAndPlaylistsPlaybackWhere =>
      'Search, likes and playlists, playback where allowed';

  @override
  String get importPublicPlaylistAlbumLinksNo =>
      'Import public playlist / album links (no login)';

  @override
  String get importPublicPlaylistAlbumLinksReads =>
      'Import public playlist / album links (reads the web page)';

  @override
  String finishTheLoginInYourBrowser(Object service) {
    return 'Finish the $service login in your browser…';
  }

  @override
  String get turnOnTheYoutubeExtractor => 'Turn on the YouTube extractor?';

  @override
  String get thisPlaysYoutubeAudioInsidePrism =>
      'This plays YouTube audio inside Prism, searches without an API key and can save offline copies. It uses an unofficial extractor, which YouTube\'s Terms of Service do not allow.\n\nUse it only for yourself, don\'t share saved files, and expect it to break sometimes.';

  @override
  String get cancel => 'Cancel';

  @override
  String get iUnderstandTurnOn => 'I understand, turn on';

  @override
  String needsSetup(Object msg) {
    return 'Needs setup: $msg';
  }

  @override
  String notWorking(Object msg) {
    return 'Not working: $msg';
  }

  @override
  String get ready => 'Ready';

  @override
  String redirectUriToRegister(Object uri) {
    return 'Redirect URI to register: $uri';
  }

  @override
  String get copy => 'Copy';

  @override
  String get youtubeExtractor => 'YouTube extractor';

  @override
  String get playbackOfflineCopiesSearchWithoutAn =>
      'Playback, offline copies, search without an API key';

  @override
  String get checking => 'Checking…';

  @override
  String get notConnected => 'Not connected';

  @override
  String get disconnect => 'Disconnect';

  @override
  String get connect => 'Connect';

  @override
  String get keepPlayedSongsOffline => 'Keep played songs offline';

  @override
  String get savesACopyOfYoutubeSongs =>
      'Caches tracks during playback. Older copies are removed when the cache fills. They stay separate from the local library.';

  @override
  String get cacheHint =>
      'Shown in Library → Songs while cached. Clearing the cache or running out of space can remove it.';

  @override
  String get cacheReady => 'Saved offline in Library → Songs';

  @override
  String get cacheFailed =>
      'Could not save an offline copy. Retry from the track menu.';

  @override
  String get cacheWaiting => 'In queue';

  @override
  String get cacheFailures => 'Not saved';

  @override
  String get linkLocal => 'Find local copies';

  @override
  String get linkLocalDone => 'Linked to files';

  @override
  String get needsTheYoutubeExtractor => 'Needs the YouTube extractor';

  @override
  String offlineCopiesMbOfGb(Object mb, Object gb) {
    return 'Offline copies: $mb MB of $gb GB';
  }

  @override
  String gb(Object gb) {
    return '$gb GB';
  }

  @override
  String get personalUseOnly => 'Personal use only';

  @override
  String deezer(Object msg) {
    return 'Deezer: $msg';
  }

  @override
  String get couldNotOpenThisDeezerShort =>
      'Could not open this Deezer short link.';

  @override
  String get deezerPlaylist => 'Deezer playlist';

  @override
  String get openThisLink => 'open this link';

  @override
  String get couldNotReadSongsFromThis =>
      'Could not read songs from this Apple Music page (private playlist, or Apple changed the page). Use a TuneMyMusic CSV export instead.';

  @override
  String get appleMusicPlaylist => 'Apple Music playlist';

  @override
  String canNot(Object service, Object what) {
    return '$service can not $what.';
  }

  @override
  String get logIn => 'log in';

  @override
  String get listYourPlaylists => 'list your playlists';

  @override
  String get listSavedAlbums => 'list saved albums';

  @override
  String get readLikedSongs => 'read liked songs';

  @override
  String get openPlaylists => 'open playlists';

  @override
  String get openLinks => 'open links';

  @override
  String get playAudio => 'play audio';

  @override
  String get saveSongsOffline => 'save songs offline';

  @override
  String get soundcloudLogInOrAddThe =>
      'SoundCloud: log in, or add the app\'s client secret to the config file for search without login.';

  @override
  String get soundcloudUser => 'SoundCloud user';

  @override
  String get connected => 'Connected';

  @override
  String get playlist2 => 'Playlist';

  @override
  String get likesSoundcloud => 'Likes (SoundCloud)';

  @override
  String get soundcloudPlaylist => 'SoundCloud playlist';

  @override
  String likesOf(Object user) {
    return 'Likes of $user';
  }

  @override
  String get theUploaderDoesNotAllowStreaming =>
      'The uploader does not allow streaming this SoundCloud track outside SoundCloud.';

  @override
  String get spotifyUser => 'Spotify user';

  @override
  String get likedSongsSpotify => 'Liked Songs (Spotify)';

  @override
  String get openTheSpotifyLinkInA =>
      'Open the spotify.link in a browser and paste the full open.spotify.com link.';

  @override
  String get spotifyPlaylist => 'Spotify playlist';

  @override
  String get spotifyOnlyLetsSmallDevelopmentMode =>
      'Spotify could not open this playlist. Check visibility and app access, or import your CSV from Exportify or TuneMyMusic.';

  @override
  String get youtubeDataApiOfficial2 => 'YouTube Data API (official)';

  @override
  String get youtubePlaylist => 'YouTube playlist';

  @override
  String get youtubeExplodeUnofficial => 'youtube_explode (unofficial)';

  @override
  String get youtubeAsksToSlowDownToo =>
      'YouTube asks to slow down (too many searches from this connection). Wait a while, then resume.';

  @override
  String get youtubeAgeRestricted =>
      'YouTube won\'t play this video without a signed-in account: it is age-restricted.';

  @override
  String get youtubeDidNotAnswerInTime => 'YouTube did not answer in time.';

  @override
  String thisYoutubeVideoIsUnavailableRemoved(Object e) {
    return 'This YouTube video is unavailable (removed, private or region-locked). $e';
  }

  @override
  String youtubeExtractorFailedYoutubeMayHave(Object e) {
    return 'YouTube extractor failed – YouTube may have changed. $e';
  }

  @override
  String notAValidYoutubeId(Object e) {
    return 'Not a valid YouTube id: $e';
  }

  @override
  String get noAudioStreamForThisVideo => 'No audio stream for this video.';

  @override
  String canNotStreamAudio(Object name) {
    return '$name can not stream audio';
  }

  @override
  String canNotDownloadAudio(Object name) {
    return '$name can not download audio';
  }

  @override
  String get addAYoutubeDataApiKey =>
      'Add a YouTube Data API key to the config file, or turn on the YouTube extractor.';

  @override
  String get searchAndImportWorkPlaybackNeeds =>
      'Search and import work. Playback needs the YouTube extractor (personal use only).';

  @override
  String get googleAccount => 'Google account';

  @override
  String get logInNoGoogleOauthClient =>
      'log in (no Google OAuth client id in the config file)';

  @override
  String get listYourPlaylistsWithoutAGoogle =>
      'list your playlists without a Google login';

  @override
  String get readLikedVideosWithoutAGoogle =>
      'read liked videos without a Google login';

  @override
  String get likedVideosYoutube => 'Liked videos (YouTube)';

  @override
  String get openThisKindOfLink => 'open this kind of link';

  @override
  String get youtubePlaybackIsOffTurnOn =>
      'YouTube playback is off. Turn on \"YouTube extractor\" in Settings → Online services (personal use only).';

  @override
  String get saveSongsOfflineWithoutTheExtractor =>
      'save songs offline without the extractor';

  @override
  String get waveform => 'Waveform';

  @override
  String get barsWithABrightTrailBehind =>
      'Bars with a bright trail behind the playhead';

  @override
  String get ribbon => 'Ribbon';

  @override
  String get aLineThatWavesWhileThe =>
      'A line that waves while the song plays and flattens on pause';

  @override
  String get ledBlocks => 'LED blocks';

  @override
  String get aHiFiMeterMadeOf =>
      'A hi-fi meter made of small blocks, with a lit column at the playhead';

  @override
  String get tuner => 'Tuner';

  @override
  String get aRadioDialWithANeedle =>
      'A radio dial with a needle, the scale swells around it';

  @override
  String get liveSpectrum => 'Live spectrum';

  @override
  String get theWholeBarIsASpectrum =>
      'The whole bar is a spectrum analyser, it always moves';

  @override
  String get fullScreen => 'Full screen';

  @override
  String get endOfSong => 'End of song';

  @override
  String get x1Min => '< 1 min';

  @override
  String get normal => 'Normal';

  @override
  String get sleepTimer => 'Sleep timer';

  @override
  String get speedPitch => 'Speed & pitch';

  @override
  String get aBLoop => 'A-B loop';

  @override
  String get setB => 'Set B';

  @override
  String get listenTogether => 'Listen together';

  @override
  String get miniPlayer => 'Mini player';

  @override
  String get leaveFullScreenF11 => 'Leave full screen (F11)';

  @override
  String get fullScreenF11 => 'Full screen (F11)';

  @override
  String get next => 'Next';

  @override
  String get upNext => 'Up next';

  @override
  String get close => 'Close';

  @override
  String get nowPlaying => 'Now playing';

  @override
  String get editThisSong => 'Edit this song';

  @override
  String get queue => 'Queue';

  @override
  String get lyrics => 'Lyrics';

  @override
  String get visualizer => 'Visualizer';

  @override
  String get expand => 'Expand';

  @override
  String get unmute => 'Unmute';

  @override
  String mute(Object v) {
    return 'Mute ($v %)';
  }

  @override
  String get queueIsEmpty => 'Queue is empty';

  @override
  String get stopsAfterThisSong => 'Stops after this song';

  @override
  String stopsIn(Object t) {
    return 'Stops in $t';
  }

  @override
  String get musicFadesOutAndPauses => 'Music fades out and pauses';

  @override
  String get turnOff => 'Turn off';

  @override
  String loopingTapToClear(Object a, Object b) {
    return 'Looping $a–$b (tap to clear)';
  }

  @override
  String get tapAgainToSetB => 'Tap again to set B';

  @override
  String get aBLoopTapToSet => 'A-B loop: tap to set A';

  @override
  String xPitchKept(Object v) {
    return '${v}x  (pitch kept)';
  }

  @override
  String get pitch => 'Pitch';

  @override
  String semitonesSpeedKept(Object sign, Object v) {
    return '$sign$v semitones  (speed kept)';
  }

  @override
  String get reset2 => 'Reset';

  @override
  String get shuffleOn => 'Shuffle on';

  @override
  String get shuffleOff => 'Shuffle off';

  @override
  String get previous => 'Previous';

  @override
  String get repeatOff => 'Repeat off';

  @override
  String get repeatAll => 'Repeat all';

  @override
  String get repeatOne => 'Repeat one';

  @override
  String get newPlaylist => 'New playlist';

  @override
  String get favorites => 'Favorites';

  @override
  String get yourListeningStats => 'Your listening stats';

  @override
  String get topSongsArtistsAndStreaks => 'Top songs, artists and streaks';

  @override
  String get fromSpotifyYoutubeSoundcloudDeezerApple =>
      'From a link or a file. Spotify, YouTube, SoundCloud, Yandex Music, Apple Music, Deezer';

  @override
  String get smartPlaylists => 'Smart playlists';

  @override
  String get xNew => 'New';

  @override
  String get renamePlaylist => 'Rename playlist';

  @override
  String get rename => 'Rename';

  @override
  String get delete => 'Delete';

  @override
  String get save => 'Save';

  @override
  String delete2(Object what) {
    return 'Delete $what?';
  }

  @override
  String get thisCannotBeUndone => 'This cannot be undone.';

  @override
  String get addToPlaylist2 => 'Add to playlist';

  @override
  String get newPlaylist2 => 'New playlist…';

  @override
  String get addedToPlaylist => 'Added to playlist';

  @override
  String get deletePlaylist => 'Delete playlist';

  @override
  String get emptyPlaylistLongPressASong =>
      'Empty playlist.\nLong-press a song → \"Add to playlist\".';

  @override
  String get hue => 'Hue';

  @override
  String get saturation => 'Saturation';

  @override
  String get lightness => 'Lightness';

  @override
  String get noLyricsPlain =>
      'No lyrics found.\nPut a .lrc file with the same name next to the song.';

  @override
  String get noLyricsHint =>
      'No lyrics found.\nPut a .lrc file with the same name next to the song, or turn on online lyrics in Settings.';

  @override
  String get playback => 'Playback';

  @override
  String get appearance => 'Appearance';

  @override
  String get onlineImport => 'Online & import';

  @override
  String get windows => 'Windows';

  @override
  String get backup => 'Backup';

  @override
  String get about => 'About';

  @override
  String crossfadeN(Object s) {
    return 'Crossfade $s s';
  }

  @override
  String get gapless => 'Gapless';

  @override
  String get eqOn => 'EQ on';

  @override
  String get eqOff => 'EQ off';

  @override
  String get importPlaylistsAccountsOfflineCopies =>
      'Import playlists, accounts, offline copies';

  @override
  String get anywhere => 'Anywhere';

  @override
  String get sameWiFiOnly => 'Same Wi-Fi only';

  @override
  String get closesToTheTray => 'Closes to the tray';

  @override
  String get saveOrRestoreEverythingInOne =>
      'Save or restore everything in one file';

  @override
  String get musicFolders => 'Music folders';

  @override
  String get removeFolder => 'Remove folder';

  @override
  String get addFolder => 'Add folder';

  @override
  String get rescanLibrary => 'Rescan library';

  @override
  String get autoUpdateMusicFolders => 'Automatically update music folders';

  @override
  String get rescanMusicFolder => 'Refresh folder';

  @override
  String get scanFolderFailed => 'Could not refresh the folder';

  @override
  String lastScanNewChangedRemovedIn(
    Object added,
    Object updated,
    Object removed,
    Object s,
  ) {
    return 'Last scan: $added new, $updated changed, $removed removed in $s s';
  }

  @override
  String get onlyNewOrChangedFilesAre =>
      'Only new or changed files are read again';

  @override
  String get findDuplicates => 'Find duplicates';

  @override
  String get theSameSongInSeveralFiles => 'The same song in several files';

  @override
  String get sound => 'Sound';

  @override
  String get crossfade => 'Crossfade';

  @override
  String get smoothTransitions => 'Smooth transitions';

  @override
  String get crossfadeDuration => 'Crossfade duration';

  @override
  String get blendTheEndOfASong => 'Blend the end of a song into the next one';

  @override
  String get offGapless => 'Off, gapless';

  @override
  String get sendsOnlyTitleArtistAlbumAnd =>
      'Sends only title, artist, album and length to lrclib.net. Local .lrc files always work.';

  @override
  String get findLyricsOnline => 'Find lyrics online';

  @override
  String get theme => 'Theme';

  @override
  String get reduceMotion => 'Reduce motion';

  @override
  String get turnsOffDecorativeAnimations => 'Turns off decorative animations';

  @override
  String get seekBar => 'Seek bar';

  @override
  String get rightClickTheSeekBarTo =>
      'Right-click the seek bar to switch any time.';

  @override
  String get movesWithTheMusic => 'Moves with the music';

  @override
  String get everyStyleReactsToTheSong =>
      'Every style reacts to the song. Analyses each song once, the first time it plays';

  @override
  String get fromALinkAFileOr => 'From a link, a file or your accounts';

  @override
  String get spotifyYoutubeSoundcloudDeezerAppleMusic =>
      'Spotify, YouTube, SoundCloud, Deezer, Apple Music';

  @override
  String get sessionsOnTheSameWiFi =>
      'Sessions on the same Wi-Fi connect directly and show up in a list. Over the internet, messages go through a free public server (HiveMQ, EMQX or Mosquitto): song names, length and position, scrambled with the session code. Never any audio.';

  @override
  String get sessionsOverTheInternet => 'Sessions over the internet';

  @override
  String get offSameWiFiOnlyNothing => 'When off, use the same Wi-Fi network.';

  @override
  String get yourNameInASession => 'Your name in a session';

  @override
  String get theNameOfThisDevice => 'The name of this device';

  @override
  String get ownServerOptional => 'Own server (optional)';

  @override
  String get ifYouWouldRatherNotUse =>
      'If you would rather not use the public server: someone runs \"dart run tool/relay.dart\" on a reachable computer and everyone enters its address here.';

  @override
  String get closeToTray => 'Close to tray';

  @override
  String get keepPlayingInTheTrayWhen =>
      'Keep playing in the tray when the window is closed';

  @override
  String get settingsEqThemesPlaylistsFavoritesSmart =>
      'Settings, EQ, themes, playlists, favorites, smart playlists and edits. Songs are matched by path or by title and artist, so a backup also works on another device.';

  @override
  String get backUpToAFile => 'Back up to a file';

  @override
  String get restoreFromAFile => 'Restore from a file';

  @override
  String get aMusicPlayerForYourOwn =>
      'A music player for your own songs, made for me and a few friends. Windows and Android.';

  @override
  String lookingOfSongsFound(Object done, Object total, Object found) {
    return 'Looking… $done of $total songs, found $found';
  }

  @override
  String get nothingFoundYet => 'Nothing found yet';

  @override
  String get missingInfo => 'Missing info';

  @override
  String get sendsOnlyTitleAndArtistTo =>
      'Sends only title and artist to Apple\'s and Deezer\'s public search. Your files are never changed and your own tags are never replaced. A song without tags only gets info when its file name clearly matches.';

  @override
  String get findCoversAndArtistsOnline => 'Find covers and artists online';

  @override
  String get lookAgain => 'Look again';

  @override
  String get forSongsThatGotNothingSo => 'For songs that got nothing so far';

  @override
  String get undoEverythingFound => 'Undo everything found';

  @override
  String get backToWhatYourFilesSay => 'Back to what your files say';

  @override
  String get loudness => 'Loudness';

  @override
  String get usesReplaygainTagsOrMeasuresSongs =>
      'Uses ReplayGain tags, or measures songs with FFmpeg (EBU R128, −18 LUFS).';

  @override
  String get evenOutLoudness => 'Even out loudness';

  @override
  String get song2 => 'Song';

  @override
  String get measureSongsAutomatically => 'Measure songs automatically';

  @override
  String get whenASongWithoutReplaygainTags =>
      'When a song without ReplayGain tags starts playing';

  @override
  String get measureTheWholeLibrary => 'Measure the whole library';

  @override
  String measuringOf(Object done, Object total) {
    return 'Measuring $done of $total';
  }

  @override
  String get ffmpegIsMissingOnThisDevice => 'FFmpeg is missing on this device';

  @override
  String get stop => 'Stop';

  @override
  String get exportTheme => 'Export theme';

  @override
  String get themeExported => 'Theme exported';

  @override
  String get importTheme => 'Import theme';

  @override
  String imported(Object name) {
    return 'Imported \"$name\"';
  }

  @override
  String couldNotImport(Object e) {
    return 'Could not import: $e';
  }

  @override
  String get saveAs => 'Save as…';

  @override
  String get saveThemeAs => 'Save theme as';

  @override
  String get myTheme => 'My theme';

  @override
  String saved(Object name) {
    return 'Saved \"$name\"';
  }

  @override
  String get presets => 'Presets';

  @override
  String get mode => 'Mode';

  @override
  String get auto => 'Auto';

  @override
  String get light => 'Light';

  @override
  String get dark => 'Dark';

  @override
  String get blackWhite => 'Black & white';

  @override
  String get greysOnlyCoversStayInColor => 'Greys only, covers stay in color';

  @override
  String get colorsFromAlbumArt => 'Colors from album art';

  @override
  String get primaryColorFollowsTheCurrentCover =>
      'Primary color follows the current cover';

  @override
  String get primary => 'Primary';

  @override
  String get accent => 'Accent';

  @override
  String get shapeSurfaces => 'Shape & surfaces';

  @override
  String get cornerRadius => 'Corner radius';

  @override
  String px(Object v) {
    return '$v px';
  }

  @override
  String get glassBlur => 'Glass / blur';

  @override
  String get textMotion => 'Text & motion';

  @override
  String get font => 'Font';

  @override
  String get system => 'System';

  @override
  String get animationSpeed => 'Animation speed';

  @override
  String fastX(Object v) {
    return 'Fast (${v}x)';
  }

  @override
  String slowX(Object v) {
    return 'Slow (${v}x)';
  }

  @override
  String normalX(Object v) {
    return 'Normal (${v}x)';
  }

  @override
  String get themeName => 'Theme name';

  @override
  String longPressToDelete(Object name) {
    return '$name (long-press to delete)';
  }

  @override
  String get previewSong => 'Preview song';

  @override
  String glassPanelPx(Object r) {
    return 'Glass panel · $r px';
  }

  @override
  String get search => 'Search';

  @override
  String get stats => 'Stats';

  @override
  String code(Object code) {
    return 'Code $code';
  }

  @override
  String xWith(Object name) {
    return 'With $name';
  }

  @override
  String get aFriend => 'a friend';

  @override
  String get rightClickNextBackground => 'Right-click: next background';

  @override
  String get week => 'Week';

  @override
  String get month => 'Month';

  @override
  String get year => 'Year';

  @override
  String get allTime => 'All time';

  @override
  String get morning => 'Morning';

  @override
  String get x5To12 => '5 to 12';

  @override
  String get afternoon => 'Afternoon';

  @override
  String get x12To18 => '12 to 18';

  @override
  String get evening => 'Evening';

  @override
  String get x18To23 => '18 to 23';

  @override
  String get night => 'Night';

  @override
  String get x23To5 => '23 to 5';

  @override
  String get mostPlayed => 'Most played';

  @override
  String get forgottenGems => 'Forgotten gems';

  @override
  String get smartPlaylistNotFound => 'Smart playlist not found';

  @override
  String get editRules => 'Edit rules';

  @override
  String get allSongs => 'all songs';

  @override
  String playedNPlus(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'played $count+ times',
      one: 'played $count+ time',
    );
    return '$_temp0';
  }

  @override
  String inDays(Object days) {
    return 'in $days days';
  }

  @override
  String addedInTheLastDays(Object days) {
    return 'added in the last $days days';
  }

  @override
  String genre(Object genre) {
    return 'genre \"$genre\"';
  }

  @override
  String year2(Object from, Object to) {
    return 'year $from–$to';
  }

  @override
  String notPlayedForDays(Object days) {
    return 'not played for $days days';
  }

  @override
  String get mySmartPlaylist => 'My smart playlist';

  @override
  String get minPlays => 'min plays';

  @override
  String get inDays2 => 'in days';

  @override
  String get genre2 => 'Genre';

  @override
  String get notPlayedFor => 'Not played for';

  @override
  String get editSmartPlaylist => 'Edit smart playlist';

  @override
  String get newSmartPlaylist => 'New smart playlist';

  @override
  String get name => 'Name';

  @override
  String get songsThatMatchAllRules => 'Songs that match all rules:';

  @override
  String get addRule => 'Add rule';

  @override
  String get sortBy => 'Sort by  ';

  @override
  String get random => 'Random';

  @override
  String get maxSongs => 'max songs';

  @override
  String get smartPlaylist => 'Smart playlist';

  @override
  String get justNow => 'just now';

  @override
  String minAgo(Object m) {
    return '$m min ago';
  }

  @override
  String hAgo(Object h) {
    return '$h h ago';
  }

  @override
  String vsBefore(Object sign, Object pct) {
    return '$sign$pct % vs before';
  }

  @override
  String get atAGlance => 'At a glance';

  @override
  String get listeningTime => 'Listening time';

  @override
  String get plays => 'Plays';

  @override
  String get differentSongs => 'Different songs';

  @override
  String playedOnlyOnce(Object n) {
    return '$n played only once';
  }

  @override
  String get newToYou => 'New to you';

  @override
  String get daysWithMusic => 'Days with music';

  @override
  String aboutADay(Object t) {
    return '$t per day';
  }

  @override
  String get currentStreak => 'Current streak';

  @override
  String best(Object n) {
    return 'best: $n';
  }

  @override
  String get sessions => 'Sessions';

  @override
  String aboutEach(Object t) {
    return 'about $t each';
  }

  @override
  String get youHearOfASong => 'You hear of a song';

  @override
  String get onAverage => 'on average';

  @override
  String get minutesPerDay => 'Minutes per day';

  @override
  String get minutesPerMonth => 'Minutes per month';

  @override
  String min(Object when, Object m) {
    return '$when · $m min';
  }

  @override
  String get yourWeek => 'Your week';

  @override
  String get darkerMeansMoreMinutesHoverFor =>
      'Darker means more minutes. Hover for the numbers.';

  @override
  String get last6Months => 'Last 6 months';

  @override
  String get timeOfDay => 'Time of day';

  @override
  String ofYourListeningIsOnWeekends(Object pct) {
    return '$pct % of your listening is on weekends';
  }

  @override
  String get musicByDecade => 'Music by decade';

  @override
  String get songsNeedAYearTagFor => 'Songs need a year tag for this';

  @override
  String get howOldIsWhatYouPlay => 'How old is what you play?';

  @override
  String get records => 'Records';

  @override
  String get longestSession => 'Longest session';

  @override
  String nSongsOnDate(int count, Object date) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count songs, $date',
      one: '$count song, $date',
    );
    return '$_temp0';
  }

  @override
  String get biggestDay => 'Biggest day';

  @override
  String onRepeat(Object title) {
    return 'On repeat: $title';
  }

  @override
  String xOn2(Object date) {
    return 'on $date';
  }

  @override
  String loyalTo(Object artist) {
    return 'Loyal to $artist';
  }

  @override
  String get ofYourPlays => 'of your plays';

  @override
  String get topSongs => 'Top songs';

  @override
  String get topArtists => 'Top artists';

  @override
  String get topAlbums => 'Top albums';

  @override
  String get topGenres => 'Top genres';

  @override
  String get nothingHereYet => 'Nothing here yet';

  @override
  String get totalLength => 'Total length';

  @override
  String daysNonstop(Object d) {
    return '$d days nonstop';
  }

  @override
  String get averageSong => 'Average song';

  @override
  String get neverPlayed => 'Never played';

  @override
  String get withACover => 'With a cover';

  @override
  String fullyTagged(Object n) {
    return '$n fully tagged';
  }

  @override
  String get extremes => 'Extremes';

  @override
  String longest(Object title) {
    return 'Longest: $title';
  }

  @override
  String shortest(Object title) {
    return 'Shortest: $title';
  }

  @override
  String get fileTypes => 'File types';

  @override
  String get genres => 'Genres';

  @override
  String get decades => 'Decades';

  @override
  String get noListensYetInThisPeriod =>
      'No listens yet in this period.\nA song counts after 30 seconds, or half of it if it is short.';

  @override
  String get yourListening => 'Your listening';

  @override
  String get overview => 'Overview';

  @override
  String get xTop => 'Top';

  @override
  String get history => 'History';

  @override
  String get wrapped => 'Wrapped';

  @override
  String get aMorningListener => 'a morning listener';

  @override
  String get anAfternoonListener => 'an afternoon listener';

  @override
  String get anEveningListener => 'an evening listener';

  @override
  String get aNightOwl => 'a night owl';

  @override
  String get thisWeekYouListenedFor => 'This week you listened for';

  @override
  String get thisMonthYouListenedFor => 'This month you listened for';

  @override
  String get thisYearYouListenedFor => 'This year you listened for';

  @override
  String get inTotalYouListenedFor => 'In total you listened for';

  @override
  String nDifferentSongs(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count different songs',
      one: '$count different song',
    );
    return '$_temp0';
  }

  @override
  String youAreMostPlaysAround00(Object who, Object hour) {
    return 'You are $who – most plays around $hour:00';
  }

  @override
  String get longestListeningStreak => 'Longest listening streak';

  @override
  String get daysInARow => 'days in a row';

  @override
  String get daysInARowWithAt => 'Days in a row with at least one song';

  @override
  String get yourTopSong => 'Your top song';

  @override
  String get whenYouListen => 'When you listen';

  @override
  String get someone => 'Someone';

  @override
  String get starting => 'Starting…';

  @override
  String get couldNotStartCheckYourNetwork =>
      'Could not start. Check your network connection.';

  @override
  String get waitingForFriends => 'Waiting for friends…';

  @override
  String get friend => 'Friend';

  @override
  String get listeningTogether => 'Listening together';

  @override
  String get thatCodeDoesNotLookRight => 'That code does not look right';

  @override
  String lookingFor(Object room) {
    return 'Looking for $room…';
  }

  @override
  String get onlineSessionsAreOffSettingsListen =>
      'Online sessions are off (Settings → Listen together)';

  @override
  String noSessionWithTheCodeCheck(Object room) {
    return 'No session with the code $room. Check the code, the host must keep Prism open.';
  }

  @override
  String get followingTheHost => 'Following the host';

  @override
  String get reconnecting => 'Reconnecting…';

  @override
  String get theHostIsGone => 'The host is gone';

  @override
  String get waitingForTheHost => 'Waiting for the host…';

  @override
  String get theHostEndedTheSession => 'The host ended the session';

  @override
  String get lookingForTheSongOnline => 'Looking for the song online…';

  @override
  String get theHostIsPlayingASong =>
      'The host is playing a song you don\'t have';

  @override
  String get everyonePlaysTheSameSongAt =>
      'Everyone plays the same song at the same moment.';

  @override
  String get sendThisCodeToYourFriends => 'Send this code to your friends';

  @override
  String get copied => 'Copied';

  @override
  String get worksFromAnywhere => 'Works from anywhere.';

  @override
  String get worksOnThisWiFiOnly => 'Works on this Wi-Fi only.';

  @override
  String get endSession => 'End session';

  @override
  String session(Object code) {
    return 'Session $code';
  }

  @override
  String missing(Object song) {
    return 'Missing: $song';
  }

  @override
  String get addTheSongToYourLibrary =>
      'Add the song to your library, or turn on YouTube or SoundCloud in Settings → Online & import.';

  @override
  String get justYouAndTheHost => 'Just you and the host';

  @override
  String get leave => 'Leave';

  @override
  String get friendSCode => 'Friend\'s code';

  @override
  String get join => 'Join';

  @override
  String get startASession => 'Start a session';

  @override
  String get eachPersonPlaysTheSongFrom =>
      'Each person plays the song from their own library. A song someone doesn\'t have plays from YouTube, the same upload for everyone, when YouTube playback is on. Song names pass through a free public server, scrambled with the code; you can turn that off in Settings → Listen together.';

  @override
  String get onThisNetwork => 'On this network';

  @override
  String backupSummary(
    Object playlists,
    Object playlistSongs,
    Object favorites,
    Object themes,
    Object smart,
    Object edits,
  ) {
    return '$playlists playlists ($playlistSongs songs), $favorites favorites, $themes themes, $smart smart playlists, $edits edits';
  }

  @override
  String get notAPrismBackupInvalidJson => 'Not a Prism backup (invalid JSON)';

  @override
  String get notAPrismBackup => 'Not a Prism backup';

  @override
  String get backupIsFromANewerPrism => 'Backup is from a newer Prism version';

  @override
  String restored(Object name) {
    return '$name (restored)';
  }

  @override
  String writingTagsIsNotSupportedFor(Object ext) {
    return 'Writing tags is not supported for $ext files';
  }

  @override
  String couldNotWriteTags(Object e) {
    return 'Could not write tags: $e';
  }

  @override
  String get songsWithThisLine => 'Songs with this line';

  @override
  String get songsWithThisLineOnline => 'On YouTube Music';

  @override
  String get lyricsForWholeLibrary => 'Lyrics for the whole library';

  @override
  String get lyricsForLibraryNeedsOnline =>
      'Turn on \"Find lyrics online\" first';

  @override
  String savingLyricsProgress(int done, int total, int found) {
    return 'Saving lyrics: $done of $total, found $found';
  }

  @override
  String lyricsSavedForSongs(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Lyrics saved for $count songs',
      one: 'Lyrics saved for $count song',
      zero:
          'Saves lyrics in the background, so Search finds any song by a line',
    );
    return '$_temp0';
  }

  @override
  String get tagFileBusy =>
      'The file is busy (another app or the player is holding it). Close it there or play another song, then save again.';

  @override
  String get tagsDidNotStickFileRestored =>
      'Tags did not stick (file restored)';

  @override
  String get duplicateFinder => 'Duplicate finder';

  @override
  String get noDuplicatesFound => 'No duplicates found';

  @override
  String get removeFromLibrary => 'Remove from library';

  @override
  String get deleteFile => 'Delete file…';

  @override
  String mb(Object mb) {
    return '$mb MB';
  }

  @override
  String get chooseCoverImage => 'Choose cover image';

  @override
  String get tagsSavedABackupOfThe =>
      'Tags saved (a backup of the original was kept)';

  @override
  String get editTags2 => 'Edit tags';

  @override
  String get changeCover => 'Change cover…';

  @override
  String get removeCover => 'Remove cover';

  @override
  String get track => 'Track';

  @override
  String get thisFormatOggCanOnlyBe =>
      'This format (OGG) can only be read, not edited.';

  @override
  String get saveToFile => 'Save to file';

  @override
  String get savePrismBackup => 'Save Prism backup';

  @override
  String get backupSaved => 'Backup saved';

  @override
  String backupFailed(Object e) {
    return 'Backup failed: $e';
  }

  @override
  String get restorePrismBackup => 'Restore Prism backup';

  @override
  String restored2(Object report) {
    return 'Restored: $report';
  }

  @override
  String restoreFailed(Object e) {
    return 'Restore failed: $e';
  }

  @override
  String get theVisualizerWorksWithSongsFrom =>
      'The visualizer works with songs from your library';

  @override
  String get analysingTheSong => 'Analysing the song';

  @override
  String get couldNotAnalyseThisSong => 'Could not analyse this song';

  @override
  String get theVisualizerNeedsFfmpegWhichIs =>
      'The visualizer needs FFmpeg, which is missing on this device';

  @override
  String get low => 'Low';

  @override
  String thisDeviceSEqualizerHasBands(Object n, Object freqs, Object db) {
    return 'This device\'s Equalizer has $n bands ($freqs Hz, ±$db dB); the 10-band curve is sampled at those frequencies.Bass boost uses the system BassBoost effect; its exact curve depends on the phone.Some phones (or other EQ apps like Wavelet) can override or block audio effects.';
  }

  @override
  String get changingEqBandsRebuildsTheLibmpv =>
      'Changing EQ bands rebuilds the libmpv filter chain; fast slider drags are smoothed, but a very short click is possible.';

  @override
  String get livePitchShiftUsesResamplingTime =>
      'Live pitch shift uses resampling + time-stretch (WSOLA); exports use rubberband, which sounds a bit cleaner.';

  @override
  String get unknownSong => 'Unknown song';

  @override
  String paused(Object who) {
    return 'Paused · $who';
  }

  @override
  String get playingInPrism => 'Playing in Prism';

  @override
  String get paused2 => 'Paused';

  @override
  String get openInAppleMusic => 'Open in Apple Music';

  @override
  String get openOnDeezer => 'Open on Deezer';

  @override
  String get thisDevice => 'This device';

  @override
  String couldNotRead(Object path, Object e) {
    return 'Could not read $path: $e';
  }

  @override
  String get topLevelMustBeAnObject => 'top level must be an object';

  @override
  String noSongsFoundIn(Object file) {
    return 'No songs found in $file.';
  }

  @override
  String get theCsvFileHasNoSong => 'The CSV file has no song rows.';

  @override
  String get couldNotFindATitleColumn =>
      'Could not find a title column. Expected a header like \"Track name\" or \"Title\".';

  @override
  String notValidJson(Object e) {
    return 'Not valid JSON: $e';
  }

  @override
  String get unknownJsonLayout => 'Unknown JSON layout.';

  @override
  String get couldNotFindASongList =>
      'Could not find a song list in the JSON (expected \"tracks\", \"items\" or \"playlists\").';

  @override
  String onlineServicesUnavailable(Object e) {
    return 'Online services unavailable: $e';
  }

  @override
  String get dragOnTheWaveformToSelect =>
      'Drag on the waveform to select a part first';

  @override
  String get saveAsNewTrack => 'Save as new track';

  @override
  String get exportToFile => 'Export to file';

  @override
  String savedAndAddedToYourLibrary(Object path) {
    return 'Saved and added to your library:\n$path';
  }

  @override
  String get exportEdit => 'Export edit';

  @override
  String get exported => 'Exported';

  @override
  String exportFailed(Object e) {
    return 'Export failed: $e';
  }

  @override
  String get editor => 'Editor';

  @override
  String get readingWaveform => 'Reading waveform…';

  @override
  String get undoCtrlZ => 'Undo (Ctrl+Z)';

  @override
  String get redoCtrlY => 'Redo (Ctrl+Y)';

  @override
  String get saveExport => 'Save / export';

  @override
  String get saveAsNewTrack2 => 'Save as new track…';

  @override
  String get exportToFile2 => 'Export to file…';

  @override
  String get playThisEditInThePlayer => 'Play this edit in the player';

  @override
  String get livePresetTheOriginalFileIs =>
      'Live preset – the original file is never changed';

  @override
  String editedOriginal(Object a, Object b) {
    return 'Edited $a  ·  original $b';
  }

  @override
  String selection(Object a, Object b) {
    return 'Selection $a – $b';
  }

  @override
  String get xEdit3 => 'Edit';

  @override
  String get splitAtCursor => 'Split at cursor';

  @override
  String get cut => 'Cut';

  @override
  String get trimToSelection => 'Trim to selection';

  @override
  String get speed2 => 'Speed…';

  @override
  String get speedPitchKept => 'Speed (pitch kept)';

  @override
  String get pitch2 => 'Pitch…';

  @override
  String get pitchSpeedKept => 'Pitch (speed kept)';

  @override
  String get volume => 'Volume…';

  @override
  String get volumeOfSelection => 'Volume of selection';

  @override
  String get fadeIn => 'Fade in…';

  @override
  String get fadeIn2 => 'Fade in';

  @override
  String get fadeOut => 'Fade out…';

  @override
  String get fadeOut2 => 'Fade out';

  @override
  String get pausePreview => 'Pause preview';

  @override
  String get playPreview => 'Play preview';

  @override
  String get aOriginal => 'A  original';

  @override
  String get bEdited => 'B  edited';

  @override
  String get apply => 'Apply';

  @override
  String get dragToSelectTapToMove =>
      'Drag to select · tap to move the cursor · pinch or Ctrl+wheel to zoom · wheel to scroll · Space = play, Del = cut, Ctrl+Z / Ctrl+Y = undo / redo';

  @override
  String get keysLocalOnly =>
      'Keys are read only from this local file (never stored in the app or the repo). See README → Online services.';

  @override
  String boostMayClip(Object db) {
    return 'Boost of $db dB may clip – lower the preamp. ';
  }

  @override
  String get limiterNote => '(A limiter catches peaks on Windows.)';

  @override
  String editedVsOriginal(Object a, Object b) {
    return 'Edited $a  ·  original $b';
  }

  @override
  String oauthConnected(Object service) {
    return 'Connected to $service';
  }

  @override
  String get oauthFailed => 'Login failed';

  @override
  String get oauthCloseTab => 'You can close this tab and go back to Prism.';

  @override
  String get oauthWrongState => 'Wrong state';

  @override
  String decade(Object year) {
    return '${year}s';
  }

  @override
  String connectedAsWithDetail(Object name, Object detail) {
    return 'Connected as $name ($detail)';
  }

  @override
  String get langSystem => 'System language';

  @override
  String get langTitle => 'Language';

  @override
  String get langEnglish => 'English';

  @override
  String get langRussian => 'Русский';

  @override
  String get smartMostPlayed => 'Most played';

  @override
  String get smartRecentlyAdded => 'Recently added';

  @override
  String get smartForgottenGems => 'Forgotten gems';

  @override
  String get eqPresetFlat => 'Flat';

  @override
  String get eqPresetCustom => 'Custom';

  @override
  String get eqPresetBassBoost => 'Bass Boost';

  @override
  String get eqPresetVocal => 'Vocal';

  @override
  String get eqPresetTreble => 'Treble';

  @override
  String get eqPresetRock => 'Rock';

  @override
  String get eqPresetElectronic => 'Electronic';

  @override
  String get eqPresetPop => 'Pop';

  @override
  String get eqPresetHipHop => 'Hip-Hop';

  @override
  String get eqPresetJazz => 'Jazz';

  @override
  String get eqPresetClassical => 'Classical';

  @override
  String get eqPresetAcoustic => 'Acoustic';

  @override
  String get eqPresetSpeech => 'Speech';

  @override
  String get trayShow => 'Show Prism';

  @override
  String get trayQuit => 'Quit';

  @override
  String hoursValue(Object h) {
    return '$h h';
  }

  @override
  String get edAbortLive =>
      'Disable the unfinished Live Preset and exit? Your edits will stay in the editor.';

  @override
  String get edExit => 'Exit editor';

  @override
  String get edAbort => 'Cancel the operation and exit?';

  @override
  String get edStay => 'Stay';

  @override
  String get edAutosave =>
      'Edits are saved automatically. The source stays unchanged.';

  @override
  String get edSaveError => 'Could not save your edits. Exit anyway?';

  @override
  String get edSelectAll => 'Select all';

  @override
  String get edClear => 'Clear selection';

  @override
  String get edRange => 'Selection';

  @override
  String get edCut => 'Cut';

  @override
  String get edTrim => 'Keep only selection';

  @override
  String get edSilence => 'Silence';

  @override
  String get edOptions => 'Waveform settings';

  @override
  String get edAdvanced => 'Quality, tags and artwork';

  @override
  String get edReplace => 'Replace file';

  @override
  String get edReplaceAsk =>
      'Replace the original and clear edit history? A backup will be kept.';

  @override
  String get edFinalizing => 'Finishing export…';

  @override
  String get edTools => 'Tools';

  @override
  String get edTransitions => 'Fades and transitions';

  @override
  String get edBackSec => 'Back one second';

  @override
  String get edNextSec => 'Forward one second';

  @override
  String get edFit => 'Fit track';

  @override
  String get edFileName => 'File name';

  @override
  String get edExists => 'File already exists. Choose another name.';

  @override
  String get edSplitHint => 'Place the cursor inside a segment';

  @override
  String get edTabEdit => 'Edit';

  @override
  String get edTabSegment => 'Segment';

  @override
  String get edTabQuick => 'Process';

  @override
  String get edExport => 'Export';

  @override
  String get edRippleDelete => 'Ripple delete';

  @override
  String get edDeleteGap => 'Delete, leave a gap';

  @override
  String get edDuplicate => 'Duplicate';

  @override
  String get edLoopN => 'Loop…';

  @override
  String get edLoopTitle => 'Repeat the selection';

  @override
  String get edReverse => 'Reverse';

  @override
  String get edMerge => 'Merge songs…';

  @override
  String get edMergeTitle => 'Add to the end';

  @override
  String edAddN(Object n) {
    return 'Add $n';
  }

  @override
  String get edAutoTrim => 'Auto-trim silence';

  @override
  String get edRemoveSilence => 'Remove silence inside';

  @override
  String get edNormalize => 'Normalize peaks';

  @override
  String get edLoudness => 'Match loudness…';

  @override
  String get edLoudnessTitle => 'Loudness target';

  @override
  String get edNothingToDo => 'Nothing to do here';

  @override
  String get edRingtone => 'Save as ringtone';

  @override
  String get edRingtoneSet => 'Set as ringtone';

  @override
  String get edRingtoneDone => 'Ringtone set';

  @override
  String get edRingtoneAllow =>
      'Allow Prism to change system settings, then tap again';

  @override
  String get edRingtoneSave => 'Save ringtone';

  @override
  String get edMakingRingtone => 'Making the ringtone…';

  @override
  String get edRenderingPreset => 'Rendering the live preset…';

  @override
  String get edRenderingPreview => 'Rendering preview…';

  @override
  String get edLoopSel => 'Loop selection (L)';

  @override
  String get edFollow => 'Follow the playhead';

  @override
  String get edSnapZero => 'Snap to zero crossings';

  @override
  String get edSnapBeats => 'Snap to beats';

  @override
  String get edSnapSilence => 'Snap to silence';

  @override
  String get edZoomIn => 'Zoom in (+)';

  @override
  String get edZoomOut => 'Zoom out (-)';

  @override
  String edSegmentN(Object n, Object total) {
    return 'Segment $n of $total';
  }

  @override
  String get edRamp => 'Gradual speed change';

  @override
  String get edRampTo => 'Speed at the end';

  @override
  String get edVolume => 'Volume';

  @override
  String get edCrossfadeNext => 'Crossfade into the next';

  @override
  String get edCurve => 'Fade curve';

  @override
  String get edCurveLinear => 'Linear';

  @override
  String get edCurveSmooth => 'Smooth';

  @override
  String get edCurveS => 'S-curve';

  @override
  String get edCurveFast => 'Fast start';

  @override
  String get edCurveSlow => 'Slow start';

  @override
  String get edEq => 'Equalizer';

  @override
  String get edMid => 'Mid';

  @override
  String get edHigh => 'High';

  @override
  String get edGate => 'Noise gate';

  @override
  String get edGateHint => 'Mutes everything quieter than the level';

  @override
  String get edGateLevel => 'Level';

  @override
  String get edVbr => 'Variable bitrate (VBR)';

  @override
  String edVbrQuality(Object q) {
    return 'Quality $q (0 is best, 9 is smallest)';
  }

  @override
  String edBitrate(Object kbps) {
    return '$kbps kbps';
  }

  @override
  String edWavBits(Object bits) {
    return '$bits-bit';
  }

  @override
  String edFlacLevel(Object n) {
    return 'Compression $n';
  }

  @override
  String get edApplyEq => 'Apply the global equalizer';

  @override
  String get edKeepTags => 'Keep tags and cover';

  @override
  String get edKeepCover => 'Keep cover';

  @override
  String get edOverwrite => 'Overwrite the original (a backup is kept)';

  @override
  String edOverwriteDone(Object path) {
    return 'Original replaced. Backup: $path';
  }

  @override
  String edOverwriteUnsupported(Object ext) {
    return 'Can\'t overwrite $ext files, save as a new track instead';
  }

  @override
  String edOverwriteFailed(Object e) {
    return 'Could not replace the file, the original was put back: $e';
  }

  @override
  String get edHelpDesktop =>
      'Drag to select, drag an edge to adjust, click to move the cursor, double-click selects a segment. Wheel scrolls, Ctrl+wheel zooms. Space play, S split, Del ripple delete, Shift+Del delete with gap, T trim, R reverse, L loop, B A/B, Ctrl+D duplicate, Ctrl+A select all, Ctrl+E export, Ctrl+Z / Ctrl+Y undo / redo, arrows move the cursor, + - 0 zoom.';

  @override
  String get edHelpTouch =>
      'Drag to select, drag an edge to adjust, tap to move the cursor, double-tap selects a segment. Pinch to zoom, two fingers to scroll. Hold a block in the row below the waveform to move it.';

  @override
  String lyricsError(Object e) {
    return 'Lyrics error: $e';
  }

  @override
  String get lyricsOffsetTitle => 'Lyrics timing';

  @override
  String get lyricsOffsetHint =>
      'Plus shows the lines earlier, minus later. Saved for this song.';

  @override
  String get vizSensitivity => 'Visualizer sensitivity';

  @override
  String get vizLowPower => 'Low-power visualizer';

  @override
  String get vizLowPowerHint => '30 frames per second and fewer details';

  @override
  String get vizLive => 'Live spectrum';

  @override
  String get vizLiveHint =>
      'Reacts to what is actually playing, also streams and EQ. Android asks for the microphone permission for this; Prism records nothing.';

  @override
  String get vizLiveRefused =>
      'Permission refused, the visualizer keeps analysing the file';

  @override
  String get metaTitle => 'Fix song info';

  @override
  String get metaFix => 'Fix info…';

  @override
  String get metaFixAlbum => 'Fix info of all these songs';

  @override
  String get metaSearchAll => 'Search all';

  @override
  String get metaSaveAll => 'Save all';

  @override
  String get metaSave => 'Save to file';

  @override
  String get metaResearch => 'Search again';

  @override
  String get metaNothingFound =>
      'Nothing found. Try other words above, or type the info by hand.';

  @override
  String get metaCandidates => 'Found';

  @override
  String get metaUseCover => 'Use this cover';

  @override
  String metaSavedN(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Saved $count songs, backups of the originals were kept',
      one: 'Saved $count song, a backup of the original was kept',
    );
    return '$_temp0';
  }

  @override
  String metaSaveFailed(Object e) {
    return 'Could not save: $e';
  }

  @override
  String get yandexChanged =>
      'Yandex Music answered in an unexpected way. It has no official API, so this can break at any time. Export the playlist to CSV or JSON and import the file instead.';

  @override
  String get yandexNeedsToken =>
      'Share a public link from Yandex Music or choose a CSV or JSON export.';

  @override
  String get yandexPlaylist => 'Yandex Music playlist';

  @override
  String get yandexLikes => 'Liked songs (Yandex Music)';

  @override
  String get yandexLabel => 'Yandex Music';

  @override
  String get yandexDescribe =>
      'Experimental public links only. You can also import an export file.';

  @override
  String get yandexTokenTitle => 'Your Yandex Music token';

  @override
  String get yandexTokenSteps =>
      'Only needed for your own playlists and likes; public links work without it.\n\n1. Open the guide below.\n2. Follow its browser steps while signed in to your Yandex account.\n3. Copy the token and paste it here.';

  @override
  String get yandexOpenGuide => 'Open the guide (community project)';

  @override
  String get yandexToken => 'Token';

  @override
  String get yandexTokenPrivate =>
      'The token gives access to your Yandex account: don\'t share it. Prism keeps it in the system\'s secure storage and sends it only to api.music.yandex.net.';

  @override
  String regionBlocked(Object service) {
    return '$service isn\'t available from your country or network (blocked by the service). Export the playlist to CSV or JSON and import the file instead.';
  }

  @override
  String get setUpYandexToken => 'Paste token';

  @override
  String get shareTitle => 'Share this playlist';

  @override
  String shareHint(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Send this code to a friend. It holds the names of $count songs, no audio and no file paths; Prism finds them in their library or enabled services.',
      one:
          'Send this code to a friend. It holds the name of $count song, no audio and no file paths; Prism finds it in their library or enabled services.',
    );
    return '$_temp0';
  }

  @override
  String get shareLong =>
      'This code is long and some chat apps may cut it. If so, send the file instead.';

  @override
  String get shareSaveFile => 'Save .liner file';

  @override
  String get shareSaved => 'File saved';

  @override
  String get shareButton => 'Share';

  @override
  String get shareBadCode =>
      'This code is damaged or incomplete. Ask for it again, or for the .liner file.';

  @override
  String get shareNewerVersion =>
      'This code was made by a newer Prism. Update the app to open it.';

  @override
  String get shareTooBig => 'This playlist is too big to open.';

  @override
  String get shareEmpty => 'There are no songs in this code.';

  @override
  String get shareDefaultName => 'Shared playlist';

  @override
  String get shareRecognized => 'A shared playlist';

  @override
  String orderSelected(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count selected',
      one: '$count selected',
    );
    return '$_temp0';
  }

  @override
  String get orderMoveTop => 'Move to top';

  @override
  String get orderMoveBottom => 'Move to bottom';

  @override
  String get orderSelect => 'Select several';

  @override
  String get orderSort => 'Sort';

  @override
  String get orderCustom => 'My order';

  @override
  String orderSortedHint(Object by) {
    return 'Sorted by: $by. Your own order is kept.';
  }

  @override
  String get orderBackToCustom => 'Back to my order';

  @override
  String get orderKeepThis => 'Make this my order';

  @override
  String get wrapPreview => 'Preview';

  @override
  String get wrapLatest => 'Latest completed';

  @override
  String get wrapArchive => 'Archive';

  @override
  String get wrapMono => 'Prism Monochrome';

  @override
  String get wrapCover => 'Album colors';

  @override
  String get wrapTheme => 'Current theme';

  @override
  String get wrapReplay => 'Replay';

  @override
  String get wrapSummary => 'Your sound in numbers';

  @override
  String get wrapDiscoveries => 'Discoveries';

  @override
  String get wrapRepeat => 'On repeat';

  @override
  String get wrapDays => 'Listening days';

  @override
  String get wrapPeak => 'Peak month';

  @override
  String get wrapStyle => 'Your listening style';

  @override
  String get wrapNight => 'Night listener';

  @override
  String get wrapNightRule =>
      'Over half of at least 10 plays started between midnight and 6 am';

  @override
  String get wrapExplorer => 'Explorer';

  @override
  String get wrapExplorerRule => 'At least 20 songs heard for the first time';

  @override
  String get wrapDaily => 'Daily listener';

  @override
  String get wrapDailyRule => 'Music on 7 or more consecutive days';

  @override
  String get wrapRepeatRule => 'One song on at least 5 different days';

  @override
  String get wrapCurrent => 'Current card';

  @override
  String get wrapFinal => 'Final poster';

  @override
  String get wrapAll => 'All cards';

  @override
  String get wrapSave => 'Save PNG';

  @override
  String get wrapTime => 'Listening time';

  @override
  String get wrapArtists => 'Artists';

  @override
  String get wrapNow => 'This period';

  @override
  String get wrapMost => 'Most time spent listening';

  @override
  String get wrapFallback => 'No cover found · monochrome';

  @override
  String get wrapDailyChart => 'Music by day';

  @override
  String get wrapMonthlyChart => 'Music by month';

  @override
  String get wrapYearlyChart => 'Music by year';

  @override
  String get statsToday => 'Today';

  @override
  String get statsActivity => 'Listening activity';

  @override
  String get statsStorage => 'Local files';

  @override
  String get statsHeard => 'Played songs';

  @override
  String get statsPrevious => 'Previous period';

  @override
  String get statsNext => 'Next period';

  @override
  String get statsSearch => 'Song or artist';

  @override
  String get statsClock => 'Time';

  @override
  String get statsSort => 'Rank by';

  @override
  String get statsInsights => 'Listening highlights';

  @override
  String get statsRepeat => 'Repeat listen';

  @override
  String get statsTodayHero => 'Today you listened for';

  @override
  String get statsMinutes => 'Minutes';

  @override
  String get statsFirst => 'First listens';

  @override
  String get statsByYear => 'Years';

  @override
  String get statsNewVsRepeat => 'New and repeat';

  @override
  String statsNewVsRepeatNote(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count songs heard for the first time',
      one: '$count song heard for the first time',
    );
    return '$_temp0';
  }

  @override
  String get statsNewPlays => 'Discoveries';

  @override
  String get statsRepeatPlays => 'Songs you knew';

  @override
  String get statsStoryPlay => 'Play as a story';

  @override
  String get statsSaveImage => 'Save this card as a picture';

  @override
  String get statsImageSaved => 'Picture saved';

  @override
  String statsMinutesUnit(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'minutes',
      one: 'minute',
    );
    return '$_temp0';
  }

  @override
  String statsDaysInARow(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'days in a row',
      one: 'day in a row',
    );
    return '$_temp0';
  }

  @override
  String get statsWrappedNew => 'You discovered';

  @override
  String statsNewSongsUnit(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'new songs',
      one: 'new song',
    );
    return '$_temp0';
  }

  @override
  String get bgMesh => 'Mesh gradient';

  @override
  String get bgMeshDesc => 'Soft colors slowly flowing into each other.';

  @override
  String get bgAurora => 'Aurora';

  @override
  String get bgAuroraDesc => 'Curtains of light moving across a dark sky.';

  @override
  String get bgBlobs => 'Liquid blobs';

  @override
  String get bgBlobsDesc =>
      'Shapes that merge and split like a lava lamp, swelling with the bass.';

  @override
  String get bgGradient => 'Gradient';

  @override
  String get bgGradientDesc =>
      'A still gradient. Pick a preset below. Uses no power once drawn.';

  @override
  String get bgStarfield => 'Starfield';

  @override
  String get bgStarfieldDesc =>
      'Stars drift at different depths and an occasional meteor crosses the sky.';

  @override
  String get bgRain => 'Rain';

  @override
  String get bgRainDesc => 'Thin falling rain. The mouse is the wind.';

  @override
  String get bgSnow => 'Snow';

  @override
  String get bgSnowDesc => 'Flakes drifting down in layers.';

  @override
  String get bgImage => 'My picture';

  @override
  String get bgImageDesc =>
      'Your own picture behind the app. Blur and darken it below.';

  @override
  String get bgVideo => 'My video';

  @override
  String get bgVideoDesc =>
      'The first 30 seconds of your video as a silent loop at 12 frames per second.';

  @override
  String get bgChooseImage => 'Choose a picture…';

  @override
  String get bgChooseVideo => 'Choose a video…';

  @override
  String get bgPreparingVideo => 'Preparing the video…';

  @override
  String get bgVideoFailed => 'Could not read this video on this device.';

  @override
  String get bgPresets => 'Presets';

  @override
  String get bgDim => 'Darken';

  @override
  String get bgParallax => 'Parallax';

  @override
  String get bgParallaxHint => 'The background shifts a little with the mouse';

  @override
  String get bgBatterySaver => 'Battery saver';

  @override
  String get bgBatterySaverHint =>
      '20 frames per second, fewer details, no blur or frosted panels';

  @override
  String get bgPresetDusk => 'Dusk';

  @override
  String get bgPresetOcean => 'Ocean';

  @override
  String get bgPresetForest => 'Forest';

  @override
  String get bgPresetEmber => 'Ember';

  @override
  String get bgPresetIce => 'Ice';

  @override
  String get bgPresetGraphite => 'Graphite';

  @override
  String get bgPresetRose => 'Rose';

  @override
  String get bgPresetNight => 'Night';

  @override
  String get bgDensity => 'Density';

  @override
  String get bgSize => 'Size';

  @override
  String get updateCheck => 'Check for updates';

  @override
  String get updateAuto => 'Check when the app starts';

  @override
  String get updateAutoHint => 'Asks GitHub once a day for the latest version';

  @override
  String get updateChecking => 'Checking for updates…';

  @override
  String updateNone(Object version) {
    return 'You have the latest version ($version)';
  }

  @override
  String updateFailed(Object reason) {
    return 'Could not check for updates: $reason';
  }

  @override
  String updateAvailable(Object version) {
    return 'Version $version is out';
  }

  @override
  String get updateHowTo =>
      'Download the new installer or APK and install it over this one. Your library and settings stay.';

  @override
  String get updateOpen => 'Open download page';

  @override
  String get privacy => 'Privacy';

  @override
  String get privacyNoLocationTitle => 'Prism does not read your location';

  @override
  String get privacyNoLocationText =>
      'No analytics, no telemetry, no ads, no crash reports. No device id. Prism has no account or server of its own.';

  @override
  String get privacyPermsTitle => 'Android permissions';

  @override
  String get privacyPermMusic => 'Music and audio files';

  @override
  String get privacyPermMusicWhy =>
      'Reads your music. Asked when you add a folder.';

  @override
  String get privacyPermPlayback => 'Background playback';

  @override
  String get privacyPermPlaybackWhy =>
      'Keeps music playing with the screen off.';

  @override
  String get privacyPermNotify => 'Notifications';

  @override
  String get privacyPermNotifyWhy =>
      'Only the player notification with its buttons.';

  @override
  String get privacyPermInternet => 'Internet and network state';

  @override
  String get privacyPermInternetWhy =>
      'For the requests listed below, and to know whether you are online.';

  @override
  String get privacyPermMic => 'Microphone (live visualizer only)';

  @override
  String get privacyPermMicWhy =>
      'Android files its visualizer under the microphone. Asked only when you turn it on. Prism records nothing.';

  @override
  String get privacyPermRingtone => 'Change system settings (ringtones only)';

  @override
  String get privacyPermRingtoneWhy =>
      'Sets a ringtone made in the editor. You allow it on a system screen when you use it.';

  @override
  String get privacyPermsFooter =>
      'Never asked for: location, Bluetooth, Wi-Fi details, phone state, contacts, accounts, advertising id.';

  @override
  String get privacyWindowsTitle => 'Windows';

  @override
  String get privacyWindowsText =>
      'Needs no special permissions and does not use the Windows location API. Before version 1.2 a library started the Windows location service at launch, so Windows could list Prism as using location. Prism never read or sent the result, and that library is gone. Hotkeys are registered one combination at a time: Prism hears only those, never other keys you type.';

  @override
  String get privacySentTitle => 'What leaves this device';

  @override
  String get privacySentFooter =>
      'Every server sees your IP address, like with any internet request. Prism never looks up where that address is.';

  @override
  String get privacySentUpdates => 'Update check: GitHub';

  @override
  String get privacySentUpdatesWhat =>
      'Sends the app version. Automatic, can be turned off in About.';

  @override
  String get privacySentInfo => 'Missing info: Apple, Deezer';

  @override
  String get privacySentInfoWhat =>
      'Sends song title and artist. Automatic, can be turned off in Library.';

  @override
  String get privacySentLyrics => 'Lyrics: LRCLIB';

  @override
  String get privacySentLyricsWhat =>
      'Sends title, artist, album and length of the song you open lyrics for.';

  @override
  String get privacySentFonts => 'Font: Google Fonts';

  @override
  String get privacySentFontsWhat =>
      'Downloads the app font once. Sends nothing about you or your music.';

  @override
  String get privacySentImport =>
      'Import: Spotify, YouTube, SoundCloud, Deezer, Apple Music, Yandex Music';

  @override
  String get privacySentImportWhat =>
      'Only when you import: the link you gave. A copied link stays on this device until you tap Import. A photo or screenshot is read on this device: the picture is never sent, only the song names found are looked up like any import.';

  @override
  String get privacySentOnline => 'Search and online playback';

  @override
  String get privacySentOnlineWhat =>
      'Selected services receive your search terms. YouTube, SoundCloud and Audius also receive playback requests. Catalogs include Apple Music, Deezer and Spotify. Web search opens your chosen site.';

  @override
  String get privacySentFixer =>
      'Song info fixer: MusicBrainz, Cover Art Archive, Apple, AcoustID';

  @override
  String get privacySentFixerWhat =>
      'When you use it: title, artist, album. AcoustID only with your own key.';

  @override
  String get privacySentTogether =>
      'Listen together: public servers or your Wi-Fi';

  @override
  String get privacySentTogetherWhat =>
      'While in a session: what is playing and the name you typed. Without a name you appear as “Someone”, never your computer name.';

  @override
  String get privacySentDiscord => 'Discord status';

  @override
  String get privacySentDiscordWhat =>
      'Discord receives activity, song details and public links. A shared session can show a group size. Private mode hides the track and group. Optional cover search sends title and artist to Apple and Deezer.';

  @override
  String get privacyFullText => 'Read the full privacy notes';

  @override
  String get privacyContinue => 'Continue';

  @override
  String get vizLiveAskTitle => 'Android will ask about the microphone';

  @override
  String get vizLiveAskText =>
      'The live visualizer uses the Visualizer API, which Android files under the microphone. Prism only reads the sound it plays itself. It records nothing and sends nothing.';

  @override
  String get removeFromPrism => 'Remove from Prism';

  @override
  String get removeFromPrismHint => 'The file stays on your disk';

  @override
  String removeFromPrismAsk(String title) {
    return 'Remove “$title” from Prism?';
  }

  @override
  String get removeFromPrismText =>
      'The song moves to Trash in Library. Its file stays on disk. Removal and restoration sync across linked devices.';

  @override
  String get removeFromPrismDone =>
      'Removed from Prism. The file is still on your disk.';

  @override
  String get undoAction => 'Undo';

  @override
  String get removedSongs => 'Trash';

  @override
  String removedSongsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count songs hidden from Prism',
      one: '$count song hidden from Prism',
      zero: 'Nothing removed',
    );
    return '$_temp0';
  }

  @override
  String get removedSongsHelp =>
      'Restore songs with their history and playlists in their original order. Files stay on disk. Older removals can only be rescanned.';

  @override
  String get restoreAction => 'Restore';

  @override
  String get importSupported =>
      'Spotify, YouTube, SoundCloud, Yandex Music, Apple Music or Deezer. Access depends on the service.';

  @override
  String get importFileOrDrop => 'Or drop a file here: CSV, JSON, M3U, .liner';

  @override
  String get importFileHint => 'Or pick a file: CSV, JSON, M3U, .liner';

  @override
  String get importDropHere => 'Drop to import';

  @override
  String get importClipboardAsk => 'Import this playlist?';

  @override
  String get importRecent => 'Recent imports';

  @override
  String get importResync => 'Sync again';

  @override
  String get importSynced => 'Syncing with the source';

  @override
  String get importAccept => 'Right song';

  @override
  String importAcceptAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Accept all $count',
      one: 'Accept $count',
    );
    return '$_temp0';
  }

  @override
  String get importReview => 'Review';

  @override
  String get importReviewEmpty =>
      'Nothing to check. Songs Prism is unsure about will wait here.';

  @override
  String importReviewCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count songs to check',
      one: '$count song to check',
    );
    return '$_temp0';
  }

  @override
  String get importReviewHint => 'One tap to accept or fix';

  @override
  String get importAdvanced => 'Advanced: connect an account';

  @override
  String get importAdvancedHint =>
      'Optional. Only for private playlists, liked songs and long Spotify lists.';

  @override
  String get importNotConnected => 'Not connected';

  @override
  String get importOneScreenHint => 'From a link or a file, on one screen';

  @override
  String get importOnlyLibrarySearched =>
      'Only your library was searched. Prism can look for the rest on YouTube if you turn it on.';

  @override
  String get importFindOnYoutube => 'Find the rest on YouTube';

  @override
  String get importSearchAgain => 'Search again for songs not found';

  @override
  String get importStepsSpotify =>
      'For your private playlists and liked songs. Public links already work.\n1. Open developer.spotify.com/dashboard and create an app with the Web API.\n2. Add the redirect URI http://127.0.0.1:43821/callback.\n3. Copy the Client ID.\n4. In Online services tap Create file, paste it as spotify.clientId, tap Reload, then Connect.';

  @override
  String get importStepsYoutube =>
      'For your private playlists and liked videos. Public links already work.\n1. Open console.cloud.google.com and make a project with the YouTube Data API v3.\n2. Add yourself as a test user on the OAuth consent screen.\n3. Create an OAuth client of type Desktop app.\n4. In Online services tap Create file, paste youtube.oauthClientId and youtube.oauthClientSecret, tap Reload, then Connect.';

  @override
  String get importStepsSoundcloud =>
      'SoundCloud links need this, or export the playlist to a file.\n1. Open soundcloud.com/you/apps and register an app. SoundCloud may need to approve it.\n2. Add the redirect URI http://127.0.0.1:43822/callback.\n3. In Online services tap Create file, paste soundcloud.clientId and soundcloud.clientSecret, tap Reload.';

  @override
  String get importStepsYandex => 'Public links and exports only.';

  @override
  String get importErrorOffline =>
      'You seem to be offline. Check your connection and try again.';

  @override
  String importErrorSlowDown(String service) {
    return '$service is asking to slow down. Wait a few minutes and try again.';
  }

  @override
  String importErrorServer(String service) {
    return '$service has problems right now. Try again later.';
  }

  @override
  String get importErrorPrivate =>
      'This playlist is private or was deleted. Make it public, or export it to a file and import that.';

  @override
  String importErrorRegion(String service) {
    return '$service does not answer from your country or network. Export the playlist to a CSV or JSON file and import that.';
  }

  @override
  String importErrorAccount(String service) {
    return 'This list is private, so $service needs your account. Connect it, or export a file.';
  }

  @override
  String importErrorNeedsKey(String service) {
    return '$service links need an approved app. You can also import an export file.';
  }

  @override
  String importErrorCantRead(String service) {
    return 'Could not read this $service page. It may have changed. Export the playlist to a file and import that.';
  }

  @override
  String importErrorFile(String problem) {
    return '$problem Prism reads CSV, JSON, M3U and .liner files.';
  }

  @override
  String importErrorFileGone(String path) {
    return 'The file is no longer at $path. Pick it again.';
  }

  @override
  String get importErrorUnknown =>
      'Something went wrong while reading this. Try exporting the playlist to a file.';

  @override
  String importSkipNotFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Skip $count not found',
      one: 'Skip $count not found',
    );
    return '$_temp0';
  }

  @override
  String get seekBarCustomize => 'Customize the seek bar';

  @override
  String get seekBarOwnColor => 'Own color';

  @override
  String get seekBarOwnColorHint => 'Off: the bar follows the theme';

  @override
  String get seekBarColor => 'Color';

  @override
  String get seekBarSize => 'Height';

  @override
  String get seekBarDensity => 'Number of bars';

  @override
  String get seekBarThickness => 'Thickness';

  @override
  String get seekBarDim => 'Brightness of the unplayed part';

  @override
  String get seekBarReact => 'Reaction to the music';

  @override
  String get seekBarHead => 'Show the playhead';

  @override
  String get seekBarTimes => 'Show the time';

  @override
  String get seekBarReset => 'Reset the seek bar';

  @override
  String get importDownloadAsk => 'Download sources';

  @override
  String get importDownloadTerms =>
      'Enables YouTube search and playback. Downloading goes against YouTube’s terms and may stop working. Only use it for music you have permission to save. Windows can update yt-dlp from GitHub.';

  @override
  String get importSaveExplanation =>
      'Prism sends song names and artists to the selected services and saves confirmed matches in Songs. This also applies to future imports. Downloads can use mobile data.';

  @override
  String get importAudiusHint =>
      'Only recordings the artist makes freely downloadable. The selection is limited.';

  @override
  String get importSaveOff => 'Matching only. Tap to choose a download source.';

  @override
  String importSaveNeeds(String sources) {
    return 'To save these matches, enable downloads from $sources.';
  }

  @override
  String get importChooseSources => 'Choose sources and find missing songs';

  @override
  String get importLocalOnlyNote =>
      'Private account lists can only be matched to local files. For online search, import a screenshot or a public list.';

  @override
  String get importOnlyLibrary => 'Only search my library';

  @override
  String get importDownloadSwitch => 'Download songs';

  @override
  String get importDownloadSwitchHint =>
      'From YouTube, automatically. Personal use only.';

  @override
  String get importDownloadSongs => 'Download the songs';

  @override
  String get importTryAgainSongs => 'Try again for songs not saved';

  @override
  String importDownloading(int done, String title) {
    return '$done saved. Now: $title';
  }

  @override
  String importDownloaded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count songs saved in your library',
      one: '$count song saved in your library',
      zero: 'Nothing new to save',
    );
    return '$_temp0';
  }

  @override
  String importDownloadFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count songs could not be saved.',
      one: '$count song could not be saved.',
    );
    return '$_temp0';
  }

  @override
  String get togetherFindOnYoutube => 'Find missing songs on YouTube';

  @override
  String get togetherOr => 'or';

  @override
  String importRetryIn(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: 'Trying again by itself in $minutes minutes.',
      one: 'Trying again by itself in $minutes minute.',
    );
    return '$_temp0';
  }

  @override
  String get youtubeBlocksThisSong =>
      'YouTube blocks saving this song, and no other upload of it could be saved.';

  @override
  String get windowMinimize => 'Minimize';

  @override
  String get windowMaximize => 'Maximize';

  @override
  String get windowRestore => 'Restore down';

  @override
  String get ytdlpCheckFailed =>
      'The downloaded yt-dlp did not match its official checksum, so Prism did not use it.';

  @override
  String ytdlpBlockedByAntivirus(String folder) {
    return 'Your antivirus blocked yt-dlp, the helper Prism saves songs with. Add this folder to its exceptions and try again: $folder';
  }

  @override
  String get ytdlpCertificateRefused =>
      'A secure connection to YouTube was refused. If your antivirus scans HTTPS, allow Prism and yt-dlp, then try again.';

  @override
  String get bgTouch => 'Touch';

  @override
  String get tapsAlsoSendAWaveMusic =>
      'Taps also send a wave. Music reaction analyses each song once, the first time it plays.';

  @override
  String get touchAndTapTheScreen => 'Touch and tap the screen';

  @override
  String get bgStylesSubtitle =>
      'Moving or still, from the cover to a starfield. Can react to the music';

  @override
  String dupSummary(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count songs have copies.',
      one: '1 song has copies.',
    );
    return '$_temp0 The best copy of each is marked: tap another copy to keep that one instead.';
  }

  @override
  String dupCleanUp(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Clean up $count extra copies',
      one: 'Clean up 1 extra copy',
    );
    return '$_temp0';
  }

  @override
  String get dupMoveNote =>
      'Playlists, likes and listens move to the copy you keep. The extras leave Prism and aren\'t scanned in again.';

  @override
  String get dupDeleteFiles => 'Also delete the extra files';

  @override
  String get dupDeleteFilesWindows =>
      'They go to the Recycle Bin, so you can still get them back.';

  @override
  String get dupDeleteFilesAndroid =>
      'Only songs Prism saved itself can be deleted. Other files stay on the phone; Prism just stops showing them.';

  @override
  String dupCleanedUp(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Removed $count extra copies',
      one: 'Removed 1 extra copy',
    );
    return '$_temp0';
  }

  @override
  String dupFilesKept(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files stay on the phone',
      one: '1 file stays on the phone',
    );
    return '$_temp0';
  }

  @override
  String dupInLibrary(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count duplicates',
      one: '1 duplicate',
    );
    return '$_temp0';
  }

  @override
  String get dupKept => 'Kept';

  @override
  String get dupKeepThis => 'Keep this copy';

  @override
  String dupCleanUpAsk(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Clean up $count extra copies?',
      one: 'Clean up 1 extra copy?',
    );
    return '$_temp0';
  }

  @override
  String get tourWelcomeTitle => 'Welcome to Prism';

  @override
  String get tourWelcomeBody =>
      'Play your own music offline, without ads or an account. Online features such as lyrics lookup can send song details to other services. See Settings → Privacy for details.\n\nTake a quick tour to get started.';

  @override
  String get tourMusicTitle => 'Add your music';

  @override
  String get tourMusicBody =>
      'Show Prism the folders your songs are in. It finds every song by itself, with covers, albums and artists, and keeps up when you add new files.\n\nYou can add more folders later in Settings, Library.';

  @override
  String get tourUseMusicFolder => 'Use my Music folder';

  @override
  String get tourChooseFolder => 'Choose a folder';

  @override
  String tourFolderAdded(String folder) {
    return 'Added: $folder. Songs are being found now.';
  }

  @override
  String get tourPlayerTitle => 'The player';

  @override
  String get tourPlayerBodyDesktop =>
      'Double-click a song to play it. The bar at the bottom has play, next, shuffle, repeat and volume (your volume is remembered).\n\nOn the right: what plays next and the lyrics. Click the cover for a big view. Right-click the seek bar to change its look. Media keys and the tray icon work too.';

  @override
  String get tourPlayerBodyPhone =>
      'Tap a song to play it. Tap the small player at the bottom to open the big one: lyrics, the queue, speed, equalizer and more.\n\nThe lock screen and notification have the controls.';

  @override
  String get tourPlaylistsTitle => 'Playlists and imports';

  @override
  String get tourPlaylistsBody =>
      'Make playlists from the Playlists page, or with a song\'s menu.\n\nHave playlists on Spotify, YouTube, Deezer or Apple Music? Paste the link in Playlists, Import: Prism finds the songs in your library and online.';

  @override
  String get tourYoursTitle => 'Make it yours';

  @override
  String get tourYoursBodyDesktop =>
      'Settings has themes and colors, moving backgrounds, the equalizer, loudness levelling, Discord status and more. Listen together lets friends hear the same song at the same time.\n\nClosing the window keeps Prism in the tray. You can see this tour again in Settings.';

  @override
  String get tourYoursBodyPhone =>
      'Settings has themes and colors, moving backgrounds, the equalizer, loudness levelling and more. Listen together lets friends hear the same song at the same time.\n\nYou can see this tour again in Settings.';

  @override
  String get tourSkip => 'Skip';

  @override
  String get tourBack => 'Back';

  @override
  String get tourNext => 'Next';

  @override
  String get tourDone => 'Start listening';

  @override
  String get tourShowAgain => 'Welcome tour';

  @override
  String get tourShowAgainHint => 'The short introduction from the first start';

  @override
  String get importSavedFileBroken =>
      'The audio was incomplete or unreadable. Prism discarded the damaged copy.';

  @override
  String serviceUnreachableInternetWorks(String service) {
    return 'The internet works, but $service can\'t be reached from here. It may be blocked or slowed down on this network; a VPN usually helps. Local songs still play.';
  }

  @override
  String get updateNow => 'Update now';

  @override
  String get updateLater => 'Later';

  @override
  String get updateDownloadApk => 'Download update';

  @override
  String get updateWindowsHint =>
      'Prism downloads the update, installs it over this version and opens again by itself. Your music, playlists and settings stay. Nothing to uninstall.';

  @override
  String get updateAndroidHint =>
      'Your browser downloads the new version. Open the file and tap Update: your music, playlists and settings stay.';

  @override
  String updateDownloading(String percent) {
    return 'Downloading the update… $percent %';
  }

  @override
  String get updateInstalling =>
      'Installing. Prism closes and opens again by itself in a moment.';

  @override
  String get updateBroken =>
      'The download came out damaged, so nothing was installed. Try again.';

  @override
  String updatedTo(String version) {
    return 'Prism was updated to $version';
  }

  @override
  String get highPriorityTitle => 'Smooth when the PC is busy';

  @override
  String get highPrioritySubtitle =>
      'Prism gets a little more processor time than normal programs, so music and animations don\'t stutter while games or the browser load the PC.';

  @override
  String togetherInviteText(String code) {
    return 'Listen with me in Prism! Open Prism → Listen together and enter the code $code';
  }

  @override
  String togetherChangedBy(String name) {
    return '$name changed the music';
  }

  @override
  String togetherOnlyHostControls(String host) {
    return 'Only $host controls the music in this session';
  }

  @override
  String togetherHostCantFind(String host) {
    return '$host doesn\'t have that song and couldn\'t find it online';
  }

  @override
  String get togetherCopyInvite => 'Copy invite';

  @override
  String get togetherInviteCopied => 'Copied: paste it in any chat';

  @override
  String get togetherFriendsControl => 'Friends can control the music';

  @override
  String get togetherFriendsControlHint =>
      'Play, pause, skip, seek and add songs for everyone';

  @override
  String get togetherYouCanControl =>
      'Your play, pause, skip and \"Play next\" change the music for everyone.';

  @override
  String get togetherStatusFinding => 'finding the song';

  @override
  String get togetherStatusMissing => 'doesn\'t have this song';

  @override
  String get togetherJoinTitle => 'Join a friend';

  @override
  String get togetherHostLabel => 'host';

  @override
  String togetherJoinFromClipboard(String code) {
    return 'A Prism invite is in your clipboard. Join session $code?';
  }

  @override
  String get ok => 'OK';

  @override
  String hzValue(String value) {
    return '$value Hz';
  }

  @override
  String get eqDb => 'dB';

  @override
  String get eqRegionSubBass => 'Sub bass';

  @override
  String get eqRegionBass => 'Bass';

  @override
  String get eqRegionLowMids => 'Low mids';

  @override
  String get eqRegionMids => 'Mids';

  @override
  String get eqRegionPresence => 'Presence';

  @override
  String get eqRegionBrilliance => 'Air';

  @override
  String get eqCompare => 'Hold to compare';

  @override
  String get eqCompareHint => 'Hold to hear the song without the equalizer';

  @override
  String get eqComparingWithout => 'Without the equalizer';

  @override
  String get eqCurveHint =>
      'Drag a point to adjust the band. Double-tap to reset it.';

  @override
  String eqMayDistort(String db) {
    return 'Peak +$db dB. Clipping is possible.';
  }

  @override
  String get eqFixVolume => 'Fix it';

  @override
  String get eqSimple => 'Simple';

  @override
  String get eqDetailed => 'Detailed';

  @override
  String get eqPresets => 'Presets';

  @override
  String get eqToneBass => 'Bass';

  @override
  String get eqToneMids => 'Mids';

  @override
  String get eqToneTreble => 'Treble';

  @override
  String get eqToneBassHint => 'kick, bass line';

  @override
  String get eqToneMidsHint => 'voices, guitars';

  @override
  String get eqToneTrebleHint => 'cymbals, clarity';

  @override
  String get eqBassBoostHint => 'extra low end';

  @override
  String get eqPreampHint => 'volume before the EQ';

  @override
  String get eqAuto => 'Auto';

  @override
  String get eqReset => 'Reset';

  @override
  String get eqTypeExact => 'Click to type an exact value';

  @override
  String eqBandRange(String max) {
    return 'From -$max to +$max';
  }

  @override
  String khzValue(String value) {
    return '$value kHz';
  }

  @override
  String get dropMusicHere => 'Drop songs, folders or a playlist';

  @override
  String get dropMusicHint =>
      'Songs and folders go into your library right away; playlist files and links are imported.';

  @override
  String get dropAdding => 'Adding to your library…';

  @override
  String dropAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count songs in your library',
      one: '$count song in your library',
    );
    return '$_temp0';
  }

  @override
  String get dropNothingNew =>
      'No songs Prism can play were in what you dropped.';

  @override
  String bgCrashedOff(String name) {
    return 'Prism closed while drawing the $name background last time, so it is back to Cover. This phone\'s graphics can\'t show that one.';
  }

  @override
  String get bgAsciiSmoke => 'ASCII smoke';

  @override
  String get bgAsciiSmokeDesc =>
      'ASCII glyphs curl into rising smoke. Bass thickens the plume, while higher notes bring out its finer details.';

  @override
  String get bgAsciiDonut => 'ASCII donut';

  @override
  String get bgAsciiDonutDesc =>
      'A spinning ring drawn in characters. It spins faster with the bass and swells where the music is loud; it leans towards the mouse and a click spins it.';

  @override
  String get bgRidges => 'Sound landscape';

  @override
  String get bgRidgesDesc =>
      'A wireframe valley rolls into the distance. Each ridge follows the song’s frequencies and the pointer raises a peak.';

  @override
  String get bgGalaxy => 'Galaxy';

  @override
  String get bgGalaxyDesc =>
      'Orbit a spiral galaxy. Bass lights the core and higher notes spread along the arms.';

  @override
  String get bgNumberOfRidges => 'Number of lines';

  @override
  String get bgLineWidth => 'Line width';

  @override
  String get bgSpectrumNote =>
      'Local tracks drive the animation across the full spectrum. With streams, it moves on its own.';

  @override
  String get bgLyrics => 'Lyrics';

  @override
  String get bgLyricsDesc =>
      'Lines float up as the song plays. When lyrics are missing, the title takes their place.';

  @override
  String get bgTextSize => 'Text size';

  @override
  String get bgLyricsDemo1 => 'Every song has words';

  @override
  String get bgLyricsDemo2 => 'they rise in as they are sung';

  @override
  String get bgLyricsDemo3 => 'and dance along with the music';

  @override
  String get bgLyricsDemo4 => 'then drift away into the dark';

  @override
  String get importResumesOnNetworkChange =>
      'It also goes on by itself as soon as the connection changes, for example when a VPN is switched on.';

  @override
  String get photoButton => 'Photo';

  @override
  String get photoPickTitle => 'Screenshots or photos of a playlist';

  @override
  String get photoHint =>
      'Or a screenshot or photo of a playlist: Prism reads the song names in it, on this phone';

  @override
  String get photoHintDrop =>
      'Or a screenshot or photo of a playlist (drop it here too): Prism reads the song names in it, on this PC';

  @override
  String photoReading(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Reading the song names in $count pictures…',
      one: 'Reading the song names in the picture…',
    );
    return '$_temp0';
  }

  @override
  String get photoCantRead =>
      'Prism couldn\'t read this picture. Try a PNG or JPG screenshot.';

  @override
  String get photoNoSongs =>
      'No song names found in the picture. A screenshot of the list itself works best: song names with their artists, not too small.';

  @override
  String photoListName(String date) {
    return 'From a photo, $date';
  }

  @override
  String get matchNotMusic => 'not a song (a film, talk or review)';

  @override
  String get matchTooLong => 'far too long for this song';

  @override
  String get matchTooShort =>
      'much shorter than the song (a snippet or another song)';

  @override
  String get matchOtherName => 'another song by this artist';

  @override
  String get hotkeyPlayPause => 'Play / pause';

  @override
  String get hotkeyNext => 'Next song';

  @override
  String get hotkeyPrevious => 'Previous song';

  @override
  String get hotkeyVolumeUp => 'Volume up';

  @override
  String get hotkeyVolumeDown => 'Volume down';

  @override
  String get hotkeyMute => 'Mute / unmute';

  @override
  String get hotkeySeekForward => 'Forward 10 s';

  @override
  String get hotkeySeekBack => 'Back 10 s';

  @override
  String get hotkeyLyricsWindow => 'Show / hide floating lyrics';

  @override
  String get hotkeyShowPrism => 'Show / hide Prism';

  @override
  String get keySpace => 'Space';

  @override
  String get hotkeysTitle => 'Hotkeys';

  @override
  String get hotkeysFooter =>
      'They work everywhere, also while Prism is hidden or a game is in front. Inside Prism also: Space plays or pauses, Ctrl + arrows skip and change the volume.';

  @override
  String get hotkeysEnabled => 'Hotkeys';

  @override
  String get hotkeysEnabledSubtitle => 'Control the music from any app';

  @override
  String get hotkeyTaken =>
      'Another app already uses these keys: choose others';

  @override
  String get hotkeyNone => 'None';

  @override
  String get hotkeysReset => 'Back to the standard keys';

  @override
  String get hotkeyPressKeys =>
      'Press the keys you want, for example Ctrl + Alt + a key.';

  @override
  String get hotkeyNeedsModifier =>
      'Add Ctrl, Alt, Shift or Win: a key alone would stop working in every other app.';

  @override
  String get hotkeyClear => 'No key';

  @override
  String get lyricsWindowTitle => 'Floating lyrics';

  @override
  String get lyricsWindowFooter =>
      'Drag to move or resize. Scroll to resize text, Ctrl + scroll to change opacity. Right-click for more.';

  @override
  String get lyricsWindowShow => 'Show floating lyrics';

  @override
  String get lyricsWindowShowSubtitle => 'Always on top, see-through';

  @override
  String get lyricsWindowSeeThrough => 'See-through';

  @override
  String get lyricsWindowTextSize => 'Text size';

  @override
  String get lyricsWindowLocked => 'Clicks go through it';

  @override
  String get lyricsWindowLockedSubtitle =>
      'It can\'t be moved then: turn this off here to move it';

  @override
  String get lyricsWindowLock => 'Lock (clicks go through)';

  @override
  String get lyricsWindowBigger => 'Bigger text';

  @override
  String get lyricsWindowSmaller => 'Smaller text';

  @override
  String get lyricsWindowMoreSeeThrough => 'More see-through';

  @override
  String get lyricsWindowLessSeeThrough => 'Less see-through';

  @override
  String get lyricsWindowButton => 'Floating lyrics';

  @override
  String get errorCopied => 'Copied. Paste it in a message to the developer.';

  @override
  String get errorCopyTooltip => 'Copy the error';

  @override
  String get errorCopyButton => 'Copy error';

  @override
  String get errorLog => 'Error log';

  @override
  String get errorLogHint =>
      'Errors stay on this device. Copy them or save them as a text file and send them to the developer. Song names and file names may be in it.';

  @override
  String get errorCopyAll => 'Copy all errors';

  @override
  String get errorCopyAllHint =>
      'Then paste them in a message to the developer';

  @override
  String get errorSaveFile => 'Save as a text file';

  @override
  String get errorSaved => 'Saved';

  @override
  String get errorPopups => 'Show errors with a Copy button';

  @override
  String get errorPopupsHint =>
      'When something breaks, a short message says so; Copy puts the details in the clipboard';

  @override
  String get errorClear => 'Clear the log';

  @override
  String get errorNone => 'No errors so far';

  @override
  String get errorProblems => 'Problems';

  @override
  String get errorLogSubtitleNone => 'Nothing has gone wrong';

  @override
  String errorLogSubtitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count errors, copy them for the developer',
      one: '$count error, copy it for the developer',
    );
    return '$_temp0';
  }

  @override
  String get errorSomethingBroke =>
      'Prism logged an error. If it happens again, you can copy the report for the developer.';

  @override
  String get playerCantPlay =>
      'This song couldn\'t be played, so it was skipped';

  @override
  String get tagsKeptInPrism =>
      'Saved in Prism (this kind of file can\'t hold song info)';

  @override
  String get tagsFormatKeptInPrism =>
      'This kind of file can\'t hold song info. Prism keeps your changes in its library.';

  @override
  String get lyricsTiming => 'Lyrics timing, all songs';

  @override
  String get lyricsTimingHint =>
      'Bluetooth headphones play a little late: move the lyrics later to match. Each song can also be moved on its own in the lyrics panel. Tap to reset.';

  @override
  String get lyricsTimingExact => 'On time';

  @override
  String lyricsTimingEarlier(String s) {
    return '$s s earlier';
  }

  @override
  String lyricsTimingLater(String s) {
    return '$s s later';
  }

  @override
  String get bgHoliday => 'Holiday';

  @override
  String get bgHolidayDesc =>
      'Snow drifts through a layered forest. Garland lights follow the music and the pointer stirs the flakes.';

  @override
  String get bgHalloween => 'Halloween';

  @override
  String get bgHalloweenDesc =>
      'Mist rolls through a moonlit forest. Candlelit pumpkins glimmer and the occasional bat passes under the moon.';

  @override
  String get volumeStyleLine => 'Line';

  @override
  String get volumeStylePill => 'Thick bar';

  @override
  String get volumeStyleBars => 'Bars';

  @override
  String get volumeControl => 'Volume control';

  @override
  String get volumeControlHint =>
      'You can also right-click the volume in the player bar';

  @override
  String get volumePerSong => 'Remember the volume of each song';

  @override
  String get volumePerSongHint =>
      'A song starts at the volume you last set while it played. Other songs keep the volume as it is';
}
