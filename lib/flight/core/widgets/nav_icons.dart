import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// The four tabs of the bottom bar, each drawn as one icon in two weights.
///
/// Drawn rather than taken from the icon font. Iconsax has a glyph for each
/// idea, but no four of them were drawn as a family: the ticket, radar and
/// person all carried different weights, corner radii and amounts of ink, so
/// the bar read as four borrowed parts. These share one grid, one stroke and
/// one corner language — and each live glyph is its idle outline filled in,
/// so the swap on selection changes weight, never shape or size.
enum NavGlyph {
  /// Home — the house the app opens on.
  home,

  /// My Flights — an airliner climbing away, the most literal "my flights".
  flights,

  /// Status — a pin standing in its ground ring: where the aircraft is right
  /// now, which is what live tracking answers.
  status,

  /// Profile — head and shoulders: "me".
  profile,
}

/// One tab icon, [filled] for the live tab and outline otherwise.
///
/// Laid out like an [Icon] of the same [size], so it drops into the bar's
/// existing slot, scale and cross-fade unchanged.
class NavIcon extends StatelessWidget {
  const NavIcon(
    this.glyph, {
    super.key,
    required this.filled,
    required this.color,
    this.size = 21,
  });

  final NavGlyph glyph;

  /// Solid for the live tab, outline for the rest.
  final bool filled;

  final Color color;

  /// Edge of the square the glyph is drawn in, e.g. 21.
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _NavIconPainter(glyph, filled: filled, color: color),
      ),
    );
  }
}

/// Every glyph is drawn on a 24-unit square, the icon-font convention, and
/// scaled to the widget. Outlines keep about two units of margin; the stroke
/// lands at ~1.4px in the bar's 21px slot, a hair over the icon font's linear
/// weight so the grey idle tabs keep their presence on white.
const double _grid = 24;
const double _stroke = 1.6;

class _NavIconPainter extends CustomPainter {
  const _NavIconPainter(
    this.glyph, {
    required this.filled,
    required this.color,
  });

  final NavGlyph glyph;
  final bool filled;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final double unit = size.shortestSide / _grid;
    canvas.save();
    canvas.scale(unit);
    // Its own layer so the details punched out of a solid glyph — the door,
    // the pin's eye — show whatever is behind the bar, not a painted white.
    canvas.saveLayer(const Rect.fromLTWH(0, 0, _grid, _grid), Paint());

    final Paint line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final Paint ink = Paint()..color = color;
    final Paint punch = Paint()..blendMode = BlendMode.dstOut;
    final Paint punchLine = Paint()
      ..blendMode = BlendMode.dstOut
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;

    // Filled and then stroked at the outline's own width, so a solid glyph's
    // edge sits exactly where its outline twin's outer edge does.
    void solid(Path path) {
      canvas.drawPath(path, ink);
      canvas.drawPath(path, line);
    }

    void shape(Path path) => filled ? solid(path) : canvas.drawPath(path, line);

    switch (glyph) {
      case NavGlyph.home:
        shape(_house);
        const Offset doorTop = Offset(12, 15.6);
        const Offset doorFoot = Offset(12, 17.6);
        canvas.drawLine(doorTop, doorFoot, filled ? punchLine : line);

      case NavGlyph.flights:
        shape(_plane);

      case NavGlyph.status:
        // The ring is open across the back, where the pin stands in it.
        canvas.drawArc(_ground, -math.pi * 0.07, math.pi * 1.14, false, line);
        shape(_pin);
        if (filled) {
          canvas.drawCircle(_pinEye, 2.3, punch);
        } else {
          canvas.drawCircle(_pinEye, 2.2, line);
        }

      case NavGlyph.profile:
        shape(_head);
        // Open shoulders in outline, like the font's own; closed along the
        // foot once they are solid.
        if (filled) {
          solid(Path.from(_shoulders)..close());
        } else {
          canvas.drawPath(_shoulders, line);
        }
    }

    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_NavIconPainter oldDelegate) =>
      oldDelegate.glyph != glyph ||
      oldDelegate.filled != filled ||
      oldDelegate.color != color;
}

// Geometry, in grid units.

/// A pentagon house with softened corners — rounder at the foot than at the
/// eaves, so it sits rather than perches.
final Path _house = _rounded(
  const [
    Offset(12, 3.2),
    Offset(20.4, 9.9),
    Offset(20.4, 20.4),
    Offset(3.6, 20.4),
    Offset(3.6, 9.9),
  ],
  const [2.0, 2.4, 3.4, 3.4, 2.4],
);

/// The right half of an airliner seen from above, nose up, with the corner
/// radius at each point. The fuselage is fuller than the brand's PlaneMark so
/// the outline still has air inside it at 21px.
const List<(Offset, double)> _planeHalf = [
  (Offset(0, -10.2), 0.6), // nose — an ogive traced in three points
  (Offset(0.85, -9.88), 0.6),
  (Offset(1.47, -9.0), 0.6),
  (Offset(1.7, -7.8), 0.6),
  (Offset(1.7, -2.6), 0.6), // wing root, leading edge
  (Offset(9.6, 2.4), 0.9), // wing tip
  (Offset(9.6, 4.2), 0.9),
  (Offset(1.7, 1.8), 0.5), // wing root, trailing edge
  (Offset(1.7, 6.2), 0.5),
  (Offset(4.8, 8.6), 0.7), // tailplane tip
  (Offset(4.8, 10.0), 0.7),
  (Offset(0, 9.2), 0.6), // tail
];

/// Climbing away to the upper right, scaled up a touch: a diagonal shape
/// leaves its corners empty and reads smaller than a box of the same span.
final Path _plane = () {
  const double heading = math.pi / 4;
  const double scale = 1.05;
  final double cos = math.cos(heading), sin = math.sin(heading);
  Offset turn(Offset p) =>
      Offset(p.dx * cos - p.dy * sin, p.dx * sin + p.dy * cos) * scale;

  final points = <Offset>[];
  final radii = <double>[];
  for (final (Offset p, double r) in _planeHalf) {
    points.add(turn(p));
    radii.add(r * scale);
  }
  // Back up the left side, skipping the nose and tail already on the
  // centreline.
  for (final (Offset p, double r)
      in _planeHalf.reversed.skip(1).take(_planeHalf.length - 2)) {
    points.add(turn(Offset(-p.dx, p.dy)));
    radii.add(r * scale);
  }
  final Path plane = _rounded(points, radii);
  return plane.shift(const Offset(12, 12) - plane.getBounds().center);
}();

const Offset _pinEye = Offset(12, 9.0);

final Path _pin = Path()
  ..moveTo(12, 18.2)
  ..cubicTo(8.3, 14.8, 5.8, 11.9, 5.8, 9.0)
  ..arcToPoint(const Offset(18.2, 9.0), radius: const Radius.circular(6.2))
  ..cubicTo(18.2, 11.9, 15.7, 14.8, 12, 18.2)
  ..close();

final Rect _ground = Rect.fromCenter(
  center: const Offset(12, 18.6),
  width: 15.6,
  height: 4.4,
);

final Path _head = Path()
  ..addOval(Rect.fromCircle(center: const Offset(12, 7.2), radius: 3.9));

final Path _shoulders = Path()
  ..moveTo(4.4, 20.6)
  ..cubicTo(4.4, 16.6, 7.8, 14.0, 12, 14.0)
  ..cubicTo(16.2, 14.0, 19.6, 16.6, 19.6, 20.6);

/// A closed polygon through [points] with each corner eased off by its radius
/// — a quadratic through the vertex, which is softer than a true arc and
/// matches how the icon font rounds its own corners.
Path _rounded(List<Offset> points, List<double> radii) {
  final Path path = Path();
  final int n = points.length;
  for (var i = 0; i < n; i++) {
    final Offset vertex = points[i];
    final Offset toPrev = points[(i - 1 + n) % n] - vertex;
    final Offset toNext = points[(i + 1) % n] - vertex;
    final double r = radii[i];
    final Offset from =
        vertex + toPrev / toPrev.distance * math.min(r, toPrev.distance / 2);
    final Offset to =
        vertex + toNext / toNext.distance * math.min(r, toNext.distance / 2);
    if (i == 0) {
      path.moveTo(from.dx, from.dy);
    } else {
      path.lineTo(from.dx, from.dy);
    }
    path.quadraticBezierTo(vertex.dx, vertex.dy, to.dx, to.dy);
  }
  return path..close();
}
