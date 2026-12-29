import 'dart:io';

import 'package:nomnom_core/core.dart';

/// Prints what the folder in the first argument has.
Future<void> main(List<String> args) async {
  final links = (await Folder(Directory(args.single)).load()).links.values;
  stdout.writeln(([for (final link in links) link.title]..sort()).join(', '));
}
