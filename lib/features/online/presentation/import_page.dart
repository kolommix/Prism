import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/motion/smooth_scroll.dart';
import '../../../core/router/app_router.dart';
import '../../../core/widgets/artwork.dart';
import '../../../core/widgets/led_dot.dart';
import '../../library/presentation/widgets/library_widgets.dart';
import '../../playlists/presentation/playlist_dialogs.dart';
import '../application/import_flow.dart';
import '../application/online_providers.dart';
import '../data/import_repository.dart';
import '../data/photo_reader.dart';
import '../domain/photo_songs.dart';
import 'file_transfers.dart';
import '../domain/external_track.dart';
import '../domain/import_intake.dart';
import '../domain/link_parser.dart';
import '../domain/matching.dart';
import '../domain/online_error.dart';
import '../../../core/diagnostics/error_log.dart';
import '../../../core/diagnostics/error_ui.dart';
import '../services/music_service_module.dart';
import 'terms_notes.dart';
import '../../../l10n/l10n.dart';

import '../../playlists/application/share_inbox.dart';

/// The one Import screen: paste a link, or drop or pick a file. The service is
/// worked out from what you give it. No preview step: the songs start arriving
/// in a playlist right away and are saved into the library as they are found.
class ImportPage extends ConsumerStatefulWidget {
  const ImportPage({super.key});

  @override
  ConsumerState<ImportPage> createState() => _ImportPageState();
}

class _ImportPageState extends ConsumerState<ImportPage> {
  final _link = TextEditingController();
  late final AppLifecycleListener _lifecycle;

  /// Copied links already answered this session, so they aren't offered again.
  static final _handledClips = <String>{};

  /// What the box holds, understood.
  ImportInput _input = const UnknownInput();

  /// A playlist link found in the clipboard, offered with one tap.
  String? _clip;

  /// What is being read right now.
  String? _busy;

  /// What went wrong, and how to try the same thing again.
  ImportProblem? _problem;
  ErrorEntry? _problemEntry;
  VoidCallback? _retry;

  bool _advancedOpen = false;
  int _jobPage = 0;

  @override
  void initState() {
    super.initState();
    _link.addListener(_onText);
    _lifecycle = AppLifecycleListener(onResume: _checkClipboard);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkClipboard();
      _openInbox();
    });
    ref.listenManual(importInboxProvider, (_, next) {
      if (next.isNotEmpty) _openInbox();
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _link.dispose();
    super.dispose();
  }

  void _onText() {
    // Rebuild on every change: the hint and the clear button follow the text.
    setState(() {
      _input = classifyImportText(_link.text);
      _problem = null;
    });
  }

  /// A copied playlist link is offered, never imported by itself.
  Future<void> _checkClipboard() async {
    try {
      final clip = await Clipboard.getData(Clipboard.kTextPlain);
      final text = clip?.text?.trim() ?? '';
      if (!mounted || text.isEmpty || text.length > 16000 || _handledClips.contains(text)) return;
      final isList = switch (classifyImportText(text)) {
        SharedPlaylistInput() => true,
        ServiceLinkInput(:final link) => link.isList,
        _ => false,
      };
      if (!isList) {
        if (_clip != null) setState(() => _clip = null);
        return;
      }
      if (classifyImportText(text) case ServiceLinkInput(:final link)) {
        final earlier = await ref.read(importRepositoryProvider).jobForSource(link.canonicalUrl);
        if (earlier != null) return;
      }
      if (mounted) setState(() => _clip = text);
    } on Object {
      // No clipboard access: nothing to offer.
    }
  }

  void _dismissClip() {
    final c = _clip;
    if (c != null) _handledClips.add(c);
    setState(() => _clip = null);
  }

  /// Things that came from outside: share sheet, drag and drop, liner:// links.
  Future<void> _openInbox() async {
    for (final r in ref.read(importInboxProvider.notifier).takeAll()) {
      if (!mounted) return;
      if (r.photos.isNotEmpty) {
        await _importPhotos(r.photos);
      } else if (r.fileName != null) {
        await _importFile(r.fileName!, r.fileText ?? '');
      } else {
        await _importText(r.text ?? '');
      }
    }
  }

  /// Reads, starts, and shows the result. Errors stay on this screen with a next step.
  Future<void> _run(
    String label,
    Future<List<ImportedList>> Function() read, {
    ParsedLink? link,
    VoidCallback? retry,
  }) async {
    setState(() {
      _busy = label;
      _problem = null;
      _retry = retry;
    });
    try {
      final flow = ref.read(importFlowProvider);
      Future<bool> confirm(ResyncResult change) => mounted ? confirmImportSync(context, change) : Future.value(false);
      final ids = link != null
          ? [await flow.startLink(link, confirm: confirm)]
          : await flow.start(await read(), confirm: confirm);
      if (!mounted) return;
      _link.clear();
      setState(() => _busy = null);
      if (ids.length == 1) context.go(Routes.importJob(ids.single));
    } on Object catch (e, st) {
      if (!mounted) return;
      final problem = importProblemFor(e, link: link);
      _problemEntry = ErrorLog.instance.record(
        e,
        st,
        where: 'import · ${link?.service.label ?? 'file'}',
        message: problem.message,
      );
      setState(() {
        _busy = null;
        _problem = problem;
        if (_problem!.step == ImportNextStep.advanced) _advancedOpen = true;
      });
    }
  }

  Future<void> _importText(String text) async {
    final flow = ref.read(importFlowProvider);
    final input = classifyImportText(text);
    final link = input is ServiceLinkInput ? input.link : null;
    await _run(
      l10n.reading(link?.service.label ?? l10n.link),
      () => flow.readText(text),
      link: link,
      retry: () => _importText(text),
    );
  }

  Future<void> _importFile(String name, String text) {
    final flow = ref.read(importFlowProvider);
    return _run(l10n.reading(name), () => flow.parseFile(name, text));
  }

  /// Screenshots or photos of a playlist: the song names in them are read here.
  Future<void> _importPhotos(List<String> paths) {
    final flow = ref.read(importFlowProvider);
    return _run(l10n.photoReading(paths.length), () => flow.readPhotos(paths), retry: () => _importPhotos(paths));
  }

  Future<void> _pickPhotos() async {
    final files = await FilePicker.pickFiles(
      dialogTitle: l10n.photoPickTitle,
      type: Platform.isAndroid ? FileType.image : FileType.custom,
      allowedExtensions: Platform.isAndroid ? null : photoExtensions,
    );
    final paths = [for (final f in files) ?f.path];
    if (paths.isEmpty || !mounted) return;
    await _importPhotos(paths);
  }

  Future<void> _submit() async {
    if (_input is UnknownInput) return;
    await _importText(_link.text);
  }

  Future<void> _acceptClip() async {
    final c = _clip;
    if (c == null) return;
    _handledClips.add(c);
    setState(() => _clip = null);
    await _importText(c);
  }

  Future<void> _pickFile() async {
    final file = await FilePicker.pickFile(
      dialogTitle: l10n.importAPlaylistFile,
      type: FileType.custom,
      allowedExtensions: importFileExtensions,
    );
    if (file == null || !mounted) return;
    final bytes = await file.readAsBytes();
    await _importFile(file.path ?? file.name, decodeImportBytes(bytes));
  }

  Widget _box(BuildContext context, {required Widget child}) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.onSurface.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.onSurface.withValues(alpha: 0.08)),
      ),
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(onlineRevisionProvider);
    final hub = ref.watch(onlineHubProvider);
    final rows = ref.watch(importJobsProvider(_jobPage)).value ?? const <ImportJob>[];
    final jobs = rows.take(40);
    final active = jobs.where((j) => j.reading || j.pending > 0).toList();
    final history = jobs.where((j) => !j.reading && j.pending == 0).toList();
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final input = _input;
    final empty = _link.text.trim().isEmpty;
    final known = input is! UnknownInput;
    final parsed = input is ServiceLinkInput ? input.link : null;
    final needsSetUp = parsed?.service == OnlineService.soundcloud && hub.module(OnlineService.soundcloud) == null;

    final String hint;
    if (empty) {
      hint = l10n.importSupported;
    } else if (input is SharedPlaylistInput) {
      hint = l10n.shareRecognized;
    } else if (input is FileInput) {
      hint = input.path;
    } else if (parsed == null) {
      hint = l10n.notALinkPrismCanRead;
    } else if (needsSetUp) {
      hint = l10n.importErrorNeedsKey(parsed.service.label);
    } else {
      hint = describeLink(parsed);
    }

    final clip = _clip;
    final clipLink = clip == null ? null : classifyImportText(clip);
    final busy = _busy;
    final problem = _problem;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(backgroundColor: Colors.transparent, title: Text(l10n.xImport)),
      body: SmoothListView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, bottomInset(context)),
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (clip != null) ...[
                  _box(
                    context,
                    child: Row(
                      children: [
                        Icon(Icons.content_paste_rounded, size: 20, color: scheme.onSurfaceVariant),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(l10n.importClipboardAsk, style: text.titleSmall),
                              const SizedBox(height: 2),
                              Text(
                                clipLink is ServiceLinkInput ? describeLink(clipLink.link) : l10n.shareRecognized,
                                style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(onPressed: busy == null ? _acceptClip : null, child: Text(l10n.xImport)),
                        IconButton(
                          tooltip: l10n.close,
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: _dismissClip,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                _box(
                  context,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _link,
                              onSubmitted: (_) => _submit(),
                              decoration: InputDecoration(
                                hintText: l10n.pasteALink,
                                prefixIcon: const Icon(Icons.link_rounded, size: 20),
                                suffixIcon: _link.text.isEmpty
                                    ? null
                                    : IconButton(
                                        tooltip: l10n.clear,
                                        icon: const Icon(Icons.close_rounded, size: 18),
                                        onPressed: _link.clear,
                                      ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          FilledButton(
                            onPressed: known && busy == null ? _submit : null,
                            style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                            child: Text(l10n.xImport),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: LedDot(on: known && !needsSetUp),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              hint,
                              style: text.bodySmall?.copyWith(
                                color: known && !needsSetUp ? scheme.onSurface : scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Divider(height: 1, color: scheme.onSurface.withValues(alpha: 0.08)),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              Platform.isWindows ? l10n.importFileOrDrop : l10n.importFileHint,
                              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ),
                          const SizedBox(width: 12),
                          OutlinedButton.icon(
                            onPressed: busy == null ? _pickFile : null,
                            icon: const Icon(Icons.upload_file_rounded, size: 18),
                            label: Text(l10n.chooseFile),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const FileTransfers(),
                      if (PhotoReader.supported) ...[
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                Platform.isWindows ? l10n.photoHintDrop : l10n.photoHint,
                                style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ),
                            const SizedBox(width: 12),
                            OutlinedButton.icon(
                              onPressed: busy == null ? _pickPhotos : null,
                              icon: const Icon(Icons.image_outlined, size: 18),
                              label: Text(l10n.photoButton),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                if (busy != null) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                      const SizedBox(width: 12),
                      Expanded(child: Text(busy, style: text.bodyMedium)),
                    ],
                  ),
                ],
                if (problem != null) ...[
                  const SizedBox(height: 12),
                  _box(
                    context,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(problem.message, style: text.bodyMedium),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            if (problem.step != ImportNextStep.none) ...[
                              OutlinedButton(
                                onPressed: switch (problem.step) {
                                  ImportNextStep.tryAgain => _retry,
                                  ImportNextStep.chooseFile => _pickFile,
                                  ImportNextStep.advanced => () => context.go(Routes.onlineServices),
                                  ImportNextStep.none => null,
                                },
                                child: Text(switch (problem.step) {
                                  ImportNextStep.tryAgain => l10n.tryAgain,
                                  ImportNextStep.chooseFile => l10n.chooseFile,
                                  _ => l10n.setUp,
                                }),
                              ),
                            ],
                            TextButton.icon(
                              icon: const Icon(Icons.copy_rounded, size: 16),
                              label: Text(l10n.errorCopyButton),
                              onPressed: () =>
                                  copyErrorReport(only: _problemEntry, messenger: ScaffoldMessenger.maybeOf(context)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Material(
                  type: MaterialType.transparency,
                  child: ListTile(
                    leading: const Icon(Icons.fact_check_outlined),
                    title: Text(l10n.importReview),
                    subtitle: Text(l10n.importReviewHint),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.go(Routes.importReview),
                  ),
                ),
                if (active.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(l10n.importActive, style: text.titleSmall),
                  for (final j in active) ImportJobTile(key: ValueKey(j.id), job: j),
                ],
                if (jobs.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(l10n.importRecent, style: text.titleSmall?.copyWith(color: scheme.onSurfaceVariant)),
                  for (final j in history) ImportJobTile(key: ValueKey(j.id), job: j),
                ],
                const SizedBox(height: 16),
                if (_jobPage > 0 || rows.length > 40)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        tooltip: l10n.importPrevious,
                        onPressed: _jobPage == 0 ? null : () => setState(() => _jobPage--),
                        icon: const Icon(Icons.chevron_left),
                      ),
                      Text('${_jobPage + 1}'),
                      IconButton(
                        tooltip: l10n.importNext,
                        onPressed: rows.length <= 40 ? null : () => setState(() => _jobPage++),
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                _box(
                  context,
                  child: Material(
                    type: MaterialType.transparency,
                    child: ExpansionTile(
                      key: ValueKey(_advancedOpen),
                      initiallyExpanded: _advancedOpen,
                      tilePadding: EdgeInsets.zero,
                      title: Text(l10n.importAccounts, style: text.titleMedium),
                      subtitle: Text(
                        'Spotify · Google / YouTube · SoundCloud · Apple Music · Deezer · ${OnlineService.yandex.label}',
                        style: text.bodySmall,
                      ),
                      children: [
                        for (final s in OnlineService.values)
                          if (s != OnlineService.file) _AccountCard(s),
                        TextButton.icon(
                          icon: const Icon(Icons.tune_rounded),
                          label: Text(l10n.onlineServices),
                          onPressed: () => context.go(Routes.onlineServices),
                        ),
                        const TermsNotesTile(),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Future<bool> confirmImportSync(BuildContext context, ResyncResult change) async {
  if (!context.mounted) return false;
  return await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(l10n.importSyncChanges),
          content: Text(
            '${l10n.importAdded}  +${change.added}\n${l10n.importRemoved}  −${change.removed}\n${l10n.importMoved}  ${change.moved}\n\n${l10n.importSyncNotice}',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(l10n.cancel)),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(l10n.importResync)),
          ],
        ),
      ) ??
      false;
}

class _AccountCard extends ConsumerStatefulWidget {
  const _AccountCard(this.service);
  final OnlineService service;
  @override
  ConsumerState<_AccountCard> createState() => _AccountCardState();
}

class _AccountCardState extends ConsumerState<_AccountCard> {
  bool busy = false;
  String? issue;
  Future<void> _act(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      issue = null;
    });
    try {
      await action();
    } on Object catch (e) {
      if (mounted) issue = describeOnlineError(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _pick(MusicServiceModule module, {bool album = false, bool likes = false}) async {
    final flow = ref.read(importFlowProvider);
    final selected = <RemotePlaylistInfo>[];
    if (!likes) {
      final items = await (album ? module.savedAlbums() : module.myPlaylists());
      if (!mounted) return;
      final picked = await showModalBottomSheet<List<RemotePlaylistInfo>>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        builder: (_) => _PickListsSheet(title: album ? l10n.savedAlbums : l10n.playlists, items: items),
      );
      if (picked == null || picked.isEmpty) return;
      selected.addAll(picked);
    }
    final ids = <int>[];
    Object? error;
    for (final stream in [
      if (likes) module.likesPages(),
      for (final info in selected) module.collectionPages(info, album: album),
    ]) {
      try {
        ids.add(
          await flow.startPages(
            stream,
            confirm: (change) => mounted ? confirmImportSync(context, change) : Future.value(false),
          ),
        );
      } on Object catch (e) {
        error = e;
      }
    }
    if (error != null) throw error;
    if (mounted && ids.length == 1) context.go(Routes.importJob(ids.single));
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.service;
    final hub = ref.watch(onlineHubProvider);
    final module = hub.module(s);
    final linksOnly = const {OnlineService.appleMusic, OnlineService.deezer, OnlineService.yandex}.contains(s);
    final desktopOnly = s == OnlineService.youtube && Platform.isAndroid;
    final login = !linksOnly && !desktopOnly && module != null && module.features.contains(ModuleFeature.login);
    final account = login ? ref.watch(accountProvider(s)) : null;
    final user = account?.value;
    final features = module?.features ?? const <ModuleFeature>{};
    final details = switch (s) {
      OnlineService.spotify => l10n.importStepsSpotify,
      OnlineService.soundcloud => l10n.importStepsSoundcloud,
      OnlineService.youtube => desktopOnly ? l10n.importDesktopOnly : l10n.importStepsYoutube,
      _ => l10n.importLinksOnly,
    };
    final subtitle = linksOnly
        ? l10n.importLinksOnly
        : desktopOnly
        ? l10n.importDesktopOnly
        : !login
        ? l10n.importCheckAccess
        : account!.isLoading
        ? l10n.checking
        : user != null
        ? l10n.connectedAs(user.name)
        : account.hasError
        ? describeOnlineError(account.error!)
        : l10n.importNotConnected;
    final text = Theme.of(context).textTheme;
    return ExpansionTile(
      leading: user?.avatar != null
          ? Artwork(path: user!.avatar, size: 36, seed: s.name)
          : Icon(linksOnly ? Icons.link_rounded : Icons.account_circle_outlined),
      title: Text(s == OnlineService.youtube ? 'Google / YouTube' : s.label, style: text.titleSmall),
      subtitle: Text(subtitle, style: text.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
      childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      expandedAlignment: Alignment.centerLeft,
      children: [
        if (busy) Text(l10n.loading(s.label), style: text.bodySmall),
        if (issue != null) Text(issue!, style: text.bodySmall?.copyWith(color: Theme.of(context).colorScheme.error)),
        if (!login)
          Text(linksOnly ? l10n.importFileHint : details, style: text.bodySmall)
        else ...[
          if (s == OnlineService.spotify || s == OnlineService.youtube)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(l10n.importApiNotice, style: text.bodySmall),
            ),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              if (features.contains(ModuleFeature.myPlaylists))
                ActionChip(
                  label: Text(l10n.playlists),
                  onPressed: user == null || busy ? null : () => _act(() => _pick(module)),
                ),
              if (features.contains(ModuleFeature.likes))
                ActionChip(
                  label: Text(s == OnlineService.youtube ? l10n.likedVideos : l10n.likedSongs),
                  onPressed: user == null || busy ? null : () => _act(() => _pick(module, likes: true)),
                ),
              if (features.contains(ModuleFeature.savedAlbums))
                ActionChip(
                  label: Text(l10n.savedAlbums),
                  onPressed: user == null || busy ? null : () => _act(() => _pick(module, album: true)),
                ),
            ],
          ),
          Wrap(
            spacing: 8,
            children: [
              TextButton(
                onPressed: busy
                    ? null
                    : () => _act(() async {
                        try {
                          await module.connect();
                        } finally {
                          hub.notify();
                        }
                      }),
                child: Text(user == null ? l10n.connect : l10n.importReconnect),
              ),
              if (user != null || account!.hasError)
                TextButton(
                  onPressed: busy
                      ? null
                      : () => _act(() async {
                          await ref.read(importFlowProvider).disconnect(module);
                        }),
                  child: Text(l10n.disconnect),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _PickListsSheet extends StatefulWidget {
  const _PickListsSheet({required this.title, required this.items});
  final String title;
  final List<RemotePlaylistInfo> items;

  @override
  State<_PickListsSheet> createState() => _PickListsSheetState();
}

class _PickListsSheetState extends State<_PickListsSheet> {
  final _picked = <String>{};
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final list = widget.items.where((p) => '${p.name} ${p.owner ?? ''}'.toLowerCase().contains(_query)).toList();
    final total = widget.items.where((i) => _picked.contains(i.id)).fold(0, (n, i) => n + (i.trackCount ?? 0));
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.75,
        child: Column(
          children: [
            ListTile(
              title: Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
              subtitle: total == 0 ? null : Text(l10n.nSongs(total)),
              trailing: FilledButton(
                onPressed: _picked.isEmpty
                    ? null
                    : () => Navigator.pop(context, widget.items.where((i) => _picked.contains(i.id)).toList()),
                child: Text(l10n.xImport2(_picked.length)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: l10n.search),
                onChanged: (q) => setState(() => _query = q.trim().toLowerCase()),
              ),
            ),
            Expanded(
              child: list.isEmpty
                  ? Center(child: Text(l10n.nothingHere))
                  : ListView.builder(
                      itemCount: list.length,
                      itemBuilder: (_, i) {
                        final p = list[i];
                        return CheckboxListTile(
                          value: _picked.contains(p.id),
                          onChanged: (v) => setState(() => v == true ? _picked.add(p.id) : _picked.remove(p.id)),
                          secondary: Artwork(
                            path: p.artworkUrl,
                            size: 44,
                            seed: p.name,
                            icon: Icons.queue_music_rounded,
                          ),
                          title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text([if (p.trackCount != null) l10n.nSongs(p.trackCount!), ?p.owner].join(' · ')),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Row for one import: what happened, one tap to sync it with its source.
class ImportJobTile extends ConsumerStatefulWidget {
  const ImportJobTile({super.key, required this.job});
  final ImportJob job;

  @override
  ConsumerState<ImportJobTile> createState() => _ImportJobTileState();
}

class _ImportJobTileState extends ConsumerState<ImportJobTile> {
  bool _syncing = false;

  Future<void> _sync() async {
    setState(() => _syncing = true);
    try {
      await ref.read(importFlowProvider).resync(widget.job, confirm: (change) => confirmImportSync(context, change));
    } on Object catch (e, st) {
      if (mounted) showErrorSnack(context, importProblemFor(e).message, error: e, stack: st, where: 'import re-sync');
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final job = widget.job;
    final runner = ref.read(importRunnerProvider.notifier);
    final running = ref.watch(importRunnerProvider.select((_) => runner.isRunning(job.id)));
    final status = switch (job.state) {
      _ when job.problem != null => l10n.importIncomplete,
      _ when job.held && job.reading => l10n.pausedLeft(job.pending),
      _ when job.reading => l10n.importReadingPages,
      _ when running => l10n.matching(job.total - job.pending, job.total),
      ImportJobState.paused => '${l10n.pausedLeft(job.pending)}${job.message == null ? '' : ' · ${job.message}'}',
      ImportJobState.matching => l10n.stoppedLeftTapToResume(job.pending),
      ImportJobState.review => l10n.ofMatchedReadyToSave(job.matched, job.total),
      ImportJobState.done => l10n.ofMatchedSaved(job.matched, job.total),
    };
    return Material(
      type: MaterialType.transparency,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        leading: SizedBox(width: 40, child: Icon(running ? Icons.sync_rounded : Icons.playlist_add_check_rounded)),
        title: Text(job.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          '${job.origin.label} · ${dateShort(job.updatedAt)} · $status',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        onTap: () => context.go(Routes.importJob(job.id)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (ImportFlow.canResync(job))
              IconButton(
                tooltip: l10n.importResync,
                icon: const Icon(Icons.sync_rounded),
                onPressed: _syncing || running || job.reading ? null : _sync,
              ),
            PopupMenuButton<String>(
              onSelected: (v) async {
                if (v == 'delete' && await confirmDelete(context, l10n.thisImportThePlaylistStays)) {
                  final repo = ref.read(importRepositoryProvider);
                  await ref.read(importFlowProvider).cancel(job.id);
                  await repo.deleteJob(job.id);
                }
              },
              itemBuilder: (_) => [PopupMenuItem(value: 'delete', child: Text(l10n.deleteImport))],
            ),
          ],
        ),
      ),
    );
  }
}

/// "High" / "Medium" / "Low – check it" badge.
class ConfidenceChip extends StatelessWidget {
  const ConfidenceChip({super.key, required this.level, this.value});
  final MatchConfidence level;
  final double? value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (bg, fg) = switch (level) {
      MatchConfidence.high => (scheme.primaryContainer, scheme.onPrimaryContainer),
      MatchConfidence.medium => (scheme.secondaryContainer, scheme.onSecondaryContainer),
      MatchConfidence.low => (scheme.tertiaryContainer, scheme.onTertiaryContainer),
      MatchConfidence.none => (scheme.errorContainer, scheme.onErrorContainer),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Text(
        value == null || level == MatchConfidence.none ? level.label : '${level.label} ${(value! * 100).round()}%',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: fg),
      ),
    );
  }
}
