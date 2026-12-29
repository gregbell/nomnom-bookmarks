import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Page;
import 'package:nomnom/app.dart';
import 'package:nomnom/platform/summaries.dart';
import 'package:nomnom/share.dart';
import 'package:nomnom/state/nom.dart';
import 'package:nomnom/state/setup.dart';
import 'package:nomnom/ui/open.dart';
import 'package:nomnom_core/core.dart';
import 'package:nomnom_core/testing/fake_github.dart';

final today = DateTime.now();

const greg = (login: 'greg', id: 719);

Link link(
  String title, {
  String? url,
  String description = '',
  List<String> tags = const [],
  int daysAgo = 0,
}) => Link(
  id: repeatableId(today, title),
  url: url ?? 'https://${title.toLowerCase().replaceAll(' ', '-')}.example/',
  title: title,
  description: description,
  tags: tags,
  added: today.subtract(Duration(days: daysAgo)),
);

final someLinks = [
  link(
    'JSON Lines',
    tags: ['format', 'json'],
    description: 'One value per line.',
  ),
  link('The Zen of Erlang', tags: ['erlang', 'essay'], daysAgo: 1),
  link('Crafting Interpreters', tags: ['book'], daysAgo: 2),
  link('Boring Technology', tags: ['essay'], daysAgo: 40),
];

/// Pages the app can "fetch", by address. Anything else is a page that fails.
class FakePages implements PageFetcher {
  final pages = <String, Page>{};
  final asked = <String>[];
  Duration wait = Duration.zero;

  @override
  Duration get timeLimit => const Duration(seconds: 10);

  @override
  Future<Page> fetch(String url) async {
    asked.add(url);
    if (wait > Duration.zero) await Future<void>.delayed(wait);
    return pages[url] ??
        (throw const PageProblem('The page could not be read'));
  }
}

/// The whole app, with real files in a temporary folder and a stand-in GitHub
/// that speaks HTTP.
class TestApp {
  TestApp._(this.tester, this.hub, this.dir, this.nom, this.setup, this.opened);

  final WidgetTester tester;
  final FakeGitHub hub;
  final Directory dir;
  final Nom nom;
  final Setup setup;
  final List<Uri> opened;
  String? clipboard;

  /// Whether the share screen has gone back to the other app.
  bool left = false;

  static Future<TestApp> start(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double text = 1,
    List<Link> links = const [],
    bool setUp = true,
    String login = 'greg',
    void Function(FakeGitHub hub)? before,
    Stream<Incoming>? incoming,
    Incoming? shared,
    List<Map<String, Object?>> inbox = const [],
    bool browser = true,
    String clientSecret = FakeGitHub.clientSecret,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    summaries = const [];
    final opened = <Uri>[];
    launch = (page) async {
      opened.add(page);
      return browser;
    };

    late TestApp app;
    await tester.runAsync(() async {
      HttpOverrides.global = null; // real HTTP, to this computer only
      final hub = await FakeGitHub.start();
      final dir = Directory.systemTemp.createTempSync('nomnom-app-');
      if (setUp) {
        final repo = hub.addBookmarksRepo();
        if (links.isNotEmpty) {
          repo.push(Library(links: {for (final l in links) l.id: l}).files);
        }
      }
      before?.call(hub);
      final folder = Folder(dir);
      final store = MemoryStore();
      if (setUp) {
        await store.write(
          const Tokens(access: 'token', refresh: null, until: null).encode(),
        );
        await folder.use(greg, repo: 'greg/bookmarks', branch: 'main');
      }
      final fake = FakePages();
      final nom = Nom(
        folder: folder,
        account: Account(
          folder: folder,
          store: store,
          signIn: SignIn(
            clientId: FakeGitHub.clientId,
            clientSecret: clientSecret,
            web: hub.url,
            api: hub.url,
          ),
        ),
        fetcher: fake,
        inbox: Inbox(Directory('${dir.path}/shared')),
        syncDelay: const Duration(milliseconds: 50),
      );
      final setup = Setup(nom, useAppLink: true, open: openPage);
      app = TestApp._(tester, hub, dir, nom, setup, opened);
      app.web = fake;
      app.share(inbox);
      await nom.start();
    });
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.getData') {
          return app.clipboard == null ? null : {'text': app.clipboard};
        }
        if (call.method == 'Clipboard.setData') {
          app.clipboard = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    await tester.pumpWidget(
      shared == null
          ? NomNomApp(nom: app.nom, setup: app.setup, links: incoming)
          : ShareApp(
              nom: app.nom,
              shared: shared,
              leave: () async => app.left = true,
            ),
    );
    await app.settle();
    addTearDown(app._stop);
    return app;
  }

  late final FakePages web;

  /// Does what the iPhone's share sheet does after a tap on Save.
  void share(List<Map<String, Object?>> links) {
    for (final (i, link) in links.indexed) {
      File('${dir.path}/shared/inbox/$i.json')
        ..createSync(recursive: true)
        ..writeAsStringSync(jsonEncode(link));
    }
  }

  /// Does what the browser does on GitHub's sign-in page, and comes back.
  Future<void> signInOnGitHub() async {
    final page = opened.last;
    await tester.runAsync(() async {
      final request = await HttpClient().getUrl(page);
      request.followRedirects = false;
      final answer = await request.close();
      setup.takeLink(Uri.parse(answer.headers.value('location')!));
    });
    await until(
      () =>
          setup.step != SetupStep.browser &&
          setup.step != SetupStep.looking &&
          nom.sync != SyncState.syncing,
    );
  }

  bool get _busy =>
      Folder.busy ||
      nom.sync == SyncState.syncing ||
      setup.busy ||
      setup.step == SetupStep.looking && setup.problem == null;

  /// Lets files, HTTP and animations finish. Files and HTTP need real time, and
  /// animations need frames. A slow computer gets more of both.
  Future<void> settle([int rounds = 25]) async {
    // Long enough for a sync that waits a moment after an edit.
    final enough = min(rounds, 15);
    var quiet = 0;
    for (var i = 0; i < rounds || (quiet < enough && i < 1000); i++) {
      quiet = _busy ? 0 : quiet + 1;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 6)),
      );
      await tester.pump(const Duration(milliseconds: 40));
    }
  }

  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 60 && !done(); i++) {
      await settle(5);
    }
    await settle();
  }

  /// Taps on the real clock, so that what the tap starts can also finish.
  Future<void> tap(Finder what) async {
    await tester.runAsync(() => tester.tap(what));
    await settle();
  }

  Future<void> type(Finder field, String text) async {
    await tester.enterText(field, text);
    await settle(5);
  }

  Library get remote => Library.read(hub.repos['greg/bookmarks']!.files);

  Future<void> _stop() async {
    await tester.pumpWidget(const SizedBox());
    nom.dispose();
    // Unused connections close after 15 seconds.
    await tester.pump(const Duration(seconds: 20));
    await tester.runAsync(() async {
      await hub.stop();
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });
  }
}

/// Finds a control by what a screen reader says.
Finder says(Pattern label) => find.bySemanticsLabel(label);
Finder field(String label) => find.descendant(
  of: find.byWidgetPredicate(
    (w) => w is Semantics && w.properties.label == label,
  ),
  matching: find.byType(EditableText),
);

List<int> bytes(String text) => utf8.encode(text);
