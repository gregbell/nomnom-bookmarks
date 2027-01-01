import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'folder.dart' show blobSha;

/// Why GitHub could not be used just now. Links are safe on this device in
/// every one of these cases.
sealed class GitHubProblem implements Exception {
  const GitHubProblem();
}

class Offline extends GitHubProblem {
  const Offline();
  @override
  String toString() => 'GitHub could not be reached';
}

class SignedOut extends GitHubProblem {
  const SignedOut();
  @override
  String toString() => 'The GitHub sign-in has ended';
}

class NoAccess extends GitHubProblem {
  const NoAccess(this.what);
  final String what;
  @override
  String toString() => 'NomNom cannot open $what';
}

class TooManyRequests extends GitHubProblem {
  const TooManyRequests(this.until);
  final DateTime until;
  @override
  String toString() => 'GitHub asked NomNom to wait';
}

class GitHubTrouble extends GitHubProblem {
  const GitHubTrouble(this.status, this.what);
  final int status;
  final String what;
  @override
  String toString() => 'GitHub answered $status to $what';
}

/// The bookmarks repo is from a newer version of the app.
class NewerFormat extends GitHubProblem {
  const NewerFormat(this.format);
  final int format;
  @override
  String toString() => 'The bookmarks repo uses format $format';
}

/// Takes what is needed out of an answer. A proxy or a hotel's sign-in page can
/// answer "fine" with something that is not from GitHub at all.
T understand<T>(String what, T Function() read) {
  try {
    return read();
  } on Error {
    throw GitHubTrouble(200, what);
  }
}

typedef Answer = ({
  int status,
  Object? json,
  Uint8List bytes,
  HttpHeaders headers,
});

/// Calls GitHub's API with one person's token.
class GitHub {
  GitHub({
    required this.token,
    this.refresh,
    String? api,
    HttpClient? client,
    this.timeout = const Duration(seconds: 30),
  }) : api = api ?? 'https://api.github.com',
       _client = client ?? HttpClient();

  /// The current access token, or null when signed out.
  final Future<String?> Function() token;

  /// Gets a new token after GitHub refused one, or null when signed out.
  final Future<String?> Function(String refused)? refresh;
  final String api;
  final Duration timeout;
  final HttpClient _client;

  void close() => _client.close(force: true);

  /// Sends a request. Answers with a status in [allow] come back as they are,
  /// and every other failure becomes a [GitHubProblem].
  Future<Answer> send(
    String method,
    String path, {
    Object? body,
    Map<String, String> headers = const {},
    Set<int> allow = const {},
  }) async {
    var key = await token();
    if (key == null) throw const SignedOut();
    var answer = await _once(method, path, key, body, headers);
    if (answer.status == 401) {
      key = await refresh?.call(key);
      if (key == null) throw const SignedOut();
      answer = await _once(method, path, key, body, headers);
      if (answer.status == 401) throw const SignedOut();
    }
    final status = answer.status;
    if (status < 300) return answer;
    // Before [allow]: a 403 can also mean "not so fast".
    final wait = _waitUntil(answer);
    if (wait != null) throw TooManyRequests(wait);
    if (allow.contains(status)) return answer;
    if (status == 403 || status == 404) throw NoAccess(path);
    throw GitHubTrouble(status, '$method $path');
  }

  /// Sends a request and takes the answer apart with [read].
  Future<T> ask<T>(
    String method,
    String path,
    T Function(dynamic json) read, {
    Object? body,
  }) async {
    final answer = await send(method, path, body: body);
    return understand('$method $path', () => read(answer.json));
  }

  Future<Answer> _once(
    String method,
    String path,
    String key,
    Object? body,
    Map<String, String> headers,
  ) async {
    try {
      final request = await _client
          .openUrl(method, Uri.parse('$api$path'))
          .timeout(timeout);
      request.followRedirects = method == 'GET';
      request.headers
        ..set('Accept', 'application/vnd.github+json')
        ..set('X-GitHub-Api-Version', '2022-11-28')
        ..set('User-Agent', 'NomNom-Bookmarks')
        ..set('Authorization', 'Bearer $key');
      headers.forEach(request.headers.set);
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.add(utf8.encode(jsonEncode(body)));
      }
      final response = await request.close().timeout(timeout);
      final bytes = await _all(response).timeout(timeout);
      final isJson =
          response.headers.contentType?.subType.contains('json') ?? false;
      return (
        status: response.statusCode,
        json: isJson && bytes.isNotEmpty
            ? jsonDecode(utf8.decode(bytes))
            : null,
        bytes: bytes,
        headers: response.headers,
      );
    } on IOException {
      throw const Offline();
    } on TimeoutException {
      throw const Offline();
    } on FormatException {
      throw GitHubTrouble(200, '$method $path');
    }
  }

  /// Until when GitHub wants to be left alone, on this device's clock, or null
  /// when that is not what it says.
  static DateTime? _waitUntil(Answer answer) {
    final (:status, :json, bytes: _, :headers) = answer;
    if (status != 403 && status != 429) return null;
    final now = DateTime.now();
    final after = int.tryParse(headers.value('retry-after') ?? '');
    if (after != null) return now.add(Duration(seconds: after));
    const minute = Duration(minutes: 1);
    final reset = int.tryParse(headers.value('x-ratelimit-reset') ?? '');
    if (reset != null && headers.value('x-ratelimit-remaining') == '0') {
      // By GitHub's clock. This one can be wrong by minutes.
      final theirs = _dateOf(headers) ?? now;
      final wait = DateTime.fromMillisecondsSinceEpoch(reset * 1000)
          .difference(theirs);
      return now.add(wait > Duration.zero ? wait : minute);
    }
    // For too much at once there is not always a header. Then a minute is the
    // least that GitHub asks for.
    final isLimit = RegExp('rate[ -]limit').hasMatch(jsonEncode(json));
    return status == 429 || isLimit ? now.add(minute) : null;
  }

  static DateTime? _dateOf(HttpHeaders headers) {
    try {
      return headers.date;
    } on FormatException {
      return null;
    }
  }
}

Future<Uint8List> _all(Stream<List<int>> stream) async {
  final out = BytesBuilder(copy: false);
  await stream.forEach(out.add);
  return out.takeBytes();
}

/// What `nomnom.json` says: how the files are written, and for which app.
class Marker {
  const Marker({this.format = 1, this.app});

  /// What cannot be read says nothing, so neither that it is newer nor that it
  /// belongs to another app.
  factory Marker.read(List<int> bytes) {
    try {
      final json = jsonDecode(utf8.decode(bytes)) as Map;
      return Marker(
        format: switch (json['format']) {
          final int format => format,
          _ => 1,
        },
        app: json['app'],
      );
    } on FormatException {
      return const Marker();
    } on TypeError {
      return const Marker();
    }
  }

  final int format;
  final Object? app;

  /// NomNom Bookmarks was the first one and does not write its name. The other
  /// NomNom apps do.
  bool get isBookmarks => app == null || app == 'bookmarks';
}

/// What the head of the branch has to do with a commit.
enum Seen {
  /// The commit is in its history.
  inside,

  /// The commit is newer, and was made on top of it.
  ahead,

  /// The two went different ways, or the repo does not know the commit.
  apart,
}

/// One bookmarks repo.
class Repo {
  Repo(this.github, {required this.name, this.branch = 'main'});

  final GitHub github;

  /// `owner/name`
  final String name;
  final String branch;

  String? _etag, _head;
  final _roots = <String, List<Map<String, dynamic>>>{};
  final _rootShas = <String, String>{};

  /// The newest commit on the branch.
  Future<String> head() async {
    final answer = await github.send(
      'GET',
      '/repos/$name/git/ref/heads/${_escape(branch)}',
      headers: {'If-None-Match': ?_etag},
      allow: {304},
    );
    if (answer.status == 304) return _head!;
    final dynamic json = answer.json;
    _head = understand('the branch', () => json['object']['sha'] as String);
    _etag = answer.headers.value('etag');
    return _head!;
  }

  Future<List<Map<String, dynamic>>> _root(String commit) async {
    final known = _roots[commit];
    if (known != null) return known;
    final tree = await _tree(commit);
    _roots.clear();
    _rootShas
      ..clear()
      ..[commit] = tree.$1;
    return _roots[commit] = tree.$2;
  }

  Future<(String, List<Map<String, dynamic>>)> _tree(String sha) =>
      github.ask('GET', '/repos/$name/git/trees/$sha', (json) {
        // With entries left out, their links would look deleted.
        if (json['truncated'] == true) throw StateError('Not the whole folder');
        return (
          json['sha'] as String,
          [
            for (final entry in json['tree'] as List)
              {
                for (final key in const ['path', 'type', 'sha'])
                  key: entry[key] as String,
              },
          ],
        );
      });

  /// Year files at [commit]: path to blob sha.
  Future<Map<String, String>> yearFiles(String commit) async {
    final folder = (await _root(commit))
        .where((e) => e['path'] == 'bookmarks' && e['type'] == 'tree')
        .firstOrNull;
    if (folder == null) return {};
    final (_, entries) = await _tree(folder['sha'] as String);
    return {
      for (final entry in entries)
        if (entry['type'] == 'blob')
          'bookmarks/${entry['path']}': entry['sha'] as String,
    };
  }

  /// What `nomnom.json` says, or null when that file is not there.
  Future<Marker?> marker(String commit) async {
    final entry = (await _root(commit))
        .where((e) => e['path'] == 'nomnom.json' && e['type'] == 'blob')
        .firstOrNull;
    if (entry == null) return null;
    return Marker.read(await blob(entry['sha'] as String));
  }

  /// A file by the name Git gives its contents, so anything else is noticed.
  /// Taken for the real file, it would make every link in it look deleted.
  Future<Uint8List> blob(String sha) async {
    final answer = await github.send(
      'GET',
      '/repos/$name/git/blobs/$sha',
      headers: {'Accept': 'application/vnd.github.raw+json'},
    );
    if (blobSha(answer.bytes) != sha) throw GitHubTrouble(200, 'a file');
    return answer.bytes;
  }

  /// Makes a commit on top of [parent] without moving the branch. A null value
  /// in [changes] deletes that file.
  Future<String> commit({
    required String parent,
    required Map<String, List<int>?> changes,
    required String message,
  }) async {
    await _root(parent);
    final tree = [
      for (final MapEntry(key: path, value: bytes) in changes.entries)
        {
          'path': path,
          'mode': '100644',
          'type': 'blob',
          'sha': bytes == null ? null : await _upload(bytes),
        },
    ];
    final made = await github.ask(
      'POST',
      '/repos/$name/git/trees',
      _sha,
      body: {'base_tree': _rootShas[parent], 'tree': tree},
    );
    return github.ask(
      'POST',
      '/repos/$name/git/commits',
      _sha,
      body: {
        'message': message,
        'tree': made,
        'parents': [parent],
      },
    );
  }

  static String _sha(dynamic json) => json['sha'] as String;

  Future<String> _upload(List<int> bytes) => github.ask(
    'POST',
    '/repos/$name/git/blobs',
    _sha,
    body: {'content': base64.encode(bytes), 'encoding': 'base64'},
  );

  /// Moves the branch to [commit], never by force. False when someone else
  /// pushed first.
  Future<bool> move(String commit) async {
    final answer = await github.send(
      'PATCH',
      '/repos/$name/git/refs/heads/${_escape(branch)}',
      body: {'sha': commit, 'force': false},
      allow: {409, 422},
    );
    return answer.status < 300;
  }

  /// What [head] has to do with [commit], which this device has seen or made.
  Future<Seen> seen(String commit, {required String head}) async {
    if (commit == head) return Seen.inside;
    final answer = await github.send(
      'GET',
      '/repos/$name/compare/$commit...$head?per_page=1',
      allow: {404, 422},
    );
    if (answer.status >= 300) return Seen.apart;
    final dynamic json = answer.json;
    return switch (understand('a comparison', () => json['status'] as String)) {
      'ahead' || 'identical' => Seen.inside,
      'behind' => Seen.ahead,
      _ => Seen.apart,
    };
  }

  static String _escape(String branch) =>
      branch.split('/').map(Uri.encodeComponent).join('/');
}
