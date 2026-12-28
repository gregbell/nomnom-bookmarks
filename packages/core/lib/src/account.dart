import 'dart:convert';

import 'folder.dart';
import 'github.dart';
import 'sign_in.dart';

/// Where the sign-in is kept: the system keychain, or memory if there is none.
abstract interface class SecretStore {
  Future<String?> read();
  Future<void> write(String secret);
  Future<void> delete();
}

/// For when there is no keychain. Forgotten when the app closes.
class MemoryStore implements SecretStore {
  String? _secret;
  @override
  Future<String?> read() async => _secret;
  @override
  Future<void> write(String secret) async => _secret = secret;
  @override
  Future<void> delete() async => _secret = null;
}

typedef RepoInfo = ({String name, String page, bool private, String branch});

/// The signed-in person, and finding or making their bookmarks repo.
///
/// The app and the `nomnom` command share one sign-in, and renewing it ends the
/// old one. So everything here that talks to GitHub takes the sync lock.
class Account {
  Account({
    required this.folder,
    required this.store,
    required this.signIn,
    this.renews = true,
    this.template = 'gregbell/nomnom-template',
  }) {
    github = GitHub(token: _token, refresh: _replace, api: signIn.api);
  }

  final Folder folder;
  final SecretStore store;
  final SignIn signIn;

  /// False for the part of a phone app that opens over other apps. Renewing
  /// replaces the pair, and the main app would be left with one that is over.
  final bool renews;
  final String template;
  late final GitHub github;

  Tokens? _last;

  Future<bool> get signedIn async => Tokens.decode(await store.read()) != null;

  Future<void> keep(Tokens tokens) => folder.syncWhenFree(() => _keep(tokens));

  Future<void> _keep(Tokens tokens) async {
    _last = tokens;
    await store.write(tokens.encode());
  }

  /// Forgets the sign-in on this device. Links stay.
  Future<void> signOut() => folder.syncWhenFree(() async {
    final tokens = Tokens.decode(await store.read());
    _last = null;
    await store.delete();
    if (tokens != null) await signIn.end(tokens);
  });

  // Both of these run while the caller holds the sync lock.

  Future<String?> _token() async {
    // Read it every time: the other program may have renewed it.
    final tokens = _last = Tokens.decode(await store.read());
    if (tokens == null) return null;
    return tokens.stale ? _replace(tokens.access) : tokens.access;
  }

  Future<String?>? _renewing;

  /// Several requests can be refused at once. Only the first gets a new pair.
  Future<String?> _replace(String refused) async {
    if (!renews) return null;
    final waiting = _renewing;
    if (waiting != null) return waiting;
    if (_last case final now? when now.access != refused) return now.access;
    try {
      return await (_renewing = _renew());
    } finally {
      _renewing = null;
    }
  }

  Future<String?> _renew() async {
    final old = _last;
    if (old == null) return null;
    final tokens = await signIn.renew(old);
    if (tokens == null) return null;
    await _keep(tokens);
    return tokens.access;
  }

  /// The person's GitHub name and number.
  Future<({String login, int id})> person() => folder.syncWhenFree(() async {
    final json = (await github.send('GET', '/user')).json as Map;
    return (login: json['login'] as String, id: json['id'] as int);
  });

  /// Whether NomNom is installed on this account, and every repo it can open
  /// that has a `nomnom.json`. [others] are open to it but have none.
  Future<({bool installed, List<RepoInfo> bookmarks, List<RepoInfo> others})>
  repos() => folder.syncWhenFree(() async {
    final answer = await github.send('GET', '/user/installations?per_page=100');
    final installs = (answer.json as Map)['installations'] as List;
    final bookmarks = <RepoInfo>[], others = <RepoInfo>[];
    for (final install in installs) {
      for (var page = 1; page <= 10; page++) {
        final answer = await github.send(
          'GET',
          '/user/installations/${install['id']}/repositories?per_page=100&page=$page',
        );
        final found = (answer.json as Map)['repositories'] as List;
        final infos = found.cast<Map<String, dynamic>>().map(_info).toList();
        // A few at a time: someone may have given the app every repo they own.
        for (var i = 0; i < infos.length; i += 8) {
          final some = infos.skip(i).take(8).toList();
          final has = await Future.wait(some.map((r) => _hasMarker(r.name)));
          for (final (j, info) in some.indexed) {
            (has[j] ? bookmarks : others).add(info);
          }
        }
        if (found.length < 100) break;
      }
    }
    return (
      installed: installs.isNotEmpty,
      bookmarks: bookmarks,
      others: others,
    );
  });

  static RepoInfo _info(Map<String, dynamic> json) => (
    name: json['full_name'] as String,
    page: json['html_url'] as String,
    private: json['private'] as bool,
    branch: json['default_branch'] as String? ?? 'main',
  );

  Future<bool> _hasMarker(String repo) async {
    final answer = await github.send(
      'GET',
      '/repos/$repo/contents/nomnom.json',
      headers: {'Accept': 'application/vnd.github.raw+json'},
      allow: {403, 404, 409},
    );
    return answer.status == 200;
  }

  /// Whether other people can see [repo]. Null when GitHub cannot be asked.
  Future<bool?> isPublic(String repo) async {
    try {
      return await folder.syncWhenFree(() async {
        final json = (await github.send('GET', '/repos/$repo')).json as Map;
        return json['private'] == false;
      });
    } on GitHubProblem {
      return null;
    }
  }

  /// Makes a private repo from the template. Only ever after a tap.
  Future<RepoInfo> create(String owner, {String name = 'bookmarks'}) =>
      folder.syncWhenFree(() async {
        final made = await github.send(
          'POST',
          '/repos/$template/generate',
          body: {
            'owner': owner,
            'name': name,
            'private': true,
            'description': 'My bookmarks, kept by NomNom',
          },
        );
        final info = _info(made.json as Map<String, dynamic>);
        // GitHub fills the new repo a moment after it answers.
        for (var i = 0; i < 20 && !await _hasMarker(info.name); i++) {
          await Future<void>.delayed(const Duration(milliseconds: 500));
        }
        return info;
      });

  /// Adds `nomnom.json` to a repo that has none, and touches nothing else.
  /// Works in an empty repo too, where Git's own calls do not.
  Future<void> addMarker(RepoInfo repo) => folder.syncWhenFree(() async {
    await github.send(
      'PUT',
      '/repos/${repo.name}/contents/nomnom.json',
      body: {
        'message': 'Set up NomNom',
        'content': base64.encode(utf8.encode('{"format":1}\n')),
      },
    );
  });

  void close() => github.close();
}
