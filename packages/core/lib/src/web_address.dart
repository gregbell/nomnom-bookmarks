/// Text rules for web addresses. These work on the text itself, not through
/// [Uri], because Uri rewrites parts the user should get back unchanged.
library;

// Browsers read a backslash as a slash, so the host ends there too.
final _parts = RegExp(
  r'^([a-zA-Z][a-zA-Z0-9+.-]*)://([^/?#\\]*)([^?#]*)(\?[^#]*)?(#.*)?$',
  dotAll: true,
);

/// Turns what someone typed or pasted into an http(s) address, or null.
String? cleanAddress(String input) {
  var text = input.trim();
  if (text.isEmpty || text.contains(RegExp(r'[\s\x00-\x1f]'))) return null;
  if (!text.contains('://')) {
    // "example.com/page", but not "mailto:me" or a single word.
    if (!RegExp(r'^[^/?#:@]+\.[^/?#:@.]+(:\d+)?([/?#]|$)').hasMatch(text)) {
      return null;
    }
    text = 'https://$text';
  }
  final match = _parts.firstMatch(text);
  if (match == null) return null;
  final scheme = match[1]!.toLowerCase();
  if (scheme != 'http' && scheme != 'https') return null;
  if (hostOf(text).isEmpty || Uri.tryParse(text) == null) return null;
  return stripTracking(text);
}

/// The words after the `?` of a link that another program opened. Empty when they
/// are not written the way they should be.
Map<String, String> wordsOf(Uri link) {
  try {
    return link.queryParameters;
  } on FormatException {
    return const {};
  } on ArgumentError {
    return const {};
  }
}

/// Finds the first web address in shared text such as "Look at this https://…".
String? addressIn(String text) {
  final whole = cleanAddress(text);
  if (whole != null) return whole;
  for (final match in RegExp(
    r'https?://[^\s<>"]+',
    caseSensitive: false,
  ).allMatches(text)) {
    final found = cleanAddress(
      match[0]!.replaceFirst(RegExp(r'[.,;:!?)\]]+$'), ''),
    );
    if (found != null) return found;
  }
  return null;
}

/// Removes `utm_*`, `fbclid` and `gclid`, and leaves everything else alone.
String stripTracking(String url) {
  final match = _parts.firstMatch(url);
  final query = match?[4];
  if (match == null || query == null || query.length < 2) return url;
  final kept = query.substring(1).split('&').where((pair) {
    final name = pair.split('=').first.toLowerCase();
    return !(name.startsWith('utm_') || name == 'fbclid' || name == 'gclid');
  }).toList();
  if (kept.length == query.split('&').length) return url;
  final start = url.substring(
    0,
    url.length - query.length - (match[5] ?? '').length,
  );
  return '$start${kept.isEmpty ? '' : '?${kept.join('&')}'}${match[5] ?? ''}';
}

/// Two addresses with the same key are the same link. Only for comparing.
String sameLinkKey(String url) {
  final match = _parts.firstMatch(url.trim());
  if (match == null) return url.trim();
  var scheme = match[1]!.toLowerCase();
  var authority = match[2]!;
  final at = authority.lastIndexOf('@') + 1;
  authority =
      authority.substring(0, at) + authority.substring(at).toLowerCase();
  if (scheme == 'http' || scheme == 'https') {
    authority = authority.replaceFirst(
      RegExp(scheme == 'http' ? r':(80)?$' : r':(443)?$'),
      '',
    );
    scheme = 'http(s)';
  }
  final query = match[4] ?? '';
  final path = match[3] == '/' ? '' : match[3]!;
  final fragment = match[5] ?? '';
  final keep = fragment.startsWith('#!') || fragment.startsWith('#/');
  return '$scheme://$authority$path$query${keep ? fragment : ''}';
}

/// The host as people read it: no scheme, sign-in, port or "www.".
String hostOf(String url) {
  final match = _parts.firstMatch(url.trim());
  if (match == null) return url;
  final authority = match[2]!;
  return authority
      .substring(authority.lastIndexOf('@') + 1)
      .replaceFirst(RegExp(r':\d*$'), '')
      .toLowerCase()
      .replaceFirst(RegExp(r'^www\.'), '');
}
