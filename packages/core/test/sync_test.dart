// Hundreds of syncs, and Windows is slow with files.
@Timeout(Duration(minutes: 3))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:nomnom_core/core.dart';
import 'package:nomnom_core/testing/fake_github.dart';
import 'package:test/test.dart';

import 'helpers.dart';

/// Stands in for the app being closed at a certain moment.
class Closed implements Exception {}

void main() {
  late FakeGitHub hub;
  late FakeRepo remote;
  late Directory temp;
  final open = <GitHub>[];

  setUp(() async {
    hub = await FakeGitHub.start();
    remote = hub.addBookmarksRepo();
    temp = Directory.systemTemp.createTempSync('nomnom-test-');
  });
  tearDown(() async {
    for (final github in open) {
      github.close();
    }
    open.clear();
    await hub.stop();
    await patiently(() => temp.deleteSync(recursive: true));
  });

  /// The same name gives the same folder, like opening the app again.
  Syncer device(String name, {void Function(String)? trace}) {
    final github = GitHub(token: () async => 'token', api: hub.url);
    open.add(github);
    return Syncer(
      Folder(Directory('${temp.path}/$name'), trace: trace),
      Repo(github, name: 'greg/bookmarks'),
      trace: trace,
      wait: Duration.zero,
    );
  }

  Future<String> onDisk(Syncer device) async =>
      text(await device.folder.load());
  String onGitHub() => text(Library.read(remote.files));

  test('a new link reaches the other device', () async {
    final phone = device('phone'), laptop = device('laptop');
    await phone.folder.edit((l) => l.put([link(1, title: 'JSON Lines')]));
    await phone.sync();
    await laptop.sync();
    expect(await onDisk(laptop), await onDisk(phone));
    expect(remote.log, ['Save JSON Lines', 'Initial commit']);
    expect(remote.files.keys, contains('README.md'));
  });

  test('one sync is one commit, even across years', () async {
    final phone = device('phone');
    await phone.folder.edit(
      (l) => l.put([
        link(1),
        link(2).copyWith(added: DateTime.utc(2009, 5)),
        link(3).copyWith(added: DateTime.utc(2015, 5)),
      ]),
    );
    await phone.sync();
    expect(remote.log.first, 'Update 3 links');
    expect(remote.log, hasLength(2));
    expect(remote.files.keys.where(Library.isYearFile), hasLength(3));
  });

  test('nothing to do costs one request and no commit', () async {
    final phone = device('phone');
    await phone.folder.edit((l) => l.put([link(1)]));
    await phone.sync();
    hub.requests.clear();
    await phone.sync();
    expect(hub.requests, hasLength(1));
    expect(remote.log, hasLength(2));
  });

  test('edits made by hand on GitHub arrive, and other files stay', () async {
    final phone = device('phone');
    remote.push({
      'bookmarks/2026.jsonl': utf8.encode(
        '{"id": "byhand", "url": "https://a.b/", "added": "2026-01-01T00:00:00Z"}\nnot json\n',
      ),
      'bookmarks/notes.txt': utf8.encode('mine'),
    });
    final library = (await phone.sync())!;
    expect(library.links['byhand']!.title, 'a.b');
    expect(library.damagedCount, 1);
    expect(
      utf8.decode(remote.files['bookmarks/2026.jsonl']!),
      contains('not json'),
    );
    expect(remote.files['bookmarks/notes.txt'], utf8.encode('mine'));
    expect(remote.log.first, 'Tidy up');
  });

  test('someone pushing at the same moment loses nothing', () async {
    final phone = device('phone'), laptop = device('laptop');
    await phone.folder.edit((l) => l.put([link(1)]));
    await laptop.folder.edit((l) => l.put([link(2)]));
    var pushes = 0;
    hub.beforeMove = () {
      if (pushes++ < 3) {
        remote.push({
          'bookmarks/2025.jsonl': utf8.encode(
            '${link(10 + pushes).copyWith(added: DateTime.utc(2025)).toLine()}\n',
          ),
        });
      }
    };
    await phone.sync();
    await laptop.sync();
    await phone.sync();
    expect((await phone.folder.load()).links, hasLength(3));
    expect(await onDisk(phone), await onDisk(laptop));
    expect(await onDisk(phone), onGitHub());
  });

  test('gives up politely when the branch never holds still', () async {
    final phone = device('phone');
    await phone.folder.edit((l) => l.put([link(1)]));
    var n = 0;
    hub.beforeMove = () => remote.push({'README.md': utf8.encode('${n++}')});
    await expectLater(phone.sync(), throwsA(isA<GitHubTrouble>()));
    expect(n, 5);
    expect((await phone.folder.load()).links, hasLength(1));
  });

  test('deleting the last link of a year removes its file', () async {
    final phone = device('phone');
    await phone.folder.edit((l) => l.put([link(1)]));
    await phone.sync();
    await phone.folder.edit((l) => l.remove(link(1).id));
    await phone.sync();
    expect(remote.files.keys.where(Library.isYearFile), isEmpty);
    expect(remote.log.first, 'Delete Link 1');
  });

  group('a history this device does not know', () {
    test('another repo: the links on this device join it', () async {
      final phone = device('phone');
      await phone.folder.edit((l) => l.put([link(1), link(2)]));
      await phone.sync();
      hub.addBookmarksRepo('second').push(library([link(3)]).files);

      final after = await Syncer(
        phone.folder,
        Repo(phone.repo.github, name: 'greg/second'),
        wait: Duration.zero,
      ).sync();
      final all = {
        for (final n in [1, 2, 3]) link(n).id,
      };
      expect(after!.links.keys.toSet(), all);
      expect(
        Library.read(hub.repos['greg/second']!.files).links.keys.toSet(),
        all,
      );
      expect(Library.read(remote.files).links, hasLength(2));
    });

    test('deleted and made again under the same name', () async {
      final phone = device('phone');
      await phone.folder.edit((l) => l.put([link(1), link(2)]));
      await phone.sync();
      hub.repos.clear();
      remote = hub.addBookmarksRepo();
      await phone.sync();
      expect((await phone.folder.load()).links, hasLength(2));
      expect(onGitHub(), await onDisk(phone));
    });

    test('and deletes still travel after that', () async {
      final phone = device('phone'), laptop = device('laptop');
      await phone.folder.edit((l) => l.put([link(1), link(2)]));
      await phone.sync();
      hub.repos.clear();
      remote = hub.addBookmarksRepo();
      await phone.sync();
      await laptop.sync();
      await laptop.folder.edit((l) => l.remove(link(1).id));
      await laptop.sync();
      await phone.sync();
      expect((await phone.folder.load()).links.keys, [link(2).id]);
    });
  });

  group('GitHub answers from a copy that is a moment behind', () {
    test('a deleted link does not come back', () async {
      final phone = device('phone');
      await phone.folder.edit((l) => l.put([link(1), link(2)]));
      await phone.sync();
      final before = remote.head;
      await phone.folder.edit((l) => l.remove(link(1).id));
      await phone.sync();

      hub.oldHead = before;
      await phone.sync();
      expect((await phone.folder.load()).links.keys, [link(2).id]);
      // Somebody edits before the next sync. What came back would stay for good.
      await phone.folder.edit(
        (l) => l.put([
          for (final one in l.links.values)
            one.copyWith(title: 'Edited', updated: at(90)),
        ]),
      );
      hub.oldHead = null;
      await phone.sync();
      expect((await phone.folder.load()).links.keys, [link(2).id]);
      expect(onGitHub(), await onDisk(phone));
    });

    test('a removed tag does not come back', () async {
      final phone = device('phone');
      await phone.folder.edit(
        (l) => l.put([
          link(1, tags: ['a', 'b']),
        ]),
      );
      await phone.sync();
      final before = remote.head;
      await phone.folder.edit(
        (l) => l.put([
          link(1, tags: ['b'], updated: 20),
        ]),
      );
      await phone.sync();
      hub.oldHead = before;
      await phone.sync();
      expect((await phone.folder.load()).links[link(1).id]!.tags, ['b']);
    });

    test('nor one that was deleted after the answer got lost', () async {
      final phone = device('phone');
      await phone.folder.edit((l) => l.put([link(1)]));
      await phone.sync();
      final before = remote.head;
      await phone.folder.edit((l) => l.put([link(2)]));
      hub.fault = (r) => r.startsWith('PATCH') ? Fault.lost : null;
      await expectLater(phone.sync(), throwsA(isA<Offline>()));
      hub.fault = null;
      expect(Library.read(remote.files).links, hasLength(2));
      await phone.folder.edit((l) => l.remove(link(2).id));

      hub.oldHead = before;
      await phone.sync();
      hub.oldHead = null;
      await phone.sync();
      expect((await phone.folder.load()).links.keys, [link(1).id]);
      expect(onGitHub(), await onDisk(phone));
    });

    test('random edits on three devices all end up the same', () async {
      var older = 0;
      for (var seed = 0; seed < 25; seed++) {
        final random = Random(seed);
        final devices = [
          for (final name in ['a', 'b', 'c']) device('behind-$name$seed'),
        ];
        final heads = [remote.head!];
        for (var round = 0; round < 12; round++) {
          await devices[random.nextInt(3)].folder.edit(
            (l) => shuffle(l, random, clock: round * 10),
          );
          final one = devices[random.nextInt(3)];
          final (before, base) = await one.folder.loadWithBase();
          final old = random.nextBool()
              ? heads[random.nextInt(heads.length)]
              : null;
          hub.oldHead = old;
          if (random.nextInt(4) == 0) {
            hub.fault = (r) => r.startsWith('PATCH') ? Fault.lost : null;
          }
          try {
            await one.sync();
          } on GitHubProblem {
            // The next one carries on.
          }
          hub
            ..oldHead = null
            ..fault = null;
          if (heads.last != remote.head) heads.add(remote.head!);

          // An answer that is older than what this device has seen is no news.
          if (old == null || base.commit == null) continue;
          if (!remote.isAncestor(old, base.commit)) continue;
          older++;
          final after = await one.folder.load();
          expect(
            after.links.keys.toSet().difference(before.links.keys.toSet()),
            isEmpty,
            reason: 'seed $seed, round $round: came back',
          );
        }
        for (final one in [...devices, ...devices]) {
          await one.sync();
        }
        final all = {for (final one in devices) await onDisk(one)};
        expect(all, {onGitHub()}, reason: 'seed $seed');
      }
      expect(older, greaterThan(20), reason: 'or this tests nothing');
    });
  });

  test('a repo of another NomNom app is never written to', () async {
    final phone = device('phone');
    await phone.folder.edit((l) => l.put([link(1)]));
    remote.push({'nomnom.json': utf8.encode('{"format":1,"app":"notes"}')});
    final before = remote.head;
    await expectLater(phone.sync(), throwsA(isA<NoAccess>()));
    expect(remote.head, before);
    expect((await phone.folder.load()).links, hasLength(1));
    // Its own name is fine, should it ever be written there.
    remote.push({'nomnom.json': utf8.encode('{"format":1,"app":"bookmarks"}')});
    await phone.sync();
    expect(Library.read(remote.files).links, hasLength(1));
  });

  group('something between here and GitHub answers instead', () {
    test('a file that is not the file deletes nothing', () async {
      final phone = device('phone'), laptop = device('laptop');
      await phone.folder.edit((l) => l.put([link(1), link(2)]));
      await phone.sync();
      await laptop.sync();
      await phone.folder.edit((l) => l.put([link(3)]));
      await phone.sync();
      hub.insteadOfFiles = utf8.encode('<html>Blocked by your company</html>');
      await expectLater(laptop.sync(), throwsA(isA<GitHubTrouble>()));
      expect((await laptop.folder.load()).links, hasLength(2));
      hub.insteadOfFiles = null;
      await laptop.sync();
      expect((await laptop.folder.load()).links, hasLength(3));
      expect(onGitHub(), await onDisk(phone));
    });

    test('an answer of another shape', () async {
      final phone = device('phone');
      await phone.folder.edit((l) => l.put([link(1)]));
      hub.alwaysAnswer = 200;
      await expectLater(phone.sync(), throwsA(isA<GitHubTrouble>()));
      hub.alwaysAnswer = null;
      await phone.sync();
      expect(Library.read(remote.files).links, hasLength(1));
    });
  });

  test('a newer format is left alone', () async {
    final phone = device('phone');
    await phone.folder.edit((l) => l.put([link(1)]));
    remote.push({'nomnom.json': utf8.encode('{"format":2}')});
    final before = remote.head;
    await expectLater(phone.sync(), throwsA(isA<NewerFormat>()));
    expect(remote.head, before);
    expect((await phone.folder.load()).links, hasLength(1));
  });

  test('problems get names, and links stay', () async {
    final phone = device('phone');
    await phone.folder.edit((l) => l.put([link(1)]));
    hub.fault = (_) => Fault.offline;
    await expectLater(phone.sync(), throwsA(isA<Offline>()));
    hub.fault = null;
    hub.alwaysAnswer = 429;
    await expectLater(phone.sync(), throwsA(isA<TooManyRequests>()));
    hub.alwaysAnswer = 500;
    await expectLater(phone.sync(), throwsA(isA<GitHubTrouble>()));
    hub.alwaysAnswer = null;
    hub.live.clear();
    await expectLater(phone.sync(), throwsA(isA<SignedOut>()));
    hub.live.add('token');
    hub.granted.clear();
    await expectLater(phone.sync(), throwsA(isA<NoAccess>()));
    hub.granted.add('greg/bookmarks');
    await phone.sync();
    expect((await phone.folder.load()).links, hasLength(1));
  });

  /// The story behind each cut-off test. The phone has saved, edited and deleted
  /// links. The laptop syncs, is cut off, the phone deletes one more link, and
  /// then the laptop tries again.
  Future<void> cutOff({
    void Function(String)? trace,
    Fault? Function(String)? fault,
  }) async {
    final phone = device('phone'), laptop = device('laptop');
    await phone.folder.edit((l) => l.put([link(1), link(2)]));
    await phone.sync();
    await laptop.sync();
    await phone.folder.edit(
      (l) => l.remove(link(1).id).put([
        link(3),
        link(2).copyWith(title: 'Edited', updated: at(50)),
      ]),
    );
    await phone.sync();
    await laptop.folder.edit((l) => l.put([link(4)]));

    hub.fault = fault;
    try {
      await device('laptop', trace: trace).sync();
    } on Closed {
      // Expected.
    } on Offline {
      // Expected.
    }
    hub.fault = null;

    await phone.sync();
    await phone.folder.edit((l) => l.remove(link(3).id).remove(link(4).id));
    final phoneHadFour = remote.files.values.any(
      (bytes) => utf8.decode(bytes).contains(link(4).id),
    );
    await phone.sync();

    await device('laptop').sync();
    await phone.sync();
    final after = await device('laptop').folder.load();
    final titles = {for (final l in after.links.values) l.title};
    expect(titles, isNot(contains('Link 1')), reason: 'deleted before');
    expect(titles, isNot(contains('Link 3')), reason: 'came back');
    expect(titles, contains('Edited'));
    // The laptop's own link stays, unless it had already arrived and the phone
    // deleted it.
    expect(titles.contains('Link 4'), !phoneHadFour);
    expect(await onDisk(phone), text(after));
    expect(onGitHub(), text(after));
  }

  test('closed at any step: nothing is lost and nothing comes back', () async {
    final steps = <String>[];
    await cutOff(trace: steps.add);
    expect(steps.length, greaterThan(12));
    for (var stop = 0; stop < steps.length; stop++) {
      await startOver(() async {
        await hub.stop();
        hub = await FakeGitHub.start();
        remote = hub.addBookmarksRepo();
        await patiently(() => temp.deleteSync(recursive: true));
      });
      var n = 0;
      printOnFailure('closed at step $stop: ${steps[stop]}');
      await cutOff(
        trace: (_) {
          if (n++ == stop) throw Closed();
        },
      );
    }
  });

  test('cut off at any request, before or after GitHub hears it', () async {
    var total = 0;
    await cutOff(
      fault: (_) {
        total++;
        return null;
      },
    );
    expect(total, greaterThan(8));
    for (final kind in Fault.values) {
      for (var stop = 0; stop < total; stop++) {
        await startOver(() async {
          await hub.stop();
          hub = await FakeGitHub.start();
          remote = hub.addBookmarksRepo();
          await patiently(() => temp.deleteSync(recursive: true));
        });
        var n = 0;
        await cutOff(
          fault: (request) {
            if (n++ != stop) return null;
            printOnFailure('$kind at request $stop: $request');
            return kind;
          },
        );
      }
    }
  });

  test(
    'a link saved while GitHub is slow goes out with the next sync',
    () async {
      final phone = device('phone');
      await phone.folder.edit((l) => l.put([link(1)]));
      final saves = <Future<void>>[];
      hub.beforeMove = () {
        hub.beforeMove = null;
        saves.add(phone.folder.edit((l) => l.put([link(2)])));
      };
      await phone.sync();
      await Future.wait(saves);
      expect((await phone.folder.load()).links, hasLength(2));
      expect(Library.read(remote.files).links, hasLength(1));
      await phone.sync();
      expect(Library.read(remote.files).links, hasLength(2));
    },
  );

  test('random edits on three devices all end up the same', () async {
    for (var seed = 0; seed < 25; seed++) {
      final random = Random(seed);
      final devices = [
        for (final name in ['a', 'b', 'c']) device('$name$seed'),
      ];
      for (var round = 0; round < 8; round++) {
        final one = devices[random.nextInt(3)];
        await one.folder.edit((l) => shuffle(l, random, clock: round * 10));
        if (random.nextInt(3) > 0) await devices[random.nextInt(3)].sync();
      }
      for (final one in [...devices, ...devices]) {
        await one.sync();
      }
      final all = {for (final one in devices) await onDisk(one)};
      expect(all, {onGitHub()}, reason: 'seed $seed');
    }
  });

  test('commit messages cannot mention or close anything', () {
    String save(String title) =>
        describe(Library(), library([link(1, title: title)]));
    expect(save('JSON Lines'), 'Save JSON Lines');
    expect(
      save('Hi @greg, fixes #12\n\nCo-authored-by: x [skip ci]'),
      'Save Hi @\u200bgreg, fixes #\u200b12 Co-authored-by: x skip ci',
    );
    expect(save('x' * 200).length, lessThan(70));
  });
}

Future<void> startOver(Future<void> Function() body) => body();
