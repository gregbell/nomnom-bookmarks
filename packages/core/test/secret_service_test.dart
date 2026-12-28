import 'dart:io';

import 'package:nomnom_core/core.dart';
import 'package:test/test.dart';

/// Only runs inside tool/test-keyring.sh, which starts a keyring of its own.
/// The keyring of whoever runs the tests is never touched.
void main() {
  final kind = Platform.environment['NOMNOM_TEST_KEYRING'];

  test('stores, replaces and deletes', () async {
    expect(await SecretServiceStore.available(), isTrue);
    final store = SecretServiceStore();
    expect(await store.read(), isNull);
    await store.write('first');
    await store.write('second – ünï');
    expect(await SecretServiceStore().read(), 'second – ünï');
    await store.delete();
    expect(await store.read(), isNull);
    await store.delete();
  }, skip: kind != 'open');

  test('a locked keyring that nobody unlocks gives up', () async {
    final store = SecretServiceStore(patience: const Duration(seconds: 2));
    await expectLater(store.write('x'), throwsA(isA<KeyringProblem>()));
  }, skip: kind != 'locked');

  test('no keyring is a clear answer, not a crash', () async {
    expect(await SecretServiceStore.available(), isFalse);
    await expectLater(
      SecretServiceStore().read(),
      throwsA(isA<KeyringProblem>()),
    );
  }, skip: kind != 'none');
}
