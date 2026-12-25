import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/checkout_bar.dart';
import '../../core/widgets/dashed_line.dart';
import '../../core/widgets/fade_in_up.dart';
import '../../core/widgets/feature_page.dart';
import '../../core/widgets/plane_mark.dart';
import '../../core/widgets/press_effect.dart';
import '../../core/widgets/route_ticket.dart';
import '../../core/widgets/soft_tag.dart';
import '../../data/mock_data.dart';
import '../../models/models.dart';
import '../booking/booking_draft.dart';
import '../booking/fare_screen.dart';
import '../booking/widgets/booking_step_page.dart';

/// A multi-city trip, one flight per leg, priced as a whole.
///
/// Every leg opens on its cheapest departure, so the total at the foot is a
/// real trip from the moment the page lands rather than a sum of blanks. Each
/// flight is the same tear-off ticket the one-way results list, and tapping it
/// — or the line under it — offers the rest of that day's departures.
///
/// The time between legs is spelled out ("4 days in Singapore"), because that
/// gap is the whole reason for booking multi-city, and it is what a traveller
/// checks before anything else.
///
/// Continue carries the chosen flights into the same booking steps a one-way
/// or a return goes through — fare, passengers, seats on every leg, pay.
class MultiCityScreen extends StatefulWidget {
  const MultiCityScreen({super.key, required this.query});

  final TripQuery query;

  @override
  State<MultiCityScreen> createState() => _MultiCityScreenState();
}

class _MultiCityScreenState extends State<MultiCityScreen> {
  List<TripLeg> get _legs => widget.query.legs;
  CabinClass get _cabin => widget.query.cabin;
  int get _passengers => widget.query.passengers;

  /// Each leg's departures that sell the searched cabin — or all of them, on a
  /// day where nothing does, priced at the nearest fare instead.
  late final List<List<Flight>> _options = [
    for (final leg in _legs) _departures(leg),
  ];

  late final List<Flight> _chosen = [
    for (final flights in _options)
      flights.reduce((a, b) => a.fareFor(_cabin) <= b.fareFor(_cabin) ? a : b),
  ];

  static List<Flight> _departuresOn(TripLeg leg) =>
      MockData.flightsOn(from: leg.from, to: leg.to, day: leg.date);

  List<Flight> _departures(TripLeg leg) {
    final List<Flight> all = _departuresOn(leg);
    final List<Flight> selling = all
        .where((flight) => flight.fares.containsKey(_cabin))
        .toList();
    return selling.isEmpty ? all : selling;
  }

  double get _total =>
      _chosen.fold<double>(0, (sum, f) => sum + f.fareFor(_cabin)) *
      _passengers;

  String get _travellers =>
      '$_passengers ${_passengers == 1 ? 'Adult' : 'Adults'}';

  void _changeFlight(int leg) {
    final TripLeg trip = _legs[leg];
    showAppSheet<void>(
      context,
      title: 'Flight ${leg + 1} · ${trip.route}',
      subtitle: '${_dayLabel(trip.date)} · ${_cabin.label}',
      children: [
        for (final flight in _options[leg])
          SheetOption(
            label: flight.airline,
            subtitle:
                '${Fmt.time(flight.departure)} → ${Fmt.time(flight.arrival)}'
                ' · ${Fmt.duration(flight.duration)} · ${flight.code}',
            trailing: Fmt.money(flight.fareFor(_cabin), decimals: false),
            selected: flight.id == _chosen[leg].id,
            onTap: () {
              setState(() => _chosen[leg] = flight);
              Navigator.of(context).pop();
            },
          ),
      ],
    );
  }

  void _continue() {
    Navigator.of(context).push(
      BookingStep.fare.route(
        (_) => FareScreen(
          draft: BookingDraft(
            query: widget.query,
            flights: List.of(_chosen),
            cabin: _cabin,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FeaturePage(
      title: 'Multi-city Trip',
      bottomBar: CheckoutBar(
        title: Fmt.money(_total),
        caption: '${_legs.length} flights · $_travellers · ${_cabin.label}',
        actionLabel: 'Continue',
        onAction: _continue,
      ),
      children: [
        FadeInUp(
          child: PageGutter(
            child: _ItineraryCard(
              legs: _legs,
              caption:
                  '${_legs.length} flights · $_travellers · ${_cabin.label}',
            ),
          ),
        ),
        const SizedBox(height: 24),
        for (final (i, leg) in _legs.indexed) ...[
          FadeInUp(
            order: 1 + i * 2,
            child: PageGutter(
              child: _LegHeader(
                index: i,
                leg: leg,
                block: MockData.blockTime(leg.from, leg.to),
                options: _options[i].length,
              ),
            ),
          ),
          const SizedBox(height: 12),
          FadeInUp(
            order: 2 + i * 2,
            child: PageGutter(
              child: Column(
                children: [
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 240),
                    child: RouteTicket(
                      key: ValueKey(_chosen[i].id),
                      flight: _chosen[i],
                      cabin: _cabin,
                      fare: _chosen[i].fareFor(_cabin),
                      onTap: () => _changeFlight(i),
                    ),
                  ),
                  if (_options[i].length > 1) ...[
                    const SizedBox(height: 4),
                    _ChangeLink(
                      others: _options[i].length - 1,
                      onTap: () => _changeFlight(i),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (i != _legs.length - 1)
            PageGutter(
              child: _StayGap(arrived: leg, next: _legs[i + 1]),
            )
          else
            const SizedBox(height: 8),
        ],
      ],
    );
  }

  /// "Fri, 4 Sep"
  static String _dayLabel(DateTime d) =>
      '${Fmt.weekday(d)}, ${Fmt.dayMonth(d)}';
}

/// The whole trip on one line — every stop in the order it is flown, joined
/// by the flight path — with the span of dates under it.
class _ItineraryCard extends StatelessWidget {
  const _ItineraryCard({required this.legs, required this.caption});

  final List<TripLeg> legs;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final List<Airport> stops = [legs.first.from];
    for (final TripLeg leg in legs) {
      if (leg.from.code != stops.last.code) stops.add(leg.from);
      stops.add(leg.to);
    }
    final DateTime first = legs.first.date;
    final DateTime last = legs.last.date;
    final int days = DateUtils.dateOnly(
      last,
    ).difference(DateUtils.dateOnly(first)).inDays;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: AppColors.cardBorder,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(caption, style: Theme.of(context).textTheme.labelSmall),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final (i, stop) in stops.indexed) ...[
                Text(
                  stop.code,
                  style: TextStyle(
                    fontSize: stops.length > 4 ? 15 : 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                    color: AppColors.ink,
                  ),
                ),
                if (i != stops.length - 1)
                  const Expanded(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 5),
                      child: _Hop(),
                    ),
                  ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          const DashedLine(dashLength: 3, gapLength: 4),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(AppIcons.calendar, size: 15, color: AppColors.primary),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  '${Fmt.dayMonth(first)} – ${Fmt.dayMonth(last)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.15,
                    color: AppColors.ink,
                  ),
                ),
              ),
              Text(
                days == 0 ? 'Same day' : '$days ${days == 1 ? 'day' : 'days'}',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.inkMuted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A dashed hop with the aircraft parked on it, between two codes.
class _Hop extends StatelessWidget {
  const _Hop();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 14,
      child: Stack(
        alignment: Alignment.center,
        children: [
          DashedLine(
            color: AppColors.lineOnCanvas,
            dashLength: 3,
            gapLength: 3,
          ),
          ColoredBox(
            color: AppColors.surface,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 2),
              child: PlaneMark(length: 12),
            ),
          ),
        ],
      ),
    );
  }
}

class _LegHeader extends StatelessWidget {
  const _LegHeader({
    required this.index,
    required this.leg,
    required this.block,
    required this.options,
  });

  final int index;
  final TripLeg leg;
  final Duration block;
  final int options;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: AppColors.primary,
            shape: BoxShape.circle,
          ),
          child: Text(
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
                '${leg.from.city} to ${leg.to.city}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 2),
              Text(
                '${Fmt.weekday(leg.date)}, ${Fmt.dayMonth(leg.date)}'
                ' · ${Fmt.duration(block)}',
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Text(
          '$options ${options == 1 ? 'flight' : 'flights'}',
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.inkFaint,
          ),
        ),
      ],
    );
  }
}

class _ChangeLink extends StatelessWidget {
  const _ChangeLink({required this.others, required this.onTap});

  final int others;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: onTap,
      scale: 0.96,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                '$others other ${others == 1 ? 'flight' : 'flights'} that day',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.1,
                  color: AppColors.primary,
                ),
              ),
            ),
            const SizedBox(width: 4),
            const Icon(
              AppIcons.chevronRight,
              size: 14,
              color: AppColors.primary,
            ),
          ],
        ),
      ),
    );
  }
}

/// The ground between two legs: how long the traveller is in the city they
/// landed in — or, on an open jaw, that they make their own way to the next
/// departure city.
class _StayGap extends StatelessWidget {
  const _StayGap({required this.arrived, required this.next});

  final TripLeg arrived;
  final TripLeg next;

  @override
  Widget build(BuildContext context) {
    final int days = DateUtils.dateOnly(
      next.date,
    ).difference(DateUtils.dateOnly(arrived.date)).inDays;
    final bool openJaw = arrived.to.code != next.from.code;
    final String label = openJaw
        ? 'Make your own way to ${next.from.city}'
        : days == 0
        ? 'Same-day connection in ${arrived.to.city}'
        : '$days ${days == 1 ? 'day' : 'days'} in ${arrived.to.city}';

    return SizedBox(
      height: 64,
      child: Row(
        children: [
          // Lined up under the leg number above, so the trip reads as one
          // thread running down the page.
          const SizedBox(
            width: 28,
            child: Center(
              child: DashedLine(
                axis: Axis.vertical,
                color: AppColors.lineOnCanvas,
                dashLength: 3,
                gapLength: 3,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: SoftTag(
              label: label,
              icon: openJaw ? AppIcons.map : AppIcons.location,
              foreground: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }
}
