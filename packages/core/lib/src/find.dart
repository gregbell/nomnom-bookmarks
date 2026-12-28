import 'link.dart';

/// Links that have every one of [tags] and every word of [query], in the order
/// they came in.
List<Link> findLinks(
  Iterable<Link> links, {
  Set<String> tags = const {},
  String query = '',
}) {
  final words = query.toLowerCase().split(RegExp(r'\s+'))
    ..removeWhere((w) => w.isEmpty);
  return [
    for (final link in links)
      if (tags.every(link.tags.contains) && _has(link, words)) link,
  ];
}

bool _has(Link link, List<String> words) {
  if (words.isEmpty) return true;
  final text =
      '${link.title}\n${link.description}\n${link.url}\n${link.tags.map((t) => '#$t').join(' ')}'
          .toLowerCase();
  return words.every(text.contains);
}

typedef TagCount = ({String tag, int count});

/// How many links have each tag: most used first, then by name.
List<TagCount> countTags(Iterable<Link> links) {
  final counts = <String, int>{};
  for (final link in links) {
    for (final tag in link.tags) {
      counts[tag] = (counts[tag] ?? 0) + 1;
    }
  }
  return [for (final e in counts.entries) (tag: e.key, count: e.value)]
    ..sort((a, b) {
      final order = b.count - a.count;
      return order != 0 ? order : a.tag.compareTo(b.tag);
    });
}

/// Tags already in use that fit what was typed so far. Tags that start with it
/// come first, then tags that contain it, and the most used first in each.
List<String> suggestTags(
  List<TagCount> all, {
  String typed = '',
  Iterable<String> chosen = const [],
  int most = 6,
}) {
  final start = typed.trim().toLowerCase();
  final open = all
      .map((t) => t.tag)
      .where((t) => !chosen.contains(t) && t != start);
  return [
    ...open.where((tag) => tag.startsWith(start)),
    ...open.where((tag) => !tag.startsWith(start) && tag.contains(start)),
  ].take(most).toList();
}
