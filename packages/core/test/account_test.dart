import 'dart:convert';
import 'dart:io';

import 'package:nomnom_core/core.dart';
import 'package:nomnom_core/testing/fake_github.dart';
import 'package:test/test.dart';

/// A keychain that is locked for a while: it can be read, but not written to.
class Stubborn extends MemoryStore {
  bool refuses = false;

  @override
  Future<void> write(String value) async {
    if (refuses) throw const KeyringProblem('locked');
    await super.write(value);
  }
}

void main() {
  late FakeGitHub hub;
  late Directory temp;
  late SignIn signIn;
  final accounts = <Account>[];

  setUp(() async {
    hub = await FakeGitHub.start();
    temp = Directory.systemTemp.createTempSync('nomnom-test-');
    signIn = SignIn(
      clientId: FakeGitHub.clientId,
      clientSecret: FakeGitHub.clientSecret,
      web: hub.url,
      api: hub.url,
    );
  });
  tearDown(() async {
    for (final account in accounts) {
      account.close();
    }
    accounts.clear();
    await hub.stop();
    await patiently(() => temp.deleteSync(recursive: true));
  });

  Account account([SecretStore? store]) {
    final made = Account(
      folder: Folder(temp),
      store: store ?? MemoryStore(),
      signIn: signIn,
    );
    accounts.add(made);
    return made;
  }

  /// Plays the browser: opens the page and returns where GitHub sends it.
  Future<Uri> browse(Uri page) async {
    final client = HttpClient();
    final request = await client.getUrl(page);
    request.followRedirects = false;
    final response = await request.close();
    await response.drain<void>();
    client.close();
    return Uri.parse(response.headers.value('location')!);
  }

  Future<Account> signedIn([SecretStore? store]) async {
    final attempt = signIn.start(SignIn.appLink);
    final it = account(store);
    await it.keep(await signIn.finish(attempt, await browse(attempt.page)));
    return it;
  }

  test('signs in through the browser', () async {
    final it = await signedIn();
    expect(await it.signedIn, isTrue);
    expect((await it.person()).login, 'greg');
  });

  test('refuses an answer for another sign-in', () async {
    final attempt = signIn.start(SignIn.appLink);
    final answer = await browse(attempt.page);
    for (final wrong in [
      answer.replace(
        queryParameters: {...answer.queryParameters, 'state': 'x'},
      ),
      answer.replace(host: 'save'),
      Uri.parse('nomnom://auth?error=access_denied'),
    ]) {
      await expectLater(
        signIn.finish(attempt, wrong),
        throwsA(isA<SignInProblem>()),
      );
    }
    // Some Linux tools add a slash.
    await signIn.finish(attempt, answer.replace(path: '/'));
  });

  test('a web page that calls the port does not end the sign-in', () async {
    final attempt = signIn.start(SignIn.loopback);
    final listening = await SignIn.listen(attempt);
    Future<int> call(String query) async {
      final client = HttpClient();
      final request = await client.getUrl(
        Uri.parse('${SignIn.loopback}$query'),
      );
      final status = (await request.close()).statusCode;
      client.close();
      return status;
    }

    for (final other in ['', '?code=x&state=y', '?error=no', '?state=%ff']) {
      expect(await call(other), 404, reason: other);
    }
    final answer = await browse(attempt.page);
    expect(await call('?${answer.query}'), 200);
    await signIn.finish(attempt, await listening.answer);
  });

  test('an answer that is not from GitHub is trouble, not a crash', () async {
    final it = await signedIn();
    hub.alwaysAnswer = 200;
    for (final ask in [it.person, it.repos, () => it.find('greg/bookmarks')]) {
      await expectLater(ask(), throwsA(isA<GitHubTrouble>()));
    }
    expect(await it.isPublic('greg/bookmarks'), isNull);
  });

  test('signs in with a code', () async {
    final tokens = await signIn.finishDevice(await signIn.startDevice());
    expect(tokens.viaDevice, isTrue);
  });

  test('a sign-in is stored without its secrets showing up in text', () async {
    final tokens = Tokens(access: 'abc', refresh: 'def', until: DateTime.now());
    expect('$tokens', isNot(contains('abc')));
    final back = Tokens.decode(tokens.encode())!;
    expect((back.access, back.refresh, back.viaDevice), ('abc', 'def', false));
    expect(Tokens.decode('{'), isNull);
  });

  test('renews a refused sign-in once, even for many requests', () async {
    for (var i = 0; i < 12; i++) {
      hub.addRepo('r$i').push({'README.md': utf8.encode('x')});
    }
    final it = await signedIn();
    hub.live.clear();
    final repos = await it.repos();
    expect(repos.others, hasLength(12));
    expect(hub.refreshes, 1);
  });

  test('two programs share one renewal', () async {
    final store = MemoryStore();
    final app = await signedIn(store), command = account(store);
    hub.live.clear();
    final people = await Future.wait([app.person(), command.person()]);
    expect(people.map((p) => p.login), ['greg', 'greg']);
    expect(hub.refreshes, 1);
  });

  test('a sign-in close to its end is renewed first', () async {
    final it = await signedIn();
    final old = Tokens.decode(await it.store.read())!;
    await it.keep(
      Tokens(
        access: old.access,
        refresh: old.refresh,
        until: DateTime.now().add(const Duration(minutes: 1)),
      ),
    );
    hub.requests.clear();
    await it.person();
    expect(hub.requests, ['POST /login/oauth/access_token', 'GET /user']);
  });

  group('the keychain refuses a renewed sign-in', () {
    test('and it is used all the same, and stored later', () async {
      final store = Stubborn();
      final it = await signedIn(store);
      hub.live.clear();
      store.refuses = true;
      expect((await it.person()).login, 'greg');
      // The pair in the keychain is over by now. This one must not use it.
      expect((await it.person()).login, 'greg');
      expect(await it.signedIn, isTrue);
      expect(hub.refreshes, 1);

      store.refuses = false;
      await it.person();
      expect((await account(store).person()).login, 'greg');
      expect(hub.refreshes, 1);
    });

    test('and a newer sign-in wins over it', () async {
      final store = Stubborn();
      final it = await signedIn(store);
      hub.live.clear();
      store.refuses = true;
      await it.person();
      store.refuses = false;
      final newer = await signedIn(store);
      final stored = await store.read();
      await it.person();
      expect(await store.read(), stored);
      await newer.signOut();
      expect(await it.signedIn, isFalse);
    });
  });

  test('says so when the sign-in is over', () async {
    final it = await signedIn();
    hub.live.clear();
    hub.refreshable.clear();
    await expectLater(it.person(), throwsA(isA<SignedOut>()));
  });

  test('being offline does not end the sign-in', () async {
    final it = await signedIn();
    hub.live.clear();
    hub.fault = (r) => r.contains('access_token') ? Fault.offline : null;
    await expectLater(it.person(), throwsA(isA<Offline>()));
    hub.fault = null;
    expect((await it.person()).login, 'greg');
  });

  test('signing out forgets it here and ends it at GitHub', () async {
    final it = await signedIn();
    await it.signOut();
    expect(await it.signedIn, isFalse);
    expect(hub.requests.last, 'DELETE /applications/fake-id/token');
  });

  group('first run', () {
    test('finds the bookmarks repo among others', () async {
      hub.addRepo('novel').push({'README.md': utf8.encode('x')});
      hub.addRepo('empty');
      hub.addBookmarksRepo('links');
      final repos = await (await signedIn()).repos();
      expect(repos.installed, isTrue);
      expect(repos.bookmarks.single.name, 'greg/links');
      expect(repos.others, hasLength(2));
    });

    test('leaves the repos of other NomNom apps alone', () async {
      hub.addRepo('notes').push({
        'nomnom.json': utf8.encode('{"format":1,"app":"notes"}\n'),
      });
      final it = await signedIn();
      var repos = await it.repos();
      expect(repos.bookmarks, isEmpty);
      expect(repos.others, isEmpty, reason: 'nor is it one to set up');
      hub.addBookmarksRepo();
      repos = await it.repos();
      expect(repos.bookmarks.single.name, 'greg/bookmarks');
    });

    test('being asked to wait does not hide the bookmarks repo', () async {
      hub.addBookmarksRepo();
      final it = await signedIn();
      hub.instead = (request) => request.endsWith('/contents/nomnom.json')
          ? (
              status: 403,
              json: {'message': 'API rate limit exceeded'},
              headers: {'Retry-After': '30'},
            )
          : null;
      await expectLater(it.repos(), throwsA(isA<TooManyRequests>()));
      hub.instead = null;
      expect((await it.repos()).bookmarks, hasLength(1));
    });

    test('knows when the app is not installed yet', () async {
      hub.installed = false;
      expect((await (await signedIn()).repos()).installed, isFalse);
    });

    test('makes a private repo from the template', () async {
      hub.repos['gregbell/nomnom-template'] = FakeRepo(
        'gregbell',
        'nomnom-template',
      )..push({'nomnom.json': utf8.encode('{"format":1}\n')});
      final it = await signedIn();
      final repo = await it.create('greg');
      expect(repo.name, 'greg/bookmarks');
      expect(hub.repos['greg/bookmarks']!.private, isTrue);
      expect((await it.repos()).bookmarks.single.name, 'greg/bookmarks');
      expect(await it.isPublic('greg/bookmarks'), isFalse);
      await expectLater(it.create('greg'), throwsA(isA<GitHubTrouble>()));
    });

    test('sets up a repo that has nothing in it', () async {
      final empty = hub.addRepo('bookmarks');
      final it = await signedIn();
      await it.addMarker((await it.repos()).others.single);
      expect(utf8.decode(empty.files['nomnom.json']!), '{"format":1}\n');
      expect((await it.repos()).bookmarks, hasLength(1));
    });
  });
}
