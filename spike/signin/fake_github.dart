// Throwaway. Just enough of GitHub to check signin.dart without an account.
// Follows the documented rules: exact callback match, S256, one-time codes, and
// refreshing kills the old pair. It cannot show what the real GitHub accepts.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

Future<void> main() async {
  const registered = {'http://127.0.0.1:47823/callback', 'nomnom://auth'};
  final codes = <String, ({String challenge, String redirect})>{};
  final live = <String>{}, refreshable = <String>{};
  var n = 0;

  Map<String, Object> issue() {
    n++;
    live.add('access$n');
    refreshable.add('refresh$n');
    return {
      'access_token': 'access$n',
      'expires_in': 28800,
      'refresh_token': 'refresh$n',
      'refresh_token_expires_in': 15897600,
    };
  }

  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 47900);
  await for (final request in server) {
    final q = request.uri.queryParameters;
    final body = await utf8.decodeStream(request);
    final out = request.response;
    switch ((request.method, request.uri.path)) {
      case ('GET', '/login/oauth/authorize'):
        final ok = registered.contains(q['redirect_uri']);
        final code = 'code${++n}';
        codes[code] = (
          challenge: q['code_challenge']!,
          redirect: q['redirect_uri']!,
        );
        final to = Uri.parse(ok ? q['redirect_uri']! : registered.first);
        out
          ..statusCode = 302
          ..headers.set(
            'Location',
            to
                .replace(
                  queryParameters: {
                    if (ok) 'code': code else 'error': 'redirect_uri_mismatch',
                    'state': q['state'],
                  },
                )
                .toString(),
          );
      case ('POST', '/login/oauth/access_token'):
        final form = Uri.splitQueryString(body);
        Map<String, Object> answer = {'error': 'bad_request'};
        if (form['client_secret'] == 'fake-secret') {
          if (form['grant_type'] == 'refresh_token') {
            if (refreshable.remove(form['refresh_token'])) {
              live.remove(
                form['refresh_token']!.replaceAll('refresh', 'access'),
              );
              answer = issue();
            }
          } else if (codes.remove(form['code']) case final code?) {
            final challenge = base64Url
                .encode(
                  sha256.convert(ascii.encode(form['code_verifier']!)).bytes,
                )
                .replaceAll('=', '');
            if (challenge == code.challenge &&
                form['redirect_uri'] == code.redirect) {
              answer = issue();
            }
          }
        }
        out.write(jsonEncode(answer));
      case ('GET', '/user'):
        final auth = request.headers.value('authorization') ?? '';
        out.statusCode = live.contains(auth.replaceFirst('Bearer ', ''))
            ? 200
            : 401;
      case ('DELETE', '/applications/fake-id/token'):
        out.statusCode = live.remove(jsonDecode(body)['access_token'])
            ? 204
            : 404;
      default:
        out.statusCode = 404;
    }
    await out.close();
  }
}
