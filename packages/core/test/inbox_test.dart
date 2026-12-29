import 'dart:convert';
import 'dart:io';

import 'package:nomnom_core/core.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  late Directory temp;
  late Folder folder;
  late Inbox inbox;
  setUp(() {
    temp = Directory.systemTemp.createTempSync('nomnom-test-');
    folder = Folder(Directory('${temp.path}/data')..createSync());
    inbox = Inbox(Directory('${temp.path}/shared'));
  });
  tearDown(() => patiently(() => temp.deleteSync(recursive: true)));

  File leave(String name, Object? what) =>
      File('${temp.path}/shared/inbox/$name.json')
        ..createSync(recursive: true)
        ..writeAsStringSync(what is String ? what : jsonEncode(what));

  List<FileSystemEntity> waiting() =>
      Directory('${temp.path}/shared/inbox').listSync();

  test('nothing there yet', () async {
    expect(await inbox.collect(folder), isEmpty);
  });

  test('moves links over, with the time of the tap', () async {
    leave('a', {
      'url': 'https://www.nand2tetris.org/',
      'title': 'Nand to Tetris',
      'description': 'Build a computer.',
      'description_from': 'page',
      'tags': ['Learning', 'hardware'],
      'added': '2026-12-27T18:00:05Z',
    });
    expect(await inbox.collect(folder), isEmpty);
    final link = (await folder.load()).links.values.single;
    expect(link.title, 'Nand to Tetris');
    expect(link.description, 'Build a computer.');
    expect(link.descriptionFrom, DescriptionFrom.page);
    expect(link.tags, cleanTags(['Learning', 'hardware']));
    expect(link.added, at(5));
    expect(waiting(), isEmpty);
  });

  test('says which links still need a title', () async {
    leave('a', {'url': 'https://example.com/x?utm_source=chat'});
    final untitled = await inbox.collect(folder);
    final link = (await folder.load()).links.values.single;
    expect(link.url, 'https://example.com/x');
    expect(link.title, 'example.com');
    expect(untitled, [link.id]);
  });

  test('a saved link keeps its words and gains the new tags', () async {
    final was = link(1, title: 'Mine', description: 'Words', tags: ['a']);
    await folder.edit((l) => l.put([was]));
    leave('a', {
      'url': was.url,
      'title': 'Theirs',
      'description': 'Other',
      'tags': ['a', 'b'],
    });
    await inbox.collect(folder);
    final now = (await folder.load()).links.values.single;
    expect((now.id, now.title, now.description), (was.id, 'Mine', 'Words'));
    expect(now.tags, ['a', 'b']);
    expect(now.updated.isAfter(was.updated), isTrue);
  });

  test('closed before the file was removed: running again is safe', () async {
    const item = {
      'url': 'https://example.com/x',
      'title': 'X',
      'tags': ['a'],
      'added': '2026-12-27T18:00:05Z',
    };
    leave('a', item);
    await inbox.collect(folder);
    final before = text(await folder.load());
    leave('a', item);
    await inbox.collect(folder);
    expect(text(await folder.load()), before);
  });

  test('what it cannot read stays, and does not stop the rest', () async {
    leave('a', '{"url": "https://exam');
    leave('b', {'url': 'javascript:alert(1)'});
    leave('c', ['not', 'a', 'link']);
    leave('d', {'url': 'https://example.com/good', 'tags': 7, 'added': 'soon'});
    await inbox.collect(folder);
    expect(
      (await folder.load()).links.values.single.url,
      'https://example.com/good',
    );
    expect(waiting(), hasLength(3));
  });

  test('a link that could not be saved stays in the inbox', () async {
    leave('a', {'url': 'https://example.com/x'});
    final broken = Folder(folder.dir, trace: (_) => throw 'disk full');
    await expectLater(inbox.collect(broken), throwsA('disk full'));
    expect(waiting(), hasLength(1));
  });

  test('leaves tags for the share sheet to suggest', () {
    inbox.offer(['essay', 'zig']);
    final file = File('${temp.path}/shared/tags.json');
    expect(jsonDecode(file.readAsStringSync()), ['essay', 'zig']);
  });
}
