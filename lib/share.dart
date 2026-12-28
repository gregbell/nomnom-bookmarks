import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'state/nom.dart';
import 'theme/theme.dart';
import 'ui/message.dart';
import 'ui/save_sheet.dart';

/// Android: only the save sheet, over the app that shared the page. When it is
/// done, that app is in front again.
///
/// This runs apart from the main app, in its own process, the way the `nomnom`
/// command does on a computer. The locks on the data folder keep the two from
/// undoing each other's work.
class ShareApp extends StatelessWidget {
  const ShareApp({
    super.key,
    required this.nom,
    required this.shared,
    this.leave = SystemNavigator.pop,
  });

  final Nom nom;
  final Incoming shared;
  final Future<void> Function() leave;

  @override
  Widget build(BuildContext context) => NomScope(
    notifier: nom,
    child: ListenableBuilder(
      listenable: nom,
      builder: (context, _) => MaterialApp(
        title: 'NomNom Bookmarks',
        debugShowCheckedModeBanner: false,
        color: Colors.transparent,
        theme: nomTheme(Brightness.light),
        darkTheme: nomTheme(Brightness.dark),
        themeMode: ThemeMode.values.byName(nom.look.name),
        builder: (context, child) => SystemBars(child: child!),
        home: nom.ready ? _Share(shared, leave) : const SizedBox.shrink(),
      ),
    ),
  );
}

class _Share extends StatefulWidget {
  const _Share(this.shared, this.leave);
  final Incoming shared;
  final Future<void> Function() leave;
  @override
  State<_Share> createState() => _ShareState();
}

class _ShareState extends State<_Share> {
  Timer? _timer;
  bool _left = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    final nom = NomScope.read(context);
    if (widget.shared.address == null) {
      nom.say('There is no web address in that');
    } else {
      await showSave(
        context,
        address: widget.shared.address,
        title: widget.shared.title,
      );
    }
    if (nom.toast == null) return _leave(); // closed without saving
    _timer = Timer(const Duration(milliseconds: 2600), _finish);
  }

  /// Leaves after the message has been read and the sync is done. A sync that
  /// takes long is cut off, which is safe: the app finishes it next time.
  Future<void> _finish() async {
    final nom = NomScope.read(context);
    for (var i = 0; i < 20 && nom.sync == SyncState.syncing; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    await _leave();
  }

  Future<void> _leave() async {
    if (_left) return;
    _left = true;
    await widget.leave();
  }

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onTap: _leave,
          ),
        ),
        const Positioned(
          left: 16,
          right: 16,
          bottom: 28,
          child: SafeArea(child: Message()),
        ),
      ],
    ),
  );
}
