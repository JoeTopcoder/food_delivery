import 'package:material_ui/material_ui.dart';

/// The outline of a fuselage seen from above: an ogive nose, a straight cabin
/// between the wings, and a tail tapering to a slim rounded cone.
///
/// A rounded rectangle gets the cabin right and the aircraft wrong — both ends
/// of a fuselage narrow, and the nose narrows on a curve rather than a radius.
/// This is a [ShapeBorder] rather than a painter so the cabin can go on being
/// an ordinary [Container]: the fill, the hairline and the clip all come off
/// the one path.
class FuselageBorder extends OutlinedBorder {
  const FuselageBorder({
    super.side = BorderSide.none,
    this.nose = 132,
    this.tail = 96,
  });

  /// How far back the nose takes to reach full width. Nothing that has to sit
  /// at full height — a row of seats — may start before it.
  final double nose;

  /// And how far forward of the tip the tail starts closing in.
  final double tail;

  /// Half the height the tail has left by the time it ends.
  static const double _tailFraction = 0.13;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.strokeInset);

  @override
  ShapeBorder scale(double t) =>
      FuselageBorder(side: side.scale(t), nose: nose * t, tail: tail * t);

  @override
  FuselageBorder copyWith({BorderSide? side, double? nose, double? tail}) =>
      FuselageBorder(
        side: side ?? this.side,
        nose: nose ?? this.nose,
        tail: tail ?? this.tail,
      );

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => getOuterPath(
    rect.deflate(side.strokeInset),
    textDirection: textDirection,
  );

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) {
    final double top = rect.top;
    final double bottom = rect.bottom;
    final double cy = rect.center.dy;
    final double half = rect.height / 2;

    final double shoulder = rect.left + nose;
    final double waist = rect.right - tail;
    final double tailHalf = half * _tailFraction;
    final double tip = rect.right - 5;

    return Path()
      ..moveTo(rect.left, cy)
      // Nose: leaves the tip almost vertically, then flattens onto the wall.
      ..cubicTo(
        rect.left + nose * 0.04,
        cy - half * 0.62,
        rect.left + nose * 0.46,
        top,
        shoulder,
        top,
      )
      ..lineTo(waist, top)
      // Tail: narrows from the moment it starts, gently and then faster,
      // into a slim cone — the aft fuselage of an airliner, not a bullet.
      ..cubicTo(
        waist + tail * 0.5,
        top,
        rect.right - tail * 0.24,
        cy - tailHalf * 1.7,
        tip,
        cy - tailHalf,
      )
      ..quadraticBezierTo(rect.right, cy - tailHalf * 0.5, rect.right, cy)
      ..quadraticBezierTo(rect.right, cy + tailHalf * 0.5, tip, cy + tailHalf)
      ..cubicTo(
        rect.right - tail * 0.24,
        cy + tailHalf * 1.7,
        waist + tail * 0.5,
        bottom,
        waist,
        bottom,
      )
      ..lineTo(shoulder, bottom)
      ..cubicTo(
        rect.left + nose * 0.46,
        bottom,
        rect.left + nose * 0.04,
        cy + half * 0.62,
        rect.left,
        cy,
      )
      ..close();
  }

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none) return;
    canvas.drawPath(
      getOuterPath(rect.deflate(side.width / 2), textDirection: textDirection),
      side.toPaint(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is FuselageBorder &&
      other.side == side &&
      other.nose == nose &&
      other.tail == tail;

  @override
  int get hashCode => Object.hash(side, nose, tail);
}
