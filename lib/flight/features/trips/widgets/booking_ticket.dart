import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/dashed_line.dart';
import '../../../core/widgets/pass_ticket.dart';
import '../../../core/widgets/plane_mark.dart';
import '../../../data/trip_store.dart';
import '../../../models/models.dart';
import '../trip_rules.dart';

/// One booking in the My Flights lists, cut as the same landscape pass as the
/// popular routes on home — so a route the traveller bought looks exactly
/// like the one they picked, only now it is theirs.
///
/// The band carries the airline and the travel days; the panel is the leg
/// that matters now — the one flying next, or the first for a trip that is
/// history — with FROM and TO, the arc and the clocks; a return names its
/// nights over the arc and puts the two travel days at its ends, and a
/// multi-city trip adds its whole itinerary under the clocks. The facts are
/// the traveller's own: their flight, their cabin, their seat. Where a fare
/// quotes the price, the stub holds what a desk asks for: where the booking
/// stands, its reference, and the barcode.
///
/// Past and cancelled trips keep the pass and turn it down — a slate band, a
/// grey arc, and a rubber stamp on the stub instead of a status — so the
/// three lists read as one family without history competing with what is
/// still to fly.
class BookingTicket extends StatelessWidget {
  const BookingTicket({super.key, required this.booking, this.onTap});

  final Booking booking;
  final VoidCallback? onTap;

  /// The band of a pass that is history: the brand's night turned to slate.
  static const LinearGradient quietBand = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0xFF3D4563), Color(0xFF5A6382), Color(0xFF7C85A1)],
    stops: [0.0, 0.55, 1.0],
  );

  /// "FRI 4 SEP" for one day, "18 – 22 SEP" for a trip over several, the
  /// month spelled at each end when it changes on the way.
  static String stampFor(Booking booking) {
    final DateTime first = booking.departure;
    final DateTime last = booking.lastFlight.departure;
    if (booking.flights.length == 1 || DateUtils.isSameDay(first, last)) {
      return PassTicket.stampFor(first);
    }
    String month(DateTime d) => Fmt.months[d.month - 1].toUpperCase();
    return first.month == last.month
        ? '${first.day} – ${last.day} ${month(last)}'
        : '${first.day} ${month(first)} – ${last.day} ${month(last)}';
  }

  @override
  Widget build(BuildContext context) {
    final TripPhase phase = booking.phase;
    final bool history =
        phase == TripPhase.completed || phase == TripPhase.cancelled;
    final int index = booking.nextFlightIndex ?? 0;
    final Flight flight = booking.flights[index];
    final List<String> seats = booking.seats[index];
    final Set<String> airlines = booking.flights.map((f) => f.airline).toSet();

    final PassArc arc = PassArc(
      state: switch (phase) {
        TripPhase.completed => PassArcState.flown,
        TripPhase.cancelled => PassArcState.called,
        _ => PassArcState.ahead,
      },
    );

    final Widget route = booking.isReturn
        ? _returnRoute(arc, history)
        : PassRoute(
            from: flight.from,
            to: flight.to,
            arc: arc,
            cityColor: history ? AppColors.inkMuted : AppColors.primary,
            label: Text(
              Fmt.duration(flight.duration),
              maxLines: 1,
              style: _label(history),
            ),
            departs: PassClock(Fmt.time(flight.departure)),
            arrives: PassArrivalClock(flight: flight),
          );

    final Widget panel = PassPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          route,
          if (booking.isMultiCity) ...[
            const SizedBox(height: 10),
            _Itinerary(booking: booking),
          ],
          const SizedBox(height: 10),
          const Divider(height: 1, thickness: 1, color: AppColors.line),
          const SizedBox(height: 10),
          PassFacts(
            first: PassFact(label: 'FLIGHT', value: flight.code),
            middle: PassFact(
              label: 'CLASS',
              value: booking.cabin.label,
              alignment: CrossAxisAlignment.center,
            ),
            last: PassFact(
              label: seats.length == 1 ? 'SEAT' : 'SEATS',
              value: seats.length == 1
                  ? seats.first
                  : '${seats.first} +${seats.length - 1}',
              alignment: CrossAxisAlignment.end,
            ),
          ),
        ],
      ),
    );

    return PassTicket(
      onTap: onTap,
      title: airlines.length == 1
          ? airlines.first
          : '${airlines.length} airlines',
      stamp: stampFor(booking),
      bandGradient: history ? quietBand : null,
      // A called-off trip keeps its shape, faded back, so it can still be
      // recognised without reading as something to fly.
      main: phase == TripPhase.cancelled
          ? Opacity(opacity: 0.55, child: panel)
          : panel,
      stub: _Stub(booking: booking, phase: phase),
    );
  }

  /// Out and back: the two ends, the nights between over the arc, and the
  /// day each way under the airport it leaves from.
  Widget _returnRoute(PassArc arc, bool history) {
    final Flight out = booking.firstFlight;
    final Flight back = booking.lastFlight;
    final int nights = DateUtils.dateOnly(
      back.departure,
    ).difference(DateUtils.dateOnly(out.arrival)).inDays;
    final Color ink = history ? AppColors.inkMuted : AppColors.primary;

    return PassRoute(
      from: out.from,
      to: out.to,
      arc: arc,
      cityColor: ink,
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(AppIcons.roundTrip, size: 11, color: ink),
          const SizedBox(width: 3),
          Text(
            nights == 0
                ? 'Same day'
                : '$nights ${nights == 1 ? 'night' : 'nights'}',
            maxLines: 1,
            style: _label(history),
          ),
        ],
      ),
      departs: PassClock(_day(out.departure)),
      arrives: PassClock(_day(back.departure), textAlign: TextAlign.end),
    );
  }

  static TextStyle _label(bool history) => history
      ? PassType.duration.copyWith(color: AppColors.inkMuted)
      : PassType.duration;

  /// "Fri 18 Sep"
  static String _day(DateTime d) => '${Fmt.weekday(d)} ${Fmt.dayMonth(d)}';
}

/// A multi-city trip's whole way round under the leg on show: every stop on
/// one small rail, the legs already flown drawn solid, the plane parked on
/// the leg flying next and the rest still dashed — so a traveller halfway
/// round sees how far they have got without reading a word.
class _Itinerary extends StatelessWidget {
  const _Itinerary({required this.booking});

  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final List<Airport> stops = booking.stops;
    final bool landed = booking.phase == TripPhase.completed;
    final int flown = landed ? stops.length : booking.flightsFlown;
    final bool called = booking.phase == TripPhase.cancelled;

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          for (final (int i, Airport stop) in stops.indexed) ...[
            Text(
              stop.code,
              maxLines: 1,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.1,
                // The stops already behind the traveller step back.
                color: i < flown && !landed
                    ? AppColors.inkFaint
                    : AppColors.ink,
              ),
            ),
            if (i != stops.length - 1)
              Expanded(
                child: _Hop(
                  state: called
                      ? _HopState.ahead
                      : i < flown
                      ? _HopState.flown
                      : i == flown
                      ? _HopState.next
                      : _HopState.ahead,
                ),
              ),
          ],
        ],
      ),
    );
  }
}

enum _HopState { flown, next, ahead }

/// One leg on the itinerary rail.
class _Hop extends StatelessWidget {
  const _Hop({required this.state});

  final _HopState state;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 5),
      child: SizedBox(
        height: 12,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (state == _HopState.flown)
              Container(
                height: 1.5,
                decoration: BoxDecoration(
                  color: AppColors.inkFaint.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(2),
                ),
              )
            else
              DashedLine(
                color: state == _HopState.next
                    ? AppColors.primary.withValues(alpha: 0.35)
                    : AppColors.lineOnCanvas,
                dashLength: 3,
                gapLength: 3,
              ),
            if (state == _HopState.next)
              const ColoredBox(
                color: AppColors.surfaceAlt,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 2),
                  child: PlaneMark(length: 11),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The tear-off: where the booking stands, its reference, and a barcode cut
/// from that reference so every booking prints its own.
class _Stub extends StatelessWidget {
  const _Stub({required this.booking, required this.phase});

  final Booking booking;
  final TripPhase phase;

  @override
  Widget build(BuildContext context) {
    final bool history =
        phase == TripPhase.completed || phase == TripPhase.cancelled;

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 13, 10, 13),
      child: Column(
        children: [
          if (history)
            _Stamp(phase: phase)
          else
            _StatusPill(
              phase: phase,
              checkInOpen: TripStore.canCheckIn(booking),
            ),
          const SizedBox(height: 11),
          const Text('BOOKING', maxLines: 1, style: PassType.overline),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              booking.reference,
              maxLines: 1,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.2,
                color: history ? AppColors.inkMuted : AppColors.ink,
              ),
            ),
          ),
          // Under the reference, the way "per person" sits under a fare.
          Text(
            booking.travellersLabel,
            maxLines: 1,
            style: PassType.stubCaption,
          ),
          const Spacer(),
          SizedBox(
            height: 34,
            width: double.infinity,
            child: PassBarcode(
              value: booking.reference,
              color: history ? AppColors.inkFaint.withValues(alpha: 0.6) : null,
            ),
          ),
        ],
      ),
    );
  }
}

/// Where an upcoming booking stands, as a small pill: check-in open in the
/// brand's live cyan — the one thing on the list asking to be done — then
/// confirmed in brand blue, and checked in in green.
class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.phase, required this.checkInOpen});

  final TripPhase phase;
  final bool checkInOpen;

  @override
  Widget build(BuildContext context) {
    final (
      String label,
      Color background,
      Color foreground,
      IconData? icon,
    ) = checkInOpen
        ? (
            'Check-in open',
            AppColors.secondarySoft,
            AppColors.secondaryDeep,
            null,
          )
        : phase == TripPhase.checkedIn
        ? (
            'Checked in',
            AppColors.success.withValues(alpha: 0.12),
            AppColors.success,
            AppIcons.check,
          )
        : ('Confirmed', AppColors.primarySoft, AppColors.primary, null);

    // Shrunk rather than cut at the largest text on the narrowest stub.
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Container(
        padding: const EdgeInsets.fromLTRB(7, 4, 8, 4),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(100),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null)
              Icon(icon, size: 11, color: foreground)
            else
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: foreground,
                  shape: BoxShape.circle,
                ),
              ),
            const SizedBox(width: 4),
            Text(
              label,
              maxLines: 1,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.05,
                color: foreground,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The rubber stamp a pass that is history carries: COMPLETED in slate,
/// CANCELLED in red — inked at a slant, the way a desk stamps paper.
class _Stamp extends StatelessWidget {
  const _Stamp({required this.phase});

  final TripPhase phase;

  @override
  Widget build(BuildContext context) {
    final Color ink = phase == TripPhase.cancelled
        ? AppColors.danger
        : AppColors.inkMuted;

    return Transform.rotate(
      angle: -0.12,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Container(
          padding: const EdgeInsets.fromLTRB(6, 3, 6, 3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: ink.withValues(alpha: 0.75), width: 1.4),
          ),
          child: Text(
            phase.label.toUpperCase(),
            maxLines: 1,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.1,
              color: ink.withValues(alpha: 0.85),
            ),
          ),
        ),
      ),
    );
  }
}
