import 'package:nomnom_core/core.dart';
import 'package:test/test.dart';

void main() {
  void same(String a, String b) =>
      expect(sameLinkKey(a), sameLinkKey(b), reason: '$a and $b');
  void differ(String a, String b) =>
      expect(sameLinkKey(a), isNot(sameLinkKey(b)), reason: '$a and $b');

  test('same link', () {
    same('https://Example.COM', 'http://example.com/');
    same('https://example.com:443/a', 'http://example.com:80/a');
    same('https://example.com/a#part', 'https://example.com/a');
    same('HTTPS://example.com/a', 'https://example.com/a');
  });

  test('different links', () {
    differ('https://example.com/a', 'https://example.com/A');
    differ('https://example.com/a', 'https://example.com/a/');
    differ('https://example.com/a?b=1', 'https://example.com/a?b=2');
    differ('https://example.com/#!/a', 'https://example.com/#!/b');
    differ('https://example.com/#/a', 'https://example.com/');
    differ('https://example.com:8080/', 'https://example.com/');
    differ('https://www.example.com/', 'https://example.com/');
    differ('https://example.com:80/', 'http://example.com:80/');
  });

  test('only well-known tracking goes, and the rest is untouched', () {
    expect(
      stripTracking(
        'https://a.b/c?utm_source=x&id=%7e1&fbclid=2&B=+#frag?utm_a=1',
      ),
      'https://a.b/c?id=%7e1&B=+#frag?utm_a=1',
    );
    expect(stripTracking('https://a.b/?gclid=1#x'), 'https://a.b/#x');
    for (final url in [
      'https://a.b/c?ref=x&&y',
      'https://a.b/%E2%9C%93?',
      'https://a.b/utm_source=1',
    ]) {
      expect(stripTracking(url), url);
    }
  });

  test('what counts as an address', () {
    expect(cleanAddress(' example.com/page '), 'https://example.com/page');
    expect(cleanAddress('http://localhost:8080/x'), 'http://localhost:8080/x');
    for (final no in [
      '',
      'word',
      'two words.com',
      'javascript:alert(1)',
      'javascript://a.b/%0aalert(1)',
      'file:///etc/passwd',
      'mailto:me@example.com',
      'https://',
      'a.b\nc',
    ]) {
      expect(cleanAddress(no), isNull, reason: no);
    }
  });

  test('finds the address in shared text', () {
    expect(
      addressIn('Read this (https://a.b/c?utm_medium=share). Good!'),
      'https://a.b/c',
    );
    expect(addressIn('nothing here'), isNull);
  });

  test('host as people read it', () {
    expect(hostOf('https://me:pw@www.Example.com:81/x'), 'example.com');
    // The host that is shown is the one that opens.
    for (final (url, host) in [
      (r'https://evil.example\@google.com/', 'evil.example'),
      (r'https://evil.example\.google.com/', 'evil.example'),
      ('https://google.com@evil.example/', 'evil.example'),
      ('https://google.com%2F@evil.example/', 'evil.example'),
    ]) {
      expect(hostOf(url), host);
      expect(Uri.parse(cleanAddress(url)!).host, host);
    }
    expect(cleanAddress(r'https://\evil.example/'), isNull);
  });
}
