import 'package:material_ui/material_ui.dart';
import 'package:nomnom_core/core.dart';

import '../state/nom.dart';
import '../theme/theme.dart';
import 'icons.dart';
import 'open.dart';
import 'widgets.dart';

/// The links that fit, under "Today", "Yesterday" and so on. Built row by row,
/// so thousands of links are no trouble.
class LinkList extends StatelessWidget {
  const LinkList({
    super.key,
    this.before = const [],
    this.bottom = 24,
    this.wide = false,
    this.selected,
    this.selectedKey,
    required this.onShow,
    this.controller,
  });

  /// What scrolls away above the links.
  final List<Widget> before;
  final double bottom;

  /// The computer's look.
  final bool wide;
  final String? selected;

  /// Goes on the selected row, so the arrow keys can scroll to it.
  final Key? selectedKey;
  final ValueChanged<Link> onShow;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final nom = NomScope.of(context);
    final rows = <Object>[
      for (final group in groupByDay(nom.shown, nom.now)) ...[
        group.name,
        ...group.links,
      ],
    ];
    return CustomScrollView(
      controller: controller,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverList.list(children: before),
        if (rows.isEmpty)
          SliverToBoxAdapter(child: _Empty(wide: wide))
        else
          SliverList.builder(
            itemCount: rows.length,
            itemBuilder: (context, i) => switch (rows[i]) {
              final Link link =>
                wide
                    ? _WideRow(
                        key: link.id == selected ? selectedKey : null,
                        link,
                        on: link.id == selected,
                        onShow: () => onShow(link),
                      )
                    : _Row(link, onShow: () => onShow(link)),
              final name => Padding(
                padding: wide
                    ? const EdgeInsets.fromLTRB(10, 16, 10, 4)
                    : const EdgeInsets.fromLTRB(20, 18, 20, 5),
                child: Semantics(
                  header: true,
                  child: Text(
                    name as String,
                    style: Theme.of(context).textTheme.titleLarge!
                        .copyWith(fontSize: wide ? 18 : 20),
                  ),
                ),
              ),
            },
          ),
        SliverPadding(padding: EdgeInsets.only(bottom: bottom)),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.wide});
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final nom = NomScope.of(context);
    final query = nom.query.trim();
    final style = Theme.of(context).textTheme.bodyLarge!;
    final quiet = style.copyWith(color: NomColors.of(context).quiet);
    return Padding(
      padding: wide
          ? const EdgeInsets.fromLTRB(10, 24, 24, 24)
          : const EdgeInsets.fromLTRB(20, 40, 20, 40),
      child: nom.fetchingFirst
          ? Row(
              spacing: 12,
              children: [
                const Spinner(size: 20),
                Flexible(child: Text('Getting your links…', style: quiet)),
              ],
            )
          : nom.all.isEmpty
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 8,
              children: [
                Text(
                  'No links yet',
                  style: style.copyWith(fontWeight: FontWeight.w600),
                ),
                Text(
                  'Save your first one, or bring your old links in from Settings.',
                  style: quiet,
                ),
              ],
            )
          : Text(
              query.isNotEmpty
                  ? 'Nothing matches “$query”. Try a word from the title or a tag.'
                  : 'No links have all of these tags.',
              style: quiet,
            ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.link, {required this.onShow});
  final Link link;
  final VoidCallback onShow;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final c = NomColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 5, 12, 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Tap(
              onTap: onShow,
              radius: 22,
              align: null,
              padding: const EdgeInsets.all(6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 14,
                children: [
                  Tile(
                    key: ValueKey(link.id),
                    title: link.title,
                    tags: link.tags,
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 3,
                        children: [
                          Text(link.title, style: text.titleMedium),
                          Text(link.host, style: text.bodySmall),
                          if (link.tags.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Wrap(
                                spacing: 12,
                                runSpacing: 2,
                                children: [
                                  for (final tag in link.tags) DotTag(tag),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: RoundButton(
              NomIcons.open,
              label: 'Open ${link.title}',
              isLink: true,
              iconSize: 22,
              color: Colors.transparent,
              iconColor: c.quiet,
              size: 54,
              onTap: () => openLink(context, link.url),
            ),
          ),
        ],
      ),
    );
  }
}

class _WideRow extends StatelessWidget {
  const _WideRow(
    this.link, {
    super.key,
    required this.on,
    required this.onShow,
  });
  final Link link;
  final bool on;
  final VoidCallback onShow;

  @override
  Widget build(BuildContext context) {
    final c = NomColors.of(context);
    return Tap(
      onTap: onShow,
      pressed: on,
      color: on ? c.well : null,
      radius: 20,
      align: null,
      padding: const EdgeInsets.fromLTRB(10, 10, 14, 10),
      child: Row(
        spacing: 14,
        children: [
          Tile(
            key: ValueKey(link.id),
            title: link.title,
            tags: link.tags,
            size: 48,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  link.title,
                  style: Theme.of(context).textTheme.titleMedium!
                      .copyWith(fontSize: 16, height: 1.4),
                ),
                Wrap(
                  spacing: 14,
                  children: [
                    Text(
                      link.host,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.4,
                        color: c.quiet,
                      ),
                    ),
                    for (final tag in link.tags)
                      DotTag(tag, dot: 8, color: c.quiet),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
