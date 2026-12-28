// Throwaway. Which sign-in callbacks does GitHub accept for a GitHub App?
// See README.md. Tokens are never printed or written, and are revoked at the end.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

const port = 47823; // registered
const otherPort = 47824; // not registered
const loopback = 'http://127.0.0.1:$port/callback';
const scheme = 'nomnom://auth';

final github = Platform.environment['GITHUB_WEB'] ?? 'https://github.com';
final api = Platform.environment['GITHUB_API'] ?? 'https://api.github.com';
final browser = Platform.environment['SPIKE_BROWSER'] ?? 'xdg-open';
final patience = Duration(
  seconds: int.parse(Platform.environment['SPIKE_WAIT'] ?? '120'),
);

late final String clientId;
late final String clientSecret;
final callbacks = StreamController<Uri>.broadcast();
final random = Random.secure();

String secretText() => base64Url
    .encode(List.generate(32, (_) => random.nextInt(256)))
    .replaceAll('=', '');

Future<void> main() async {
  final secrets = jsonDecode(File('../../secrets.json').readAsStringSync());
  clientId = secrets['GITHUB_CLIENT_ID'];
  clientSecret = secrets['GITHUB_CLIENT_SECRET'];

  final servers = [await listen(port), await listen(otherPort)];
  final cleanUp = await handleScheme();
  try {
    final first = await signIn('1. 127.0.0.1, registered port', loopback);
    if (first != null) await checkRefresh(first);
    final second = await signIn('2. nomnom://auth', scheme);
    if (second != null) await revoke(second['access_token']);
    await signIn(
      '3. 127.0.0.1, a port that is not registered',
      'http://127.0.0.1:$otherPort/callback',
    );
  } finally {
    await cleanUp();
    for (final server in servers) {
      await server.close(force: true);
    }
  }
  exit(0);
}

Future<HttpServer> listen(int port) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
  server.listen((request) async {
    if (request.uri.path == '/callback') callbacks.add(request.requestedUri);
    request.response
      ..headers.contentType = ContentType.text
      ..write('Done. You can close this tab.');
    await request.response.close();
  });
  return server;
}

/// Registers this script for nomnom:// links until the returned function runs.
/// It adds one .desktop file and leaves mimeapps.list alone, because
/// home-manager may own that file.
Future<Future<void> Function()> handleScheme() async {
  final env = Platform.environment;
  final data = env['XDG_DATA_HOME'] ?? '${env['HOME']}/.local/share';
  final apps = Directory('$data/applications')..createSync(recursive: true);
  final box = Directory.systemTemp.createTempSync('nomnom-spike-');
  final inbox = File('${box.path}/url');
  final script = File('${box.path}/open')
    ..writeAsStringSync(
      '#!/bin/sh\numask 077\n'
      'printf %s "\$1" >"${inbox.path}.part"\n'
      'mv "${inbox.path}.part" "${inbox.path}"\n',
    );
  Process.runSync('chmod', ['+x', script.path]);
  final entry = File('${apps.path}/nomnom-spike.desktop')
    ..writeAsStringSync(
      '[Desktop Entry]\nType=Application\nName=NomNom sign-in test\n'
      'Exec=${script.path} %u\nNoDisplay=true\n'
      'MimeType=x-scheme-handler/nomnom;\n',
    );
  Process.runSync('update-desktop-database', [apps.path]);

  final timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
    if (!inbox.existsSync()) return;
    callbacks.add(Uri.parse(inbox.readAsStringSync()));
    inbox.deleteSync();
  });
  return () async {
    timer.cancel();
    entry.deleteSync();
    Process.runSync('update-desktop-database', [apps.path]);
    box.deleteSync(recursive: true);
  };
}

Future<Map<String, dynamic>?> signIn(String name, String redirect) async {
  stdout.writeln('\n$name');
  final state = secretText();
  final verifier = secretText();
  final challenge = base64Url
      .encode(sha256.convert(ascii.encode(verifier)).bytes)
      .replaceAll('=', '');
  final answer = callbacks.stream.first.timeout(patience);
  await Process.start(browser, [
    Uri.parse('$github/login/oauth/authorize')
        .replace(
          queryParameters: {
            'client_id': clientId,
            'redirect_uri': redirect,
            'state': state,
            'code_challenge': challenge,
            'code_challenge_method': 'S256',
            'scope': 'offline_access',
          },
        )
        .toString(),
  ], mode: ProcessStartMode.detached);

  final Uri uri;
  try {
    uri = await answer;
  } on TimeoutException {
    stdout.writeln('   nothing came back. What does the browser say?');
    return null;
  }
  stdout.writeln('   came back to ${uri.replace(query: '')}');
  final query = uri.queryParameters;
  if (query['error'] case final error?) {
    stdout.writeln('   refused: $error');
    return null;
  }
  if (query['state'] != state) {
    stdout.writeln('   WRONG state, so the code was not used');
    return null;
  }
  final tokens = await post('$github/login/oauth/access_token', {
    'client_id': clientId,
    'client_secret': clientSecret,
    'code': query['code']!,
    'redirect_uri': redirect,
    'code_verifier': verifier,
  });
  describe('   signed in', tokens);
  return tokens.containsKey('access_token') ? tokens : null;
}

Future<void> checkRefresh(Map<String, dynamic> old) async {
  final fresh = await post('$github/login/oauth/access_token', {
    'client_id': clientId,
    'client_secret': clientSecret,
    'grant_type': 'refresh_token',
    'refresh_token': old['refresh_token'],
  });
  describe('   refreshed', fresh);
  stdout.writeln(
    '   after refreshing: old token ${await userStatus(old['access_token'])}, '
    'new token ${await userStatus(fresh['access_token'])} (expect 401, 200)',
  );
  await revoke(fresh['access_token']);
}

void describe(String what, Map<String, dynamic> answer) => stdout.writeln(
  answer.containsKey('error')
      ? '$what: FAILED, ${answer['error']}'
      : '$what: access token lasts ${answer['expires_in']} s, '
            'refresh token ${answer['refresh_token_expires_in']} s',
);

final http = HttpClient()..userAgent = 'signin-spike';

Future<Map<String, dynamic>> post(String url, Map<String, String> form) async {
  final request = await http.postUrl(Uri.parse(url));
  request.headers
    ..set('Accept', 'application/json')
    ..contentType = ContentType('application', 'x-www-form-urlencoded');
  request.write(Uri(queryParameters: form).query);
  final response = await request.close();
  return jsonDecode(await utf8.decodeStream(response));
}

Future<int> userStatus(String token) async {
  final request = await http.getUrl(Uri.parse('$api/user'));
  request.headers.set('Authorization', 'Bearer $token');
  final response = await request.close();
  await response.drain<void>();
  return response.statusCode;
}

Future<void> revoke(String token) async {
  final url = Uri.parse('$api/applications/$clientId/token');
  final request = await http.deleteUrl(url);
  final basic = base64.encode(utf8.encode('$clientId:$clientSecret'));
  request.headers.set('Authorization', 'Basic $basic');
  request.write(jsonEncode({'access_token': token}));
  final response = await request.close();
  await response.drain<void>();
  stdout.writeln('   revoked the test token: ${response.statusCode}');
}
