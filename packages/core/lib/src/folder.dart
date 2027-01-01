import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'library.dart';
import 'merge.dart';

/// What this device last saw on GitHub.
class Base {
  Base({this.files = const {}, this.commit, this.pushing});

  /// Year files, byte for byte as GitHub has them.
  final Map<String, List<int>> files;
  final String? commit;

  /// A commit that was about to become the branch head. If a sync finds this
  /// set, it does not know whether GitHub got the message.
  final String? pushing;

  late final Library library = Library.read(files);
}

/// Someone on GitHub. The name can change, the number cannot.
typedef Person = ({String login, int id});

/// The app's data folder: links, base and settings. The app and the `nomnom`
/// command share it, so every change happens under a lock. See "On the device"
/// in docs/DATA.md.
///
/// Every GitHub account has its own set in here, and only one is in use. Links
/// saved while nobody is signed in are a set too, until an account takes them.
class Folder {
  Folder(this.dir, {this.trace});

  final Directory dir;

  /// Called before each write that matters. Tests throw from it to stand in for
  /// the app being closed at that moment.
  final void Function(String step)? trace;

  File _file(String name) => File(p.join(dir.path, name));

  Future<Library> load() => _locked(() async => _read(_inUse).$1);

  /// Reads the newest links, applies [change] and saves the result.
  Future<Library> edit(Library Function(Library now) change) =>
      _locked(() async {
        final (now, _, inUse) = _read(_inUse);
        final next = change(now);
        if (identical(next, now)) return now;
        trace?.call('save');
        await _writeFiles(Directory(p.join(inUse, 'current')), next.files);
        await _tell();
        return next;
      });

  /// Lets other programs know. What changed is on the disk by now, so a problem
  /// here must not look as if it was not.
  Future<void> _tell() async {
    try {
      await _file('changed').writeAsString('${DateTime.now()}');
    } on FileSystemException {
      // They see it the next time they look.
    }
  }

  /// Fires after any program has changed the links. Computers only: a phone has
  /// no second program.
  Stream<void> get changes {
    dir.createSync(recursive: true);
    return dir.watch().where((event) => p.basename(event.path) == 'changed');
  }

  Future<(Library, Base)> loadWithBase() => _locked(() async {
    final (current, base, _) = _read(_inUse);
    return (current, base);
  });

  /// Replaces links and base together: both change, or neither does.
  Future<Library> replace(
    (Library, Base) Function(Library current, Base base) change,
  ) => _locked(() async {
    final set = _inUse;
    final (current, base, inUse) = _read(set);
    final (nextCurrent, nextBase) = change(current, base);
    final number = int.parse(p.basename(inUse)) + 1;
    final next = Directory(p.join(set.path, '$number'));
    if (next.existsSync()) {
      await patiently(() => next.deleteSync(recursive: true));
    }
    trace?.call('replace: write');
    await _writeFiles(
      Directory(p.join(next.path, 'current')),
      nextCurrent.files,
    );
    await _writeFiles(Directory(p.join(next.path, 'base')), nextBase.files);
    await _write(
      File(p.join(next.path, 'base.json')),
      utf8.encode(
        jsonEncode({'commit': nextBase.commit, 'pushing': nextBase.pushing}),
      ),
    );
    trace?.call('replace: switch');
    await _write(File(p.join(set.path, 'state')), utf8.encode('$number'));
    await _tell();
    trace?.call('replace: tidy');
    for (final old in set.listSync().whereType<Directory>()) {
      final n = int.tryParse(p.basename(old.path));
      if (n == null || n == number) continue;
      try {
        old.deleteSync(recursive: true);
      } on FileSystemException {
        // In use for a moment. Nothing reads it any more, and the next sync tidies.
      }
    }
    return nextCurrent;
  });

  /// Settings that are fine to keep in a plain file. Never tokens. The ones in
  /// [_ofAccount] are kept with the links of the account in use.
  Future<Map<String, dynamic>> settings() =>
      _locked(() async => {..._settingsIn(dir), ..._settingsIn(_inUse)});

  static const _ofAccount = {'login', 'repo', 'branch', 'untitled'};

  Future<void> changeSettings(void Function(Map<String, dynamic> now) change) =>
      _locked(() async {
        final set = _inUse;
        final device = _settingsIn(dir), mine = _settingsIn(set);
        final now = {...device, ...mine};
        change(now);
        await _writeSettings(set, mine, _part(now, ofAccount: true));
        await _writeSettings(dir, device, _part(now, ofAccount: false));
      });

  static Map<String, dynamic> _part(
    Map<String, dynamic> settings, {
    required bool ofAccount,
  }) => {
    for (final MapEntry(:key, :value) in settings.entries)
      if (_ofAccount.contains(key) == ofAccount) key: value,
  };

  static Map<String, dynamic> _settingsIn(Directory place) {
    final file = File(p.join(place.path, 'settings.json'));
    if (!file.existsSync()) return {};
    try {
      return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    } catch (_) {
      return {}; // Losing a preference is better than not starting.
    }
  }

  Future<void> _writeSettings(
    Directory place,
    Map<String, dynamic> before,
    Map<String, dynamic> now,
  ) async {
    final text = jsonEncode(now);
    if (text == jsonEncode(before)) return;
    place.createSync(recursive: true);
    await _write(File(p.join(place.path, 'settings.json')), utf8.encode(text));
  }

  // Accounts

  static const _nobody = 'none';

  Directory _set(String account) =>
      Directory(p.join(dir.path, 'accounts', account));

  /// The links, base and settings of the account in use.
  Directory get _inUse => _set(_accountIn(_settingsIn(dir)));

  static String _accountIn(Map<String, dynamic> device) =>
      switch (device['account']) {
        final String account when _isAccount.hasMatch(account) => account,
        _ => _nobody,
      };

  static final _isAccount = RegExp(r'^(\d+|@[\w-]+)$');

  /// What a sign-in by [who] would find here: the repo this account used, and
  /// whether there are links that would be added to the repo it uses next.
  Future<({String? repo, bool adds, bool loose})> known(Person who) =>
      _locked(() async {
        bool some(Directory set) => _read(set).$1.links.isNotEmpty;
        final own = [
          _set('${who.id}'),
          _set(_byName(who.login)),
        ].where((set) => set.existsSync()).firstOrNull;
        final loose = some(_set(_nobody));
        return (
          repo: own == null ? null : _settingsIn(own)['repo'] as String?,
          adds: loose || own != null && some(own),
          loose: loose,
        );
      });

  /// Switches to the links of [who], which are kept in [repo]. Links saved while
  /// nobody was signed in come along. Those of other accounts stay where they
  /// are, with what has not been synced yet.
  ///
  /// Waits for a sync that is under way, so that one never sees two accounts.
  Future<void> use(
    Person who, {
    required String repo,
    required String branch,
  }) => syncWhenFree(
    () => _locked(() async {
      final account = '${who.id}', set = _set(account);
      await _join(_set(_byName(who.login)), account);
      await _join(_set(_nobody), account);
      final mine = _settingsIn(set);
      await _writeSettings(set, mine, {
        ...mine,
        'login': who.login,
        'repo': repo,
        'branch': branch,
      });
      trace?.call('use: switch');
      final device = _settingsIn(dir);
      await _writeSettings(dir, device, {...device, 'account': account});
    }),
  );

  /// Puts the links of the account in use away, until that account is back.
  Future<void> leave() => syncWhenFree(
    () => _locked(() async {
      final device = _settingsIn(dir);
      await _writeSettings(dir, device, {...device}..remove('account'));
    }),
  );

  /// Moves a whole set to [account]. Being cut off halfway loses nothing, and
  /// leaves nothing behind that another account could get: the first step is a
  /// single rename, and after that the links belong to [account].
  Future<void> _join(Directory from, String account) async {
    final to = _set(account);
    final waiting = Directory(p.join(to.path, 'joining'));
    if (waiting.existsSync()) await _addTo(to, waiting); // cut off last time
    if (!from.existsSync()) return;
    trace?.call('join: move');
    if (!to.existsSync()) return patiently(() => from.renameSync(to.path));
    await patiently(() => from.renameSync(waiting.path));
    await _addTo(to, waiting);
  }

  Future<void> _addTo(Directory to, Directory from) async {
    trace?.call('join: add');
    final (now, _, inUse) = _read(to);
    // The same as when two devices meet for the first time.
    final all = merge(base: Library(), current: now, remote: _read(from).$1);
    await _writeFiles(Directory(p.join(inUse, 'current')), all.files);
    final mine = _settingsIn(to), more = _settingsIn(from);
    await _writeSettings(to, mine, {
      ...more,
      ...mine,
      if ((more['untitled'], mine['untitled']) case (
        final Map<String, dynamic> a,
        final Map<String, dynamic> b,
      ))
        'untitled': {...a, ...b},
    });
    trace?.call('join: tidy');
    await patiently(() => from.deleteSync(recursive: true));
  }

  /// For links from before accounts had their own. Only the repo was known then,
  /// so they go by the name of its owner until that person signs in again.
  static String _byName(String login) => '@${login.toLowerCase()}';

  static final _upToDate = <String>{};
  static final _beforeAccounts = RegExp(r'^(\d+|state)$');

  /// Until December 29, 2026 there was one set of links, right in [dir].
  Future<void> _upgrade() async {
    if (!_upToDate.add(dir.path)) return;
    try {
      final device = _settingsIn(dir);
      final mine = _part(device, ofAccount: true);
      final old = [
        for (final one in dir.listSync())
          if (_beforeAccounts.hasMatch(p.basename(one.path))) one,
      ];
      final moving = _set('moving');
      if (old.isEmpty && mine.isEmpty && !moving.existsSync()) return;
      moving.createSync(recursive: true);
      for (final one in old) {
        trace?.call('upgrade: move');
        final to = p.join(moving.path, p.basename(one.path));
        await patiently(() => one.renameSync(to));
      }
      final owner = (mine['repo'] as String?)?.split('/').first;
      // Without a repo: nobody had signed in, or a window of the old version was
      // still open after the upgrade and wrote some more.
      final account = owner == null ? _accountIn(device) : _byName(owner);
      await _writeSettings(moving, _settingsIn(moving), {
        ...mine,
        'login': ?owner,
      });
      await _join(moving, account);
      trace?.call('upgrade: switch');
      await _writeSettings(dir, device, {
        ..._part(device, ofAccount: false),
        if (owner != null) 'account': account,
      });
    } catch (_) {
      _upToDate.remove(dir.path); // the next one carries on
      rethrow;
    }
  }

  /// Runs [body] unless another program is syncing, and then returns null.
  /// Everything that uses the GitHub sign-in goes through here.
  Future<T?> sync<T>(Future<T> Function() body) =>
      _lock('sync.lock', () => _holding(body), wait: false);

  /// Like [sync], but waits its turn. Inside of a [sync] it is its turn already.
  Future<T> syncWhenFree<T>(Future<T> Function() body) async {
    final mine = Zone.current[_syncing] as _Turn?;
    if (mine != null && !mine.over) return body();
    return (await _lock('sync.lock', () => _holding(body), wait: true)) as T;
  }

  /// Marks everything that [body] starts as part of the sync that it is, for as
  /// long as the lock is held.
  Future<T> _holding<T>(Future<T> Function() body) async {
    final turn = _Turn();
    try {
      return await runZoned(body, zoneValues: {_syncing: turn});
    } finally {
      turn.over = true;
    }
  }

  late final _syncing = (Folder, p.canonicalize(dir.path));

  Future<T> _locked<T>(Future<T> Function() body) async =>
      (await _lock('files.lock', () async {
        await _upgrade();
        return await body();
      }, wait: true)) as T;

  static final _private = <String>{};

  /// Keeps other people who use this computer out. On Linux a new folder can be
  /// read by everyone. Phones, Macs and Windows keep these folders private.
  void _makePrivate() {
    if (!Platform.isLinux || !_private.add(dir.path)) return;
    if (dir.statSync().mode & 0x3f == 0) return;
    try {
      Process.runSync('chmod', ['700', dir.path]);
    } on ProcessException {
      // No chmod here. Saving links matters more.
    }
  }

  // The system's lock belongs to a whole program, so callers inside this one
  // queue here first.
  static final _queues = <String, Future<void>>{};

  /// Whether anything is being read or written. For tests.
  static bool get busy => _queues.isNotEmpty;

  Future<T?> _lock<T>(
    String name,
    Future<T> Function() body, {
    required bool wait,
  }) async {
    dir.createSync(recursive: true);
    _makePrivate();
    final path = p.canonicalize(_file(name).path);
    final ahead = _queues[path];
    if (ahead != null && !wait) return null;
    final done = Completer<void>();
    _queues[path] = done.future;
    try {
      if (ahead != null) await ahead;
      final handle = await File(path).open(mode: FileMode.append);
      try {
        try {
          await handle.lock(
            wait ? FileLock.blockingExclusive : FileLock.exclusive,
          );
        } on FileSystemException {
          if (!wait) return null;
          rethrow;
        }
        return await body();
      } finally {
        await handle.close(); // lets go of the lock too
      }
    } finally {
      if (identical(_queues[path], done.future)) _queues.remove(path);
      done.complete();
    }
  }

  (Library, Base, String) _read(Directory set) {
    final state = File(p.join(set.path, 'state'));
    final number = state.existsSync() ? state.readAsStringSync().trim() : '0';
    final inUse = p.join(set.path, number);
    final current = Library.read(_readFiles(p.join(inUse, 'current')));
    final info = File(p.join(inUse, 'base.json'));
    final json = info.existsSync()
        ? jsonDecode(info.readAsStringSync()) as Map<String, dynamic>
        : const <String, dynamic>{};
    final base = Base(
      files: _readFiles(p.join(inUse, 'base')),
      commit: json['commit'] as String?,
      pushing: json['pushing'] as String?,
    );
    return (current, base, inUse);
  }

  Map<String, List<int>> _readFiles(String folder) {
    final root = Directory(folder);
    if (!root.existsSync()) return {};
    return {
      for (final file in root.listSync().whereType<File>())
        if ('bookmarks/${p.basename(file.path)}' case final path
            when Library.isYearFile(path))
          path: file.readAsBytesSync(),
    };
  }

  /// Makes [folder] hold exactly [files], one safe step at a time.
  Future<void> _writeFiles(
    Directory folder,
    Map<String, List<int>> files,
  ) async {
    folder.createSync(recursive: true);
    final names = {for (final path in files.keys) p.posix.basename(path)};
    for (final MapEntry(key: path, value: bytes) in files.entries) {
      final file = File(p.join(folder.path, p.posix.basename(path)));
      if (file.existsSync() && sameBytes(file.readAsBytesSync(), bytes)) {
        continue;
      }
      await _write(file, bytes);
    }
    for (final old in folder.listSync().whereType<File>()) {
      if (names.contains(p.basename(old.path))) continue;
      await patiently(old.deleteSync);
    }
  }

  /// A crash leaves the old file or the new one, never half of one.
  Future<void> _write(File file, List<int> bytes) async {
    final temp = File('${file.path}.new');
    await temp.writeAsBytes(bytes, flush: true);
    await patiently(() => temp.renameSync(file.path));
  }
}

/// One time that the sync lock is held.
class _Turn {
  bool over = false;
}

/// Windows refuses to replace or delete a file that another program has open, and
/// virus scanners open every new file for a moment. So try again for a second.
Future<void> patiently(void Function() change) async {
  for (var attempt = 1; ; attempt++) {
    try {
      return change();
    } on FileSystemException {
      if (!Platform.isWindows || attempt == 10) rethrow;
      await Future<void>.delayed(Duration(milliseconds: 20 * attempt));
    }
  }
}

bool sameBytes(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// The name Git gives a file's contents.
String blobSha(List<int> bytes) => sha1.convert([
  ...utf8.encode('blob ${bytes.length}'),
  0,
  ...bytes,
]).toString();
