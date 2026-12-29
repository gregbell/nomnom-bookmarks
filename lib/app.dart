import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nomnom_core/core.dart';

import 'state/nom.dart';
import 'state/setup.dart';
import 'theme/theme.dart';
import 'ui/home.dart';
import 'ui/save_sheet.dart';
import 'ui/welcome.dart';

class NomNomApp extends StatefulWidget {
  const NomNomApp({
    super.key,
    required this.nom,
    required this.setup,
    this.links,
  });

  final Nom nom;
  final Setup setup;

  /// Links that other apps open or share with NomNom.
  final Stream<Incoming>? links;

  @override
  State<NomNomApp> createState() => _NomNomAppState();
}

class _NomNomAppState extends State<NomNomApp> with WidgetsBindingObserver {
  final _navigator = GlobalKey<NavigatorState>();
  StreamSubscription<Incoming>? _links;
  Incoming? _waiting;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _links = widget.links?.listen(_take);
    widget.nom.addListener(_showWaiting);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.nom.removeListener(_showWaiting);
    _links?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !widget.nom.ready) return;
    unawaited(widget.nom.resume());
    final setup = widget.setup;
    // Back from GitHub's page: see whether something changed there.
    if ((setup.step == SetupStep.install || setup.step == SetupStep.create) &&
        !setup.busy) {
      unawaited(setup.look());
    }
  }

  void _take(Incoming link) {
    if (link.uri case final uri? when uri.host == SignIn.appLink.host) {
      return widget.setup.takeLink(uri);
    }
    _waiting = link;
    _showWaiting();
  }

  /// Opens the save sheet, filled in. It never saves by itself: any web page can
  /// open a nomnom:// link.
  void _showWaiting() {
    final link = _waiting;
    if (link == null || !widget.nom.ready) return;
    _waiting = null;
    void show(Duration _) {
      final navigator = _navigator.currentState;
      if (navigator == null || !navigator.mounted) return;
      if (link.address == null) {
        return widget.nom.say('There is no web address in that');
      }
      // Any page can do this at any moment, so what someone is typing stays.
      navigator.popUntil((route) => route.isFirst || holdsWork(route));
      showSave(navigator.context, address: link.address, title: link.title);
    }

    // A quiet app draws no frames, so ask for one.
    WidgetsBinding.instance
      ..addPostFrameCallback(show)
      ..ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) => NomScope(
    notifier: widget.nom,
    child: SetupScope(
      notifier: widget.setup,
      child: ListenableBuilder(
        listenable: widget.nom,
        builder: (context, _) {
          final nom = widget.nom;
          return MaterialApp(
            title: 'NomNom Bookmarks',
            navigatorKey: _navigator,
            debugShowCheckedModeBanner: false,
            theme: nomTheme(Brightness.light),
            darkTheme: nomTheme(Brightness.dark),
            themeMode: ThemeMode.values.byName(nom.look.name),
            themeAnimationDuration:
                MediaQuery.maybeDisableAnimationsOf(context) ?? false
                ? Duration.zero
                : const Duration(milliseconds: 200),
            builder: (context, child) => SystemBars(child: child!),
            home: !nom.ready
                ? const Scaffold()
                : nom.welcome
                ? const Welcome()
                : const Home(),
          );
        },
      ),
    ),
  );
}

/// See-through system bars with icons that show up on the theme.
class SystemBars extends StatelessWidget {
  const SystemBars({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => AnnotatedRegion(
    value:
        (Theme.of(context).brightness == Brightness.dark
                ? SystemUiOverlayStyle.light
                : SystemUiOverlayStyle.dark)
            .copyWith(
              statusBarColor: Colors.transparent,
              systemNavigationBarColor: Colors.transparent,
            ),
    child: child,
  );
}

/// Something another app sent: a `nomnom://` link, or shared text.
class Incoming {
  Incoming.uri(Uri this.uri)
    : address = uri.host == 'save'
          ? addressIn(wordsOf(uri)['url'] ?? '')
          : null,
      title = _tidy(wordsOf(uri)['title']);

  Incoming.shared(String text, {String? subject})
    : uri = null,
      address = addressIn(text),
      title = _tidy(subject);

  final Uri? uri;

  /// Null when there was no web address in it.
  final String? address;
  final String? title;

  static String? _tidy(String? text) {
    final line = text?.replaceAll(RegExp(r'\s+'), ' ').trim() ?? '';
    if (line.isEmpty) return null;
    return line.length > 300 ? line.substring(0, 300) : line;
  }
}
