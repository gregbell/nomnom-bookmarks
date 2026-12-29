import 'dart:io';

import 'package:nomnom_core/core.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  late Folder folder;
  setUp(() async {
    folder = Folder(Directory.systemTemp.createTempSync('nomnom-test-'));
    await folder.edit(
      (l) => l.put([
        link(1, description: 'Words', tags: ['a', 'b']),
      ]),
    );
  });
  tearDown(() => patiently(() => folder.dir.deleteSync(recursive: true)));

  Future<Link> only() async => (await folder.load()).links.values.single;

  test('changes only what was edited on this screen', () async {
    final seen = await only();
    // Another device, while the sheet is open.
    await folder.edit(
      (l) => l.put([
        seen.copyWith(title: 'Better', tags: ['a', 'c'], updated: at(60)),
      ]),
    );
    await folder.save(
      seen: seen,
      url: seen.url,
      title: seen.title,
      description: 'My words',
      tags: ['a', 'b', 'd'],
    );
    final now = await only();
    expect((now.title, now.description), ('Better', 'My words'));
    expect(now.tags, ['a', 'c', 'd']);
    expect(now.updated.isAfter(at(60)), isTrue);
  });

  test('saving without a change writes nothing', () async {
    final seen = await only();
    final elsewhere = seen.copyWith(title: 'Better', updated: at(60));
    await folder.edit((l) => l.put([elsewhere]));
    await folder.save(
      seen: seen,
      url: seen.url,
      title: seen.title,
      description: seen.description,
      tags: seen.tags,
    );
    expect(await only(), elsewhere);
  });

  test('an edit brings back a link that was deleted meanwhile', () async {
    final seen = await only();
    await folder.edit((l) => l.remove(seen.id));
    await folder.save(seen: seen, url: seen.url, title: 'Kept');
    final now = await only();
    expect((now.id, now.added, now.title), (seen.id, seen.added, 'Kept'));
  });

  test('a new link that another device saved first joins it', () async {
    await folder.save(url: 'https://example.com/1', tags: ['new']);
    final now = await only();
    expect((now.title, now.description), ('Link 1', 'Words'));
    expect(now.tags, ['a', 'b', 'new']);
  });

  test('a description can be emptied', () async {
    final seen = await only();
    await folder.save(seen: seen, url: seen.url, title: seen.title);
    final now = await only();
    expect(now.description, isEmpty);
    expect(now.tags, isEmpty);
  });
}
