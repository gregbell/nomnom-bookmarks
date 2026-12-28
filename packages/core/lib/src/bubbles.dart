import 'dart:math';

import 'find.dart';

/// Where a tag's bubble goes. [x] and [y] are its center.
typedef Bubble = ({String tag, int count, double x, double y, double radius});

/// Packs one bubble per tag into [width], largest first, each as close to the
/// middle as it fits. The same tags always give the same picture.
({List<Bubble> bubbles, double height}) packBubbles(
  List<TagCount> tags,
  double width, {
  double gap = 4,
}) {
  final placed = <Bubble>[];
  for (final (i, tag) in tags.indexed) {
    final r = min(_radius(i, tags.length), width / 2);
    var best = (x: 0.0, y: 0.0), bestScore = double.infinity;
    for (final spot in _spots(placed, r, gap)) {
      if (spot.x.abs() + r > width / 2 + .01) continue;
      // Sideways counts for more, so the cloud grows tall, not wide.
      final score = pow(spot.x * 1.25, 2) + pow(spot.y, 2);
      if (score >= bestScore - .01) continue;
      final fits = placed.every(
        (b) =>
            sqrt(pow(b.x - spot.x, 2) + pow(b.y - spot.y, 2)) >=
            b.radius + r + gap - .01,
      );
      if (fits) {
        best = spot;
        bestScore = score.toDouble();
      }
    }
    placed.add((
      tag: tag.tag,
      count: tag.count,
      x: best.x,
      y: best.y,
      radius: r,
    ));
  }
  if (placed.isEmpty) return (bubbles: placed, height: 0);
  final top = placed.map((b) => b.y - b.radius).reduce(min);
  final bottom = placed.map((b) => b.y + b.radius).reduce(max);
  return (
    bubbles: [
      for (final b in placed)
        (
          tag: b.tag,
          count: b.count,
          x: b.x + width / 2,
          y: b.y - top,
          radius: b.radius,
        ),
    ],
    height: bottom - top,
  );
}

/// The size says how a tag ranks among the others, not how often it is used, so
/// the picture looks right with 20 links and with 5,000.
double _radius(int rank, int all) {
  final first = max(1, (all / 8).round());
  final second = first + (all / 5).round();
  final third = second + (all / 4).round();
  return rank < first
      ? 62
      : rank < second
      ? 53
      : rank < third
      ? 43
      : 34;
}

/// Places worth trying: the middle, around each bubble, and touching two.
Iterable<({double x, double y})> _spots(
  List<Bubble> placed,
  double r,
  double gap,
) sync* {
  yield (x: 0, y: 0);
  for (final (i, a) in placed.indexed) {
    final ra = a.radius + r + gap;
    for (var step = 0; step < 24; step++) {
      final angle = pi / 2 + step * pi / 12;
      yield (x: a.x + ra * cos(angle), y: a.y + ra * sin(angle));
    }
    for (final b in placed.skip(i + 1)) {
      final rb = b.radius + r + gap;
      final dx = b.x - a.x, dy = b.y - a.y;
      final d = sqrt(dx * dx + dy * dy);
      if (d > ra + rb || d == 0) continue;
      final along = (ra * ra - rb * rb + d * d) / (2 * d);
      final away = sqrt(max(0, ra * ra - along * along));
      final x = a.x + along * dx / d, y = a.y + along * dy / d;
      yield (x: x + away * dy / d, y: y - away * dx / d);
      yield (x: x - away * dy / d, y: y + away * dx / d);
    }
  }
}
