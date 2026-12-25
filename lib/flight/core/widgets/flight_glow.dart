import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import 'plane_mark.dart';

/// The look of a flight drawn on the brand's night sky, shared by the splash
/// and the Select Flight header so the two read as the same plane: a trail
/// that rises out of night blue into cyan and white at its head, a white
/// plane in a faint cyan halo, and a soft bloom of light where it lands.
///
/// Everything is sized in [em]s — the splash passes its wordmark's font size,
/// the header a size that suits its arc — so the parts keep their proportions
/// at any scale.
abstract final class FlightGlow {
  /// The trail, tail to head: a faint night blue barely lifted off the sky,
  /// through the brand cyan, to white where the plane is.
  static const List<Color> trail = [
    Color(0x383550B5),
    Color(0xA63550B5),
    AppColors.secondary,
    Colors.white,
  ];
  static const List<double> trailStops = [0.0, 0.3, 0.74, 1.0];

  /// [trail] with every colour's opacity scaled by [k], for a trail that is
  /// fading out as a whole.
  static List<Color> trailAt(double k) => k >= 1
      ? trail
      : [for (final Color c in trail) c.withValues(alpha: c.a * k)];

  /// The trail's soft halo, laid under its crisp line.
  static double haloWidth(double em) => em * 0.12;
  static double haloBlur(double em) => em * 0.075;

  /// The trail's crisp line.
  static double lineWidth(double em) => math.max(1.4, em * 0.032);

  /// Strokes [path] as a trail: the halo, then the line crisp over it, both
  /// painted with [shader].
  static void paintTrail(
    Canvas canvas,
    Path path,
    Shader shader, {
    required double em,
  }) {
    canvas
      ..drawPath(
        path,
        Paint()
          ..shader = shader
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = haloWidth(em)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, haloBlur(em)),
      )
      ..drawPath(
        path,
        Paint()
          ..shader = shader
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = lineWidth(em),
      );
  }

  /// The plane at [at], nosing along [heading] (radians clockwise from +x),
  /// over a faint cyan halo so its white outline stays legible against the
  /// white head of the trail.
  static void paintPlane(
    Canvas canvas,
    Offset at,
    double heading, {
    required double length,
    double alpha = 1,
  }) {
    if (alpha <= 0) return;
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(heading)
      ..drawCircle(
        Offset.zero,
        length * 0.75,
        Paint()
          ..color = AppColors.secondary.withValues(alpha: 0.28 * alpha)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, length * 0.45),
      )
      ..drawPath(
        PlaneMark.pathForLength(length),
        Paint()..color = Colors.white.withValues(alpha: alpha),
      )
      ..restore();
  }

  /// The light where the flight lands: a soft round glow, a bright core and
  /// a small four-point flare. [glow] is its brightness and [reach] its size,
  /// both about 0..1. [room] caps the flare's horizontal arm, so it shortens
  /// rather than run off the edge of whatever it is drawn on.
  static void paintBloom(
    Canvas canvas,
    Offset c, {
    required double em,
    required double glow,
    required double reach,
    double room = double.infinity,
  }) {
    if (glow <= 0) return;
    final double g = glow.clamp(0.0, 1.0);
    final double halo = em * 0.66 * reach;

    // Falls off roughly like a Gaussian, so the glow has no visible rim.
    canvas.drawCircle(
      c,
      halo,
      Paint()
        ..shader = ui.Gradient.radial(
          c,
          halo,
          [
            Colors.white.withValues(alpha: 0.6 * g),
            Colors.white.withValues(alpha: 0.26 * g),
            AppColors.secondary.withValues(alpha: 0.12 * g),
            AppColors.secondary.withValues(alpha: 0.035 * g),
            AppColors.secondary.withValues(alpha: 0),
          ],
          const [0.0, 0.14, 0.38, 0.68, 1.0],
        ),
    );

    _paintRay(canvas, c, math.min(em * 0.95 * reach, room), em * 0.028, 0, g);
    _paintRay(canvas, c, em * 0.5 * reach, em * 0.024, math.pi / 2, g * 0.8);

    canvas.drawCircle(
      c,
      em * 0.06 * (0.6 + 0.4 * reach),
      Paint()
        ..color = Colors.white.withValues(alpha: g)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, em * 0.03),
    );
  }

  /// One spike of the flare: a thin diamond through [c], [length] from the
  /// centre to each tip, bright in the middle and fading out to the tips.
  static void _paintRay(
    Canvas canvas,
    Offset c,
    double length,
    double halfWidth,
    double angle,
    double alpha,
  ) {
    if (length <= 0) return;
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(angle);
    final Path ray = Path()
      ..moveTo(-length, 0)
      ..lineTo(0, -halfWidth)
      ..lineTo(length, 0)
      ..lineTo(0, halfWidth)
      ..close();
    canvas.drawPath(
      ray,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(-length, 0),
          Offset(length, 0),
          [
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: alpha),
            Colors.white.withValues(alpha: 0),
          ],
          const [0.0, 0.5, 1.0],
        )
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, halfWidth * 0.6),
    );
    canvas.restore();
  }
}
