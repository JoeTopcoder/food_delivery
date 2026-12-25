import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/ambient_motion.dart';
import '../../../core/widgets/flight_glow.dart';

/// The flight path across the Select Flight header: a faint dashed arc
/// between two airports, flown over and over the way the splash flies its
/// plane over the wordmark.
///
/// Each pass is the splash in miniature. The plane takes off from the origin
/// and its trail grows behind it — night blue at the tail, cyan, then white
/// at the plane — with a soft glow under the line. Where it lands the light
/// blooms and settles, and then the trail and the light fade away together
/// so the next pass starts on a clean sky. A loop that faded as a whole has
/// no reset frame to give it away.
///
/// The plane is rotated onto the tangent of the curve, so it banks into the
/// climb, flies level over the top and noses down into the arrival.
class RouteArc extends StatelessWidget {
  const RouteArc({
    super.key,
    this.color = Colors.white,
    this.period = const Duration(milliseconds: 6400),
  });

  /// The colour of the dashed route and the stands at either end.
  final Color color;
  final Duration period;

  /// Where the arc's two ends sit, as a fraction of the box's height. The
  /// airport labels go directly under them.
  static const double anchorY = 0.86;

  /// How high the curve's control point is thrown above the anchors, again as
  /// a fraction of the height. The apex reaches about half of this.
  static const double _lift = 1.1;

  /// Nose-to-tail length of the aircraft.
  static const double planeLength = 24;

  /// The size the trail, glow and bloom are drawn at — the splash's
  /// proportions, scaled to the header's arc.
  static const double em = 46;

  // ── The timeline, as slices of one pass (0..1) ───────────────────────────

  /// Take-off to touchdown.
  static const (double, double) flight = (0.04, 0.62);

  /// The light where it lands: a quick swell, then a settle.
  static const (double, double) bloom = (0.58, 0.84);

  /// Trail and light fade out together before the next take-off.
  static const (double, double) fadeOut = (0.84, 0.98);

  /// The splash's own pace: a gentle take-off, an unhurried climb and a long,
  /// slowing glide into the light.
  static const Curve flightCurve = Cubic(0.42, 0, 0.28, 1);

  /// Where a still header parks the loop when motion is reduced: the plane
  /// over the middle of the arc, its trail behind it.
  static const double restingT = 0.33;

  static double _phase((double, double) window, double t) =>
      ((t - window.$1) / (window.$2 - window.$1)).clamp(0.0, 1.0);

  /// How much of the arc has been flown at [t], 0..1 of its length.
  static double flownAt(double t) => flightCurve.transform(_phase(flight, t));

  /// How visible the aircraft is at [t]: it fades in on take-off and
  /// dissolves into the light as it lands.
  static double fadeAt(double t) {
    if (t <= 0 || t >= 1) return 0;
    final double arriving = _phase((flight.$1, flight.$1 + 0.04), t);
    final double landing = 1 - _phase((flight.$2 - 0.03, flight.$2 + 0.03), t);
    return math.min(arriving, landing);
  }

  /// How much of the trail and the light is left at [t]: 1 through the pass,
  /// easing to 0 as it ends.
  static double afterglowAt(double t) =>
      1 - Curves.easeInOut.transform(_phase(fadeOut, t));

  /// The bloom at [t]: its brightness and size.
  static ({double glow, double reach}) bloomAt(double t) {
    const double peak = 0.3;
    final double p = _phase(bloom, t);
    if (p == 0) return (glow: 0, reach: 0);
    if (p < peak) {
      final double k = Curves.easeOutCubic.transform(p / peak);
      return (glow: k, reach: 0.45 + 0.65 * k);
    }
    final double k = Curves.easeInOutSine.transform((p - peak) / (1 - peak));
    return (glow: 1 - 0.28 * k, reach: 1.1 - 0.28 * k);
  }

  /// The route across a box of [size], nosing left to right.
  static Path routeFor(Size size, {double inset = 0}) {
    final double y = size.height * anchorY;
    return Path()
      ..moveTo(inset, y)
      ..quadraticBezierTo(
        size.width / 2,
        y - size.height * _lift,
        size.width - inset,
        y,
      );
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AmbientMotion(
        period: period,
        restingValue: restingT,
        // The arc redraws every frame; the panel behind it should not.
        builder: (context, t) => RepaintBoundary(
          child: CustomPaint(
            painter: _RouteArcPainter(t: t, color: color),
          ),
        ),
      ),
    );
  }
}

class _RouteArcPainter extends CustomPainter {
  const _RouteArcPainter({required this.t, required this.color});

  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final ui.PathMetric metric = RouteArc.routeFor(size).computeMetrics().first;
    final double length = metric.length;

    // The route itself, dashed the whole way so both ends of the journey are
    // always readable — the flight only ever lights part of it.
    final Paint dashes = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round
      ..color = color.withValues(alpha: 0.26);
    for (double at = 0; at < length; at += 12) {
      canvas.drawPath(metric.extractPath(at, math.min(at + 5, length)), dashes);
    }

    _paintStands(canvas, metric, length);

    final double after = RouteArc.afterglowAt(t);
    final double flown = RouteArc.flownAt(t);
    final double head = length * flown;

    if (after > 0 && head > 1) _paintTrail(canvas, metric, head, after);

    final ({double glow, double reach}) bloom = RouteArc.bloomAt(t);
    if (bloom.glow > 0 && after > 0) {
      final Offset end = metric.getTangentForOffset(length)!.position;
      FlightGlow.paintBloom(
        canvas,
        end,
        em: RouteArc.em,
        glow: bloom.glow * after,
        reach: bloom.reach,
        // The panel runs a little past the arc's box; the flare stops short
        // of the screen edge.
        room: 26,
      );
    }

    final double fade = RouteArc.fadeAt(t);
    if (fade > 0) {
      final ui.Tangent tangent = metric.getTangentForOffset(head)!;
      FlightGlow.paintPlane(
        canvas,
        tangent.position,
        // Screen space, so the heading is the tangent's own atan2 —
        // Tangent.angle measures counter-clockwise from +x and would fly the
        // plane upside down.
        math.atan2(tangent.vector.dy, tangent.vector.dx),
        length: RouteArc.planeLength,
        alpha: fade,
      );
    }
  }

  /// A lit stand at each end, and a ring that swells out of the origin as the
  /// plane takes off.
  void _paintStands(Canvas canvas, ui.PathMetric metric, double length) {
    final Offset origin = metric.getTangentForOffset(0)!.position;
    final Offset destination = metric.getTangentForOffset(length)!.position;

    final double takeOff = ((t - RouteArc.flight.$1) / 0.22).clamp(0.0, 1.0);
    if (takeOff > 0 && takeOff < 1) {
      canvas.drawCircle(
        origin,
        ui.lerpDouble(6, 18, takeOff)!,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3
          ..color = color.withValues(alpha: 0.38 * (1 - takeOff)),
      );
    }
    for (final Offset at in [origin, destination]) {
      canvas
        ..drawCircle(at, 7, Paint()..color = color.withValues(alpha: 0.18))
        ..drawCircle(at, 3.5, Paint()..color = color);
    }
  }

  /// The flown part of the arc, coloured tail to head the way the splash's
  /// trail is. The arc never doubles back across the box, so a gradient laid
  /// left to right follows it.
  void _paintTrail(
    Canvas canvas,
    ui.PathMetric metric,
    double head,
    double after,
  ) {
    final Offset from = metric.getTangentForOffset(0)!.position;
    final Offset to = metric.getTangentForOffset(head)!.position;
    if (to.dx - from.dx < 1) return;
    FlightGlow.paintTrail(
      canvas,
      metric.extractPath(0, head),
      ui.Gradient.linear(
        Offset(from.dx, 0),
        Offset(to.dx, 0),
        FlightGlow.trailAt(after),
        FlightGlow.trailStops,
      ),
      em: RouteArc.em,
    );
  }

  @override
  bool shouldRepaint(_RouteArcPainter old) => old.t != t || old.color != color;
}
