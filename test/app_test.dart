import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Page;
import 'package:nomnom/app.dart';
import 'package:nomnom/platform/summaries.dart';
import 'package:nomnom/state/nom.dart';
import 'package:nomnom/ui/import_sheet.dart';
import 'package:nomnom_core/core.dart';
import 'package:nomnom_core/testing/fake_github.dart';

import 'harness.dart';

void main() {
  group('first run', () {
    testWidgets('sign in and find the repo that is there', (tester) async {
      final app = await TestApp.start(
        tester,
        setUp: false,
        before: (hub) {
          hub.addBookmarksRepo().push(
            Library(links: {for (final l in someLinks) l.id: l}).files,
          );
        },
      );
      expect(find.textContaining('Save the good'), findsOneWidget);
      await app.tap(find.text('Continue with GitHub'));
      expect(find.text('Finish in your browser'), findsOneWidget);
      expect(app.opened.single.path, '/login/oauth/authorize');
      // Links are on their way, so nothing may say that there are none.
      var saidNone = false;
      app.nom.addListener(() {
        final nom = app.nom;
        saidNone |= nom.repo != null && nom.all.isEmpty && !nom.fetchingFirst;
      });
      await app.signInOnGitHub();
      expect(saidNone, isFalse);
      expect(find.text('JSON Lines'), findsOneWidget);
      expect(app.nom.repo, 'greg/bookmarks');
    });

    testWidgets('coming back from the browser keeps the new repo', (
      tester,
    ) async {
      final app = await TestApp.start(tester, setUp: false);
      await tester.runAsync(() async {
        final using = app.nom.useRepo(greg, (
          name: 'greg/bookmarks',
          page: '',
          private: true,
          branch: 'main',
        ));
        await app.nom.resume();
        await using;
      });
      expect(app.nom.repo, 'greg/bookmarks');
    });

    testWidgets('install the app, then let NomNom make the repo', (
      tester,
    ) async {
      final app = await TestApp.start(
        tester,
        setUp: false,
        before: (hub) {
          hub.installed = false;
          hub.repos['gregbell/nomnom-template'] = FakeRepo(
            'gregbell',
            'nomnom-template',
          )..push({'nomnom.json': utf8.encode('{"format":1}\n')});
        },
      );
      await app.tap(find.text('Continue with GitHub'));
      await app.signInOnGitHub();
      expect(find.text('Give NomNom one repo'), findsOneWidget);
      await app.tap(find.text('Open GitHub'));
      expect(app.opened.last.path, contains('installations/new'));

      app.hub.installed = true;
      await app.tap(find.text('Check again'));
      expect(find.text('Make your bookmarks repo'), findsOneWidget);
      await app.tap(find.text('Create private repo'));
      expect(app.hub.repos['greg/bookmarks']!.private, isTrue);
      expect(app.nom.repo, 'greg/bookmarks');
      expect(find.textContaining('No links yet'), findsOneWidget);
    });

    testWidgets('no browser: type a code instead', (tester) async {
      final app = await TestApp.start(
        tester,
        setUp: false,
        before: (hub) {
          hub.addBookmarksRepo();
        },
        browser: false,
      );
      await app.tap(find.text('Continue with GitHub'));
      await app.until(() => app.nom.repo != null);
      expect(app.nom.repo, 'greg/bookmarks');
    });

    testWidgets('built without the secret: type a code', (tester) async {
      final app = await TestApp.start(
        tester,
        setUp: false,
        clientSecret: '',
        before: (hub) => hub.addBookmarksRepo(),
      );
      await app.tap(find.text('Continue with GitHub'));
      await app.until(() => app.nom.repo != null);
      expect(app.nom.repo, 'greg/bookmarks');
      expect(app.opened, isEmpty);
    });

    testWidgets('cancel, then look around with sample links', (tester) async {
      final app = await TestApp.start(tester, setUp: false);
      await app.tap(find.text('Continue with GitHub'));
      await app.tap(find.text('Cancel'));
      await app.tap(find.text('Look around first'));
      expect(find.text('These are sample links.'), findsOneWidget);
      expect(app.hub.requests, isEmpty);
      final files = await tester.runAsync(app.nom.folder.load);
      expect(files!.links, isEmpty, reason: 'samples are never saved');
      await app.tap(find.text('Set up NomNom'));
      expect(find.text('Finish in your browser'), findsOneWidget);
    });
  });

  group('links', () {
    testWidgets('filter with tags, on both tabs', (tester) async {
      final app = await TestApp.start(tester, links: someLinks);
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Yesterday'), findsOneWidget);
      await app.tap(says('Tags'));
      await app.tap(says('essay, 2 links'));
      expect(find.text('2 links'), findsOneWidget);
      await app.tap(says('Show 2 links'));
      expect(find.text('JSON Lines'), findsNothing);
      expect(find.text('The Zen of Erlang'), findsOneWidget);
      await app.tap(says('Remove essay'));
      expect(find.text('JSON Lines'), findsOneWidget);
    });

    testWidgets('back goes one step back before it leaves', (tester) async {
      final app = await TestApp.start(tester, links: someLinks);
      Future<void> back() async {
        await tester.binding.handlePopRoute();
        await app.settle();
      }

      await app.tap(says('Tags'));
      await app.tap(says('essay, 2 links'));
      await back();
      expect(find.text('The Zen of Erlang'), findsOneWidget);
      expect(find.text('JSON Lines'), findsNothing);
      await back();
      expect(find.text('JSON Lines'), findsOneWidget);
      await app.tap(says('Search'));
      await back();
      expect(says('Close search'), findsNothing);
    });

    testWidgets('search', (tester) async {
      final app = await TestApp.start(tester, links: someLinks);
      await app.tap(says('Search'));
      await app.type(field('Search your links'), 'value per');
      expect(find.text('JSON Lines'), findsOneWidget);
      expect(find.text('The Zen of Erlang'), findsNothing);
      await app.type(field('Search your links'), 'nothing like this');
      expect(find.text('JSON Lines'), findsNothing);
      await app.tap(says('Close search'));
      expect(find.text('The Zen of Erlang'), findsOneWidget);
    });

    testWidgets('save from the clipboard, and undo', (tester) async {
      final app = await TestApp.start(tester, links: someLinks);
      app.clipboard = 'https://example.org/new?utm_source=x';
      app.web.pages['https://example.org/new'] = const Page(
        title: 'A new page',
        description: 'What it is about.',
      );
      await app.tap(says('Save a link'));
      expect(find.text('New link'), findsOneWidget);
      expect(find.text('From the page'), findsOneWidget);
      expect(app.nom.all, hasLength(4), reason: 'nothing saved without a tap');
      await app.type(field('Add a tag'), 'Fresh ');
      await app.tap(find.text('Save link'));
      expect(find.text('Nom nom. Link saved'), findsOneWidget);

      final saved = app.remote.find('https://example.org/new')!;
      expect(saved.title, 'A new page');
      expect(saved.tags, ['fresh']);
      expect(saved.descriptionFrom, DescriptionFrom.page);

      await app.tap(find.text('Undo'));
      expect(find.text('A new page'), findsNothing);
      expect(app.remote.links, hasLength(4));
    });

    testWidgets('edit, delete and undo', (tester) async {
      final app = await TestApp.start(tester, links: someLinks);
      await app.tap(find.text('JSON Lines'));
      await app.tap(find.text('Edit'));
      await app.type(field('Title'), 'JSON Lines, renamed');
      await app.tap(find.text('Save changes'));
      expect(find.text('JSON Lines, renamed'), findsOneWidget);
      expect(
        app.remote.links.values.map((l) => l.title),
        contains('JSON Lines, renamed'),
      );

      await app.tap(find.text('JSON Lines, renamed'));
      await app.tap(find.text('Delete'));
      expect(find.text('JSON Lines, renamed'), findsNothing);
      expect(app.remote.links, hasLength(3));
      await app.tap(find.text('Undo'));
      expect(find.text('JSON Lines, renamed'), findsOneWidget);
      expect(app.remote.links, hasLength(4));
    });

    // Flutter reads the name of a route as an address, and these are not. The
    // sheet was then open but not on screen, until another one opened.
    for (final title in ['Show HN: a small tool', '12:30 news', 'Café: menu']) {
      testWidgets('a link called "$title" opens for editing', (tester) async {
        final app = await TestApp.start(tester, links: [link(title)]);
        await app.tap(find.text(title));
        expect(find.text('Edit').hitTestable(), findsOneWidget);
        await app.tap(find.text('Edit'));
        expect(find.text('Edit link').hitTestable(), findsOneWidget);
        await app.type(field('Title'), 'Renamed');
        await app.tap(find.text('Save changes'));
        expect(find.text('Renamed').hitTestable(), findsOneWidget);
      });
    }

    testWidgets('an address that is saved already opens for editing', (
      tester,
    ) async {
      final app = await TestApp.start(tester, links: someLinks);
      app.clipboard = someLinks.first.url;
      await app.tap(says('Save a link'));
      expect(find.text('Edit link'), findsOneWidget);
      expect(find.text('One value per line.'), findsWidgets);
    });

    testWidgets('save while offline, sync later', (tester) async {
      final app = await TestApp.start(tester, links: someLinks);
      app.hub.fault = (_) => Fault.offline;
      app.clipboard = 'https://example.org/offline';
      await app.tap(says('Save a link'));
      expect(
        find.text('The page could not be read. You can still save it.'),
        findsOneWidget,
      );
      await app.tap(find.text('Save link'));
      expect(find.text('Offline. Changes will sync later.'), findsOneWidget);
      expect(find.text('example.org'), findsWidgets);

      app.hub.fault = null;
      app.web.pages['https://example.org/offline'] = const Page(
        title: 'Found later',
      );
      await tester.runAsync(app.nom.syncNow);
      await app.settle(40);
      expect(find.text('Offline. Changes will sync later.'), findsNothing);
      expect(find.text('Found later'), findsOneWidget);
      expect(
        app.remote.find('https://example.org/offline')!.title,
        'Found later',
      );
    });

    testWidgets('a summary, with undo', (tester) async {
      final app = await TestApp.start(tester, links: someLinks);
      summaries = [
        Summary(
          id: 'test',
          name: 'Tester',
          start: (text) => SummaryRun(Future.value('Short and clear.'), () {}),
        ),
      ];
      app.clipboard = 'https://example.org/long';
      app.web.pages['https://example.org/long'] = Page(
        title: 'Long read',
        description: 'From the page itself.',
        text: 'Many words. ' * 40,
      );
      await app.tap(says('Save a link'));
      await app.tap(find.text('Summarize'));
      expect(find.text('Short and clear.'), findsOneWidget);
      expect(find.text('Summary by Tester'), findsOneWidget);
      await app.tap(find.text('Undo'));
      expect(find.text('From the page itself.'), findsOneWidget);
      await app.tap(find.text('Summarize'));
      await app.tap(find.text('Save link'));
      final saved = app.remote.find('https://example.org/long')!;
      expect(saved.descriptionFrom, DescriptionFrom.summary);
      expect(
        utf8.decode(
          app.hub.repos['greg/bookmarks']!.files.values
              .expand((b) => b)
              .toList(),
        ),
        isNot(contains('Many words')),
      );
    });
  });

  group('from other apps', () {
    testWidgets('a nomnom:// link fills in the sheet and saves nothing', (
      tester,
    ) async {
      final incoming = StreamController<Incoming>();
      final app = await TestApp.start(
        tester,
        links: someLinks,
        incoming: incoming.stream,
      );
      incoming.add(
        Incoming.uri(
          Uri.parse(
            'nomnom://save?url=https%3A%2F%2Fexample.org%2Fa&title=Hello%20there',
          ),
        ),
      );
      await app.settle();
      expect(find.text('New link'), findsOneWidget);
      expect(find.text('Hello there'), findsOneWidget);
      expect(app.nom.all, hasLength(4));

      incoming.add(
        Incoming.uri(Uri.parse('nomnom://save?url=javascript:alert(1)')),
      );
      await app.settle();
      expect(find.text('There is no web address in that'), findsOneWidget);
      expect(app.nom.all, hasLength(4));
      await incoming.close();
    });

    testWidgets('a sign-in answer nobody asked for does nothing', (
      tester,
    ) async {
      final incoming = StreamController<Incoming>();
      final app = await TestApp.start(
        tester,
        links: someLinks,
        incoming: incoming.stream,
      );
      final before = app.hub.requests.length;
      incoming.add(Incoming.uri(Uri.parse('nomnom://auth?code=x&state=y')));
      await app.settle();
      expect(app.hub.requests, hasLength(before));
      expect(find.text('New link'), findsNothing);
      await incoming.close();
    });

    testWidgets('Android: share, save, and back to the other app', (
      tester,
    ) async {
      final app = await TestApp.start(
        tester,
        links: someLinks,
        shared: Incoming.shared(
          'https://example.org/shared',
          subject: 'Shared',
        ),
      );
      expect(find.text('New link'), findsOneWidget);
      expect(find.text('Links'), findsNothing);
      expect(app.nom.all, hasLength(4));
      String? said;
      app.nom.addListener(() {
        if (!app.left) said = app.nom.toast?.text ?? said;
      });
      await app.tap(find.text('Save link'));
      await app.until(() => app.left);
      expect(said, 'Nom nom. Link saved');
      expect(app.remote.find('https://example.org/shared')!.title, 'Shared');
    });

    testWidgets('Android: closing the share sheet saves nothing', (
      tester,
    ) async {
      final app = await TestApp.start(
        tester,
        links: someLinks,
        shared: Incoming.shared('https://example.org/shared'),
      );
      await app.tap(says('Close'));
      expect(app.left, isTrue);
      expect(app.nom.all, hasLength(4));
    });

    testWidgets('iPhone: what the share sheet left is there and syncs', (
      tester,
    ) async {
      final app = await TestApp.start(
        tester,
        links: someLinks,
        inbox: [
          {'url': 'https://example.org/one', 'title': 'Shared before'},
        ],
      );
      expect(find.text('Shared before'), findsOneWidget);
      expect(app.remote.find('https://example.org/one'), isNotNull);
      final tags = File('${app.dir.path}/shared/tags.json');
      expect(jsonDecode(tags.readAsStringSync()), contains('essay'));

      // The app was in the back while someone shared a page without a title.
      app.share([
        {
          'url': 'https://example.org/two',
          'tags': ['fresh'],
        },
      ]);
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await app.until(
        () =>
            app.nom.byAddress('https://example.org/two')?.title !=
                'example.org' &&
            app.remote.find('https://example.org/two') != null,
      );
      expect(jsonDecode(tags.readAsStringSync()), contains('fresh'));
    });

    test("iPhone: Apple's model gets less text when it says no", () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final asked = <int>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('nomnom/summary'), (
            call,
          ) async {
            final text = (call.arguments as Map)['text'] as String;
            asked.add(text.length);
            if (text.length > 3000) throw PlatformException(code: 'failed');
            return ' Short. ';
          });
      expect(await phoneSummary.start('a' * 20000).result, 'Short.');
      expect(asked, [9000, 2500]);
    });

    test('shared text', () {
      final shared = Incoming.shared(
        'Look at this: https://example.org/x?utm_medium=y it is good',
        subject: 'A  title\nin two lines',
      );
      expect(shared.address, 'https://example.org/x');
      expect(shared.title, 'A title in two lines');
      expect(Incoming.shared('no address').address, isNull);
    });
  });

  group('import', () {
    const file = '''
<!DOCTYPE NETSCAPE-Bookmark-file-1>
<DL><p>
<DT><A HREF="https://one.example/" ADD_DATE="1200000000" TAGS="old">One</A>
<DT><A HREF="https://two.example/" ADD_DATE="1200000001" PRIVATE="1">Two</A>
<DT><A HREF="javascript:void(0)">Not a page</A>
</DL><p>''';

    testWidgets('asks about private links when the repo is public', (
      tester,
    ) async {
      final app = await TestApp.start(
        tester,
        links: someLinks,
        before: (hub) {
          hub.repos.values.first.private = false;
        },
      );
      final home = tester.element(find.byType(Scaffold));
      unawaited(showImport(home, bytes(file)));
      await app.settle(40);
      expect(find.text('Import 1 link?'), findsOneWidget);
      expect(find.textContaining('anyone could read them'), findsOneWidget);
      expect(find.text('1 entry skipped: not a web page.'), findsOneWidget);
      await app.tap(find.text('Import links'));
      expect(find.text('1 link added'), findsOneWidget);
      expect(app.remote.find('https://one.example/')!.tags, contains('old'));
      expect(app.remote.find('https://two.example/'), isNull);
    });

    testWidgets('a private repo takes them all, and twice adds nothing', (
      tester,
    ) async {
      final app = await TestApp.start(tester, links: someLinks);
      final home = tester.element(find.byType(Scaffold));
      unawaited(showImport(home, bytes(file)));
      await app.settle(40);
      expect(find.text('Import 2 links?'), findsOneWidget);
      await app.tap(find.text('Import links'));
      await app.tap(find.text('Done'));
      expect(app.remote.links, hasLength(6));

      unawaited(showImport(home, bytes(file)));
      await app.settle(40);
      expect(find.text('Nothing new here'), findsOneWidget);
    });
  });

  group('settings', () {
    testWidgets('colors, and signing out puts the links away', (tester) async {
      final app = await TestApp.start(tester, links: someLinks);
      await app.tap(says('Settings'));
      expect(find.textContaining('greg/bookmarks'), findsOneWidget);
      expect(find.textContaining('Synced just now'), findsOneWidget);
      await app.tap(find.text('Dark'));
      expect(app.nom.look, Look.dark);
      expect(
        Theme.of(tester.element(find.text('Dark'))).brightness,
        Brightness.dark,
      );
      await tester.ensureVisible(find.text('Sign out'));
      await app.tap(find.text('Sign out'));
      await app.tap(find.text('Sign out').last);
      await app.until(() => app.nom.welcome);
      expect(find.textContaining('Save the good'), findsOneWidget);
      expect(app.nom.all, isEmpty);
      expect(app.nom.look, Look.dark);
      expect(app.remote.links, hasLength(4));
      // Without a connection, so these can only come from this device.
      app.hub.fault = (request) =>
          request.contains('/git/') ? Fault.offline : null;
      await app.tap(find.text('Continue with GitHub'));
      await app.signInOnGitHub();
      expect(app.nom.sync, SyncState.offline);
      expect(app.nom.all, hasLength(4));
    });

    testWidgets('signed out by GitHub: says so, and signs in again', (
      tester,
    ) async {
      final app = await TestApp.start(tester, links: someLinks);
      app.hub.live.clear();
      await tester.runAsync(app.nom.syncNow);
      await app.settle();
      expect(find.text('Signed out of GitHub.'), findsOneWidget);
      await app.tap(find.text('Sign in'));
      await app.signInOnGitHub();
      await app.until(() => app.nom.sync == SyncState.idle);
      expect(find.text('Signed out of GitHub.'), findsNothing);
      expect(find.text('Finish in your browser'), findsNothing);
    });
  });

  group('computer', () {
    const computer = Size(1280, 800);

    testWidgets('keyboard', (tester) async {
      final app = await TestApp.start(tester, size: computer, links: someLinks);
      Finder panel(String title) =>
          find.byWidgetPredicate((w) => w is SelectableText && w.data == title);
      expect(panel('JSON Lines'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await app.settle(8);
      expect(panel('The Zen of Erlang'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '/');
      await app.settle(8);
      tester.testTextInput.enterText('interp');
      await app.settle(8);
      expect(panel('Crafting Interpreters'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await app.settle(8);
      expect(app.nom.query, isEmpty);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
      await app.settle();
      expect(find.text('New link'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await app.settle();
      expect(find.text('New link'), findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

    testWidgets('the panel follows the filter and a delete', (tester) async {
      final app = await TestApp.start(tester, size: computer, links: someLinks);
      await app.tap(says('book, 1 link'));
      expect(find.text('Crafting Interpreters'), findsNWidgets(2));
      await app.tap(says('Delete'));
      expect(find.text('Crafting Interpreters'), findsNothing);
      expect(find.text('Link deleted'), findsOneWidget);

      await app.tap(says('All links, 3'));
      await app.tap(find.text('The Zen of Erlang').first);
      await app.tap(says('Delete'));
      // The next one down, not back to the top.
      expect(find.text('Boring Technology'), findsNWidgets(2));
    });
  });

  group('fits', () {
    for (final (name, size) in [
      ('a small phone', const Size(360, 640)),
      ('a phone', const Size(390, 844)),
      ('a phone on its side', const Size(844, 390)),
      ('a small window', const Size(900, 600)),
      ('a computer', const Size(1280, 800)),
    ]) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('$name with ${scale}x text', (tester) async {
          final app = await TestApp.start(
            tester,
            size: size,
            text: scale,
            links: [
              link(
                'A very long title about Donaudampfschifffahrtsgesellschaft and other long words',
                tags: ['a-tag-with-a-really-long-name-in-it', 'other'],
                description: 'Words. ' * 60,
              ),
              ...someLinks,
            ],
          );
          final phone = size.width < 760;
          if (phone) {
            await tester.ensureVisible(
              find.textContaining('A very long title').first,
            );
            await app.settle(3);
            await app.tap(find.textContaining('A very long title').first);
            await app.tap(says('Close'));
            await app.tap(says('Tags'));
            await app.tap(says('essay, 2 links'));
            await app.tap(says('Links'));
            await app.tap(says('Remove essay'));
          }
          await app.tap(says('Settings'));
          await app.tap(says('Close'));
          app.clipboard = someLinks.first.url;
          await app.tap(says('Save a link'));
          await app.tap(says('Close'));
          await app.tap(says('Save a link'));
          await app.tap(find.text('Save changes'));
        });

        testWidgets('first run on $name with ${scale}x text', (tester) async {
          final app = await TestApp.start(
            tester,
            size: size,
            text: scale,
            setUp: false,
            before: (hub) => hub.addRepo('something-else'),
          );
          await tester.ensureVisible(find.text('Continue with GitHub'));
          await app.tap(find.text('Continue with GitHub'));
          await app.signInOnGitHub();
          expect(find.text('Or use one you have'), findsOneWidget);
        });
      }
    }
  });

  testWidgets('sizes, labels and contrast for everyone', (tester) async {
    final semantics = tester.ensureSemantics();
    final app = await TestApp.start(tester, links: someLinks);
    Future<void> check() async {
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
    }

    await check();
    await app.tap(says('Settings'));
    await check();
    await app.tap(find.text('Dark'));
    await check();
    await app.tap(says('Close'));
    await check();
    await app.tap(says('Save a link'));
    await check();
    semantics.dispose();
  });
}
