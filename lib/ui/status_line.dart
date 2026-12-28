import 'package:material_ui/material_ui.dart';

import '../state/nom.dart';
import '../theme/theme.dart';
import 'open.dart';
import 'welcome.dart';

/// One quiet line under the title, and only when there is something to say.
class StatusLine extends StatelessWidget {
  const StatusLine({super.key});

  @override
  Widget build(BuildContext context) {
    final nom = NomScope.of(context);
    final c = NomColors.of(context);
    final (text, action, act) = statusWords(context, nom);
    return AnimatedSize(
      duration: motionOf(context),
      alignment: Alignment.topLeft,
      child: text == null
          ? const SizedBox(width: double.infinity)
          : Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    Text(text, style: Theme.of(context).textTheme.bodySmall),
                    if (action != null)
                      InkWell(
                        onTap: act,
                        borderRadius: BorderRadius.circular(10),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 32),
                          child: Align(
                            widthFactor: 1,
                            heightFactor: 1,
                            child: Text(
                              action,
                              style: TextStyle(
                                fontSize: 14,
                                height: 1.35,
                                fontWeight: FontWeight.w600,
                                color: c.link,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
    );
  }

  static Duration motionOf(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 180);
}

/// What to say about sync, and what the person can do about it.
(String?, String?, VoidCallback?) statusWords(BuildContext context, Nom nom) {
  void signIn() => showSetup(context);
  return switch (nom.sync) {
    _ when nom.lookingAround => (
      'These are sample links.',
      'Set up NomNom',
      signIn,
    ),
    SyncState.off || SyncState.idle || SyncState.syncing => (null, null, null),
    SyncState.offline => ('Offline. Changes will sync later.', null, null),
    SyncState.failed => ('Not synced yet. NomNom will try again.', null, null),
    SyncState.signedOut => ('Signed out of GitHub.', 'Sign in', signIn),
    SyncState.locked => (
      'Your keyring is locked, so links are not syncing.',
      'Try again',
      nom.syncNow,
    ),
    SyncState.noAccess => (
      'NomNom can’t open your bookmarks repo.',
      'Fix it',
      () => openPage(Uri.parse('https://github.com/settings/installations')),
    ),
    SyncState.newer => (
      'Your links need a newer NomNom. Changes stay on this device.',
      null,
      null,
    ),
  };
}
