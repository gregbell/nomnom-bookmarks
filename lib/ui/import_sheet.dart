import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nomnom_core/core.dart';

import '../state/nom.dart';
import '../theme/theme.dart';
import 'widgets.dart';

Future<void> pickImport(BuildContext context) async {
  final nom = NomScope.read(context);
  final Uint8List bytes;
  try {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'Bookmarks',
          extensions: ['html', 'htm'],
          mimeTypes: ['text/html'],
          uniformTypeIdentifiers: ['public.html'],
        ),
      ],
    );
    if (file == null) return;
    bytes = await file.readAsBytes();
  } on Exception {
    nom.say('That file could not be opened');
    return;
  }
  if (context.mounted) await showImport(context, bytes);
}

Future<void> showImport(BuildContext context, List<int> bytes) =>
    showNomSheet<void>(
      context,
      name: 'Import links',
      builder: (_) => _ImportSheet(bytes),
    );

class _ImportSheet extends StatefulWidget {
  const _ImportSheet(this.bytes);
  final List<int> bytes;
  @override
  State<_ImportSheet> createState() => _ImportSheetState();
}

class _ImportSheetState extends State<_ImportSheet> {
  Import? _file;
  bool _failed = false, _working = false;

  /// Whether to ask about private links, and the answer.
  bool _ask = false, _withPrivate = false;
  bool? _public;
  int? _added;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    final nom = NomScope.read(context);
    try {
      final file = await nom.readFile(widget.bytes);
      final public = file.private.isEmpty ? null : await nom.repoIsPublic();
      if (!mounted) return;
      setState(() {
        _file = file;
        _public = public;
        // Fine in a private repo. Anything else is worth a question.
        _ask = file.private.isNotEmpty && public != false;
        _withPrivate = !_ask;
      });
    } on Exception {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _import() async {
    setState(() => _working = true);
    final links = [..._file!.fresh, if (_withPrivate) ..._file!.private];
    await NomScope.read(context).addAll(links);
    if (mounted) setState(() => _added = links.length);
  }

  @override
  Widget build(BuildContext context) {
    final file = _file;
    final text = Theme.of(context).textTheme;
    final (title, lines, button, act) = switch (file) {
      _ when _failed => (
        'That file could not be read',
        [
          'NomNom reads the HTML file that browsers, Pinboard and Delicious export.',
        ],
        'Close',
        _close,
      ),
      null => ('Reading the file…', const <String>[], null, null),
      _ when _added != null => (
        _added == 1 ? '1 link added' : '$_added links added',
        _notes(file),
        'Done',
        _close,
      ),
      Import(fresh: [], private: []) => (
        file.alreadySaved > 0 ? 'Nothing new here' : 'No links in this file',
        _notes(file).isEmpty
            ? [
                'NomNom reads the HTML file that browsers, Pinboard and Delicious export.',
              ]
            : _notes(file),
        'Close',
        _close,
      ),
      _ => (
        'Import ${countLinks(file.fresh.length + (_withPrivate ? file.private.length : 0))}?',
        _notes(file),
        'Import links',
        _import,
      ),
    };
    return SheetBody(
      header: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Semantics(
          header: true,
          liveRegion: true,
          child: Text(title, style: text.headlineSmall),
        ),
      ),
      footer: button == null
          ? null
          : MainButton(
              button,
              busy: _working && _added == null,
              onTap: _working && _added == null ? null : act,
            ),
      children: [
        const SizedBox(height: 12),
        if (file == null && !_failed)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: Spinner(size: 28)),
          ),
        for (final line in lines)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(line, style: text.bodyLarge),
          ),
        if (_ask && _added == null) _private(file!, text),
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _private(Import file, TextTheme text) => Container(
    margin: const EdgeInsets.only(top: 8),
    padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
    decoration: BoxDecoration(
      color: NomColors.of(context).well,
      borderRadius: BorderRadius.circular(24),
    ),
    child: Row(
      spacing: 14,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                file.private.length == 1
                    ? 'Include 1 private link'
                    : 'Include ${file.private.length} private links',
                style: text.bodyMedium!.copyWith(fontWeight: FontWeight.w600),
              ),
              Text(
                _public == true
                    ? 'Your bookmarks repo is public, so anyone could read them.'
                    : 'NomNom could not check whether your repo is public. If it is, anyone could read them.',
                style: text.bodySmall,
              ),
            ],
          ),
        ),
        NomSwitch(
          on: _withPrivate,
          label: 'Include private links',
          onChanged: (on) => setState(() => _withPrivate = on),
        ),
      ],
    ),
  );

  void _close() => Navigator.of(context).pop();

  static List<String> _notes(Import file) => [
    if (file.alreadySaved > 0)
      '${countLinks(file.alreadySaved)} skipped: already saved.',
    if (file.notWebLinks > 0)
      file.notWebLinks == 1
          ? '1 entry skipped: not a web page.'
          : '${file.notWebLinks} entries skipped: not web pages.',
  ];
}
