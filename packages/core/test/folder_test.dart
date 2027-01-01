import 'dart:async';
import 'dart:io';

import 'package:nomnom_core/core.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  late Directory temp;
  late Folder folder;
  setUp(() {
    temp = Directory.systemTemp.createTempSync('nomnom-test-');
    folder = Folder(temp);
  });
  tearDown(() => patiently(() => temp.deleteSync(recursive: true)));

  test('links are there after a restart', () async {
    await folder.edit((l) => l.put([link(1), link(2)]));
    expect(text(await Folder(temp).load()), text(library([link(1), link(2)])));
  });

  test('many saves at once inside one program all stay', () async {
    await Future.wait([
      for (var i = 0; i < 30; i++) folder.edit((l) => l.put([link(i)])),
    ]);
    expect((await folder.load()).links, hasLength(30));
  });

  test('two programs saving at the same moment keep every link', () async {
    final runs = await Future.wait([
      for (final name in ['app', 'command'])
        Process.run(Platform.resolvedExecutable, [
          'run',
          'test/programs/save_many.dart',
          temp.path,
          name,
        ]),
    ]);
    for (final run in runs) {
      expect(run.exitCode, 0, reason: '${run.stderr}');
    }
    final links = (await folder.load()).links.values;
    expect(links.map((l) => l.url).toSet(), hasLength(80));
  });

  test(
    'only one sync runs at a time, and saving does not wait for it',
    () async {
      final slow = Completer<void>();
      final first = folder.sync(() => slow.future.then((_) => 'first'));
      expect(await folder.sync(() async => 'second'), isNull);
      await folder.edit((l) => l.put([link(1)]));
      final third = folder.syncWhenFree(() async => 'third');
      slow.complete();
      expect(await first, 'first');
      expect(await third, 'third');
    },
  );

  test('inside of a sync it is its turn already', () async {
    final inner = await folder
        .sync(
          () => folder.syncWhenFree(
            () => folder.syncWhenFree(() async => 'inside'),
          ),
        )
        .timeout(const Duration(seconds: 5));
    expect(inner, 'inside');
  });

  test('what a sync leaves behind has to wait like everyone else', () async {
    final late = Completer<void>(), slow = Completer<void>();
    late final Future<String> left;
    await folder.sync(() async {
      left = late.future.then((_) => folder.syncWhenFree(() async => 'late'));
    });
    final order = <String>[];
    final other = folder.sync(() async {
      late.complete();
      await slow.future;
      order.add('other');
    });
    unawaited(left.then(order.add));
    await Future<void>.delayed(const Duration(milliseconds: 100));
    slow.complete();
    await other;
    await left;
    expect(order, ['other', 'late']);
  });

  test('a change that is on the disk does not say that it failed', () async {
    // Nothing can be written there now.
    Directory('${temp.path}/changed').createSync(recursive: true);
    await folder.edit((l) => l.put([link(1)]));
    await folder.replace((now, base) => (now.put([link(2)]), base));
    expect((await Folder(temp).load()).links, hasLength(2));
  });

  test('another program looks at a file for a moment', () async {
    await folder.edit((l) => l.put([link(1)]));
    final set = '${temp.path}/accounts/none';
    final file = File('$set/0/current/2026.jsonl');
    final scanner = file.openSync();
    Timer(const Duration(milliseconds: 150), scanner.closeSync);
    await folder.edit((l) => l.put([link(2)]));
    expect((await folder.load()).links, hasLength(2));

    // And for longer than a sync takes, in the folder that is no longer used.
    final slow = file.openSync();
    await folder.replace((now, base) => (now, base));
    expect((await folder.load()).links, hasLength(2));
    slow.closeSync();
    await folder.replace((now, base) => (now, base));
    expect(Directory('$set/0').existsSync(), isFalse);
  });

  test('nobody else on this computer can look inside', () async {
    final mine = Folder(Directory('${temp.path}/data'));
    await mine.load();
    expect(mine.dir.statSync().mode & 0x1ff, 0x1c0); // rwx------
    // One that an older version made.
    final old = Directory('${temp.path}/old')..createSync();
    Process.runSync('chmod', ['755', old.path]);
    await Folder(old).load();
    expect(old.statSync().mode & 0x3f, 0);
  }, testOn: 'linux');

  test('a failed change gives the lock back', () async {
    await expectLater(
      folder.edit((_) => throw StateError('oops')),
      throwsStateError,
    );
    await folder.edit((l) => l.put([link(1)]));
    expect((await folder.load()).links, hasLength(1));
  });

  test('settings survive, and a broken settings file is not the end', () async {
    await folder.changeSettings((s) => s['theme'] = 'dark');
    expect((await folder.settings())['theme'], 'dark');
    File('${temp.path}/settings.json').writeAsStringSync('{');
    expect(await folder.settings(), isEmpty);
  });

  test('hears about changes from another program', () async {
    final heard = folder.changes.first;
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await Folder(temp).edit((l) => l.put([link(1)]));
    await heard.timeout(const Duration(seconds: 5));
  });
}
