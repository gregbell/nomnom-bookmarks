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

  Future<bool> get signedIn async => await _tokens() != null;

  Future<void> keep(Tokens tokens) => folder.syncWhenFree(() async {
    await store.write(tokens.encode());
    _unsaved = null;
  });

  /// Forgets the sign-in on this device. For the links, see [Folder.leave].
  Future<void> signOut() => folder.syncWhenFree(() async {
    final tokens = await _tokens();
    await store.delete();
    _unsaved = null;
    if (tokens != null) await signIn.end(tokens);
  });

  /// A new pair that the keychain would not take, and the access token of the one
  /// that is still in there. That one is over, so without this the sign-in would
  /// be over too.
  ({String stored, Tokens tokens})? _unsaved;

  /// The sign-in. Read from the keychain every time, because the other program
  /// may have renewed it.
  Future<Tokens?> _tokens() async {
    final stored = Tokens.decode(await store.read());
    final unsaved = _unsaved;
    if (unsaved == null || stored?.access != unsaved.stored) return stored;
    await _store(unsaved.tokens, over: unsaved.stored);
    return unsaved.tokens;
  }

  Future<void> _store(Tokens tokens, {required String over}) async {
    try {
      await store.write(tokens.encode());
      _unsaved = null;
    } on Exception {
      // It is locked, perhaps. Tried again each time that the tokens are needed.
      _unsaved = (stored: over, tokens: tokens);
    }
  }

  // All of these run while the caller holds the sync lock.

  Future<String?> _token() async {
    final tokens = await _tokens();
    if (tokens == null) return null;
    return tokens.stale ? _replace(tokens.access) : tokens.access;
  }

  Future<String?>? _renewing;

  /// Several requests can be refused at once. Only the first gets a new pair.
  Future<String?> _replace(String refused) async {
    if (!renews) return null;
    return _renewing ??= _renew(refused).whenComplete(() => _renewing = null);
  }

  Future<String?> _renew(String refused) async {
    final old = await _tokens();
    if (old == null || old.access != refused) return old?.access;
    final tokens = await signIn.renew(old);
    if (tokens == null) return null;
    await _store(tokens, over: _unsaved?.stored ?? old.access);
    return tokens.access;
  }

  /// The person's GitHub name and number.
  Future<Person> person() => folder.syncWhenFree(
    () => github.ask(
      'GET',
      '/user',
      (json) => (login: json['login'] as String, id: json['id'] as int),
    ),
  );

  /// Whether NomNom is installed on this account, and every repo it can open
  /// that has bookmarks in it. [others] are open to it but are not set up. A repo
  /// of another NomNom app is in neither.
  Future<({bool installed, List<RepoInfo> bookmarks, List<RepoInfo> others})>
  repos() => folder.syncWhenFree(() async {
    final installs = await github.ask(
      'GET',
      '/user/installations?per_page=100',
      (json) => [
        for (final one in json['installations'] as List) one['id'] as int,
      ],
    );
    final bookmarks = <RepoInfo>[], others = <RepoInfo>[];
    for (final install in installs) {
      for (var page = 1; page <= 10; page++) {
        final infos = await github.ask(
          'GET',
          '/user/installations/$install/repositories?per_page=100&page=$page',
          (json) => [
            for (final repo in json['repositories'] as List) _info(repo),
          ],
        );
        // A few at a time: someone may have given the app every repo they own.
        for (var i = 0; i < infos.length; i += 8) {
          final some = infos.skip(i).take(8).toList();
          final has = await Future.wait(some.map((r) => _marker(r.name)));
          for (final (j, info) in some.indexed) {
            if (has[j] == null) others.add(info);
            if (has[j]?.isBookmarks ?? false) bookmarks.add(info);
          }
        }
        if (infos.length < 100) break;
      }
    }
    return (
      installed: installs.isNotEmpty,
      bookmarks: bookmarks,
      others: others,
    );
  });

  static RepoInfo _info(dynamic json) => (
    name: json['full_name'] as String,
    page: json['html_url'] as String,
    private: json['private'] as bool,
    branch: json['default_branch'] as String? ?? 'main',
  );

  Future<Marker?> _marker(String repo) async {
    final answer = await github.send(
      'GET',
      '/repos/$repo/contents/nomnom.json',
      headers: {'Accept': 'application/vnd.github.raw+json'},
      allow: {403, 404, 409},
    );
    return answer.status == 200 ? Marker.read(answer.bytes) : null;
  }

  /// Looks one repo up. GitHub also knows it by names it had before.
  Future<RepoInfo> find(String repo) =>
      folder.syncWhenFree(() => github.ask('GET', '/repos/$repo', _info));

  /// Whether other people can see [repo]. Null when GitHub cannot be asked.
  Future<bool?> isPublic(String repo) async {
    try {
      return !(await find(repo)).private;
    } on GitHubProblem {
      return null;
    }
  }

  /// Makes a private repo from the template. Only ever after a tap.
  Future<RepoInfo> create(String owner, {String name = 'bookmarks'}) =>
      folder.syncWhenFree(() async {
        final info = await github.ask(
          'POST',
          '/repos/$template/generate',
          _info,
          body: {
            'owner': owner,
            'name': name,
            'private': true,
            'description': 'My bookmarks, kept by NomNom',
          },
        );
        // GitHub fills the new repo a moment after it answers.
        for (var i = 0; i < 20 && await _marker(info.name) == null; i++) {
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
