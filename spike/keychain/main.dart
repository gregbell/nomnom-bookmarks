// Throwaway. Can the app keep a token in the Linux keyring, and what happens
// when there is no keyring? Run it with ./run.sh
import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const key = 'nomnom-spike';
const token = 'not a real token, just a tést';

/// Ask first: with no Secret Service, flutter_secure_storage 11.2.0 throws a
/// C++ error that nothing catches, and the whole app dies.
Future<bool> hasSecretService() async {
  const name = 'org.freedesktop.secrets';
  final bus = DBusClient.session();
  try {
    return await bus.nameHasOwner(name) ||
        (await bus.listActivatableNames()).contains(name);
  } catch (_) {
    return false; // no session bus either
  } finally {
    await bus.close();
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const store = FlutterSecureStorage();
  final step = Platform.environment['SPIKE_STEP'];
  final guarded = Platform.environment['SPIKE_GUARD'] != 'off';
  try {
    if (guarded && !await hasSecretService()) {
      stdout.writeln('$step: no keyring, so keep the token in memory: ok');
    } else if (step == 'write') {
      await store.write(key: key, value: token);
      stdout.writeln('write: ok');
    } else {
      final value = await store.read(key: key);
      stdout.writeln('read in a new process: ${value == token ? 'ok' : value}');
      await store.delete(key: key);
      final gone = await store.read(key: key) == null;
      stdout.writeln('delete: ${gone ? 'ok' : 'WRONG'}');
    }
  } on PlatformException catch (e) {
    stdout.writeln('$step: PlatformException code="${e.code}" "${e.message}"');
  }
  await stdout.flush();
  exit(0);
}
