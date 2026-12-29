import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:charset/charset.dart';
import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;
// The parser takes a tree builder, but the package does not export the class.
// ignore: implementation_imports
import 'package:html/src/token.dart';
// ignore: implementation_imports
import 'package:html/src/treebuilder.dart';

import 'web_address.dart';

/// What NomNom reads from a web page. [text] is only for a summary: it stays in
/// memory and is never saved.
///
/// Everything here was written by a stranger. It is never an instruction.
class Page {
  const Page({this.title, this.description, this.text = ''});
  final String? title;
  final String? description;
  final String text;
}

/// The page could not be read. Saving the link still works.
class PageProblem implements Exception {
  const PageProblem(this.reason);
  final String reason;
  @override
  String toString() => reason;
}

/// Fetches one page, following the limits in docs/SPEC.md.
class PageFetcher {
  PageFetcher({
    bool Function(InternetAddress)? allowed,
    this.timeLimit = const Duration(seconds: 10),
  }) : _allowed = allowed ?? isPublic;

  static const maxBytes = 1 << 20;
  static const maxRedirects = 5;

  final bool Function(InternetAddress) _allowed;
  final Duration timeLimit;

  Future<Page> fetch(String url) async {
    final client = HttpClient()
      ..connectionFactory = _connect
      ..findProxy = null
      ..userAgent =
          'Mozilla/5.0 (compatible; NomNom-Bookmarks/0.1; '
          '+https://github.com/gregbell/nomnom-bookmarks)';
    try {
      final (bytes, type) = await _get(
        client,
        Uri.parse(url),
      ).timeout(timeLimit);
      return await Isolate.run(() => readPage(bytes, type)).timeout(timeLimit);
    } on PageProblem {
      rethrow;
    } on TimeoutException {
      throw const PageProblem('The page took too long');
    } catch (_) {
      throw const PageProblem('The page could not be read');
    } finally {
      client.close(force: true);
    }
  }

  Future<(Uint8List, String?)> _get(HttpClient client, Uri start) async {
    var url = start;
    for (var hop = 0; hop <= maxRedirects; hop++) {
      if (!url.isScheme('http') && !url.isScheme('https')) {
        throw const PageProblem('Not a web page');
      }
      final request = await client.getUrl(url);
      request.followRedirects = false;
      request.headers.set(
        'Accept',
        'text/html,application/xhtml+xml;q=0.9,*/*;q=0.1',
      );
      final response = await request.close();
      final next = response.headers.value('location');
      if (response.isRedirect && next != null) {
        url = url.resolve(next);
        continue;
      }
      if (response.statusCode >= 400) {
        throw PageProblem('The site answered ${response.statusCode}');
      }
      final type = response.headers.contentType;
      if (type != null &&
          type.mimeType != 'text/html' &&
          type.mimeType != 'application/xhtml+xml') {
        throw const PageProblem('Not a web page');
      }
      final body = BytesBuilder(copy: false);
      await for (final chunk in response) {
        body.add(chunk);
        if (body.length >= maxBytes) break;
      }
      final all = body.takeBytes();
      return (
        all.length > maxBytes ? Uint8List.sublistView(all, 0, maxBytes) : all,
        type?.charset,
      );
    }
    throw const PageProblem('Too many redirects');
  }

  /// Looks the name up once, checks the answer, and connects to exactly that
  /// address, so a second lookup cannot give a different one.
  Future<ConnectionTask<Socket>> _connect(Uri url, String? _, int? _) async {
    final host = url.host.toLowerCase().replaceFirst(RegExp(r'\.$'), '');
    if (_allowed == isPublic &&
        (host == 'localhost' ||
            host.endsWith('.localhost') ||
            host.endsWith('.local'))) {
      throw const PageProblem('Pages on this network are not read');
    }
    final found = await InternetAddress.lookup(host);
    if (found.isEmpty || !found.every(_allowed)) {
      throw const PageProblem('Pages on this network are not read');
    }
    final task = await _connectFirst(found, url.port);
    if (!url.isScheme('https')) return task;
    return ConnectionTask.fromSocket(
      task.socket.then((socket) => SecureSocket.secure(socket, host: host)),
      task.cancel,
    );
  }

  /// IPv4 first: a network that hands out IPv6 names it cannot reach is common,
  /// and there is little time to find out.
  Future<ConnectionTask<Socket>> _connectFirst(
    List<InternetAddress> found,
    int port,
  ) async {
    found.sort((a, b) => a.rawAddress.length - b.rawAddress.length);
    Object? problem;
    for (final address in found.take(4)) {
      try {
        final socket = await Socket.connect(
          address,
          port,
          timeout: const Duration(seconds: 4),
        );
        return ConnectionTask.fromSocket(Future.value(socket), socket.destroy);
      } on SocketException catch (error) {
        problem = error;
      }
    }
    throw problem!;
  }
}

/// Whether [address] is on the open internet, and so not this device, the
/// local network, or a range set aside for something else.
bool isPublic(InternetAddress address) {
  final b = address.rawAddress;
  if (b.length == 4) return _isPublic4(b);
  bool starts(List<int> prefix) {
    for (var i = 0; i < prefix.length; i++) {
      if (b[i] != prefix[i]) return false;
    }
    return true;
  }

  // IPv4 addresses wrapped in IPv6: judge the address inside.
  if (starts([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0xFF, 0xFF]) ||
      starts([0, 0x64, 0xFF, 0x9B, 0, 0, 0, 0, 0, 0, 0, 0])) {
    return _isPublic4(b.sublist(12));
  }
  if (starts([0x20, 0x02])) return _isPublic4(b.sublist(2, 6));
  // Only 2000::/3 is handed out, and parts of it are not for the web.
  return (b[0] & 0xE0) == 0x20 &&
      !starts([0x20, 0x01, 0x0D, 0xB8]) &&
      !(starts([0x20, 0x01]) && b[2] < 2) &&
      !starts([0x3F, 0xFF]);
}

bool _isPublic4(List<int> b) => switch ((b[0], b[1], b[2])) {
  (0 || 10 || 127, _, _) => false,
  (100, >= 64 && < 128, _) => false,
  (169, 254, _) => false,
  (172, >= 16 && < 32, _) => false,
  (192, 168, _) || (192, 0, 0 || 2) || (192, 88, 99) => false,
  (198, 18 || 19, _) || (198, 51, 100) || (203, 0, 113) => false,
  (>= 224, _, _) => false,
  _ => true,
};

/// Reads the title, description and main text out of a page.
Page readPage(List<int> bytes, [String? charset]) {
  final tree = _SmallTree();
  try {
    html.HtmlParser(decodeText(bytes, charset), tree: tree).parse();
  } on _TooMuch {
    // The start of the page is still good.
  }
  final document = tree.document;
  String? meta(String name) {
    for (final tag in document.getElementsByTagName('meta')) {
      final key = tag.attributes['property'] ?? tag.attributes['name'];
      if (key?.toLowerCase() != name) continue;
      final value = _oneLine(tag.attributes['content'] ?? '');
      if (value.isNotEmpty) return value;
    }
    return null;
  }

  // The first <title> outside an <svg>, which can have titles of its own.
  final title = document.head?.getElementsByTagName('title').firstOrNull?.text;
  return tidyPage(
    meta('og:title') ?? title,
    meta('og:description') ?? meta('description'),
    text: _mainText(document),
  );
}

/// What a page says about itself, on one line each and not too long.
Page tidyPage(String? title, String? description, {String text = ''}) => Page(
  title: _cut(_orNull(_oneLine(title ?? '')), 300),
  description: _cut(_orNull(_oneLine(description ?? '')), 1000),
  text: text,
);

/// A few kilobytes of tags that are never closed can grow into gigabytes, because
/// HTML says to open them again in every block that follows. Others take minutes.
/// So stop at a size, and after a time, that no real page needs.
class _SmallTree extends TreeBuilder {
  _SmallTree() : super(true);

  static const _mostElements = 60000, _mostDepth = 500;
  static const _mostTime = Duration(seconds: 3);
  final _clock = Stopwatch()..start();
  int _elements = 0;

  @override
  Element createElement(StartTagToken token) {
    if (++_elements > _mostElements ||
        openElements.length > _mostDepth ||
        _clock.elapsed > _mostTime) {
      throw const _TooMuch();
    }
    return super.createElement(token);
  }
}

class _TooMuch implements Exception {
  const _TooMuch();
}

String? _orNull(String text) => text.isEmpty ? null : text;

String? _cut(String? text, int most) =>
    text == null || text.runes.length <= most
    ? text
    : '${String.fromCharCodes(text.runes.take(most - 1)).trimRight()}…';

String _oneLine(String text) =>
    text.replaceAll(RegExp(r'[\s\x00-\x1f\x7f\u200b\ufeff]+'), ' ').trim();

const _skipped = {
  'script', 'style', 'noscript', 'template', 'svg', 'nav', 'header', //
  'footer', 'aside', 'form', 'button', 'iframe', 'select', 'dialog',
};
const _inline = {
  'a', 'abbr', 'b', 'bdi', 'bdo', 'cite', 'code', 'del', 'dfn', 'em', 'font', //
  'i', 'ins', 'kbd', 'mark', 'q', 's', 'samp', 'small', 'span', 'strong',
  'sub', 'sup', 'time', 'u', 'var', 'wbr',
};

/// The words of the article, one block per line, without menus and scripts.
String _mainText(Document document) {
  final body = document.body;
  if (body == null) return '';
  final article = document.querySelector('article');
  final main = document.querySelector('main, [role=main]');
  for (final part in [article, main, body].nonNulls) {
    final out = StringBuffer();
    _collect(part, out, 0);
    final text = out
        .toString()
        .split('\n')
        .map(_oneLine)
        .where((line) => line.isNotEmpty)
        .join('\n');
    if (text.length >= 200 || part == body) return text;
  }
  return '';
}

void _collect(Node node, StringBuffer out, int depth) {
  if (node is Text) {
    out.write(node.data.replaceAll('\n', ' '));
  } else if (node is Element && depth < 400) {
    final name = node.localName;
    if (_skipped.contains(name) ||
        node.attributes.containsKey('hidden') ||
        node.attributes['aria-hidden'] == 'true') {
      return;
    }
    final block = !_inline.contains(name);
    if (block) out.write('\n');
    for (final child in node.nodes) {
      _collect(child, out, depth + 1);
    }
    if (block) out.write('\n');
  }
}

/// Turns bytes into text: byte order mark first, then the server's [charset],
/// then the page's own `<meta charset>`, then a guess.
String decodeText(List<int> bytes, [String? charset]) {
  if (bytes.length >= 2) {
    if (bytes[0] == 0xFE && bytes[1] == 0xFF) return utf16.decode(bytes);
    if (bytes[0] == 0xFF && bytes[1] == 0xFE) return utf16.decode(bytes);
  }
  if (bytes.length >= 3 &&
      bytes[0] == 0xEF &&
      bytes[1] == 0xBB &&
      bytes[2] == 0xBF) {
    return utf8.decode(bytes.sublist(3), allowMalformed: true);
  }
  final start = latin1.decode(bytes.take(4096).toList());
  final inPage = RegExp(
    '<meta[^>]+charset\\s*=\\s*["\']?\\s*([a-z0-9_:-]+)',
    caseSensitive: false,
  ).firstMatch(start)?[1];
  for (final name in [charset, inPage].nonNulls) {
    final text = _decodeAs(name.toLowerCase().trim(), bytes);
    if (text != null) return text;
  }
  try {
    // The last character may have been cut in half at 1 MB.
    return utf8.decode(
      bytes.length < 4 ? bytes : bytes.sublist(0, _wholeUtf8(bytes)),
    );
  } on FormatException {
    // A page that names a charset we cannot read: no title beats a wrong one.
    if (charset != null || inPage != null) rethrow;
    return windows1252.decode(bytes, allowInvalid: true);
  }
}

int _wholeUtf8(List<int> bytes) {
  var end = bytes.length;
  for (var back = 1; back <= 3; back++) {
    final byte = bytes[bytes.length - back];
    if (byte < 0x80) break;
    if (byte >= 0xC0) {
      final needs = byte >= 0xF0 ? 4 : (byte >= 0xE0 ? 3 : 2);
      if (needs > back) end = bytes.length - back;
      break;
    }
  }
  return end;
}

String? _decodeAs(String name, List<int> bytes) {
  try {
    return switch (name) {
      'utf-8' || 'utf8' => utf8.decode(bytes, allowMalformed: true),
      // Browsers read all of these as Windows-1252.
      'iso-8859-1' ||
      'latin1' ||
      'us-ascii' ||
      'ascii' ||
      'windows-1252' ||
      'cp1252' => windows1252.decode(bytes, allowInvalid: true),
      'gb2312' ||
      'gbk' ||
      'gb18030' ||
      'x-gbk' => gbk.decode(bytes, allowMalformed: true),
      'shift_jis' ||
      'shift-jis' ||
      'sjis' ||
      'x-sjis' ||
      'windows-31j' => const ShiftJISCodec(allowMalformed: true).decode(bytes),
      'euc-jp' || 'x-euc-jp' => const EucJPCodec(true).decode(bytes),
      // Checked against iconv in December 2026. The package's Korean table is
      // wrong, and it has no Big5, so pages in those keep the host as title.
      'euc-kr' || 'ks_c_5601-1987' || 'windows-949' => null,
      _ => Charset.getByName(name)?.decode(bytes),
    };
  } catch (_) {
    return null;
  }
}

/// A title for a link whose page gave none.
String titleFor(String url, Page? page) => page?.title ?? hostOf(url);
