import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../l10n/l10n.dart';
import '../data/oauth.dart';
import '../data/yandex_disk.dart';

class DiskDialog extends StatefulWidget {
  const DiskDialog({super.key, required this.disk, required this.launch, this.publicKey});
  final String? publicKey;
  final YandexDisk disk;
  final BrowserLauncher launch;

  @override
  State<DiskDialog> createState() => _DiskDialogState();
}

class _DiskDialogState extends State<DiskDialog> {
  final files = <String, DiskAudio>{};
  final selected = <String>{};
  int? offset = 0;
  bool busy = false, failed = false, connected = false;
  String? code;
  String query = '';
  YandexDisk? temporary;
  bool get configured => temporary != null || widget.disk.configured;

  Future<void> chooseConfig() async {
    final file = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['json']);
    if (file == null || !mounted) return;
    final bytes = <int>[];
    await for (final block in file.readAsByteStream().timeout(const Duration(seconds: 15))) {
      if (bytes.length + block.length > YandexDisk.configLimit) throw const FormatException();
      bytes.addAll(block);
    }
    if (mounted) temporary = widget.disk.withClientFile(bytes);
  }

  @override
  void initState() {
    super.initState();
    run(() async {
      connected = widget.publicKey != null || await widget.disk.connected();
      if (mounted && connected) await load();
    });
  }

  Future<void> run(Future<void> Function() task) async {
    if (busy) return;
    setState(() {
      busy = true;
      failed = false;
    });
    try {
      await task();
    } on Object {
      if (mounted) {
        failed = true;
        try {
          connected = widget.publicKey != null || await widget.disk.connected();
        } on Object {
          connected = false;
        }
        if (!connected) reset();
      }
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          code = null;
        });
      }
    }
  }

  void reset() {
    connected = false;
    files.clear();
    selected.clear();
    offset = 0;
    query = '';
  }

  Future<void> load() async {
    final page = await widget.disk.list(offset!, publicKey: widget.publicKey);
    for (final f in page.files) {
      files[f.path] = f;
    }
    offset = page.next;
  }

  Future<void> login() async {
    final client = temporary ?? widget.disk;
    final challenge = await client.start();
    if (!mounted) return;
    setState(() => code = challenge.code);
    final timer = Stopwatch()..start();
    bool active() =>
        mounted && ModalRoute.of(context)?.isActive == true && timer.elapsed.inSeconds < challenge.lifetime;
    while (active()) {
      await Future<void>.delayed(Duration(seconds: challenge.interval));
      if (!active()) break;
      if (await client.poll(challenge, active: active)) {
        temporary = null;
        if (!mounted) return;
        setState(() {
          connected = true;
          code = null;
        });
        await load();
        return;
      }
    }
    if (mounted) failed = true;
  }

  @override
  Widget build(BuildContext context) {
    final shown = files.values
        .where((f) => f.name.toLowerCase().contains(query) || f.path.toLowerCase().contains(query))
        .toList();
    final allSelected = shown.isNotEmpty && shown.every((file) => selected.contains(file.path));
    return AlertDialog(
      title: Text(l10n.diskName),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (busy) const LinearProgressIndicator(),
            if (failed) Text(l10n.diskError, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            if (connected) ...[
              TextField(
                decoration: InputDecoration(
                  hintText: l10n.search,
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: shown.length < 2
                      ? null
                      : IconButton(
                          tooltip: allSelected ? l10n.diskUnselectShown : l10n.diskSelectShown,
                          icon: Icon(allSelected ? Icons.deselect_rounded : Icons.select_all_rounded),
                          onPressed: () => setState(() {
                            final paths = shown.map((file) => file.path);
                            if (allSelected) {
                              selected.removeAll(paths);
                            } else {
                              selected.addAll(paths);
                            }
                          }),
                        ),
                ),
                onChanged: (s) => setState(() => query = s.trim().toLowerCase()),
              ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: shown.length + 1,
                  itemBuilder: (_, i) {
                    if (i == shown.length) {
                      if (offset != null) {
                        return TextButton(onPressed: busy ? null : () => run(load), child: Text(l10n.diskMore));
                      }
                      return shown.isEmpty ? Text(l10n.diskEmpty) : const SizedBox.shrink();
                    }
                    final file = shown[i];
                    return CheckboxListTile(
                      value: selected.contains(file.path),
                      title: Text(file.name, maxLines: 2, overflow: TextOverflow.ellipsis),
                      subtitle: Text(file.path, maxLines: 1, overflow: TextOverflow.ellipsis),
                      onChanged: (v) => setState(() {
                        if (v == true) {
                          selected.add(file.path);
                        } else {
                          selected.remove(file.path);
                        }
                      }),
                    );
                  },
                ),
              ),
            ] else
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      Text(configured ? l10n.diskConsent : l10n.diskSetup),
                      if (!configured)
                        TextButton.icon(
                          onPressed: busy ? null : () => run(chooseConfig),
                          icon: const Icon(Icons.file_open_outlined),
                          label: const Text('online_config.json'),
                        ),
                      if (code != null) ...[
                        const SizedBox(height: 12),
                        Text(l10n.diskCode),
                        SelectableText(code!, style: Theme.of(context).textTheme.headlineSmall),
                        TextButton(
                          onPressed: () async {
                            try {
                              if (await widget.launch(YandexDisk.verification)) return;
                            } on Object {
                              /* URL stays visible */
                            }
                            if (mounted) setState(() => failed = true);
                          },
                          child: Text(l10n.diskOpen),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
      actions: [
        if (connected && widget.publicKey == null)
          TextButton(
            onPressed: busy
                ? null
                : () => run(() async {
                    await widget.disk.disconnect();
                    reset();
                  }),
            child: Text(l10n.disconnect),
          ),
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
        if (connected)
          FilledButton(
            onPressed: selected.isEmpty || busy
                ? null
                : () => Navigator.pop(context, [for (final path in selected) files[path]!]),
            child: Text('${l10n.diskChoose} (${fmtNum(selected.length)})'),
          )
        else if (configured)
          FilledButton(onPressed: busy ? null : () => run(login), child: Text(l10n.connect)),
      ],
    );
  }
}
