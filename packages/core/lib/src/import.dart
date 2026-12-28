import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

import 'library.dart';
import 'link.dart';
import 'page.dart';
import 'ulid.dart';
import 'web_address.dart';

/// What a bookmarks file holds, compared with the links already saved.
class Import {
  Import({
    required this.fresh,
    required this.private,
    required this.alreadySaved,
    required this.notWebLinks,
  });

  /// New links nobody marked as private.
  final List<Link> fresh;

  /// New links the old service had marked as private.
  final List<Link> private;
  final int alreadySaved;

  /// Entries such as `javascript:` bookmarklets, which NomNom does not keep.
  final int notWebLinks;
}

/// Reads the HTML file that browsers, Pinboard and Delicious export.
Import readExport(List<int> bytes, Library saved, {DateTime? now}) {
  final time = now ?? DateTime.now();
  final seen = <String>{for (final l in saved.links.values) sameLinkKey(l.url)};
  final fresh = <Link>[], private = <Link>[];
  var alreadySaved = 0, notWebLinks = 0;

  for (final entry in _entries(html.parse(decodeText(bytes)))) {
    final url = cleanAddress(entry.href.trim().replaceAll(' ', '%20'));
    if (url == null) {
      notWebLinks++;
      continue;
    }
    if (!seen.add(sameLinkKey(url))) {
      alreadySaved++;
      continue;
    }
    final added = _date(entry.added, time);
    final link = Link(
      id: newId(added),
      url: url,
      title: entry.title,
      description: entry.description,
      tags: entry.tags,
      added: added,
    );
    (entry.private ? private : fresh).add(link);
  }
  return Import(
    fresh: fresh,
    private: private,
    alreadySaved: alreadySaved,
    notWebLinks: notWebLinks,
  );
}

class _Entry {
  _Entry(Element a, List<String> folders)
    : href = a.attributes['href'] ?? '',
      title = _oneLine(a.text),
      added = a.attributes['add_date'],
      private = a.attributes['private'] == '1',
      tags = [
        ...(a.attributes['tags'] ?? '').split(','),
        // A folder is one tag, so its spaces turn into dashes.
        for (final name in folders)
          name.trim().replaceAll(RegExp(r'[\s,]+'), '-'),
      ];

  final String href, title;
  final String? added;
  final bool private;
  final List<String> tags;
  String description = '';
}

/// Walks the file from top to bottom. These files never close their <DT> and
/// <DD> tags, so what belongs together is told by order, not by nesting.
List<_Entry> _entries(Document document) {
  final entries = <_Entry>[];
  final folders = <String?>[];
  String? heading;

  void walk(Node node) {
    if (node is! Element) return;
    switch (node.localName) {
      case 'h3':
        heading = _isBrowsersOwn(node) ? null : _oneLine(node.text);
      case 'dl':
        folders.add(heading);
        heading = null;
        node.nodes.forEach(walk);
        folders.removeLast();
      case 'a' when node.attributes.containsKey('href'):
        entries.add(_Entry(node, folders.nonNulls.toList()));
      case 'dd':
        // Only the text before the next list or entry is the description.
        final text = node.nodes
            .takeWhile(
              (n) => n is Text || _textTags.contains((n as Element).localName),
            )
            .map(
              (n) => n is Element && n.localName == 'br' ? '\n' : n.text ?? '',
            )
            .join();
        final wasLink =
            _before(node)?.getElementsByTagName('a').isNotEmpty ?? false;
        if (entries.isNotEmpty && wasLink) {
          entries.last.description = text.trim();
        }
        node.nodes.forEach(walk);
      default:
        node.nodes.forEach(walk);
    }
  }

  document.nodes.forEach(walk);
  return entries;
}

const _textTags = {
  'br',
  'b',
  'i',
  'em',
  'strong',
  'code',
  'span',
  'blockquote',
};

/// The entry a <DD> describes.
Element? _before(Element dd) {
  final before = dd.previousElementSibling;
  return before?.localName == 'dt' ? before : null;
}

bool _isBrowsersOwn(Element h3) =>
    h3.attributes.containsKey('personal_toolbar_folder') ||
    h3.attributes.containsKey('unfiled_bookmarks_folder') ||
    _browserFolders.contains(_oneLine(h3.text).toLowerCase());

const _browserFolders = {
  'bookmarks', 'bookmarks bar', 'bookmarks menu', 'bookmarks toolbar', //
  'other bookmarks', 'mobile bookmarks', 'imported', 'imported bookmarks',
  'favorites', 'favourites', 'favorites bar', 'favourites bar',
  'other favorites', 'other favourites', 'mobile favorites', 'reading list',
  'unsorted bookmarks', 'synced bookmarks',
};

String _oneLine(String text) => text.replaceAll(RegExp(r'\s+'), ' ').trim();

/// Usually seconds since 1970, but some programs write milli- or microseconds.
DateTime _date(String? text, DateTime now) {
  var number = int.tryParse(text?.trim() ?? '') ?? 0;
  if (number <= 0) return now;
  while (number > 100000000000) {
    number ~/= 1000;
  }
  final date = DateTime.fromMillisecondsSinceEpoch(number * 1000, isUtc: true);
  return date.isAfter(now) ? now : date;
}
