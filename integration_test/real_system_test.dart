import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:nomnom/main.dart' as nomnom;
import 'package:nomnom/platform/store.dart';
import 'package:nomnom/ui/open.dart';
import 'package:nomnom_core/core.dart';
import 'package:nomnom_core/testing/fake_github.dart';

/// The app as people run it on a Mac or on Windows: the system's keychain, its
/// handling of nomnom:// links, and the real data folder. Only GitHub and the
/// browser are stand-ins. It uses up this computer's own NomNom data, so
/// `tool/test-desktop.sh` runs it on GitHub's machines only.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('sign in, take a link from the system, sign out', (tester) async {
    expect(
      Platform.environment['CI'],
      isNotNull,
      reason: 'not on your own Mac',
    );

    Future<void> until(String what, bool Function() done) async {
      final end = DateTime.now().add(const Duration(seconds: 60));
      while (!done()) {
        if (DateTime.now().isAfter(end)) fail('Waited too long: $what');
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> tap(Finder finder) async {
      await until('$finder', () => finder.hitTestable().evaluate().isNotEmpty);
      await tester.tap(finder.hitTestable().first);
      await tester.pump(const Duration(milliseconds: 500));
    }

    final hub = await FakeGitHub.start(port: 47900);
    final project = Platform.environment['GITHUB_WORKSPACE'];
    hub.addBookmarksRepo().push({
      'bookmarks/2026.jsonl': File('$project/docs/example/2026.jsonl')
          .readAsBytesSync(),
    });

    // Has the script take a picture of the screen, for people to look at.
    Future<void> picture(String name) async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final ask = File('$project/build/desktop/$name.ask')..createSync();
      await until('the picture', () => !ask.existsSync());
    }

    // What a browser does with GitHub's page, down to handing nomnom://auth to
    // the system.
    launch = (page) async {
      final client = HttpClient();
      final request = await client.getUrl(page)
        ..followRedirects = false;
      final answer = await request.close();
      final next = Uri.parse(answer.headers.value('location')!);
      if (next.isScheme('http')) {
        unawaited((await client.getUrl(next)).close());
      } else {
        await _openWithSystem('$next');
      }
      return true;
    };

    unawaited(nomnom.main());
    await tap(find.text('Continue with GitHub'));
    await until(
      'links after signing in',
      () => find.text('JSON Lines').evaluate().isNotEmpty,
    );
    await picture('links');
    expect(await SystemStore().read(), contains('access'));
    final settings = File(
      '${dataFolder().path}/accounts/${hub.id}/settings.json',
    );
    expect(
      jsonDecode(settings.readAsStringSync()),
      containsPair('repo', isNotNull),
    );

    await _openWithSystem(
      'nomnom://save?url=https%3A%2F%2Fgit-scm.com%2Fbook&title=Pro%20Git',
    );
    await until(
      'the save sheet',
      () => find.text('New link').evaluate().isNotEmpty,
    );
    expect(find.text('Pro Git'), findsOneWidget);
    await picture('save');
    await tap(find.text('Save link'));
    await until(
      'the link on GitHub',
      () => hub.repos.values.any(
        (r) => Library.read(r.files).find('https://git-scm.com/book') != null,
      ),
    );
    await picture('saved');

    await SystemStore().delete();
    expect(await SystemStore().read(), isNull);
  }, timeout: const Timeout(Duration(minutes: 5)));
}

Future<void> _openWithSystem(String link) async {
  final run = Platform.isWindows
      ? await Process.run('rundll32', ['url.dll,FileProtocolHandler', link])
      : await Process.run('open', [link]);
  if (run.exitCode != 0) fail('The system did not open $link: ${run.stderr}');
}
