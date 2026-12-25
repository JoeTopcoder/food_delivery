import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import 'dashed_line.dart';
import 'plane_mark.dart';

/// Departure ●━━✈┈┈● arrival: the leg between two airports, with the aircraft
/// parked at the middle of it.
///
/// The plane rides bare on the line rather than in a filled disc — at this
/// size a badge reads as a third stop rather than as the aircraft between the
/// two real ones. Behind it the line is solid and ahead of it dashed, so the
/// crossing reads as underway at a glance.
///
/// It does not move. A listing is a page of these, and a page of aircraft all
/// crawling at once is a page nothing can be read on — the only flight that
/// actually flies is the single one across the Select Flight header.
class FlightPathLine extends StatelessWidget {
  const FlightPathLine({super.key, this.planeLength = 21});

  final double planeLength;

  /// Tall enough for the plane and its stops, and no taller — the row it sits
  /// in is measured off it.
  static const double height = 22;

  /// Radius of the stand at either end.
  static const double stopRadius = 7;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _TrackPainter(planeLength: planeLength),
            ),
          ),
          Positioned.fill(
            child: Center(child: PlaneMark(length: planeLength)),
          ),
        ],
      ),
    );
  }
}

class _TrackPainter extends CustomPainter {
  const _TrackPainter({required this.planeLength});

  final double planeLength;

  @override
  void paint(Canvas canvas, Size size) {
    final double y = size.height / 2;
    final double left = FlightPathLine.stopRadius;
    final double right = size.width - FlightPathLine.stopRadius;
    if (right <= left) return;

    DashedLine.paintDashes(
      canvas,
      Offset(left, y),
      Offset(right, y),
      Paint()
        ..color = AppColors.line
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round,
      dashLength: 3,
      gapLength: 4,
    );

    // The half already flown, drawn solid up to the plane's tail — a sky-cyan
    // contrail, the same light the splash's arc leaves behind, brightening
    // towards the plane.
    final double trailEnd = size.width / 2 - planeLength * 0.7;
    if (trailEnd > left) {
      canvas.drawLine(
        Offset(left, y),
        Offset(trailEnd, y),
        Paint()
          ..shader = LinearGradient(
            colors: [
              AppColors.secondary.withValues(alpha: 0.25),
              AppColors.secondary,
            ],
          ).createShader(Rect.fromLTRB(left, y - 1, trailEnd, y + 1))
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round,
      );
    }

    for (final double at in <double>[left, right]) {
      canvas
        ..drawCircle(
          Offset(at, y),
          FlightPathLine.stopRadius,
          Paint()..color = AppColors.primarySoft,
        )
        ..drawCircle(Offset(at, y), 3.5, Paint()..color = AppColors.primary);
    }
  }

  @override
  bool shouldRepaint(_TrackPainter old) => old.planeLength != planeLength;
}
