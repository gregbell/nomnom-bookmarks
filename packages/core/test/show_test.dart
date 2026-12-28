import 'dart:math';

import 'package:nomnom_core/core.dart';
import 'package:test/test.dart';

import 'helpers.dart';

void main() {
  test('days have names', () {
    final now = DateTime(2026, 12, 28, 9);
    String name(DateTime added) => dayName(added, now);
    expect(name(DateTime(2026, 12, 28, 0, 1)), 'Today');
    expect(name(DateTime(2027)), 'Today'); // another device's clock is ahead
    expect(name(DateTime(2026, 12, 27, 23, 59)), 'Yesterday');
    expect(name(DateTime(2026, 12, 2)), 'Earlier this month');
    expect(name(DateTime(2026, 11, 30)), 'November');
    expect(name(DateTime(2025, 12, 28)), 'December 2025');
    expect(dayName(DateTime(2026, 11, 30), DateTime(2026, 12)), 'Yesterday');
  });

  test('links are grouped in order', () {
    final now = at(0).toLocal();
    final links = [
      link(0),
      link(1).copyWith(added: at(-86400)),
      link(2).copyWith(added: at(-86401)),
    ];
    expect(groupByDay(links, now).map((g) => g.links.length), [1, 2]);
  });

  test('tile letters', () {
    expect(tileLetter('The Zen of Erlang'), 'Z');
    expect(tileLetter('the'), 'T');
    expect(tileLetter('“quoted”'), 'Q');
    expect(tileLetter('été'), 'É');
    expect(tileLetter('日本'), '日');
    expect(tileLetter('…'), '?');
  });

  test('bubbles never overlap, stay inside, and never move', () {
    for (final (count, width) in [
      (1, 374.0),
      (2, 374.0),
      (16, 374.0),
      (60, 374.0),
      (60, 288.0),
      (40, 520.0),
    ]) {
      final tags = [
        for (var i = 0; i < count; i++) (tag: 'tag$i', count: 100 - i),
      ];
      final (:bubbles, :height) = packBubbles(tags, width);
      expect(bubbles, hasLength(count));
      expect(packBubbles(tags, width).bubbles, bubbles);
      for (final (i, a) in bubbles.indexed) {
        expect(a.x - a.radius, greaterThan(-.1));
        expect(a.x + a.radius, lessThan(width + .1));
        expect(a.y - a.radius, greaterThan(-.1));
        expect(a.y + a.radius, lessThan(height + .1));
        for (final b in bubbles.skip(i + 1)) {
          final apart = sqrt(pow(a.x - b.x, 2) + pow(a.y - b.y, 2));
          expect(apart, greaterThan(a.radius + b.radius + 3.9));
        }
      }
    }
    // The drawn example: 16 tags fit the drawn space.
    final drawn = packBubbles([
      for (var i = 0; i < 16; i++) (tag: '$i', count: 1),
    ], 374);
    expect(drawn.height, lessThan(520));
    expect(drawn.bubbles.first.radius, 62);
    expect(drawn.bubbles.last.radius, 34);
  });
}
