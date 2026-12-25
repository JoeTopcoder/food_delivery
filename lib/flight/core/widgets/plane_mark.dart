import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// An airliner seen from above — nose, swept wings, tailplane — flying right.
///
/// Drawn rather than taken from an icon font. Both places that need it want it
/// on a known axis: the route line runs horizontally and the login artwork
/// rotates it onto a flight path, and an icon whose glyph sits at some
/// diagonal of its own can only be squared up by guesswork.
class PlaneMark extends StatelessWidget {
  const PlaneMark({
    super.key,
    this.length = 20,
    this.color = AppColors.primary,
  });

  /// Nose-to-tail length, in logical pixels.
  final double length;

  final Color color;

  /// Nose-to-tail length as a multiple of [pathFor]'s span.
  static const double _lengthPerSpan = 2.06;

  /// Wingtip-to-wingtip as a multiple of that same span.
  static const double _spanPerSpan = 1.6;

  /// Half the outline, nose first, in units of the span. The other half is
  /// this mirrored — shorter to read, and impossible to get lopsided.
  static const List<Offset> _halfOutline = <Offset>[
    Offset(1.03, 0), // nose
    Offset(0.65, 0.09), // fuselage shoulder
    Offset(0.25, 0.11), // wing root, leading edge
    Offset(-0.31, 0.78), // wing tip, leading edge
    Offset(-0.49, 0.8), // wing tip, trailing edge
    Offset(-0.13, 0.18), // wing root, trailing edge
    Offset(-0.59, 0.14), // fuselage into the tail
    Offset(-0.83, 0.4), // tailplane tip, leading edge
    Offset(-0.97, 0.4), // tailplane tip, trailing edge
    Offset(-0.97, 0.12), // tail root
    Offset(-1.03, 0), // tail cone
  ];

  /// The outline at a given [span] — half the nose-to-tail length — centred on
  /// the origin and nosing along +x, so rotating it by a heading points it
  /// where it is going.
  static Path pathFor(double span) {
    final Path path = Path()..moveTo(_halfOutline.first.dx * span, 0);
    for (final Offset p in _halfOutline.skip(1)) {
      path.lineTo(p.dx * span, p.dy * span);
    }
    // Back up the mirrored side, skipping the two points already on the
    // centreline so the outline does not double back on itself.
    for (final Offset p in _halfOutline.reversed.skip(1)) {
      path.lineTo(p.dx * span, -p.dy * span);
    }
    return path..close();
  }

  /// The outline at a given nose-to-tail [length], centred on the origin and
  /// nosing along +x — for painters that fly the plane along a path of their
  /// own and need the shape without the widget around it.
  static Path pathForLength(double length) => pathFor(length / _lengthPerSpan);

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(length, length * _spanPerSpan / _lengthPerSpan),
      painter: _PlaneMarkPainter(color),
    );
  }
}

class _PlaneMarkPainter extends CustomPainter {
  const _PlaneMarkPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    canvas.drawPath(
      PlaneMark.pathFor(size.width / PlaneMark._lengthPerSpan),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_PlaneMarkPainter oldDelegate) =>
      oldDelegate.color != color;
}
