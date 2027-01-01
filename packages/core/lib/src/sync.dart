import 'dart:math';
import 'dart:typed_data';

import 'folder.dart';
import 'github.dart';
import 'library.dart';
import 'link.dart';
import 'merge.dart';

/// Brings a [Folder] and a [Repo] together, following the numbered steps in
/// docs/DATA.md. Safe to stop at any point and run again.
class Syncer {
  Syncer(this.folder, this.repo, {this.trace, Duration? wait})
    : wait = wait ?? const Duration(milliseconds: 400);

  final Folder folder;
  final Repo repo;
  final void Function(String step)? trace;
  final Duration wait;

  static const newestFormat = 1;
  static const _tries = 5;

  /// Returns the links afterwards, or null when another program is syncing.
  Future<Library?> sync() => folder.sync(run);

  /// Syncs while the caller holds the sync lock.
  Future<Library> run() async {
    for (var attempt = 1; ; attempt++) {
      final done = await _once();
      if (done != null) return done;
      if (attempt == _tries) throw const GitHubTrouble(409, 'a busy branch');
      await Future<void>.delayed(wait * (attempt * Random().nextDouble()));
    }
  }

  /// Null means someone else pushed in the meantime.
  Future<Library?> _once() async {
    trace?.call('read head');
    var head = await repo.head();
    var (current, base) = await folder.loadWithBase();

    // Last time may have been cut off after GitHub moved the branch.
    if (base.pushing case final pushing?) {
      final seen = await repo.seen(pushing, head: head);
      if (seen == Seen.ahead) {
        // Cut off before the move, or after it and this answer comes from a copy
        // that is a moment behind. Nobody can tell, and it does not matter: moving
        // there does nothing when it was done. Until that is known, `pushing`
        // stays. Without it, what was deleted here since then would come back.
        if (!await repo.move(pushing)) return null;
        head = pushing;
      }
      if (seen != Seen.apart) {
        final files = await _download(await repo.yearFiles(pushing), base);
        base = Base(files: files, commit: pushing);
      } else {
        base = Base(files: base.files, commit: base.commit);
      }
      await folder.replace((now, _) => (now, base));
    }

    if (base.commit case final seen? when seen != head) {
      switch (await repo.seen(seen, head: head)) {
        case Seen.inside:
          break;
        case Seen.ahead:
          // GitHub has many copies, and one of them can be a moment behind. Or
          // somebody took the last commits back. Either way this device has what
          // came after, so the branch can move forward to it.
          if (!await repo.move(seen)) return null;
          head = seen;
        case Seen.apart:
          // Another repo, one made again under the same name, or a rewritten
          // history. What is missing there was not deleted there, so forget what
          // was seen before.
          base = Base();
          await folder.replace((now, _) => (now, base));
      }
    }

    if (head == base.commit && _changes(base.files, current).isEmpty) {
      return current;
    }

    final marker = await repo.marker(head) ?? const Marker();
    if (!marker.isBookmarks) throw NoAccess('bookmarks in ${repo.name}');
    if (marker.format > newestFormat) throw NewerFormat(marker.format);

    trace?.call('download');
    final files = head == base.commit
        ? base.files
        : await _download(await repo.yearFiles(head), base);
    final remote = Library.read(files);

    final merged = await folder.replace(
      (now, was) => (
        merge(base: was.library, current: now, remote: remote),
        Base(files: files, commit: head),
      ),
    );

    final changes = _changes(files, merged);
    if (changes.isEmpty) return merged;

    trace?.call('commit');
    final commit = await repo.commit(
      parent: head,
      changes: changes,
      message: describe(remote, merged),
    );
    await folder.replace(
      (now, was) =>
          (now, Base(files: was.files, commit: was.commit, pushing: commit)),
    );
    trace?.call('move');
    if (!await repo.move(commit)) {
      await folder.replace(
        (now, was) => (now, Base(files: was.files, commit: was.commit)),
      );
      return null;
    }
    trace?.call('moved');
    return folder.replace(
      (now, _) => (now, Base(files: merged.files, commit: commit)),
    );
  }

  Future<Map<String, List<int>>> _download(
    Map<String, String> shas,
    Base base,
  ) async {
    final known = {
      for (final bytes in base.files.values) blobSha(bytes): bytes,
    };
    return {
      for (final MapEntry(key: path, value: sha) in shas.entries)
        if (Library.isYearFile(path)) path: known[sha] ?? await repo.blob(sha),
    };
  }

  /// What a commit has to change to turn [files] into [library].
  static Map<String, Uint8List?> _changes(
    Map<String, List<int>> files,
    Library library,
  ) => {
    for (final MapEntry(key: path, value: bytes) in library.files.entries)
      if (!sameBytes(files[path] ?? const [], bytes)) path: bytes,
    for (final path in files.keys)
      if (!library.files.containsKey(path) && files[path]!.isNotEmpty)
        path: null,
  };
}

/// A commit message such as `Save JSON Lines` or `Update 14 links`.
String describe(Library before, Library after) {
  final added = [
    for (final link in after.links.values)
      if (!before.links.containsKey(link.id)) link,
  ];
  final gone = [
    for (final link in before.links.values)
      if (!after.links.containsKey(link.id)) link,
  ];
  final edited = [
    for (final link in after.links.values)
      if (before.links[link.id] case final was? when was != link) link,
  ];
  return switch ((added, edited, gone)) {
    ([], [], []) => 'Tidy up',
    ([final one], [], []) => 'Save ${_subject(one)}',
    ([], [final one], []) => 'Edit ${_subject(one)}',
    ([], [], [final one]) => 'Delete ${_subject(one)}',
    _ => 'Update ${added.length + edited.length + gone.length} links',
  };
}

/// Titles come from web pages. On one line, cut short, and with nothing GitHub
/// would act on: no mentions, issue numbers or "[skip ci]".
String _subject(Link link) {
  var title = link.title
      .replaceAll(RegExp(r'[\x00-\x20\x7f\u2028\u2029]+'), ' ')
      .replaceAll(RegExp(r'[\[\]]'), '')
      .trim();
  if (title.runes.length > 60) {
    title = '${String.fromCharCodes(title.runes.take(59)).trimRight()}…';
  }
  return title.replaceAllMapped(
    RegExp(r'[@#](?=\w)|(?<=\bGH)-(?=\d)', caseSensitive: false),
    (match) => '${match[0]}\u200b',
  );
}
