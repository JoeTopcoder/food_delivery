import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'dashed_line.dart';
import 'plane_mark.dart';
import 'press_effect.dart';
import 'world_map.dart';

/// The landscape boarding pass every flight card in the app is cut from — the
/// flights on sale ([RouteTicket]) and the trips already booked (My
/// Flights) — so a route reads the same before and after it is bought.
///
/// The pass is read left to right the way a printed one is. Across the top,
/// a band in the brand's night-to-royal sky carries a [title] over the main
/// panel and a [stamp] over the stub. Under it the [main] panel — usually a
/// [PassPanel] holding a [PassRoute] and a [PassFacts] row — and, torn off
/// along a vertical perforation notched top and bottom, the [stub].
///
/// The shape is clipped from one path and stroked from the same path, the
/// way `TicketCard` does its side notches, so the hairline follows the
/// notches instead of being shaved off by them.
///
/// The pieces are public so a card that is not a fare — a booking, say — is
/// built from the same band, journey, arc, barcode and outline rather than a
/// lookalike that drifts.
class PassTicket extends StatelessWidget {
  const PassTicket({
    super.key,
    required this.title,
    required this.stamp,
    required this.main,
    required this.stub,
    this.bandGradient,
    this.onTap,
  });

  /// Over the main panel: the airline.
  final String title;

  /// Over the stub: the day — "FRI 4 SEP".
  final String stamp;

  /// The panel left of the perforation. It sets the card's height.
  final Widget main;

  /// The tear-off, laid over the right-hand edge at whatever height [main]
  /// comes to.
  final Widget stub;

  /// The band's colour; the brand sky laid across the card unless a quieter
  /// one is asked for.
  final Gradient? bandGradient;

  final VoidCallback? onTap;

  /// Height of the colour band across the top. Tall enough for the airline
  /// at the largest text scale the app allows; the top notches bite into it.
  static const double bandHeight = 32;

  /// How far the notch at either end of the perforation bites into the card,
  /// edge to tip.
  static const double notchDepth = 13;

  /// Half the notch's opening at the card's edge.
  static const double notchHalfWidth = 14;

  /// Radius the V's point is softened to, so it reads as a point without
  /// being a needle.
  static const double notchTipRadius = 1.4;

  static const double cornerRadius = 22;

  /// How wide the stub is on a card [width] across: about three tenths, the
  /// proportion of a real pass's tear-off — held between bounds so the stub
  /// keeps its room on a small phone and does not swell on a large one.
  static double stubWidthFor(double width) =>
      (width * 0.3).clamp(98.0, 112.0).toDouble();

  /// The brand sky laid across the card rather than down it, so the band
  /// reads as one printed strip from midnight at the airline to royal blue
  /// over the stub, rather than as a dark lid.
  static final LinearGradient sky = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: AppColors.brandGradient.colors,
    stops: AppColors.brandGradient.stops,
  );

  /// "FRI 4 SEP" — how a pass prints its day.
  static String stampFor(DateTime d) =>
      '${Fmt.weekday(d)} ${d.day} ${Fmt.months[d.month - 1]}'.toUpperCase();

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: onTap,
      scale: 0.985,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final double stubWidth = stubWidthFor(constraints.maxWidth);
          final PassClipper clipper = PassClipper(stubWidth: stubWidth);

          return CustomPaint(
            painter: PassShape(clipper: clipper, fill: AppColors.surface),
            foregroundPainter: PassShape(clipper: clipper, outline: true),
            child: ClipPath(
              clipper: clipper,
              child: Column(
                children: [
                  _Band(
                    title: title,
                    stamp: stamp,
                    stubWidth: stubWidth,
                    gradient: bandGradient ?? sky,
                  ),
                  // The panel sets the card's height; the stub is laid over
                  // its right-hand edge and simply takes whatever that is.
                  Stack(
                    children: [
                      Padding(
                        padding: EdgeInsets.only(right: stubWidth),
                        child: main,
                      ),
                      Positioned(
                        top: 0,
                        right: 0,
                        bottom: 0,
                        width: stubWidth,
                        child: stub,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ── The band ────────────────────────────────────────────────────────────────

/// The strip across the top: who flies it over the panel, the day it flies
/// over the stub — the two things a pass's header prints.
class _Band extends StatelessWidget {
  const _Band({
    required this.title,
    required this.stamp,
    required this.stubWidth,
    required this.gradient,
  });

  final String title;
  final String stamp;
  final double stubWidth;
  final Gradient gradient;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: PassTicket.bandHeight,
      decoration: BoxDecoration(gradient: gradient),
      child: Row(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 12, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.1,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
          SizedBox(
            width: stubWidth,
            child: Center(
              // Shrunk rather than cut: a two-day stamp — "18 – 22 SEP" — is
              // the longest a stub carries.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(
                    stamp,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.4,
                      color: Colors.white.withValues(alpha: 0.8),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── The main panel ──────────────────────────────────────────────────────────

/// The main panel's paper: a dotted world faint enough to be felt rather
/// than read, under the pass's margins.
class PassPanel extends StatelessWidget {
  const PassPanel({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // The world, whisper-quiet: the same halftone the home header flies
        // over, turned down to a watermark behind the route.
        Positioned(
          top: -4,
          left: 0,
          right: 0,
          child: AspectRatio(
            aspectRatio: WorldMap.aspectRatio,
            child: WorldMap(
              color: AppColors.primary.withValues(alpha: 0.075),
              dotScale: 0.34,
              focus: const Alignment(0, -0.15),
              reach: 0.8,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 14, 13),
          child: child,
        ),
      ],
    );
  }
}

/// FROM and TO over the two codes with the arc between them, the cities in
/// brand blue under them, and a line under each end — the clock on a fare,
/// the travel day on a return.
class PassRoute extends StatelessWidget {
  const PassRoute({
    super.key,
    required this.from,
    required this.to,
    required this.label,
    required this.departs,
    required this.arrives,
    this.arc = const PassArc(),
    this.cityColor = AppColors.primary,
  });

  final Airport from;
  final Airport to;

  /// Centred over the plane — the block time, or the nights of a return.
  final Widget label;

  /// Under the departure city, and under the arrival city.
  final Widget departs;
  final Widget arrives;

  final PassArc arc;
  final Color cityColor;

  @override
  Widget build(BuildContext context) {
    final TextStyle city = PassType.city.copyWith(color: cityColor);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // One table rather than two rows, so the label shares a column with
        // the arc: each end is as wide as its own code, and the middle is the
        // arc's span exactly, so the label sits square over the plane at the
        // crown whatever the two codes measure — "KUL" and "LAX" are not the
        // same width, and FROM and TO are narrower than either.
        Table(
          columnWidths: const {
            0: IntrinsicColumnWidth(),
            1: FlexColumnWidth(),
            2: IntrinsicColumnWidth(),
          },
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: [
            TableRow(
              children: [
                const Padding(
                  padding: EdgeInsets.only(bottom: 2),
                  child: Text('FROM', style: PassType.overline),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  // Shrunk rather than cut if a long label ever outgrows the
                  // arc, so it never reaches FROM or TO.
                  child: Center(
                    child: FittedBox(fit: BoxFit.scaleDown, child: label),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.only(bottom: 2),
                  child: Text(
                    'TO',
                    textAlign: TextAlign.end,
                    style: PassType.overline,
                  ),
                ),
              ],
            ),
            TableRow(
              children: [
                Text(from.code, maxLines: 1, style: PassType.code),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: arc,
                ),
                Text(
                  to.code,
                  maxLines: 1,
                  textAlign: TextAlign.end,
                  style: PassType.code,
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 1),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                from.city,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: city,
              ),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                to.city,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: city,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(child: departs),
            const SizedBox(width: 12),
            Flexible(child: arrives),
          ],
        ),
      ],
    );
  }
}

/// A clock or a day under one end of the route, in the pass's clock face.
class PassClock extends StatelessWidget {
  const PassClock(this.text, {super.key, this.textAlign});

  final String text;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) => Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    textAlign: textAlign,
    style: PassType.clock,
  );
}

/// The arrival clock, with a small "+1" hung off it when the flight lands on
/// a later day than it left.
class PassArrivalClock extends StatelessWidget {
  const PassArrivalClock({super.key, required this.flight});

  final Flight flight;

  @override
  Widget build(BuildContext context) {
    final int days = DateUtils.dateOnly(
      flight.arrival,
    ).difference(DateUtils.dateOnly(flight.departure)).inDays;

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Flexible(child: PassClock(Fmt.time(flight.arrival))),
        if (days > 0)
          Padding(
            padding: const EdgeInsets.only(left: 2),
            child: Text(
              '+$days',
              style: const TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ),
      ],
    );
  }
}

/// The row of three small facts at the foot of the panel — FLIGHT, then
/// whatever the card is about, then a last figure flush right.
///
/// Each fact takes its natural width and the gaps share what is left, so the
/// middle one sits under the plane. Only the middle one is flexible: the two
/// ends are short and fixed in form, and making all three flexible would cap
/// each at a third of the row — "Economy" would clip at 1.2 on a small phone
/// with room to spare either side of it.
class PassFacts extends StatelessWidget {
  const PassFacts({
    super.key,
    required this.first,
    required this.middle,
    required this.last,
  });

  final PassFact first;
  final PassFact middle;
  final PassFact last;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // All three are Flexible (loose fit): with room to spare each sits at
        // its natural width exactly as before, but on a narrow ticket they
        // shrink and ellipsise instead of overflowing the row.
        Flexible(child: first),
        const SizedBox(width: 8),
        Flexible(child: middle),
        const SizedBox(width: 8),
        Flexible(child: last),
      ],
    );
  }
}

/// One small label over its value — FLIGHT / QZ 512.
class PassFact extends StatelessWidget {
  const PassFact({
    super.key,
    required this.label,
    required this.value,
    this.alignment = CrossAxisAlignment.start,
  });

  final String label;
  final String value;
  final CrossAxisAlignment alignment;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: alignment,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: PassType.factLabel,
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: PassType.factValue,
        ),
      ],
    );
  }
}

/// Where a leg stands, as its arc draws it.
enum PassArcState {
  /// Still to fly: the contrail behind the plane, dashes ahead of it.
  ahead,

  /// Landed: one quiet line the whole way, the plane greyed.
  flown,

  /// Never flown: dashes the whole way, the plane greyed.
  called,
}

/// The leg as a shallow arc between the two codes, the plane at its crown —
/// the horizontal middle of the box, which is where the label above is
/// centred too.
///
/// Behind the plane the arc is the splash's trail, translated onto paper: one
/// crisp line that rises out of a faint night blue at the departure, deepens
/// through royal and brightens into sky cyan at the plane. Ahead of it the
/// way still to go is dashed. Nothing on it is blurred: on white paper
/// anything soft under the line or the plane reads as a smudged shadow.
class PassArc extends StatelessWidget {
  const PassArc({super.key, this.state = PassArcState.ahead});

  final PassArcState state;

  /// Tall enough for the arc's rise and the plane riding its crown.
  static const double height = 30;

  /// The plane's length on an arc [width] across. Full size wherever there is
  /// room; on a narrow phone at a large text scale the codes take most of the
  /// row, and a full-size plane would sit on top of both stands.
  static double planeLengthFor(double width) =>
      (width * 0.26).clamp(14.0, 18.0).toDouble();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final double width = constraints.maxWidth;
          final double length = planeLengthFor(width);
          // PlaneMark's own wingspan-to-length proportion.
          final double span = length * 1.6 / 2.06;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _ArcPainter(planeLength: length, state: state),
                ),
              ),
              Positioned(
                left: (width - length) / 2,
                top: _ArcPainter.crownY(height) - span / 2,
                child: state == PassArcState.ahead
                    ? PlaneMark(length: length)
                    : PlaneMark(length: length, color: AppColors.inkFaint),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ArcPainter extends CustomPainter {
  const _ArcPainter({required this.planeLength, required this.state});

  /// The plane riding the crown — the contrail stops at its tail and the
  /// dashes pick up past its nose.
  final double planeLength;

  final PassArcState state;

  /// Where the arc leaves and lands, as a fraction of the box's height — level
  /// with the middle of the codes either side.
  static const double _endsAt = 0.66;

  /// The control point's height. The crown of a quadratic sits halfway
  /// between it and the ends.
  static const double _controlAt = -0.06;

  static double crownY(double height) => height * (_endsAt + _controlAt) / 2;

  static const double _stopRadius = 2.6;

  /// The splash trail's colours, tail to head, ending in cyan rather than
  /// the splash's white — on white paper a white head would vanish.
  static const List<Color> _trail = [
    Color(0x383550B5),
    Color(0xA63550B5),
    AppColors.secondary,
    AppColors.secondary,
  ];
  static const List<double> _trailStops = [0.0, 0.3, 0.74, 1.0];

  /// A landed leg's line: the brand's ink, turned well down.
  static const Color _flown = Color(0x6B5F6B85);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width < 24) return;

    final Offset start = Offset(_stopRadius, size.height * _endsAt);
    final Offset end = Offset(size.width - _stopRadius, size.height * _endsAt);
    final Path arc = Path()
      ..moveTo(start.dx, start.dy)
      ..quadraticBezierTo(
        size.width / 2,
        size.height * _controlAt,
        end.dx,
        end.dy,
      );
    final ui.PathMetric metric = arc.computeMetrics().first;
    final double crown = metric.length / 2;
    final double clearance = planeLength * 0.72;

    final Paint dash = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round
      ..color = state == PassArcState.ahead
          ? AppColors.primary.withValues(alpha: 0.28)
          : AppColors.inkFaint.withValues(alpha: 0.5);
    void dashes(double from, double to) {
      for (double at = from; at < to; at += 3 + 3.5) {
        canvas.drawPath(metric.extractPath(at, math.min(at + 3, to)), dash);
      }
    }

    final double trailEnd = crown - clearance;
    switch (state) {
      case PassArcState.ahead:
        // The contrail — the splash's trail on paper: one crisp line,
        // coloured tail to head. The arc never doubles back across the
        // card, so a gradient laid left to right follows it exactly.
        if (trailEnd > 0) {
          final Offset head = metric.getTangentForOffset(trailEnd)!.position;
          canvas.drawPath(
            metric.extractPath(0, trailEnd),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.8
              ..strokeCap = StrokeCap.round
              ..shader = ui.Gradient.linear(
                Offset(start.dx, 0),
                Offset(head.dx, 0),
                _trail,
                _trailStops,
              ),
          );
        }
        // The way still to go, dashed along the curve.
        dashes(crown + clearance, metric.length - 1);
      case PassArcState.flown:
        // Flown end to end: one quiet line, broken only for the plane.
        final Paint line = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..strokeCap = StrokeCap.round
          ..color = _flown;
        if (trailEnd > 0) {
          canvas
            ..drawPath(metric.extractPath(0, trailEnd), line)
            ..drawPath(
              metric.extractPath(crown + clearance, metric.length),
              line,
            );
        }
      case PassArcState.called:
        if (trailEnd > 0) dashes(0, trailEnd);
        dashes(crown + clearance, metric.length - 1);
    }

    // The stand at each end: the departure filled, the arrival still open —
    // or, on a pass that is history, both the same quiet grey.
    final bool live = state == PassArcState.ahead;
    canvas
      ..drawCircle(
        start,
        _stopRadius,
        Paint()..color = live ? AppColors.secondary : _flown,
      )
      ..drawCircle(
        end,
        _stopRadius - 0.6,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = live ? AppColors.primary.withValues(alpha: 0.55) : _flown,
      );
  }

  @override
  bool shouldRepaint(_ArcPainter oldDelegate) =>
      oldDelegate.planeLength != planeLength || oldDelegate.state != state;
}

// ── The barcode ─────────────────────────────────────────────────────────────

/// A decorative barcode, its bars drawn from [value] so the same flight or
/// booking always prints the same code. Laid across the box, or down it when
/// [axis] is vertical — the strip printed up the side of a pass.
class PassBarcode extends StatelessWidget {
  const PassBarcode({
    super.key,
    required this.value,
    this.axis = Axis.horizontal,
    this.color,
  });

  final String value;
  final Axis axis;

  /// The bars' ink; the pass's dark ink by default.
  final Color? color;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _BarcodePainter(
      value,
      axis: axis,
      color: color ?? AppColors.ink.withValues(alpha: 0.78),
    ),
  );
}

class _BarcodePainter extends CustomPainter {
  const _BarcodePainter(this.value, {required this.axis, required this.color});

  final String value;
  final Axis axis;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    int seed = value.codeUnits.fold<int>(
      7,
      (acc, unit) => (acc * 31 + unit) & 0xFFFFF,
    );
    int next(int max) {
      seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
      return seed % max;
    }

    final bool across = axis == Axis.horizontal;
    final double run = across ? size.width : size.height;
    final double depth = across ? size.height : size.width;

    // Fine bars, so the code reads as a texture of the paper rather than a
    // dark block competing with what is printed above it.
    const double unit = 1.1;
    final Paint bar = Paint()..color = color;

    // Laid out once to measure, then centred, so the code sits square in its
    // box rather than ragged against one end.
    final List<(double, double)> bars = [];
    double x = 0;
    while (true) {
      final double width = (1 + next(3)) * unit;
      if (x + width > run) break;
      bars.add((x, width));
      x += width + (1 + next(2)) * unit;
    }
    if (bars.isEmpty) return;
    final double used = bars.last.$1 + bars.last.$2;
    final double inset = (run - used) / 2;
    for (final (double at, double width) in bars) {
      canvas.drawRect(
        across
            ? Rect.fromLTWH(inset + at, 0, width, depth)
            : Rect.fromLTWH(0, inset + at, depth, width),
        bar,
      );
    }
  }

  @override
  bool shouldRepaint(_BarcodePainter oldDelegate) =>
      oldDelegate.value != value ||
      oldDelegate.axis != axis ||
      oldDelegate.color != color;
}

// ── The shape ───────────────────────────────────────────────────────────────

/// A rounded card with a V-shaped notch cut into the top and the bottom edge
/// where the stub tears off.
///
/// Each notch is a pointed V, not a round bite: either side, the edge leaves
/// level and swells down into the notch as a rounded lobe — a quarter of an
/// ellipse — so the two sides narrow into a point, softened to
/// [PassTicket.notchTipRadius]. Every join is tangent, so the outline has no
/// corner where the notch meets the edge.
class PassClipper extends CustomClipper<Path> {
  const PassClipper({
    required this.stubWidth,
    this.cornerRadius = PassTicket.cornerRadius,
  });

  final double stubWidth;
  final double cornerRadius;

  /// Where the perforation runs, across the card.
  double perforationX(Size size) => size.width - stubWidth;

  /// How far along each lobe its control points sit, as a share of the
  /// lobe's reach — about a quarter ellipse, eased a touch straighter so the
  /// sides read as a V.
  static const double _ease = 0.5;

  @override
  Path getClip(Size size) {
    final double w = size.width;
    final double h = size.height;
    final double x = perforationX(size);
    final double corner = math.min(cornerRadius, math.min(w, h) / 2);

    const double depth = PassTicket.notchDepth;
    const double half = PassTicket.notchHalfWidth;
    const double tip = PassTicket.notchTipRadius;

    // Too small to cut — a card mid-layout, not one anyone reads.
    if (x - half < corner || x + half > w - corner || h < 2 * depth + 2) {
      return Path()..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(corner)),
      );
    }

    // Each lobe runs from the edge, [half] out from the perforation, to the
    // top of the tip's round, [tip] either side of it — level where it
    // leaves the edge, upright where it meets the tip.
    const double across = half - tip;
    const double down = depth - tip;
    const double ax = across * _ease;
    const double ay = down * (1 - _ease);

    // Clockwise from the top-left corner.
    return Path()
      ..moveTo(corner, 0)
      // The top notch, left to right: down one lobe, round the tip, up the
      // other.
      ..lineTo(x - half, 0)
      ..cubicTo(x - half + ax, 0, x - tip, ay, x - tip, down)
      ..arcToPoint(
        Offset(x + tip, down),
        radius: const Radius.circular(tip),
        clockwise: false,
      )
      ..cubicTo(x + tip, ay, x + half - ax, 0, x + half, 0)
      ..lineTo(w - corner, 0)
      ..arcToPoint(Offset(w, corner), radius: Radius.circular(corner))
      ..lineTo(w, h - corner)
      ..arcToPoint(Offset(w - corner, h), radius: Radius.circular(corner))
      // The bottom notch, its mirror image, right to left.
      ..lineTo(x + half, h)
      ..cubicTo(x + half - ax, h, x + tip, h - ay, x + tip, h - down)
      ..arcToPoint(
        Offset(x - tip, h - down),
        radius: const Radius.circular(tip),
        clockwise: false,
      )
      ..cubicTo(x - tip, h - ay, x - half + ax, h, x - half, h)
      ..lineTo(corner, h)
      ..arcToPoint(Offset(0, h - corner), radius: Radius.circular(corner))
      ..lineTo(0, corner)
      ..arcToPoint(Offset(corner, 0), radius: Radius.circular(corner))
      ..close();
  }

  @override
  bool shouldReclip(PassClipper oldClipper) =>
      oldClipper.stubWidth != stubWidth ||
      oldClipper.cornerRadius != cornerRadius;
}

/// The card's fill, or its outline and perforation — painted from the very
/// path the content is clipped to, so the hairline follows the notches.
class PassShape extends CustomPainter {
  const PassShape({required this.clipper, this.fill, this.outline = false});

  final PassClipper clipper;
  final Color? fill;
  final bool outline;

  @override
  void paint(Canvas canvas, Size size) {
    final Path path = clipper.getClip(size);
    if (fill != null) {
      canvas.drawPath(path, Paint()..color = fill!);
    }
    if (!outline) return;

    // The hairline only where the card is white: against the canvas the band
    // is its own edge, and a pale rule round it would read as a halo.
    canvas
      ..save()
      ..clipRect(
        Rect.fromLTRB(
          -1,
          PassTicket.bandHeight,
          size.width + 1,
          size.height + 1,
        ),
      )
      ..drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = AppColors.lineOnCanvas,
      )
      ..restore();

    // The perforation, notch to notch: faint white through the band, the
    // usual dashed rule through the paper.
    final double x = clipper.perforationX(size);
    const double depth = PassTicket.notchDepth;
    DashedLine.paintDashes(
      canvas,
      Offset(x, depth + 3),
      Offset(x, PassTicket.bandHeight - 2),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.22)
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round,
      dashLength: 3,
      gapLength: 4,
    );
    DashedLine.paintDashes(
      canvas,
      Offset(x, PassTicket.bandHeight + 6),
      Offset(x, size.height - depth - 4),
      Paint()
        ..color = AppColors.lineOnCanvas
        ..strokeWidth = 1.3
        ..strokeCap = StrokeCap.round,
      dashLength: 4,
      gapLength: 4,
    );
  }

  @override
  bool shouldRepaint(PassShape oldDelegate) =>
      oldDelegate.fill != fill ||
      oldDelegate.outline != outline ||
      oldDelegate.clipper.shouldReclip(clipper);
}

// ── Type ────────────────────────────────────────────────────────────────────

/// The pass's type scale — shared, so a booking's pass prints in exactly the
/// face a fare's does.
abstract final class PassType {
  /// FROM / TO — spaced, the way a pass prints its field names.
  static const overline = TextStyle(
    fontSize: 9.5,
    fontWeight: FontWeight.w700,
    letterSpacing: 1.3,
    color: AppColors.inkFaint,
  );

  static const duration = TextStyle(
    fontSize: 10.5,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.05,
    color: AppColors.primary,
  );

  static const code = TextStyle(
    fontSize: 28,
    height: 1.1,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.6,
    color: AppColors.ink,
  );

  static const city = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.1,
    color: AppColors.primary,
  );

  static const clock = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.15,
    color: AppColors.ink,
  );

  static const factLabel = TextStyle(
    fontSize: 9,
    fontWeight: FontWeight.w700,
    letterSpacing: 1.1,
    color: AppColors.inkFaint,
  );

  static const factValue = TextStyle(
    fontSize: 12.5,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.15,
    color: AppColors.ink,
  );

  static const stubCaption = TextStyle(
    fontSize: 10.5,
    fontWeight: FontWeight.w500,
    letterSpacing: 0,
    color: AppColors.inkFaint,
  );

  static const price = TextStyle(
    fontSize: 26,
    height: 1.15,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.8,
    color: AppColors.primary,
  );
}
