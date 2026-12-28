import 'package:material_ui/material_ui.dart';
import 'package:nomnom_core/core.dart';

import '../state/nom.dart';
import '../theme/theme.dart';
import 'icons.dart';
import 'widgets.dart';

/// Above the bar: "Link saved" with Undo, or on the Tags tab how many links
/// have the chosen tags.
class Message extends StatelessWidget {
  const Message({super.key, this.onTags = false, this.onLinks});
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
