import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../../settings/application/settings_controller.dart';
import '../data/library_scanner.dart';
import '../../../core/platform/android_permissions.dart';

import '../application/library_providers.dart';
import '../../../l10n/l10n.dart';

/// The platform's usual music folder, if it exists.
String? defaultMusicFolder() {
  final candidate = Platform.isAndroid
      ? '/storage/emulated/0/Music'
      : (Platform.environment['USERPROFILE'] == null ? null : p.join(Platform.environment['USERPROFILE']!, 'Music'));
  return candidate != null && Directory(candidate).existsSync() ? candidate : null;
}

/// Android needs runtime permission to read audio files (READ_MEDIA_AUDIO on
/// 13+, READ_EXTERNAL_STORAGE before). Windows needs nothing.
Future<bool> ensureAudioPermission() => AndroidPermissions.requestAudioFiles();

List<String> standardAudioFolders({required String home, required bool android, String? downloads, String? cloud}) =>
    distinctMusicRoots([
      p.join(home,'Music'),
      downloads ?? p.join(home, android ? 'Download' : 'Downloads'),
      if (!android && cloud != null && cloud.isNotEmpty) p.join(cloud,'Music'),
    ]);

/// One explicit action opts the user into monitoring only these roots.
Future<void> discoverMusic(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    if (!await ensureAudioPermission()) {
      messenger?.showSnackBar(SnackBar(content:Text(l10n.prismNeedsPermissionToReadYour),
        action:SnackBarAction(label:l10n.settings,onPressed:AndroidPermissions.openSettings)));
      return;
    }
    final home = Platform.isAndroid ? '/storage/emulated/0' : Platform.environment['USERPROFILE'];
    if (home == null) throw const FileSystemException();
    String? downloads;
    if (Platform.isWindows) {
      try { downloads = (await getDownloadsDirectory())?.path; } on Object { /* use profile fallback */ }
    }
    final candidates = standardAudioFolders(home:home,android:Platform.isAndroid,
      downloads:downloads,cloud:Platform.environment['OneDrive']);
    final roots = <String>[];
    for (final path in candidates) {
      if (await Directory(path).exists()) roots.add(path);
    }
    if (!context.mounted) return;
    if (roots.isEmpty) {
      await addLibraryFolder(context,ref);
      return;
    }
    var watch = ref.read(settingsProvider).autoUpdateMusicFolders;
    final accepted = await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(
      builder:(ctx,refresh)=>AlertDialog(title:Text(l10n.discoverMusic),
        content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
          for(final path in roots) Padding(padding:const EdgeInsets.only(bottom:8),child:Text(path)),
          SwitchListTile.adaptive(contentPadding:EdgeInsets.zero,title:Text(l10n.autoUpdateMusicFolders),
            value:watch,onChanged:(v)=>refresh(()=>watch=v)),
        ])),actions:[
          TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(l10n.cancel)),
          FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(l10n.discoverMusic)),
        ])));
    if (!context.mounted || accepted != true) return;
    final scans = ref.read(scanControllerProvider.notifier);
    ref.read(settingsProvider.notifier).update((s)=>s.copyWith(autoUpdateMusicFolders:watch));
    await scans.addFolders(roots);
  } on Object {
    if (context.mounted) messenger?.showSnackBar(SnackBar(content:Text(l10n.scanFolderFailed)));
  }
}

/// Lets the user pick a folder (or uses [path]) and scans it.
Future<void> addLibraryFolder(BuildContext context, WidgetRef ref, {String? path}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (!await ensureAudioPermission()) {
    messenger?.showSnackBar(
      SnackBar(
        content: Text(l10n.prismNeedsPermissionToReadYour),
        action: SnackBarAction(label: l10n.settings, onPressed: AndroidPermissions.openSettings),
      ),
    );
    return;
  }
  final folder = path ?? await FilePicker.getDirectoryPath(dialogTitle: l10n.chooseAMusicFolder);
  if (folder == null) return;
  await ref.read(scanControllerProvider.notifier).addFolder(folder);
}
