import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/dashed_line.dart';
import '../../../core/widgets/flight_path_line.dart';
import '../../../core/widgets/press_effect.dart';
import '../../../core/widgets/ticket_card.dart';
import '../../../models/models.dart';

/// One flight already chosen, cut as a small tear-off ticket — the same
/// notched shape the results list in, a size down, so a flight picked on the
/// results reads as the very same ticket when it comes back on review.
///
/// Above the perforation: which flight of the trip it is, and the two
/// airports with their clock times either side of the path. Below it: who
/// flies it, and room for one action or note on the right.
class CompactFlightTicket extends StatelessWidget {
  const CompactFlightTicket({
    super.key,
    required this.flight,
    required this.label,
    this.note,
    this.stubTrailing,
    this.onTap,
  });

  final Flight flight;

  /// "Outbound · Fri, 4 Sep"
  final String label;

  /// Top right, faint — "Economy · Classic".
  final String? note;

  /// Right of the airline on the stub — a "Change" link, a price.
  final Widget? stubTrailing;

  final VoidCallback? onTap;

  /// Height of the stub under the perforation, and so where the notches are
  /// punched. Sized for the airline line at the largest text scale.
  static const double stubHeight = 44;

  @override
  Widget build(BuildContext context) {
    final Widget ticket = TicketCard(
      notchFromBottom: stubHeight,
      radius: 22,
      notchRadius: 9,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 13, 16, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.05,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                if (note != null) ...[
                  const SizedBox(width: 10),
                  // The leg's label has the stronger claim on the row; the
                  // note takes what is left and gives way first.
                  Expanded(
                    flex: 2,
                    child: Text(
                      note!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _End(
                  code: flight.from.code,
                  time: Fmt.time(flight.departure),
                  alignment: CrossAxisAlignment.start,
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
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.inkMuted,
                          ),
                        ),
                        const SizedBox(height: 2),
                        const FlightPathLine(planeLength: 15),
                      ],
                    ),
                  ),
                ),
                _End(
                  code: flight.to.code,
                  time: Fmt.time(flight.arrival),
                  alignment: CrossAxisAlignment.end,
                ),
              ],
            ),
            const SizedBox(height: 12),
            // The stub. Its height is what the notches are punched at, so
            // the dashed rule has to be the first thing in it.
            SizedBox(
              height: stubHeight,
              child: Column(
                children: [
                  const DashedLine(dashLength: 4, gapLength: 5),
                  Expanded(
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${flight.airline} · ${flight.code}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.1,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                        if (stubTrailing != null) ...[
                          const SizedBox(width: 10),
                          stubTrailing!,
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

    return onTap == null
        ? ticket
        : PressEffect(onTap: onTap, scale: 0.985, child: ticket);
  }
}

/// A code over its clock time.
class _End extends StatelessWidget {
  const _End({required this.code, required this.time, required this.alignment});

  final String code;
  final String time;
  final CrossAxisAlignment alignment;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: alignment,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          code,
          style: const TextStyle(
            fontSize: 18,
            height: 1.15,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 1),
        Text(
          time,
          maxLines: 1,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.05,
            color: AppColors.inkMuted,
          ),
        ),
      ],
    );
  }
}

/// "Change" in brand blue — the one action a chosen flight offers.
class TicketLink extends StatelessWidget {
  const TicketLink({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: onTap,
      scale: 0.94,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.1,
            color: AppColors.primary,
          ),
        ),
      ),
    );
  }
}
