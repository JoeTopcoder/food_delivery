import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/flight_glow.dart';
import 'flight_arc.dart';

/// Paints the flight over the wordmark: the glowing trail, the plane at its
/// head and the light that blooms where it lands.
///
/// Repaints off the splash's clock directly, so the moving parts never
/// rebuild a widget. With [still] set it paints the finished picture — the
/// whole arc and the resting glow, the plane already gone into the light.
class SplashFlightPainter extends CustomPainter {
  SplashFlightPainter({
    required this.progress,
    required this.arc,
    required this.em,
    this.still = false,
  }) : super(repaint: progress);

  /// The splash's one clock, 0..1 across the hold.
  final Animation<double> progress;

  final SplashArc arc;

  /// The wordmark's size after text scaling; every stroke and glow is sized
  /// in it, so the flight scales with the word.
  final double em;

  final bool still;

  @override
  void paint(Canvas canvas, Size size) {
    final double t = still ? 1 : progress.value;

    // The launch screen's flat midnight, lifting off the gradient.
    final double wake = still ? 1 : SplashTimeline.wakeAt(t);
    if (wake < 1) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = AppColors.midnight.withValues(alpha: 1 - wake),
      );
    }

    final double flown = still ? 1 : SplashTimeline.flownAt(t);
    _paintTrail(canvas, flown);
    _paintBloom(
      canvas,
      size.width,
      still ? SplashTimeline.restingBloom : SplashTimeline.bloomAt(t),
    );
    if (!still) _paintPlane(canvas, flown, SplashTimeline.planeAt(t));
  }

  /// The arc from take-off to [flown], coloured from its tail to its head.
  ///
  /// The colour runs round the circle with a sweep gradient, so it follows
  /// the curve exactly. The canvas is turned first so the gradient's seam —
  /// where its angle wraps from 2π back to 0 — falls in the middle of the
  /// part of the circle the arc never visits, well away from the glow.
  void _paintTrail(Canvas canvas, double flown) {
    final double sweep = arc.sweep * flown;
    if (sweep < 0.002) return;
    final double gap = 2 * math.pi - arc.sweep;
    final double from = gap / 2;

    canvas.save();
    canvas.translate(arc.center.dx, arc.center.dy);
    canvas.rotate(arc.startAngle - from);

    final Rect circle = Rect.fromCircle(
      center: Offset.zero,
      radius: arc.radius,
    );
    final ui.Gradient shader = ui.Gradient.sweep(
      Offset.zero,
      FlightGlow.trail,
      FlightGlow.trailStops,
      TileMode.clamp,
      from,
      from + sweep,
    );

    // A soft halo, then the line itself, crisp over it.
    FlightGlow.paintTrail(
      canvas,
      Path()..addArc(circle, from, sweep),
      shader,
      em: em,
    );
    canvas.restore();
  }

  /// The light at the end of the arc, sized by the bloom's
  /// [SplashBloom.reach]. On a narrow phone at large text the word reaches
  /// nearly to the edge; the flare shortens rather than run off the screen.
  void _paintBloom(Canvas canvas, double width, SplashBloom bloom) {
    final Offset c = arc.end;
    FlightGlow.paintBloom(
      canvas,
      c,
      em: em,
      glow: bloom.glow,
      reach: bloom.reach,
      room: math.max(0.0, width - c.dx - 6),
    );
  }

  /// The plane at the head of the trail, nose along the arc.
  void _paintPlane(Canvas canvas, double flown, double alpha) {
    FlightGlow.paintPlane(
      canvas,
      arc.pointAt(flown),
      arc.headingAt(flown),
      length: em * 0.32,
      alpha: alpha,
    );
  }

  @override
  bool shouldRepaint(SplashFlightPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.arc != arc ||
      oldDelegate.em != em ||
      oldDelegate.still != still;
}
