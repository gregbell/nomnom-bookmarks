import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:nomnom_core/core.dart';
import 'package:path_provider/path_provider.dart';

/// Keychain on iPhone and Mac, Keystore on Android, Credential Manager on
/// Windows. Linux has its own in the core library, shared with the command.
class SystemStore implements SecretStore {
  static const _key = 'github-sign-in';
  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
    // The newer kind of Mac keychain needs a paid signature.
    mOptions: MacOsOptions(usesDataProtectionKeychain: false),
  );

  @override
  Future<String?> read() => _guard(() => _storage.read(key: _key));
  @override
  Future<void> write(String secret) =>
      _guard(() => _storage.write(key: _key, value: secret));
  @override
  Future<void> delete() => _guard(() => _storage.delete(key: _key));

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body().timeout(const Duration(seconds: 30));
    } catch (_) {
      // Never pass on the details: they could hold the secret.
      throw const KeyringProblem('The system keychain did not answer');
    }
  }
}

Future<SecretStore> openStore() async =>
    Platform.isLinux ? linuxStore() : devStore() ?? SystemStore();

Future<Directory> openFolder() async => Platform.isAndroid || Platform.isIOS
    ? getApplicationSupportDirectory()
    : dataFolder();
