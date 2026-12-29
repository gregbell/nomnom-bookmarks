import 'dart:io';

import 'package:args/args.dart';
import 'package:nomnom_core/core.dart';
import 'package:path/path.dart' as p;

const _help = '''
NomNom Bookmarks

  nomnom save <address> [--title …] [--tags a,b] [--description …]
  nomnom list [words…] [--tag a] [--tag b]
  nomnom sync
  nomnom                       opens the app

Links are saved on this computer first, then synced with your GitHub repo.
''';

Future<void> main(List<String> args) async {
  if (args.isNotEmpty && args.first.startsWith('chrome-extension:')) {
    exit(await _answerBrowser(args.first));
  }
  // The desktop starts this same command, with or without a nomnom:// link.
  if (args.isEmpty || args.first.startsWith('nomnom:')) {
    exit(await _openApp(args));
  }
  final parser = ArgParser()
    ..addFlag('help', abbr: 'h', negatable: false)
    ..addCommand(
      'save',
      ArgParser()
        ..addOption('title')
        ..addOption('description')
        ..addMultiOption('tags', abbr: 't', aliases: ['tag']),
    )
    ..addCommand(
      'list',
      ArgParser()..addMultiOption('tag', abbr: 't', aliases: ['tags']),
    )
    ..addCommand('sync');
  final ArgResults options;
  try {
    options = parser.parse(args);
  } on FormatException catch (error) {
    stderr.writeln('${error.message}\n\n$_help');
    exit(64);
  }
  final command = options.command;
  final folder = Folder(dataFolder());
  exitCode = switch (command?.name) {
    'save' when command!.rest.length == 1 => await _save(folder, command),
    'list' => await _list(folder, command!),
    'sync' => await _sync(folder, asked: true),
    _ => _usage(options.flag('help')),
  };
  // Open connections would keep the program waiting.
  await stdout.flush();
  exit(exitCode);
}

/// Starts the app, which is installed next to this command. A second start goes
/// to the window that is already open.
Future<int> _openApp(List<String> args) async {
  if (Platform.isMacOS) {
    // This command is in NomNom.app/Contents/Helpers.
    final bundle = p.dirname(
      p.dirname(
        p.dirname(File(Platform.resolvedExecutable).resolveSymbolicLinksSync()),
      ),
    );
    if (p.extension(bundle) != '.app') return _usage(args.isEmpty);
    return (await Process.run('open', ['-a', bundle, ...args])).exitCode;
  }
  final app = p.join(
    p.dirname(Platform.resolvedExecutable),
    Platform.isWindows ? 'nomnom-app.exe' : 'nomnom-app',
  );
  if (!File(app).existsSync()) return _usage(args.isEmpty);
  await Process.start(app, args, mode: ProcessStartMode.detached);
  return 0;
}

/// The NomNom button in a browser asks something. The browser may end this program
/// as soon as it has the answer, so another one does the syncing.
Future<int> _answerBrowser(String caller) async {
  if (caller != extensionOrigin) return 1;
  final message = await readMessage(stdin);
  final answer = await answerBrowser(Folder(dataFolder()), message);
  stdout.add(writeMessage(answer));
  await stdout.flush();
  // On Mac and Windows only the app can sign in, so there it does the syncing.
  if (Platform.isLinux && answer.containsKey('saved')) {
    final script = Platform.script.toFilePath();
    final fromSource = script.endsWith('.dart');
    await Process.start(
      commandBeside(Platform.resolvedExecutable) ?? Platform.resolvedExecutable,
      [
        if (fromSource) ...[...Platform.executableArguments, script],
        'sync',
      ],
      mode: ProcessStartMode.detached,
    );
  }
  return 0;
}

int _usage(bool asked) {
  (asked ? stdout : stderr).write(_help);
  return asked ? 0 : 64;
}

Future<int> _save(Folder folder, ArgResults options) async {
  final url = cleanAddress(options.rest.single);
  if (url == null) {
    stderr.writeln('That is not a web address: ${options.rest.single}');
    return 64;
  }
  final title = options.option('title');
  final description = options.option('description');
  final tags = options.multiOption('tags');
  final was = (await folder.load()).find(url);
  if (was != null && title == null && description == null && tags.isEmpty) {
    stdout.writeln('Already saved: ${_plain(was.title)}');
    return 0;
  }
  var link = await folder.save(
    seen: was,
    url: was?.url ?? url,
    title: title ?? was?.title ?? '',
    description: description ?? was?.description ?? '',
    from: description == null
        ? was?.descriptionFrom ?? DescriptionFrom.user
        : DescriptionFrom.user,
    tags: [...?was?.tags, ...tags],
  );
  // It is safe on disk now. Only then look at the page.
  if (was == null && title == null) {
    try {
      final after = await folder.fillIn(
        link.id,
        await PageFetcher().fetch(url),
      );
      link = after.links[link.id] ?? link;
    } on PageProblem {
      // Keep the host as the title.
    }
  }
  stdout.writeln('${was == null ? 'Saved' : 'Changed'}: ${_plain(link.title)}');
  await _sync(folder);
  return 0;
}

Future<int> _list(Folder folder, ArgResults options) async {
  final links = findLinks(
    (await folder.load()).newestFirst,
    tags: cleanTags(options.multiOption('tag')).toSet(),
    query: options.rest.join(' '),
  );
  for (final link in links) {
    stdout.writeln(_plain(link.title));
    final tags = link.tags.map((tag) => '  #$tag').join();
    stdout.writeln('  ${_plain(link.url)}${_plain(tags)}');
  }
  return 0;
}

Future<int> _sync(Folder folder, {bool asked = false}) async {
  final account = Account(
    folder: folder,
    store: Platform.isLinux ? await linuxStore() : devStore() ?? MemoryStore(),
    signIn: signInForThisBuild(),
  );
  try {
    if (await syncOnce(account)) {
      if (asked) {
        final count = (await folder.load()).links.length;
        stdout.writeln('Synced. $count ${count == 1 ? 'link' : 'links'}.');
      }
      return 0;
    }
    if (asked) stdout.writeln('Not synced. Open NomNom to set up sync.');
    return asked ? 1 : 0;
  } on Exception catch (error) {
    stderr.writeln('Not synced yet: $error. Your links are safe here.');
    return asked ? 1 : 0;
  }
}

/// Titles come from the web, and a terminal obeys control characters.
String _plain(String text) => text.replaceAll(
  RegExp(r'[\x00-\x1f\x7f-\x9f\u202a-\u202e\u2066-\u2069]'),
  ' ',
);
