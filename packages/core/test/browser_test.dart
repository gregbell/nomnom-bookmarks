import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:nomnom_core/core.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  late Directory temp;
  late Folder folder;
  setUp(() {
    temp = Directory.systemTemp.createTempSync('nomnom-test-');
    folder = Folder(Directory(p.join(temp.path, 'data')));
  });
  tearDown(() => patiently(() => temp.deleteSync(recursive: true)));

  Future<Map<String, Object?>> ask(Map<String, Object?> message) async {
    // The way it travels, there and back.
    final heard = await readMessage(Stream.value(writeMessage(message)));
    final answer = await answerBrowser(folder, heard);
    return (await readMessage(Stream.value(writeMessage(answer))))!
        as Map<String, Object?>;
  }

  Map<String, Object?> save(Map<String, Object?> look, {String? title}) => {
    'ask': 'save',
    for (final key in ['url', 'title', 'description', 'from', 'tags', 'seen'])
      key: look[key],
    'title': ?title,
  };

  group('looking', () {
    test('a new page gets its own words, tidied', () async {
      await folder.save(url: 'https://a.b/', tags: ['x', 'y']);
      await folder.save(url: 'https://a.c/', tags: ['y']);
      final look = await ask({
        'ask': 'look',
        'url': 'https://www.example.com/a?utm_source=x',
        'title': ' One\n two ',
        'description': 'w ' * 3000,
      });
      expect(look['url'], 'https://www.example.com/a');
      expect(look['host'], 'example.com');
      expect(look['title'], 'One two');
      expect((look['description']! as String).length, lessThanOrEqualTo(1000));
      expect(look['from'], 'page');
      expect(look['tags'], isEmpty);
      expect(look['seen'], isNull);
      expect(look['allTags'], ['y', 'x']);
    });

    test('a saved page shows what was saved', () async {
      final link = await folder.save(
        url: 'https://a.b/',
        title: 'Mine',
        description: 'My words',
        tags: ['x'],
      );
      final look = await ask({
        'ask': 'look',
        'url': 'http://a.b',
        'title': 'Theirs',
        'description': 'Their words',
      });
      expect(
        (look['title'], look['description'], look['from']),
        ('Mine', 'My words', 'user'),
      );
      expect(look['tags'], ['x']);
      expect(look['seen'], link.toLine());
    });

    test('saves nothing', () async {
      await ask({'ask': 'look', 'url': 'https://a.b/', 'title': 'A'});
      expect((await folder.load()).links, isEmpty);
    });

    test('only web pages', () async {
      for (final url in ['chrome://settings', 'file:///etc/passwd', '', 'x']) {
        expect(await ask({'ask': 'look', 'url': url}), {'problem': 'address'});
      }
    });
  });

  group('saving', () {
    test('a new link', () async {
      final look = await ask({
        'ask': 'look',
        'url': 'https://a.b/',
        'title': 'A',
        'description': 'Words',
      });
      look['tags'] = ['Z', 'a', 7];
      expect(await ask(save(look)), {'saved': 'new'});
      final link = (await folder.load()).links.values.single;
      expect((link.url, link.title), ('https://a.b/', 'A'));
      expect(link.descriptionFrom, DescriptionFrom.page);
      expect(link.tags, ['a', 'z']);
    });

    test('keeps what another device changed while it was open', () async {
      await folder.save(url: 'https://a.b/', title: 'A', tags: ['x']);
      final look = await ask({'ask': 'look', 'url': 'https://a.b/'});
      final seen = (await folder.load()).links.values.single;
      await folder.save(
        seen: seen,
        url: seen.url,
        title: 'A',
        description: 'Added on the phone',
        tags: ['x', 'phone'],
      );
      expect(await ask(save(look, title: 'B')), {'saved': 'changed'});
      final link = (await folder.load()).links.values.single;
      expect(link.title, 'B');
      expect(link.description, 'Added on the phone');
      expect(link.tags, ['phone', 'x']);
    });

    test('only web pages', () async {
      final look = await ask({'ask': 'look', 'url': 'https://a.b/'});
      look['url'] = 'javascript:alert(1)';
      expect(await ask(save(look)), {'problem': 'address'});
      look['seen'] = Link(
        id: newId(DateTime.now()),
        url: 'javascript:alert(1)',
        title: 'A',
        added: DateTime.now(),
      ).toLine();
      expect(await ask(save(look)), {'problem': 'address'});
      expect((await folder.load()).links, isEmpty);
    });

    test('says so when the disk cannot be written to', () async {
      File(p.join(temp.path, 'data')).writeAsStringSync('in the way');
      final look = {
        'url': 'https://a.b/', 'title': 'A', 'description': '', //
        'from': 'page', 'tags': <String>[],
      };
      expect(await ask(save(look)), {'problem': 'disk'});
    });
  });

  test('anything else is a question from a newer button', () async {
    for (final message in <Map<String, Object?>>[
      {'ask': 'delete', 'url': 'https://a.b/'},
      {'ask': 'save', 'url': 'https://a.b/'},
      {'ask': 'look'},
      {},
    ]) {
      expect(await ask(message), {'problem': 'old'});
    }
  });

  group('messages', () {
    test('arrive in pieces', () async {
      final bytes = writeMessage({'a': 'é'});
      final pieces = Stream.fromIterable([
        for (final byte in bytes) [byte],
      ]);
      expect(await readMessage(pieces), {'a': 'é'});
    });

    test('that are damaged, too long or cut off are nothing', () async {
      for (final bytes in [
        <int>[],
        [1, 0],
        [9, 0, 0, 0, 123],
        [255, 255, 255, 255, 1],
        [2, 0, 0, 0, 255, 255],
        [1, 0, 0, 0, 123],
      ]) {
        expect(await readMessage(Stream.value(bytes)), isNull);
      }
    });
  });

  group('connecting', () {
    test('only browsers that are used here', () async {
      final env = {'HOME': temp.path};
      final config = Platform.isMacOS
          ? p.join(temp.path, 'Library', 'Application Support')
          : p.join(temp.path, '.config');
      Directory(p.join(config, 'chromium')).createSync(recursive: true);
      await connectBrowsers('/old/nomnom', environment: env);
      await connectBrowsers('/new/nomnom', environment: env);
      final files = [
        for (final file in Directory(config).listSync(recursive: true))
          if (file is File) p.relative(file.path, from: config),
      ];
      expect(files.map((f) => f.toLowerCase()), [
        'chromium/nativemessaginghosts/$browserHost.json',
      ]);
      final text = File(p.join(config, files.single)).readAsStringSync();
      expect(jsonDecode(text), {
        'name': browserHost,
        'description': 'Saves links in NomNom Bookmarks',
        'path': '/new/nomnom',
        'type': 'stdio',
        'allowed_origins': [extensionOrigin],
      });
    }, testOn: '!windows');

    test('a folder that cannot be written to is left alone', () async {
      final folder = Directory(p.join(temp.path, '.config', 'chromium'));
      folder.createSync(recursive: true);
      File(p.join(folder.path, 'NativeMessagingHosts')).createSync();
      await connectBrowsers('/nomnom', environment: {'HOME': temp.path});
    }, testOn: '!windows');

    test('finds the command next to the app', () {
      String touch(String path) {
        final file = File(p.join(temp.path, path))..createSync(recursive: true);
        return file.path;
      }

      final env = <String, String>{};
      final nix = touch('store/app/nomnom/nomnom-app');
      expect(commandBeside(nix, environment: env), isNull);
      final command = touch('store/bin/nomnom');
      expect(commandBeside(nix, environment: env), command);

      final image = {
        'APPIMAGE': '/home/me/NomNom.AppImage',
        'APPDIR': p.join(temp.path, 'mount'),
      };
      final inside = touch('mount/nomnom/nomnom-app');
      expect(commandBeside(inside, environment: image), image['APPIMAGE']);
      // Started from another AppImage, a terminal for example.
      expect(commandBeside(nix, environment: image), command);
    }, testOn: 'linux');
  });

  test('the ID in every file is the one that Chrome works out', () {
    final manifest = jsonDecode(
      File('../../extension/manifest.json').readAsStringSync(),
    ) as Map<String, Object?>;
    final hash = sha256.convert(base64Decode(manifest['key']! as String));
    final id = [
      for (final digit in hash.toString().substring(0, 32).split(''))
        String.fromCharCode(97 + int.parse(digit, radix: 16)),
    ].join();
    expect(id, extensionId);
    expect(
      File('../../extension/popup.js').readAsStringSync(),
      contains("'$browserHost'"),
    );
    // Windows finds this one through the registry. It lies next to the command.
    expect(
      File('../../windows/runner/nomnom-browser.json')
          .readAsStringSync()
          .replaceAll('\r\n', '\n'),
      browserManifest('nomnom.exe'),
    );
  });
}
