import 'folder.dart';
import 'library.dart';
import 'link.dart';
import 'page.dart';
import 'ulid.dart';
import 'web_address.dart';

/// Saving and changing links, the same way for the app and the command.
extension Saving on Folder {
  /// Saves a new link, or changes the one already saved for this address.
  Future<Link> save({
    String? id,
    required String url,
    String title = '',
    String description = '',
    DescriptionFrom from = DescriptionFrom.user,
    Iterable<String> tags = const [],
  }) async {
    final now = DateTime.now().toUtc();
    late Link saved;
    await edit((links) {
      final was = links.links[id] ?? links.find(url);
      final next = Link(
        id: was?.id ?? newId(now),
        url: url,
        title: title.trim(),
        description: description.trim(),
        // Emptied by hand means there is nothing left from the page or a model.
        descriptionFrom: description.trim().isEmpty
            ? DescriptionFrom.user
            : from,
        tags: tags,
        added: was?.added ?? now,
        updated: was?.updated ?? now,
        extra: was?.extra ?? const {},
      );
      if (next == was) {
        saved = next;
        return links;
      }
      saved = next.copyWith(
        updated: was == null ? now : _after(was.updated, now),
      );
      return links.put([saved]);
    });
    return saved;
  }

  /// Gives a link its page's title and description, unless someone has typed
  /// their own in the meantime.
  Future<Library> fillIn(String id, Page page) => edit((links) {
    final link = links.links[id];
    if (link == null || link.title != hostOf(link.url)) return links;
    final empty = link.description.isEmpty;
    final next = link.copyWith(
      title: page.title,
      description: empty ? page.description : null,
      descriptionFrom: empty && page.description != null
          ? DescriptionFrom.page
          : null,
    );
    if (next == link) return links;
    return links.put([
      next.copyWith(updated: _after(link.updated, DateTime.now())),
    ]);
  });
}

/// A later edit has to look later, even when this device's clock runs behind.
DateTime _after(DateTime last, DateTime now) => wholeSeconds(now).isAfter(last)
    ? now
    : last.add(const Duration(seconds: 1));
