import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/choice_pills.dart';
import '../../../core/widgets/press_effect.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../models/models.dart';

/// How the results are ordered.
enum FlightSort {
  cheapest('Cheapest'),
  earliest('Earliest'),
  fastest('Fastest');

  const FlightSort(this.label);

  final String label;
}

/// A slice of the flying day, the way people actually plan around one.
enum DayWindow {
  morning('Morning', '5 AM – 12 PM', AppIcons.dayMorning),
  afternoon('Afternoon', '12 – 5 PM', AppIcons.sun),
  evening('Evening', '5 – 9 PM', AppIcons.dayEvening),
  night('Night', '9 PM – 5 AM', AppIcons.night);

  const DayWindow(this.label, this.range, this.icon);

  final String label;

  /// "5 AM – 12 PM"
  final String range;
  final IconData icon;

  bool contains(DateTime time) {
    final int h = time.hour;
    return switch (this) {
      DayWindow.morning => h >= 5 && h < 12,
      DayWindow.afternoon => h >= 12 && h < 17,
      DayWindow.evening => h >= 17 && h < 21,
      DayWindow.night => h >= 21 || h < 5,
    };
  }
}

/// What the traveller has narrowed the results to, and in what order.
///
/// An empty set means "any" — no airline ticked is every airline, which is
/// how a filter list reads before anyone has touched it.
@immutable
class FlightFilters {
  const FlightFilters({
    this.sort = FlightSort.earliest,
    this.windows = const {},
    this.airlines = const {},
    this.maxPrice,
  });

  final FlightSort sort;
  final Set<DayWindow> windows;

  /// "Garuda Indonesia"
  final Set<String> airlines;

  /// Null for no ceiling.
  final double? maxPrice;

  /// Filters narrowing the list — the order is not one.
  int get activeCount =>
      (windows.isEmpty ? 0 : 1) +
      (airlines.isEmpty ? 0 : 1) +
      (maxPrice == null ? 0 : 1);

  bool get narrows => activeCount > 0;

  /// Nothing narrowed and the list in its own order.
  bool get isDefault => !narrows && sort == FlightSort.earliest;

  List<Flight> apply(List<Flight> flights, CabinClass cabin) {
    final List<Flight> kept = flights.where((f) {
      if (windows.isNotEmpty && !windows.any((w) => w.contains(f.departure))) {
        return false;
      }
      if (airlines.isNotEmpty && !airlines.contains(f.airline)) return false;
      if (maxPrice != null && f.fareFor(cabin) > maxPrice!) return false;
      return true;
    }).toList();

    int byTime(Flight a, Flight b) => a.departure.compareTo(b.departure);
    int byFare(Flight a, Flight b) =>
        a.fareFor(cabin).compareTo(b.fareFor(cabin));

    kept.sort(switch (sort) {
      FlightSort.earliest => byTime,
      FlightSort.cheapest => (a, b) {
        final int c = byFare(a, b);
        return c != 0 ? c : byTime(a, b);
      },
      // Every departure on a route is timed alike, so the quickest is a
      // tie broken by the cheapest.
      FlightSort.fastest => (a, b) {
        final int c = a.duration.compareTo(b.duration);
        if (c != 0) return c;
        final int f = byFare(a, b);
        return f != 0 ? f : byTime(a, b);
      },
    });
    return kept;
  }

  /// "Morning · Garuda Indonesia · Under $120"
  String describe() => [
    if (windows.isNotEmpty)
      [
        for (final DayWindow w in DayWindow.values)
          if (windows.contains(w)) w.label,
      ].join(', '),
    if (airlines.length == 1) airlines.first,
    if (airlines.length > 1) '${airlines.length} airlines',
    if (maxPrice != null) 'Under ${Fmt.money(maxPrice!, decimals: false)}',
  ].join(' · ');

  FlightFilters copyWith({
    FlightSort? sort,
    Set<DayWindow>? windows,
    Set<String>? airlines,
    double? maxPrice,
    bool clearMaxPrice = false,
  }) => FlightFilters(
    sort: sort ?? this.sort,
    windows: windows ?? this.windows,
    airlines: airlines ?? this.airlines,
    maxPrice: clearMaxPrice ? null : (maxPrice ?? this.maxPrice),
  );
}

/// Opens the sheet over the day's [flights]; resolves to the filters the
/// traveller applied, or null if they closed it.
Future<FlightFilters?> showFlightFilterSheet(
  BuildContext context, {
  required FlightFilters filters,
  required List<Flight> flights,
  required CabinClass cabin,
  required DateTime day,
}) => showModalBottomSheet<FlightFilters>(
  context: context,
  backgroundColor: Colors.transparent,
  isScrollControlled: true,
  builder: (_) =>
      _FilterSheet(initial: filters, flights: flights, cabin: cabin, day: day),
);

/// Sort, then three ways to narrow — when, who, and how much — with the
/// count of what is left riding on the button, so nobody applies a filter
/// only to find it left them nothing.
class _FilterSheet extends StatefulWidget {
  const _FilterSheet({
    required this.initial,
    required this.flights,
    required this.cabin,
    required this.day,
  });

  final FlightFilters initial;
  final List<Flight> flights;
  final CabinClass cabin;
  final DateTime day;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late FlightFilters _filters = widget.initial;

  late final List<double> _fares = [
    for (final Flight f in widget.flights) f.fareFor(widget.cabin),
  ]..sort();

  double get _floor => _fares.isEmpty ? 0 : _fares.first;
  double get _ceiling => _fares.isEmpty ? 0 : _fares.last;

  /// The day's airlines, each with its cheapest fare, cheapest first.
  late final List<(String, double)> _airlines = () {
    final Map<String, double> best = {};
    for (final Flight f in widget.flights) {
      final double fare = f.fareFor(widget.cabin);
      best[f.airline] = best.containsKey(f.airline)
          ? (fare < best[f.airline]! ? fare : best[f.airline]!)
          : fare;
    }
    return best.entries.map((e) => (e.key, e.value)).toList()
      ..sort((a, b) => a.$2.compareTo(b.$2));
  }();

  int _countIn(DayWindow window) =>
      widget.flights.where((f) => window.contains(f.departure)).length;

  void _update(FlightFilters filters) {
    HapticFeedback.selectionClick();
    setState(() => _filters = filters);
  }

  @override
  Widget build(BuildContext context) {
    final int shown = _filters.apply(widget.flights, widget.cabin).length;
    final TextStyle heading = Theme.of(
      context,
    ).textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w700);

    return AppSheet(
      title: 'Filter & sort',
      subtitle:
          '${widget.flights.length} flights on '
          '${Fmt.weekday(widget.day)}, ${Fmt.dayMonth(widget.day)} · '
          '${widget.cabin.label}',
      footer: Row(
        children: [
          PressEffect(
            onTap: () => _update(const FlightFilters()),
            scale: 0.94,
            child: Container(
              height: 54,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(100),
                border: Border.all(color: AppColors.lineOnCanvas),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(AppIcons.resetFilters, size: 16, color: AppColors.ink),
                  SizedBox(width: 7),
                  Text(
                    'Reset',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.15,
                      color: AppColors.ink,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: PrimaryButton(
              label: shown == 0
                  ? 'No flights match'
                  : 'Show $shown ${shown == 1 ? 'flight' : 'flights'}',
              expand: true,
              onTap: () => Navigator.of(context).pop(_filters),
            ),
          ),
        ],
      ),
      children: [
        Text('Sort by', style: heading),
        const SizedBox(height: 10),
        ChoicePills<FlightSort>(
          options: FlightSort.values,
          value: _filters.sort,
          labelOf: (s) => s.label,
          padding: EdgeInsets.zero,
          onChanged: (s) => _update(_filters.copyWith(sort: s)),
        ),
        const SizedBox(height: 22),
        Text('Departure time', style: heading),
        const SizedBox(height: 10),
        for (int row = 0; row < 2; row++) ...[
          Row(
            children: [
              for (int col = 0; col < 2; col++) ...[
                if (col == 1) const SizedBox(width: 10),
                Expanded(
                  child: _WindowTile(
                    window: DayWindow.values[row * 2 + col],
                    count: _countIn(DayWindow.values[row * 2 + col]),
                    selected: _filters.windows.contains(
                      DayWindow.values[row * 2 + col],
                    ),
                    onTap: () {
                      final DayWindow w = DayWindow.values[row * 2 + col];
                      final Set<DayWindow> next = {..._filters.windows};
                      if (!next.remove(w)) next.add(w);
                      _update(_filters.copyWith(windows: next));
                    },
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 12),
        Text('Airlines', style: heading),
        const SizedBox(height: 10),
        for (final (String airline, double from) in _airlines)
          SheetOption(
            label: airline,
            icon: AppIcons.planeOutline,
            trailing: 'from ${Fmt.money(from, decimals: false)}',
            selected: _filters.airlines.contains(airline),
            onTap: () {
              final Set<String> next = {..._filters.airlines};
              if (!next.remove(airline)) next.add(airline);
              _update(_filters.copyWith(airlines: next));
            },
          ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: Text('Max price', style: heading)),
            Text(
              _filters.maxPrice == null
                  ? 'Any price'
                  : 'Up to ${Fmt.money(_filters.maxPrice!, decimals: false)}',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.15,
                color: AppColors.primary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        if (_ceiling - _floor >= 1)
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 4,
              activeTrackColor: AppColors.primary,
              inactiveTrackColor: AppColors.line,
              thumbColor: AppColors.primary,
              overlayColor: AppColors.primary.withValues(alpha: 0.08),
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10),
              showValueIndicator: ShowValueIndicator.never,
            ),
            child: Slider(
              min: _floor,
              max: _ceiling,
              value: (_filters.maxPrice ?? _ceiling).clamp(_floor, _ceiling),
              onChanged: (v) {
                final double rounded = v.roundToDouble();
                setState(
                  () => _filters = rounded >= _ceiling
                      ? _filters.copyWith(clearMaxPrice: true)
                      : _filters.copyWith(maxPrice: rounded),
                );
              },
            ),
          )
        else
          Text(
            'Every flight this day is '
            '${Fmt.money(_ceiling, decimals: false)}',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              Text(
                Fmt.money(_floor, decimals: false),
                style: Theme.of(context).textTheme.labelSmall,
              ),
              const Spacer(),
              Text(
                Fmt.money(_ceiling, decimals: false),
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

/// One slice of the day: its glyph, its name and hours, and how many of the
/// day's flights leave in it. Chosen the way a sheet option is — by a tick
/// alone, with no fill or outline of its own.
class _WindowTile extends StatelessWidget {
  const _WindowTile({
    required this.window,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final DayWindow window;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: onTap,
      scale: 0.96,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: count == 0 && !selected ? 0.5 : 1,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          padding: const EdgeInsets.fromLTRB(12, 11, 10, 11),
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.line),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(window.icon, size: 18, color: AppColors.ink),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      window.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.15,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${window.range} · $count',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: AppColors.inkFaint,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected) const SheetTick(size: 18),
            ],
          ),
        ),
      ),
    );
  }
}
