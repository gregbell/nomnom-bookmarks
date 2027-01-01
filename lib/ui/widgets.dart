import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nomnom_core/core.dart';

import '../theme/theme.dart';
import 'icons.dart';

/// Phone below 760, two columns up to 1100, then three.
enum Columns { one, two, three }

Columns columnsOf(BuildContext context) =>
    switch (MediaQuery.sizeOf(context).width) {
      < 760 => Columns.one,
      <= 1100 => Columns.two,
      _ => Columns.three,
    };

/// How long something moves. Not at all when the system asks for less motion.
Duration motion(BuildContext context, int ms) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : Duration(milliseconds: ms);

/// Everything that can be tapped: a shape with a color, a focus ring, and a
/// place to tap that is at least 44 high and wide.
class Tap extends StatefulWidget {
  const Tap({
    super.key,
    required this.onTap,
    required this.child,
    this.color,
    this.radius = 22,
    this.label,
    this.pressed,
    this.minWidth = 44,
    this.minHeight = 44,
    this.padding = EdgeInsets.zero,
    this.border,
    this.isLink = false,
    this.align = Alignment.center,
    this.shadow,
  });

  final VoidCallback? onTap;
  final Widget child;
  final Color? color;
  final double radius;

  /// For screen readers, in place of the text inside.
  final String? label;

  /// Whether this is a toggle, and if so whether it is on.
  final bool? pressed;
  final double minWidth, minHeight;
  final EdgeInsets padding;
  final BoxBorder? border;
  final bool isLink;
  final AlignmentGeometry? align;
  final List<BoxShadow>? shadow;

  @override
  State<Tap> createState() => _TapState();
}

class _TapState extends State<Tap> {
  bool _ring = false, _down = false, _over = false;

  @override
  Widget build(BuildContext context) {
    final on = widget.onTap != null;
    final shape = BorderRadius.circular(widget.radius);
    return Semantics(
      container: true,
      button: !widget.isLink,
      link: widget.isLink,
      enabled: on,
      toggled: widget.pressed,
      label: widget.label,
      excludeSemantics: widget.label != null,
      onTap: widget.label != null ? widget.onTap : null,
      child: FocusableActionDetector(
        enabled: on,
        mouseCursor: on ? SystemMouseCursors.click : MouseCursor.defer,
        onShowFocusHighlight: (ring) => setState(() => _ring = ring),
        onShowHoverHighlight: (over) => setState(() => _over = over),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) => widget.onTap?.call(),
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onTapDown: on ? (_) => setState(() => _down = true) : null,
          onTapUp: (_) => setState(() => _down = false),
          onTapCancel: () => setState(() => _down = false),
          child: AnimatedOpacity(
            duration: motion(context, 90),
            opacity: _down ? .62 : (_over ? .86 : 1),
            child: Container(
              constraints: BoxConstraints(
                minWidth: widget.minWidth,
                minHeight: widget.minHeight,
              ),
              padding: widget.padding,
              alignment: null,
              decoration: BoxDecoration(
                color: widget.color,
                borderRadius: shape,
                border: widget.border,
                boxShadow: widget.shadow,
              ),
              foregroundDecoration: _ring
                  ? BoxDecoration(
                      borderRadius: shape,
                      border: Border.all(
                        color: Brand.focus,
                        width: 3,
                        strokeAlign: BorderSide.strokeAlignOutside,
                      ),
                    )
                  : null,
              child: widget.align == null
                  ? widget.child
                  : Align(
                      alignment: widget.align!,
                      widthFactor: 1,
                      heightFactor: 1,
                      child: widget.child,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A round button with one icon.
class RoundButton extends StatelessWidget {
  const RoundButton(
    this.icon, {
    super.key,
    required this.label,
    required this.onTap,
    this.size = 44,
    this.iconSize = 23,
    this.color,
    this.iconColor,
    this.isLink = false,
    this.shadow,
  });

  final NomIcons icon;
  final String label;
  final VoidCallback? onTap;
  final double size, iconSize;
  final Color? color, iconColor;
  final bool isLink;
  final List<BoxShadow>? shadow;

  @override
  Widget build(BuildContext context) {
    final c = NomColors.of(context);
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      waitDuration: const Duration(milliseconds: 600),
      child: Tap(
        onTap: onTap,
        label: label,
        color: color ?? c.well,
        radius: size / 2,
        minWidth: size,
        minHeight: size,
        isLink: isLink,
        shadow: shadow,
        child: NomIcon(icon, size: iconSize, color: iconColor ?? c.text),
      ),
    );
  }
}

/// A pill with words on it.
class PillButton extends StatelessWidget {
  const PillButton(
    this.text, {
    super.key,
    required this.onTap,
    this.color,
    this.textColor,
    this.height = 44,
    this.fontSize = 15,
    this.weight = FontWeight.w600,
    this.padding = 18,
    this.icon,
  });

  final String text;
  final VoidCallback? onTap;
  final Color? color, textColor;
  final double height, fontSize, padding;
  final FontWeight weight;
  final NomIcons? icon;

  @override
  Widget build(BuildContext context) {
    final c = NomColors.of(context);
    final ink = textColor ?? c.text;
    return Tap(
      onTap: onTap,
      color: color ?? c.well,
      radius: 32,
      minHeight: height,
      padding: EdgeInsets.symmetric(horizontal: padding, vertical: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          if (icon != null) NomIcon(icon!, size: fontSize + 5, color: ink),
          Flexible(
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: weight,
                color: ink,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The wide button at the end of a sheet.
class MainButton extends StatelessWidget {
  const MainButton(
    this.text, {
    super.key,
    required this.onTap,
    this.isLink = false,
    this.busy = false,
  });

  final String text;
  final VoidCallback? onTap;
  final bool isLink, busy;

  @override
  Widget build(BuildContext context) {
    final c = NomColors.of(context);
    return Opacity(
      opacity: onTap == null && !busy ? .5 : 1,
      child: Tap(
        onTap: onTap,
        color: c.button,
        radius: 34,
        minHeight: 60,
        minWidth: double.infinity,
        isLink: isLink,
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            if (busy) Spinner(color: c.onButton),
            Flexible(
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelLarge!
                    .copyWith(color: c.onButton),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class Spinner extends StatelessWidget {
  const Spinner({super.key, this.color, this.size = 18});
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CircularProgressIndicator(
      strokeWidth: 2.4,
      strokeCap: StrokeCap.round,
      color: color ?? NomColors.of(context).quiet,
      // A still ring when the system asks for less motion.
      value: MediaQuery.disableAnimationsOf(context) ? .7 : null,
    ),
  );
}

/// The color of a link comes from its first tag. No tags: the well color.
Color linkColor(BuildContext context, Iterable<String> tags) =>
    tags.isEmpty ? NomColors.of(context).well : tagColor(tags.first);

/// Text on a [linkColor].
Color onLinkColor(BuildContext context, Iterable<String> tags) =>
    tags.isEmpty ? NomColors.of(context).text : Brand.ink;

/// The rounded square with a link's first letter.
class Tile extends StatelessWidget {
  const Tile({
    super.key,
    required this.title,
    required this.tags,
    this.size = 54,
  });

  final String title;
  final Iterable<String> tags;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: AnimatedContainer(
      duration: motion(context, 200),
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: linkColor(context, tags),
        borderRadius: BorderRadius.circular(size / 3),
      ),
      child: Text(
        tileLetter(title),
        textScaler: TextScaler.noScaling, // a picture, not text to read
        style: TextStyle(
          fontFamily: headingFont,
          fontWeight: FontWeight.w700,
          fontSize: size * .48,
          height: 1,
          color: onLinkColor(context, tags),
        ),
      ),
    ),
  );
}

/// A tag's name with its colored dot, as under a link in the list.
class DotTag extends StatelessWidget {
  const DotTag(this.tag, {super.key, this.dot = 9, this.color});
  final String tag;
  final double dot;
  final Color? color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 6,
    children: [
      Container(
        width: dot,
        height: dot,
        decoration: BoxDecoration(color: tagColor(tag), shape: BoxShape.circle),
      ),
      Flexible(
        child: Text(
          tag,
          style: TextStyle(
            fontSize: 14,
            height: 1.35,
            color: color ?? NomColors.of(context).text,
          ),
        ),
      ),
    ],
  );
}

/// A tag on its own color.
class TagPill extends StatelessWidget {
  const TagPill(
    this.tag, {
    super.key,
    required this.onTap,
    required this.label,
    this.remove = false,
    this.color,
    this.height = 44,
  });

  final String tag, label;
  final VoidCallback onTap;

  /// Shows a cross.
  final bool remove;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    label: label,
    color: color ?? tagColor(tag),
    minHeight: height,
    padding: EdgeInsets.fromLTRB(17, 6, remove ? 13 : 17, 6),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 7,
      children: [
        Flexible(
          child: Text(
            tag,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w500,
              height: 1.35,
              color: Brand.ink,
            ),
          ),
        ),
        if (remove) const NomIcon(NomIcons.close, size: 15, color: Brand.ink),
      ],
    ),
  );
}

/// The switch from the prototype.
class NomSwitch extends StatelessWidget {
  const NomSwitch({
    super.key,
    required this.on,
    required this.label,
    required this.onChanged,
  });
  final bool on;
  final String label;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Tap(
    onTap: () => onChanged(!on),
    label: label,
    pressed: on,
    radius: 17,
    minWidth: 60,
    child: AnimatedContainer(
      duration: motion(context, 180),
      width: 60,
      height: 34,
      padding: const EdgeInsets.all(3),
      alignment: on ? Alignment.centerRight : Alignment.centerLeft,
      decoration: BoxDecoration(
        color: on ? const Color(0xFF7C5CFF) : const Color(0xFF8B8094),
        borderRadius: BorderRadius.circular(17),
      ),
      child: const SizedBox.square(
        dimension: 28,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
          ),
        ),
      ),
    ),
  );
}

/// Three choices next to each other, one of them on.
class Choice<T> extends StatelessWidget {
  const Choice({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
  });
  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = NomColors.of(context);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: c.well,
        borderRadius: BorderRadius.circular(26),
      ),
      child: Row(
        children: [
          for (final MapEntry(key: option, value: name) in options.entries)
            Expanded(
              child: Tap(
                onTap: () => onChanged(option),
                pressed: option == value,
                label: name,
                color: option == value ? c.button : null,
                child: Text(
                  name,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: option == value
                        ? FontWeight.w600
                        : FontWeight.w500,
                    height: 1.35,
                    color: option == value ? c.onButton : c.text,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A text field with nothing around it. Put it in a well.
class BareField extends StatelessWidget {
  const BareField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.style,
    this.focus,
    this.lines = 1,
    this.maxLines,
    this.keyboard,
    this.action,
    this.onChanged,
    this.onSubmitted,
    this.autofocus = false,
    this.room = const EdgeInsets.symmetric(vertical: 10),
  });

  /// Around the text, and part of the field: it makes one line easy to tap.
  final EdgeInsets room;
  final TextEditingController controller;
  final String label;
  final String? hint;
  final TextStyle? style;
  final FocusNode? focus;
  final int lines;
  final int? maxLines;
  final TextInputType? keyboard;
  final TextInputAction? action;
  final ValueChanged<String>? onChanged, onSubmitted;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final c = NomColors.of(context);
    final style = Theme.of(context).textTheme.bodyMedium!.merge(this.style);
    return Semantics(
      label: label,
      child: TextField(
        controller: controller,
        focusNode: focus,
        minLines: lines,
        maxLines: maxLines ?? lines,
        autofocus: autofocus,
        keyboardType: keyboard,
        textInputAction: action,
        autocorrect: keyboard != TextInputType.url,
        enableSuggestions: keyboard != TextInputType.url,
        onChanged: onChanged,
        onSubmitted: onSubmitted,
        // Submitting a tag keeps the cursor in the field.
        onEditingComplete: onSubmitted == null ? null : () {},
        cursorColor: c.link,
        style: style,
        decoration: InputDecoration(
          border: InputBorder.none,
          isDense: true,
          contentPadding: room,
          hintText: hint,
          hintStyle: style.copyWith(
            color: c.quiet,
            fontWeight: FontWeight.w400,
          ),
        ),
      ),
    );
  }
}

/// A sheet on phones, and a panel in the middle on computers.
Future<T?> showNomSheet<T>(
  BuildContext context, {
  required String name,
  required WidgetBuilder builder,
}) {
  final phone = columnsOf(context) == Columns.one;
  return Navigator.of(context).push<T>(
    _SheetRoute(
      name: name,
      phone: phone,
      builder: builder,
      time: motion(context, phone ? 340 : 260),
    ),
  );
}

class _SheetRoute<T> extends PopupRoute<T> {
  _SheetRoute({
    required this.name,
    required this.phone,
    required this.builder,
    required this.time,
  });

  /// For screen readers only. Not for [RouteSettings]: Flutter reads a name there
  /// as an address, and fails on a title like "Show HN: a small tool".
  final String name;
  final bool phone;
  final WidgetBuilder builder;
  final Duration time;

  @override
  Color get barrierColor => const Color.fromRGBO(22, 10, 29, .46);
  @override
  bool get barrierDismissible => true;
  @override
  String get barrierLabel => 'Close this sheet';
  @override
  Duration get transitionDuration => time;
  @override
  Duration get reverseTransitionDuration => time * .7;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> a,
    Animation<double> b,
  ) => phone ? _phone(context) : _panel(context);

  Widget _content(BuildContext context) => Semantics(
    scopesRoute: true,
    namesRoute: true,
    explicitChildNodes: true,
    label: name,
    child: Material(
      type: MaterialType.transparency,
      child: Builder(builder: builder),
    ),
  );

  Widget _phone(BuildContext context) {
    final c = NomColors.of(context);
    return Padding(
      // Stay above the keyboard, and below the clock.
      padding: EdgeInsets.only(
        top: MediaQuery.paddingOf(context).top + 24,
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(maxWidth: 640),
          decoration: BoxDecoration(
            color: c.sheet,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(36)),
          ),
          clipBehavior: Clip.antiAlias,
          child: _DragDown(
            onDone: () => Navigator.of(context).maybePop(),
            child: SafeArea(top: false, child: _content(context)),
          ),
        ),
      ),
    );
  }

  Widget _panel(BuildContext context) => SafeArea(
    minimum: const EdgeInsets.all(24),
    child: Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 520),
        decoration: BoxDecoration(
          color: NomColors.of(context).sheet,
          borderRadius: BorderRadius.circular(36),
        ),
        clipBehavior: Clip.antiAlias,
        child: _content(context),
      ),
    ),
  );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> a,
    Animation<double> b,
    Widget child,
  ) {
    if (phone) {
      return SlideTransition(
        position: a.drive(
          Tween(
            begin: const Offset(0, 1),
            end: Offset.zero,
          ).chain(CurveTween(curve: const Cubic(.2, .9, .25, 1))),
        ),
        child: child,
      );
    }
    final pop = CurvedAnimation(parent: a, curve: const Cubic(.3, 1.4, .5, 1));
    return FadeTransition(
      opacity: a,
      child: ScaleTransition(
        scale: pop.drive(Tween(begin: .96, end: 1)),
        child: child,
      ),
    );
  }
}

/// The handle at the top of a phone sheet. Dragging it down closes the sheet.
class _DragDown extends StatefulWidget {
  const _DragDown({required this.child, required this.onDone});
  final Widget child;
  final VoidCallback onDone;
  @override
  State<_DragDown> createState() => _DragDownState();
}

class _DragDownState extends State<_DragDown> {
  double _y = 0;

  @override
  Widget build(BuildContext context) => Transform.translate(
    offset: Offset(0, _y),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragUpdate: (d) =>
              setState(() => _y = (_y + d.delta.dy).clamp(0, double.infinity)),
          onVerticalDragEnd: (d) {
            if (_y > 90 || (d.primaryVelocity ?? 0) > 600) {
              return widget.onDone();
            }
            setState(() => _y = 0);
          },
          onVerticalDragCancel: () => setState(() => _y = 0),
          child: ExcludeSemantics(
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.only(top: 10, bottom: 14),
              alignment: Alignment.center,
              child: Container(
                width: 40,
                height: 5,
                decoration: BoxDecoration(
                  color: NomColors.of(context).line,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
          ),
        ),
        Flexible(child: widget.child),
      ],
    ),
  );
}

/// What goes in a sheet: a title with a close button, the content, and a button
/// that stays in view.
class SheetBody extends StatelessWidget {
  const SheetBody({
    super.key,
    required this.header,
    required this.children,
    this.footer,
  });

  /// Next to the close button.
  final Widget header;
  final List<Widget> children;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final phone = columnsOf(context) == Columns.one;
    final side = phone ? 20.0 : 28.0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              side,
              phone ? 0 : 24,
              side,
              footer == null ? 26 : 8,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 12,
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: header,
                      ),
                    ),
                    RoundButton(
                      NomIcons.close,
                      label: 'Close',
                      iconSize: 20,
                      onTap: () => Navigator.of(context).maybePop(),
                    ),
                  ],
                ),
                ...children,
              ],
            ),
          ),
        ),
        if (footer != null)
          Padding(
            padding: EdgeInsets.fromLTRB(side, 8, side, phone ? 24 : 28),
            child: footer,
          ),
      ],
    );
  }
}

/// Says [text] to a screen reader, without anything on screen.
void announce(BuildContext context, String text) =>
    SemanticsService.sendAnnouncement(
      View.of(context),
      text,
      TextDirection.ltr,
    );

bool get isMac => _platform == TargetPlatform.macOS;
bool get isComputer => const {
  TargetPlatform.linux,
  TargetPlatform.macOS,
  TargetPlatform.windows,
}.contains(_platform);
TargetPlatform get _platform => ThemeData.fallback().platform;

/// Ctrl, or Cmd on a Mac.
SingleActivator command(LogicalKeyboardKey key) =>
    SingleActivator(key, control: !isMac, meta: isMac);
