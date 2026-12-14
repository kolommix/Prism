part of 'wrapped.dart';

typedef _Choice = ({int scope, bool square, bool share, Ink style});
Future<_Choice?> _options(BuildContext context, Ink initial) {
  int scope = 0;
  bool square = false;
  Ink style = initial;
  return showDialog<_Choice>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) {
        void finish(bool share) => Navigator.pop(context, (scope: scope, square: square, share: share, style: style));
        return Dialog(
          insetPadding: const EdgeInsets.all(14),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: SizedBox(
              width: 340,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.wrapped, style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 18),
                  _styles(style, (i) => update(() => style = i)),
                  const SizedBox(height: 12),
                  DropdownButton<int>(
                    value: scope,
                    isExpanded: true,
                    items: [
                      for (final e in [l10n.wrapCurrent, l10n.wrapFinal, l10n.wrapAll].indexed)
                        DropdownMenuItem(
                          value: e.$1,
                          child: Text(e.$2, maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) => update(() => scope = v ?? scope),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(value: false, label: Text('9:16')),
                        ButtonSegment(value: true, label: Text('1:1')),
                      ],
                      selected: {square},
                      showSelectedIcon: false,
                      onSelectionChanged: (v) => update(() => square = v.first),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.close)),
                      if (Platform.isAndroid) OutlinedButton(onPressed: () => finish(true), child: Text(l10n.shareButton)),
                      FilledButton(onPressed: () => finish(false), child: Text(l10n.wrapSave)),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

Future<Uint8List> wrappedPng(GlobalKey key) async {
  final node = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await node.toImage(pixelRatio: 2.25);
  try {
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
    return bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
  } finally {
    image.dispose();
  }
}

Future<void> _save(List<Spread> pages, bool share, Future<Uint8List> Function(Spread) render, VoidCallback saved) async {
  Directory? out;
  if (share) {
    final root = Directory('${(await getTemporaryDirectory()).path}/wrapped');
    await root.create(recursive: true);
    await for (final f in root.list(followLinks: false)) {
      if (f is Directory &&
          f.path.split(Platform.pathSeparator).last.startsWith('Prism-') &&
          DateTime.now().difference((await f.stat()).modified).inDays >= 1) {
        await f.delete(recursive: true);
      }
    }
    out = await root.createTemp('Prism-');
  } else if (pages.length > 1 && !Platform.isAndroid) {
    final folder = await FilePicker.getDirectoryPath();
    if (folder == null) return;
    out = await Directory(folder).createTemp('Prism-');
  }
  final files = <String>[];
  final batch = DateTime.now().millisecondsSinceEpoch;
  for (final (i, slide) in pages.indexed) {
    final bytes = await render(slide);
    final name = 'Prism-${(i + 1).toString().padLeft(2, '0')}-${slide.name}.png';
    if (out != null) {
      final file = await File('${out.path}/$name').writeAsBytes(bytes);
      files.add(file.path);
    } else if (Platform.isAndroid &&
        pages.length > 1 &&
        await const MethodChannel('prism/deeplink').invokeMethod<bool>('saveWrapped', {'name': name, 'batch': batch, 'png': bytes}) ==
            true) {
      continue;
    } else if (await FilePicker.saveFile(fileName: name, bytes: bytes, mimeType: 'image/png') == null) {
      return;
    }
  }
  if (share) {
    await const MethodChannel('prism/deeplink').invokeMethod<void>('shareWrapped', files);
  } else {
    saved();
  }
}
