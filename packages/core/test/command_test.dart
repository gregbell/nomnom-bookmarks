// Starts the real command many times, which is slow on a busy computer.
@Timeout(Duration(minutes: 3))
library;

import 'dart:convert';
import 'dart:io';

import 'package:nomnom_core/core.dart';
import 'package:nomnom_core/testing/fake_github.dart';
import 'package:test/test.dart';

void main() {
  late FakeGitHub hub;
  late FakeRepo remote;
  late Directory temp;
  setUp(() async {
    hub = await FakeGitHub.start();
    remote = hub.addBookmarksRepo();
    temp = Directory.systemTemp.createTempSync('nomnom-test-');
  });
  tearDown(() async {
    await hub.stop();
    await patiently(() => temp.deleteSync(recursive: true));
  });

  Future<ProcessResult> nomnom(List<String> args, {String data = 'a'}) =>
      Process.run(
        Platform.resolvedExecutable,
        [
          // Quicker than "dart run", which checks the packages every time.
          '--packages=.dart_tool/package_config.json',
          'bin/nomnom.dart',
          ...args,
        ],
        environment: {
          'NOMNOM_DEV_DATA': '${temp.path}/$data',
          'NOMNOM_DEV_GITHUB': hub.url,
          'NOMNOM_DEV_TOKEN': 'token',
          'NOMNOM_DEV_REPO': 'greg/bookmarks',
        },
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );

  test('save, list and sync', () async {
    var run = await nomnom([
      'save',
      'example.com/a?utm_source=x',
      '--title',
      'One\x1b[31m',
      '-t',
      'B,a', //
    ]);
    expect((run.exitCode, run.stderr), (0, ''));
    expect(remote.log.first, startsWith('Save One'));

    run = await nomnom(['sync'], data: 'b');
    expect(run.stdout, 'Synced. 1 link.\n');
    run = await nomnom(['list', 'one', '--tag', 'a'], data: 'b');
    expect(run.stdout, 'One [31m\n  https://example.com/a  #a  #b\n');

    // Saving it again changes nothing, and new tags join the old ones.
    expect(
      (await nomnom(['save', 'http://example.com/a'])).stdout,
      startsWith('Already saved'),
    );
    await nomnom(['save', 'http://example.com/a', '--tags', 'c']);
    final link = Library.read(remote.files).links.values.single;
    expect(link.url, 'https://example.com/a');
    expect(link.tags, ['a', 'b', 'c']);
  });

  test('offline: the link is saved, and says it will sync later', () async {
    hub.fault = (_) => Fault.offline;
    final run = await nomnom(['save', 'https://example.com/', '--title', 'X']);
    expect(run.exitCode, 0);
    expect(run.stderr, contains('Your links are safe here'));
    hub.fault = null;
    await nomnom(['sync']);
    expect(Library.read(remote.files).links, hasLength(1));
  });

  test('mistakes get help', () async {
    expect((await nomnom(['save', 'javascript:alert(1)'])).exitCode, 64);
    expect((await nomnom(['save'])).exitCode, 64);
    expect((await nomnom(['eat'])).exitCode, 64);
    expect((await nomnom(['--help'])).exitCode, 0);
  });

  group('saving', () {
    late Folder folder;
    setUp(() => folder = Folder(temp));

    test('the same address again edits the saved link', () async {
      final first = await folder.save(url: 'https://a.b/', title: 'A');
      final again = await folder.save(
        url: 'http://a.b',
        title: 'B',
        tags: ['x'],
      );
      expect(again.id, first.id);
      expect(again.added, first.added);
      expect(again.updated.isAfter(first.updated), isTrue);
      expect((await folder.load()).links, hasLength(1));
    });

    test('changing nothing is not an edit', () async {
      final first = await folder.save(url: 'https://a.b/', title: 'A');
      final again = await folder.save(
        seen: first,
        url: 'https://a.b/',
        title: 'A ',
      );
      expect(again, first);
    });

    test('a late title does not replace what someone typed', () async {
      const page = Page(title: 'From the page', description: 'Page words');
      final bare = await folder.save(url: 'https://a.b/');
      var links = await folder.fillIn(bare.id, page);
      expect(links.links[bare.id]!.title, 'From the page');
      expect(links.links[bare.id]!.descriptionFrom, DescriptionFrom.page);

      final typed = await folder.save(url: 'https://c.d/', description: 'Mine');
      links = await folder.fillIn(typed.id, page);
      expect(links.links[typed.id]!.description, 'Mine');
      final named = await folder.save(url: 'https://e.f/', title: 'Mine');
      links = await folder.fillIn(named.id, page);
      expect(links.links[named.id]!.title, 'Mine');
    });
  });
}
