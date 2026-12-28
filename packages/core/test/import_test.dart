import 'dart:convert';

import 'package:nomnom_core/core.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final now = DateTime.utc(2026, 12, 28);
  Import open(String file, [Library? saved]) =>
      readExport(utf8.encode(file), saved ?? Library(), now: now);

  const top = '''
<!DOCTYPE NETSCAPE-Bookmark-file-1>
<META HTTP-EQUIV="Content-Type" CONTENT="text/html; charset=UTF-8">
<TITLE>Bookmarks</TITLE><H1>Bookmarks</H1>
''';

  test('Delicious and Pinboard', () {
    final file = open('''
$top<DL><p>
<DT><A HREF="https://a.example/?a=1&amp;b=2" ADD_DATE="1121104060" PRIVATE="0" TAGS="Essay,web design">Hackers &amp; Painters</A>
<DD>Worth it &lt;3
second line
<DT><A HREF="http://b.example/" ADD_DATE="1121104061" PRIVATE="1" TOREAD="1" TAGS="secret">Mine</A>
<DT><A HREF="https://c.example/" ADD_DATE="1121104062" PRIVATE="0" TAGS=""></A>
</DL><p>''');
    expect(file.fresh, hasLength(2));
    final [first, last] = file.fresh;
    expect(first.url, 'https://a.example/?a=1&b=2');
    expect(first.title, 'Hackers & Painters');
    expect(first.description, 'Worth it <3\nsecond line');
    expect(first.descriptionFrom, DescriptionFrom.user);
    expect(first.tags, ['design', 'essay', 'web']);
    expect(stamp(first.added), '2005-07-11T17:47:40Z');
    expect(first.id.substring(0, 10), newId(first.added).substring(0, 10));
    expect((last.title, last.description), ('c.example', ''));
    expect(file.private.single.title, 'Mine');
  });

  test('browsers: folders become tags, except their own', () {
    final file = open('''
$top<DL><p>
    <DT><H3 ADD_DATE="1" PERSONAL_TOOLBAR_FOLDER="true">Bookmarks bar</H3>
    <DL><p>
        <DT><A HREF="https://a.example/" ADD_DATE="1700000000" ICON="data:image/png;base64,AAAA">A</A>
        <DT><H3>Machine Learning</H3>
        <DL><p>
            <DT><H3>Papers</H3>
            <DL><p>
                <DT><A HREF="https://b.example/" ADD_DATE="1700000000000000">B</A>
            </DL><p>
            <DT><A HREF="https://c.example/">C</A>
        </DL><p>
        <DT><A HREF="https://d.example/">D</A>
    </DL><p>
    <DT><H3>Other bookmarks</H3>
    <DL><p>
        <DT><A HREF="https://e.example/">E</A>
        <DD>About E
        <DT><A HREF="javascript:alert(1)">Bookmarklet</A>
        <DT><A HREF="place:sort=8">Most visited</A>
        <DT><A HREF="https://A.example">Same as A</A>
    </DL><p>
</DL><p>''');
    final tags = {for (final l in file.fresh) l.title: l.tags.join(' ')};
    expect(tags, {
      'A': '',
      'B': 'machine-learning papers',
      'C': 'machine-learning',
      'D': '',
      'E': '',
    });
    expect(file.fresh.last.description, 'About E');
    expect(file.fresh.first.description, '');
    expect(stamp(file.fresh[1].added), '2023-11-14T22:13:20Z');
    expect(file.fresh[2].added, now);
    expect((file.notWebLinks, file.alreadySaved), (2, 1));
  });

  test('links already saved are skipped, not changed', () {
    final saved = library([link(1, url: 'https://a.example/', title: 'Mine')]);
    final file = open(
      '<DL><DT><A HREF="http://A.example" TAGS="new">Theirs</A></DL>',
      saved,
    );
    expect(file.fresh, isEmpty);
    expect(file.alreadySaved, 1);
  });

  test('other files give nothing', () {
    for (final text in ['', 'hello', '{"a":1}', '<p><a>no address</a>']) {
      final file = open(text);
      expect(file.fresh.length + file.notWebLinks, 0, reason: text);
    }
  });

  test('ten thousand links import quickly', () {
    final watch = Stopwatch()..start();
    final file = open(
      '<DL><p>${[for (var i = 0; i < 10000; i++) '<DT><A HREF="https://a.example/$i" ADD_DATE="${1200000000 + i * 9999}" TAGS="t${i % 50}">Link $i</A>\n<DD>Text $i'].join('\n')}</DL>',
    );
    expect(file.fresh, hasLength(10000));
    expect(library(file.fresh).files.length, greaterThan(3));
    expect(watch.elapsed, lessThan(const Duration(seconds: 10)));
  });
}
