import 'dart:io';

import 'package:nomnom_core/core.dart';

/// Run by folder_test.dart, twice at once: `save_many.dart <folder> <name>`.
Future<void> main(List<String> args) async {
  final folder = Folder(Directory(args[0]));
  for (var i = 0; i < 40; i++) {
    final now = DateTime.now().toUtc();
    await folder.edit(
      (links) => links.put([
        Link(
          id: newId(now),
          url: 'https://example.com/${args[1]}/$i',
          title: '${args[1]} $i',
          added: now,
        ),
      ]),
    );
  }
}
