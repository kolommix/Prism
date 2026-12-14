import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../l10n/l10n.dart';
import '../../application/library_providers.dart';

class RescanFolderButton extends ConsumerWidget {
  const RescanFolderButton(this.path, {super.key});

  final String path;

  @override
  Widget build(BuildContext context, WidgetRef ref) => IconButton(
    tooltip: l10n.rescanMusicFolder,
    icon: const Icon(Icons.refresh_rounded, size: 20),
    onPressed: () async {
      final messenger = ScaffoldMessenger.maybeOf(context);
      try {
        await ref.read(scanControllerProvider.notifier).rescanFolder(path);
      } on Object {
        messenger?.showSnackBar(SnackBar(content: Text(l10n.scanFolderFailed)));
      }
    },
  );
}
