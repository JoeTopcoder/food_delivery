import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/date_picker_sheet.dart';
import '../../core/widgets/fade_in_up.dart';
import '../../core/widgets/icon_tile.dart';
import '../../core/widgets/press_effect.dart';
import '../../core/widgets/route_ticket.dart';
import '../../data/mock_data.dart';
import '../../models/models.dart';
import '../booking/booking_draft.dart';
import '../booking/fare_screen.dart';
import '../booking/widgets/booking_step_page.dart';
import '../booking/widgets/compact_flight_ticket.dart';
import '../home/widgets/section_header.dart';
import 'widgets/flight_date_strip.dart';
import 'widgets/flight_filter_sheet.dart';
import 'widgets/select_flight_header.dart';

/// Everything flying one searched route: the journey overhead, the week of
/// travel dates, and the airlines selling it.
///
/// The panel is the page's scroll header. It rides up out of the way as the
/// list is pushed up, and snaps straight back the moment the list is pulled
/// down again — the journey is context, so it should be one flick away rather
/// than a scroll all the way back to the top.
///
/// A round trip is chosen a leg at a time on this same page: the outbound,
/// then the page again for the way back, with the panel turned round and the
/// outbound already chosen riding at the top as its own small ticket. Saying
/// which leg is being chosen is the page's first line, because the two lists
/// look alike on purpose.
class SelectFlightScreen extends StatefulWidget {
  const SelectFlightScreen({
    super.key,
    required this.query,
    this.outbound,
    this.cabin,
  });

  final TripQuery query;

  /// The flight already chosen out, while the way back is being chosen.
  final Flight? outbound;

  /// The cabin the outbound was chosen in, which the return keeps to.
  final CabinClass? cabin;

  @override
  State<SelectFlightScreen> createState() => _SelectFlightScreenState();
}

class _SelectFlightScreenState extends State<SelectFlightScreen> {
  /// How long a traveller needs on the ground before flying back the same
  /// day — landed, through arrivals and back through security.
  static const Duration _turnaround = Duration(minutes: 90);

  bool get _isReturn => widget.outbound != null;
  bool get _isRoundTrip =>
      widget.query.isRoundTrip && !widget.query.isMultiCity;

  Airport get _from => _isReturn ? widget.query.to : widget.query.from;
  Airport get _to => _isReturn ? widget.query.from : widget.query.to;

  /// The day the list opens on: the searched date — and for the way back,
  /// never before the outbound has landed.
  DateTime get _searchDay {
    if (!_isReturn) return DateUtils.dateOnly(widget.query.date);
    final DateTime landed = DateUtils.dateOnly(widget.outbound!.arrival);
    final DateTime back = DateUtils.dateOnly(widget.query.returnDate ?? landed);
    return back.isBefore(landed) ? landed : back;
  }

  late CabinClass _cabin = widget.cabin ?? widget.query.cabin;
  late List<DateTime> _days = _weekFrom(_searchDay);
  late DateTime _day = _days.first;
  late Map<DateTime, List<Flight>> _schedule = _scheduleFor(_days);
  FlightFilters _filters = const FlightFilters();

  static List<DateTime> _weekFrom(DateTime first) =>
      List<DateTime>.generate(7, (i) => DateUtils.addDaysToDate(first, i));

  /// The searched route's schedule, one day at a time. Held rather than
  /// rebuilt on the fly so that scrolling the list does not re-run the
  /// generator for every frame.
  Map<DateTime, List<Flight>> _scheduleFor(List<DateTime> days) => {
    for (final DateTime day in days)
      day: MockData.flightsOn(from: _from, to: _to, day: day),
  };

  /// The day's flights that sell the cabin — and, on the way back, leave
  /// with time to make them after the outbound lands.
  List<Flight> _bookableOn(DateTime day) {
    final DateTime? earliest = _isReturn
        ? widget.outbound!.arrival.add(_turnaround)
        : null;
    return (_schedule[day] ?? const <Flight>[])
        .where(
          (f) =>
              f.fares.containsKey(_cabin) &&
              (earliest == null || !f.departure.isBefore(earliest)),
        )
        .toList();
  }

  /// Days with nothing to book — every route flies daily, but the premium
  /// cabins do not, and a return cannot leave before the outbound lands.
  Set<DateTime> get _soldOut => {
    for (final DateTime day in _days)
      if (_bookableOn(day).isEmpty) day,
  };

  /// The block time over the header. Every departure on a route is scheduled
  /// to the same figure, so this is the one on each ticket below as well.
  Duration get _blockTime => MockData.blockTime(_from, _to);

  String get _title => !_isRoundTrip
      ? 'Select Flight'
      : _isReturn
      ? 'Return Flight'
      : 'Outbound Flight';

  // ── Choosing ──────────────────────────────────────────────────────────────

  void _choose(Flight flight) {
    if (_isRoundTrip && !_isReturn) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => SelectFlightScreen(
            query: widget.query,
            outbound: flight,
            cabin: _cabin,
          ),
        ),
      );
      return;
    }
    final BookingDraft draft = BookingDraft(
      query: widget.query,
      flights: [?widget.outbound, flight],
      cabin: _cabin,
    );
    Navigator.of(
      context,
    ).push(BookingStep.fare.route((_) => FareScreen(draft: draft)));
  }

  Future<void> _openFilters() async {
    final FlightFilters? applied = await showFlightFilterSheet(
      context,
      filters: _filters,
      flights: _bookableOn(_day),
      cabin: _cabin,
      day: _day,
    );
    if (applied != null && mounted) setState(() => _filters = applied);
  }

  void _resetFilters() {
    HapticFeedback.selectionClick();
    setState(() => _filters = const FlightFilters());
  }

  Future<void> _pickDate() async {
    final DateTime first = _isReturn
        ? DateUtils.dateOnly(widget.outbound!.arrival)
        : DateUtils.dateOnly(MockData.now);
    // A return is laid on the calendar as a trip from the outbound's day.
    final DateTime? picked = await showDatePickerSheet(
      context,
      title: _isReturn ? 'Return date' : 'Departure date',
      initialDate: _day,
      firstDate: first,
      lastDate: DateUtils.addDaysToDate(first, 330),
      rangeStart: _isReturn
          ? DateUtils.dateOnly(widget.outbound!.departure)
          : null,
    );
    if (picked == null || !mounted) return;
    final DateTime day = DateUtils.dateOnly(picked);
    setState(() {
      // A day already on the strip is just a tap; anything else starts a
      // fresh week on it.
      if (!_days.any((d) => DateUtils.isSameDay(d, day))) {
        _days = _weekFrom(day);
        _schedule = _scheduleFor(_days);
      }
      _day = day;
    });
  }

  @override
  Widget build(BuildContext context) {
    final double topInset = MediaQuery.viewPaddingOf(context).top;
    final double bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final List<Flight> bookable = _bookableOn(_day);
    final List<Flight> results = _filters.apply(bookable, _cabin);
    // The lowest fare on the day in the cabin, filters or not — "best" means
    // best of the day, not best of whatever the filters left.
    final double? cheapest = bookable.isEmpty
        ? null
        : bookable.map((f) => f.fareFor(_cabin)).reduce(math.min);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        body: NestedScrollView(
          floatHeaderSlivers: true,
          headerSliverBuilder: (context, _) => [
            SliverOverlapAbsorber(
              handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
              sliver: SliverAppBar(
                pinned: true,
                floating: true,
                snap: true,
                automaticallyImplyLeading: false,
                backgroundColor: Colors.transparent,
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                scrolledUnderElevation: 0,
                systemOverlayStyle: SystemUiOverlayStyle.light,
                toolbarHeight: SelectFlightHeader.barHeight,
                expandedHeight:
                    SelectFlightHeader.barHeight +
                    SelectFlightHeader.bodyHeight,
                flexibleSpace: LayoutBuilder(
                  builder: (context, constraints) {
                    final double collapsed =
                        topInset + SelectFlightHeader.barHeight;
                    final double expansion =
                        (constraints.maxHeight - collapsed) /
                        SelectFlightHeader.bodyHeight;

                    return SelectFlightHeader(
                      title: _title,
                      from: _from,
                      to: _to,
                      date: _day,
                      duration: _blockTime,
                      expansion: expansion,
                      onFilter: _openFilters,
                      filterCount: _filters.activeCount,
                    );
                  },
                ),
              ),
            ),
          ],
          body: Builder(
            builder: (context) => CustomScrollView(
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              slivers: [
                SliverOverlapInjector(
                  handle: NestedScrollView.sliverOverlapAbsorberHandleFor(
                    context,
                  ),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 22)),
                if (_isRoundTrip) ...[
                  SliverToBoxAdapter(
                    child: FadeInUp(
                      child: _Inset(
                        child: _LegPrompt(
                          step: _isReturn ? 2 : 1,
                          label: _isReturn
                              ? 'Choose return'
                              : 'Choose outbound',
                          route: '${_from.code} → ${_to.code}',
                        ),
                      ),
                    ),
                  ),
                  if (_isReturn) ...[
                    const SliverToBoxAdapter(child: SizedBox(height: 12)),
                    SliverToBoxAdapter(
                      child: FadeInUp(
                        order: 1,
                        child: _Inset(
                          child: CompactFlightTicket(
                            flight: widget.outbound!,
                            label:
                                'Outbound · '
                                '${Fmt.weekday(widget.outbound!.departure)}, '
                                '${Fmt.dayMonth(widget.outbound!.departure)}',
                            note: _cabin.label,
                            stubTrailing: TicketLink(
                              label: 'Change',
                              onTap: () => Navigator.of(context).maybePop(),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SliverToBoxAdapter(child: SizedBox(height: 22)),
                ],
                SliverToBoxAdapter(
                  child: FadeInUp(
                    child: _Inset(
                      child: SectionHeader(
                        title: 'Flight Date',
                        actionLabel: 'Calendar',
                        plainAction: true,
                        onAction: _pickDate,
                      ),
                    ),
                  ),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 12)),
                SliverToBoxAdapter(
                  child: FadeInUp(
                    order: 1,
                    child: FlightDateStrip(
                      // A fresh week replaces the strip rather than reusing
                      // its scroll position.
                      key: ValueKey(_days.first),
                      days: _days,
                      selected: _day,
                      soldOut: _soldOut,
                      onChanged: (day) => setState(() => _day = day),
                    ),
                  ),
                ),
                const SliverToBoxAdapter(child: SizedBox(height: 22)),
                SliverToBoxAdapter(
                  child: FadeInUp(
                    order: 2,
                    child: _Inset(
                      child: SectionHeader(
                        title: results.isEmpty
                            ? 'Airlines'
                            : '${results.length} Airlines',
                        // The cabin is settled on the way out; the way back
                        // flies the same one.
                        actionLabel: _isReturn ? null : _cabin.label,
                        actionIcon: AppIcons.seat,
                        onAction: _showCabinSheet,
                      ),
                    ),
                  ),
                ),
                if (!_filters.isDefault && bookable.isNotEmpty)
                  SliverToBoxAdapter(
                    child: _Inset(
                      child: _FilterSummary(
                        line: [
                          if (_filters.narrows)
                            'Showing ${results.length} of ${bookable.length}',
                          if (_filters.narrows) _filters.describe(),
                          if (_filters.sort != FlightSort.earliest)
                            '${_filters.sort.label} first',
                        ].join(' · '),
                        onReset: _resetFilters,
                      ),
                    ),
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 14)),
                if (results.isEmpty)
                  SliverToBoxAdapter(
                    child: _Inset(
                      child: bookable.isNotEmpty
                          ? _NoMatches(onReset: _resetFilters)
                          : Padding(
                              padding: const EdgeInsets.only(top: 40),
                              child: Text(
                                _isReturn &&
                                        (_schedule[_day] ?? const [])
                                            .isNotEmpty &&
                                        DateUtils.isSameDay(
                                          _day,
                                          widget.outbound!.arrival,
                                        )
                                    ? 'Nothing leaves after you land on '
                                          '${Fmt.dayMonth(_day)}. '
                                          'Try a later date.'
                                    : 'No ${_cabin.label} seats on '
                                          '${Fmt.dayMonth(_day)}. '
                                          'Try another date.',
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ),
                    ),
                  ),
                SliverList.separated(
                  itemCount: results.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 14),
                  itemBuilder: (context, i) => FadeInUp(
                    // Keyed on the flight so switching dates replays the
                    // stagger rather than swapping the fares out from under
                    // the eye.
                    key: ValueKey(results[i].id),
                    order: 3 + i,
                    child: _Inset(
                      // The same boarding pass as home's popular routes; the
                      // day's cheapest in the cabin says so on its stub.
                      child: RouteTicket(
                        flight: results[i],
                        fare: results[i].fareFor(_cabin),
                        cabin: _cabin,
                        fareLabel: results[i].fareFor(_cabin) == cheapest
                            ? 'BEST FARE'
                            : 'FARE',
                        onTap: () => _choose(results[i]),
                      ),
                    ),
                  ),
                ),
                SliverToBoxAdapter(child: SizedBox(height: bottomInset + 28)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showCabinSheet() {
    String fromFor(CabinClass cabin) {
      final List<double> fares = [
        for (final Flight f in _schedule[_day] ?? const <Flight>[])
          if (f.fares.containsKey(cabin)) f.fares[cabin]!,
      ];
      if (fares.isEmpty) return '—';
      fares.sort();
      return 'from ${Fmt.money(fares.first, decimals: false)}';
    }

    showAppSheet<void>(
      context,
      title: 'Cabin class',
      subtitle:
          '${Fmt.weekday(_day)}, ${Fmt.dayMonth(_day)} · '
          '${_from.code} → ${_to.code}',
      children: [
        for (final CabinClass cabin in CabinClass.values)
          SheetOption(
            label: cabin.label,
            icon: AppIcons.seat,
            trailing: fromFor(cabin),
            selected: cabin == _cabin,
            onTap: () {
              setState(() => _cabin = cabin);
              Navigator.of(context).pop();
            },
          ),
      ],
    );
  }
}

/// ① Choose outbound · DPS → CGK                                   1 of 2
class _LegPrompt extends StatelessWidget {
  const _LegPrompt({
    required this.step,
    required this.label,
    required this.route,
  });

  final int step;

  /// "Choose return"
  final String label;

  /// "CGK → DPS"
  final String route;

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
            '$step',
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Text(
            '$label · $route',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.25,
              color: AppColors.ink,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          '$step of 2',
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

/// "Showing 2 of 5 · Morning · Cheapest first                    Reset"
class _FilterSummary extends StatelessWidget {
  const _FilterSummary({required this.line, required this.onReset});

  final String line;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          const Icon(AppIcons.filter, size: 13, color: AppColors.primary),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              line,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.inkMuted,
              ),
            ),
          ),
          const SizedBox(width: 8),
          TicketLink(label: 'Reset', onTap: onReset),
        ],
      ),
    );
  }
}

/// Filters that left nothing — said plainly, with the way back out.
class _NoMatches extends StatelessWidget {
  const _NoMatches({required this.onReset});

  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: AppColors.cardBorder,
      ),
      child: Column(
        children: [
          const IconTile(
            icon: AppIcons.filter,
            size: 46,
            iconSize: 20,
            background: AppColors.primarySoft,
            foreground: AppColors.primary,
          ),
          const SizedBox(height: 12),
          const Text(
            'No flights match your filters',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.25,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Widen the times or the price, or try another date.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 14),
          PressEffect(
            onTap: onReset,
            scale: 0.94,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(100),
              ),
              child: const Text(
                'Reset filters',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.1,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Standard 20pt page gutter.
class _Inset extends StatelessWidget {
  const _Inset({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: child,
  );
}
