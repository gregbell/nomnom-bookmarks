import 'package:material_ui/material_ui.dart';
import 'package:nomnom_core/core.dart';

import '../state/nom.dart';
import '../state/samples.dart';
import '../theme/theme.dart';
import 'icons.dart';
import 'open.dart';
import 'save_sheet.dart';
import 'widgets.dart';

Future<void> showLink(BuildContext context, Link link) => showNomSheet<void>(
  context,
  name: link.title,
  builder: (_) => _LinkSheet(link.id),
);

class _LinkSheet extends StatelessWidget {
  const _LinkSheet(this.id);
  final String id;

  @override
  Widget build(BuildContext context) {
    final nom = NomScope.of(context);
    final link = nom.byId(id);
    // Deleted, perhaps on another device. The sheet is on its way out.
    if (link == null) return const SizedBox(height: 120);
    final text = Theme.of(context).textTheme;
    final c = NomColors.of(context);
    void close() => Navigator.of(context).pop();

    return SheetBody(
      header: Tile(title: link.title, tags: link.tags, size: 76),
      footer: MainButton(
        'Open link',
        isLink: true,
        onTap: () => openLink(context, link.url),
      ),
      children: [
        const SizedBox(height: 16),
        Semantics(
          header: true,
          child: SelectableText(link.title, style: text.headlineMedium),
        ),
        _Address(link: link, color: c.link),
        if (link.description.isNotEmpty) ...[
          const SizedBox(height: 4),
          SelectableText(link.description, style: text.bodyLarge),
        ],
        if (isSample(link)) const _SampleNote(),
        const SizedBox(height: 18),
        if (link.tags.isNotEmpty) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final tag in link.tags)
                TagPill(
                  tag,
                  label: 'Show links with $tag',
                  onTap: () {
                    close();
                    nom.showOnlyTag(tag);
                  },
                ),
            ],
          ),
          const SizedBox(height: 22),
        ],
        Row(
          spacing: 8,
          children: [
            _Action(NomIcons.copy, 'Copy', () {
              close();
              copyLink(nom, link.url);
            }),
            _Action(NomIcons.edit, 'Edit', () {
              final outer = Navigator.of(context).context;
              close();
              showSave(outer, link: link);
            }),
            _Action(NomIcons.delete, 'Delete', () {
              close();
              nom.delete(link);
            }),
          ],
        ),
        const SizedBox(height: 4),
      ],
    );
  }
}

class _SampleNote extends StatelessWidget {
  const _SampleNote({this.color});
  final Color? color;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Text(
      'This is a sample link. It is not saved anywhere.',
      style: Theme.of(context).textTheme.bodySmall!.copyWith(color: color),
    ),
  );
}

class _Address extends StatelessWidget {
  const _Address({required this.link, required this.color});
  final Link link;
  final Color color;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Tap(
      onTap: () => openLink(context, link.url),
      isLink: true,
      radius: 10,
      align: Alignment.centerLeft,
      child: Text(
        link.host,
        style: TextStyle(
          fontSize: 16,
          height: 1.4,
          color: color,
          decoration: TextDecoration.underline,
          decorationColor: color,
        ),
      ),
    ),
  );
}

class _Action extends StatelessWidget {
  const _Action(this.icon, this.text, this.onTap);
  final NomIcons icon;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Tap(
      onTap: onTap,
      color: NomColors.of(context).well,
      radius: 24,
      minHeight: 72,
      padding: const EdgeInsets.all(6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 5,
        children: [
          NomIcon(icon, size: 23),
          Text(
            text,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              height: 1.35,
            ),
          ),
        ],
      ),
    ),
  );
}

/// The open link on a wide screen, on its own color.
class LinkPanel extends StatelessWidget {
  const LinkPanel(this.link, {super.key});
  final Link? link;

  @override
  Widget build(BuildContext context) {
    final link = this.link;
    final c = NomColors.of(context);
    if (link == null) return const SizedBox.shrink();
    final nom = NomScope.read(context);
    final ink = onLinkColor(context, link.tags);
    final soft = link.tags.isEmpty
        ? c.line
        : const Color.fromRGBO(255, 255, 255, .62);
    return AnimatedContainer(
      duration: motion(context, 200),
      decoration: BoxDecoration(
        color: linkColor(context, link.tags),
        borderRadius: BorderRadius.circular(36),
      ),
      padding: const EdgeInsets.all(28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(
                    child: Text(
                      tileLetter(link.title),
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(
                        fontFamily: headingFont,
                        fontWeight: FontWeight.w700,
                        fontSize: 150,
                        height: 1,
                        letterSpacing: -6,
                        color: ink,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Semantics(
                    header: true,
                    child: SelectableText(
                      link.title,
                      style: Theme.of(context).textTheme.headlineMedium!
                          .copyWith(fontSize: 31, height: 1.08, color: ink),
                    ),
                  ),
                  _Address(link: link, color: ink),
                  if (link.description.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    SelectableText(
                      link.description,
                      style: Theme.of(context).textTheme.bodyLarge!
                          .copyWith(color: ink),
                    ),
                  ],
                  if (isSample(link)) _SampleNote(color: ink),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final tag in link.tags)
                        TagPill(
                          tag,
                          color: soft,
                          height: 40,
                          label: 'Show links with $tag',
                          onTap: () => nom.showOnlyTag(tag),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: PillButton(
                  'Open link',
                  height: 54,
                  fontSize: 17,
                  padding: 10,
                  color: link.tags.isEmpty ? c.button : Brand.ink,
                  textColor: link.tags.isEmpty ? c.onButton : Colors.white,
                  onTap: () => openLink(context, link.url),
                ),
              ),
              for (final (icon, label, act) in [
                (NomIcons.copy, 'Copy', () => copyLink(nom, link.url)),
                (NomIcons.edit, 'Edit', () => showSave(context, link: link)),
                (NomIcons.delete, 'Delete', () => nom.delete(link)),
              ])
                RoundButton(
                  icon,
                  label: label,
                  size: 54,
                  color: soft,
                  iconColor: ink,
                  onTap: act,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
