part of 'settings_page.dart';

/// The same topics drive navigation and search. Each one opens the controls
/// themselves. Localized aliases are searched in both supported languages.
enum _Topic {
  folders(SettingsSection.library, Icons.folder_outlined),
  maintenance(SettingsSection.library, Icons.sync_rounded),
  tags(SettingsSection.library, Icons.auto_fix_high_outlined),
  sound(SettingsSection.playback, Icons.equalizer_rounded),
  loudness(SettingsSection.playback, Icons.volume_up_outlined, detail: true),
  words(SettingsSection.playback, Icons.lyrics_outlined, detail: true),
  look(SettingsSection.appearance, Icons.palette_outlined),
  visualizer(SettingsSection.appearance, Icons.graphic_eq_rounded, detail: true),
  volume(SettingsSection.appearance, Icons.volume_down_outlined, detail: true),
  seek(SettingsSection.appearance, Icons.linear_scale_rounded, detail: true),
  seekCustom(SettingsSection.appearance, Icons.tune_rounded, detail: true),
  transfer(SettingsSection.online, Icons.playlist_add_rounded),
  services(SettingsSection.online, Icons.cloud_outlined),
  api(SettingsSection.online, Icons.key_rounded),
  offline(SettingsSection.online, Icons.download_for_offline_outlined),
  room(SettingsSection.together, Icons.groups_outlined),
  relay(SettingsSection.together, Icons.dns_outlined, detail: true),
  windows(SettingsSection.windows, Icons.desktop_windows_outlined),
  discord(SettingsSection.windows, Icons.discord_outlined, detail: true),
  keys(SettingsSection.windows, Icons.keyboard_alt_outlined, detail: true),
  lyricsWindow(SettingsSection.windows, Icons.picture_in_picture_alt_rounded, detail: true),
  sync(SettingsSection.backup, Icons.devices_rounded),
  backup(SettingsSection.backup, Icons.save_alt_rounded),
  privacy(SettingsSection.privacy, Icons.shield_outlined),
  about(SettingsSection.about, Icons.info_outline_rounded),
  problems(SettingsSection.about, Icons.bug_report_outlined, detail: true);

  const _Topic(this.section, this.icon, {this.detail = false});
  final SettingsSection section;
  final IconData icon;
  final bool detail;

  List<String> _labels(AppLocalizations s) => switch (this) {
    folders => [s.musicFolders, s.addFolder, s.discoverMusic, s.removedSongs],
    maintenance => [s.settingsLibraryCare, s.autoUpdateMusicFolders, s.rescanLibrary, s.findDuplicates],
    tags => [s.missingInfo, s.findCoversAndArtistsOnline, s.lookAgain, s.undoEverythingFound],
    sound => [s.sound, s.equalizer, s.smoothTransitions, s.crossfadeDuration, s.volumePerSong],
    loudness => [s.loudness, s.evenOutLoudness, s.measureSongsAutomatically],
    words => [s.lyrics, s.findLyricsOnline, s.lyricsTiming, s.lyricsAutoNew, s.lyricsForWholeLibrary],
    look => [s.appearance, s.langTitle, s.theme, s.background, s.reduceMotion],
    visualizer => [s.visualizer, s.vizMode, s.vizVinyl, s.vizWave, s.vizSpectrum, s.vizSensitivity, s.vizLowPower, if (Platform.isWindows) s.vizLive],
    volume => [s.volumeControl],
    seek => [s.seekBar, s.movesWithTheMusic],
    seekCustom => [
      s.seekBarCustomize,
      s.seekBarOwnColor,
      s.seekBarSize,
      s.seekBarDensity,
      s.seekBarThickness,
      s.seekBarDim,
      s.seekBarReact,
      s.seekBarHead,
      s.seekBarTimes,
      s.seekBarReset,
    ],
    transfer => [s.importPlaylists, s.settingsImportHint],
    api => [s.servicesKeys, s.apiKeysFile],
    offline => [s.settingsCache, s.offline, s.keepPlayedSongsOffline, s.servicesCacheHint],
    services => [
      s.onlineServices,
      s.settingsAccount,
      'YouTube',
      'SoundCloud',
      'Audius',
      'Apple Music',
      'Deezer',
      'Spotify',
      s.yandexLabel,
    ],
    room => [s.listenTogether, s.sessionsOverTheInternet, s.yourNameInASession],
    relay => [s.ownServerOptional],
    windows => [s.settingsWindowsGeneral, s.closeToTray, s.highPriorityTitle],
    discord => [
      s.discordStatus,
      s.findAlbumArt,
      s.discordPrismButton,
      s.discordHidePaused,
      s.discordMinimalStyle,
      s.discordSetupTitle,
    ],
    keys => [s.hotkeysTitle, s.hotkeysEnabled, s.hotkeysReset],
    lyricsWindow => [
      s.lyricsWindowTitle,
      s.lyricsWindowShow,
      s.lyricsWindowSeeThrough,
      s.lyricsWindowTextSize,
      s.lyricsShowNext,
      s.lyricsWindowLocked,
    ],
    sync => [s.deviceHub, s.syncDevices, s.pcRemote, s.deviceManual, s.deviceHint, s.syncWifi],
    backup => [s.backup, s.backUpToAFile, s.restoreFromAFile],
    privacy => [s.privacy, s.privacyPermsTitle, s.privacyNoLocationTitle],
    about => [s.about, s.tourShowAgain, s.updateCheck, s.updateAuto],
    problems => [s.errorProblems, s.errorLog],
  };
  String get title => _labels(l10n).first;
  String _aliases(AppLocalizations s) => switch (this) {
    maintenance => s.settingsFilesTerms,
    sound => s.settingsFxTerms,
    loudness => s.settingsSoundTerms,
    words => s.settingsSongWords,
    look => s.settingsLookTerms,
    seek => s.settingsSeekTerms,
    services => s.settingsNetworkTerms,
    room => s.settingsRoomTerms,
    discord => s.settingsDiscordTerms,
    keys => s.settingsHotkeyTerms,
    sync => s.deviceSearch,
    backup => s.settingsBackupTerms,
    privacy => s.settingsPrivacyTerms,
    _ => '',
  };

  static List<(_Topic, String)> find(String query) {
    final q = normalizeForSearch(query);
    if (q.isEmpty) return const [];
    final tokens = q.split(' ');
    final other = lookupAppLocalizations(Locale(l10n.localeName == 'ru' ? 'en' : 'ru'));
    final found = <(_Topic, String, int)>[];
    for (final topic in values) {
      if (!SettingsSection.visible.contains(topic.section)) continue;
      final labels = topic._labels(l10n);
      final translations = topic._labels(other);
      final source = normalizeForSearch(
        [...labels, ...translations, topic._aliases(l10n), topic._aliases(other), topic.section.label].join(' '),
      );
      if (!tokens.every(source.contains)) continue;
      var best = 0;
      var rank = 4;
      for (var i = 0; i < labels.length; i++) {
        for (final word in [labels[i], translations[i]]) {
          final text = normalizeForSearch(word);
          final score = text == q
              ? 0
              : text.startsWith(q)
              ? 1
              : text.contains(q)
              ? 2
              : tokens.any(text.contains)
              ? 3
              : 5;
          if (score < rank) {
            rank = score;
            best = i;
          }
        }
      }
      found.add((topic, labels[best], rank));
    }
    found.sort((a, b) => a.$3 != b.$3 ? a.$3.compareTo(b.$3) : a.$1.index.compareTo(b.$1.index));
    return [for (final hit in found) (hit.$1, hit.$2)];
  }
}

List<(String, List<SettingsSection>)> get _sectionGroups => [
  (l10n.settingsMusic, [SettingsSection.library, SettingsSection.playback, SettingsSection.appearance]),
  (l10n.settingsServices, [SettingsSection.online, SettingsSection.together]),
  (
    l10n.settingsSystem,
    [
      if (Platform.isWindows) SettingsSection.windows,
      SettingsSection.backup,
      SettingsSection.privacy,
      SettingsSection.about,
    ],
  ),
];

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});
  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  final search = TextEditingController();
  final focus = FocusNode();
  _Topic? detail;

  @override
  void dispose() {
    search.dispose();
    focus.dispose();
    super.dispose();
  }

  void clear() {
    focus.unfocus();
    setState(search.clear);
  }

  void show(SettingsSection section, bool wide, [_Topic? topic]) {
    final q = normalizeForSearch(search.text);
    clear();
    if (topic == _Topic.sync) {
      showDialog<void>(context: context, builder: (_) => const DeviceSyncDialog());
      return;
    }
    if (topic?.section == SettingsSection.online) {
      final service = OnlineService.values
          .where(
            (s) =>
                s != OnlineService.file &&
                (normalizeForSearch(s.label).contains(q) || s.name.toLowerCase().contains(q)),
          )
          .firstOrNull;
      final panel = switch (topic) {
        _Topic.api => 'keys',
        _Topic.offline => 'offline',
        _ => q.isEmpty ? null : service?.name,
      };
      context.go(
        topic == _Topic.transfer
            ? Routes.importPlaylists
            : Uri(path: Routes.onlineServices, queryParameters: panel == null ? null : {'panel': panel}).toString(),
      );
      return;
    }
    if (!wide) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _SectionPage(section: section, topic: topic),
        ),
      );
      return;
    }
    ref.read(selectedSettingsSectionProvider.notifier).select(section);
    setState(() => detail = topic);
  }

  @override
  Widget build(BuildContext context) {
    final selected = ref.watch(selectedSettingsSectionProvider);
    final theme = Theme.of(context);
    final query = search.text.trim();
    final matches = _Topic.find(query);
    final active = detail?.section == selected ? detail : null;
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 648 && MediaQuery.textScalerOf(context).scale(14) <= 18;
        final tight = c.maxWidth < 510;
        void open(_Topic t) => show(t.section, wide, t);
        final field = CallbackShortcuts(
          bindings: {const SingleActivator(LogicalKeyboardKey.escape): clear},
          child: TextField(
            key: const ValueKey('settings-search'),
            controller: search,
            focusNode: focus,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) {
              if (matches.isNotEmpty) open(matches.first.$1);
            },
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: l10n.settingsFind,
              isDense: true,
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              suffixIcon: search.text.isEmpty
                  ? null
                  : IconButton(tooltip: l10n.close, onPressed: clear, icon: const Icon(Icons.close_rounded, size: 18)),
            ),
          ),
        );

        Widget results() => SmoothListView(
          key: const ValueKey('settings-matches'),
          padding: EdgeInsets.fromLTRB(16, 6, wide ? 22 : 16, bottomInset(context)),
          children: [
            if (matches.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 40, 12, 16),
                child: Column(
                  children: [
                    Icon(Icons.search_off_rounded, size: 34, color: theme.colorScheme.onSurfaceVariant),
                    const SizedBox(height: 12),
                    Text(l10n.settingsFindNone, style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
                    const SizedBox(height: 6),
                    Text(l10n.settingsFindHint, style: theme.textTheme.bodySmall, textAlign: TextAlign.center),
                  ],
                ),
              )
            else
              SettingsGroup(
                children: [
                  for (final (t, label) in matches)
                    SettingsTile(
                      key: ValueKey('settings-result-${t.name}'),
                      icon: t.icon,
                      title: label,
                      subtitle: {t.section.label, if (t.title != label) t.title}.join('  ·  '),
                      chevron: true,
                      onTap: () => open(t),
                    ),
                ],
              ),
          ],
        );

        Widget narrow() => SmoothListView(
          padding: EdgeInsets.fromLTRB(16, 6, 16, bottomInset(context)),
          children: [
            for (final (caption, sections) in _sectionGroups)
              SettingsGroup(
                title: caption,
                children: [
                  for (final s in sections)
                    SettingsTile(
                      icon: s.icon,
                      title: s.label,
                      subtitle: _summary(ref, s),
                      chevron: true,
                      onTap: () => show(s, false),
                    ),
                ],
              ),
          ],
        );

        return Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            title: Text(l10n.settings),
            actions: !tight
                ? [
                    Padding(
                      padding: const EdgeInsets.only(right: 18),
                      child: SizedBox(width: (c.maxWidth * .49).clamp(240, 360), child: field),
                    ),
                  ]
                : null,
          ),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (tight) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 10), child: field),
              Expanded(
                child: !wide
                    ? query.isEmpty
                          ? narrow()
                          : results()
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            width: (c.maxWidth * .265).clamp(182, 230),
                            child: SmoothListView(
                              padding: const EdgeInsets.fromLTRB(12, 4, 0, 20),
                              children: [
                                for (final (caption, sections) in _sectionGroups) ...[
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(10, 12, 6, 6),
                                    child: Text(
                                      caption,
                                      style: theme.textTheme.labelSmall?.copyWith(
                                        color: theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                  for (final s in sections)
                                    _CategoryRow(
                                      section: s,
                                      selected: s == selected && query.isEmpty,
                                      onTap: () => show(s, true),
                                    ),
                                ],
                              ],
                            ),
                          ),
                          Expanded(
                            child: Align(
                              alignment: Alignment.topLeft,
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 776),
                                child: query.isNotEmpty
                                    ? results()
                                    : AnimatedSwitcher(
                                        duration: context.motion.d(PrismMotion.short),
                                        switchInCurve: PrismMotion.curve,
                                        child: _SectionBody(
                                          key: ValueKey((selected, active)),
                                          section: selected,
                                          topic: active,
                                          onOpen: open,
                                          onBack: () => show(selected, true),
                                          padding: EdgeInsets.fromLTRB(16, 12, 20, bottomInset(context)),
                                        ),
                                      ),
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}
