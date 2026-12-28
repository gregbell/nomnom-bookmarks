import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:nomnom_core/core.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path_provider_foundation/path_provider_foundation.dart';

/// Keychain on iPhone and Mac, Keystore on Android, Credential Manager on
/// Windows. Linux has its own in the core library, shared with the command.
class SystemStore implements SecretStore {
  static const _key = 'github-sign-in';
  static const _storage = FlutterSecureStorage(
    // Never in a backup: GitHub gives out a new pair on every renewal, so a
    // copy on a second phone would sign the first one out.
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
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

/// The folder that the iPhone's share sheet can open too. There is none in a build
/// without Apple's signature.
Future<Inbox?> openInbox() async {
  if (!Platform.isIOS) return null;
  final profile = File(
    '${File(Platform.resolvedExecutable).parent.path}/embedded.mobileprovision',
  );
  final path = await PathProviderFoundation().getContainerPath(
    appGroupIdentifier: sharedGroup(
      await profile.exists() ? latin1.decode(await profile.readAsBytes()) : '',
    ),
  );
  return path == null ? null : Inbox(Directory(path));
}

/// The name of the folder shared with the share sheet, from Apple's [profile] inside
/// the app. Signing with a free Apple account adds the account's own code to the
/// name. `Draft.swift` does the same.
String sharedGroup(String profile) {
  const ours = 'group.io.github.gregbell.nomnom';
  final names = [
    for (final match in RegExp(
      '<string>(${RegExp.escape(ours)}(?:\\.[^<]+)?)</string>',
    ).allMatches(profile))
      match[1]!,
  ]..sort((a, b) => a.length.compareTo(b.length));
  return names.firstOrNull ?? ours;
}
