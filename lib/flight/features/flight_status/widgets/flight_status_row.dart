import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/press_effect.dart';
import '../../../models/models.dart';
import '../flight_board.dart';
import '../flight_status_engine.dart';
import '../live_clock.dart';
import '../live_countdown.dart';
import 'flight_status_card.dart';
import 'live_text.dart';
import 'status_chip.dart';

/// A flight as one line of a list — the day it flies, the route, both
/// clocks and how long until it goes — for flights far enough off that
/// there is nothing yet to watch: the traveller's later trips.
///
/// The same live reading as [FlightStatusCard], set small: both times as
/// the board has them, struck where they moved, and the count to departure
/// running underneath.
class FlightStatusRow extends StatelessWidget {
  const FlightStatusRow({super.key, required this.flight, this.onTap});

  final Flight flight;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: onTap,
      scale: 0.985,
      child: ValueListenableBuilder<DateTime>(
        valueListenable: LiveClock.instance.refreshed,
        builder: (context, at, _) {
          final FlightStatus status = FlightBoard.statusOf(flight, now: at);
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            child: Row(
              children: [
                _DayTile(day: flight.departure),
                const SizedBox(width: 12),
                Expanded(child: _Lines(status: status)),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Lines extends StatelessWidget {
  const _Lines({required this.status});

  final FlightStatus status;

  @override
  Widget build(BuildContext context) {
    final Flight flight = status.flight;
    final bool off = status.isCancelled;

    TextSpan clock(DateTime estimated, DateTime scheduled) => TextSpan(
      children: [
        if (estimated != scheduled && !off)
          TextSpan(
            text: '${Fmt.time(scheduled)} ',
            style: const TextStyle(
              fontWeight: FontWeight.w500,
              color: AppColors.inkFaint,
              decoration: TextDecoration.lineThrough,
              decorationColor: AppColors.inkFaint,
            ),
          ),
        TextSpan(
          text: Fmt.time(estimated),
          style: TextStyle(
            color: off
                ? AppColors.inkFaint
                : FlightStatusCard.timeInk(estimated, scheduled),
            decoration: off ? TextDecoration.lineThrough : null,
            decorationColor: AppColors.inkFaint,
          ),
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '${flight.from.code} → ${flight.to.code}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                  color: AppColors.ink,
                ),
              ),
            ),
            const SizedBox(width: 8),
            FlashOnChange(
              value: status.headline,
              radius: 100,
              bleed: const EdgeInsets.all(3),
              child: StatusChip.of(status),
            ),
          ],
        ),
        const SizedBox(height: 3),
        Text.rich(
          TextSpan(
            children: [
              clock(status.estimatedDeparture, status.scheduledDeparture),
              const TextSpan(
                text: '  →  ',
                style: TextStyle(color: AppColors.inkFaint),
              ),
              clock(status.estimatedArrival, status.scheduledArrival),
            ],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.1,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 3),
        ValueListenableBuilder<DateTime>(
          valueListenable: LiveClock.instance,
          builder: (context, now, _) {
            final LiveCountdown count = LiveCountdown.of(status, now);
            return Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: off ? 'Cancelled' : '${count.label} ${count.value}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: off ? AppColors.danger : AppColors.primary,
                    ),
                  ),
                  TextSpan(text: ' · Gate ${status.gate} · ${flight.code}'),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppColors.inkFaint,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            );
          },
        ),
      ],
    );
  }
}

/// The day a flight leaves, as a small calendar leaf: weekday over date.
class _DayTile extends StatelessWidget {
  const _DayTile({required this.day});

  final DateTime day;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 46,
      padding: const EdgeInsets.symmetric(vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(15),
        border: AppColors.innerBorder,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            Fmt.weekday(day).toUpperCase(),
            maxLines: 1,
            style: const TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            '${day.day}',
            maxLines: 1,
            style: const TextStyle(
              fontSize: 17,
              height: 1.15,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
              color: AppColors.ink,
            ),
          ),
          Text(
            Fmt.months[day.month - 1],
            maxLines: 1,
            style: const TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w600,
              color: AppColors.inkFaint,
            ),
          ),
        ],
      ),
    );
  }
}

/// White card holding a list of [FlightStatusRow]s, split by hairlines — the
/// profile's menu group, holding flights.
class FlightRowGroup extends StatelessWidget {
  const FlightRowGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: AppColors.cardBorder,
      ),
      child: Column(
        children: [
          for (final (i, child) in children.indexed) ...[
            child,
            if (i != children.length - 1)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Divider(height: 1, thickness: 1, color: AppColors.line),
              ),
          ],
        ],
      ),
    );
  }
}
