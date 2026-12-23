// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_settings.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_AppSettings _$AppSettingsFromJson(Map<String, dynamic> json) => _AppSettings(
  theme: json['theme'] == null
      ? defaultTheme
      : ThemeConfig.fromJson(json['theme'] as Map<String, dynamic>),
  autoCheckUpdates: json['autoCheckUpdates'] as bool? ?? true,
  localeCode: json['localeCode'] as String? ?? '',
  reduceMotion: json['reduceMotion'] as bool? ?? false,
  crossfadeSeconds: (json['crossfadeSeconds'] as num?)?.toInt() ?? 0,
  smoothTransitions: json['smoothTransitions'] as bool?,
  closeToTray: json['closeToTray'] as bool? ?? true,
  highPriority: json['highPriority'] as bool? ?? true,
  normalization:
      $enumDecodeNullable(_$NormalizationModeEnumMap, json['normalization']) ??
      NormalizationMode.off,
  autoAnalyzeLoudness: json['autoAnalyzeLoudness'] as bool? ?? true,
  onlineLyrics: json['onlineLyrics'] as bool? ?? true,
  lyricsForLibrary: json['lyricsForLibrary'] as bool? ?? false,
  lyricsForNewTracks: json['lyricsForNewTracks'] as bool? ?? false,
  autoFindInfo: json['autoFindInfo'] as bool? ?? true,
  visualizerSensitivity:
      (json['visualizerSensitivity'] as num?)?.toDouble() ?? 1.0,
  visualizerStyle: json['visualizerStyle'] as String? ?? 'vinyl',
  visualizerLowPower: json['visualizerLowPower'] as bool? ?? false,
  visualizerLive: json['visualizerLive'] as bool? ?? false,
  volumeStyle: json['volumeStyle'] as String? ?? 'line',
  volumePerSong: json['volumePerSong'] as bool? ?? false,
  autoUpdateMusicFolders: json['autoUpdateMusicFolders'] as bool? ?? false,
  seekBarStyle: json['seekBarStyle'] as String? ?? 'waveform',
  liveSeekBar: json['liveSeekBar'] as bool? ?? true,
  seekBarColor: (json['seekBarColor'] as num?)?.toInt(),
  seekBarSize: (json['seekBarSize'] as num?)?.toDouble() ?? 1.0,
  seekBarDensity: (json['seekBarDensity'] as num?)?.toDouble() ?? 1.0,
  seekBarThickness: (json['seekBarThickness'] as num?)?.toDouble() ?? 1.0,
  seekBarDim: (json['seekBarDim'] as num?)?.toDouble() ?? 0.18,
  seekBarReact: (json['seekBarReact'] as num?)?.toDouble() ?? 1.0,
  seekBarHead: json['seekBarHead'] as bool? ?? true,
  seekBarTimes: json['seekBarTimes'] as bool? ?? true,
  background: json['background'] == null
      ? const BackgroundConfig()
      : BackgroundConfig.fromJson(json['background'] as Map<String, dynamic>),
  relayUrl: json['relayUrl'] as String? ?? '',
  togetherInternet: json['togetherInternet'] as bool? ?? true,
  togetherName: json['togetherName'] as String? ?? '',
  togetherGuestControl: json['togetherGuestControl'] as bool? ?? true,
  eqDetailed: json['eqDetailed'] as bool? ?? false,
  discordPresence: json['discordPresence'] as bool? ?? false,
  discordClientId: json['discordClientId'] as String? ?? '',
  discordCovers: json['discordCovers'] as bool? ?? true,
  discordPrismButton: json['discordPrismButton'] as bool? ?? true,
  discordCardStyle:
      $enumDecodeNullable(
        _$DiscordCardStyleEnumMap,
        json['discordCardStyle'],
      ) ??
      DiscordCardStyle.classic,
  discordHidePaused: json['discordHidePaused'] as bool? ?? false,
  errorPopups: json['errorPopups'] as bool? ?? true,
  lyricsOffsetMs: (json['lyricsOffsetMs'] as num?)?.toInt() ?? 0,
);

Map<String, dynamic> _$AppSettingsToJson(_AppSettings instance) =>
    <String, dynamic>{
      'theme': instance.theme.toJson(),
      'autoCheckUpdates': instance.autoCheckUpdates,
      'localeCode': instance.localeCode,
      'reduceMotion': instance.reduceMotion,
      'crossfadeSeconds': instance.crossfadeSeconds,
      'smoothTransitions': instance.smoothTransitions,
      'closeToTray': instance.closeToTray,
      'highPriority': instance.highPriority,
      'normalization': _$NormalizationModeEnumMap[instance.normalization]!,
      'autoAnalyzeLoudness': instance.autoAnalyzeLoudness,
      'onlineLyrics': instance.onlineLyrics,
      'lyricsForLibrary': instance.lyricsForLibrary,
      'lyricsForNewTracks': instance.lyricsForNewTracks,
      'autoFindInfo': instance.autoFindInfo,
      'visualizerSensitivity': instance.visualizerSensitivity,
      'visualizerStyle': instance.visualizerStyle,
      'visualizerLowPower': instance.visualizerLowPower,
      'visualizerLive': instance.visualizerLive,
      'volumeStyle': instance.volumeStyle,
      'volumePerSong': instance.volumePerSong,
      'autoUpdateMusicFolders': instance.autoUpdateMusicFolders,
      'seekBarStyle': instance.seekBarStyle,
      'liveSeekBar': instance.liveSeekBar,
      'seekBarColor': instance.seekBarColor,
      'seekBarSize': instance.seekBarSize,
      'seekBarDensity': instance.seekBarDensity,
      'seekBarThickness': instance.seekBarThickness,
      'seekBarDim': instance.seekBarDim,
      'seekBarReact': instance.seekBarReact,
      'seekBarHead': instance.seekBarHead,
      'seekBarTimes': instance.seekBarTimes,
      'background': instance.background.toJson(),
      'relayUrl': instance.relayUrl,
      'togetherInternet': instance.togetherInternet,
      'togetherName': instance.togetherName,
      'togetherGuestControl': instance.togetherGuestControl,
      'eqDetailed': instance.eqDetailed,
      'discordPresence': instance.discordPresence,
      'discordClientId': instance.discordClientId,
      'discordCovers': instance.discordCovers,
      'discordPrismButton': instance.discordPrismButton,
      'discordCardStyle': _$DiscordCardStyleEnumMap[instance.discordCardStyle]!,
      'discordHidePaused': instance.discordHidePaused,
      'errorPopups': instance.errorPopups,
      'lyricsOffsetMs': instance.lyricsOffsetMs,
    };

const _$NormalizationModeEnumMap = {
  NormalizationMode.off: 'off',
  NormalizationMode.track: 'track',
  NormalizationMode.album: 'album',
};

const _$DiscordCardStyleEnumMap = {
  DiscordCardStyle.player: 'player',
  DiscordCardStyle.classic: 'classic',
  DiscordCardStyle.minimal: 'minimal',
};
