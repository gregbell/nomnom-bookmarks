import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'find.dart';
import 'folder.dart';
import 'link.dart';
import 'page.dart';
import 'save.dart';
import 'web_address.dart';

/// The NomNom button for Chrome and the browsers made from it (`extension/`).
///
/// The browser starts the `nomnom` command for each question, sends one message
/// and reads one answer. The button can look up a page and save it, and nothing
/// else. It never sees the sign-in. See docs/BROWSER.md.

/// Follows from `key` in `extension/manifest.json`.
const extensionId = 'bjfdlciinnijmgpljlboljkdceodjplf';
const extensionOrigin = 'chrome-extension://$extensionId/';

/// What the button calls this program.
const browserHost = 'io.github.gregbell.nomnom';

/// Chrome's limit for an answer, and far more than a question needs.
const _mostBytes = 1 << 20;

/// Reads one message: four bytes with its length, then JSON. Null when there is
/// none, or it is not written like that.
Future<Object?> readMessage(Stream<List<int>> input) async {
  final bytes = BytesBuilder();
  await for (final chunk in input) {
    bytes.add(chunk);
    if (bytes.length < 4) continue;
    final all = bytes.toBytes();
    final length = ByteData.sublistView(all).getUint32(0, Endian.host);
    if (length > _mostBytes) return null;
    if (all.length < 4 + length) continue;
    try {
      return jsonDecode(utf8.decode(all.sublist(4, 4 + length)));
    } on FormatException {
      return null;
    }
  }
  return null;
}

Uint8List writeMessage(Object? message) {
  final json = utf8.encode(jsonEncode(message));
  final length = ByteData(4)..setUint32(0, json.length, Endian.host);
  return (BytesBuilder()
        ..add(length.buffer.asUint8List())
        ..add(json))
      .toBytes();
}

/// Answers the button. `problem` is `address` for a page that cannot be saved,
/// `disk` when this computer cannot be written to, and `old` for a question from
/// a newer button.
Future<Map<String, Object?>> answerBrowser(
  Folder folder,
  Object? message,
) async {
  try {
    return switch (message) {
      {'ask': 'look', 'url': final String url} => await _look(
        folder,
        url,
        tidyPage(_text(message['title']), _text(message['description'])),
      ),
      {
        'ask': 'save',
        'url': final String url,
        'title': final String title,
        'description': final String description,
        'from': final String from,
        'tags': final List<Object?> tags,
      } =>
        await _save(
          folder,
          url: url,
          seen: switch (message['seen']) {
            final String line => Link.parse(line),
            _ => null,
          },
          title: title,
          description: description,
          from:
              DescriptionFrom.values.asNameMap()[from] ?? DescriptionFrom.user,
          tags: tags.whereType<String>(),
        ),
      _ => {'problem': 'old'},
    };
  } on FileSystemException {
    return {'problem': 'disk'};
  }
}

String? _text(Object? value) => value is String ? value : null;

Future<Map<String, Object?>> _look(
  Folder folder,
  String text,
  Page page,
) async {
  final url = cleanAddress(text);
  if (url == null) return {'problem': 'address'};
  final links = await folder.load();
  final saved = links.find(url);
  return {
    'url': saved?.url ?? url,
    'host': hostOf(saved?.url ?? url),
    'title': saved?.title ?? page.title ?? '',
    'description': saved?.description ?? page.description ?? '',
    'from': (saved?.descriptionFrom ?? DescriptionFrom.page).name,
    'tags': saved?.tags ?? const <String>[],
    // Comes back with the save, so that changes made elsewhere in the meantime stay.
    'seen': saved?.toLine(),
    'allTags': [
      for (final (:tag, count: _) in countTags(links.links.values))
        if (tag.length <= 100) tag,
    ].take(1000).toList(),
  };
}

Future<Map<String, Object?>> _save(
  Folder folder, {
  required String url,
  required Link? seen,
  required String title,
  required String description,
  required DescriptionFrom from,
  required Iterable<String> tags,
}) async {
  final address = cleanAddress(seen?.url ?? url);
  if (address == null) return {'problem': 'address'};
  await folder.save(
    seen: seen,
    url: seen?.url ?? address,
    title: title,
    description: description,
    from: from,
    tags: tags,
  );
  return {'saved': seen == null ? 'new' : 'changed'};
}

/// The file that tells a browser which program to start, and for which button.
String browserManifest(String command) =>
    '${const JsonEncoder.withIndent('  ').convert({
      'name': browserHost,
      'description': 'Saves links in NomNom Bookmarks',
      'path': command,
      'type': 'stdio',
      'allowed_origins': [extensionOrigin],
    })}\n';

/// Lets the browsers of this person start [command]. Done whenever the app starts,
/// because an update or a move changes where the command is. A browser that was
/// never used here has no folder, and gets none. On Windows `main.cpp` does this.
Future<void> connectBrowsers(
  String command, {
  Map<String, String>? environment,
}) async {
  final env = environment ?? Platform.environment;
  final text = browserManifest(command);
  for (final browser in _browserFolders(env)) {
    if (!Directory(browser).existsSync()) continue;
    final file = File(
      p.join(browser, 'NativeMessagingHosts', '$browserHost.json'),
    );
    try {
      if (file.existsSync() && file.readAsStringSync() == text) continue;
      file.parent.createSync();
      final part = File('${file.path}.$pid.part')..writeAsStringSync(text);
      part.renameSync(file.path);
    } on FileSystemException {
      // Someone else looks after this folder. The other browsers still work.
    }
  }
}

List<String> _browserFolders(Map<String, String> env) {
  final home = env['HOME'] ?? '';
  if (!p.isAbsolute(home)) return const [];
  if (Platform.isMacOS) {
    final support = p.join(home, 'Library', 'Application Support');
    return [
      for (final name in const [
        'Google/Chrome',
        'Google/Chrome Beta',
        'Google/ChromeForTesting',
        'Chromium',
        'BraveSoftware/Brave-Browser',
        'Microsoft Edge',
        'Vivaldi',
      ])
        p.join(support, name),
    ];
  }
  final config = env['XDG_CONFIG_HOME'] ?? '';
  return [
    for (final name in const [
      'google-chrome',
      'google-chrome-beta',
      'google-chrome-unstable',
      'google-chrome-for-testing',
      'chromium',
      'BraveSoftware/Brave-Browser',
      'microsoft-edge',
      'vivaldi',
    ])
      p.join(p.isAbsolute(config) ? config : p.join(home, '.config'), name),
  ];
}

/// Where the `nomnom` command is, seen from the [app] next to it. Null when this
/// copy of the app came without one, as in `flutter run`.
String? commandBeside(String app, {Map<String, String>? environment}) {
  final env = environment ?? Platform.environment;
  // Inside an AppImage the programs move at every start. The file itself does not.
  // Another AppImage may have started this app, so look at where it runs.
  final (image, mounted) = (env['APPIMAGE'], env['APPDIR']);
  if (image != null && mounted != null && p.isWithin(mounted, app)) {
    return image;
  }
  final here = p.dirname(app);
  return [
    if (Platform.isMacOS)
      // Not beside the app: "NomNom" and "nomnom" are one name on a Mac.
      p.join(p.dirname(here), 'Helpers', 'nomnom')
    else ...[
      p.join(here, 'nomnom'),
      p.join(p.dirname(p.dirname(here)), 'bin', 'nomnom'), // from Nix
    ],
  ].where((path) => File(path).existsSync()).firstOrNull;
}
