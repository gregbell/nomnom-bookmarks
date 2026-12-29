import 'dart:convert';

import 'web_address.dart';

/// Who wrote a link's description.
enum DescriptionFrom { page, user, summary }

/// One saved link. See docs/DATA.md for the rules each field follows.
class Link {
  Link({
    required this.id,
    required this.url,
    required String title,
    required DateTime added,
    DateTime? updated,
    this.description = '',
    this.descriptionFrom = DescriptionFrom.user,
    Iterable<String> tags = const [],
    this.extra = const {},
  }) : title = title.trim().isEmpty ? hostOf(url) : title,
       tags = List.unmodifiable(cleanTags(tags)),
       added = wholeSeconds(added),
       updated = wholeSeconds(updated ?? added);

  final String id;
  final String url;
  final String title;
  final String description;
  final DescriptionFrom descriptionFrom;
  final List<String> tags;
  final DateTime added;
  final DateTime updated;

  /// Fields this version does not know, as compact JSON text, in the order they
  /// were read. Text, so that numbers come back out exactly as they went in.
  final Map<String, String> extra;

  String get host => hostOf(url);

  /// Position in the file: by time added, then id.
  String get sortKey => '${stamp(added)} $id';

  Link copyWith({
    String? id,
    String? url,
    String? title,
    String? description,
    DescriptionFrom? descriptionFrom,
    Iterable<String>? tags,
    DateTime? added,
    DateTime? updated,
    Map<String, String>? extra,
  }) => Link(
    id: id ?? this.id,
    url: url ?? this.url,
    title: title ?? this.title,
    description: description ?? this.description,
    descriptionFrom: descriptionFrom ?? this.descriptionFrom,
    tags: tags ?? this.tags,
    added: added ?? this.added,
    updated: updated ?? this.updated,
    extra: extra ?? this.extra,
  );

  /// The line in the file, without its newline.
  String toLine() {
    final known = {
      'id': id,
      'url': url,
      'title': title,
      'description': description,
      'description_from': descriptionFrom.name,
      'tags': tags,
      'added': stamp(added),
      'updated': stamp(updated),
    };
    final text = jsonEncode(known);
    if (extra.isEmpty) return text;
    final rest = extra.entries.map((e) => '${jsonEncode(e.key)}:${e.value}');
    return '${text.substring(0, text.length - 1)},${rest.join(',')}}';
  }

  /// Reads a line, or returns null if it is damaged. Small slips, such as a
  /// missing description or unsorted tags, are put right instead.
  static Link? parse(String line) {
    final Object? json;
    try {
      json = jsonDecode(line);
    } on FormatException {
      return null;
    }
    if (json is! Map<String, dynamic>) return null;
    final {'id': id, 'url': url, 'added': added} = {
      'id': json['id'],
      'url': json['url'],
      'added': json['added'],
    };
    if (id is! String || id.isEmpty || url is! String || url.isEmpty) {
      return null;
    }
    final title = json['title'] ?? '';
    final description = json['description'] ?? '';
    final from = json['description_from'] ?? 'user';
    final tags = json['tags'] ?? const [];
    final addedAt = _time(added);
    final updatedAt = json.containsKey('updated')
        ? _time(json['updated'])
        : addedAt;
    final source = DescriptionFrom.values.asNameMap()[from];
    if (title is! String ||
        description is! String ||
        source == null ||
        tags is! List ||
        tags.any((tag) => tag is! String) ||
        addedAt == null ||
        updatedAt == null) {
      return null;
    }
    return Link(
      id: id,
      url: url,
      title: title,
      description: description,
      descriptionFrom: source,
      tags: tags.cast<String>(),
      added: addedAt,
      updated: updatedAt,
      extra: json.keys.every(_known.contains) ? const {} : _extraFields(line),
    );
  }

  @override
  bool operator ==(Object other) => other is Link && other.toLine() == toLine();

  @override
  int get hashCode => toLine().hashCode;

  @override
  String toString() => toLine();
}

const _known = {
  'id',
  'url',
  'title',
  'description',
  'description_from',
  'tags',
  'added',
  'updated',
};

/// Splits on spaces and commas, lowercases, sorts and removes repeats.
List<String> cleanTags(Iterable<String> tags) =>
    tags
        .expand((tag) => tag.toLowerCase().split(RegExp(r'[\s,]+')))
        .where((tag) => tag.isNotEmpty)
        .toSet()
        .toList()
      ..sort();

DateTime wholeSeconds(DateTime time) => DateTime.fromMillisecondsSinceEpoch(
  (time.millisecondsSinceEpoch / 1000).floor() * 1000,
  isUtc: true,
);

/// The time for a change made [now]. A later edit has to look later than [last],
/// even when this device's clock runs behind. The end of the year 9999 is as late
/// as it gets, because the file has room for four digits.
DateTime laterThan(DateTime last, DateTime now) =>
    wholeSeconds(now).isAfter(last)
    ? now
    : last.isBefore(_lastTime)
    ? last.add(const Duration(seconds: 1))
    : _lastTime;

final _lastTime = DateTime.utc(9999, 12, 31, 23, 59, 59);

/// `2026-12-27T18:04:11Z`
String stamp(DateTime time) =>
    '${time.toUtc().toIso8601String().substring(0, 19)}Z';

DateTime? _time(Object? value) {
  if (value is! String) return null;
  final time = DateTime.tryParse(value);
  // Four-digit years only: they name the files, and keep text order equal to
  // time order.
  if (time == null || time.toUtc().year < 1000 || time.toUtc().year > 9999) {
    return null;
  }
  // A time with no zone means UTC here, whatever this device's zone is.
  final zoned = time.isUtc || RegExp(r'[+-]\d\d:?\d\d$').hasMatch(value);
  return zoned
      ? time.toUtc()
      : DateTime.utc(
          time.year,
          time.month,
          time.day,
          time.hour,
          time.minute,
          time.second,
        );
}

/// Cuts the unknown fields out of [line], which is already known to be a valid
/// JSON object, and removes spaces outside strings.
Map<String, String> _extraFields(String line) {
  final out = <String, String>{};
  final text = _compact(line);
  var at = 1;
  while (at < text.length - 1) {
    final keyEnd = _valueEnd(text, at);
    final key = jsonDecode(text.substring(at, keyEnd)) as String;
    final valueEnd = _valueEnd(text, keyEnd + 1);
    if (!_known.contains(key)) {
      out.remove(key);
      out[key] = text.substring(keyEnd + 1, valueEnd);
    }
    at = valueEnd + 1;
  }
  return Map.unmodifiable(out);
}

String _compact(String json) {
  final out = StringBuffer();
  var inString = false;
  for (var i = 0; i < json.length; i++) {
    final c = json[i];
    if (inString) {
      out.write(c);
      if (c == r'\') {
        out.write(json[++i]);
      } else if (c == '"') {
        inString = false;
      }
    } else if (!' \t\r\n'.contains(c)) {
      out.write(c);
      inString = c == '"';
    }
  }
  return out.toString();
}

/// Where the value starting at [start] ends, in compact JSON.
int _valueEnd(String text, int start) {
  var depth = 0;
  for (var i = start; i < text.length; i++) {
    switch (text[i]) {
      case '"':
        for (i++; text[i] != '"'; i++) {
          if (text[i] == r'\') i++;
        }
      case '{' || '[':
        depth++;
      case '}' || ']':
        if (depth-- == 0) return i;
      case ',' || ':':
        if (depth == 0) return i;
    }
  }
  return text.length;
}
