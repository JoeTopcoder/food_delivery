import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/dashed_line.dart';
import '../../../core/widgets/flight_path_line.dart';
import '../../../core/widgets/icon_tile.dart';
import '../../../core/widgets/press_effect.dart';
import '../../../core/widgets/ticket_card.dart';
import '../../../data/mock_data.dart';
import '../../../models/models.dart';
import '../trip_rules.dart';
import 'trip_ui.dart';

/// One flight of a booking, in full: who flies it and on what, the two ends
/// with their airports, where to be and when, and — on the stub, under the
/// perforation — what was bought: fare, cabin and baggage.
///
/// It is the route ticket grown up. The list shows a flight as a ticket, and
/// opening the booking shows the same ticket with everything on it, so the
/// two read as one object at two sizes.
class FlightSegmentCard extends StatelessWidget {
  const FlightSegmentCard({
    super.key,
    required this.booking,
    required this.index,
    this.onTrack,
  });

  final Booking booking;

  /// Which of the booking's flights.
  final int index;

  /// Opens the flight's live status. Null hides the link — a flight already
  /// landed, or a trip called off, has nothing to track.
  final VoidCallback? onTrack;

  static const double stubHeight = 62;

  @override
  Widget build(BuildContext context) {
    final Flight flight = booking.flights[index];
    final int overnight = flight.dayChange;

    return TicketCard(
      notchFromBottom: stubHeight,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const IconTile(
                  icon: AppIcons.plane,
                  size: 38,
                  iconSize: 17,
                  background: AppColors.primarySoft,
                  foreground: AppColors.primary,
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        flight.airline,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${flight.code} · ${flight.aircraft}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: AppColors.inkFaint,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _End(
                  time: Fmt.time(flight.departure),
                  code: flight.from.code,
                  airport: flight.from.name,
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Column(
                      children: [
                        Text(
                          Fmt.duration(flight.duration),
                          maxLines: 1,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const FlightPathLine(planeLength: 18),
                        const SizedBox(height: 4),
                        Text(
                          overnight == 0
                              ? 'Direct'
                              : 'Arrives ${overnight > 0 ? '+' : '−'}'
                                    '${overnight.abs()}',
                          maxLines: 1,
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ],
                    ),
                  ),
                ),
                _End(
                  time: Fmt.time(flight.arrival),
                  code: flight.to.code,
                  airport: flight.to.name,
                  end: true,
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
              decoration: BoxDecoration(
                color: AppColors.surfaceAlt,
                borderRadius: BorderRadius.circular(16),
                border: AppColors.innerBorder,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: CardFact(label: 'Terminal', value: flight.terminal),
                  ),
                  Expanded(
                    child: CardFact(label: 'Gate', value: flight.liveGate),
                  ),
                  Expanded(
                    child: CardFact(
                      label: 'Boarding',
                      value: Fmt.time(flight.liveBoarding),
                      alignment: CrossAxisAlignment.end,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: stubHeight,
              child: Column(
                children: [
                  const DashedLine(dashLength: 4, gapLength: 5),
                  Expanded(
                    child: Row(
                      children: [
                        Expanded(
                          flex: 4,
                          child: CardFact(
                            label: 'Fare',
                            value: booking.fare.label,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 5,
                          child: CardFact(
                            label: 'Cabin',
                            value: booking.cabin.label,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 5,
                          child: CardFact(
                            label: 'Baggage',
                            value: booking.baggageLabel,
                          ),
                        ),
                        if (onTrack != null) ...[
                          const SizedBox(width: 8),
                          PressEffect(
                            onTap: onTrack,
                            scale: 0.92,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 11,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.primarySoft,
                                borderRadius: BorderRadius.circular(100),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    AppIcons.flightTracking,
                                    size: 13,
                                    color: AppColors.primary,
                                  ),
                                  SizedBox(width: 5),
                                  Text(
                                    'Track',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _End extends StatelessWidget {
  const _End({
    required this.time,
    required this.code,
    required this.airport,
    this.end = false,
  });

  final String time;
  final String code;
  final String airport;
  final bool end;

  @override
  Widget build(BuildContext context) {
    final CrossAxisAlignment align = end
        ? CrossAxisAlignment.end
        : CrossAxisAlignment.start;
    final TextAlign textAlign = end ? TextAlign.end : TextAlign.start;

    return SizedBox(
      width: 92,
      child: Column(
        crossAxisAlignment: align,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            code,
            maxLines: 1,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.35,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            time,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: textAlign,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.15,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            airport,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: textAlign,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: AppColors.inkFaint,
            ),
          ),
        ],
      ),
    );
  }
}

/// "1  Denpasar to Jakarta / Fri, 4 Sep · 1h 50m" — the line over each
/// flight of a longer trip, numbered the way the multi-city results are.
class SegmentHeader extends StatelessWidget {
  const SegmentHeader({
    super.key,
    required this.index,
    required this.flight,
    required this.flown,
    this.label,
  });

  final int index;
  final Flight flight;

  /// Already landed — the number disc fills in, the way a timeline step does
  /// once it is behind the traveller.
  final bool flown;

  /// "Outbound" · "Return"
  final String? label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: flown ? AppColors.primarySoft : AppColors.primary,
            shape: BoxShape.circle,
          ),
          child: flown
              ? const Icon(AppIcons.check, size: 15, color: AppColors.primary)
              : Text(
                  '${index + 1}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                flight.cityRoute,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 2),
              Text(
                '${dayLabel(flight.departure)}'
                '${label == null ? '' : ' · $label'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The time on the ground between two flights — "4 nights in Singapore",
/// "2h 10m to connect in Doha" — hung on a dashed rail between the cards,
/// since that gap is what a longer trip is planned around.
class StayGap extends StatelessWidget {
  const StayGap({super.key, required this.landed, required this.next});

  final Flight landed;
  final Flight next;

  @override
  Widget build(BuildContext context) {
    // Time on the ground by the one clock; nights by the calendar where the
    // traveller is — both ends of the gap are in the same city.
    final Duration ground = next.departureOnClock.difference(
      landed.arrivalOnClock,
    );
    final int nights = DateUtils.dateOnly(
      next.departure,
    ).difference(DateUtils.dateOnly(landed.arrival)).inDays;
    final String city = landed.to.city;
    final String text = ground.inHours < 24 && nights == 0
        ? '${Fmt.duration(ground)} to connect in $city'
        : '$nights ${nights == 1 ? 'night' : 'nights'} in $city';

    return Padding(
      padding: const EdgeInsets.only(left: 13),
      child: SizedBox(
        height: 52,
        child: Row(
          children: [
            const DashedLine(
              axis: Axis.vertical,
              color: AppColors.lineOnCanvas,
              dashLength: 3,
              gapLength: 3,
            ),
            const SizedBox(width: 20),
            Icon(
              ground.inHours < 24 ? AppIcons.clock : AppIcons.night,
              size: 15,
              color: AppColors.inkFaint,
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.1,
                  color: AppColors.inkMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Whether a flight has landed, by the app's clock.
bool hasLanded(Flight flight) => !flight.arrivalOnClock.isAfter(MockData.now);
