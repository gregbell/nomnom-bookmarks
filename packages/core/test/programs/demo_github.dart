import 'dart:convert';
import 'dart:io';

import 'package:nomnom_core/core.dart';
import 'package:nomnom_core/testing/fake_github.dart';

/// A stand-in GitHub for tool/test-iphone.sh, with some links in the repo.
Future<void> main(List<String> args) async {
  final hub = await FakeGitHub.start(port: 47900);
  hub.login = 'you';
  hub.repos['gregbell/nomnom-template'] = FakeRepo(
    'gregbell',
    'nomnom-template',
  )..push({'nomnom.json': utf8.encode('{"format":1}\n')});
  if (!args.contains('--empty')) {
    final file = File('../../docs/example/2026.jsonl').readAsStringSync();
    final links = Library.read({'bookmarks/2026.jsonl': utf8.encode(file)});
    // Move the newest one to a minute ago, and the rest along with it.
    final newest = links.newestFirst.first.added;
    final shift =
        DateTime.now().difference(newest) - const Duration(minutes: 1);
    hub.addBookmarksRepo().push(
      Library(
        links: {
          for (final l in links.links.values)
            l.id: l.copyWith(
              added: l.added.add(shift),
              updated: l.updated.add(shift),
            ),
        },
      ).files,
    );
  }
  stdout.writeln(hub.url);
}
