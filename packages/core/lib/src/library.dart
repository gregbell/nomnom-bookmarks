import 'dart:convert';
import 'dart:typed_data';

import 'link.dart';
import 'merge.dart';
import 'ulid.dart';
import 'web_address.dart';

/// Where a run of damaged lines sits: which file, and after which link.
typedef Spot = ({String path, String after});

/// All links, and every damaged line, from the files in `bookmarks/`.
///
/// Files go in and out as bytes. The same links always give the same bytes.
class Library {
  Library({Map<String, Link>? links, Map<Spot, List<String>>? damaged})
    : links = Map.unmodifiable(links ?? const {}),
      damaged = Map.unmodifiable(damaged ?? const {});

  /// By id.
  final Map<String, Link> links;

  /// Lines that could not be read, kept exactly. Each character is one byte, so
  /// even text that is not UTF-8 survives.
  final Map<Spot, List<String>> damaged;

  int get damagedCount =>
      damaged.values.fold(0, (sum, lines) => sum + lines.length);

  /// Newest first, the way people read them.
  late final List<Link> newestFirst = links.values.toList()
    ..sort((a, b) => b.sortKey.compareTo(a.sortKey));

  static final _yearFile = RegExp(r'^bookmarks/\d{4}\.jsonl$');

  /// Whether [path] is one of ours. The app never touches any other file.
  static bool isYearFile(String path) => _yearFile.hasMatch(path);

  static String pathFor(Link link) =>
      'bookmarks/${stamp(link.added).substring(0, 4)}.jsonl';

  factory Library.read(Map<String, List<int>> files) {
    final links = <String, Link>{};
    final damaged = <Spot, List<String>>{};
    for (final path in files.keys.where(isYearFile).toList()..sort()) {
      var after = '';
      for (final bytes in _lines(files[path]!)) {
        String? text;
        try {
          text = utf8.decode(bytes);
        } on FormatException {
          // Not UTF-8, so damaged.
        }
        if (text != null && text.trim().isEmpty) continue;
        final link = text == null ? null : Link.parse(text);
        if (link == null) {
          (damaged[(path: path, after: after)] ??= []).add(
            latin1.decode(bytes),
          );
          continue;
        }
        _add(links, link);
        if (pathFor(link) == path) after = link.sortKey;
      }
    }
    return Library(links: links, damaged: damaged);
  }

  /// Two lines can carry the same id after a copy and paste. If they are the
  /// same link, join them. If not, the second gets an id of its own.
  static void _add(Map<String, Link> links, Link link) {
    final twin = links[link.id];
    if (twin == null) {
      links[link.id] = link;
    } else if (sameLinkKey(twin.url) == sameLinkKey(link.url)) {
      links[link.id] = mergeLink(null, twin, link);
    } else {
      final id = repeatableId(link.added, '${link.id}\n${link.url}');
      links[id] = link.copyWith(id: id);
    }
  }

  static Iterable<Uint8List> _lines(List<int> file) sync* {
    final bytes = Uint8List.fromList(file);
    var start =
        bytes.length >= 3 &&
            bytes[0] == 0xEF &&
            bytes[1] == 0xBB &&
            bytes[2] == 0xBF
        ? 3
        : 0;
    while (start < bytes.length) {
      var end = bytes.indexOf(0x0A, start);
      if (end < 0) end = bytes.length;
      final cut = end > start && bytes[end - 1] == 0x0D ? end - 1 : end;
      yield Uint8List.sublistView(bytes, start, cut);
      start = end + 1;
    }
  }

  /// Every year file that should exist, ready to write.
  late final Map<String, Uint8List> files = _write();

  Map<String, Uint8List> _write() {
    final byPath = <String, List<Link>>{};
    for (final link in links.values) {
      (byPath[pathFor(link)] ??= []).add(link);
    }
    final spots = <String, List<Spot>>{};
    for (final spot in damaged.keys) {
      (spots[spot.path] ??= []).add(spot);
    }
    return {
      for (final path in {...byPath.keys, ...spots.keys}.toList()..sort())
        path: _writeOne(byPath[path] ?? [], spots[path] ?? []),
    };
  }

  Uint8List _writeOne(List<Link> links, List<Spot> spots) {
    links.sort((a, b) => a.sortKey.compareTo(b.sortKey));
    spots.sort((a, b) => a.after.compareTo(b.after));
    final out = BytesBuilder(copy: false);
    var next = 0;
    void damagedBefore(String? key) {
      while (next < spots.length &&
          (key == null || spots[next].after.compareTo(key) < 0)) {
        for (final line in damaged[spots[next]]!) {
          out.add(latin1.encode(line));
          out.addByte(0x0A);
        }
        next++;
      }
    }

    for (final link in links) {
      damagedBefore(link.sortKey);
      out.add(utf8.encode(link.toLine()));
      out.addByte(0x0A);
    }
    damagedBefore(null);
    return out.takeBytes();
  }

  /// The saved link for [url], if there is one.
  Link? find(String url) => _byAddress[sameLinkKey(url)];

  late final Map<String, Link> _byAddress = {
    for (final link in links.values) sameLinkKey(link.url): link,
  };

  Library put(Iterable<Link> changed) => Library(
    links: {...links, for (final link in changed) link.id: link},
    damaged: damaged,
  );

  Library remove(String id) =>
      Library(links: {...links}..remove(id), damaged: damaged);
}
