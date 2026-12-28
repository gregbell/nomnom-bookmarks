import 'package:flutter/widgets.dart';
import 'package:path_parsing/path_parsing.dart';

/// The drawn icons, with the exact shapes from design/prototype. Each is on a
/// 24 by 24 grid, in one line color.
enum NomIcons {
  settings(
    ['M4 7h9M19 7h1M4 17h1M11 17h9'],
    circles: [(16, 7, 2.6), (8, 17, 2.6)],
  ),
  open(['M8 16L17 7M9.5 7H17v7.5']),
  links(
    ['M8 6h12M8 12h12M8 18h12'],
    dots: 'M4 6h.01M4 12h.01M4 18h.01',
    stroke: 2.1,
  ),
  tags(
    [],
    circles: [(9, 9.5, 5.5), (17.5, 15.5, 3.5), (9.5, 19, 1.8)],
    stroke: 2.1,
  ),
  search(['M16 16l4.5 4.5'], circles: [(11, 11, 6.5)], stroke: 2.1),
  add(['M12 5v14M5 12h14'], stroke: 2.6),
  close(['M6 6l12 12M18 6L6 18'], stroke: 2.3),
  copy([
    'M11.5 8.5h5a3 3 0 0 1 3 3v5a3 3 0 0 1 -3 3h-5a3 3 0 0 1 -3 -3v-5a3 3 0 0 1 3 -3z',
    'M5.5 15.5A2 2 0 0 1 4 13.5V6.5A2.5 2.5 0 0 1 6.5 4h7a2 2 0 0 1 2 1.5',
  ]),
  edit(['M4.5 19.5l1-4L16 5a2.1 2.1 0 0 1 3 3L8.5 18.5z']),
  delete(['M5 7h14M10 7V4.5h4V7M7 7l.8 12.5h8.4L17 7']),
  next(['M5 12h14M13 6l6 6-6 6'], stroke: 2.4),
  check(['M5 12.5l4.5 4.5L19 7.5'], stroke: 2.4);

  const NomIcons(
    this.paths, {
    this.circles = const [],
    this.dots,
    this.stroke = 2,
  });

  final List<String> paths;
  final List<(double, double, double)> circles;

  /// Drawn a little thicker, as round dots.
  final String? dots;
  final double stroke;
}

class NomIcon extends StatelessWidget {
  const NomIcon(this.icon, {super.key, this.size = 22, this.color});

  final NomIcons icon;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _IconPainter(
      icon,
      color ??
          IconTheme.of(context).color ??
          DefaultTextStyle.of(context).style.color!,
    ),
  );
}

class _IconPainter extends CustomPainter {
  _IconPainter(this.icon, this.color);
  final NomIcons icon;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = icon.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final path in icon.paths) {
      canvas.drawPath(svgPath(path), paint);
    }
    for (final (x, y, r) in icon.circles) {
      canvas.drawCircle(Offset(x, y), r, paint);
    }
    if (icon.dots case final dots?) {
      canvas.drawPath(svgPath(dots), paint..strokeWidth = 3);
    }
  }

  @override
  bool shouldRepaint(_IconPainter old) =>
      old.icon != icon || old.color != color;
}

final _parsed = <String, Path>{};

/// Turns the `d` of an SVG path into something Flutter can draw.
Path svgPath(String d) => _parsed[d] ??= () {
  final path = _PathProxy();
  writeSvgPathDataToPath(d, path);
  return path.path;
}();

class _PathProxy extends PathProxy {
  final path = Path();
  @override
  void close() => path.close();
  @override
  void cubicTo(
    double x1,
    double y1,
    double x2,
    double y2,
    double x3,
    double y3,
  ) => path.cubicTo(x1, y1, x2, y2, x3, y3);
  @override
  void lineTo(double x, double y) => path.lineTo(x, y);
  @override
  void moveTo(double x, double y) => path.moveTo(x, y);
}

/// The mouth with a bookmark for a tongue.
class NomLogo extends StatelessWidget {
  const NomLogo({super.key, required this.size, this.corner = .27});

  final double size;

  /// Corner radius as a part of the size.
  final double corner;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(size: Size.square(size), painter: _LogoPainter(corner)),
  );
}

class _LogoPainter extends CustomPainter {
  _LogoPainter(this.corner);
  final double corner;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    canvas.drawRRect(
      RRect.fromLTRBR(0, 0, 100, 100, Radius.circular(corner * 100)),
      Paint()..color = const Color(0xFFFFB627),
    );
    canvas.drawPath(
      svgPath('M20 31h60a4 4 0 0 1 4 4.3A34 34 0 0 1 16 35.3 4 4 0 0 1 20 31Z'),
      Paint()..color = const Color(0xFF24122E),
    );
    canvas.drawPath(
      svgPath(
        'M37 58a13 13 0 0 1 26 0v29.5a2 2 0 0 1-3.2 1.6L50 81.5l-9.8 7.6A2 2 0 0 1 37 87.5Z',
      ),
      Paint()..color = const Color(0xFFFF6F7D),
    );
  }

  @override
  bool shouldRepaint(_LogoPainter old) => old.corner != corner;
}
