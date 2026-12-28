import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Loads the real fonts, so that the tests measure what people see.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final font in ['Gabarito', 'Onest']) {
    await (FontLoader(
      font,
    )..addFont(rootBundle.load('assets/fonts/$font.ttf'))).load();
  }
  await testMain();
}
