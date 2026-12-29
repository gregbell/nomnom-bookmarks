import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:nomnom_core/core.dart';
import 'package:nomnom_core/testing/fake_github.dart';
import 'package:test/test.dart';

import 'helpers.dart';

const greg = (login: 'greg', id: 719), ada = (login: 'ada', id: 720);

void main() {
  late Directory temp;
  late Folder folder;
  setUp(() {
    temp = Directory.systemTemp.createTempSync('nomnom-test-');
    folder = Folder(temp);
  });
  tearDown(() => patiently(() => temp.deleteSync(recursive: true)));

  Future<void> signIn(Person who, [Folder? as]) =>
      (as ?? folder).use(who, repo: '${who.login}/bookmarks', branch: 'main');
  Future<void> save(int n, [Folder? to]) =>
      (to ?? folder).edit((l) => l.put([link(n)]));
  Future<Set<String>> titles([Folder? of]) async => {
    for (final l in (await (of ?? folder).load()).links.values) l.title,
  };

  test('every account has its own links, and finds them back', () async {
    await signIn(greg);
    await save(1);
    final commit = Base(files: library([link(1)]).files, commit: 'abc');
    await folder.replace((now, _) => (now, commit));
    await save(2); // not synced yet

    await signIn(ada);
    expect(await titles(), isEmpty);
    expect((await folder.loadWithBase()).$2.commit, isNull);
    await save(3);
    expect(await titles(), {'Link 3'});

    await signIn(greg);
    expect(await titles(), {'Link 1', 'Link 2'});
    final (_, base) = await folder.loadWithBase();
    expect(base.commit, 'abc');
    expect(base.library.links, hasLength(1));
    await signIn(ada);
    expect(await titles(), {'Link 3'});
  });

  test('signing out puts the links away', () async {
    await signIn(greg);
    await save(1);
    await folder.leave();
    expect(await titles(), isEmpty);
    expect(await folder.settings(), isEmpty);
    await signIn(greg);
    expect(await titles(), {'Link 1'});
  });

  test('links without an account go to the first one, once', () async {
    await save(1);
    await folder.changeSettings((s) => s['untitled'] = {'x': 0});
    expect((await folder.known(ada)).adds, isTrue);
    await signIn(ada);
    expect(await titles(), {'Link 1'});
    expect((await folder.settings())['untitled'], {'x': 0});
    expect((await folder.known(greg)).adds, isFalse);
    await signIn(greg);
    expect(await titles(), isEmpty);
  });

  test('links saved while signed out join the ones that are there', () async {
    await signIn(greg);
    await folder.edit(
      (l) => l.put([
        link(1, tags: ['book']),
        link(2),
      ]),
    );
    await folder.changeSettings((s) => s['untitled'] = {'a': 1});
    await folder.leave();
    await folder.edit(
      (l) => l.put([
        link(7, url: 'https://example.com/1', title: 'Again', tags: ['zig']),
        link(8),
      ]),
    );
    await folder.changeSettings((s) => s['untitled'] = {'b': 0});
    expect((await folder.known(greg)).loose, isTrue);
    await signIn(greg);
    final links = (await folder.load()).links;
    expect(links, hasLength(3));
    expect(links[link(1).id]!.title, 'Again');
    expect(links[link(1).id]!.tags, ['book', 'zig']);
    expect((await folder.settings())['untitled'], {'a': 1, 'b': 0});
    expect((await folder.known(greg)).loose, isFalse);
  });

  test(
    'the repo belongs to the account, and the looks to the device',
    () async {
      await signIn(greg);
      await folder.changeSettings((s) => s['look'] = 'dark');
      await signIn(ada);
      expect(await folder.settings(), {
        'look': 'dark',
        'account': '720',
        'login': 'ada',
        'repo': 'ada/bookmarks',
        'branch': 'main',
      });
      expect((await folder.known(greg)).repo, 'greg/bookmarks');
      expect((await folder.known((login: 'new', id: 9))).repo, isNull);
      // GitHub lets people change their name.
      await signIn((login: 'gregory', id: 719));
      expect((await folder.settings())['login'], 'gregory');
    },
  );

  test('a switch waits for the sync that is under way', () async {
    await signIn(greg);
    await save(1);
    final slow = Completer<void>();
    final syncing = folder.sync(() async {
      await slow.future;
      return folder.replace((now, _) => (now.put([link(2)]), Base()));
    });
    final switching = signIn(ada);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    slow.complete();
    await syncing;
    await switching;
    expect(await titles(), isEmpty);
    await signIn(greg);
    expect(await titles(), {'Link 1', 'Link 2'});
  });

  test(
    'a switch just before a sync starts does not mix two accounts',
    () async {
      final hub = await FakeGitHub.start();
      addTearDown(hub.stop);
      final heads = <String?>[];
      for (final who in [greg, ada]) {
        hub.login = who.login;
        heads.add(hub.addBookmarksRepo().head);
        await signIn(who);
        await save(who.id);
      }
      final [gregs, adas] = hub.repos.values.toList();
      // Ada's links are in use. The sync has read the repo and asks for the
      // sign-in, and at that moment the app switches to greg.
      final account = Account(
        folder: folder,
        store: _Meanwhile(() => signIn(greg)),
        signIn: SignIn(
          clientId: '',
          clientSecret: '',
          web: hub.url,
          api: hub.url,
        ),
      );
      addTearDown(account.close);
      expect(await syncOnce(account), isTrue);
      expect(adas.head, heads.last);
      expect(Library.read(gregs.files).links.values.single.title, 'Link 719');
      expect(await titles(), {'Link 719'});
    },
  );

  /// Runs [change], and stops it at the first step, then the second, and so on,
  /// each time in a new folder that [before] has filled.
  Future<void> stopEverywhere({
    required Future<void> Function(Folder) before,
    required Future<void> Function(Folder) change,
    required Future<void> Function(Folder now, String step) after,
    required Set<String> steps,
  }) async {
    final seen = <String>{};
    for (var stop = 1; ; stop++) {
      final dir = Directory('${temp.path}/$stop')..createSync();
      await before(Folder(dir));
      var step = 0;
      String? stopped;
      try {
        await change(
          Folder(
            dir,
            trace: (name) {
              if (++step == stop) throw _Closed(stopped = name);
            },
          ),
        );
      } on _Closed {
        seen.add(stopped!);
      }
      if (stopped == null) break;
      await after(Folder(dir), '$stop: $stopped');
    }
    expect(seen, steps);
  }

  for (final known in [false, true]) {
    test('cut off while links join ${known ? 'others' : 'an account'}: '
        'nothing is lost, and nobody else gets them', () async {
      await stopEverywhere(
        steps: {
          'join: move',
          'use: switch',
          if (known) ...{'join: add', 'join: tidy'},
        },
        before: (folder) async {
          if (known) {
            await signIn(greg, folder);
            await save(1, folder);
            await folder.leave();
          }
          await save(2, folder);
        },
        change: (folder) => signIn(greg, folder),
        after: (folder, step) async {
          final all = {if (known) 'Link 1', 'Link 2'};
          // Either nothing has moved, or greg has them. Then ada gets none.
          final loose = await titles(folder);
          if (step != '1: join: move') {
            await signIn(ada, folder);
            expect(await titles(folder), isEmpty, reason: step);
          } else {
            expect(loose, {'Link 2'}, reason: step);
          }
          await signIn(greg, folder);
          expect(await titles(folder), all, reason: step);
          await folder.leave();
          expect(await titles(folder), isEmpty, reason: step);
        },
      );
    });
  }

  group('links from before accounts had their own', () {
    /// The data folder as the first versions made it.
    Future<void> old(Directory dir, {String? repo}) async {
      void write(String name, String text) => File('${dir.path}/$name')
        ..createSync(recursive: true)
        ..writeAsStringSync(text);
      final base = library([link(1), link(3)]);
      final now = library([link(1), link(2)]);
      write('settings.json', jsonEncode({'look': 'dark', 'repo': ?repo}));
      write('state', '4');
      write('4/current/2026.jsonl', utf8.decode(now.files.values.single));
      if (repo == null) return;
      write('4/base/2026.jsonl', utf8.decode(base.files.values.single));
      write('4/base.json', '{"commit":"abc","pushing":null}');
    }

    test('stay with the owner of the repo', () async {
      await old(temp, repo: 'Greg/bookmarks');
      expect(await titles(), {'Link 1', 'Link 2'});
      final (_, base) = await folder.loadWithBase();
      expect((base.commit, base.library.links.length), ('abc', 2));
      expect(await folder.settings(), {
        'look': 'dark',
        'account': '@greg',
        'login': 'Greg',
        'repo': 'Greg/bookmarks',
      });
      expect(
        temp.listSync().map(
          (f) => f.uri.pathSegments.lastWhere((s) => s != ''),
        ),
        unorderedEquals(['accounts', 'settings.json', 'files.lock']),
      );

      await signIn(ada);
      expect(await titles(), isEmpty);
      expect((await folder.known(greg)).repo, 'Greg/bookmarks');
      await signIn(greg);
      expect(await titles(), {'Link 1', 'Link 2'});
      expect((await folder.loadWithBase()).$2.commit, 'abc');
      expect((await folder.settings())['account'], '719');
    });

    test('go to the first account when there was no repo', () async {
      await old(temp);
      expect(await titles(), {'Link 1', 'Link 2'});
      await signIn(ada);
      expect(await titles(), {'Link 1', 'Link 2'});
      await signIn(greg);
      expect(await titles(), isEmpty);
    });

    for (final repo in ['greg/bookmarks', null]) {
      test('cut off at any step, with the repo $repo', () async {
        await stopEverywhere(
          steps: {'upgrade: move', 'join: move', 'upgrade: switch'},
          before: (folder) => old(folder.dir, repo: repo),
          change: titles,
          after: (folder, step) async {
            expect(await titles(folder), {'Link 1', 'Link 2'}, reason: step);
            expect((await folder.settings())['repo'], repo, reason: step);
          },
        );
      });
    }

    test('an old window that is still open writes some more', () async {
      await old(temp, repo: 'greg/bookmarks');
      expect(await titles(), hasLength(2));
      // It does not know about accounts, and starts a new set.
      final more = library([link(1), link(9)]).files.values.single;
      File('${temp.path}/0/current/2026.jsonl')
        ..createSync(recursive: true)
        ..writeAsBytesSync(more);
      // The next start is another program.
      final run = await Process.run(Platform.resolvedExecutable, [
        'run',
        'test/programs/titles.dart',
        temp.path,
      ]);
      expect(run.stderr, isEmpty);
      expect('${run.stdout}'.trim(), 'Link 1, Link 2, Link 9');
    });
  });
}

/// Lets something happen when the sign-in is read for the first time.
class _Meanwhile extends MemoryStore {
  _Meanwhile(this.happens);
  final Future<void> Function() happens;
  bool _done = false;
  @override
  Future<String?> read() async {
    if (!_done) {
      _done = true;
      await happens();
    }
    return const Tokens(access: 'token', refresh: null, until: null).encode();
  }
}

class _Closed implements Exception {
  _Closed(this.step);
  final String step;
}
