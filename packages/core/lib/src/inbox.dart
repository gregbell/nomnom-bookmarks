import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'folder.dart';
import 'library.dart';
import 'link.dart';
import 'ulid.dart';
import 'web_address.dart';

/// Where the iPhone's share sheet leaves links for the app.
///
/// The share sheet is a separate program that cannot open the app's folder. When
/// someone taps Save it writes one small file here, and the app picks it up the
/// next time it is in front. The Swift side is `ios/ShareExtension`.
class Inbox {
  Inbox(this.dir);

  /// The folder that both programs can open.
  final Directory dir;

  /// Moves the waiting links into [folder]. Returns the ids of the ones that
  /// still need their page's title.
  ///
  /// A file goes away only after its link is on disk. One that cannot be read
  /// stays where it is.
  Future<List<String>> collect(Folder folder) async {
    final box = Directory(p.join(dir.path, 'inbox'));
    if (!box.existsSync()) return const [];
    final found = [
      for (final file in box.listSync().whereType<File>())
        if (_read(file) case final link?) (file: file, link: link),
    ]..sort((a, b) => a.link.sortKey.compareTo(b.link.sortKey));
    if (found.isEmpty) return const [];

    final links = await folder.edit(
      (links) => found.fold(links, (links, item) => _add(links, item.link)),
    );
    for (final item in found) {
      item.file.deleteSync();
    }
    return {
      for (final item in found)
        if (links.find(item.link.url) case final link?
            when link.title == link.host)
          link.id,
    }.toList();
  }

  Library _add(Library links, Link item) {
    final was = links.find(item.url);
    if (was == null) return links.put([item]);
    // Nobody saw what was there before, so do not replace any of it.
    final next = was.copyWith(tags: [...was.tags, ...item.tags]);
    if (next == was) return links;
    return links.put([
      next.copyWith(updated: laterThan(was.updated, item.added)),
    ]);
  }

  static Link? _read(File file) {
    if (p.extension(file.path) != '.json') return null;
    try {
      final json = jsonDecode(file.readAsStringSync()) as Map;
      final url = cleanAddress(json['url'] as String);
      if (url == null) return null;
      String words(String key) => switch (json[key]) {
        final String text => text.trim(),
        _ => '',
      };
      final added =
          DateTime.tryParse(words('added'))?.toUtc() ??
          file.lastModifiedSync().toUtc();
      return Link(
        id: newId(added),
        url: url,
        title: words('title'),
        description: words('description'),
        descriptionFrom:
            words('description').isNotEmpty &&
                json['description_from'] == DescriptionFrom.page.name
            ? DescriptionFrom.page
            : DescriptionFrom.user,
        tags: switch (json['tags']) {
          final List<Object?> tags => tags.whereType<String>(),
          _ => const [],
        },
        added: added,
      );
    } catch (_) {
      return null;
    }
  }

  /// Leaves the tags in use, most used first, for the share sheet to suggest.
  void offer(List<String> tags) {
    dir.createSync(recursive: true);
    File(p.join(dir.path, 'tags.json.new'))
      ..writeAsStringSync(jsonEncode(tags), flush: true)
      ..renameSync(p.join(dir.path, 'tags.json'));
  }
}
