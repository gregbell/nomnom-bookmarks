import 'dart:async';
import 'dart:convert';

import 'package:dbus/dbus.dart';

import 'account.dart';

/// The Linux keyring did not answer, or the person did not unlock it.
class KeyringProblem implements Exception {
  const KeyringProblem(this.reason);
  final String reason;
  @override
  String toString() => reason;
}

/// The Linux keyring, over D-Bus: GNOME Keyring, KWallet, KeePassXC and others.
///
/// The usual Flutter package crashes the app when there is no keyring, never
/// returns when a locked one gets no answer, and cannot be used by the `nomnom`
/// command. See docs/notes/milestone-1.md.
class SecretServiceStore implements SecretStore {
  SecretServiceStore({
    this.label = 'NomNom: GitHub sign-in',
    this.patience = const Duration(minutes: 2),
  });

  final String label;

  /// How long to wait for someone to unlock the keyring.
  final Duration patience;

  static const _service = 'org.freedesktop.secrets';
  static final _root = DBusObjectPath('/org/freedesktop/secrets');
  static final _nowhere = DBusObjectPath('/');
  static final _attributes = DBusDict(DBusSignature('s'), DBusSignature('s'), {
    DBusString('application'): DBusString('io.github.gregbell.nomnom'),
    DBusString('kind'): DBusString('github-sign-in'),
  });

  /// Whether this computer has a keyring at all.
  static Future<bool> available() async {
    final bus = DBusClient.session();
    try {
      return await _exists(bus).timeout(const Duration(seconds: 5));
    } catch (_) {
      return false;
    } finally {
      unawaited(bus.close());
    }
  }

  static Future<bool> _exists(DBusClient bus) async =>
      await bus.nameHasOwner(_service) ||
      (await bus.listActivatableNames()).contains(_service);

  @override
  Future<String?> read() => _with((keyring) async {
    final item = await keyring.find();
    return item == null ? null : keyring.secretOf(item);
  });

  @override
  Future<void> write(String secret) => _with((k) => k.save(label, secret));

  @override
  Future<void> delete() => _with((keyring) async {
    final item = await keyring.find();
    if (item != null) await keyring.delete(item);
  });

  Future<T> _with<T>(Future<T> Function(_Keyring) body) async {
    final bus = DBusClient.session();
    try {
      if (!await _exists(bus).timeout(const Duration(seconds: 5))) {
        throw const KeyringProblem('This computer has no keyring');
      }
      return await body(_Keyring(bus, patience));
    } on KeyringProblem {
      rethrow;
    } catch (_) {
      // Never pass on the details: they could hold the secret.
      throw const KeyringProblem('The keyring did not answer');
    } finally {
      unawaited(bus.close());
    }
  }
}

class _Keyring {
  _Keyring(this.bus, this.patience);

  final DBusClient bus;
  final Duration patience;

  Future<List<DBusValue>> _call(
    DBusObjectPath path,
    String interface,
    String method,
    List<DBusValue> values,
  ) async {
    final answer = await bus
        .callMethod(
          destination: SecretServiceStore._service,
          path: path,
          interface: 'org.freedesktop.Secret.$interface',
          name: method,
          values: values,
        )
        .timeout(const Duration(seconds: 15));
    return answer.returnValues;
  }

  Future<List<DBusValue>> _ask(String method, List<DBusValue> values) =>
      _call(SecretServiceStore._root, 'Service', method, values);

  /// Our item, unlocked, or null.
  Future<DBusObjectPath?> find() async {
    final [open, locked] = await _ask('SearchItems', [
      SecretServiceStore._attributes,
    ]);
    final ready = open.asObjectPathArray();
    if (ready.isNotEmpty) return ready.first;
    final waiting = locked.asObjectPathArray();
    if (waiting.isEmpty) return null;
    await _unlock(waiting.first);
    return waiting.first;
  }

  Future<void> _unlock(DBusObjectPath path) async {
    final [_, prompt] = await _ask('Unlock', [
      DBusArray.objectPath([path]),
    ]);
    await _wait(prompt.asObjectPath());
  }

  /// Shows the system's own password window, if one is needed.
  Future<DBusValue?> _wait(DBusObjectPath prompt) async {
    if (prompt == SecretServiceStore._nowhere) return null;
    final done = DBusSignalStream(
      bus,
      sender: SecretServiceStore._service,
      path: prompt,
      interface: 'org.freedesktop.Secret.Prompt',
      name: 'Completed',
    ).first;
    await _call(prompt, 'Prompt', 'Prompt', [const DBusString('')]);
    final signal = await done.timeout(
      patience,
      onTimeout: () => throw const KeyringProblem('The keyring is locked'),
    );
    if (signal.values[0].asBoolean()) {
      throw const KeyringProblem('The keyring is locked');
    }
    return signal.values[1].asVariant();
  }

  Future<DBusObjectPath> _session() async {
    // "plain" is fine: nothing leaves this computer's own message bus.
    final [_, session] = await _ask('OpenSession', [
      const DBusString('plain'),
      const DBusVariant(DBusString('')),
    ]);
    return session.asObjectPath();
  }

  Future<String?> secretOf(DBusObjectPath item) async {
    final [answer] = await _call(item, 'Item', 'GetSecret', [await _session()]);
    return utf8.decode(answer.asStruct()[2].asByteArray().toList());
  }

  Future<void> save(String label, String secret) async {
    var [found] = await _ask('ReadAlias', [const DBusString('default')]);
    var collection = found.asObjectPath();
    if (collection == SecretServiceStore._nowhere) {
      final [made, prompt] = await _ask('CreateCollection', [
        DBusDict.stringVariant(const {
          'org.freedesktop.Secret.Collection.Label': DBusString('Login'),
        }),
        const DBusString('default'),
      ]);
      final answer = await _wait(prompt.asObjectPath());
      collection = (answer ?? made).asObjectPath();
    } else {
      await _unlock(collection);
    }
    final [_, prompt] = await _call(collection, 'Collection', 'CreateItem', [
      DBusDict.stringVariant({
        'org.freedesktop.Secret.Item.Label': DBusString(label),
        'org.freedesktop.Secret.Item.Attributes':
            SecretServiceStore._attributes,
      }),
      DBusStruct([
        await _session(),
        DBusArray.byte(const []),
        DBusArray.byte(utf8.encode(secret)),
        const DBusString('text/plain; charset=utf8'),
      ]),
      const DBusBoolean(true), // replace the old one
    ]);
    await _wait(prompt.asObjectPath());
  }

  Future<void> delete(DBusObjectPath item) async {
    final [prompt] = await _call(item, 'Item', 'Delete', []);
    await _wait(prompt.asObjectPath());
  }
}
