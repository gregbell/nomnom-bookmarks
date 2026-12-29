import 'dart:convert';
import 'dart:io';

import 'package:charset/charset.dart';
import 'package:nomnom_core/core.dart';
import 'package:test/test.dart';

void main() {
  Page readText(String text) => readPage(utf8.encode(text));

  group('reading a page', () {
    test('og tags win, entities are decoded, spaces collapse', () {
      final page = readText('''
        <html><head><title>Plain &amp; simple | Site</title>
        <meta property="og:title" content="Tom &amp;\n   Jerry&#39;s">
        <meta name="description" content="From the page">
        <meta property="og:description" content="  For   sharing ">
        </head><body>Hi</body></html>''');
      expect(page.title, "Tom & Jerry's");
      expect(page.description, 'For sharing');
    });

    test('falls back to title and description', () {
      final page = readText(
        '<title>\n A\tpage </title><meta name=Description content=Words>'
        '<meta property="og:title" content=" ">',
      );
      expect((page.title, page.description), ('A page', 'Words'));
    });

    test('nothing to read', () {
      expect(readText('').title, isNull);
      expect(readText('<p>hi').description, isNull);
      final svg = readText('<body><svg><title>Icon</title></svg></body>');
      expect(svg.title, isNull);
    });

    test('main text leaves out menus, scripts and hidden parts', () {
      final words = 'Good words in a row. ' * 20;
      final page = readText(
        '''
        <body><nav>Home About</nav><header>Logo</header><script>evil()</script>
        <main><h1>Big <em>news</em></h1><p>$words</p>
        <p hidden>secret</p><style>p{}</style></main><footer>©</footer></body>''',
      );
      expect(page.text, startsWith('Big news\nGood words'));
      for (final no in ['Home', 'Logo', 'evil', 'secret', 'p{}', '©']) {
        expect(page.text, isNot(contains(no)));
      }
    });

    test('a small page that wants gigabytes is read up to a point', () {
      final open = [for (var i = 0; i < 3000; i++) '<b a$i>'].join();
      final clock = Stopwatch()..start();
      for (final bomb in [open + '<p>x' * 6000, '<div>' * 20000]) {
        expect(readText('<title>Hello</title>$bomb').title, 'Hello');
      }
      expect(clock.elapsed, lessThan(const Duration(seconds: 8)));
    });

    test('very long titles are cut', () {
      expect(readText('<title>${'x' * 5000}').title!.length, 300);
    });
  });

  group('charsets', () {
    test('from the server, the page, or a guess', () {
      const text = '<title>Café “quoted”</title>';
      expect(readPage(utf8.encode(text)).title, 'Café “quoted”');
      expect(readPage(windows1252.encode(text)).title, 'Café “quoted”');
      expect(
        readPage(windows1252.encode(text), 'ISO-8859-1').title,
        'Café “quoted”',
      );
      expect(
        readPage([
          0xFF,
          0xFE,
          for (final c in text.codeUnits) ...[c & 255, c >> 8],
        ]).title,
        'Café “quoted”',
      );
    });

    test('Japanese, Chinese and Russian', () {
      Page read(Encoding encoding, String name, String title) => readPage(
        encoding.encode('<meta charset="$name"><title>$title</title>'),
      );
      expect(read(shiftJis, 'Shift_JIS', '日本語のページ').title, '日本語のページ');
      expect(read(eucJp, 'euc-jp', '日本語').title, '日本語');
      expect(read(gbk, 'gb2312', '中文网页').title, '中文网页');
      expect(read(windows1251, 'windows-1251', 'Привет').title, 'Привет');
    });

    test('a charset we cannot read gives no title, not a wrong one', () {
      expect(
        () => readPage([0xC7, 0xD1, 0xB1, 0xB9], 'euc-kr'),
        throwsFormatException,
      );
    });

    test('an unknown charset is not the end', () {
      expect(readPage(utf8.encode('<title>é</title>'), 'x-made-up').title, 'é');
    });

    test('a character cut in half at the size limit', () {
      final bytes = utf8.encode('<title>é</title>日本');
      expect(readPage(bytes.sublist(0, bytes.length - 1)).title, 'é');
    });
  });

  group('fetching', () {
    late HttpServer site;
    late String at;
    late void Function(HttpRequest) answer;
    final open = PageFetcher(allowed: (_) => true);

    setUp(() async {
      site = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      at = 'http://127.0.0.1:${site.port}';
      site.listen((request) => answer(request));
    });
    tearDown(() => site.close(force: true));

    void html(HttpRequest r, String text) => r.response
      ..headers.contentType = ContentType.html
      ..write(text)
      ..close();

    test('follows five redirects but not six', () async {
      answer = (r) {
        final left = int.parse(r.uri.pathSegments.last);
        if (left == 0) return html(r, '<title>There</title>');
        r.response
          ..statusCode = 302
          ..headers.set('Location', '/${left - 1}')
          ..close();
      };
      expect((await open.fetch('$at/5')).title, 'There');
      await expectLater(open.fetch('$at/6'), throwsA(isA<PageProblem>()));
    });

    test('stops after 1 MB, even when there is more', () async {
      answer = (r) async {
        r.response.headers.contentType = ContentType.html;
        r.response.write('<title>Long</title>');
        try {
          for (var i = 0; i < 64; i++) {
            r.response.write('x' * 65536);
            await r.response.flush();
          }
        } catch (_) {}
      };
      final page = await open.fetch(at);
      expect(page.title, 'Long');
      expect(page.text.length, lessThanOrEqualTo(PageFetcher.maxBytes));
    });

    test('gives up on a slow page', () async {
      answer = (_) {};
      final hasty = PageFetcher(
        allowed: (_) => true,
        timeLimit: const Duration(milliseconds: 200),
      );
      await expectLater(hasty.fetch(at), throwsA(isA<PageProblem>()));
    });

    test(
      'errors, other files and dead sites are problems, not crashes',
      () async {
        answer = (r) => r.response
          ..statusCode = 404
          ..close();
        await expectLater(open.fetch(at), throwsA(isA<PageProblem>()));
        answer = (r) => r.response
          ..headers.contentType = ContentType('application', 'pdf')
          ..write('%PDF')
          ..close();
        await expectLater(open.fetch(at), throwsA(isA<PageProblem>()));
        await expectLater(
          open.fetch('http://no-such-name.invalid/'),
          throwsA(isA<PageProblem>()),
        );
      },
    );

    test('never touches this device or the local network', () async {
      var reached = 0;
      answer = (r) {
        reached++;
        html(r, '<title>Router</title>');
      };
      final real = PageFetcher();
      for (final host in [
        '127.0.0.1',
        'localhost',
        '127.1',
        '[::1]',
        '0.0.0.0',
        '[::ffff:127.0.0.1]',
        'x.localhost',
        'printer.local',
      ]) {
        await expectLater(
          real.fetch('http://$host:${site.port}/'),
          throwsA(isA<PageProblem>()),
          reason: host,
        );
      }
      expect(reached, 0);
    });

    test('checks again after a redirect', () async {
      var reached = 0;
      answer = (r) {
        if (r.uri.path == '/inside') reached++;
        r.response
          ..statusCode = 302
          ..headers.set('Location', 'http://127.0.0.2:${site.port}/inside')
          ..close();
      };
      // Only the first address counts as public here.
      final first = PageFetcher(allowed: (a) => a.address == '127.0.0.1');
      await expectLater(first.fetch(at), throwsA(isA<PageProblem>()));
      expect(reached, 0);
      answer = (r) => r.response
        ..statusCode = 302
        ..headers.set('Location', 'file:///etc/passwd')
        ..close();
      await expectLater(open.fetch(at), throwsA(isA<PageProblem>()));
    });
  });

  test('which addresses are public', () {
    for (final yes in [
      '1.1.1.1',
      '93.184.216.34',
      '172.15.0.1',
      '172.32.0.1',
      '100.63.0.1',
      '192.169.0.1',
      '2606:4700::1111',
      '64:ff9b::101:101',
      '::ffff:8.8.8.8',
    ]) {
      expect(isPublic(InternetAddress(yes)), isTrue, reason: yes);
    }
    for (final no in [
      '0.0.0.0', '10.1.2.3', '100.64.0.1', '127.0.0.1', '169.254.169.254', //
      '172.16.0.1', '172.31.255.255', '192.168.1.1', '198.18.0.1', '224.0.0.1',
      '255.255.255.255',
      '::',
      '::1',
      'fe80::1',
      'fc00::1',
      'fd12::1',
      'ff02::1',
      '::ffff:10.0.0.1',
      '64:ff9b::a00:1',
      '2002:7f00:1::',
      '2001:db8::1',
      '2001::1',
    ]) {
      expect(isPublic(InternetAddress(no)), isFalse, reason: no);
    }
  });
}
