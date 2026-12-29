// The rows of docs/STATES.md that are easy to get wrong: what happens when
// things arrive in another order, from someone else, or not at all.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nomnom/app.dart';
import 'package:nomnom/state/nom.dart';
import 'package:nomnom/state/setup.dart';
import 'package:nomnom_core/core.dart';
import 'package:nomnom_core/testing/fake_github.dart';

import 'harness.dart';

Map<String, List<int>> filesOf(Iterable<Link> links) =>
    Library(links: {for (final l in links) l.id: l}).files;

void main() {
  group('signing in', () {
    Future<void> signIn(TestApp app) async {
      await app.tap(find.text('Continue with GitHub'));
      await app.signInOnGitHub();
    }

    testWidgets("somebody else's repo is not used without a tap", (
      tester,
    ) async {
      final app = await TestApp.start(
        tester,
        setUp: false,
        before: (hub) {
          // Ada lets this person into her public repo.
          hub.repos['ada/links'] = FakeRepo('ada', 'links', private: false)
            ..push({'nomnom.json': utf8.encode('{"format":1}\n')});
          hub.granted.add('ada/links');
        },
      );
      await tester.runAsync(
        () => app.nom.folder.save(url: 'https://intranet.example/', title: 'A'),
      );
      await signIn(app);
      expect(app.nom.repo, isNull);
      expect(find.text('Use this repo?'), findsOneWidget);
      expect(find.text('Public: anyone can read it'), findsOneWidget);
      expect(app.hub.repos['ada/links']!.log, hasLength(1));
      await app.tap(find.text('Make a new one'));
      expect(find.text('Make your bookmarks repo'), findsOneWidget);
      await app.tap(find.text('Check again'));

      await app.tap(find.text('ada/links'));
      await app.until(() => app.nom.sync == SyncState.idle);
      expect(app.nom.repo, 'ada/links');
      expect(app.hub.repos['ada/links']!.log, hasLength(2));
    });

    testWidgets('a public repo needs a tap once, and not again', (
      tester,
    ) async {
      final app = await TestApp.start(
        tester,
        setUp: false,
        before: (hub) => hub.addBookmarksRepo().private = false,
      );
      await signIn(app);
      expect(app.nom.repo, isNull);
      await app.tap(find.text('greg/bookmarks'));
      expect(app.nom.repo, 'greg/bookmarks');
      // GitHub ends the sign-in some day. The same repo is still the one.
      app.hub.live.clear();
      app.hub.refreshable.clear();
      await tester.runAsync(app.nom.syncNow);
      await app.settle();
      await app.tap(find.text('Sign in'));
      await app.signInOnGitHub();
      await app.until(() => app.nom.sync == SyncState.idle);
      expect(app.nom.sync, SyncState.idle);
      expect(find.text('Use this repo?'), findsNothing);
    });

    testWidgets('sign out, and somebody else signs in', (tester) async {
      final app = await TestApp.start(
        tester,
        setUp: false,
        before: (hub) => hub.addBookmarksRepo().push(filesOf(someLinks)),
      );
      await signIn(app);
      await tester.runAsync(app.setup.signOut);
      await app.settle();
      expect(app.setup.step, SetupStep.start);
      app.hub
        ..login = 'ada'
        ..granted.clear()
        ..repos.clear();
      await signIn(app);
      expect(app.setup.login, 'ada');
      expect(find.textContaining('GitHub account, ada'), findsOneWidget);
    });

    /// Another person at GitHub, with a bookmarks repo of their own.
    FakeRepo adaComes(TestApp app, {List<Link> links = const []}) {
      app.hub
        ..login = 'ada'
        ..granted.clear();
      return app.hub.addBookmarksRepo()..push(filesOf(links));
    }

    void gregComes(TestApp app) => app.hub
      ..login = 'greg'
      ..granted.clear()
      ..granted.add('greg/bookmarks');

    testWidgets('sign out and switch: every account has its own links', (
      tester,
    ) async {
      final app = await TestApp.start(tester, links: someLinks);
      await app.until(() => app.nom.sync == SyncState.idle);
      app.hub.fault = (_) => Fault.offline;
      await tester.runAsync(() async {
        await app.nom.folder.save(url: 'https://late.example/', title: 'Late');
        await app.nom.syncNow();
        app.hub.fault = null;
        await app.setup.signOut();
      });
      await app.settle();
      expect(app.nom.welcome, isTrue);
      expect(app.nom.all, isEmpty);

      final theirs = adaComes(app, links: [link('Of Ada')]);
      final head = theirs.head;
      await signIn(app);
      await app.until(() => app.nom.sync == SyncState.idle);
      expect([for (final l in app.nom.all) l.title], ['Of Ada']);
      expect(theirs.head, head);
      await tester.runAsync(app.setup.signOut);
      await app.settle();

      gregComes(app);
      await signIn(app);
      await app.until(() => app.nom.sync == SyncState.idle);
      expect(app.nom.all, hasLength(5));
      expect(app.remote.find('https://late.example/'), isNotNull);
      expect(app.remote.links, hasLength(5));
    });

    testWidgets('the browser was signed in as somebody else', (tester) async {
      final app = await TestApp.start(tester, links: someLinks);
      await app.until(() => app.nom.sync == SyncState.idle);
      app.hub.live.clear();
      app.hub.refreshable.clear();
      await tester.runAsync(() async {
        await app.nom.folder.save(url: 'https://late.example/', title: 'Late');
        await app.nom.syncNow();
      });
      await app.settle();
      expect(app.nom.sync, SyncState.signedOut);

      final theirs = adaComes(app)..private = false;
      final head = theirs.head;
      await app.tap(find.text('Sign in'));
      await app.signInOnGitHub();
      // Nothing changes before a tap, and it does not say that links move.
      expect(find.text('Use this repo?'), findsOneWidget);
      expect(find.textContaining('are added to'), findsNothing);
      expect(app.nom.all, hasLength(5));
      await app.tap(find.text('ada/bookmarks'));
      await app.until(() => app.nom.sync == SyncState.idle);
      expect(app.nom.repo, 'ada/bookmarks');
      expect(app.nom.all, isEmpty);
      expect(theirs.head, head);
      expect(app.remote.links, hasLength(4));
      expect(
        find.text('Now showing ada’s links. greg’s are kept for later'),
        findsOneWidget,
      );
    });

    testWidgets('the wrong account, and back before picking a repo', (
      tester,
    ) async {
      final app = await TestApp.start(tester, setUp: false);
      await app.tap(find.text('Look around first'));
      await tester.runAsync(
        () => app.nom.save(
          url: 'https://mine.example/',
          title: 'Mine',
          description: '',
          from: DescriptionFrom.user,
          tags: [],
        ),
      );
      app.hub
        ..login = 'work'
        ..installed = false;
      await app.tap(find.text('Set up NomNom'));
      await app.signInOnGitHub();
      expect(app.setup.step, SetupStep.install);
      expect(app.nom.byAddress('https://mine.example/'), isNotNull);
      app.setup.cancel();
      await app.settle();

      app.hub
        ..login = 'greg'
        ..installed = true
        ..addBookmarksRepo();
      await app.tap(find.text('Continue with GitHub'));
      await app.signInOnGitHub();
      await app.until(() => app.nom.sync == SyncState.idle);
      expect(app.nom.repo, 'greg/bookmarks');
      expect(app.nom.all.single.title, 'Mine');
      expect(app.remote.links, hasLength(1));
    });

    testWidgets('links saved while signed out do not go public by themselves', (
      tester,
    ) async {
      final app = await TestApp.start(tester, links: someLinks);
      await app.until(() => app.nom.sync == SyncState.idle);
      app.hub.repos['greg/bookmarks']!.private = false;
      await tester.runAsync(() async {
        await app.setup.signOut();
        await app.nom.folder.save(url: 'https://intranet.example/', title: 'A');
      });
      await app.settle();
      await signIn(app);
      expect(find.text('Use this repo?'), findsOneWidget);
      expect(find.textContaining('are added to the one'), findsOneWidget);
      expect(app.remote.links, hasLength(4));
      await app.tap(find.text('greg/bookmarks'));
      await app.until(() => app.nom.sync == SyncState.idle);
      expect(app.nom.all, hasLength(5));
      expect(app.remote.links, hasLength(5));
    });

    testWidgets('links with a wrong state do not end it', (tester) async {
      final incoming = StreamController<Incoming>();
      final app = await TestApp.start(
        tester,
        setUp: false,
        incoming: incoming.stream,
        before: (hub) => hub.addBookmarksRepo(),
      );
      await app.tap(find.text('Continue with GitHub'));
      for (final link in ['?code=x&state=y', '?error=no', '?state=%ff', '']) {
        incoming.add(Incoming.uri(Uri.parse('nomnom://auth$link')));
      }
      await app.settle();
      expect(find.text('Finish in your browser'), findsOneWidget);
      await app.signInOnGitHub();
      expect(app.nom.repo, 'greg/bookmarks');
      await incoming.close();
    });

    testWidgets('the phone closed the app during the browser step', (
      tester,
    ) async {
      final incoming = StreamController<Incoming>();
      final app = await TestApp.start(
        tester,
        setUp: false,
        incoming: incoming.stream,
      );
      incoming.add(Incoming.uri(Uri.parse('nomnom://auth?code=x&state=y')));
      await app.settle();
      expect(find.textContaining('was interrupted'), findsOneWidget);
      expect(find.text('Continue with GitHub'), findsOneWidget);
      await incoming.close();
    });

    testWidgets('GitHub cannot be reached while looking', (tester) async {
      final app = await TestApp.start(
        tester,
        setUp: false,
        before: (hub) => hub.addBookmarksRepo(),
      );
      app.hub.fault = (request) =>
          request.contains('/user') ? Fault.offline : null;
      await signIn(app);
      expect(find.textContaining('could not be reached'), findsOneWidget);
      app.hub.fault = null;
      await app.tap(find.text('Try again'));
      expect(app.nom.repo, 'greg/bookmarks');
    });

    testWidgets('something else answers while looking', (tester) async {
      final app = await TestApp.start(
        tester,
        setUp: false,
        before: (hub) => hub.addBookmarksRepo(),
      );
      app.hub.alwaysAnswer = 200;
      await signIn(app);
      expect(find.textContaining('Something went wrong'), findsOneWidget);
      app.hub.alwaysAnswer = null;
      await app.tap(find.text('Try again'));
      expect(app.nom.repo, 'greg/bookmarks');
    });
  });

  group('sync', () {
    testWidgets('an answer that is not from GitHub does not stop it', (
      tester,
    ) async {
      final app = await TestApp.start(tester, links: someLinks);
      await app.until(() => app.nom.sync == SyncState.idle);
      app.hub.alwaysAnswer = 200;
      await tester.runAsync(app.nom.syncNow);
      expect(app.nom.sync, SyncState.failed);
      app.hub.alwaysAnswer = null;
      await tester.runAsync(app.nom.syncNow);
      expect(app.nom.sync, SyncState.idle);
      expect(app.nom.all, hasLength(4));
    });

    testWidgets('the branch and the repo get other names', (tester) async {
      final app = await TestApp.start(tester, links: someLinks);
      await app.until(() => app.nom.sync == SyncState.idle);
      final repo = app.hub.repos.remove('greg/bookmarks')!;
      final now = FakeRepo('greg', 'links')
        ..blobs.addAll(repo.blobs)
        ..trees.addAll(repo.trees)
        ..commits.addAll(repo.commits)
        ..head = repo.head
        ..branch = 'trunk';
      app.hub
        ..repos['greg/links'] = now
        ..granted.add('greg/links')
        ..renamed['greg/bookmarks'] = 'greg/links';
      await tester.runAsync(() async {
        await app.nom.folder.save(url: 'https://new.example/', title: 'New');
        await app.nom.syncNow();
      });
      expect((app.nom.sync, app.nom.repo), (SyncState.idle, 'greg/links'));
      expect(Library.read(now.files).links, hasLength(5));
      expect(app.nom.all, hasLength(5));
    });

    testWidgets('the repo is gone: pick or make another', (tester) async {
      final app = await TestApp.start(tester, links: someLinks);
      await app.until(() => app.nom.sync == SyncState.idle);
      app.hub.repos.clear();
      app.hub.granted.clear();
      app.hub.addBookmarksRepo('second');
      await tester.runAsync(app.nom.syncNow);
      await app.settle();
      expect(find.textContaining('can’t open your'), findsOneWidget);
      await app.tap(find.text('Fix it'));
      expect(find.text('Use this repo?'), findsOneWidget);
      expect(app.nom.repo, 'greg/bookmarks');
      await app.tap(find.text('greg/second'));
      await app.until(() => app.nom.sync == SyncState.idle);
      expect(app.nom.repo, 'greg/second');
      expect(
        Library.read(app.hub.repos['greg/second']!.files).links,
        hasLength(4),
      );
    });

    testWidgets('a repo that moved to someone else is not followed', (
      tester,
    ) async {
      final app = await TestApp.start(tester, links: someLinks);
      await app.until(() => app.nom.sync == SyncState.idle);
      final repo = app.hub.repos.remove('greg/bookmarks')!;
      app.hub
        ..repos['ada/bookmarks'] = (FakeRepo('ada', 'bookmarks')
          ..push(repo.files))
        ..granted.add('ada/bookmarks')
        ..renamed['greg/bookmarks'] = 'ada/bookmarks';
      final before = app.hub.repos['ada/bookmarks']!.head;
      await tester.runAsync(() async {
        await app.nom.folder.save(url: 'https://new.example/', title: 'New');
        await app.nom.syncNow();
      });
      expect(app.nom.repo, 'greg/bookmarks');
      expect(app.nom.sync, SyncState.noAccess);
      expect(app.hub.repos['ada/bookmarks']!.head, before);
    });

    testWidgets('signing out while it is busy', (tester) async {
      final app = await TestApp.start(tester, links: someLinks);
      await app.until(() => app.nom.sync == SyncState.idle);
      await tester.runAsync(() async {
        final busy = app.nom.syncNow();
        await app.setup.signOut();
        await busy;
      });
      await app.settle();
      expect((app.nom.sync, app.nom.repo), (SyncState.off, null));
      expect(app.nom.lastSync, isNull);
      expect(app.nom.all, isEmpty);
      expect(app.remote.links, hasLength(4));
    });
  });

  group('editing', () {
    testWidgets('changes from another device while the sheet is open', (
      tester,
    ) async {
      final app = await TestApp.start(tester, links: someLinks);
      final was = app.nom.all.first;
      await app.tap(find.text('JSON Lines'));
      await app.tap(find.text('Edit'));
      app.hub.repos['greg/bookmarks']!.push(
        app.remote.put([
          was.copyWith(
            tags: [...was.tags, 'phone'],
            description: 'From the phone',
            updated: was.updated.add(const Duration(minutes: 5)),
          ),
        ]).files,
      );
      await tester.runAsync(app.nom.syncNow);
      await app.type(field('Title'), 'JSON Lines, the format');
      await app.tap(find.text('Save changes'));
      await app.until(() => app.nom.sync == SyncState.idle);
      final now = app.remote.links[was.id]!;
      expect(now.title, 'JSON Lines, the format');
      expect(now.tags, contains('phone'));
      expect(now.description, 'From the phone');
    });

    testWidgets('a web page opens nomnom:// while someone is typing', (
      tester,
    ) async {
      final incoming = StreamController<Incoming>();
      final app = await TestApp.start(
        tester,
        links: someLinks,
        incoming: incoming.stream,
      );
      await app.tap(find.text('JSON Lines'));
      await app.tap(find.text('Edit'));
      await app.type(field('Description'), 'Careful notes');
      // The second one replaces the first: nothing was typed there.
      for (final host in ['one', 'two']) {
        incoming.add(
          Incoming.uri(Uri.parse('nomnom://save?url=https://$host.example/')),
        );
        await app.settle();
      }
      expect(find.text('New link'), findsOneWidget);
      await app.tap(says('Close').last);
      expect(find.text('New link'), findsNothing);
      expect(find.text('Careful notes'), findsOneWidget);
      await app.tap(find.text('Save changes'));
      expect(app.nom.all.first.description, 'Careful notes');
      await incoming.close();
    });

    testWidgets('a link in the repo with the id of a sample', (tester) async {
      final app = await TestApp.start(
        tester,
        before: (hub) => hub.repos['greg/bookmarks']!.push(
          filesOf([
            Link(
              id: 'sample-1',
              url: 'https://a.example/',
              title: 'Odd one',
              added: today,
              updated: DateTime.utc(9999, 12, 31, 23, 59, 59),
            ),
          ]),
        ),
      );
      await app.until(() => app.nom.all.isNotEmpty);
      await app.tap(find.text('Odd one'));
      await app.tap(find.text('Edit'));
      await app.type(field('Title'), 'A better title');
      await app.tap(find.text('Save changes'));
      await app.until(() => app.nom.sync == SyncState.idle);
      expect(app.nom.all.single.title, 'A better title');
      expect(app.remote.links['sample-1']!.title, 'A better title');
    });
  });

  test('a delete stays deleted when a sync ends at the same time', () async {
    final world = await _World.start();
    addTearDown(world.stop);
    await world.folder.edit(
      (l) => l.put([for (var i = 0; i < 12; i++) link('Link $i')]),
    );
    final nom = await world.open();
    await nom.syncNow();
    for (var i = 0; i < 12; i++) {
      final link = nom.all.first;
      final syncing = nom.syncNow();
      await Future<void>.delayed(Duration(milliseconds: i));
      await nom.delete(link);
      await syncing;
      expect(nom.byId(link.id), isNull, reason: 'after $i ms');
    }
    expect(nom.all, isEmpty);
    nom.dispose();
  });

  test('a link saved by the browser button shows up and is synced', () async {
    final world = await _World.start();
    addTearDown(world.stop);
    final nom = await world.open(null, true);
    addTearDown(nom.dispose);
    // The button's command is another program, with the same folder.
    await Folder(world.folder.dir).save(url: 'https://a.b/', title: 'A');
    final repo = world.hub.repos.values.single;
    for (var i = 0; i < 100 && repo.log.first != 'Save A'; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    expect(repo.log.first, 'Save A');
    expect(nom.all.single.title, 'A');
  });

  group('titles to find later', () {
    testWidgets('the share screen adds to the list too', (tester) async {
      final app = await TestApp.start(tester);
      await tester.runAsync(() async {
        // A list, as older versions wrote it, from another process.
        await app.nom.folder.changeSettings((s) => s['untitled'] = ['shared']);
        await app.nom.save(
          url: 'https://unread.example/',
          title: '',
          description: '',
          from: DescriptionFrom.user,
          tags: [],
          pageRead: false,
        );
        final settings = await app.nom.folder.settings();
        final id = app.nom.byAddress('https://unread.example/')!.id;
        expect((settings['untitled'] as Map).keys, containsAll(['shared', id]));
      });
    });

    test('a page that takes the app down is given up on', () async {
      final world = await _World.start();
      addTearDown(world.stop);
      final folder = world.folder;
      final link = await folder.save(url: 'https://deadly.example/');
      await folder.changeSettings((s) => s['untitled'] = {link.id: 0});
      final deadly = _Deadly();
      for (var start = 0; start < 6; start++) {
        final nom = await world.open(deadly);
        await nom.syncNow();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        nom.dispose(); // the app is gone, in the middle of the page
      }
      expect(deadly.asked, 3);
      expect((await folder.settings())['untitled'], isEmpty);
      expect((await folder.load()).links, hasLength(1));
    });
  });
}

/// The app without its screens.
class _World {
  _World._(this.hub, this.folder);
  final FakeGitHub hub;
  final Folder folder;

  static Future<_World> start() async {
    HttpOverrides.global = null;
    final hub = await FakeGitHub.start();
    hub.addBookmarksRepo();
    final folder = _SlowEnd(Directory.systemTemp.createTempSync('nomnom-app-'));
    await folder.use(greg, repo: 'greg/bookmarks', branch: 'main');
    return _World._(hub, folder);
  }

  Future<Nom> open([PageFetcher? fetcher, bool watch = false]) async {
    final store = MemoryStore();
    await store.write(
      const Tokens(access: 'token', refresh: null, until: null).encode(),
    );
    final nom = Nom(
      folder: folder,
      fetcher: fetcher ?? FakePages(),
      syncAtStart: false,
      watchFolder: watch,
      syncDelay: const Duration(milliseconds: 50),
      account: Account(
        folder: folder,
        store: store,
        signIn: SignIn(
          clientId: '',
          clientSecret: '',
          web: hub.url,
          api: hub.url,
        ),
      ),
    );
    await nom.start();
    return nom;
  }

  Future<void> stop() async {
    await hub.stop();
    folder.dir.deleteSync(recursive: true);
  }
}

/// Takes a moment to give the sync lock back, like a busy disk.
class _SlowEnd extends Folder {
  _SlowEnd(super.dir);
  @override
  Future<T?> sync<T>(Future<T> Function() body) async {
    final result = await super.sync(body);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    return result;
  }
}

/// Pages that are never done.
class _Deadly implements PageFetcher {
  int asked = 0;
  @override
  Duration get timeLimit => const Duration(days: 1);
  @override
  Future<Page> fetch(String url) {
    asked++;
    return Completer<Page>().future;
  }
}
