import 'dart:io';
import 'dart:math';

import 'package:nomnom_core/core.dart';

import '../helpers.dart';

/// Run by tool/test-real-sync.sh against a real test repo on GitHub.
Future<void> main() async {
  final temp = Directory.systemTemp.createTempSync('nomnom-real-');
  final watch = Stopwatch()..start();
  try {
    final devices = [
      for (final name in ['laptop', 'phone'])
        Account(
          folder: Folder(Directory('${temp.path}/$name')),
          store: devStore()!,
          signIn: signInForThisBuild(),
        ),
    ];
    final random = Random();
    // Start from whatever the last run left behind.
    for (final device in devices) {
      if (!await syncOnce(device)) throw StateError('Nothing to sync with');
    }
    for (var round = 1; round <= 5; round++) {
      final clock = DateTime.now().difference(at(0)).inSeconds;
      await Future.wait([
        for (final device in devices)
          device.folder.edit((links) => shuffle(links, random, clock: clock)),
      ]);
      // Both at the same moment, so GitHub has to refuse one of them.
      await Future.wait(devices.map(syncOnce));
      await devices[0].folder.load();
      stdout.writeln(
        'Round $round: both pushed after ${watch.elapsed.inSeconds} s',
      );
    }
    for (final device in [...devices, ...devices]) {
      await syncOnce(device);
    }
    final [one, two] = [
      for (final device in devices) text(await device.folder.load()),
    ];
    final fresh = Account(
      folder: Folder(Directory('${temp.path}/new')),
      store: devStore()!,
      signIn: signInForThisBuild(),
    );
    await syncOnce(fresh);
    final three = text(await fresh.folder.load());
    final links = (await fresh.folder.load()).links.length;
    if (one != two || two != three) {
      stderr.writeln('DIFFERENT\n$one\n$two\n$three');
      exit(1);
    }
    stdout.writeln(
      'Both folders and a fresh copy are identical: $links links.',
    );
    exit(0);
  } finally {
    temp.deleteSync(recursive: true);
  }
}
