import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'library.dart';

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

/// The app's data folder: links, base and settings. The app and the `nomnom`
/// command share it, so every change happens under a lock. See "On the device"
/// in docs/DATA.md.
class Folder {
  Folder(this.dir, {this.trace});

  final Directory dir;

  /// Called before each write that matters. Tests throw from it to stand in for
  /// the app being closed at that moment.
  final void Function(String step)? trace;

  File _file(String name) => File(p.join(dir.path, name));

  Future<Library> load() => _locked(() async => (await _read()).$1);

  /// Reads the newest links, applies [change] and saves the result.
  Future<Library> edit(Library Function(Library now) change) =>
      _locked(() async {
        final (now, _, inUse) = await _read();
        final next = change(now);
        if (identical(next, now)) return now;
        trace?.call('save');
        await _writeFiles(Directory(p.join(inUse, 'current')), next.files);
        await _file('changed').writeAsString('${DateTime.now()}');
        return next;
      });

  /// Fires after any program has changed the links. Computers only: a phone has
  /// no second program.
  Stream<void> get changes {
    dir.createSync(recursive: true);
    return dir.watch().where(
      (event) =>
          const {'changed', 'state'}.contains(p.basename(event.path)) ||
          event is FileSystemMoveEvent &&
              p.basename(event.destination ?? '') == 'state',
    );
  }

  Future<(Library, Base)> loadWithBase() => _locked(() async {
    final (current, base, _) = await _read();
    return (current, base);
  });

  /// Replaces links and base together: both change, or neither does.
  Future<Library> replace(
    (Library, Base) Function(Library current, Base base) change,
  ) => _locked(() async {
    final (current, base, inUse) = await _read();
    final (nextCurrent, nextBase) = change(current, base);
    final number = int.parse(p.basename(inUse)) + 1;
    final next = Directory(p.join(dir.path, '$number'));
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
    await _write(_file('state'), utf8.encode('$number'));
    trace?.call('replace: tidy');
    for (final old in dir.listSync().whereType<Directory>()) {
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

  /// Settings that are fine to keep in a plain file. Never tokens.
  Future<Map<String, dynamic>> settings() => _locked(_readSettings);

  Future<void> changeSettings(void Function(Map<String, dynamic> now) change) =>
      _locked(() async {
        final now = await _readSettings();
        change(now);
        await _write(_file('settings.json'), utf8.encode(jsonEncode(now)));
      });

  Future<Map<String, dynamic>> _readSettings() async {
    final file = _file('settings.json');
    if (!file.existsSync()) return {};
    try {
      return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    } catch (_) {
      return {}; // Losing a preference is better than not starting.
    }
  }

  /// Runs [body] unless another program is syncing, and then returns null.
  /// Everything that uses the GitHub sign-in goes through here.
  Future<T?> sync<T>(Future<T> Function() body) =>
      _lock('sync.lock', body, wait: false);

  /// Like [sync], but waits its turn.
  Future<T> syncWhenFree<T>(Future<T> Function() body) async =>
      (await _lock('sync.lock', body, wait: true)) as T;

  Future<T> _locked<T>(Future<T> Function() body) async =>
      (await _lock('files.lock', body, wait: true)) as T;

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

  Future<(Library, Base, String)> _read() async {
    final state = _file('state');
    final number = state.existsSync() ? state.readAsStringSync().trim() : '0';
    final inUse = p.join(dir.path, number);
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
