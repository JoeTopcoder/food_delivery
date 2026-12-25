import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/dashed_line.dart';
import '../../../core/widgets/plane_mark.dart';

/// ●━━━✈┈┈┈┈○ — how far along its route a flight is.
///
/// The aircraft is parked where the flight actually is: on the origin's
/// stand before departure, part-way along in the air, at the far stand once
/// landed. Behind it the way flown is the splash's trail put on paper — one
/// crisp line rising out of a faint royal blue at the origin and brightening
/// into sky cyan at the plane, the same contrail the home passes draw — and
/// ahead of it the way still to go is dashed. Nothing is blurred: on a white
/// card anything soft under the line reads as a smudge.
///
/// The live board moves [progress] on every second; the plane glides
/// between those readings rather than stepping, so a flight being watched
/// is seen to creep along its route.
class FlightProgressTrack extends StatelessWidget {
  const FlightProgressTrack({
    super.key,
    required this.progress,
    this.cancelled = false,
    this.planeLength = 18,
  });

  /// 0 on the stand, 1 at the far gate.
  final double progress;

  /// Greys the whole route out — nothing is flying it.
  final bool cancelled;

  final double planeLength;

  static const double height = 22;

  /// How long the plane takes to glide from one reading to the next — the
  /// live clock's second, so it never stands still between them.
  static const Duration glide = Duration(seconds: 1);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: progress.clamp(0.0, 1.0)),
        duration: glide,
        builder: (context, at, _) => CustomPaint(
          painter: _TrackPainter(
            progress: at,
            cancelled: cancelled,
            planeLength: planeLength,
          ),
        ),
      ),
    );
  }
}

class _TrackPainter extends CustomPainter {
  const _TrackPainter({
    required this.progress,
    required this.cancelled,
    required this.planeLength,
  });

  final double progress;
  final bool cancelled;
  final double planeLength;

  static const double _stop = 6;

  @override
  void paint(Canvas canvas, Size size) {
    final double y = size.height / 2;
    final double left = _stop;
    final double right = size.width - _stop;
    if (right - left < planeLength * 2) return;

    // The plane's centre runs between the two stands without ever covering
    // them, so "still at the gate" and "just landed" both read clearly: at
    // either end it stands just clear of the stand's halo.
    final double run = _stop + planeLength * 0.5 + 1.5;
    final double x = left + run + (right - left - run * 2) * progress;
    final double tail = x - planeLength * 0.5;
    final double nose = x + planeLength * 0.55;

    // Still to fly: dashed, from the nose on.
    if (nose < right) {
      DashedLine.paintDashes(
        canvas,
        Offset(nose + 2, y),
        Offset(right, y),
        Paint()
          ..color = cancelled ? AppColors.line : AppColors.lineOnCanvas
          ..strokeWidth = 1.4
          ..strokeCap = StrokeCap.round,
        dashLength: 3,
        gapLength: 4,
      );
    }
    // Flown: the contrail, from the origin's stand up to the tail.
    if (!cancelled && tail - 2 > left && progress > 0) {
      final Rect flown = Rect.fromLTRB(left, y - 1, tail - 2, y + 1);
      canvas.drawLine(
        Offset(left, y),
        Offset(tail - 2, y),
        Paint()
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..shader = LinearGradient(
            colors: [
              AppColors.primary.withValues(alpha: 0.18),
              AppColors.primary,
              AppColors.secondary,
            ],
            stops: const [0, 0.55, 1],
          ).createShader(flown),
      );
    }

    final Color stand = cancelled ? AppColors.inkFaint : AppColors.primary;
    for (final (double at, bool reached) in [
      (left, !cancelled),
      (right, progress >= 1),
    ]) {
      canvas.drawCircle(
        Offset(at, y),
        _stop,
        Paint()
          ..color = cancelled ? AppColors.surfaceAlt : AppColors.primarySoft,
      );
      if (reached) {
        canvas.drawCircle(Offset(at, y), 3, Paint()..color = stand);
      } else {
        canvas.drawCircle(
          Offset(at, y),
          2.8,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4
            ..color = stand,
        );
      }
    }

    canvas
      ..save()
      ..translate(x, y)
      ..drawPath(
        PlaneMark.pathForLength(planeLength),
        Paint()..color = cancelled ? AppColors.inkFaint : AppColors.primary,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_TrackPainter old) =>
      old.progress != progress ||
      old.cancelled != cancelled ||
      old.planeLength != planeLength;
}
