import 'dart:io';

import 'package:path/path.dart' as p;

import 'account.dart';
import 'folder.dart';
import 'github.dart';
import 'library.dart';
import 'secret_service.dart';
import 'sign_in.dart';
import 'sync.dart';

/// Things the app and the `nomnom` command have to agree on.

/// False in anything that gets shipped.
const _developing = !bool.fromEnvironment('dart.vm.product');

/// For trying things out: `NOMNOM_DEV_…` variables work in debug builds only.
/// Phones have no environment, so there they come from `--dart-define`.
String? _dev(String name) => _developing
    ? Platform.environment['NOMNOM_DEV_$name'] ?? _defined[name]
    : null;

const _defined = {
  if (bool.hasEnvironment('NOMNOM_DEV_GITHUB')) ...{
    'GITHUB': String.fromEnvironment('NOMNOM_DEV_GITHUB'),
    'CLIENT_ID': String.fromEnvironment('NOMNOM_DEV_CLIENT_ID'),
    'CLIENT_SECRET': String.fromEnvironment('NOMNOM_DEV_CLIENT_SECRET'),
  },
};

/// A computer's data folder. Phones have their own, which the app asks for.
Directory dataFolder() {
  if (_dev('DATA') case final path?) return Directory(path);
  final env = Platform.environment;
  if (Platform.isWindows) {
    return Directory(p.join(env['APPDATA']!, 'NomNom Bookmarks'));
  }
  final home = env['HOME']!;
  if (Platform.isMacOS) {
    return Directory(
      p.join(home, 'Library', 'Application Support', 'NomNom Bookmarks'),
    );
  }
  final data = env['XDG_DATA_HOME'] ?? '';
  return Directory(
    p.join(
      p.isAbsolute(data) ? data : p.join(home, '.local', 'share'),
      'nomnom-bookmarks',
    ),
  );
}

/// The secret comes from `secrets.json` when building. A build without it signs
/// in with a code instead, so anyone can build the app. See docs/GITHUB.md.
SignIn signInForThisBuild() => SignIn(
  clientId:
      _dev('CLIENT_ID') ??
      const String.fromEnvironment(
        'GITHUB_CLIENT_ID',
        defaultValue: 'Iv23liaVajv0wRNGPgDe',
      ),
  clientSecret:
      _dev('CLIENT_SECRET') ??
      const String.fromEnvironment('GITHUB_CLIENT_SECRET'),
  web: _dev('GITHUB') ?? 'https://github.com',
  api: _dev('GITHUB') ?? 'https://api.github.com',
);

/// A token from the environment, for working on sync without signing in.
SecretStore? devStore() {
  final token = _dev('TOKEN');
  if (token == null) return null;
  return _FixedStore(
    Tokens(access: token, refresh: null, until: null).encode(),
  );
}

class _FixedStore implements SecretStore {
  const _FixedStore(this._secret);
  final String _secret;
  @override
  Future<String?> read() async => _secret;
  @override
  Future<void> write(String secret) async {}
  @override
  Future<void> delete() async {}
}

/// The Linux keyring, or memory when this computer has none.
Future<SecretStore> linuxStore() async =>
    devStore() ??
    (await SecretServiceStore.available()
        ? SecretServiceStore()
        : MemoryStore());

/// The bookmarks repo this device uses, or null before setup.
Future<Repo?> chosenRepo(Folder folder, GitHub github) async {
  final settings = await folder.settings();
  final name = _dev('REPO') ?? settings['repo'] as String?;
  if (name == null) return null;
  return Repo(
    github,
    name: name,
    branch: settings['branch'] as String? ?? 'main',
  );
}

/// Syncs the links in use with their repo, and returns them. Null when the other
/// program is already busy with it.
///
/// Which repo that is gets read under the sync lock. Switching accounts takes
/// the same lock, so links never go to the repo of another account.
Future<Library?> syncChosen(Account account) => account.folder.sync(() async {
  final repo = await chosenRepo(account.folder, account.github);
  if (repo == null) return account.folder.load();
  return Syncer(account.folder, repo).run();
});

/// Syncs once. False when nobody is signed in or no repo is chosen yet, or
/// when the other program is already busy with it.
Future<bool> syncOnce(Account account) async {
  final repo = await chosenRepo(account.folder, account.github);
  if (repo == null || !await account.signedIn) return false;
  return await syncChosen(account) != null;
}
