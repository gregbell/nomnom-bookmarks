import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' hide Page;
import 'package:nomnom_core/core.dart';

import '../platform/summaries.dart';
import '../state/nom.dart';
import '../theme/theme.dart';
import 'widgets.dart';

/// Opens the save sheet, filled in. Nothing is saved without a tap.
///
/// [address] and [title] can come from another app or a web page. Give neither
/// and the sheet looks at the clipboard.
Future<void> showSave(
  BuildContext context, {
  Link? link,
  String? address,
  String? title,
}) async {
  final nom = NomScope.read(context);
  if (link == null && address == null && !_askBeforePasting) {
    address = await _clipboardAddress();
  }
  if (!context.mounted) return;
  link ??= address == null ? null : nom.byAddress(address);
  await showNomSheet<void>(
    context,
    name: link == null ? 'New link' : 'Edit link',
    builder: (_) => _SaveSheet(link: link, address: address, title: title),
  );
}

/// An iPhone shows a warning whenever an app reads the clipboard, so there the
/// person taps a button first.
bool get _askBeforePasting =>
    ThemeData.fallback().platform == TargetPlatform.iOS;

Future<String?> _clipboardAddress() async {
  try {
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    return text == null ? null : cleanAddress(text);
  } on PlatformException {
    return null;
  }
}

final _open = <_SaveSheetState>{};

/// Whether [route] is a save sheet with something in it that someone typed.
bool holdsWork(Route<void> route) => _open.any(
  (sheet) => sheet._touched && identical(ModalRoute.of(sheet.context), route),
);

enum _Reading { no, busy, done, failed }

class _SaveSheet extends StatefulWidget {
  const _SaveSheet({this.link, this.address, this.title});
  final Link? link;
  final String? address, title;
  @override
  State<_SaveSheet> createState() => _SaveSheetState();
}

class _SaveSheetState extends State<_SaveSheet> {
  late Link? _link = widget.link;
  late String? _url = widget.link?.url ?? widget.address;
  late final _title = TextEditingController(
    text: widget.link?.title ?? widget.title?.trim(),
  );
  late final _description = TextEditingController(
    text: widget.link?.description,
  );
  final _address = TextEditingController(), _tag = TextEditingController();
  final _titleFocus = FocusNode(), _tagFocus = FocusNode();
  late var _from = widget.link?.descriptionFrom ?? DescriptionFrom.user;
  late var _tags = [...?widget.link?.tags];

  _Reading _reading = _Reading.no;
  Page? _page;
  int _round = 0;

  /// What [_description] was before a summary replaced it.
  ({String text, DescriptionFrom from})? _before;
  SummaryRun? _run;
  String? _sumProblem, _by;
  bool _touched = false,
      _saving = false,
      _notSaved = false,
      _editingAddress = false,
      _badAddress = false;

  @override
  void initState() {
    super.initState();
    _open.add(this);
    if (_url != null && _link == null) _read();
    if (_url == null) _editingAddress = true;
  }

  @override
  void dispose() {
    _open.remove(this);
    _round++;
    _run?.cancel();
    for (final c in [_title, _description, _address, _tag]) {
      c.dispose();
    }
    _titleFocus.dispose();
    _tagFocus.dispose();
    super.dispose();
  }

  /// Fills in what the page says, but never over what someone typed.
  Future<void> _read() async {
    final round = ++_round;
    setState(() => _reading = _Reading.busy);
    try {
      final page = await NomScope.read(context).fetcher.fetch(_url!);
      if (!mounted || round != _round) return;
      setState(() {
        _page = page;
        _reading = _Reading.done;
        if (_title.text.trim().isEmpty) _title.text = page.title ?? '';
        if (_description.text.trim().isEmpty && page.description != null) {
          _description.text = page.description!;
          _from = DescriptionFrom.page;
        }
      });
    } on PageProblem {
      if (mounted && round == _round) {
        setState(() => _reading = _Reading.failed);
      }
    }
  }

  void _useAddress([String? _]) {
    final url = cleanAddress(_address.text);
    if (url == null) return setState(() => _badAddress = true);
    final saved = NomScope.read(context).byAddress(url);
    setState(() {
      _badAddress = false;
      _editingAddress = false;
      if (url == _url) return;
      _url = url;
      if (_link != null) return; // editing: only the address changes
      if (saved != null) {
        _link = saved;
        _title.text = saved.title;
        _description.text = saved.description;
        _from = saved.descriptionFrom;
        _tags = {...saved.tags, ..._tags}.toList();
      } else {
        _read();
      }
    });
  }

  void _addTags(String text) {
    setState(() {
      _touched = true;
      _tags = [
        ..._tags,
        ...cleanTags([text]).where((t) => !_tags.contains(t)),
      ];
      _tag.clear();
    });
    _tagFocus.requestFocus();
  }

  void _typeTag(String text) {
    if (RegExp(r'[\s,]').hasMatch(text)) {
      _addTags(text);
    } else {
      setState(() {});
    }
  }

  Future<void> _summarize(Summary summary) async {
    if (summary.sendsAway && !NomScope.read(context).toldAboutSending) {
      if (!await _askAboutSending(summary)) return;
    }
    if (!mounted) return;
    setState(() {
      _sumProblem = null;
      _run = SummaryRun.waiting;
    });
    final round = _round;
    try {
      // An edited link has not been read yet in this sheet.
      final page = _page ??= await NomScope.read(context).fetcher.fetch(_url!);
      if (!mounted || round != _round || _run == null) return;
      if (page.text.trim().length < 80) {
        throw const SummaryProblem('This page has too little text');
      }
      final run = summary.start(page.text);
      setState(() => _run = run);
      final text = await run.result;
      if (!mounted || _run != run) return;
      setState(() {
        _run = null;
        _before = (text: _description.text, from: _from);
        _description.text = text;
        _from = DescriptionFrom.summary;
        _by = summary.name;
        _touched = true;
      });
      announce(context, 'Summary ready');
    } on PageProblem {
      _sumFailed('The page could not be read');
    } on SummaryProblem catch (problem) {
      _sumFailed(problem.reason);
    }
  }

  void _sumFailed(String reason) {
    if (!mounted || _run == null) return;
    setState(() {
      _run = null;
      _sumProblem = reason;
    });
  }

  void _stopSummary() {
    final run = _run;
    setState(() => _run = null);
    run?.cancel();
  }

  Future<bool> _askAboutSending(Summary summary) async {
    final nom = NomScope.read(context);
    final yes = await showNomSheet<bool>(
      context,
      name: 'About ${summary.name}',
      builder: (context) => SheetBody(
        header: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            '${summary.name} sends the text away',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
        ),
        footer: MainButton(
          'Continue',
          onTap: () => Navigator.of(context).pop(true),
        ),
        children: [
          const SizedBox(height: 12),
          Text(
            'To make a summary, ${summary.name} sends the text of the page to its maker. '
            'NomNom does not keep that text. Pick something else in Settings if you '
            'want summaries to stay on this computer.',
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
    if (yes ?? false) await nom.setToldAboutSending();
    return yes ?? false;
  }

  void _undoSummary() => setState(() {
    _description.text = _before!.text;
    _from = _before!.from;
    _before = null;
  });

  Future<void> _save() async {
    if (_editingAddress) {
      _useAddress();
      if (_editingAddress) return;
    }
    if (_saving) return;
    setState(() => _saving = true);
    if (_tag.text.trim().isNotEmpty) _addTags(_tag.text);
    final nom = NomScope.read(context);
    final navigator = Navigator.of(context);
    try {
      await nom.save(
        seen: _link,
        url: _url!,
        title: _title.text,
        description: _description.text,
        from: _from,
        tags: _tags,
        pageRead: _reading == _Reading.done || _link != null,
      );
    } on FileSystemException {
      // A full disk, for example. Keep the sheet, so nothing typed is lost.
      if (mounted) {
        setState(() {
          _saving = false;
          _notSaved = true;
        });
      }
      return;
    }
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final nom = NomScope.of(context);
    final c = NomColors.of(context);
    final text = Theme.of(context).textTheme;
    final host = _url == null ? '' : hostOf(_url!);
    final editing = _link != null;
    final suggestions = suggestTags(
      nom.allTags,
      typed: _tag.text,
      chosen: _tags,
      most: 4,
    );

    return CallbackShortcuts(
      bindings: {command(LogicalKeyboardKey.enter): _save},
      child: SheetBody(
        header: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Semantics(
            header: true,
            child: Text(
              editing ? 'Edit link' : 'New link',
              style: text.headlineSmall,
            ),
          ),
        ),
        footer: MainButton(
          editing ? 'Save changes' : 'Save link',
          busy: _saving,
          onTap: _url == null && _address.text.trim().isEmpty ? null : _save,
        ),
        children: [
          const SizedBox(height: 16),
          if (_editingAddress) ..._addressField(c, text),
          if (_url != null) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 14,
              children: [
                ListenableBuilder(
                  listenable: _title,
                  builder: (context, _) => Tile(
                    title: _title.text.trim().isEmpty ? host : _title.text,
                    tags: [..._tags]..sort(),
                    size: 64,
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      BareField(
                        controller: _title,
                        focus: _titleFocus,
                        label: 'Title',
                        hint: host,
                        onChanged: (_) => _touched = true,
                        room: const EdgeInsets.only(top: 14, bottom: 4),
                        maxLines: 3,
                        action: TextInputAction.next,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                          letterSpacing: -.2,
                        ),
                      ),
                      if (!_editingAddress)
                        Tap(
                          onTap: () => setState(() {
                            _address.text = _url!;
                            _editingAddress = true;
                          }),
                          label: 'Change the address, $host',
                          radius: 8,
                          align: Alignment.topLeft,
                          child: Text(
                            host,
                            style: text.bodySmall!.copyWith(fontSize: 15),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Container(
              decoration: BoxDecoration(
                color: c.well,
                borderRadius: BorderRadius.circular(24),
              ),
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  BareField(
                    controller: _description,
                    label: 'Description',
                    hint: 'Description',
                    room: EdgeInsets.zero,
                    lines: _from == DescriptionFrom.summary ? 5 : 3,
                    maxLines: 7,
                    keyboard: TextInputType.multiline,
                    onChanged: (_) => setState(() {
                      _touched = true;
                      _from = DescriptionFrom.user;
                      _before = null;
                    }),
                  ),
                  _underDescription(nom, c),
                ],
              ),
            ),
            const SizedBox(height: 18),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final tag in _tags)
                TagPill(
                  tag,
                  remove: true,
                  label: 'Remove $tag',
                  onTap: () => setState(() {
                    _touched = true;
                    _tags = [..._tags]..remove(tag);
                  }),
                ),
              Container(
                constraints: const BoxConstraints(
                  minHeight: 44,
                  minWidth: 150,
                  maxWidth: 220,
                ),
                padding: const EdgeInsets.symmetric(horizontal: 18),
                decoration: BoxDecoration(
                  color: c.well,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: CallbackShortcuts(
                  bindings: {
                    // Backspace in the empty field takes the last tag off.
                    if (_tag.text.isEmpty && _tags.isNotEmpty)
                      const SingleActivator(LogicalKeyboardKey.backspace): () =>
                          setState(() {
                            _touched = true;
                            _tags = [..._tags]..removeLast();
                          }),
                  },
                  child: BareField(
                    controller: _tag,
                    focus: _tagFocus,
                    label: 'Add a tag',
                    hint: 'Add a tag',
                    onChanged: _typeTag,
                    onSubmitted: (tag) =>
                        tag.trim().isEmpty ? _save() : _addTags(tag),
                  ),
                ),
              ),
            ],
          ),
          if (suggestions.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final tag in suggestions)
                  Tap(
                    onTap: () => _addTags(tag),
                    label: 'Add $tag',
                    border: Border.all(color: c.line, width: 1.5),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 6,
                    ),
                    child: DotTag(tag, dot: 10),
                  ),
              ],
            ),
          ],
          if (_notSaved)
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  'NomNom could not write to this device. Is it full? Nothing was saved.',
                  style: text.bodyMedium,
                ),
              ),
            ),
          const SizedBox(height: 14),
        ],
      ),
    );
  }

  List<Widget> _addressField(NomColors c, TextTheme text) => [
    Container(
      constraints: const BoxConstraints(minHeight: 60),
      decoration: BoxDecoration(
        color: c.well,
        borderRadius: BorderRadius.circular(30),
      ),
      padding: const EdgeInsets.fromLTRB(20, 6, 8, 6),
      child: Row(
        spacing: 10,
        children: [
          Expanded(
            child: BareField(
              controller: _address,
              label: 'Web address',
              hint: 'Web address',
              autofocus: !_askBeforePasting,
              keyboard: TextInputType.url,
              action: TextInputAction.go,
              style: const TextStyle(fontSize: 17),
              onChanged: (_) => setState(() {
                _touched = true;
                _badAddress = false;
              }),
              onSubmitted: _useAddress,
            ),
          ),
          if (_address.text.isEmpty)
            PillButton(
              'Paste',
              color: c.sheet,
              onTap: () async {
                final text = (await Clipboard.getData(Clipboard.kTextPlain))
                    ?.text;
                if (!mounted || text == null) return;
                _address.text = addressIn(text) ?? text.trim();
                _useAddress();
              },
            )
          else
            PillButton(
              'Next',
              color: c.button,
              textColor: c.onButton,
              onTap: _useAddress,
            ),
        ],
      ),
    ),
    if (_badAddress)
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
        child: Semantics(
          liveRegion: true,
          child: Text('That is not a web address.', style: text.bodySmall),
        ),
      ),
    const SizedBox(height: 16),
  ];

  /// Where the description came from, and the button for a summary.
  Widget _underDescription(Nom nom, NomColors c) {
    final summary = chosenSummary(nom);
    final (note, busy) = switch ((_run, _reading)) {
      (SummaryRun(), _) => ('Summarizing…', true),
      _ when _sumProblem != null => ('$_sumProblem.', false),
      (_, _Reading.busy) => ('Reading the page…', true),
      (_, _Reading.failed) when _description.text.isEmpty => (
        'The page could not be read. You can still save it.',
        false,
      ),
      _ when _description.text.trim().isEmpty => ('', false),
      _ => (
        switch (_from) {
          DescriptionFrom.page => 'From the page',
          DescriptionFrom.summary =>
            _by == null ? 'A summary' : 'Summary by $_by',
          DescriptionFrom.user => '',
        },
        false,
      ),
    };
    final (label, act) = switch (summary) {
      _ when _run != null => ('Cancel', _stopSummary),
      _ when _before != null => ('Undo', _undoSummary),
      final summary? => ('Summarize', () => _summarize(summary)),
      null => (null, null),
    };
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Row(
        spacing: 10,
        children: [
          if (busy) const Spinner(size: 14),
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(note, style: Theme.of(context).textTheme.bodySmall),
            ),
          ),
          if (label != null)
            Tap(
              onTap: act,
              radius: 14,
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  height: 1.35,
                  color: c.link,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
