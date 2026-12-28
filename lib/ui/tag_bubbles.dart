import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nomnom_core/core.dart';

import '../state/nom.dart';
import '../theme/theme.dart';
import 'widgets.dart';

/// Every tag as a bubble. Tap one to filter, tap more to narrow.
class TagBubbles extends StatefulWidget {
  const TagBubbles({super.key, required this.bottom});

  /// Room under the last bubble for the bar that floats over it.
  final double bottom;

  /// More than this and the picture stops being one.
  static const most = 60;

  @override
  State<TagBubbles> createState() => _TagBubblesState();
}

class _TagBubblesState extends State<TagBubbles> {
  List<TagCount> _tags = const [];
  double _width = 0;
  ({List<Bubble> bubbles, double height}) _picture = (
    bubbles: const [],
    height: 0,
  );

  /// Only when a tag or a count changes, so nothing jumps while filtering.
  void _pack(List<TagCount> all, double width) {
    final tags = all.take(TagBubbles.most).toList();
    if (width == _width && listEquals(tags, _tags)) return;
    _tags = tags;
    _width = width;
    _picture = packBubbles(tags, width);
  }

  @override
  Widget build(BuildContext context) {
    final nom = NomScope.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final width = (box.maxWidth - 16).clamp(0.0, 560.0);
        _pack(nom.allTags, width);
        return SingleChildScrollView(
          padding: EdgeInsets.only(bottom: widget.bottom),
          child: Column(
            children: [
              const SizedBox(height: 16),
              SizedBox(
                width: width,
                height: _picture.height,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    for (final bubble in _picture.bubbles)
                      Positioned(
                        left: bubble.x - bubble.radius,
                        top: bubble.y - bubble.radius,
                        width: bubble.radius * 2,
                        height: bubble.radius * 2,
                        child: _BubbleButton(bubble),
                      ),
                  ],
                ),
              ),
              if (nom.allTags.length > TagBubbles.most)
                Padding(
                  padding: const EdgeInsets.only(top: 20),
                  child: PillButton(
                    'Show all ${nom.allTags.length} tags',
                    onTap: () => showNomSheet<void>(
                      context,
                      name: 'All tags',
                      builder: (_) => const SheetBody(
                        header: _SheetTitle('All tags'),
                        children: [SizedBox(height: 8), TagRows()],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _SheetTitle extends StatelessWidget {
  const _SheetTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Text(text, style: Theme.of(context).textTheme.headlineSmall),
  );
}

class _BubbleButton extends StatelessWidget {
  const _BubbleButton(this.bubble);
  final Bubble bubble;

  @override
  Widget build(BuildContext context) {
    final nom = NomScope.of(context);
    final c = NomColors.of(context);
    final tag = bubble.tag, r = bubble.radius;
    final on = nom.picked.contains(tag);
    final left = nom.shownTags[tag] ?? 0;
    final off = !on && nom.picked.isNotEmpty && left == 0;
    final ink = off ? c.quiet : Brand.ink;
    final count = nom.picked.isEmpty ? bubble.count : left;
    // The size says enough. Bigger text would not fit, and above 130% this
    // screen shows a list instead.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.1,
      child: AnimatedScale(
        scale: on ? 1.06 : (off ? .86 : 1),
        duration: motion(context, 280),
        curve: const Cubic(.3, 1.5, .5, 1),
        child: Tap(
          onTap: off ? null : () => nom.toggleTag(tag),
          pressed: on,
          label: '$tag, ${countLinks(bubble.count)}',
          color: off ? c.well : tagColor(tag),
          radius: r,
          border: on ? Border.all(color: c.text, width: 5) : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  tag,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: headingFont,
                    fontWeight: FontWeight.w600,
                    fontSize: _size(r, tag.length),
                    height: 1.1,
                    letterSpacing: -.15,
                    color: ink,
                  ),
                ),
                Text(
                  count == 0 ? '' : '$count',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    height: 1.1,
                    color: ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The drawn sizes, a little smaller for a name that would not fit.
  static double _size(double radius, int letters) {
    final drawn = radius > 60
        ? 22.0
        : radius > 50
        ? 17.0
        : radius > 40
        ? 16.0
        : 14.0;
    final fits = (radius * 2 - 12) / (letters * .52);
    return fits.clamp(11.0, drawn);
  }
}

/// Every tag as a plain row. The computer's sidebar, the full list, and what
/// people with large text see instead of bubbles.
class TagRows extends StatelessWidget {
  const TagRows({super.key, this.height = 44});
  final double height;

  @override
  Widget build(BuildContext context) {
    final nom = NomScope.of(context);
    final c = NomColors.of(context);
    final filtering = nom.picked.isNotEmpty || nom.query.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (:tag, :count) in nom.allTags)
          () {
            final on = nom.picked.contains(tag);
            final left = nom.shownTags[tag] ?? 0;
            final off = !on && left == 0;
            final ink = on ? Brand.ink : c.text;
            return Opacity(
              opacity: off ? .62 : 1,
              child: Tap(
                onTap: () => nom.toggleTag(tag),
                pressed: on,
                label: '$tag, ${countLinks(filtering ? left : count)}',
                color: on ? tagColor(tag) : null,
                radius: height / 2,
                minHeight: height,
                align: null,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 5,
                ),
                child: Row(
                  spacing: 11,
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: on ? Brand.ink : tagColor(tag),
                        shape: BoxShape.circle,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        tag,
                        style: TextStyle(
                          fontSize: 15,
                          height: 1.4,
                          fontWeight: on ? FontWeight.w600 : FontWeight.w400,
                          color: ink,
                        ),
                      ),
                    ),
                    Text(
                      filtering ? (left == 0 ? '' : '$left') : '$count',
                      style: TextStyle(fontSize: 15, height: 1.4, color: ink),
                    ),
                  ],
                ),
              ),
            );
          }(),
      ],
    );
  }
}
