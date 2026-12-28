import 'link.dart';

/// Links under one heading, such as "Today".
typedef LinkGroup = ({String name, List<Link> links});

/// Splits links that are already sorted newest first.
List<LinkGroup> groupByDay(Iterable<Link> links, DateTime now) {
  final groups = <LinkGroup>[];
  for (final link in links) {
    final name = dayName(link.added, now);
    if (groups.isEmpty || groups.last.name != name) {
      groups.add((name: name, links: []));
    }
    groups.last.links.add(link);
  }
  return groups;
}

/// "Today", "Yesterday", "Earlier this month", "November" or "November 2025".
String dayName(DateTime added, DateTime now) {
  final a = added.toLocal(), n = now.toLocal();
  // Through UTC, because a day with a clock change does not have 24 hours.
  final days = DateTime.utc(
    n.year,
    n.month,
    n.day,
  ).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
  if (days <= 0) return 'Today';
  if (days == 1) return 'Yesterday';
  if (a.year == n.year && a.month == n.month) return 'Earlier this month';
  final month = _months[a.month - 1];
  return a.year == n.year ? month : '$month ${a.year}';
}

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', //
  'July', 'August', 'September', 'October', 'November', 'December',
];

/// The letter on a link's tile. "The Zen of Erlang" gets a Z.
String tileLetter(String title) {
  final text = title.replaceFirst(
    RegExp(r'^the\s+(?=\S)', caseSensitive: false),
    '',
  );
  for (final rune in text.runes) {
    final letter = String.fromCharCode(rune);
    if (RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(letter)) {
      return letter.toUpperCase();
    }
  }
  return '?';
}

String countLinks(int count) => count == 1 ? '1 link' : '$count links';
