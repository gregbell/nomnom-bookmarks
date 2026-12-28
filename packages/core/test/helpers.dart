import 'dart:convert';
import 'dart:math';

import 'package:nomnom_core/core.dart';

DateTime at(int seconds) =>
    DateTime.utc(2026, 12, 27, 18).add(Duration(seconds: seconds));

/// A link with short, predictable values. [n] decides id, address and time.
Link link(
  int n, {
  String? url,
  String? title,
  String description = '',
  DescriptionFrom from = DescriptionFrom.user,
  List<String> tags = const [],
  int? updated,
  Map<String, String> extra = const {},
}) => Link(
  id: repeatableId(at(n), 'link $n'),
  url: url ?? 'https://example.com/$n',
  title: title ?? 'Link $n',
  description: description,
  descriptionFrom: from,
  tags: tags,
  added: at(n),
  updated: at(updated ?? n),
  extra: extra,
);

Library library(Iterable<Link> links) =>
    Library(links: {for (final link in links) link.id: link});

Library read(String text, [String path = 'bookmarks/2026.jsonl']) =>
    Library.read({path: utf8.encode(text)});

String text(Library library) => library.files.entries
    .map((e) => '${e.key}\n${utf8.decode(e.value, allowMalformed: true)}')
    .join();

const words = ['a', 'book', 'essay', 'json', 'sync', 'zig'];

/// Makes a few random changes, like someone using the app would.
Library shuffle(Library start, Random random, {required int clock}) {
  var library = start;
  for (var i = random.nextInt(6); i >= 0; i--) {
    final links = library.newestFirst;
    final time = at(clock + random.nextInt(5));
    if (links.isEmpty || random.nextInt(3) == 0) {
      library = library.put([
        Link(
          id: repeatableId(time, '${random.nextInt(1 << 32)}'),
          // Few addresses, so both sides often save the same one.
          url:
              'http${random.nextBool() ? 's' : ''}://example.com/${random.nextInt(12)}',
          title: 'New ${random.nextInt(9)}',
          tags: [words[random.nextInt(6)]],
          added: time,
        ),
      ]);
      continue;
    }
    final link = links[random.nextInt(links.length)];
    if (random.nextInt(4) == 0) {
      library = library.remove(link.id);
      continue;
    }
    library = library.put([
      switch (random.nextInt(5)) {
        0 => link.copyWith(title: 'Title ${random.nextInt(9)}', updated: time),
        1 => link.copyWith(
          description: 'Text ${random.nextInt(9)}',
          descriptionFrom: DescriptionFrom.values[random.nextInt(3)],
          updated: time,
        ),
        2 => link.copyWith(
          tags: {...link.tags, words[random.nextInt(6)]},
          updated: time,
        ),
        3 => link.copyWith(tags: link.tags.skip(1), updated: time),
        _ => link.copyWith(
          extra: {
            ...link.extra,
            words[random.nextInt(6)]: '${random.nextInt(9)}',
          },
          updated: time,
        ),
      },
    ]);
  }
  return library;
}
