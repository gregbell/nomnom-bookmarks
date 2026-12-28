import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

const _alphabet = '0123456789abcdefghjkmnpqrstvwxyz';
final _random = Random.secure();

/// A new lowercase ULID. The first part is [time], so ids sort by age.
String newId(DateTime time) =>
    _encode(time, List.generate(10, (_) => _random.nextInt(256)));

/// The same id every time for the same input, so two devices that repair the
/// same file agree without talking to each other.
String repeatableId(DateTime time, String seed) =>
    _encode(time, sha256.convert(utf8.encode(seed)).bytes.sublist(0, 10));

String _encode(DateTime time, List<int> tenBytes) {
  final out = StringBuffer();
  final ms = time.millisecondsSinceEpoch.clamp(0, 0xFFFFFFFFFFFF);
  for (var shift = 45; shift >= 0; shift -= 5) {
    out.write(_alphabet[(ms >> shift) & 31]);
  }
  var bits = 0, held = 0;
  for (final byte in tenBytes) {
    held = (held << 8) | byte;
    bits += 8;
    while (bits >= 5) {
      bits -= 5;
      out.write(_alphabet[(held >> bits) & 31]);
    }
    held &= (1 << bits) - 1;
  }
  return out.toString();
}
