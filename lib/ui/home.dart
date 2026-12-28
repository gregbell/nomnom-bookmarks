import 'dart:math';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nomnom_core/core.dart';

import '../state/nom.dart';
import '../theme/theme.dart';
import 'icons.dart';
import 'link_details.dart';
import 'link_list.dart';
import 'open.dart';
import 'save_sheet.dart';
import 'settings_sheet.dart';
import 'status_line.dart';
import 'tag_bubbles.dart';
import 'widgets.dart';

/// The app once it is set up: one, two or three columns.
class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode(), _page = FocusNode();
  final _scroll = ScrollController();
  bool _onTags = false, _searching = false;

  /// The open link on a computer. By id, so it follows edits.
  String? _open;

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    _page.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _startSearch() {
    setState(() {
      _searching = true;
      _onTags = false;
    });
    _searchFocus.requestFocus();
  }

  void _endSearch() {
    _search.clear();
    NomScope.read(context).search('');
    setState(() => _searching = false);
    _page.requestFocus();
  }

  void _escape() {
    final nom = NomScope.read(context);
    if (_search.text.isNotEmpty || _searching) return _endSearch();
    if (nom.picked.isNotEmpty) return nom.clearFilters();
    _page.requestFocus();
  }

  void _move(int by) {
    final links = NomScope.read(context).shown;
    if (links.isEmpty) return;
    final at = links.indexWhere((l) => l.id == _open);
    final next = at < 0 ? 0 : (at + by).clamp(0, links.length - 1);
    setState(() => _open = links[next].id);
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
  }

  void _reveal() {
    final row = _selected.currentContext;
    if (row == null) return;
    Scrollable.ensureVisible(
      row,
      alignment: .5,
      duration: motion(context, 140),
    );
  }

  final _selected = GlobalKey();
  int _at = 0;

  /// The panel shows something from the list. After a delete that is the next
  /// link, and after a new filter the first.
  void _keepOpen(Nom nom) {
    final at = nom.shown.indexWhere((l) => l.id == _open);
    if (at >= 0) {
      _at = at;
    } else {
      final deleted = _open != null && nom.byId(_open!) == null;
      _at = deleted ? min(_at, nom.shown.length - 1) : 0;
      _open = nom.shown.elementAtOrNull(max(_at, 0))?.id;
    }
  }

  void _openSelected() {
    final link = _open == null ? null : NomScope.read(context).byId(_open!);
    if (link != null) openLink(context, link.url);
  }

  @override
  Widget build(BuildContext context) {
    final nom = NomScope.of(context);
    if (_search.text != nom.query) _search.text = nom.query;
    final columns = columnsOf(context);
    return CallbackShortcuts(
      bindings: {
        command(LogicalKeyboardKey.keyF): _startSearch,
        command(LogicalKeyboardKey.keyN): () => showSave(context),
        const SingleActivator(LogicalKeyboardKey.escape): _escape,
        if (columns != Columns.one) ...{
          const SingleActivator(LogicalKeyboardKey.arrowDown): () => _move(1),
          const SingleActivator(LogicalKeyboardKey.arrowUp): () => _move(-1),
        },
      },
      child: Focus(
        focusNode: _page,
        autofocus: true,
        // Only while nothing that takes text or a key press has the focus.
        onKeyEvent: (node, event) {
          if (event is! KeyDownEvent || !node.hasPrimaryFocus) {
            return KeyEventResult.ignored;
          }
          if (event.character == '/') {
            _startSearch();
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.enter && _open != null) {
            _openSelected();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Scaffold(
          resizeToAvoidBottomInset: columns == Columns.one,
          body: columns == Columns.one ? _phone(nom) : _computer(nom, columns),
        ),
      ),
    );
  }

  // Phone

  Widget _phone(Nom nom) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final gap = bottom > 0 ? bottom + 4 : 20.0;
    return Stack(
      children: [
        Positioned.fill(
          child: SafeArea(
            bottom: false,
            child: _onTags ? _tags(nom, gap) : _links(nom, gap),
          ),
        ),
        if (!_onTags)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 122 + gap,
            child: const _FadeOut(),
          ),
        Positioned(
          left: 16,
          right: 16,
          bottom: gap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 14,
            children: [
              _Message(
                onTags: _onTags,
                onLinks: () => setState(() => _onTags = false),
              ),
              Row(
                spacing: 10,
                children: [
                  Expanded(child: _searching ? _searchBar(nom) : _tabs()),
                  RoundButton(
                    NomIcons.add,
                    label: 'Save a link',
                    size: 66,
                    iconSize: 30,
                    color: Brand.mango,
                    iconColor: Brand.ink,
                    shadow: const [
                      BoxShadow(
                        color: Color.fromRGBO(36, 18, 46, .2),
                        blurRadius: 26,
                        offset: Offset(0, 10),
                      ),
                    ],
                    onTap: () => showSave(context),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _links(Nom nom, double gap) => RefreshIndicator(
    onRefresh: nom.syncNow,
    color: NomColors.of(context).text,
    backgroundColor: NomColors.of(context).well,
    child: LinkList(
      controller: _scroll,
      bottom: gap + 104,
      onShow: (link) => showLink(context, link),
      before: [
        _Header(
          title: nom.picked.isEmpty ? 'Links' : nom.picked.join(' + '),
          size: nom.picked.isEmpty
              ? 40
              : (nom.picked.join(' + ').length > 16 ? 28 : 34),
          action: RoundButton(
            NomIcons.settings,
            label: 'Settings',
            onTap: () => showSettings(context),
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: StatusLine(),
        ),
        if (nom.allTags.isNotEmpty) const _Chips(),
      ],
    ),
  );

  Widget _tags(Nom nom, double gap) {
    final title = nom.picked.isEmpty ? 'Tags' : nom.picked.join(' + ');
    final list = MediaQuery.textScalerOf(context).scale(10) > 13;
    return Column(
      children: [
        _Header(
          title: title,
          size: nom.picked.isEmpty ? 40 : (title.length > 14 ? 26 : 32),
          action: nom.picked.isEmpty
              ? null
              : PillButton(
                  'Clear',
                  weight: FontWeight.w500,
                  onTap: nom.clearFilters,
                ),
        ),
        Expanded(
          child: nom.allTags.isEmpty
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(20, 26, 20, 0),
                  child: Text(
                    'No tags yet. Add some when you save a link, and they show up here.',
                    style: Theme.of(context).textTheme.bodyLarge!
                        .copyWith(color: NomColors.of(context).quiet),
                  ),
                )
              : list
              ? SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(8, 8, 8, gap + 180),
                  child: const TagRows(),
                )
              : TagBubbles(bottom: gap + (nom.picked.isEmpty ? 90 : 176)),
        ),
      ],
    );
  }

  Widget _tabs() => _Bar(
    padding: const EdgeInsets.symmetric(horizontal: 6),
    child: Row(
      children: [
        _Tab(
          NomIcons.links,
          'Links',
          on: !_onTags,
          onTap: () => setState(() => _onTags = false),
        ),
        _Tab(
          NomIcons.tags,
          'Tags',
          on: _onTags,
          onTap: () {
            NomScope.read(context).hideToast();
            setState(() => _onTags = true);
          },
        ),
        _Tab(NomIcons.search, 'Search', onTap: _startSearch),
      ],
    ),
  );

  Widget _searchBar(Nom nom) => _Bar(
    padding: const EdgeInsets.fromLTRB(20, 0, 11, 0),
    child: Row(
      spacing: 10,
      children: [
        const NomIcon(NomIcons.search),
        Expanded(
          child: BareField(
            controller: _search,
            focus: _searchFocus,
            label: 'Search your links',
            hint: 'Search your links',
            action: TextInputAction.search,
            style: const TextStyle(fontSize: 17),
            onChanged: nom.search,
          ),
        ),
        RoundButton(
          NomIcons.close,
          label: 'Close search',
          iconSize: 20,
          onTap: _endSearch,
        ),
      ],
    ),
  );

  // Computer

  Widget _computer(Nom nom, Columns columns) {
    final three = columns == Columns.three;
    if (three) _keepOpen(nom);
    return SafeArea(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(width: three ? 264 : 232, child: _sidebar(nom)),
          Expanded(child: _middle(nom, three)),
          if (three)
            SizedBox(
              width: 372,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 24, 24, 24),
                child: LinkPanel(_open == null ? null : nom.byId(_open!)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _sidebar(Nom nom) {
    final c = NomColors.of(context);
    final text = Theme.of(context).textTheme;
    return ColoredBox(
      color: c.well,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 22),
                  child: Row(
                    spacing: 11,
                    children: [
                      const NomLogo(size: 40, corner: .3),
                      Flexible(
                        child: Text(
                          'NomNom',
                          style: text.titleLarge!.copyWith(fontSize: 27),
                        ),
                      ),
                    ],
                  ),
                ),
                Tap(
                  onTap: nom.clearFilters,
                  label: 'All links, ${nom.all.length}',
                  color: nom.picked.isEmpty ? c.line : null,
                  align: null,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'All links',
                        style: text.bodyMedium!.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '${nom.all.length}',
                        style: text.bodyMedium!.copyWith(color: c.quiet),
                      ),
                    ],
                  ),
                ),
                if (nom.allTags.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
                    child: Semantics(
                      header: true,
                      child: Text(
                        'Tags',
                        style: text.titleLarge!.copyWith(fontSize: 18),
                      ),
                    ),
                  ),
                  const TagRows(height: 36),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Tap(
              onTap: () => showSettings(context),
              label: 'Settings',
              align: Alignment.centerLeft,
              minWidth: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 10,
                children: [
                  const NomIcon(NomIcons.settings, size: 20),
                  Text(
                    'Settings',
                    style: text.bodyMedium!.copyWith(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _middle(Nom nom, bool three) {
    final c = NomColors.of(context);
    return Stack(
      children: [
        Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 12),
              child: Row(
                spacing: 12,
                children: [
                  Expanded(
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      padding: const EdgeInsets.fromLTRB(18, 1, 6, 1),
                      decoration: BoxDecoration(
                        color: c.well,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Row(
                        spacing: 10,
                        children: [
                          NomIcon(NomIcons.search, size: 20, color: c.quiet),
                          Expanded(
                            child: BareField(
                              controller: _search,
                              focus: _searchFocus,
                              label: 'Search your links',
                              hint: 'Search your links',
                              onChanged: nom.search,
                            ),
                          ),
                          if (nom.query.isNotEmpty)
                            RoundButton(
                              NomIcons.close,
                              label: 'Clear search',
                              size: 40,
                              iconSize: 18,
                              onTap: _endSearch,
                            ),
                        ],
                      ),
                    ),
                  ),
                  PillButton(
                    'Save a link',
                    icon: NomIcons.add,
                    height: 48,
                    fontSize: 16,
                    padding: 20,
                    color: Brand.mango,
                    textColor: Brand.ink,
                    onTap: () => showSave(context),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: LinkList(
                  controller: _scroll,
                  wide: true,
                  selected: _open,
                  selectedKey: _selected,
                  onShow: (link) {
                    setState(() => _open = link.id);
                    _page.requestFocus();
                    if (!three) showLink(context, link);
                  },
                  before: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 12, 10, 4),
                      child: Semantics(
                        header: true,
                        child: Text(
                          nom.picked.isEmpty ? 'Links' : nom.picked.join(' + '),
                          style: Theme.of(context).textTheme.displaySmall!
                              .copyWith(fontSize: 34),
                        ),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 10),
                      child: StatusLine(),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const Positioned(
          left: 24,
          right: 24,
          bottom: 24,
          child: Center(child: SizedBox(width: 420, child: _Message())),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.title, required this.size, this.action});
  final String title;
  final double size;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 46),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: 12,
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                style: Theme.of(context).textTheme.displaySmall!
                    .copyWith(fontSize: size, letterSpacing: size * -.02),
              ),
            ),
          ),
          ?action,
        ],
      ),
    ),
  );
}

/// The tags in a row above the links.
class _Chips extends StatelessWidget {
  const _Chips();

  @override
  Widget build(BuildContext context) {
    final nom = NomScope.of(context);
    final c = NomColors.of(context);
    final more = countTags(nom.shown)
        .where((t) => !nom.picked.contains(t.tag))
        .take(9);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
      child: Row(
        spacing: 8,
        children: [
          for (final tag in nom.picked)
            TagPill(
              tag,
              remove: true,
              label: 'Remove $tag',
              onTap: () => nom.toggleTag(tag),
            ),
          for (final (:tag, :count) in more)
            Tap(
              onTap: () => nom.toggleTag(tag),
              label: 'Show only $tag, ${countLinks(count)}',
              color: c.well,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                spacing: 7,
                children: [
                  Text(tag, style: Theme.of(context).textTheme.labelMedium),
                  Text(
                    '$count',
                    style: Theme.of(context).textTheme.labelMedium!.copyWith(
                      fontWeight: FontWeight.w400,
                      color: c.text.withValues(alpha: .72),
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

/// Links fade out behind the bar.
class _FadeOut extends StatelessWidget {
  const _FadeOut();
  @override
  Widget build(BuildContext context) {
    final color = NomColors.of(context).background;
    return IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            stops: const [.34, 1],
            colors: [color, color.withValues(alpha: 0)],
          ),
        ),
      ),
    );
  }
}

/// The floating, blurred bar.
class _Bar extends StatelessWidget {
  const _Bar({required this.child, required this.padding});
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final shape = BorderRadius.circular(33);
    return CustomPaint(
      painter: const _BarShadow(),
      child: ClipRRect(
        borderRadius: shape,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            height: 66,
            padding: padding,
            decoration: BoxDecoration(
              color: NomColors.of(context).tabBar,
              borderRadius: shape,
              border: Border.all(
                color: dark
                    ? const Color.fromRGBO(255, 255, 255, .1)
                    : const Color.fromRGBO(36, 18, 46, .1),
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// A shadow around the bar and not under it, because the bar is see-through.
class _BarShadow extends CustomPainter {
  const _BarShadow();

  @override
  void paint(Canvas canvas, Size size) {
    final bar = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(33),
    );
    canvas
      ..save()
      ..clipPath(
        Path.combine(
          PathOperation.difference,
          Path()..addRect((Offset.zero & size).inflate(60)),
          Path()..addRRect(bar),
        ),
      )
      ..drawRRect(
        bar.shift(const Offset(0, 10)),
        Paint()
          ..color = const Color.fromRGBO(36, 18, 46, .16)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 15),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_BarShadow old) => false;
}

class _Tab extends StatelessWidget {
  const _Tab(this.icon, this.text, {this.on = false, required this.onTap});
  final NomIcons icon;
  final String text;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = NomColors.of(context);
    final ink = on ? c.text : c.quiet;
    return Expanded(
      child: Tap(
        onTap: onTap,
        pressed: on,
        label: text,
        color: on ? c.well : null,
        radius: 27,
        minHeight: 54,
        // The bar has one height, so its text only grows a little.
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 2,
            children: [
              NomIcon(icon, size: 23, color: ink),
              Text(
                text,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  height: 1.35,
                  color: ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Above the bar: "Link saved" with Undo, or on the Tags tab how many links
/// have the chosen tags.
class _Message extends StatelessWidget {
  const _Message({this.onTags = false, this.onLinks});
  final bool onTags;
  final VoidCallback? onLinks;

  @override
  Widget build(BuildContext context) {
    final nom = NomScope.of(context);
    final c = NomColors.of(context);
    final toast = nom.toast;
    final style = TextStyle(
      fontSize: 16,
      height: 1.35,
      fontWeight: FontWeight.w500,
      color: c.onButton,
    );
    final child = toast != null
        ? Semantics(
            key: ValueKey(toast),
            liveRegion: true,
            container: true,
            child: Container(
              constraints: const BoxConstraints(minHeight: 58),
              padding: const EdgeInsets.fromLTRB(22, 6, 8, 6),
              decoration: BoxDecoration(
                color: c.button,
                borderRadius: BorderRadius.circular(29),
              ),
              child: Row(
                children: [
                  Expanded(child: Text(toast.text, style: style)),
                  if (toast.undo != null)
                    Tap(
                      onTap: nom.undo,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Text(
                        'Undo',
                        style: style.copyWith(
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.underline,
                          decorationColor: c.onButton,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          )
        : onTags && nom.picked.isNotEmpty
        ? Tap(
            key: const ValueKey('picked'),
            onTap: onLinks,
            label: 'Show ${countLinks(nom.shown.length)}',
            color: c.button,
            radius: 28,
            minHeight: 76,
            align: null,
            padding: const EdgeInsets.fromLTRB(22, 10, 12, 10),
            child: Row(
              spacing: 14,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        countLinks(nom.shown.length),
                        style: Theme.of(context).textTheme.titleLarge!
                            .copyWith(color: c.onButton, letterSpacing: -.2),
                      ),
                      Text(
                        nom.shown.take(5).map((l) => l.title).join(', '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.35,
                          color: c.onButton,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 52,
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: c.onButton,
                    shape: BoxShape.circle,
                  ),
                  child: NomIcon(NomIcons.next, size: 24, color: c.button),
                ),
              ],
            ),
          )
        : const SizedBox.shrink();
    return AnimatedSwitcher(
      duration: motion(context, 260),
      reverseDuration: motion(context, 120),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation.drive(CurveTween(curve: const Interval(0, .5))),
        child: SlideTransition(
          position: animation.drive(
            Tween(begin: const Offset(0, .35), end: Offset.zero)
            // Goes a little too far and comes back. Only the movement may do so.
            .chain(CurveTween(curve: const Cubic(.3, 1.4, .5, 1))),
          ),
          child: child,
        ),
      ),
      layoutBuilder: (current, _) => current ?? const SizedBox.shrink(),
      child: child,
    );
  }
}
