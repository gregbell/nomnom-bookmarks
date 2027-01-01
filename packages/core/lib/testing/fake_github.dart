/// A small GitHub for tests: real enough that nothing in the app knows the
/// difference. It keeps commits and trees like Git does, refuses moves that are
/// not fast-forward, ends old tokens on refresh, and can fail on demand.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import '../src/folder.dart' show blobSha;

class FakeRepo {
  FakeRepo(this.owner, this.name, {this.private = true});

  final String owner, name;
  bool private;

  /// The only branch, and so the default one.
  String branch = 'main';
  final blobs = <String, List<int>>{};
  final trees = <String, Map<String, ({String type, String sha})>>{};
  final commits =
      <String, ({String tree, List<String> parents, String message})>{};
  String? head;

  String get fullName => '$owner/$name';

  String addBlob(List<int> bytes) {
    final sha = blobSha(bytes);
    blobs[sha] = bytes;
    return sha;
  }

  String addTree(Map<String, ({String type, String sha})> entries) {
    final text = (entries.keys.toList()..sort())
        .map((k) => '$k ${entries[k]!.type} ${entries[k]!.sha}')
        .join('\n');
    final sha = sha1.convert(utf8.encode('tree $text')).toString();
    trees[sha] = entries;
    return sha;
  }

  String addCommit(String tree, List<String> parents, String message) {
    final sha = sha1
        .convert(
          utf8.encode('commit $tree $parents $message ${commits.length}'),
        )
        .toString();
    commits[sha] = (tree: tree, parents: parents, message: message);
    return sha;
  }

  /// Applies path changes (null deletes) to a tree, one folder deep.
  String changeTree(String? from, Map<String, String?> blobsByPath) {
    final root = {...?trees[from]};
    for (final MapEntry(key: path, value: sha) in blobsByPath.entries) {
      final parts = path.split('/');
      if (parts.length == 1) {
        sha == null ? root.remove(path) : root[path] = (type: 'blob', sha: sha);
        continue;
      }
      final folder = {...?trees[root[parts[0]]?.sha]};
      sha == null
          ? folder.remove(parts[1])
          : folder[parts[1]] = (type: 'blob', sha: sha);
      folder.isEmpty
          ? root.remove(parts[0])
          : root[parts[0]] = (type: 'tree', sha: addTree(folder));
    }
    return addTree(root);
  }

  /// Someone edits files on github.com. A null value deletes the file.
  void push(Map<String, List<int>?> files, {String message = 'By hand'}) {
    final tree = changeTree(commits[head]?.tree, {
      for (final e in files.entries)
        e.key: e.value == null ? null : addBlob(e.value!),
    });
    head = addCommit(tree, [?head], message);
  }

  Map<String, List<int>> get files {
    final out = <String, List<int>>{};
    for (final e in trees[commits[head]!.tree]!.entries) {
      if (e.value.type == 'blob') {
        out[e.key] = blobs[e.value.sha]!;
      } else {
        for (final f in trees[e.value.sha]!.entries) {
          out['${e.key}/${f.key}'] = blobs[f.value.sha]!;
        }
      }
    }
    return out;
  }

  bool isAncestor(String old, String? of) {
    final queue = [?of];
    final seen = <String>{};
    while (queue.isNotEmpty) {
      final sha = queue.removeLast();
      if (sha == old) return true;
      if (seen.add(sha)) queue.addAll(commits[sha]?.parents ?? const []);
    }
    return false;
  }

  /// Commit messages, newest first.
  List<String> get log {
    final out = <String>[];
    for (var at = head; at != null; at = commits[at]!.parents.firstOrNull) {
      out.add(commits[at]!.message);
    }
    return out;
  }
}

/// How a request should go wrong. [lost] means GitHub does the work and then
/// the reply never arrives.
enum Fault { offline, lost }

class FakeGitHub {
  FakeGitHub._(this._server) {
    _server.listen(_handle);
  }

  static Future<FakeGitHub> start({int port = 0}) async =>
      FakeGitHub._(await HttpServer.bind(InternetAddress.loopbackIPv4, port));

  final HttpServer _server;
  String get url => 'http://127.0.0.1:${_server.port}';
  Future<void> stop() => _server.close(force: true);

  static const clientId = 'fake-id', clientSecret = 'fake-secret';

  /// The person whose account this is.
  String login = 'greg';

  /// Everyone has a number of their own.
  int get id => _ids.putIfAbsent(login, () => 719 + _ids.length);
  final _ids = {'greg': 719};
  final repos = <String, FakeRepo>{};

  /// Whether the app is installed, and which repos it can open.
  bool installed = true;
  final granted = <String>{};

  final live = <String>{'token'};
  final refreshable = <String>{};
  int refreshes = 0;
  final requests = <String>[];

  /// Decides for each request ("POST /repos/…") whether it fails.
  Fault? Function(String request)? fault;

  /// Runs just before the branch moves, for example to let someone else in.
  void Function()? beforeMove;

  /// When set, every API call gets this status.
  int? alwaysAnswer;

  /// What a request ("GET /repos/…") gets instead of its answer. Null lets it
  /// through.
  ({int status, Object? json, Map<String, String> headers})? Function(
    String request,
  )?
  instead;

  /// The head that GitHub answers with while this is set: GitHub has many copies,
  /// and one of them can be a moment behind.
  String? oldHead;

  /// Bytes to send instead of any file, like a proxy that blocks something.
  List<int>? insteadOfFiles;

  /// Repos that were renamed: old name to new name. GitHub sends people on.
  final renamed = <String, String>{};

  int _count = 0;
  final _codes = <String, ({String challenge, String redirect})>{};
  final _devices = <String, int>{};

  FakeRepo addRepo(String name, {bool private = true, bool grant = true}) {
    final repo = FakeRepo(login, name, private: private);
    repos[repo.fullName] = repo;
    if (grant) granted.add(repo.fullName);
    return repo;
  }

  /// A repo with the starter files in it.
  FakeRepo addBookmarksRepo([String name = 'bookmarks']) => addRepo(name)
    ..push({
      'README.md': utf8.encode('# Bookmarks\n'),
      'nomnom.json': utf8.encode('{"format":1}\n'),
    }, message: 'Initial commit');

  Map<String, Object> _issue() {
    _count++;
    live.add('access$_count');
    refreshable.add('refresh$_count');
    return {
      'access_token': 'access$_count',
      'expires_in': 28800,
      'refresh_token': 'refresh$_count',
      'refresh_token_expires_in': 15724800,
      'token_type': 'bearer',
    };
  }

  Future<void> _handle(HttpRequest request) async {
    final body = await utf8.decodeStream(request);
    final line = '${request.method} ${request.uri.path}';
    requests.add(line);
    final fault = this.fault?.call(line);
    if (fault == Fault.offline) return await _drop(request);
    final out = request.response;
    try {
      final (status, answer) = _answer(request, body);
      if (fault == Fault.lost) return await _drop(request);
      out.statusCode = status;
      if (answer is List<int>) {
        out.headers.contentType = ContentType.binary;
        out.add(answer);
      } else if (answer is Uri) {
        out.headers.set('Location', '$answer');
      } else if (answer != null) {
        out.headers.contentType = ContentType.json;
        out.write(jsonEncode(answer));
      }
    } catch (error) {
      out.statusCode = 500;
      out.write('$error');
    }
    await out.close();
  }

  Future<void> _drop(HttpRequest request) async =>
      (await request.response.detachSocket(writeHeaders: false)).destroy();

  (int, Object?) _answer(HttpRequest request, String body) {
    final path = request.uri.path;
    final query = request.uri.queryParameters;
    if (path.startsWith('/login/')) return _signIn(request, body);
    if (alwaysAnswer case final status?) {
      if (status == 429) request.response.headers.set('Retry-After', '90');
      return (status, {'message': 'As you asked'});
    }
    final auth = request.headers.value('authorization') ?? '';
    if (!live.contains(auth.replaceFirst('Bearer ', ''))) {
      return (401, {'message': 'Bad credentials'});
    }
    if (instead?.call('${request.method} $path') case final answer?) {
      answer.headers.forEach(request.response.headers.set);
      return (answer.status, answer.json);
    }
    final json = body.isEmpty ? null : jsonDecode(body);
    if (path == '/user') return (200, {'login': login, 'id': id});
    if (path == '/user/installations') {
      return (
        200,
        {
          'installations': [
            if (installed)
              {
                'id': 1,
                'account': {'login': login},
              },
          ],
        },
      );
    }
    if (path == '/user/installations/1/repositories') {
      final page = int.parse(query['page'] ?? '1');
      return (
        200,
        {
          'repositories': [
            if (page == 1)
              for (final name in granted) _describe(repos[name]!),
          ],
        },
      );
    }
    final match = RegExp(r'^/repos/([^/]+/[^/]+)(/.*)?$').firstMatch(path);
    if (renamed[match?[1]] case final now?) {
      return (
        request.method == 'GET' ? 301 : 307,
        Uri.parse('$url/repos/$now${match![2] ?? ''}'),
      );
    }
    final repo = repos[match?[1]];
    final rest = match?[2] ?? '';
    if (request.method == 'POST' && rest == '/generate' && repo != null) {
      final made = FakeRepo(login, json['name'], private: json['private']);
      if (!installed) return (403, {'message': 'Not installed'});
      if (repos.containsKey(made.fullName)) {
        return (422, {'message': 'Name already exists'});
      }
      made.push(repo.files, message: 'Initial commit');
      repos[made.fullName] = made;
      granted.add(made.fullName);
      return (201, _describe(made));
    }
    if (repo == null || !granted.contains(repo.fullName)) {
      return (404, {'message': 'Not Found'});
    }
    return _repo(request, repo, rest, json);
  }

  Map<String, Object?> _describe(FakeRepo repo) => {
    'full_name': repo.fullName,
    'name': repo.name,
    'private': repo.private,
    'default_branch': repo.branch,
    'html_url': 'https://github.com/${repo.fullName}',
    'owner': {'login': repo.owner},
  };

  (int, Object?) _repo(
    HttpRequest request,
    FakeRepo repo,
    String rest,
    dynamic json,
  ) {
    final last = rest.split('/').last;
    final empty = (409, {'message': 'Git Repository is empty.'});
    switch ((request.method, rest)) {
      case ('GET', ''):
        return (200, _describe(repo));
      case ('GET', _) when rest == '/git/ref/heads/${repo.branch}':
        final head = oldHead ?? repo.head;
        if (head == null) return empty;
        final etag = '"$head"';
        if (request.headers.value('if-none-match') == etag) return (304, null);
        request.response.headers.set('ETag', etag);
        return (
          200,
          {
            'object': {'sha': head},
          },
        );
      case ('PATCH', _) when rest == '/git/refs/heads/${repo.branch}':
        if (json['force'] != false) throw StateError('Never by force');
        beforeMove?.call();
        final sha = json['sha'] as String;
        if (!repo.isAncestor(repo.head!, sha)) {
          return (422, {'message': 'Update is not a fast forward'});
        }
        repo.head = sha;
        return (
          200,
          {
            'object': {'sha': sha},
          },
        );
      case ('POST', '/git/blobs'):
        return (201, {'sha': repo.addBlob(base64.decode(json['content']))});
      case ('POST', '/git/trees'):
        final changes = {
          for (final e in json['tree'] as List)
            e['path'] as String: e['sha'] as String?,
        };
        if (!repo.trees.containsKey(json['base_tree'])) return (404, {});
        return (201, {'sha': repo.changeTree(json['base_tree'], changes)});
      case ('POST', '/git/commits'):
        final parents = (json['parents'] as List).cast<String>();
        return (
          201,
          {'sha': repo.addCommit(json['tree'], parents, json['message'])},
        );
      case ('GET', _) when rest.startsWith('/git/trees/'):
        final sha = repo.commits[last]?.tree ?? last;
        final tree = repo.trees[sha];
        if (tree == null) return (404, {});
        return (
          200,
          {
            'sha': sha,
            'tree': [
              for (final e in tree.entries)
                {'path': e.key, 'type': e.value.type, 'sha': e.value.sha},
            ],
          },
        );
      case ('GET', _) when rest.startsWith('/git/blobs/'):
        final bytes = insteadOfFiles ?? repo.blobs[last];
        return bytes == null ? (404, {}) : (200, bytes);
      case ('GET', _) when rest.startsWith('/compare/'):
        final [old, head] = last.split('...');
        if (!repo.commits.containsKey(old)) return (404, {});
        return (
          200,
          {
            'status': old == head
                ? 'identical'
                : repo.isAncestor(old, head)
                ? 'ahead'
                : repo.isAncestor(head, old)
                ? 'behind'
                : 'diverged',
          },
        );
      case ('GET', _) when rest.startsWith('/contents/'):
        if (repo.head == null) return (404, {});
        final file = repo.files[rest.substring('/contents/'.length)];
        return file == null ? (404, {}) : (200, file);
      case ('PUT', _) when rest.startsWith('/contents/'):
        repo.push({
          rest.substring('/contents/'.length): base64.decode(json['content']),
        }, message: json['message']);
        return (201, {});
    }
    return (404, {'message': 'Not Found'});
  }

  (int, Object?) _signIn(HttpRequest request, String body) {
    final q = request.uri.queryParameters;
    final form = Uri.splitQueryString(body);
    switch (request.uri.path) {
      case '/login/oauth/authorize':
        const registered = {'http://127.0.0.1:47823/callback', 'nomnom://auth'};
        final redirect = q['redirect_uri']!;
        if (!registered.contains(redirect)) return (404, null);
        final code = 'code${++_count}';
        _codes[code] = (challenge: q['code_challenge']!, redirect: redirect);
        return (
          302,
          Uri.parse(redirect)
              .replace(queryParameters: {'code': code, 'state': q['state']}),
        );
      case '/login/device/code':
        _devices['device'] = 0;
        return (
          200,
          {
            'device_code': 'device',
            'user_code': 'ABCD-1234',
            'verification_uri': 'https://github.com/login/device',
            'expires_in': 900,
            'interval': 0,
          },
        );
      case '/login/oauth/access_token':
        return (200, _token(form));
    }
    return (404, null);
  }

  Map<String, Object> _token(Map<String, String> form) {
    if (form['client_id'] != clientId) {
      return {'error': 'incorrect_client_credentials'};
    }
    if (form['device_code'] case final device?) {
      final polls = _devices[device];
      if (polls == null) return {'error': 'expired_token'};
      _devices[device] = polls + 1;
      return polls == 0 ? {'error': 'authorization_pending'} : _issue();
    }
    if (form['client_secret'] != clientSecret) {
      return {'error': 'incorrect_client_credentials'};
    }
    if (form['grant_type'] == 'refresh_token') {
      final old = form['refresh_token']!;
      if (!refreshable.remove(old)) return {'error': 'bad_refresh_token'};
      live.remove(old.replaceFirst('refresh', 'access'));
      refreshes++;
      return _issue();
    }
    final code = _codes.remove(form['code']);
    final challenge = base64Url
        .encode(sha256.convert(ascii.encode(form['code_verifier'] ?? '')).bytes)
        .replaceAll('=', '');
    if (code == null ||
        code.challenge != challenge ||
        code.redirect != form['redirect_uri']) {
      return {'error': 'bad_verification_code'};
    }
    return _issue();
  }
}
