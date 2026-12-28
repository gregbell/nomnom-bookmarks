import 'dart:math';

import 'package:nomnom_core/core.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  /// Merges both ways round, checks they agree, and returns the result.
  Library join(Library base, Library a, Library b) {
    final one = merge(base: base, current: a, remote: b);
    final other = merge(base: base, current: b, remote: a);
    expect(text(one), text(other), reason: 'the order of syncing matters');
    return one;
  }

  final start = link(1, title: 'Old', tags: ['book', 'essay']);
  final base = library([start]);
  Link only(Library library) => library.links.values.single;

  test('changed on one side only', () {
    final edited = library([start.copyWith(title: 'New', updated: at(9))]);
    expect(text(join(base, edited, base)), text(edited));
  });

  test('added on either side', () {
    final result = join(
      base,
      base.put([link(2)]),
      base.put([link(3), link(4)]),
    );
    expect(result.links, hasLength(4));
  });

  test('deleted on one side, untouched on the other', () {
    expect(join(base, base.remove(start.id), base).links, isEmpty);
  });

  test('deleted on one side, edited on the other', () {
    final edited = start.copyWith(title: 'New', updated: at(9));
    final result = join(base, base.remove(start.id), library([edited]));
    expect(only(result), edited);
  });

  test('both edited different fields', () {
    final result = only(
      join(
        base,
        library([start.copyWith(title: 'New', updated: at(5))]),
        library([start.copyWith(url: 'https://new.example/', updated: at(9))]),
      ),
    );
    expect((result.title, result.url), ('New', 'https://new.example/'));
    expect(result.updated, at(9));
  });

  test('both edited the same field: the newer one wins', () {
    final result = join(
      base,
      library([start.copyWith(title: 'Zebra', updated: at(5))]),
      library([start.copyWith(title: 'Apple', updated: at(9))]),
    );
    expect(only(result).title, 'Apple');
  });

  test('both edited the same field at once: the later text wins', () {
    final result = join(
      base,
      library([start.copyWith(title: 'Zebra', updated: at(9))]),
      library([start.copyWith(title: 'Apple', updated: at(9))]),
    );
    expect(only(result).title, 'Zebra');
  });

  test('tags merge as a set', () {
    final result = join(
      base,
      library([
        start.copyWith(tags: ['essay', 'zig'], updated: at(5)),
      ]),
      library([
        start.copyWith(tags: ['book', 'essay', 'json'], updated: at(9)),
      ]),
    );
    expect(only(result).tags, ['essay', 'json', 'zig']);
  });

  test('description and description_from stay together', () {
    final result = only(
      join(
        base,
        library([
          start.copyWith(
            description: 'By a model',
            descriptionFrom: DescriptionFrom.summary,
            updated: at(9),
          ),
        ]),
        library([
          start.copyWith(
            description: 'By the page',
            descriptionFrom: DescriptionFrom.page,
            updated: at(5),
          ),
        ]),
      ),
    );
    expect(result.description, 'By a model');
    expect(result.descriptionFrom, DescriptionFrom.summary);
  });

  test('unknown fields merge one by one', () {
    final result = only(
      join(
        library([
          link(1, extra: {'z': '1', 'gone': '1'}),
        ]),
        library([
          link(1, extra: {'z': '2', 'gone': '1', 'b': '3'}, updated: 5),
        ]),
        library([
          link(1, extra: {'z': '1', 'a': '4'}, updated: 9),
        ]),
      ),
    );
    expect(result.extra, {'z': '2', 'a': '4', 'b': '3'});
  });

  group('damaged lines', () {
    final good = link(1).toLine();
    final clean = read('$good\n'), broken = read('$good\n{oops\n');

    test('from GitHub are kept', () {
      expect(text(join(clean, clean, broken)), text(broken));
    });

    test('follow GitHub when fixed or removed there', () {
      expect(join(broken, broken, clean).damagedCount, 0);
    });

    test('are all kept when both sides differ', () {
      final result = join(clean, broken, read('$good\n{ouch\n{oops\n'));
      expect(text(result), allOf(contains('{oops'), contains('{ouch')));
    });
  });

  group('two ids for the same link', () {
    final phone = link(
      2,
      url: 'http://example.com/a',
      title: 'Phone',
      tags: ['phone'],
      updated: 9,
    );
    final laptop = link(
      3,
      url: 'https://EXAMPLE.com/a#top',
      title: 'Laptop',
      description: 'Typed here',
      tags: ['laptop'],
      updated: 7,
    );

    test('become one, with the older id and all tags', () {
      final result = only(join(Library(), library([phone]), library([laptop])));
      expect(result.id, phone.id);
      expect(result.url, phone.url);
      expect(result.tags, ['laptop', 'phone']);
      expect((result.title, result.description), ('Phone', ''));
      expect(result.updated, at(9));
    });

    test('the text comes from the one changed last', () {
      final edited = laptop.copyWith(updated: at(20));
      final result = only(join(Library(), library([phone]), library([edited])));
      expect((result.id, result.title), (phone.id, 'Laptop'));
      expect(result.updated, at(20));
    });
  });

  test('random edits: two devices always end with the same bytes', () {
    for (var seed = 0; seed < 3000; seed++) {
      final random = Random(seed);
      final base = shuffle(
        shuffle(Library(), random, clock: 0),
        random,
        clock: 10,
      );
      final a = shuffle(base, random, clock: 20);
      final b = shuffle(base, random, clock: 20);
      final merged = join(base, a, b);

      // Reading back what was written changes nothing.
      expect(text(Library.read(merged.files)), text(merged), reason: '$seed');
      // Merging again changes nothing.
      expect(text(merge(base: b, current: merged, remote: b)), text(merged));
      // No address that either side added or edited has gone missing.
      final known = merged.links.values.map((l) => sameLinkKey(l.url)).toSet();
      for (final side in [a, b]) {
        for (final link in side.links.values) {
          if (base.links[link.id] == link) continue;
          expect(known, contains(sameLinkKey(link.url)), reason: '$seed');
        }
      }
    }
  });
}
