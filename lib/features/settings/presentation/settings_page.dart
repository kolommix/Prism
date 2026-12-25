import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/app_version.dart';
import '../../../core/diagnostics/error_log.dart';
import '../../../core/motion/smooth_scroll.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/prism_theme_extensions.dart';
import '../../../core/widgets/led_dot.dart';
import '../../../l10n/l10n.dart';
import '../../audio_fx/application/eq_controller.dart';
import '../../audio_fx/application/loudness_controller.dart';
import '../../audio_fx/domain/loudness.dart';
import '../../desktop/presentation/discord_settings.dart';
import '../../hotkeys/presentation/hotkey_settings.dart';
import '../../library/application/auto_tagger.dart';
import '../../library/application/library_providers.dart';
import '../../library/data/search_text.dart';
import '../../library/domain/library_models.dart';
import '../../library/presentation/add_folder.dart';
import '../../library/presentation/removed_songs.dart';
import '../../library/presentation/widgets/library_widgets.dart';
import '../../library/presentation/widgets/rescan_folder_button.dart';
import '../../online/domain/external_track.dart';
import '../../lyrics/application/lyrics_filler.dart';
import '../../lyrics/application/lyrics_providers.dart';
import '../../lyrics/presentation/lyrics_window_settings.dart';
import '../../onboarding/presentation/welcome_tour.dart';
import '../../player/domain/seek_bar_style.dart';
import '../../player/domain/volume_style.dart';
import '../../player/presentation/widgets/waveform_seek_bar.dart';
import '../../shell/presentation/prism_logo.dart';
import '../../tools/presentation/device_sync_dialog.dart';
import '../../tools/presentation/tools_section.dart';
import '../../update/update_check.dart';
import '../../visualizer/data/live_fft.dart';
import '../../visualizer/presentation/visualizer.dart' show VisualizerPicker;
import '../application/settings_controller.dart';
import '../domain/app_settings.dart';
import 'color_picker.dart';
import 'error_log_page.dart';
import 'privacy_section.dart';
import 'settings_widgets.dart';

part 'settings_navigation.dart';

/// The settings categories, in the order they are listed.
enum SettingsSection {
  library(Icons.library_music_outlined),
  playback(Icons.graphic_eq_rounded),
  appearance(Icons.contrast_rounded),
  online(Icons.cloud_outlined),
  together(Icons.groups_outlined),
  windows(Icons.desktop_windows_outlined),
  backup(Icons.save_alt_rounded),
  privacy(Icons.shield_outlined),
  about(Icons.info_outline_rounded);

  const SettingsSection(this.icon);
  final IconData icon;

  String get label => switch (this) {
    SettingsSection.library => l10n.xLibrary,
    SettingsSection.playback => l10n.playback,
    SettingsSection.appearance => l10n.appearance,
    SettingsSection.online => l10n.onlineImport,
    SettingsSection.together => l10n.listenTogether,
    SettingsSection.windows => l10n.windows,
    SettingsSection.backup => l10n.backup,
    SettingsSection.privacy => l10n.privacy,
    SettingsSection.about => l10n.about,
  };

  static List<SettingsSection> get visible => [
    for (final s in values)
      if (s != windows || Platform.isWindows) s,
  ];
}

class _SelectedSection extends Notifier<SettingsSection> {
  @override
  SettingsSection build() => SettingsSection.library;
  void select(SettingsSection s) => state = s;
}

/// Which category the wide two-pane settings shows (kept while switching tabs).
final selectedSettingsSectionProvider = NotifierProvider<_SelectedSection, SettingsSection>(_SelectedSection.new);

/// One-line state of a category, shown under its name on phones.
String? _summary(WidgetRef ref, SettingsSection s) {
  final settings = ref.watch(settingsProvider);
  return switch (s) {
    SettingsSection.library => () {
      final folders = ref.watch(libraryFoldersProvider).value?.length ?? 0;
      final songs = ref.watch(tracksProvider.select((v) => v.value?.length)) ?? 0;
      return '${l10n.nFolders(folders)} · ${l10n.nSongs(songs)}';
    }(),
    SettingsSection.playback =>
      '${settings.crossfade == Duration.zero ? l10n.gapless : l10n.crossfadeN(settings.crossfade.inSeconds)} · ${ref.watch(eqControllerProvider.select((e) => e.settings.enabled)) ? l10n.eqOn : l10n.eqOff}',
    SettingsSection.appearance => settings.theme.name,
    SettingsSection.online => l10n.settingsOnlineHint,
    SettingsSection.together =>
      settings.togetherInternet || settings.relayUrl.isNotEmpty ? l10n.anywhere : l10n.sameWiFiOnly,
    SettingsSection.windows => l10n.settingsWindowsHint,
    SettingsSection.backup => l10n.settingsBackupHint,
    SettingsSection.privacy => l10n.settingsPrivacyHint,
    SettingsSection.about => l10n.settingsAboutHint,
  };
}

class _CategoryRow extends StatelessWidget {
  const _CategoryRow({required this.section, required this.selected, required this.onTap});
  final SettingsSection section;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = selected ? scheme.onSurface : scheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Semantics(
        selected: selected,
        button: true,
        child: Material(
          color: selected ? scheme.onSurface.withValues(alpha: .085) : Colors.transparent,
          borderRadius: context.shape.medium,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 42),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Row(
                  children: [
                    Icon(section.icon, size: 19, color: fg),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        section.label,
                        style: Theme.of(context).textTheme.bodyMedium
                            ?.copyWith(color: fg, fontWeight: selected ? FontWeight.w600 : FontWeight.w400),
                      ),
                    ),
                    if (selected) ...[const SizedBox(width: 4), const LedDot(on: true)],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionPage extends StatelessWidget {
  const _SectionPage({required this.section, this.topic});
  final SettingsSection section;
  final _Topic? topic;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(topic?.title ?? section.label)),
    body: _SectionBody(
      section: section,
      topic: topic,
      onOpen: (t) => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _SectionPage(section: section, topic: t),
        ),
      ),
      padding: EdgeInsets.fromLTRB(14, 8, 14, bottomInset(context)),
    ),
  );
}

class _SectionBody extends ConsumerWidget {
  const _SectionBody({
    super.key,
    required this.section,
    required this.padding,
    required this.onOpen,
    this.onBack,
    this.topic,
  });

  final SettingsSection section;
  final EdgeInsets padding;
  final _Topic? topic;
  final ValueChanged<_Topic> onOpen;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final parts = switch (section) {
      SettingsSection.library => _library(context, ref),
      SettingsSection.playback => _playback(context, ref),
      SettingsSection.appearance => _appearance(context, ref),
      SettingsSection.online => _online(context),
      SettingsSection.together => _together(ref),
      SettingsSection.windows => _windows(ref),
      SettingsSection.backup => _backup(context, ref),
      SettingsSection.privacy => const {_Topic.privacy: PrivacySection()},
      SettingsSection.about => _about(context, ref),
    };
    final details = parts.keys.where((p) => p.detail && p != _Topic.seekCustom).toList();
    String? value(_Topic p) {
      final s = ref.watch(settingsProvider);
      return switch (p) {
        _Topic.discord => s.discordPresence ? l10n.xOn : l10n.xOff,
        _Topic.volume => VolumeStyle.parse(s.volumeStyle).label,
        _Topic.seek => SeekBarStyle.parse(s.seekBarStyle).label,

        _Topic.relay => s.relayUrl.isEmpty ? null : l10n.xOn,
        _ => null,
      };
    }

    Widget links() => SettingsGroup(
      title: section == SettingsSection.appearance ? l10n.settingsVisualExtras : null,
      children: [
        for (final p in details)
          SettingsTile(
            key: ValueKey('settings-part-${p.name}'),
            icon: p.icon,
            title: p.title,
            chevron: true,
            trailing: value(p) == null ? null : SettingsValue(value(p)!),
            onTap: () => onOpen(p),
          ),
      ],
    );
    return SmoothListView(
      padding: padding,
      children: [
        if (topic != null) ...[
          if (onBack != null)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextButton.icon(
                  icon: const Icon(Icons.arrow_back_rounded, size: 18),
                  label: Text(topic == _Topic.seekCustom ? l10n.seekBar : section.label),
                  onPressed: topic == _Topic.seekCustom ? () => onOpen(_Topic.seek) : onBack,
                ),
              ),
            ),
          parts[topic]!,
        ] else ...[
          for (final e in parts.entries)
            if (!e.key.detail) e.value,
          if (details.isNotEmpty) links(),
        ],
      ],
    );
  }

  Map<_Topic, Widget> _library(BuildContext context, WidgetRef ref) {
    final folders = ref.watch(libraryFoldersProvider).value ?? const [];
    final scan = ref.watch(scanControllerProvider);
    final scanning = scan != null && scan is! ScanFinished;
    final songs = ref.watch(tracksProvider.select((v) => v.value?.length)) ?? 0;
    return {
      _Topic.folders: SettingsGroup(
        title: l10n.musicFolders,
        footer: l10n.musicFoldersIntro(songs),
        children: [
          for (final f in folders)
            SettingsTile(
              icon: Icons.folder_outlined,
              title: f,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  RescanFolderButton(f),
                  IconButton(
                    tooltip: l10n.removeFolder,
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () => ref.read(scanControllerProvider.notifier).removeFolder(f),
                  ),
                ],
              ),
            ),
          SettingsTile(
            icon: Icons.add_rounded,
            title: l10n.addFolder,
            enabled: !scanning,
            onTap: () => addLibraryFolder(context, ref),
          ),
          SettingsTile(
            icon: Icons.manage_search_rounded,
            title: l10n.discoverMusic,
            subtitle: l10n.discoverMusicHint,
            enabled: !scanning,
            onTap: () => discoverMusic(context, ref),
          ),
          if ((ref.watch(removedTracksProvider).value ?? const []).isNotEmpty)
            SettingsTile(
              icon: Icons.remove_circle_outline_rounded,
              title: l10n.removedSongs,
              subtitle: l10n.removedSongsCount(ref.watch(removedTracksProvider).value!.length),
              chevron: true,
              onTap: () => showRemovedSongs(context),
            ),
        ],
      ),
      _Topic.maintenance: SettingsGroup(
        title: l10n.settingsLibraryCare,
        children: [
          SettingsSwitch(
            icon: Icons.sync_rounded,
            title: l10n.autoUpdateMusicFolders,
            value: ref.watch(settingsProvider.select((s) => s.autoUpdateMusicFolders)),
            onChanged: (value) =>
                ref.read(settingsProvider.notifier).update((s) => s.copyWith(autoUpdateMusicFolders: value)),
          ),
          SettingsTile(
            icon: Icons.refresh_rounded,
            title: l10n.rescanLibrary,
            subtitle: switch (scan) {
              ScanFinished(:final added, :final updated, :final removed, :final took) =>
                l10n.lastScanNewChangedRemovedIn(added, updated, removed, fmtNum((took.inMilliseconds / 1000), 1)),
              _ => l10n.onlyNewOrChangedFilesAre,
            },
            enabled: !scanning,
            onTap: () => ref.read(scanControllerProvider.notifier).rescanAll(),
          ),
          if (scanning) const ScanBanner(),
          SettingsTile(
            icon: Icons.content_copy_outlined,
            title: l10n.findDuplicates,
            subtitle: l10n.theSameSongInSeveralFiles,
            chevron: true,
            onTap: () => context.go(Routes.duplicates),
          ),
        ],
      ),
      _Topic.tags: const _AutoFindGroup(),
    };
  }

  Map<_Topic, Widget> _playback(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final ctrl = ref.read(settingsProvider.notifier);
    final eq = ref.watch(eqControllerProvider.select((e) => e.settings));
    final fade = settings.crossfadeSeconds.clamp(0, 12);
    return {
      _Topic.sound: SettingsGroup(
        title: l10n.sound,
        children: [
          SettingsTile(
            icon: Icons.equalizer_rounded,
            title: l10n.equalizer,
            trailing: SettingsValue(eq.enabled ? eq.presetName : l10n.xOff),
            chevron: true,
            onTap: () => context.go(Routes.equalizer),
          ),
          SettingsSwitch(
            icon: Icons.compare_arrows_rounded,
            title: l10n.smoothTransitions,
            value: settings.transitionsEnabled,
            onChanged: (enabled) => ctrl.update(
              (s) => s.copyWith(
                smoothTransitions: enabled,
                crossfadeSeconds: enabled && s.smoothTransitions == null && fade == 0 ? 3 : fade,
              ),
            ),
          ),
          if (settings.transitionsEnabled) ...[
            SettingsTile(
              icon: Icons.timer_outlined,
              title: l10n.crossfadeDuration,
              trailing: SettingsValue(fade == 0 ? l10n.gapless : l10n.secondsValue(fade)),
            ),
            SettingsControl(
              child: Slider(
                value: fade.toDouble(),
                max: 12,
                divisions: 12,
                onChanged: (v) => ctrl.update((s) => s.copyWith(smoothTransitions: true, crossfadeSeconds: v.round())),
              ),
            ),
          ],
          SettingsSwitch(
            icon: Icons.tune_rounded,
            title: l10n.volumePerSong,
            subtitle: l10n.volumePerSongHint,
            value: settings.volumePerSong,
            onChanged: (v) => ctrl.update((s) => s.copyWith(volumePerSong: v)),
          ),
        ],
      ),
      _Topic.loudness: const _LoudnessGroup(),
      _Topic.words: SettingsGroup(
        title: l10n.lyrics,
        footer: l10n.sendsOnlyTitleArtistAlbumAnd,
        children: [
          SettingsSwitch(
            icon: Icons.lyrics_outlined,
            title: l10n.findLyricsOnline,
            value: settings.onlineLyrics,
            onChanged: (v) => ctrl.update((s) => s.copyWith(onlineLyrics: v)),
          ),
          SettingsSwitch(
            icon: Icons.playlist_add_check_rounded,
            title: l10n.lyricsAutoNew,
            subtitle: !settings.onlineLyrics
                ? l10n.lyricsForLibraryNeedsOnline
                : settings.lyricsForLibrary ? l10n.lyricsAutoAllHint : l10n.lyricsAutoNewHint,
            value: settings.onlineLyrics && (settings.lyricsForNewTracks || settings.lyricsForLibrary),
            onChanged: settings.onlineLyrics && !settings.lyricsForLibrary
                ? (v) => ctrl.update((s) => s.copyWith(lyricsForNewTracks: v))
                : null,
          ),
          const _LyricsForLibraryTile(),
          SettingsTile(
            icon: Icons.av_timer_rounded,
            title: l10n.lyricsTiming,
            subtitle: l10n.lyricsTimingHint,
            trailing: SettingsValue(_lyricsShift(settings.lyricsOffsetMs)),
            onTap: settings.lyricsOffsetMs == 0 ? null : () => ctrl.update((s) => s.copyWith(lyricsOffsetMs: 0)),
          ),
          SettingsControl(
            child: Slider(
              // + = lyrics earlier; the slider reads "later ← → earlier" left to right.
              value: settings.lyricsOffsetMs.clamp(-1000, 1000).toDouble(),
              min: -1000,
              max: 1000,
              divisions: 40,
              label: _lyricsShift(settings.lyricsOffsetMs),
              onChanged: (v) => ctrl.update((s) => s.copyWith(lyricsOffsetMs: v.round())),
            ),
          ),
        ],
      ),
    };
  }

  static String _lyricsShift(int ms) {
    if (ms == 0) return l10n.lyricsTimingExact;
    final s = fmtNum(ms.abs() / 1000, 2);
    return ms > 0 ? l10n.lyricsTimingEarlier(s) : l10n.lyricsTimingLater(s);
  }

  Map<_Topic, Widget> _appearance(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final ctrl = ref.read(settingsProvider.notifier);
    return {
      _Topic.look: SettingsGroup(
        children: [
          PopupMenuButton<String>(
            initialValue: settings.localeCode,
            tooltip: l10n.langTitle,
            onSelected: (v) => ctrl.update((s) => s.copyWith(localeCode: v)),
            itemBuilder: (_) => [
              for (final (code, label) in [('', l10n.langSystem), ('en', l10n.langEnglish), ('ru', l10n.langRussian)])
                CheckedPopupMenuItem(value: code, checked: code == settings.localeCode, child: Text(label)),
            ],
            child: SettingsTile(
              icon: Icons.translate_rounded,
              title: l10n.langTitle,
              trailing: SettingsValue(switch (settings.localeCode) {
                'ru' => l10n.langRussian,
                'en' => l10n.langEnglish,
                _ => l10n.langSystem,
              }),
              chevron: true,
            ),
          ),
          SettingsTile(
            icon: Icons.palette_outlined,
            title: l10n.theme,
            trailing: SettingsValue(settings.theme.name),
            chevron: true,
            onTap: () => context.go(Routes.themeEditor),
          ),
          SettingsTile(
            icon: Icons.blur_on_rounded,
            title: l10n.background,
            trailing: SettingsValue(settings.background.current.label),
            chevron: true,
            onTap: () => context.go(Routes.background),
          ),
          SettingsSwitch(
            icon: Icons.motion_photos_off_outlined,
            title: l10n.reduceMotion,
            value: settings.reduceMotion,
            onChanged: (v) => ctrl.update((s) => s.copyWith(reduceMotion: v)),
          ),
        ],
      ),
      _Topic.visualizer: SettingsGroup(
        title: l10n.visualizer,
        children: [
          const SettingsControl(child: VisualizerPicker()),
          SettingsTile(
            icon: Icons.tune_rounded,
            title: l10n.vizSensitivity,
            trailing: SettingsValue('${fmtNum(settings.visualizerSensitivity, 1)}×'),
          ),
          SettingsControl(
            child: Slider(
              value: settings.visualizerSensitivity.clamp(0.5, 2.0),
              min: 0.5,
              max: 2,
              onChanged: (v) => ctrl.update((s) => s.copyWith(visualizerSensitivity: v)),
            ),
          ),
          SettingsSwitch(
            icon: Icons.battery_saver_outlined,
            title: l10n.vizLowPower,
            subtitle: l10n.vizLowPowerHint,
            value: settings.visualizerLowPower,
            onChanged: (v) => ctrl.update((s) => s.copyWith(visualizerLowPower: v)),
          ),
          if (LiveFft.supported)
            SettingsSwitch(
              icon: Icons.mic_none_rounded,
              title: l10n.vizLive,
              subtitle: l10n.vizLiveHint,
              value: settings.visualizerLive,
              onChanged: (v) async {
                if (v && !await LiveFft.hasPermission() && context.mounted) {
                  // Say why before Android's own question about the microphone.
                  final go = await showDialog<bool>(
                    context: context,
                    useRootNavigator: true,
                    builder: (context) => AlertDialog(
                      title: Text(l10n.vizLiveAskTitle),
                      content: Text(l10n.vizLiveAskText),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.cancel)),
                        FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(l10n.privacyContinue)),
                      ],
                    ),
                  );
                  if (go != true) return;
                }
                if (v && !await LiveFft.requestPermission()) {
                  if (context.mounted) {
                    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(l10n.vizLiveRefused)));
                  }
                  return;
                }
                ctrl.update((s) => s.copyWith(visualizerLive: v));
              },
            ),
        ],
      ),
      _Topic.volume: SettingsGroup(
        title: l10n.volumeControl,
        footer: l10n.volumeControlHint,
        children: [
          for (final v in VolumeStyle.values)
            SettingsTile(
              icon: switch (v) {
                VolumeStyle.line => Icons.linear_scale_rounded,
                VolumeStyle.pill => Icons.horizontal_rule_rounded,
                VolumeStyle.bars => Icons.signal_cellular_alt_rounded,
              },
              title: v.label,
              trailing: LedDot(on: v == VolumeStyle.parse(settings.volumeStyle)),
              onTap: () => ctrl.update((x) => x.copyWith(volumeStyle: v.name)),
            ),
        ],
      ),
      _Topic.seek: SettingsGroup(
        title: l10n.seekBar,
        footer: Platform.isWindows ? l10n.rightClickTheSeekBarTo : null,
        children: [
          SettingsSwitch(
            icon: Icons.graphic_eq_rounded,
            title: l10n.movesWithTheMusic,
            subtitle: l10n.everyStyleReactsToTheSong,
            value: settings.liveSeekBar,
            onChanged: (v) => ctrl.update((x) => x.copyWith(liveSeekBar: v)),
          ),
          SettingsTile(
            key: const ValueKey('settings-part-seekCustom'),
            icon: Icons.tune_rounded,
            title: l10n.seekBarCustomize,
            subtitle: l10n.settingsSeekHint,
            chevron: true,
            onTap: () => onOpen(_Topic.seekCustom),
          ),
          for (final s in SeekBarStyle.values)
            _SeekStyleRow(
              style: s,
              selected: s == SeekBarStyle.parse(settings.seekBarStyle),
              live: settings.liveSeekBar,
              onTap: () => ctrl.update((x) => x.copyWith(seekBarStyle: s.name)),
              look: settings.seekBarLook,
            ),
        ],
      ),
      _Topic.seekCustom: const _SeekBarCustomGroup(),
    };
  }

  Map<_Topic, Widget> _online(BuildContext context) => {
    _Topic.transfer: SettingsGroup(
      children: [
        SettingsTile(
          icon: Icons.playlist_add_rounded,
          title: l10n.importPlaylists,
          subtitle: l10n.settingsImportHint,
          chevron: true,
          onTap: () => context.go(Routes.importPlaylists),
        ),
        SettingsTile(
          icon: Icons.cloud_outlined,
          title: l10n.onlineServices,
          subtitle: l10n.settingsServicesHint,
          chevron: true,
          onTap: () => context.go(Routes.onlineServices),
        ),
      ],
    ),
  };

  Map<_Topic, Widget> _together(WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final ctrl = ref.read(settingsProvider.notifier);
    return {
      _Topic.room: SettingsGroup(
        footer: l10n.sessionsOnTheSameWiFi,
        children: [
          SettingsSwitch(
            icon: Icons.public_rounded,
            title: l10n.sessionsOverTheInternet,
            subtitle: l10n.offSameWiFiOnlyNothing,
            value: settings.togetherInternet,
            onChanged: (v) => ctrl.update((s) => s.copyWith(togetherInternet: v)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(52, 4, 16, 14),
            child: TextFormField(
              initialValue: settings.togetherName,
              maxLength: 32,
              decoration: InputDecoration(
                labelText: l10n.yourNameInASession,
                hintText: l10n.theNameOfThisDevice,
                isDense: true,
                counterText: '',
              ),
              onChanged: (v) => ctrl.update((s) => s.copyWith(togetherName: v.trim())),
            ),
          ),
        ],
      ),
      _Topic.relay: SettingsGroup(
        title: l10n.ownServerOptional,
        footer: l10n.ifYouWouldRatherNotUse,
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextFormField(
              initialValue: settings.relayUrl,
              decoration: const InputDecoration(hintText: 'ws://your-server:47800/', isDense: true),
              onChanged: (v) => ctrl.update((s) => s.copyWith(relayUrl: v.trim())),
            ),
          ),
        ],
      ),
    };
  }

  Map<_Topic, Widget> _windows(WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final ctrl = ref.read(settingsProvider.notifier);
    return {
      _Topic.windows: SettingsGroup(
        children: [
          SettingsSwitch(
            icon: Icons.minimize_rounded,
            title: l10n.closeToTray,
            subtitle: l10n.keepPlayingInTheTrayWhen,
            value: settings.closeToTray,
            onChanged: (v) => ctrl.update((s) => s.copyWith(closeToTray: v)),
          ),
          SettingsSwitch(
            icon: Icons.speed_rounded,
            title: l10n.highPriorityTitle,
            subtitle: l10n.highPrioritySubtitle,
            value: settings.highPriority,
            onChanged: (v) => ctrl.update((s) => s.copyWith(highPriority: v)),
          ),
        ],
      ),
      _Topic.discord: const SettingsGroup(children: [DiscordSettings()]),
      _Topic.keys: const HotkeySettings(),
      _Topic.lyricsWindow: const LyricsWindowSettings(),
    };
  }

  Map<_Topic, Widget> _backup(BuildContext context, WidgetRef ref) => {
    _Topic.sync: SettingsGroup(
      children: [
        SettingsTile(
          icon: Icons.devices_rounded,
          title: l10n.syncDevices,
          subtitle: l10n.syncDevicesHint,
          onTap: () => showDialog<void>(context: context, builder: (_) => const DeviceSyncDialog()),
        ),
      ],
    ),
    _Topic.backup: SettingsGroup(
      footer: l10n.settingsEqThemesPlaylistsFavoritesSmart,
      children: [
        SettingsTile(
          icon: Icons.save_alt_rounded,
          title: l10n.backUpToAFile,
          onTap: () => BackupActions.backup(context, ref),
        ),
        SettingsTile(
          icon: Icons.settings_backup_restore_rounded,
          title: l10n.restoreFromAFile,
          onTap: () => BackupActions.restore(context, ref),
        ),
      ],
    ),
  };

  Map<_Topic, Widget> _about(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final songs = ref.watch(tracksProvider.select((v) => v.value?.length)) ?? 0;
    return {
      _Topic.about: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 24),
            child: Row(
              children: [
                const PrismLogo(size: 44, showName: false),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Prism', style: text.headlineSmall),
                      const SizedBox(height: 4),
                      Text(
                        l10n.versionAndSongs(songs, appVersion),
                        style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SettingsGroup(
            children: [
              SettingsTile(
                icon: Icons.waving_hand_outlined,
                title: l10n.tourShowAgain,
                subtitle: l10n.tourShowAgainHint,
                chevron: true,
                onTap: () => WelcomeTour.show(ref.context),
              ),
              SettingsTile(
                icon: Icons.system_update_alt_rounded,
                title: l10n.updateCheck,
                chevron: true,
                onTap: () => checkForUpdatesInteractive(ref.context),
              ),
              SettingsSwitch(
                icon: Icons.update_rounded,
                title: l10n.updateAuto,
                subtitle: l10n.updateAutoHint,
                value: ref.watch(settingsProvider.select((s) => s.autoCheckUpdates)),
                onChanged: (v) => ref.read(settingsProvider.notifier).update((s) => s.copyWith(autoCheckUpdates: v)),
              ),
            ],
          ),
          Text(l10n.aMusicPlayerForYourOwn, style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
          const SizedBox(height: 16),
        ],
      ),
      _Topic.problems: SettingsGroup(
        title: l10n.errorProblems,
        children: [
          ValueListenableBuilder<List<ErrorEntry>>(
            valueListenable: ErrorLog.instance.entries,
            builder: (context, entries, _) {
              final errors = entries.where((e) => e.level != ErrorLevel.note).length;
              return SettingsTile(
                icon: Icons.bug_report_outlined,
                title: l10n.errorLog,
                subtitle: errors == 0 ? l10n.errorLogSubtitleNone : l10n.errorLogSubtitle(errors),
                chevron: true,
                onTap: () => showErrorLog(context),
              );
            },
          ),
        ],
      ),
    };
  }
}

/// Finding missing covers and artists online.
class _AutoFindGroup extends ConsumerWidget {
  const _AutoFindGroup();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = ref.watch(settingsProvider.select((s) => s.autoFindInfo));
    final tagger = ref.watch(autoTaggerProvider);
    final count = ref.watch(_autoTaggedCountProvider).value ?? 0;
    final ctrl = ref.read(autoTaggerProvider.notifier);
    final String status;
    if (tagger.running) {
      status = l10n.lookingOfSongsFound(tagger.done, tagger.total, tagger.found);
    } else if (tagger.note != null) {
      status = tagger.note!;
    } else {
      status = count == 0 ? l10n.nothingFoundYet : l10n.foundInfoFor(count);
    }
    return SettingsGroup(
      title: l10n.missingInfo,
      footer: l10n.sendsOnlyTitleAndArtistTo,
      children: [
        SettingsSwitch(
          icon: Icons.auto_fix_high_rounded,
          title: l10n.findCoversAndArtistsOnline,
          subtitle: status,
          value: on,
          onChanged: (v) => ref.read(settingsProvider.notifier).update((s) => s.copyWith(autoFindInfo: v)),
        ),
        if (tagger.running && tagger.total > 0)
          SettingsControl(child: LinearProgressIndicator(value: tagger.done / tagger.total)),
        if (on)
          SettingsTile(
            icon: Icons.manage_search_rounded,
            title: l10n.lookAgain,
            subtitle: l10n.forSongsThatGotNothingSo,
            enabled: !tagger.running,
            onTap: ctrl.lookAgain,
          ),
        if (count > 0)
          SettingsTile(
            icon: Icons.undo_rounded,
            title: l10n.undoEverythingFound,
            subtitle: l10n.backToWhatYourFilesSay,
            onTap: () async {
              await ctrl.undoAll();
            },
          ),
      ],
    );
  }
}

/// "Lyrics for the whole library": the switch, what it is doing, a progress bar.
class _LyricsForLibraryTile extends ConsumerWidget {
  const _LyricsForLibraryTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final fill = ref.watch(lyricsFillerProvider);
    final saved = ref.watch(lyricsIndexProvider).value?.length ?? 0;
    final String status;
    if (!s.onlineLyrics) {
      status = l10n.lyricsForLibraryNeedsOnline;
    } else if (fill.running) {
      status = l10n.savingLyricsProgress(fill.done, fill.total, fill.found);
    } else if (fill.note != null) {
      status = fill.note!;
    } else {
      status = l10n.lyricsSavedForSongs(saved);
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SettingsSwitch(
          icon: Icons.library_music_outlined,
          title: l10n.lyricsForWholeLibrary,
          subtitle: status,
          value: s.lyricsForLibrary && s.onlineLyrics,
          onChanged: s.onlineLyrics
              ? (v) => ref.read(settingsProvider.notifier).update((x) => x.copyWith(lyricsForLibrary: v))
              : null,
        ),
        if (fill.running && fill.total > 0)
          SettingsControl(child: LinearProgressIndicator(value: fill.done / fill.total)),
      ],
    );
  }
}

final _autoTaggedCountProvider = StreamProvider<int>(
  (ref) => ref.watch(libraryRepositoryProvider).watchAutoTaggedCount(),
);

/// A seek bar style with a working sample of it.
/// Color, size and the rest of the seek bar, shown on the chosen style while
/// you change them.
class _SeekBarCustomGroup extends ConsumerWidget {
  const _SeekBarCustomGroup();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final ctrl = ref.read(settingsProvider.notifier);
    final look = s.seekBarLook;
    final scheme = Theme.of(context).colorScheme;

    List<Widget> slider(
      IconData icon,
      String title,
      double value,
      double min,
      double max,
      AppSettings Function(AppSettings, double) set, {
      double shownOver = 1,
    }) => [
      SettingsTile(icon: icon, title: title, trailing: SettingsValue('${fmtNum(value / shownOver * 100, 0)} %')),
      SettingsControl(
        child: Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          onChanged: (v) => ctrl.update((x) => set(x, v)),
        ),
      ),
    ];

    return SettingsGroup(
      title: l10n.seekBarCustomize,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
          child: SeekBarStylePreview(
            style: SeekBarStyle.parse(s.seekBarStyle),
            live: s.liveSeekBar,
            look: look,
            height: 44,
          ),
        ),
        SettingsSwitch(
          icon: Icons.palette_outlined,
          title: l10n.seekBarOwnColor,
          subtitle: l10n.seekBarOwnColorHint,
          value: s.seekBarColor != null,
          onChanged: (v) => ctrl.update((x) => x.copyWith(seekBarColor: v ? scheme.primary.toARGB32() : null)),
        ),
        if (s.seekBarColor != null)
          ColorPickerTile(
            title: l10n.seekBarColor,
            color: Color(s.seekBarColor!),
            onChanged: (c) => ctrl.update((x) => x.copyWith(seekBarColor: c.toARGB32())),
          ),
        ...slider(
          Icons.height_rounded,
          l10n.seekBarSize,
          s.seekBarSize,
          0.6,
          1.6,
          (x, v) => x.copyWith(seekBarSize: v),
        ),
        ...slider(
          Icons.bar_chart_rounded,
          l10n.seekBarDensity,
          s.seekBarDensity,
          0.5,
          2,
          (x, v) => x.copyWith(seekBarDensity: v),
        ),
        ...slider(
          Icons.line_weight_rounded,
          l10n.seekBarThickness,
          s.seekBarThickness,
          0.5,
          2,
          (x, v) => x.copyWith(seekBarThickness: v),
        ),
        ...slider(
          Icons.brightness_low_rounded,
          l10n.seekBarDim,
          s.seekBarDim,
          0.05,
          0.6,
          (x, v) => x.copyWith(seekBarDim: v),
          shownOver: 0.18,
        ),
        if (s.liveSeekBar)
          ...slider(
            Icons.graphic_eq_rounded,
            l10n.seekBarReact,
            s.seekBarReact,
            0,
            2,
            (x, v) => x.copyWith(seekBarReact: v),
          ),
        SettingsSwitch(
          icon: Icons.vertical_align_center_rounded,
          title: l10n.seekBarHead,
          value: s.seekBarHead,
          onChanged: (v) => ctrl.update((x) => x.copyWith(seekBarHead: v)),
        ),
        SettingsSwitch(
          icon: Icons.schedule_rounded,
          title: l10n.seekBarTimes,
          value: s.seekBarTimes,
          onChanged: (v) => ctrl.update((x) => x.copyWith(seekBarTimes: v)),
        ),
        SettingsTile(
          icon: Icons.restart_alt_rounded,
          title: l10n.seekBarReset,
          enabled: !look.isDefault,
          onTap: () => ctrl.update(
            (x) => x.copyWith(
              seekBarColor: null,
              seekBarSize: 1,
              seekBarDensity: 1,
              seekBarThickness: 1,
              seekBarDim: 0.18,
              seekBarReact: 1,
              seekBarHead: true,
              seekBarTimes: true,
            ),
          ),
        ),
      ],
    );
  }
}

class _SeekStyleRow extends StatelessWidget {
  const _SeekStyleRow({
    required this.style,
    required this.selected,
    required this.live,
    required this.onTap,
    required this.look,
  });

  final SeekBarLook look;

  final SeekBarStyle style;
  final bool selected;
  final bool live;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(style.label, style: text.bodyLarge?.copyWith(fontSize: 15))),
                LedDot(on: selected),
              ],
            ),
            const SizedBox(height: 2),
            Text(style.description, style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 12),
            SeekBarStylePreview(style: style, live: live, look: look),
          ],
        ),
      ),
    );
  }
}

/// Loudness normalization: mode, automatic measuring and library analysis.
class _LoudnessGroup extends ConsumerWidget {
  const _LoudnessGroup();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final ctrl = ref.read(settingsProvider.notifier);
    final progress = ref.watch(loudnessControllerProvider);
    final missing = ref.watch(tracksWithoutLoudnessProvider).value ?? 0;
    final available = ref.watch(loudnessAnalyzerProvider).available;
    return SettingsGroup(
      title: l10n.loudness,
      footer: l10n.usesReplaygainTagsOrMeasuresSongs,
      children: [
        SettingsTile(
          icon: Icons.volume_up_outlined,
          title: l10n.evenOutLoudness,
          trailing: SegmentedButton<NormalizationMode>(
            segments: [
              ButtonSegment(value: NormalizationMode.off, label: Text(l10n.xOff)),
              ButtonSegment(value: NormalizationMode.track, label: Text(l10n.song2)),
              ButtonSegment(value: NormalizationMode.album, label: Text(l10n.album)),
            ],
            selected: {settings.normalization},
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            onSelectionChanged: (s) => ctrl.update((x) => x.copyWith(normalization: s.first)),
          ),
        ),
        SettingsSwitch(
          icon: Icons.auto_mode_rounded,
          title: l10n.measureSongsAutomatically,
          subtitle: l10n.whenASongWithoutReplaygainTags,
          value: settings.autoAnalyzeLoudness,
          onChanged: available ? (v) => ctrl.update((x) => x.copyWith(autoAnalyzeLoudness: v)) : null,
        ),
        SettingsTile(
          icon: Icons.analytics_outlined,
          title: progress == null ? l10n.measureTheWholeLibrary : l10n.measuringOf(progress.done + 1, progress.total),
          subtitle: progress != null
              ? null
              : (available ? l10n.notMeasuredYet(missing) : l10n.ffmpegIsMissingOnThisDevice),
          enabled: progress != null || (available && missing > 0),
          onTap: progress == null ? ref.read(loudnessControllerProvider.notifier).analyzeLibrary : null,
          trailing: progress == null
              ? null
              : IconButton(
                  tooltip: l10n.stop,
                  icon: const Icon(Icons.stop_rounded),
                  onPressed: ref.read(loudnessControllerProvider.notifier).cancel,
                ),
        ),
        if (progress != null)
          SettingsControl(
            child: LinearProgressIndicator(value: progress.total == 0 ? null : progress.done / progress.total),
          ),
      ],
    );
  }
}
