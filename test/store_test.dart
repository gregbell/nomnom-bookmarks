import 'package:flutter_test/flutter_test.dart';
import 'package:nomnom/platform/store.dart';

void main() {
  const ours = 'group.io.github.gregbell.nomnom';

  String profile(List<String> groups) =>
      '0\u0082\u001f <key>com.apple.security.application-groups</key><array>'
      '${[for (final group in groups) '<string>$group</string>'].join('\n')}'
      '</array><key>Name</key><string>iOS Team Profile: $ours.ABCDE12345</string>';

  test('no profile, or one that names our group', () {
    expect(sharedGroup(''), ours);
    expect(sharedGroup(profile([ours])), ours);
  });

  test("a free Apple account's code at the end of the name", () {
    expect(
      sharedGroup(profile(['$ours.ABCDE12345.ABCDE12345', '$ours.ABCDE12345'])),
      '$ours.ABCDE12345',
    );
    // The share sheet has a group of its own too, which the app cannot open.
    expect(
      sharedGroup(
        profile([
          '$ours.ABCDE12345.ShareExtension.ABCDE12345',
          '$ours.ABCDE12345',
        ]),
      ),
      '$ours.ABCDE12345',
    );
  });

  test("somebody else's group is not ours", () {
    expect(sharedGroup(profile(['${ours}other.ABCDE12345'])), ours);
  });
}
