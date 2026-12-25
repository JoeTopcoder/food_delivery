import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// A dashed rule. Works in both axes and is used for route connectors and the
/// tear-off line on the boarding pass.
class DashedLine extends StatelessWidget {
  const DashedLine({
    super.key,
    this.axis = Axis.horizontal,
    this.color = AppColors.line,
    this.thickness = 1.4,
    this.dashLength = 4,
    this.gapLength = 4,
  });

  final Axis axis;
  final Color color;
  final double thickness;
  final double dashLength;
  final double gapLength;

  /// Lays a dashed run between two points.
  ///
  /// Exposed because the route lines paint their dashes alongside the stops,
  /// the trail and the aircraft, all from one painter — a nested [DashedLine]
  /// widget would only be able to draw the dashes.
  static void paintDashes(
    Canvas canvas,
    Offset from,
    Offset to,
    Paint paint, {
    double dashLength = 4,
    double gapLength = 4,
  }) {
    final double total = (to - from).distance;
    if (total <= 0) return;

    final Offset step = (to - from) / total;
    double at = 0;
    while (at < total) {
      final double end = math.min(at + dashLength, total);
      canvas.drawLine(from + step * at, from + step * end, paint);
      at = end + gapLength;
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: axis == Axis.horizontal ? double.infinity : thickness,
      height: axis == Axis.horizontal ? thickness : double.infinity,
      child: CustomPaint(
        painter: _DashedPainter(
          axis: axis,
          color: color,
          thickness: thickness,
          dashLength: dashLength,
          gapLength: gapLength,
        ),
      ),
    );
  }
}

class _DashedPainter extends CustomPainter {
  _DashedPainter({
    required this.axis,
    required this.color,
    required this.thickness,
    required this.dashLength,
    required this.gapLength,
  });

  final Axis axis;
  final Color color;
  final double thickness;
  final double dashLength;
  final double gapLength;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = thickness
      ..strokeCap = StrokeCap.round;

    final bool horizontal = axis == Axis.horizontal;
    DashedLine.paintDashes(
      canvas,
      horizontal ? Offset(0, size.height / 2) : Offset(size.width / 2, 0),
      horizontal
          ? Offset(size.width, size.height / 2)
          : Offset(size.width / 2, size.height),
      paint,
      dashLength: dashLength,
      gapLength: gapLength,
    );
  }

  @override
  bool shouldRepaint(_DashedPainter old) =>
      old.color != color ||
      old.axis != axis ||
      old.dashLength != dashLength ||
      old.gapLength != gapLength;
}
