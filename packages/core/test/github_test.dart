import 'dart:io';

import 'package:nomnom_core/core.dart';
import 'package:nomnom_core/testing/fake_github.dart';
import 'package:test/test.dart';

void main() {
  late FakeGitHub hub;
  late GitHub github;
  setUp(() async {
    hub = await FakeGitHub.start();
    github = GitHub(token: () async => 'token', api: hub.url);
  });
  tearDown(() async {
    github.close();
    await hub.stop();
  });

  /// How long GitHub wants to be left alone, when it answers like this.
  Future<Duration> waitAfter(
    int status, {
    Object json = const {'message': 'No'},
    Map<String, String> headers = const {},
    Set<int> allow = const {},
  }) async {
    hub.instead = (_) => (status: status, json: json, headers: headers);
    try {
      await github.send('GET', '/user', allow: allow);
    } on TooManyRequests catch (problem) {
      return problem.until.difference(DateTime.now());
    }
    fail('It did not ask to wait');
  }

  Matcher about(int seconds) => isA<Duration>().having(
    (d) => d.inSeconds,
    'seconds',
    closeTo(seconds, 5),
  );

  group('GitHub asks to wait', () {
    test('with a number of seconds', () async {
      expect(await waitAfter(403, headers: {'Retry-After': '30'}), about(30));
      expect(await waitAfter(429), about(60));
    });

    test('only in words', () async {
      for (final words in [
        'You have exceeded a secondary rate limit. Please wait a few minutes.',
        'API rate limit exceeded for user ID 1.',
      ]) {
        expect(await waitAfter(403, json: {'message': words}), about(60));
      }
    });

    test('by its own clock, whatever this one says', () async {
      for (final wrong in const [Duration(hours: 1), Duration(hours: -1)]) {
        final theirs = DateTime.now().add(wrong);
        final end = theirs.add(const Duration(seconds: 90));
        final wait = await waitAfter(
          403,
          headers: {
            'Date': HttpDate.format(theirs),
            'X-RateLimit-Remaining': '0',
            'X-RateLimit-Reset': '${end.millisecondsSinceEpoch ~/ 1000}',
          },
        );
        expect(wait, about(90), reason: 'off by $wrong');
      }
    });

    test('until a moment that is over, which is never right now', () async {
      final past = DateTime.now().subtract(const Duration(minutes: 5));
      final wait = await waitAfter(
        403,
        headers: {
          'X-RateLimit-Remaining': '0',
          'X-RateLimit-Reset': '${past.millisecondsSinceEpoch ~/ 1000}',
        },
      );
      expect(wait, about(60));
    });

    test('also where that answer would be allowed otherwise', () async {
      final wait = await waitAfter(
        403,
        headers: {'Retry-After': '30'},
        allow: {403},
      );
      expect(wait, about(30));
    });
  });

  test('no access is still no access', () async {
    hub.instead = (_) => (
      status: 403,
      json: {'message': 'Resource not accessible by integration'},
      headers: {'X-RateLimit-Remaining': '4999'},
    );
    await expectLater(github.send('GET', '/user'), throwsA(isA<NoAccess>()));
    expect((await github.send('GET', '/user', allow: {403})).status, 403);
  });
}
