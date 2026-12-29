import 'folder.dart';
import 'library.dart';
import 'link.dart';
import 'merge.dart';
import 'page.dart';
import 'ulid.dart';
import 'web_address.dart';

/// Saving and changing links, the same way for the app and the command.
extension Saving on Folder {
  /// Saves a new link, or changes the one already saved for this address.
  ///
  /// [seen] is the link as it was when someone started to edit it. Fields they
  /// left alone keep what they have by now, because another device may have
  /// changed them. Without it, an address that turns out to be saved already
  /// keeps its tags, and its words where none are given.
  Future<Link> save({
    Link? seen,
    required String url,
    String title = '',
    String description = '',
    DescriptionFrom from = DescriptionFrom.user,
    Iterable<String> tags = const [],
  }) async {
    final now = DateTime.now().toUtc();
    late Link saved;
    await edit((links) {
      final found = links.links[seen?.id] ?? links.find(url);
      final was = found ?? seen; // deleted meanwhile: an edit beats that
      final joins = seen == null && found != null;
      final keepWords = joins && description.trim().isEmpty;
      final typed = Link(
        id: was?.id ?? newId(now),
        url: url,
        title: joins && title.trim().isEmpty ? found.title : title.trim(),
        description: keepWords ? found.description : description.trim(),
        // Emptied by hand means there is nothing left from the page or a model.
        descriptionFrom: keepWords
            ? found.descriptionFrom
            : description.trim().isEmpty
            ? DescriptionFrom.user
            : from,
        tags: joins ? [...found.tags, ...tags] : tags,
        added: was?.added ?? now,
        updated: was == null ? now : laterThan(was.updated, now),
        extra: was?.extra ?? const {},
      );
      final next = seen == null || found == null
          ? typed
          : mergeLink(seen, typed, found);
      if (found != null && next.copyWith(updated: found.updated) == found) {
        saved = found;
        return links;
      }
      saved = next.copyWith(updated: typed.updated);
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
      next.copyWith(updated: laterThan(link.updated, DateTime.now())),
    ]);
  });
}
