import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/dashed_line.dart';
import '../../../core/widgets/journey_line.dart';
import '../../../core/widgets/ticket_clipper.dart';
import '../../../models/models.dart';
import '../../trips/trip_rules.dart';
import 'barcode_strip.dart';

/// The pass itself, and everything the booking knows.
///
/// It carries what a traveller standing at a gate needs off one surface: who
/// is flying and with whom, in which cabin, from where to where and when, the
/// flight, terminal, gate and seat, when boarding opens — and, below the
/// perforation, the reference, what was paid and the barcode.
///
/// Once the traveller has checked in, [boardingGroup] and [sequence] take the
/// place of the total on the stub — at the gate the price is history, and the
/// group is what the agent calls.
class BoardingPass extends StatelessWidget {
  const BoardingPass({
    super.key,
    required this.ticket,
    this.boardingGroup,
    this.sequence,
  });

  final Ticket ticket;

  /// "Group 3" — set on a checked-in pass.
  final String? boardingGroup;

  /// Check-in sequence number, printed beside the group — 14 reads "014".
  final int? sequence;

  /// The group a seat boards in: the forward cabins first, then economy from
  /// the back of the aircraft forwards, the way gates actually call it.
  static String groupFor(Ticket ticket) {
    if (ticket.cabin != CabinClass.economy) return 'Priority';
    final int row =
        int.tryParse(ticket.seat.substring(0, ticket.seat.length - 1)) ?? 0;
    return row >= 12 ? 'Group 2' : 'Group 3';
  }

  /// A sequence number that is the same every time the same pass is shown.
  static int sequenceFor(Ticket ticket) =>
      '${ticket.reference}|${ticket.passenger}|${ticket.flight.id}'.codeUnits
              .fold<int>(7, (h, c) => (h * 31 + c) & 0xFFFF) %
          180 +
      12;

  /// Height of the stub below the perforation. The dashed rule is the first
  /// thing inside it, so the rule and the notches punched in the card's edges
  /// land on the same row.
  static const double stubHeight = 172;

  @override
  Widget build(BuildContext context) {
    final Flight flight = ticket.flight;

    return ClipPath(
      clipper: TicketClipper(notchOffsetFromBottom: stubHeight),
      child: Container(
        color: AppColors.surface,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 22, 22, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Carrier(airline: flight.airline, cabin: ticket.cabin),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Text(Fmt.time(flight.departure), style: _time),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: JourneyLine(
                            icon: AppIcons.plane,
                            label: Fmt.duration(flight.duration),
                            compact: true,
                          ),
                        ),
                      ),
                      Text(Fmt.time(flight.arrival), style: _time),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _Endpoint(
                          code: flight.from.code,
                          city: flight.from.city,
                          alignment: CrossAxisAlignment.start,
                        ),
                      ),
                      Expanded(
                        child: _Endpoint(
                          code: flight.to.code,
                          city: flight.to.city,
                          alignment: CrossAxisAlignment.end,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _Rule(
                    leading:
                        '${Fmt.weekday(flight.departure)}, '
                        '${Fmt.fullDate(flight.departure)}',
                    trailing: flight.aircraft,
                  ),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _Fact(
                          label: 'Passenger',
                          value: ticket.passenger,
                        ),
                      ),
                      const SizedBox(width: 12),
                      _Fact(
                        label: 'Seat',
                        value: ticket.seat,
                        alignment: CrossAxisAlignment.end,
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: _Fact(
                          label: 'Flight',
                          value: flight.code,
                          dense: true,
                        ),
                      ),
                      Expanded(
                        child: _Fact(
                          label: 'Terminal',
                          value: flight.terminal,
                          dense: true,
                        ),
                      ),
                      Expanded(
                        child: _Fact(
                          label: 'Gate',
                          value: flight.liveGate,
                          dense: true,
                        ),
                      ),
                      Expanded(
                        child: _Fact(
                          label: 'Boards',
                          value: Fmt.time(flight.liveBoarding),
                          dense: true,
                          alignment: CrossAxisAlignment.end,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
            // The stub. Its height is what the notches are punched at, so the
            // dashed rule has to be the first thing in it.
            SizedBox(
              height: stubHeight,
              child: Column(
                children: [
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 14),
                    child: DashedLine(dashLength: 5, gapLength: 5),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(22, 16, 22, 18),
                      child: Column(
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: _Fact(
                                  label: 'Booking Reference',
                                  value: ticket.reference,
                                ),
                              ),
                              const SizedBox(width: 12),
                              if (boardingGroup == null)
                                _Fact(
                                  label: 'Total Paid',
                                  value: Fmt.money(ticket.total),
                                  alignment: CrossAxisAlignment.end,
                                )
                              else
                                _Fact(
                                  label: sequence == null
                                      ? 'Boarding'
                                      : 'Boarding · Seq '
                                            '${sequence.toString().padLeft(3, '0')}',
                                  value: boardingGroup!,
                                  alignment: CrossAxisAlignment.end,
                                ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          // One code per traveller per flight: two passes on
                          // the same booking must not scan as the same pass.
                          Expanded(
                            child: BarcodeStrip(
                              value:
                                  '${ticket.reference}${ticket.passenger}'
                                  '${ticket.flight.code}',
                            ),
                          ),
                        ],
                      ),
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

  static const _time = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.15,
    color: AppColors.ink,
  );
}

/// Who is operating the flight, and in which cabin the seat is.
class _Carrier extends StatelessWidget {
  const _Carrier({required this.airline, required this.cabin});

  final String airline;
  final CabinClass cabin;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: AppColors.primarySoft,
            borderRadius: BorderRadius.circular(11),
          ),
          child: const Icon(AppIcons.plane, size: 16, color: AppColors.primary),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            airline,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
              color: AppColors.ink,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: AppColors.primary,
            borderRadius: BorderRadius.circular(100),
          ),
          child: Text(
            cabin.label.toUpperCase(),
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: Colors.white,
            ),
          ),
        ),
      ],
    );
  }
}

/// The date on one side and the aircraft on the other, hung on a hairline.
class _Rule extends StatelessWidget {
  const _Rule({required this.leading, required this.trailing});

  final String leading;
  final String trailing;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Divider(height: 1, thickness: 1, color: AppColors.line),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Text(
                leading,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.05,
                  color: AppColors.ink,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              trailing,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: AppColors.inkFaint,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Endpoint extends StatelessWidget {
  const _Endpoint({
    required this.code,
    required this.city,
    required this.alignment,
  });

  final String code;
  final String city;
  final CrossAxisAlignment alignment;

  @override
  Widget build(BuildContext context) {
    final bool isEnd = alignment == CrossAxisAlignment.end;

    return Column(
      crossAxisAlignment: alignment,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          code,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: isEnd ? TextAlign.end : TextAlign.start,
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.35,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          city,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: isEnd ? TextAlign.end : TextAlign.start,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
            color: AppColors.inkFaint,
          ),
        ),
      ],
    );
  }
}

/// A labelled fact off the booking. [dense] is the grid of four along the
/// bottom of the pass, which is set a size down from the named ones above it.
class _Fact extends StatelessWidget {
  const _Fact({
    required this.label,
    required this.value,
    this.alignment = CrossAxisAlignment.start,
    this.dense = false,
  });

  final String label;
  final String value;
  final CrossAxisAlignment alignment;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final bool isEnd = alignment == CrossAxisAlignment.end;

    return Column(
      crossAxisAlignment: alignment,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: AppColors.inkFaint,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: isEnd ? TextAlign.end : TextAlign.start,
          style: TextStyle(
            fontSize: dense ? 14.5 : 17,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
            color: AppColors.ink,
          ),
        ),
      ],
    );
  }
}
