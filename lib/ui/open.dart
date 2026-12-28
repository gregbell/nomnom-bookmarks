import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:url_launcher/url_launcher.dart';

import '../state/nom.dart';

/// Tests put their own here.
Future<bool> Function(Uri page) launch = (page) =>
    launchUrl(page, mode: LaunchMode.externalApplication);

/// Opens a page in the system browser. Only ever web pages: a saved address can
/// come from anywhere.
Future<bool> openPage(Uri page) async {
  if (!page.isScheme('http') && !page.isScheme('https')) return false;
  try {
    return await launch(page);
  } on PlatformException {
    return false;
  }
}

Future<void> openLink(BuildContext context, String url) async {
  final nom = NomScope.read(context);
  final page = Uri.tryParse(url);
  if (page == null || !await openPage(page)) {
    nom.say('This link could not be opened');
  }
}

Future<void> copyLink(Nom nom, String url) async {
  await Clipboard.setData(ClipboardData(text: url));
  nom.say('Link copied');
}
