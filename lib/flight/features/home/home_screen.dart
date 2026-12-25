import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/brand_tab_page.dart';
import '../../core/widgets/date_picker_sheet.dart';
import '../../core/widgets/fade_in_up.dart';
import '../../core/widgets/segmented_toggle.dart';
import '../../data/flight_bookings_service.dart';
import '../../data/mock_data.dart';
import '../../models/models.dart';
import '../cars/cars_flow.dart';
import '../notifications/notifications_screen.dart';
import '../select_flight/searching_route.dart';
import '../stays/stays_flow.dart';
import '../trips/flight_ticket_screen.dart';
import '../trips/widgets/boarding_pass_card.dart';
import 'widgets/airport_sheet.dart';
import 'widgets/flight_search_card.dart';
import 'widgets/home_hero_header.dart';
import 'widgets/popular_routes_section.dart';
import 'widgets/sticky_search_bar.dart';

/// What the home search is booking: a flight, a place to stay, or a car.
enum _HomeMode { flights, stays, cars }

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  /// Flights (the default) or Stays — picked by the toggle under the header.
  _HomeMode _mode = _HomeMode.flights;
  /// The signed-in traveller's first name for the greeting, from Supabase auth.
  /// Falls back to the email's local part, then a neutral word.
  String get _greetingName {
    final user = Supabase.instance.client.auth.currentUser;
    final meta = user?.userMetadata;
    final full = (meta?['name'] ?? meta?['full_name'] ?? '').toString().trim();
    if (full.isNotEmpty) return full.split(' ').first;
    final email = user?.email;
    if (email != null && email.contains('@')) return email.split('@').first;
    return 'there';
  }

  /// How far the search card rides up over the blue panel.
  static const double _cardOverlap = 46;

  /// Drives the pinned header's fold, and brings the search card back.
  final ScrollController _scroll = ScrollController();

  /// The traveller's booked flights, for the "Your next flight" ticket. A live
  /// Realtime stream, so a new booking or a cancellation updates the card
  /// instantly — the cancelled flight drops off the moment it's confirmed.
  final FlightBookingsService _bookingsService = FlightBookingsService();
  late final Stream<List<FlightBooking>> _bookings =
      _bookingsService.myBookingsStream();

  /// How far the page sinks as it fades out for another tab, and rises back
  /// as it returns — the same lift the other tabs' pages make.
  static final Tween<Offset> _lift = Tween(
    begin: const Offset(0, 0.02),
    end: Offset.zero,
  );

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// How long a round trip is when the traveller turns one on without saying.
  static const Duration _defaultStay = Duration(days: 4);

  /// An unset airport — From/To start empty so the traveller picks both
  /// (no pre-filled route).
  static const Airport _noAirport = Airport(
    name: '',
    fullName: '',
    city: '',
    code: '',
    country: '',
    region: WorldRegion.americas,
    lat: 0,
    lng: 0,
    utcOffset: Duration.zero,
  );

  /// Real calendar today (date only), so departures can never default to or be
  /// picked in the past.
  static DateTime get _today => DateUtils.dateOnly(DateTime.now());

  late TripQuery _query = TripQuery(
    from: _noAirport,
    to: _noAirport,
    date: _today,
  );

  TripType _tripType = TripType.oneWay;

  /// The multi-city legs. Held apart from [_query] so that trying one way and
  /// coming back to multi-city finds the trip exactly as it was left.
  List<TripLeg> _legs = const [];

  /// Where a new leg goes when the traveller has not said — the big hubs, in
  /// the order someone flying out of Indonesia tends to reach for them.
  static const List<Airport> _onwardHubs = [
    MockData.sin,
    MockData.nrt,
    MockData.bkk,
    MockData.icn,
    MockData.dxb,
    MockData.lhr,
    MockData.syd,
  ];

  /// The first hub not already somewhere on the trip, so each new leg opens
  /// on a fresh city rather than doubling back.
  Airport _nextHubAfter(Airport from, Iterable<Airport> visited) {
    final Set<String> seen = {from.code, for (final a in visited) a.code};
    return _onwardHubs.firstWhere(
      (hub) => !seen.contains(hub.code),
      orElse: () =>
          from.code == MockData.cgk.code ? MockData.dps : MockData.cgk,
    );
  }

  void _swap() => setState(() {
    _query = _query.copyWith(from: _query.to, to: _query.from);
  });

  void _setTripType(TripType type) {
    if (type == _tripType) return;
    setState(() {
      _tripType = type;
      switch (type) {
        case TripType.oneWay:
          _query = _query.copyWith(clearReturn: true);
        case TripType.roundTrip:
          _query = _query.copyWith(
            returnDate: _query.returnDate ?? _query.date.add(_defaultStay),
          );
        case TripType.multiCity:
          // Opened for the first time, the trip starts as the route already
          // on the card and one onward flight a few days after it.
          if (_legs.isEmpty) {
            _legs = [
              TripLeg(from: _query.from, to: _query.to, date: _query.date),
              TripLeg(
                from: _query.to,
                to: _nextHubAfter(_query.to, [_query.from]),
                date: _query.date.add(_defaultStay),
              ),
            ];
          }
      }
    });
  }

  void _openResults({Airport? from, Airport? to}) {
    final TripQuery query;
    if (from != null && to != null) {
      // A popular route is a search of that route on the card's own dates,
      // even while the card is building a multi-city trip.
      query = _query.copyWith(from: from, to: to);
    } else if (_tripType == TripType.multiCity) {
      // Every leg needs both ends chosen before a live search can run. An
      // empty leg list counts as incomplete too (`.any` is false on empty, so
      // it must be checked on its own or `_legs.first` below would throw).
      final bool incomplete =
          _legs.isEmpty ||
          _legs.any((leg) => leg.from.code.isEmpty || leg.to.code.isEmpty);
      if (incomplete) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Choose where each flight departs from and flies to.'),
            duration: Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
      query = _query.copyWith(
        from: _legs.first.from,
        to: _legs.last.to,
        date: _legs.first.date,
        clearReturn: true,
        legs: _legs,
      );
    } else {
      if (_query.from.code.isEmpty || _query.to.code.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Pick where you\'re flying from and to.'),
            duration: Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
      query = _query;
    }
    // No manual refresh on return: the "Your next flight" ticket is a live
    // Realtime stream, so a new booking appears on its own.
    Navigator.of(context).push(SearchingRoute(query: query));
  }

  /// The app's calendar sheet. A return passes its departure as
  /// [rangeStart], so the pick is shown as a trip with its nights counted.
  Future<DateTime?> _showCalendar({
    required String title,
    required DateTime initial,
    required DateTime first,
    DateTime? rangeStart,
  }) => showDatePickerSheet(
    context,
    title: title,
    initialDate: initial,
    firstDate: first,
    lastDate: _today.add(const Duration(days: 365)),
    rangeStart: rangeStart,
  );

  Future<void> _pickDate() async {
    final picked = await _showCalendar(
      title: 'Departure date',
      initial: _query.date.isBefore(_today) ? _today : _query.date,
      first: _today,
    );
    if (picked == null) return;
    setState(() {
      _query = _query.copyWith(date: picked);
      // Never leave the return standing before the departure.
      final DateTime? back = _query.returnDate;
      if (back != null && back.isBefore(picked)) {
        _query = _query.copyWith(returnDate: picked.add(_defaultStay));
      }
    });
  }

  Future<void> _pickReturnDate() async {
    final picked = await _showCalendar(
      title: 'Return date',
      initial: _query.returnDate ?? _query.date.add(_defaultStay),
      first: _query.date,
      rangeStart: _query.date,
    );
    if (picked != null) {
      setState(() => _query = _query.copyWith(returnDate: picked));
    }
  }

  // ── Multi-city ──────────────────────────────────────────────────────────

  void _addLeg() {
    if (_legs.length >= FlightSearchCard.maxLegs) return;
    final TripLeg last = _legs.last;
    setState(() {
      _legs = [
        ..._legs,
        TripLeg(
          from: last.to,
          to: _nextHubAfter(last.to, _legs.expand((l) => [l.from, l.to])),
          date: last.date.add(const Duration(days: 3)),
        ),
      ];
    });
  }

  void _removeLeg(int index) {
    if (_legs.length <= FlightSearchCard.minLegs) return;
    setState(() => _legs = [..._legs]..removeAt(index));
  }

  /// Choosing the airport already at the other end of the leg swaps the two,
  /// the same as on the one-way card.
  Future<void> _pickLegAirport(int index, bool origin) async {
    final TripLeg leg = _legs[index];
    final Airport? picked = await showAirportSheet(
      context,
      title: origin ? 'Flight ${index + 1} from' : 'Flight ${index + 1} to',
      selected: origin ? leg.from : leg.to,
    );
    if (picked == null || !mounted) return;
    final Airport other = origin ? leg.to : leg.from;
    setState(() {
      _legs = [..._legs]
        ..[index] = picked.code == other.code
            ? TripLeg(from: leg.to, to: leg.from, date: leg.date)
            : leg.copyWith(
                from: origin ? picked : null,
                to: origin ? null : picked,
              );
    });
  }

  /// A leg can't leave before the one ahead of it, and moving a leg later
  /// carries any leg it now overtakes along with it.
  Future<void> _pickLegDate(int index) async {
    final DateTime earliest = index == 0
        ? _today
        : _legs[index - 1].date;
    final DateTime? picked = await _showCalendar(
      title: 'Flight ${index + 1} date',
      initial: _legs[index].date,
      first: earliest,
    );
    if (picked == null) return;
    setState(() {
      final List<TripLeg> legs = [..._legs];
      legs[index] = legs[index].copyWith(date: picked);
      for (int i = index + 1; i < legs.length; i++) {
        if (legs[i].date.isBefore(legs[i - 1].date)) {
          legs[i] = legs[i].copyWith(date: legs[i - 1].date);
        }
      }
      _legs = legs;
    });
  }

  /// How far the page has scrolled — negative while it is pulled down past
  /// the top.
  double get _offset => _scroll.hasClients ? _scroll.offset : 0;

  /// The search as it stands, read back for the folded bar: the route, then
  /// the dates and who is flying.
  (String, String) get _searchSummary {
    final String travellers =
        '${_query.passengers} ${_query.passengers == 1 ? 'Adult' : 'Adults'}';
    return switch (_tripType) {
      // Guard the empty-legs window so a fold mid-rebuild can't throw.
      TripType.multiCity when _legs.isEmpty => (
        'Multi-city',
        'Add your flights · $travellers',
      ),
      TripType.multiCity => (
        TripQuery(
          from: _legs.first.from,
          to: _legs.last.to,
          date: _legs.first.date,
          legs: _legs,
        ).itinerary,
        '${_legs.length} flights · ${Fmt.dayMonth(_legs.first.date)} – '
            '${Fmt.dayMonth(_legs.last.date)} · $travellers',
      ),
      TripType.roundTrip => (
        '${_query.from.code} → ${_query.to.code}',
        '${Fmt.dayMonth(_query.date)} – ${Fmt.dayMonth(_query.returnDate!)}'
            ' · Return · $travellers',
      ),
      TripType.oneWay => (
        '${_query.from.code} → ${_query.to.code}',
        '${Fmt.weekday(_query.date)}, ${Fmt.dayMonth(_query.date)}'
            ' · $travellers · ${_query.cabin.label}',
      ),
    };
  }

  void _push(Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));

  void _backToSearch() => _scroll.animateTo(
    0,
    duration: const Duration(milliseconds: 520),
    curve: Curves.easeOutCubic,
  );

  @override
  Widget build(BuildContext context) {
    final double topInset = MediaQuery.viewPaddingOf(context).top;
    final double bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final double barBottom = topInset + HomeHeroHeader.barHeight;
    final double cardTop =
        topInset + HomeHeroHeader.contentHeight - _cardOverlap;

    // How far Home is on screen while the root switches tabs. The panel is
    // chrome: it never fades or slides with the page, it only hands the top
    // of the screen to the shared bar and back.
    final Animation<double> shown = TabPresence.of(context);

    return Stack(
      children: [
        // The panel is pinned: it folds as the page scrolls rather than
        // scrolling away, and its foot tracks the card one-for-one so the
        // card always rides the same distance up over it.
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: AnimatedBuilder(
            animation: Listenable.merge([_scroll, shown]),
            builder: (context, _) {
              final double collapse = (_offset / HomeHeroHeader.foldDistance)
                  .clamp(0.0, 1.0);
              final (String route, String details) = _searchSummary;
              return SizedBox(
                height:
                    topInset +
                    math.max(
                      HomeHeroHeader.barHeight,
                      HomeHeroHeader.contentHeight - _offset,
                    ),
                child: HomeHeroHeader(
                  name: _greetingName,
                  onBellTap: () => _push(const NotificationsScreen()),
                  collapse: collapse,
                  shown: shown.value,
                  stickySearch: collapse > 0
                      ? StickySearchBar(
                          route: route,
                          details: details,
                          onEdit: _backToSearch,
                          onSearch: _openResults,
                        )
                      : null,
                ),
              );
            },
          ),
        ),
        // The page scrolls in a viewport that starts under the folded bar,
        // so whatever it brings into view is never hidden behind the bar.
        // It is allowed to paint above its own top edge — that is how the
        // card rides over the open panel — and [_UnderTheBar] trims that
        // back to wherever the panel is not.
        //
        // Switching tabs, this is the part that goes: it fades and sinks a
        // touch under a panel that stays exactly where it is.
        Positioned(
          top: barBottom,
          left: 0,
          right: 0,
          bottom: 0,
          child: FadeTransition(
            opacity: shown,
            child: SlideTransition(
              position: _lift.animate(shown),
              child: ClipPath(
                clipper: _UnderTheBar(scroll: _scroll, topInset: topInset),
                child: ListView(
                  controller: _scroll,
                  clipBehavior: Clip.none,
                  physics: const BouncingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics(),
                  ),
                  padding: EdgeInsets.only(
                    top: cardTop - barBottom,
                    bottom: bottomInset + 120,
                  ),
                  children: [
                    // Flights ↔ Stays, right under the header.
                    _Inset(
                      child: FadeInUp(
                        order: 0,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: SegmentedToggle<_HomeMode>(
                            options: _HomeMode.values,
                            value: _mode,
                            labelOf: (m) => switch (m) {
                              _HomeMode.flights => 'Flights',
                              _HomeMode.stays => 'Stays',
                              _HomeMode.cars => 'Cars',
                            },
                            onChanged: (m) => setState(() => _mode = m),
                          ),
                        ),
                      ),
                    ),
                    if (_mode == _HomeMode.flights) ...[
                      _Inset(
                        child: FadeInUp(
                          order: 1,
                          child: FlightSearchCard(
                            query: _query,
                            tripType: _tripType,
                            legs: _legs,
                            onSwap: _swap,
                            onSearch: _openResults,
                            onTripTypeChanged: _setTripType,
                            onPickFrom: () => _showAirportSheet(origin: true),
                            onPickTo: () => _showAirportSheet(origin: false),
                            onPickDate: _pickDate,
                            onPickReturnDate: _pickReturnDate,
                            onPickPassengers: _showPassengerSheet,
                            onPickCabin: _showCabinSheet,
                            onPickLegAirport: _pickLegAirport,
                            onPickLegDate: _pickLegDate,
                            onAddLeg: _addLeg,
                            onRemoveLeg: _removeLeg,
                          ),
                        ),
                      ),
                      // The traveller's next booked flight, shown as a ticket.
                      _Inset(
                        child: FadeInUp(
                          order: 2,
                          child: _NextFlightSection(bookings: _bookings),
                        ),
                      ),
                      // Popular Flight Routes — the original home section, now
                      // priced from live Duffel fares (hidden until they land).
                      const _Inset(child: PopularRoutesSection()),
                    ] else if (_mode == _HomeMode.stays)
                      const _Inset(
                        child: FadeInUp(order: 1, child: StaySearchCard()),
                      )
                    else
                      const _Inset(
                        child: FadeInUp(order: 1, child: CarSearchCard()),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _showAirportSheet({required bool origin}) async {
    final Airport? picked = await showAirportSheet(
      context,
      title: origin ? 'Flying from' : 'Flying to',
      selected: origin ? _query.from : _query.to,
    );
    if (picked == null || !mounted) return;
    final Airport other = origin ? _query.to : _query.from;
    setState(() {
      _query = picked.code == other.code
          ? _query.copyWith(from: _query.to, to: _query.from)
          : _query.copyWith(
              from: origin ? picked : null,
              to: origin ? null : picked,
            );
    });
  }

  void _showPassengerSheet() {
    showAppSheet<void>(
      context,
      title: 'Passengers',
      children: [
        for (var count = 1; count <= 4; count++)
          SheetOption(
            label: '$count ${count == 1 ? 'Passenger' : 'Passengers'}',
            icon: AppIcons.passenger,
            selected: count == _query.passengers,
            onTap: () {
              setState(() => _query = _query.copyWith(passengers: count));
              Navigator.of(context).pop();
            },
          ),
      ],
    );
  }

  void _showCabinSheet() {
    showAppSheet<void>(
      context,
      title: 'Cabin class',
      children: [
        for (final cabin in CabinClass.values)
          SheetOption(
            label: cabin.label,
            icon: AppIcons.seat,
            selected: cabin == _query.cabin,
            onTap: () {
              setState(() => _query = _query.copyWith(cabin: cabin));
              Navigator.of(context).pop();
            },
          ),
      ],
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

/// Keeps the scrolling page out of the pinned bar.
///
/// The page's viewport starts at the folded bar's foot but paints above it,
/// so the card can ride over the open panel. This trims that overspill to
/// what the panel does not cover: nothing inside the bar while the panel is
/// open, and just the two corners the folded bar rounds off once it is down
/// to its bar — so the page is seen passing behind those curves rather than
/// stopping dead at a straight line under them.
///
/// It reclips off the scroll itself, so the page is never rebuilt to keep up.
class _UnderTheBar extends CustomClipper<Path> {
  _UnderTheBar({required this.scroll, required this.topInset})
    : super(reclip: scroll);

  final ScrollController scroll;
  final double topInset;

  @override
  Path getClip(Size size) {
    final double offset = scroll.hasClients ? scroll.offset : 0;
    final double barBottom = topInset + HomeHeroHeader.barHeight;
    final double panelBottom =
        topInset +
        math.max(
          HomeHeroHeader.barHeight,
          HomeHeroHeader.contentHeight - offset,
        );
    final Radius corner = Radius.circular(
      HomeHeroHeader.cornerRadius(offset / HomeHeroHeader.foldDistance),
    );

    // In this box the bar runs from -barBottom down to 0.
    final Path bar = Path()
      ..addRect(Rect.fromLTRB(0, -barBottom, size.width, 0));
    final Path panel = Path()
      ..addRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTRB(0, -barBottom, size.width, panelBottom - barBottom),
          bottomLeft: corner,
          bottomRight: corner,
        ),
      );
    return Path.combine(
      PathOperation.difference,
      Path()..addRect(Rect.fromLTRB(0, -barBottom, size.width, size.height)),
      Path.combine(PathOperation.intersect, bar, panel),
    );
  }

  @override
  bool shouldReclip(_UnderTheBar oldClipper) =>
      oldClipper.scroll != scroll || oldClipper.topInset != topInset;
}

/// "Your next flight" — the traveller's soonest upcoming booked flight, drawn
/// as a ticket, read live from `flight_bookings`. Silent when there is none
/// (signed out, or nothing booked yet) so the home page stays clean.
class _NextFlightSection extends StatelessWidget {
  const _NextFlightSection({required this.bookings});

  final Stream<List<FlightBooking>> bookings;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<FlightBooking>>(
      stream: bookings,
      builder: (context, snap) {
        if (!snap.hasData) {
          return const SizedBox.shrink();
        }
        final upcoming =
            snap.data!.where((b) => b.isUpcoming).toList()
              ..sort((a, b) {
                final da = a.departingAt;
                final db = b.departingAt;
                if (da == null && db == null) return 0;
                if (da == null) return 1;
                if (db == null) return -1;
                return da.compareTo(db);
              });
        if (upcoming.isEmpty) return const SizedBox.shrink();
        final FlightBooking next = upcoming.first;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 24),
            Padding(
              padding: const EdgeInsets.only(left: 2, bottom: 10),
              child: Row(
                children: [
                  const Text('NEXT TRIP',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1,
                          color: AppColors.inkMuted)),
                  const Spacer(),
                  Text(_departsIn(next.departingAt),
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primary)),
                ],
              ),
            ),
            BoardingPassCard(
              booking: next,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => FlightTicketScreen(booking: next),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// "Departs in 10h 35m" from the departure time (days when far out).
  static String _departsIn(DateTime? d) {
    if (d == null) return '';
    final diff = d.difference(DateTime.now());
    if (diff.isNegative) return 'Departed';
    if (diff.inDays >= 1) {
      final h = diff.inHours % 24;
      return 'Departs in ${diff.inDays}d ${h}h';
    }
    return 'Departs in ${diff.inHours}h ${diff.inMinutes % 60}m';
  }
}
