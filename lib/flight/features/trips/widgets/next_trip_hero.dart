import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/dashed_line.dart';
import '../../../core/widgets/pass_ticket.dart';
import '../../../core/widgets/plane_mark.dart';
import '../../../core/widgets/press_effect.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/world_map.dart';
import '../../../data/trip_store.dart';
import '../../../models/models.dart';
import '../trip_rules.dart';
import 'trip_ui.dart';

/// The trip flying next, at the top of My Flights, printed as the boarding
/// pass the traveller is about to hold.
///
/// It answers the three things a traveller opens the tab the evening before
/// to find out — how long until it goes, where to be and when, and whether
/// they are checked in — and under the pass it hands them the one move that
/// matters right now: check in while the window is open, the pass once they
/// have, or the trip itself while there is nothing yet to do, with the
/// check-in window spelled out beneath.
class NextTripHero extends StatelessWidget {
  const NextTripHero({
    super.key,
    required this.booking,
    required this.onOpen,
    required this.onCheckIn,
    required this.onBoardingPass,
  });

  final Booking booking;
  final VoidCallback onOpen;
  final VoidCallback onCheckIn;
  final VoidCallback onBoardingPass;

  @override
  Widget build(BuildContext context) {
    final int index = booking.nextFlightIndex ?? 0;
    final Flight flight = booking.flights[index];
    final bool canCheckIn = TripStore.canCheckIn(booking);
    final bool checkedIn = booking.status == BookingStatus.checkedIn;
    final int passes = CheckInLedger.passesFor(booking).length;

    final (String action, IconData icon, VoidCallback onAction) = canCheckIn
        ? ('Check in now', AppIcons.checkIn, onCheckIn)
        : checkedIn
        ? (
            passes == 1 ? 'Boarding pass' : 'Boarding passes',
            AppIcons.scanFrame,
            onBoardingPass,
          )
        : ('Trip details', AppIcons.arrowRight, onOpen);

    final String caption = canCheckIn
        ? 'Online check-in closes ${Fmt.dayMonthTime(booking.checkInClosesAt)}'
        : checkedIn
        ? 'Checked in · boarding from ${Fmt.time(flight.liveBoarding)}'
        : booking.flightsFlown > 0
        ? 'Flight ${index + 1} of ${booking.flights.length} · check in at '
              '${flight.from.city}'
        : booking.checkInMissed
        ? 'Online check-in has closed — check in at the airport'
        : 'Online check-in opens ${Fmt.dayMonthTime(booking.checkInOpensAt)}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                booking.flightsFlown > 0 ? 'NEXT FLIGHT' : 'NEXT TRIP',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                  color: AppColors.inkMuted,
                ),
              ),
            ),
            const SizedBox(width: 10),
            LiveCountdown(target: flight.departureOnClock, onDark: false),
          ],
        ),
        const SizedBox(height: 12),
        PressEffect(
          onTap: onOpen,
          scale: 0.99,
          child: HeroBoardingPass(booking: booking, flightIndex: index),
        ),
        const SizedBox(height: 14),
        PrimaryButton(
          label: action,
          icon: icon,
          expand: true,
          height: 52,
          onTap: onAction,
          // Nothing to do yet: a quiet way into the trip rather than a
          // second loud blue call to action.
          background: canCheckIn || checkedIn
              ? AppColors.primary
              : AppColors.primarySoft,
          foreground: canCheckIn || checkedIn
              ? Colors.white
              : AppColors.primary,
        ),
        const SizedBox(height: 9),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              checkedIn ? AppIcons.check : AppIcons.clock,
              size: 13,
              color: checkedIn ? AppColors.success : AppColors.inkFaint,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                caption,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: AppColors.inkMuted,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The printed pass, landscape and phone-wide: a navy main panel over a
/// faint dotted world — BOARDING PASS and the airline, the boarding time
/// large, the passenger, FROM and TO, and a white strip of gate, date,
/// flight and seat along its foot — then a barcode printed up the side,
/// the perforation with its notches, and a white stub that repeats what an
/// agent tears off and keeps: passenger, route, boarding and the seat, boxed.
///
/// The notches and the stub's outline are the listing passes' own
/// ([PassClipper]), so the hero and the cards under it are visibly one family;
/// only the navy is new, and it is the splash's night.
class HeroBoardingPass extends StatelessWidget {
  const HeroBoardingPass({
    super.key,
    required this.booking,
    this.flightIndex = 0,
  });

  final Booking booking;
  final int flightIndex;

  static const double cornerRadius = 24;

  /// The strip the barcode is printed up, between the panel and the tear.
  static const double barcodeWidth = 22;

  /// The stub's width on a pass [width] across — a little narrower than a
  /// listing's, since the main panel has a whole pass to carry.
  static double stubWidthFor(double width) =>
      (width * 0.26).clamp(88.0, 98.0).toDouble();

  /// The night the panel is printed on: the splash's sky, laid corner to
  /// corner so it lifts towards the barcode.
  static const LinearGradient night = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF0B1038), Color(0xFF16226A), Color(0xFF233A92)],
    stops: [0.0, 0.6, 1.0],
  );

  @override
  Widget build(BuildContext context) {
    final Flight flight = booking.flights[flightIndex];
    final List<String> seats = booking.seats[flightIndex];

    return LayoutBuilder(
      builder: (context, constraints) {
        final double width = constraints.maxWidth;
        final double stub = stubWidthFor(width);
        final double panel = width - stub - barcodeWidth;
        final PassClipper clipper = PassClipper(
          stubWidth: stub,
          cornerRadius: cornerRadius,
        );

        return CustomPaint(
          painter: PassShape(clipper: clipper, fill: AppColors.surface),
          foregroundPainter: _Outline(clipper: clipper, panelWidth: panel),
          child: ClipPath(
            clipper: clipper,
            // The taller side sets the height — the panel, at every text
            // size the app allows — and the other stretches to it.
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: panel,
                    child: _Panel(
                      booking: booking,
                      flight: flight,
                      seats: seats,
                    ),
                  ),
                  SizedBox(
                    width: barcodeWidth,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(6, 20, 5, 20),
                      child: PassBarcode(
                        value: '${booking.reference}|${flight.id}',
                        axis: Axis.vertical,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: stub,
                    child: _Stub(
                      booking: booking,
                      flight: flight,
                      seats: seats,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

// ── The main panel ──────────────────────────────────────────────────────────

class _Panel extends StatelessWidget {
  const _Panel({
    required this.booking,
    required this.flight,
    required this.seats,
  });

  final Booking booking;
  final Flight flight;
  final List<String> seats;

  @override
  Widget build(BuildContext context) {
    final int others = booking.travellers.length - 1;

    return DecoratedBox(
      decoration: const BoxDecoration(gradient: HeroBoardingPass.night),
      child: Stack(
        children: [
          // The printed world behind it all, brightest towards the
          // destination side.
          Positioned(
            top: 6,
            left: -8,
            right: -8,
            child: AspectRatio(
              aspectRatio: WorldMap.aspectRatio,
              child: WorldMap(
                color: Colors.white.withValues(alpha: 0.16),
                dotScale: 0.32,
                focus: const Alignment(0.45, -0.3),
                reach: 0.9,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 14, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'BOARDING PASS',
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 15,
                                height: 1.15,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.6,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          // Two lines rather than cut short when the boarding
                          // time takes the room at the largest text.
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Padding(
                                padding: EdgeInsets.only(top: 1),
                                child: _AirlineMark(size: 16),
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  flight.airline,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.1,
                                    color: Colors.white.withValues(alpha: 0.72),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    _BoardingTime(at: flight.liveBoarding),
                  ],
                ),
                const SizedBox(height: 14),
                const Text('PASSENGER', style: _NightType.label),
                const SizedBox(height: 2),
                // Printed whole, as a pass prints it: a long name shrinks to
                // the panel rather than losing its end.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        booking.travellers.first.fullName.toUpperCase(),
                        maxLines: 1,
                        style: _NightType.name,
                      ),
                      if (others > 0) ...[
                        const SizedBox(width: 6),
                        Text(
                          '+$others',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.secondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _End(label: 'FROM', airport: flight.from),
                    const Expanded(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(6, 0, 6, 20),
                        child: NightRouteLine(planeLength: 14),
                      ),
                    ),
                    _End(label: 'TO', airport: flight.to, end: true),
                  ],
                ),
                const SizedBox(height: 12),
                _FactStrip(
                  facts: [
                    ('GATE', flight.liveGate),
                    ('DATE', Fmt.dayMonth(flight.departure).toUpperCase()),
                    ('FLIGHT', flight.code),
                    (
                      seats.length == 1 ? 'SEAT' : 'SEATS',
                      seats.length == 1
                          ? seats.first
                          : '${seats.first}+${seats.length - 1}',
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The pass's biggest figure, top right — when boarding starts, the clock
/// large and the half of the day small beside it.
class _BoardingTime extends StatelessWidget {
  const _BoardingTime({required this.at});

  final DateTime at;

  @override
  Widget build(BuildContext context) {
    final String time = Fmt.time(at);
    final int space = time.lastIndexOf(' ');
    final String clock = space < 0 ? time : time.substring(0, space);
    final String half = space < 0 ? '' : time.substring(space + 1);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        const Text('BOARDING', style: _NightType.label),
        const SizedBox(height: 1),
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              clock,
              maxLines: 1,
              style: const TextStyle(
                fontSize: 24,
                height: 1.1,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.6,
                color: Colors.white,
              ),
            ),
            if (half.isNotEmpty) ...[
              const SizedBox(width: 3),
              Text(
                half,
                maxLines: 1,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                  color: AppColors.secondary,
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// One end of the route on the night panel: FROM over the code, large, over
/// the city.
class _End extends StatelessWidget {
  const _End({required this.label, required this.airport, this.end = false});

  final String label;
  final Airport airport;
  final bool end;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 82),
      child: Column(
        crossAxisAlignment: end
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        children: [
          Text(label, style: _NightType.label),
          const SizedBox(height: 1),
          Text(
            airport.code,
            maxLines: 1,
            style: const TextStyle(
              fontSize: 23,
              height: 1.1,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
              color: Colors.white,
            ),
          ),
          Text(
            airport.city,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: end ? TextAlign.end : TextAlign.start,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: Colors.white.withValues(alpha: 0.65),
            ),
          ),
        ],
      ),
    );
  }
}

/// The white strip printed along the foot of the panel — gate, date, flight,
/// seat — ruled between each the way a pass's boxes are.
class _FactStrip extends StatelessWidget {
  const _FactStrip({required this.facts});

  final List<(String, String)> facts;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            for (final (int i, (String label, String value))
                in facts.indexed) ...[
              if (i > 0)
                const VerticalDivider(
                  width: 1,
                  thickness: 1,
                  color: AppColors.line,
                ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      style: const TextStyle(
                        fontSize: 8,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.9,
                        color: AppColors.inkFaint,
                      ),
                    ),
                    const SizedBox(height: 2),
                    // Shrunk rather than cut: "GA 404" in a quarter of the
                    // panel at the largest text.
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: Text(
                          value,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.1,
                            color: i == facts.length - 1
                                ? AppColors.primary
                                : AppColors.ink,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ── The stub ────────────────────────────────────────────────────────────────

/// What the agent tears off and keeps: the airline, the passenger, the route,
/// boarding, and the seat boxed at the foot.
class _Stub extends StatelessWidget {
  const _Stub({
    required this.booking,
    required this.flight,
    required this.seats,
  });

  final Booking booking;
  final Flight flight;
  final List<String> seats;

  @override
  Widget build(BuildContext context) {
    final Traveller lead = booking.travellers.first;

    return Padding(
      padding: const EdgeInsets.fromLTRB(11, 16, 11, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The airline's lockup: the mark over the name, its first word on
          // one line and the rest on the next, each shrunk to the stub
          // rather than broken mid-word — "SINGAPORE" is wider than a
          // narrow stub at the largest text.
          const _AirlineMark(size: 16, onPaper: true),
          const SizedBox(height: 4),
          for (final String line in _lockup(flight.airline))
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                line,
                maxLines: 1,
                style: const TextStyle(
                  fontSize: 8.5,
                  height: 1.25,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                  color: AppColors.primary,
                ),
              ),
            ),
          const SizedBox(height: 11),
          // Shortened the way a stub prints it — given name and family
          // name — so it breaks at the space on the narrow stub.
          _StubField(
            label: 'PASSENGER',
            value:
                '${lead.firstName.split(' ').first} '
                        '${lead.lastName.split(' ').last}'
                    .toUpperCase(),
            lines: 2,
          ),
          const SizedBox(height: 9),
          Row(
            children: [
              Expanded(
                child: _StubField(label: 'FROM', value: flight.from.code),
              ),
              Expanded(
                child: _StubField(
                  label: 'TO',
                  value: flight.to.code,
                  end: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          _StubField(label: 'BOARDING', value: Fmt.time(flight.liveBoarding)),
          const Spacer(),
          const SizedBox(height: 10),
          // The seat, boxed — the one figure a gate agent looks for.
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(6, 5, 6, 6),
            decoration: BoxDecoration(
              color: AppColors.primarySoft,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.primary, width: 1.2),
            ),
            child: Column(
              children: [
                Text(
                  seats.length == 1 ? 'SEAT' : 'SEATS',
                  style: const TextStyle(
                    fontSize: 8,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                    color: AppColors.primary,
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    seats.join(' · '),
                    maxLines: 1,
                    style: const TextStyle(
                      fontSize: 19,
                      height: 1.15,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Garuda Indonesia" → GARUDA / INDONESIA; "Super Air Jet" → SUPER /
/// AIR JET.
List<String> _lockup(String airline) {
  final List<String> words = airline.toUpperCase().split(' ');
  return words.length == 1 ? words : [words.first, words.skip(1).join(' ')];
}

class _StubField extends StatelessWidget {
  const _StubField({
    required this.label,
    required this.value,
    this.end = false,
    this.lines = 1,
  });

  final String label;
  final String value;
  final bool end;

  /// A name may take two lines on the narrow stub; a code or a clock never
  /// needs to — those shrink to fit instead.
  final int lines;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: end
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          style: const TextStyle(
            fontSize: 7.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.9,
            color: AppColors.inkFaint,
          ),
        ),
        const SizedBox(height: 1),
        if (lines > 1)
          Text(
            value,
            maxLines: lines,
            overflow: TextOverflow.ellipsis,
            textAlign: end ? TextAlign.end : TextAlign.start,
            style: _value,
          )
        else
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: end ? Alignment.centerRight : Alignment.centerLeft,
            child: Text(value, maxLines: 1, style: _value),
          ),
      ],
    );
  }
}

/// The airline's mark, as a pass prints one: a plane climbing out of a
/// swoosh. Cyan on the night panel, brand blue on the stub's paper.
class _AirlineMark extends StatelessWidget {
  const _AirlineMark({required this.size, this.onPaper = false});

  final double size;
  final bool onPaper;

  @override
  Widget build(BuildContext context) {
    final Color ink = onPaper ? AppColors.primary : AppColors.secondary;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _SwooshPainter(ink),
        child: Center(
          child: Transform.rotate(
            angle: -0.6,
            child: PlaneMark(
              length: size * 0.62,
              color: onPaper ? AppColors.primary : Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}

class _SwooshPainter extends CustomPainter {
  const _SwooshPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final double s = size.width;
    final Path swoosh = Path()
      ..moveTo(s * 0.04, s * 0.62)
      ..quadraticBezierTo(s * 0.3, s * 1.08, s * 0.96, s * 0.52);
    canvas.drawPath(
      swoosh,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.11
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_SwooshPainter oldDelegate) => oldDelegate.color != color;
}

const TextStyle _value = TextStyle(
  fontSize: 11.5,
  height: 1.25,
  fontWeight: FontWeight.w800,
  letterSpacing: -0.1,
  color: AppColors.ink,
);

// ── The outline ─────────────────────────────────────────────────────────────

/// The hairline round the white of the pass — the barcode strip and the
/// stub — and the perforation between them. None round the navy: against the
/// canvas it is its own edge, and a pale rule round it would read as a halo.
class _Outline extends CustomPainter {
  const _Outline({required this.clipper, required this.panelWidth});

  final PassClipper clipper;
  final double panelWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final Path path = clipper.getClip(size);
    canvas
      ..save()
      ..clipRect(Rect.fromLTRB(panelWidth, -1, size.width + 1, size.height + 1))
      ..drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = AppColors.lineOnCanvas,
      )
      ..restore();

    final double x = clipper.perforationX(size);
    const double depth = PassTicket.notchDepth;
    DashedLine.paintDashes(
      canvas,
      Offset(x, depth + 5),
      Offset(x, size.height - depth - 5),
      Paint()
        ..color = AppColors.lineOnCanvas
        ..strokeWidth = 1.3
        ..strokeCap = StrokeCap.round,
      dashLength: 4,
      gapLength: 4,
    );
  }

  @override
  bool shouldRepaint(_Outline oldDelegate) =>
      oldDelegate.panelWidth != panelWidth ||
      oldDelegate.clipper.shouldReclip(clipper);
}

/// Type on the night panel.
abstract final class _NightType {
  /// White at half strength.
  static const TextStyle label = TextStyle(
    fontSize: 8.5,
    fontWeight: FontWeight.w700,
    letterSpacing: 1.2,
    color: Color(0x80FFFFFF),
  );

  static const TextStyle name = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.5,
    color: Colors.white,
  );
}
