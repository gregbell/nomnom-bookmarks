import 'dart:async';
import 'dart:io';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nomnom_core/core.dart';

import 'app.dart';
import 'platform/store.dart';
import 'platform/summaries.dart';
import 'share.dart';
import 'state/nom.dart';
import 'state/setup.dart';
import 'ui/open.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(_fontLicenses);
  // Listen first, so the link that started the app is not missed.
  final links = AppLinks().uriLinkStream.map(Incoming.uri);

  final folder = Folder(await openFolder());
  final nom = Nom(
    folder: folder,
    account: Account(
      folder: folder,
      store: await openStore(),
      signIn: signInForThisBuild(),
    ),
    inbox: await openInbox(),
    watchFolder: isComputerNow,
  );
  final setup = Setup(
    nom,
    open: openPage,
    useAppLink: !(Platform.isLinux || Platform.isWindows),
  );
  runApp(NomNomApp(nom: nom, setup: setup, links: links));
  unawaited(findSummaries());
  if (Platform.isLinux || Platform.isMacOS) {
    final command = commandBeside(Platform.resolvedExecutable);
    if (command != null) unawaited(connectBrowsers(command));
  }
  await nom.start();
}

/// Where Android starts when another app shares a page. See `ShareActivity.kt`.
@pragma('vm:entry-point')
Future<void> share(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  final folder = Folder(await openFolder());
  final nom = Nom(
    folder: folder,
    account: Account(
      folder: folder,
      store: await openStore(),
      signIn: signInForThisBuild(),
      renews: false,
    ),
    syncAtStart: false,
    syncDelay: Duration.zero,
  );
  runApp(
    ShareApp(
      nom: nom,
      shared: Incoming.shared(args.first, subject: args.elementAtOrNull(1)),
    ),
  );
  await nom.start();
}

bool get isComputerNow =>
    Platform.isLinux || Platform.isMacOS || Platform.isWindows;

/// The fonts are free to ship as long as their license comes along.
Stream<LicenseEntry> _fontLicenses() async* {
  for (final font in ['Gabarito', 'Onest']) {
    yield LicenseEntryWithLineBreaks([
      font,
    ], await rootBundle.loadString('assets/fonts/$font-OFL.txt'));
  }
}
