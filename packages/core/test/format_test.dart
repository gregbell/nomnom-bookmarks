import 'dart:convert';
import 'dart:io';

import 'package:nomnom_core/core.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  test('writes the example in docs/DATA.md byte for byte', () {
    const line =
        '{"id":"01mawas8br1zbf578dn6akyj7h","url":"https://jsonlines.org/","title":"JSON Lines","description":"One JSON value per line.","description_from":"page","tags":["format","json","reference"],"added":"2026-12-27T18:04:11Z","updated":"2026-12-27T18:04:11Z"}';
    expect(Link.parse(line)!.toLine(), line);
    expect(File('../../docs/DATA.md').readAsStringSync(), contains(line));
  });

  test('the example file survives unchanged', () {
    final bytes = File('../../docs/example/2026.jsonl').readAsBytesSync();
    final library = Library.read({'bookmarks/2026.jsonl': bytes});
    expect(library.links, hasLength(11));
    expect(library.damagedCount, 0);
    expect(library.files, {'bookmarks/2026.jsonl': bytes});
  });

  test('unknown fields survive exactly, after the known ones, in order', () {
    final library = read(
      '{"zeta": 1.0, "id":"x","big":12345678901234567890123, "url":"https://a.b/",'
      ' "alpha":{"k" : [1, "a \\" b , c"]},"added":"2026-01-02T03:04:05Z"}\n',
    );
    expect(
      library.links['x']!.toLine(),
      endsWith(
        ',"zeta":1.0,"big":12345678901234567890123,"alpha":{"k":[1,"a \\" b , c"]}}',
      ),
    );
    expect(text(read(utf8.decode(library.files.values.single))), text(library));
  });

  test('small slips are put right', () {
    final it = read(
      '{"id":"x","url":"https://www.a.b/c","tags":["Zig","a b","zig"],"added":"2026-06-01T12:00:00.750+02:00"}\r\n\n',
    ).links['x']!;
    expect(it.title, 'a.b');
    expect(it.tags, ['a', 'b', 'zig']);
    expect(stamp(it.added), '2026-06-01T10:00:00Z');
    expect(it.updated, it.added);
  });

  test('damaged lines stay exactly where and as they are', () {
    final one = link(1).toLine(), two = link(2).toLine();
    final bytes = [
      ...utf8.encode('<<<<<<< HEAD\n$one\n{"id":"x", broken\n  indented\n'),
      0xFF, 0xFE, 0x41, 0x0A, // not UTF-8
      ...utf8.encode('$two\n{"id":"no address"}\n'),
    ];
    final library = Library.read({'bookmarks/2026.jsonl': bytes});
    expect(library.links, hasLength(2));
    expect(library.damagedCount, 5);
    expect(library.files.values.single, bytes);

    // They also stay when the link before them goes, or new ones arrive.
    final later = library.remove(link(1).id).put([link(3), link(0)]);
    final lines = latin1.decode(later.files.values.single).split('\n');
    expect(lines, containsAllInOrder(['{"id":"x", broken', '  indented']));
    expect(later.damagedCount, 5);
  });

  test('a link goes in the file for its UTC year', () {
    final newYear = Link(
      id: 'x',
      url: 'https://a.b/',
      title: 'Party',
      // Still December 31 in Vancouver.
      added: DateTime.parse('2026-12-31T20:00:00-08:00'),
    );
    expect(library([newYear]).files.keys, ['bookmarks/2027.jsonl']);
    // A link in the wrong file moves to the right one.
    expect(read('${newYear.toLine()}\n').files.keys, ['bookmarks/2027.jsonl']);
  });

  test('an id used twice does not lose a link', () {
    final a = link(1), b = link(1, url: 'https://other.example/');
    final library = read('${a.toLine()}\n${b.toLine()}\n');
    expect(library.links.values.map((l) => l.url), {a.url, b.url});
    // Every device gives the second one the same new id.
    expect(text(read('${a.toLine()}\n${b.toLine()}\n')), text(library));
  });

  test('other files are left alone', () {
    expect(Library.isYearFile('bookmarks/2026.jsonl'), isTrue);
    expect(Library.isYearFile('bookmarks/notes.jsonl'), isFalse);
    expect(Library.isYearFile('README.md'), isFalse);
    expect(Library.isYearFile('old/bookmarks/2026.jsonl'), isFalse);
  });

  test('ids are lowercase ULIDs that sort by time', () {
    final early = newId(at(0)), late = newId(at(1));
    expect(early, matches(RegExp(r'^[0-9a-hjkmnp-tv-z]{26}$')));
    expect(early.compareTo(late), isNegative);
    // JSON Lines in docs/example/2026.jsonl.
    final example = DateTime.parse('2026-12-27T17:09:00Z');
    expect(newId(example).substring(0, 10), '01maw7m6z0');
    expect(newId(at(0)), isNot(early));
  });

  test('a link from the last second of 9999 can still be edited', () {
    final end = DateTime.utc(9999, 12, 31, 23, 59, 59);
    expect(laterThan(end, at(0)), end);
    final edited = link(1).copyWith(updated: laterThan(end, at(0)));
    expect(Link.parse(edited.toLine()), edited);
  });
}
