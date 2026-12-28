import 'dart:math';

import 'library.dart';
import 'link.dart';
import 'web_address.dart';

/// Joins what this device has ([current]) with what GitHub has ([remote]),
/// using what they last agreed on ([base]). See "Merge rules" in docs/DATA.md.
///
/// Swapping current and remote gives the same result, so it does not matter
/// which of two devices syncs first.
Library merge({
  required Library base,
  required Library current,
  required Library remote,
}) {
  final links = <String, Link>{};
  for (final id in {...current.links.keys, ...remote.links.keys}) {
    final was = base.links[id], a = current.links[id], b = remote.links[id];
    if (a != null && b != null) {
      links[id] = mergeLink(was, a, b);
    } else {
      // Missing on one side: deleted there, unless it was never known. An edit
      // on the other side beats the delete.
      final left = (a ?? b)!;
      if (was == null || was != left) links[id] = left;
    }
  }

  final damaged = <Spot, List<String>>{};
  for (final spot in {...current.damaged.keys, ...remote.damaged.keys}) {
    final lines = _mergeLines(
      base.damaged[spot] ?? const [],
      current.damaged[spot] ?? const [],
      remote.damaged[spot] ?? const [],
    );
    if (lines.isNotEmpty) damaged[spot] = lines;
  }
  return Library(links: _joinSameLinks(links), damaged: damaged);
}

/// Joins two versions of one link. [base] is null when both sides added it.
Link mergeLink(Link? base, Link a, Link b) {
  if (a == b || b == base) return a;
  if (a == base) return b;

  final byTime = a.updated.compareTo(b.updated);
  T pick<T>(T? was, T ours, T theirs, String Function(T) text) {
    if (ours == theirs || theirs == was) return ours;
    if (ours == was) return theirs;
    final order = byTime != 0 ? byTime : text(ours).compareTo(text(theirs));
    return order >= 0 ? ours : theirs;
  }

  final (description, from) = pick(
    base == null ? null : (base.description, base.descriptionFrom),
    (a.description, a.descriptionFrom),
    (b.description, b.descriptionFrom),
    (value) => '${value.$1}\n${value.$2.name}',
  );
  return Link(
    id: a.id,
    url: pick(base?.url, a.url, b.url, (v) => v),
    title: pick(base?.title, a.title, b.title, (v) => v),
    description: description,
    descriptionFrom: from,
    tags: _mergeTags(base?.tags ?? const [], a.tags, b.tags),
    added: pick(base?.added, a.added, b.added, stamp),
    updated: byTime >= 0 ? a.updated : b.updated,
    extra: _mergeExtra(base?.extra ?? const {}, a.extra, b.extra, pick),
  );
}

Set<String> _mergeTags(List<String> base, List<String> a, List<String> b) => {
  for (final tag in {...a, ...b})
    if ((a.contains(tag) && b.contains(tag)) || !base.contains(tag)) tag,
};

Map<String, String> _mergeExtra(
  Map<String, String> base,
  Map<String, String> a,
  Map<String, String> b,
  String? Function(String?, String?, String?, String Function(String?)) pick,
) {
  final sameOrder = a.keys.join('\n') == b.keys.join('\n');
  final keys = sameOrder
      ? a.keys
      : {
          ...base.keys,
          ...({...a.keys, ...b.keys}.toList()..sort()),
        };
  return Map.unmodifiable({
    for (final key in keys)
      key: ?pick(base[key], a[key], b[key], (v) => v ?? ""),
  });
}

/// A run of damaged lines is merged as a unit, because it may be one link that
/// something split across lines. The order inside it never changes.
List<String> _mergeLines(List<String> base, List<String> a, List<String> b) {
  final was = base.join('\n'), ours = a.join('\n'), theirs = b.join('\n');
  if (ours == theirs || theirs == was) return a;
  if (ours == was) return b;
  final (first, second) = ours.compareTo(theirs) <= 0 ? (a, b) : (b, a);
  return [...first, ...second.where((line) => !first.contains(line))];
}

/// Two devices can save the same address before they sync. Keep the older id,
/// all the tags, and the title and description that were changed last.
Map<String, Link> _joinSameLinks(Map<String, Link> links) {
  final kept = <String, Link>{};
  for (final id in links.keys.toList()..sort()) {
    final link = links[id]!;
    final key = sameLinkKey(link.url);
    final older = kept[key];
    kept[key] = older == null ? link : _joinTwo(older, link);
  }
  return {for (final link in kept.values) link.id: link};
}

Link _joinTwo(Link older, Link newer) {
  final byTime = older.updated.compareTo(newer.updated);
  String textOf(Link link) =>
      '${link.title}\n${link.description}\n${link.descriptionFrom.name}';
  final order = byTime != 0 ? byTime : textOf(older).compareTo(textOf(newer));
  final latest = order >= 0 ? older : newer;
  return older.copyWith(
    title: latest.title,
    description: latest.description,
    descriptionFrom: latest.descriptionFrom,
    tags: {...older.tags, ...newer.tags},
    updated: DateTime.fromMillisecondsSinceEpoch(
      max(
        older.updated.millisecondsSinceEpoch,
        newer.updated.millisecondsSinceEpoch,
      ),
      isUtc: true,
    ),
    extra: {...newer.extra, ...older.extra},
  );
}
