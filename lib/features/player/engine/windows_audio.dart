import 'package:just_audio_media_kit/just_audio_media_kit.dart';

/// Shared by the Windows player and its real-engine tests. Set the defaults
/// before opening either deck so changing tracks cannot change cache policy.
Future<void> initializeWindowsAudio({String? libmpv}) async {
  // Prism owns the mpv filter chain, including EQ and rubberband pitch.
  JustAudioMediaKit.pitch = false;
  JustAudioMediaKit.prefetchPlaylist = true;
  JustAudioMediaKit.title = 'Prism';
  JustAudioMediaKit.ensureInitialized(windows: true, android: false, libmpv: libmpv);
  // Stream URLs come from Prism's sources, not a process spawned by mpv.
  await JustAudioMediaKit.setGlobalProperty('ytdl', 'no');
  // media_kit enables a second, temporary on-disk cache. Some Windows
  // installations cannot create it. Keep mpv's in-memory buffer and let
  // StreamCache manage the user's persistent offline copies.
  await JustAudioMediaKit.setGlobalProperty('cache-on-disk', 'no');
}
