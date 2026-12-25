import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import 'cabin_layout.dart';
import 'fuselage_border.dart';

/// The aircraft around the seats: fuselage, wings, windows, doors, the flight
/// deck's windscreen and the tail — everything that does not take a tap,
/// drawn in one pass so the cabin costs one layer rather than hundreds of
/// widgets.
///
/// The outline is the same [FuselageBorder] the app's other fuselages use,
/// laid nose-up. A section that does not start at the nose or end at the
/// tail is drawn running on past its cut end and faded out there.
class CabinPainter extends CustomPainter {
  const CabinPainter({required this.layout, required this.label});

  final CabinLayout layout;

  /// The type the EXIT marks are set in.
  final TextStyle label;

  static const Color _skin = AppColors.surface;

  /// Wings and stabilisers: a shade under the fuselage, so the white body
  /// reads as lying on top of them.
  static const Color _wing = Color(0xFFE9EEF7);
  static const Color _outline = Color(0xFFD5DDEC);
  static const Color _innerWall = Color(0xFFEDF1F8);
  static const Color _window = Color(0xFFC3CFE7);
  static const Color _detail = Color(0xFFD9E1EE);
  static const Color _runner = Color(0xFFF5F7FC);
  static const Color _bulkhead = Color(0xFFD3DBEA);
  static const Color _glass = Color(0xFF233073);
  static const Color _exit = AppColors.primary;

  @override
  void paint(Canvas canvas, Size size) {
    final CabinLayout l = layout;
    final Rect bounds = Offset.zero & size;
    canvas
      ..save()
      ..clipRect(bounds)
      ..saveLayer(bounds, Paint());

    final Path hull = _hull();

    if (l.hasWings) _wings(canvas, hull);
    if (l.hasTail) _tailplanes(canvas);

    canvas
      ..drawPath(hull, Paint()..color = _skin)
      ..drawPath(
        hull,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = _outline,
      );

    _innerWalls(canvas);
    _runnerStrip(canvas);
    _windows(canvas);
    _bulkheads(canvas);
    if (l.hasNose) _windscreen(canvas);
    if (l.hasTail) _fin(canvas);
    _doors(canvas);

    // A cut end fades out rather than stopping on a hard line, so the
    // section reads as part of a longer aircraft.
    if (!l.hasNose) _fade(canvas, Rect.fromLTWH(0, 0, size.width, 52), true);
    if (!l.hasTail) {
      _fade(canvas, Rect.fromLTWH(0, size.height - 52, size.width, 52), false);
    }

    canvas
      ..restore()
      ..restore();
  }

  /// The fuselage, nose up. A cut end runs off the canvas so its flat end
  /// is never seen.
  Path _hull() {
    final CabinLayout l = layout;
    final double top = l.hasNose ? 0 : -40;
    final double bottom = l.hasTail ? l.tailTop + l.tailLength : l.height + 40;
    final Path flat = FuselageBorder(
      nose: l.noseLength,
      tail: l.tailLength,
    ).getOuterPath(Rect.fromLTWH(0, 0, bottom - top, l.hullWidth));
    return flat.transform(_noseUp(l.hullLeft, top));
  }

  /// [FuselageBorder] draws nose-left; this lays it nose-up, at [dx], [dy].
  static Float64List _noseUp(double dx, double dy) => Float64List.fromList([
    0, 1, 0, 0, //
    1, 0, 0, 0, //
    0, 0, 1, 0, //
    dx, dy, 0, 1,
  ]);

  /// The wall's inner face, along the straight run of the cabin.
  void _innerWalls(Canvas canvas) {
    final CabinLayout l = layout;
    final double inset = 9;
    final double from = l.hasNose ? l.blockTop - 4 : 0;
    final double to = l.hasTail ? l.tailTop + 10 : l.height;
    final Paint wall = Paint()
      ..strokeWidth = 1
      ..color = _innerWall;
    canvas
      ..drawLine(
        Offset(l.hullLeft + inset, from),
        Offset(l.hullLeft + inset, to),
        wall,
      )
      ..drawLine(
        Offset(l.hullRight - inset, from),
        Offset(l.hullRight - inset, to),
        wall,
      );
  }

  /// The carpet down the aisle the row numbers stand on.
  void _runnerStrip(Canvas canvas) {
    final CabinLayout l = layout;
    if (l.rowTops.isEmpty) return;
    final double left = l.aisleLeft + 5;
    final double right = l.aisleLeft + l.geometry.aisle - 5;
    canvas.drawRRect(
      RRect.fromLTRBR(
        left,
        l.headerTop + CabinLayout.headerHeight + 2,
        right,
        l.rowsBottom + 4,
        const Radius.circular(6),
      ),
      Paint()..color = _runner,
    );
  }

  /// A window in each wall beside every row — and on past a cut end, so
  /// the fuselage that runs on still looks like one.
  void _windows(Canvas canvas) {
    final CabinLayout l = layout;
    final Paint glass = Paint()..color = _window;
    final double pitch = l.geometry.seatHeight + l.geometry.legroom;

    final List<double> ys = [
      for (final double top in l.rowTops) top + l.geometry.seatHeight * 0.42,
    ];
    if (!l.hasNose && l.rowTops.isNotEmpty) {
      for (double y = l.blockTop - pitch * 0.6; y > -pitch; y -= pitch) {
        ys.add(y);
      }
    }
    if (!l.hasTail && l.rowTops.isNotEmpty) {
      for (
        double y = ys.first + pitch * l.rowTops.length;
        y < l.height;
        y += pitch
      ) {
        if (y > l.rowsBottom + 4) ys.add(y);
      }
    }

    const double w = 3.4;
    const double h = 10;
    for (final double y in ys) {
      for (final double x in [l.hullLeft + 4.6, l.hullRight - 4.6]) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(x, y), width: w, height: h),
            const Radius.circular(w / 2),
          ),
          glass,
        );
      }
    }
  }

  /// The walls the first row and the rear galley sit behind.
  void _bulkheads(Canvas canvas) {
    final CabinLayout l = layout;
    final Paint wall = Paint()
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..color = _bulkhead;
    final List<double> cols = l.columns;
    final double pair = l.geometry.pairWidth;

    void across(double y) {
      canvas
        ..drawLine(Offset(cols[0] - 4, y), Offset(cols[0] + pair, y), wall)
        ..drawLine(Offset(cols[2], y), Offset(cols[2] + pair + 4, y), wall);
    }

    across(l.bulkhead);
    if (l.rearTop != null) across(l.rearTop! - 6);
  }

  /// Exit doors: a slot in the skin either side, with EXIT beside it.
  void _doors(Canvas canvas) {
    final CabinLayout l = layout;
    final Paint slot = Paint()..color = _exit;
    final TextPainter text = TextPainter(
      text: TextSpan(text: 'EXIT', style: label),
      textDirection: TextDirection.ltr,
    )..layout();

    for (final double y in [...l.doors, ...l.exits]) {
      for (final bool left in [true, false]) {
        final double x = left ? l.hullLeft : l.hullRight;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(x, y), width: 4, height: 20),
            const Radius.circular(2),
          ),
          slot,
        );
        // The arrow points out of the aircraft, the way the sign does.
        final double gap = 7;
        final double arrow = 4;
        final double textX = left
            ? x - gap - arrow - 3 - text.width
            : x + gap + arrow + 3;
        text.paint(canvas, Offset(textX, y - text.height / 2));
        final double tip = left ? x - gap - arrow : x + gap + arrow;
        final double base = left ? x - gap : x + gap;
        canvas.drawPath(
          Path()
            ..moveTo(tip, y)
            ..lineTo(base, y - 3.2)
            ..lineTo(base, y + 3.2)
            ..close(),
          slot,
        );
      }
    }
    text.dispose();
  }

  /// The wings: running out past the edge of the screen, swept back, with
  /// the slat and flap lines that make a slab of white read as a wing.
  void _wings(Canvas canvas, Path hull) {
    final CabinLayout l = layout;
    final double le = l.wingLeading!;
    final double te = l.wingTrailing!;
    final Paint fill = Paint()..color = _wing;
    final Paint edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = _outline;
    final Paint detail = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = _detail;

    for (final bool left in [true, false]) {
      final double root = left ? l.hullLeft + 2 : l.hullRight - 2;
      final double out = left ? -30 : l.width + 30;
      final double span = (out - root).abs();
      final double dir = left ? -1 : 1;
      // Leading edge sweeps back ~30°, the trailing edge barely.
      final double tipLe = le + span * 0.58;
      final double tipTe = te + span * 0.14;

      final Path wing = Path()
        ..moveTo(root, le - 22)
        // The root fairing eases the leading edge into the fuselage.
        ..quadraticBezierTo(root + dir * 10, le - 4, root + dir * 26, le + 14)
        ..lineTo(out, tipLe)
        ..lineTo(out, tipTe)
        ..lineTo(root + dir * 4, te)
        ..quadraticBezierTo(root, te, root, te - 6)
        ..close();
      canvas
        ..drawPath(wing, fill)
        ..drawPath(wing, edge);

      // Slats along the leading edge, flaps along the trailing edge.
      canvas
        ..drawLine(
          Offset(root + dir * 30, le + 26),
          Offset(out, tipLe + 12),
          detail,
        )
        ..drawLine(
          Offset(root + dir * 4, te - 30),
          Offset(out, tipTe - 26),
          detail,
        );
    }
  }

  /// The horizontal stabilisers, either side of the tail cone. Their roots
  /// are drawn deep inside the fuselage, which then covers them, so each
  /// one leaves the skin wherever the narrowing cone happens to be.
  void _tailplanes(Canvas canvas) {
    final CabinLayout l = layout;
    final double t = l.tailTop;
    final double len = l.tailLength;
    final double le = t + len * 0.5;
    final double te = t + len * 0.86;
    final Paint fill = Paint()..color = _wing;
    final Paint edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = _outline;
    final Paint detail = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = _detail;

    for (final bool left in [true, false]) {
      final double dir = left ? -1 : 1;
      final double root = l.centre + dir * l.hullWidth * 0.08;
      final double reach = math.min(l.hullWidth * 0.5 + 92, l.width / 2 - 10);
      final double tip = l.centre + dir * reach;
      final double span = (tip - root).abs();
      final double tipLe = le + span * 0.6;
      final double tipTe = tipLe + 26;
      final Path plane = Path()
        ..moveTo(root, le)
        ..lineTo(tip - dir * 3, tipLe)
        ..quadraticBezierTo(tip, tipLe + 1, tip, tipLe + 5)
        ..lineTo(tip, tipTe - 4)
        ..quadraticBezierTo(tip, tipTe, tip - dir * 4, tipTe)
        ..lineTo(root, te)
        ..close();
      canvas
        ..drawPath(plane, fill)
        ..drawPath(plane, edge)
        // The elevator hinge line.
        ..drawLine(
          Offset(root, te - 14),
          Offset(tip - dir * 4, tipTe - 11),
          detail,
        );
    }
  }

  /// The fin, seen from above: a slim blade down the centre of the cone.
  void _fin(Canvas canvas) {
    final CabinLayout l = layout;
    final double top = l.tailTop + l.tailLength * 0.34;
    final double bottom = l.tailTop + l.tailLength - 4;
    final double cx = l.centre;
    final double run = bottom - top;
    final Path blade = Path()
      ..moveTo(cx, top)
      ..cubicTo(
        cx + 5,
        top + 4,
        cx + 5.5,
        top + run * 0.3,
        cx + 4.5,
        top + run * 0.5,
      )
      ..lineTo(cx + 1.6, bottom)
      ..lineTo(cx - 1.6, bottom)
      ..lineTo(cx - 4.5, top + run * 0.5)
      ..cubicTo(cx - 5.5, top + run * 0.3, cx - 5, top + 4, cx, top)
      ..close();
    canvas
      ..drawPath(blade, Paint()..color = _wing)
      ..drawPath(
        blade,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = _outline,
      );
  }

  /// The flight deck's windscreen: a slim band of panes wrapped across the
  /// nose, a little behind the tip.
  void _windscreen(Canvas canvas) {
    final CabinLayout l = layout;
    final double n = l.noseLength;
    final double r = l.hullWidth * 0.32;
    const double depth = 6;
    final Offset c = Offset(l.centre, n * 0.26 + r);
    final Paint pane = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = depth
      ..color = _glass;
    final Rect arc = Rect.fromCircle(center: c, radius: r - depth / 2);

    // Six panes: the two front ones either side of the centre post, then
    // the side windows wrapping round.
    const double up = -math.pi / 2;
    const List<(double, double)> panes = [
      (-1.0, -0.66),
      (-0.62, -0.30),
      (-0.26, -0.02),
      (0.02, 0.26),
      (0.30, 0.62),
      (0.66, 1.0),
    ];
    for (final (double a, double b) in panes) {
      canvas.drawArc(arc, up + a, b - a, false, pane);
    }
  }

  void _fade(Canvas canvas, Rect rect, bool fromTop) {
    canvas.drawRect(
      rect,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = LinearGradient(
          begin: fromTop ? Alignment.topCenter : Alignment.bottomCenter,
          end: fromTop ? Alignment.bottomCenter : Alignment.topCenter,
          colors: const [Color(0x00000000), Color(0xFF000000)],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(CabinPainter old) =>
      old.layout != layout || old.label != label;
}
