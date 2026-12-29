import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'github.dart';
import 'web_address.dart';

/// One GitHub sign-in. Goes in the system keychain and nowhere else.
class Tokens {
  const Tokens({
    required this.access,
    required this.refresh,
    required this.until,
    this.viaDevice = false,
  });

  final String access;
  final String? refresh;

  /// When [access] stops working. Null when it never does.
  final DateTime? until;

  /// Signed in with a code typed on another page. Those are refreshed without
  /// the client secret.
  final bool viaDevice;

  bool get stale =>
      until != null &&
      until!.isBefore(DateTime.now().add(const Duration(minutes: 5)));

  String encode() => jsonEncode({
    'access': access,
    'refresh': refresh,
    'until': until?.toUtc().toIso8601String(),
    'via_device': viaDevice,
  });

  static Tokens? decode(String? text) {
    if (text == null) return null;
    try {
      final json = jsonDecode(text) as Map<String, dynamic>;
      return Tokens(
        access: json['access'] as String,
        refresh: json['refresh'] as String?,
        until: DateTime.tryParse(json['until'] as String? ?? ''),
        viaDevice: json['via_device'] as bool? ?? false,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  String toString() => 'Tokens(hidden)'; // so they never end up in a log
}

/// Sign-in was stopped or refused.
class SignInProblem implements Exception {
  const SignInProblem(this.reason);
  final String reason;
  @override
  String toString() => reason;
}

/// A browser sign-in that is under way.
class Attempt {
  Attempt._(this.page, this.redirect, this._state, this._verifier);

  /// The page to open in the system browser.
  final Uri page;
  final Uri redirect;
  final String _state, _verifier;

  /// Whether [link] is GitHub coming back for this attempt, and not a web page or
  /// program that only knows where NomNom waits. Some Linux tools
  /// add a slash (`nomnom://auth/`), so compare the parts.
  bool isAnswer(Uri link) =>
      link.scheme == redirect.scheme &&
      link.host == redirect.host &&
      link.port == redirect.port &&
      link.path.replaceFirst(RegExp(r'/$'), '') == redirect.path &&
      wordsOf(link)['state'] == _state;
}

typedef DeviceCode = ({
  String code,
  Uri page,
  String secret,
  Duration pause,
  DateTime until,
});

/// Signing in to GitHub. See docs/GITHUB.md.
class SignIn {
  SignIn({
    required this.clientId,
    required this.clientSecret,
    this.web = 'https://github.com',
    this.api = 'https://api.github.com',
    HttpClient? client,
  }) : _client = client ?? HttpClient();

  final String clientId, clientSecret, web, api;

  /// Without the secret only a code works.
  bool get needsCode => clientSecret.isEmpty;
  final HttpClient _client;

  /// Linux and Windows. The port has to be this one: GitHub checks it.
  static final loopback = Uri.parse('http://127.0.0.1:47823/callback');

  /// Phones and Mac.
  static final appLink = Uri.parse('nomnom://auth');

  Attempt start(Uri redirect) {
    final state = _secret(), verifier = _secret();
    final page = Uri.parse('$web/login/oauth/authorize').replace(
      queryParameters: {
        'client_id': clientId,
        'redirect_uri': '$redirect',
        'state': state,
        'scope': 'offline_access',
        'code_challenge': _base64(sha256.convert(ascii.encode(verifier)).bytes),
        'code_challenge_method': 'S256',
      },
    );
    return Attempt._(page, redirect, state, verifier);
  }

  /// Listens on this computer for GitHub coming back, only while signing in.
  /// Throws a [SocketException] when the port is taken: use [startDevice] then.
  static Future<({Future<Uri> answer, void Function() stop})> listen(
    Attempt attempt,
  ) async {
    final server = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      loopback.port,
    );
    final answer = Completer<Uri>();
    server.listen((request) async {
      final link = loopback.replace(
        path: request.uri.path,
        query: request.uri.query,
      );
      final isAnswer = attempt.isAnswer(link);
      request.response
        ..statusCode = isAnswer ? 200 : 404
        ..headers.contentType = ContentType.html
        ..write(isAnswer ? _donePage : '');
      await request.response.close();
      if (isAnswer && !answer.isCompleted) {
        answer.complete(link);
        await server.close();
      }
    });
    return (
      answer: answer.future,
      stop: () {
        unawaited(server.close(force: true));
        if (!answer.isCompleted) {
          answer.completeError(const SignInProblem('Sign-in was stopped'));
        }
      },
    );
  }

  Future<Tokens> finish(Attempt attempt, Uri link) async {
    final answer = wordsOf(link);
    if (!attempt.isAnswer(link)) {
      throw const SignInProblem('That answer was not for this sign-in');
    }
    final code = answer['code'];
    if (code == null) {
      throw const SignInProblem('GitHub sign-in was not allowed');
    }
    return _tokens({
      'client_id': clientId,
      'client_secret': clientSecret,
      'code': code,
      'redirect_uri': '${attempt.redirect}',
      'code_verifier': attempt._verifier,
    });
  }

  /// A new pair for an old one. Null when GitHub says the sign-in is over.
  /// The old pair stops working at once, so store the new one before using it.
  Future<Tokens?> renew(Tokens old) async {
    if (old.refresh == null) return null;
    try {
      return await _tokens({
        'client_id': clientId,
        if (!old.viaDevice) 'client_secret': clientSecret,
        'grant_type': 'refresh_token',
        'refresh_token': old.refresh!,
      }, viaDevice: old.viaDevice);
    } on SignInProblem {
      return null;
    }
  }

  /// For a computer with no browser, or when the port is taken.
  Future<DeviceCode> startDevice() async {
    final json = await _post('/login/device/code', {'client_id': clientId});
    return understand(
      'the code',
      () => (
        code: json['user_code'] as String,
        page: Uri.parse(json['verification_uri'] as String),
        secret: json['device_code'] as String,
        pause: Duration(seconds: json['interval'] as int),
        until: DateTime.now().add(Duration(seconds: json['expires_in'] as int)),
      ),
    );
  }

  /// Asks GitHub, no faster than it allows, until the code has been typed in.
  Future<Tokens> finishDevice(
    DeviceCode device, {
    bool Function()? stopped,
  }) async {
    var pause = device.pause;
    while (DateTime.now().isBefore(device.until)) {
      await Future<void>.delayed(pause);
      if (stopped?.call() ?? false) break;
      final Map<String, dynamic> json;
      try {
        json = await _post('/login/oauth/access_token', {
          'client_id': clientId,
          'device_code': device.secret,
          'grant_type': 'urn:ietf:params:oauth:grant-type:device_code',
        });
      } on Offline {
        continue;
      }
      switch (json['error']) {
        case null:
          return _read(json, viaDevice: true);
        case 'authorization_pending':
          break;
        case 'slow_down':
          pause += const Duration(seconds: 5);
        default:
          throw const SignInProblem('GitHub sign-in was not allowed');
      }
    }
    throw const SignInProblem('Sign-in was stopped');
  }

  /// Ends this one sign-in at GitHub. Other devices stay signed in.
  Future<void> end(Tokens tokens) async {
    if (needsCode) return; // GitHub wants the secret for this
    try {
      final request = await _client.deleteUrl(
        Uri.parse('$api/applications/$clientId/token'),
      );
      final basic = base64.encode(utf8.encode('$clientId:$clientSecret'));
      request.headers
        ..set('Authorization', 'Basic $basic')
        ..set('Accept', 'application/vnd.github+json')
        ..set('User-Agent', 'NomNom-Bookmarks')
        ..contentType = ContentType.json;
      request.write(jsonEncode({'access_token': tokens.access}));
      final response = await request.close().timeout(
        const Duration(seconds: 10),
      );
      await response.drain<void>();
    } on Exception {
      // Best effort. The token is gone from this device either way.
    }
  }

  Future<Tokens> _tokens(
    Map<String, String> form, {
    bool viaDevice = false,
  }) async {
    final json = await _post('/login/oauth/access_token', form);
    if (json['error'] != null) {
      throw const SignInProblem('GitHub sign-in was not allowed');
    }
    return _read(json, viaDevice: viaDevice);
  }

  Tokens _read(Map<String, dynamic> json, {required bool viaDevice}) =>
      understand('a sign-in', () {
        final seconds = json['expires_in'] as int?;
        return Tokens(
          access: json['access_token'] as String,
          refresh: json['refresh_token'] as String?,
          until: seconds == null
              ? null
              : DateTime.now().add(Duration(seconds: seconds)),
          viaDevice: viaDevice,
        );
      });

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, String> form,
  ) async {
    const limit = Duration(seconds: 30);
    try {
      final request = await _client
          .postUrl(Uri.parse('$web$path'))
          .timeout(limit);
      request.headers
        ..set('Accept', 'application/json')
        ..set('User-Agent', 'NomNom-Bookmarks')
        ..contentType = ContentType('application', 'x-www-form-urlencoded');
      request.write(Uri(queryParameters: form).query);
      final response = await request.close().timeout(limit);
      final body = await utf8.decodeStream(response).timeout(limit);
      // Refusals come with status 200 and an "error" field. Anything else that
      // is not an answer is GitHub having trouble, not the end of a sign-in.
      final json = jsonDecode(body);
      return json is Map<String, dynamic> ? json : throw const Offline();
    } on IOException {
      throw const Offline();
    } on TimeoutException {
      throw const Offline();
    } on FormatException {
      throw const Offline();
    }
  }
}

String _secret() {
  final random = Random.secure();
  return _base64(List.generate(48, (_) => random.nextInt(256)));
}

String _base64(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

const _donePage = '''
<!doctype html><html lang="en"><meta charset="utf-8"><title>NomNom</title>
<meta name="viewport" content="width=device-width"><style>
body{font:18px system-ui;display:grid;place-items:center;min-height:90vh;margin:0;
background:#fff;color:#24122e}@media(prefers-color-scheme:dark){body{background:#17101c;color:#f8f3fb}}
</style><p>You can close this tab and go back to NomNom.</p></html>
''';
