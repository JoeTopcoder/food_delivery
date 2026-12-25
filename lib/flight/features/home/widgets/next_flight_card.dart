import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/dashed_line.dart';
import '../../../core/widgets/press_effect.dart';
import '../../../data/mock_data.dart';
import '../../../models/models.dart';

/// The traveller's next flight, under the search card, laid out like the
/// boarding pass they will actually be handed.
///
/// Two panels in one plain rounded card, torn along a straight dotted line.
/// The left is flat brand blue: the trip as a feeling — how long until it
/// goes, and who flies it. The right is the stub: under a midnight BOARDING
/// PASS band, the trip as facts — FROM and TO in brand blue, then passenger,
/// flight, seat, gate, terminal, date and time in the small spaced labels a
/// printed pass uses, over a barcode cut from the booking reference so every
/// trip prints its own.
///
/// The perforation runs exactly along the seam where the blue meets the
/// white, centred on it, so the tear line is the boundary between the two.
///
/// The card opens the trip; check-in lives there, so the pass carries no
/// button or status of its own.
class NextFlightCard extends StatelessWidget {
  const NextFlightCard({
    super.key,
    required this.booking,
    required this.onOpen,
  });

  final Booking booking;
  final VoidCallback onOpen;

  static const double cornerRadius = 24;

  /// Height of the midnight band across the top of the stub. The top notch
  /// bites into it.
  static const double bandHeight = 24;

  /// The shortest the pass may be — enough for the panel's countdown and
  /// airline at the largest text scale, whatever the stub happens to need.
  static const double minHeight = 200;

  /// The tear line's stroke, centred on the seam.
  static const double perforation = 2;

  /// How wide the stub is on a card [width] across: a little under half, so
  /// three short facts fit abreast at the largest text scale on a small phone
  /// and the panel still has room for the airline set large.
  static double stubWidthFor(double width) =>
      (width * 0.46).clamp(150.0, 164.0).toDouble();

  /// "Departs in 10h 35m", "Departs in 3 days", "Departing now"
  static String countdown(DateTime departure) {
    final Duration left = departure.difference(MockData.now);
    if (left.isNegative) return 'Departing now';
    if (left.inHours >= 48) return 'Departs in ${left.inDays} days';
    return 'Departs in ${Fmt.duration(left)}';
  }

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: onOpen,
      scale: 0.985,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final double stub = stubWidthFor(constraints.maxWidth);

          return Container(
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(cornerRadius),
              border: AppColors.cardBorder,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(cornerRadius - 1),
              // The stub sets the card's height; the panel is laid along its
              // left and takes whatever that is.
              child: Stack(
                children: [
                  Padding(
                    padding: EdgeInsets.only(left: constraints.maxWidth - stub),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: minHeight),
                      child: _Stub(booking: booking),
                    ),
                  ),
                  Positioned(
                    top: 0,
                    left: 0,
                    bottom: 0,
                    right: stub,
                    child: _Panel(booking: booking),
                  ),
                  // Where the stub tears off: a straight dotted line down the
                  // seam itself, half over the blue and half over the white,
                  // the way a printed pass is perforated.
                  Positioned(
                    top: 0,
                    bottom: 0,
                    left: constraints.maxWidth - stub - perforation / 2,
                    width: perforation,
                    child: const DashedLine(
                      axis: Axis.vertical,
                      color: AppColors.midnight,
                      thickness: perforation,
                      dashLength: 5,
                      gapLength: 4,
                    ),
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

// ── The panel ───────────────────────────────────────────────────────────────

/// The colour side: how long until the flight goes, and the airline set
/// large at its foot.
class _Panel extends StatelessWidget {
  const _Panel({required this.booking});

  final Booking booking;

  /// "Garuda\nIndonesia" — two lines, broken where the halves are most even,
  /// the way a pass sets its carrier. One word stays one line.
  static String _stacked(String name) {
    final List<String> words = name.split(' ');
    if (words.length < 2) return name;
    int best = 1;
    int bestWidth = 1 << 30;
    for (int i = 1; i < words.length; i++) {
      final int widest = math.max(
        words.take(i).join(' ').length,
        words.skip(i).join(' ').length,
      );
      if (widest < bestWidth) {
        best = i;
        bestWidth = widest;
      }
    }
    return '${words.take(best).join(' ')}\n${words.skip(best).join(' ')}';
  }

  @override
  Widget build(BuildContext context) {
    final Flight flight = booking.firstFlight;

    // One flat brand blue — the app's own primary, no gradient, no map.
    return ColoredBox(
      color: AppColors.primary,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 15, 14, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'YOUR NEXT FLIGHT',
              maxLines: 1,
              style: _Type.panelOverline,
            ),
            const SizedBox(height: 3),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                NextFlightCard.countdown(flight.departure),
                maxLines: 1,
                style: _Type.countdown,
              ),
            ),
            const Spacer(),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.bottomLeft,
              child: Text(
                _stacked(flight.airline),
                maxLines: 2,
                style: _Type.airline,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── The stub ────────────────────────────────────────────────────────────────

/// The tear-off: the trip as the facts printed on a pass.
class _Stub extends StatelessWidget {
  const _Stub({required this.booking});

  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final Flight flight = booking.firstFlight;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          height: NextFlightCard.bandHeight,
          color: AppColors.midnight,
          alignment: Alignment.center,
          child: const Text('BOARDING PASS', maxLines: 1, style: _Type.band),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 9, 12, 11),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _End(label: 'FROM', airport: flight.from),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _End(label: 'TO', airport: flight.to, end: true),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _Fact(
                      label: 'PASSENGER',
                      value: booking.travellers.first.fullName.toUpperCase(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _Fact(
                    label: 'FLIGHT',
                    value: flight.code,
                    alignment: CrossAxisAlignment.end,
                  ),
                ],
              ),
              const SizedBox(height: 5),
              // Each fact takes its natural width and the gaps share what is
              // left. Only TERMINAL is flexible — it is the one long label,
              // and making all three flexible would cap each at a third of
              // the row and clip it at the largest text scale with room to
              // spare beside SEAT and GATE.
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _Fact(label: 'SEAT', value: booking.seats.first.first),
                  const SizedBox(width: 6),
                  _Fact(
                    label: 'GATE',
                    value: flight.gate,
                    alignment: CrossAxisAlignment.center,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: _Fact(
                      label: 'TERMINAL',
                      value: flight.terminal,
                      alignment: CrossAxisAlignment.end,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Row(
                children: [
                  Expanded(
                    child: _Fact(
                      label: 'DATE',
                      value: Fmt.dayMonth(flight.departure).toUpperCase(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _Fact(
                    label: 'TIME',
                    value: Fmt.time(flight.departure),
                    alignment: CrossAxisAlignment.end,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 16,
                child: CustomPaint(painter: _BarcodePainter(booking.reference)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// One end of the flight: FROM over the code in brand blue over the city.
class _End extends StatelessWidget {
  const _End({required this.label, required this.airport, this.end = false});

  final String label;
  final Airport airport;
  final bool end;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: end
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, maxLines: 1, style: _Type.label),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(airport.code, maxLines: 1, style: _Type.code),
        ),
        Text(
          airport.city,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: end ? TextAlign.end : TextAlign.start,
          style: _Type.city,
        ),
      ],
    );
  }
}

/// One small label over its value — SEAT / 12A.
class _Fact extends StatelessWidget {
  const _Fact({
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
          style: _Type.label,
        ),
        const SizedBox(height: 1),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: _Type.value,
        ),
      ],
    );
  }
}

/// A decorative barcode, its bars drawn from [value] — the booking reference —
/// so the same trip always prints the same code.
class _BarcodePainter extends CustomPainter {
  const _BarcodePainter(this.value);

  final String value;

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

    const double unit = 1;
    final Paint bar = Paint()..color = AppColors.ink.withValues(alpha: 0.8);

    final List<(double, double)> bars = [];
    double x = 0;
    while (true) {
      final double width = (1 + next(3)) * unit;
      if (x + width > size.width) break;
      bars.add((x, width));
      x += width + (1 + next(2)) * unit;
    }
    if (bars.isEmpty) return;
    final double used = bars.last.$1 + bars.last.$2;
    final double inset = (size.width - used) / 2;
    for (final (double left, double width) in bars) {
      canvas.drawRect(Rect.fromLTWH(inset + left, 0, width, size.height), bar);
    }
  }

  @override
  bool shouldRepaint(_BarcodePainter oldDelegate) => oldDelegate.value != value;
}

// ── Type ────────────────────────────────────────────────────────────────────

abstract final class _Type {
  static const panelOverline = TextStyle(
    fontSize: 9,
    fontWeight: FontWeight.w700,
    letterSpacing: 1.4,
    color: Color(0x99FFFFFF),
  );

  static const countdown = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.25,
    color: Colors.white,
  );

  static const airline = TextStyle(
    fontSize: 22,
    height: 1.05,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.6,
    color: Colors.white,
  );

  /// BOARDING PASS — spaced wide, the way a pass prints its title.
  static const band = TextStyle(
    fontSize: 8.5,
    fontWeight: FontWeight.w700,
    letterSpacing: 2.2,
    color: Colors.white,
  );

  /// FROM / SEAT / GATE — spaced, the way a pass prints its field names.
  static const label = TextStyle(
    fontSize: 7.5,
    height: 1.2,
    fontWeight: FontWeight.w700,
    letterSpacing: 1,
    color: AppColors.inkFaint,
  );

  static const code = TextStyle(
    fontSize: 21,
    height: 1.1,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.5,
    color: AppColors.primary,
  );

  static const city = TextStyle(
    fontSize: 9.5,
    height: 1.2,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.05,
    color: AppColors.inkMuted,
  );

  static const value = TextStyle(
    fontSize: 11,
    height: 1.2,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.1,
    color: AppColors.ink,
  );
}
