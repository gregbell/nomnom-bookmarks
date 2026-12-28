import 'package:nomnom_core/core.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  final links = [
    link(1, title: 'JSON Lines', tags: ['format', 'json']),
    link(2, title: 'Why Zig', description: 'A LANGUAGE', tags: ['zig', 'lang']),
    link(3, title: 'Zig and JSON', tags: ['zig', 'json']),
  ];
  List<String> titles({Set<String> tags = const {}, String query = ''}) => [
    for (final l in findLinks(links, tags: tags, query: query)) l.title,
  ];

  test('tags narrow, words narrow, and case does not matter', () {
    expect(titles(), hasLength(3));
    expect(titles(tags: {'json'}), ['JSON Lines', 'Zig and JSON']);
    expect(titles(tags: {'json', 'zig'}), ['Zig and JSON']);
    expect(titles(query: 'language'), ['Why Zig']);
    expect(titles(query: ' lines JSON '), ['JSON Lines']);
    expect(titles(query: 'example.com/2'), ['Why Zig']);
    expect(titles(query: '#format'), ['JSON Lines']);
    expect(titles(tags: {'zig'}, query: 'lines'), isEmpty);
  });

  test('counts: most used first, then by name', () {
    expect(countTags(links).map((t) => '${t.tag} ${t.count}'), [
      'json 2',
      'zig 2',
      'format 1',
      'lang 1',
    ]);
  });

  test('suggestions: the start of a tag beats the middle', () {
    final all = <TagCount>[
      (tag: 'web-design', count: 9),
      (tag: 'essay', count: 5),
      (tag: 'design', count: 3),
      (tag: 'desk', count: 1),
    ];
    expect(suggestTags(all, typed: 'des'), ['design', 'desk', 'web-design']);
    expect(suggestTags(all, typed: 'design'), ['web-design']);
    expect(suggestTags(all, chosen: ['essay'], most: 2), [
      'web-design',
      'design',
    ]);
  });
}
