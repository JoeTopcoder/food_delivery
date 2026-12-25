import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/pass_ticket.dart';
import '../../../data/duffel_service.dart';
import '../../../models/models.dart';
import '../../select_flight/duffel_results_screen.dart';
import 'section_header.dart';

/// "Popular Flight Routes" — the home section the original app carried, now
/// drawn from live Duffel fares instead of mock tickets.
///
/// Each route runs its own cheapest-offer search, so a card appears the moment
/// its fare lands rather than the whole section waiting on the slowest route.
/// A route that errors or has no flights simply drops out; if none come back,
/// the whole section stays hidden so home is never left with an empty heading.
class PopularRoutesSection extends StatefulWidget {
  const PopularRoutesSection({super.key});

  @override
  State<PopularRoutesSection> createState() => _PopularRoutesSectionState();
}

class _PopularRoutesSectionState extends State<PopularRoutesSection> {
  final DuffelService _duffel = DuffelService();

  /// The routes we quote — real, high-traffic Jamaica departures. A sample
  /// date a couple of weeks out gives reliable availability to price against.
  late final List<_Route> _routes = _defaultRoutes();

  /// Cheapest offer per route index, filled in as each search returns (null =
  /// no flights / errored). A route not yet in the map is still loading.
  final Map<int, DuffelOffer?> _results = {};

  /// Cheapest offer per route, cached for the app session (keyed by
  /// from-to-date). Popular routes don't change within a session, so this means
  /// each route is priced once per launch — revisiting home refires nothing,
  /// which keeps us well under Duffel's rate limit.
  static final Map<String, DuffelOffer?> _sessionCache = {};

  @override
  void initState() {
    super.initState();
    _loadRoutes();
  }

  /// Prices the routes with a small concurrency cap (not all at once) so we
  /// never burst enough Duffel searches to trip its rate limit. Cached routes
  /// resolve instantly; only the uncached ones hit the API.
  Future<void> _loadRoutes() async {
    const maxConcurrent = 2;
    var next = 0;

    Future<void> worker() async {
      while (true) {
        final i = next++;
        if (i >= _routes.length) return;
        final r = _routes[i];
        final key = '${r.fromCode}-${r.toCode}-${_ymd(r.date)}';
        DuffelOffer? offer;
        if (_sessionCache.containsKey(key)) {
          offer = _sessionCache[key];
        } else {
          offer = await _cheapestFor(r);
          _sessionCache[key] = offer;
        }
        if (!mounted) return;
        setState(() => _results[i] = offer);
      }
    }

    await Future.wait([for (var w = 0; w < maxConcurrent; w++) worker()]);
  }

  static List<_Route> _defaultRoutes() {
    final DateTime base = DateUtils.dateOnly(DateTime.now());
    DateTime out(int days) => base.add(Duration(days: days));
    return [
      _Route('KIN', 'Kingston', 'MIA', 'Miami', out(14)),
      _Route('KIN', 'Kingston', 'JFK', 'New York', out(18)),
      _Route('MBJ', 'Montego Bay', 'MIA', 'Miami', out(16)),
      _Route('KIN', 'Kingston', 'YYZ', 'Toronto', out(21)),
      _Route('KIN', 'Kingston', 'FLL', 'Fort Lauderdale', out(12)),
      _Route('KIN', 'Kingston', 'EWR', 'Newark', out(20)),
      _Route('MBJ', 'Montego Bay', 'JFK', 'New York', out(17)),
      _Route('KIN', 'Kingston', 'ATL', 'Atlanta', out(23)),
      _Route('MBJ', 'Montego Bay', 'YYZ', 'Toronto', out(25)),
      _Route('MBJ', 'Montego Bay', 'FLL', 'Fort Lauderdale', out(15)),
      _Route('KIN', 'Kingston', 'LHR', 'London', out(28)),
      _Route('KIN', 'Kingston', 'BOS', 'Boston', out(22)),
      _Route('MBJ', 'Montego Bay', 'EWR', 'Newark', out(19)),
      _Route('KIN', 'Kingston', 'LGA', 'New York LGA', out(26)),
    ];
  }

  Future<DuffelOffer?> _cheapestFor(_Route r) async {
    try {
      final result = await _duffel.search(
        slices: [
          DuffelSliceQuery(
            origin: r.fromCode,
            destination: r.toCode,
            departureDate: _ymd(r.date),
          ),
        ],
        passengers: [
          {'type': 'adult'},
        ],
      );
      if (result.offers.isEmpty) return null;
      final offers = [...result.offers]
        ..sort((a, b) => a.totalAmountValue.compareTo(b.totalAmountValue));
      return offers.first;
    } catch (_) {
      // A single route failing shouldn't take the section down with it.
      return null;
    }
  }

  void _openRoute(_Route r) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DuffelResultsScreen(
          query: TripQuery(
            from: _airport(r.fromCode, r.fromCity),
            to: _airport(r.toCode, r.toCity),
            date: r.date,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Cards stream in as each route's cheapest fare lands — the list isn't held
    // back by the slowest route. Priced routes stay in their listed order.
    final List<(_Route, DuffelOffer)> priced = [
      for (var i = 0; i < _routes.length; i++)
        if (_results[i] != null) (_routes[i], _results[i]!),
    ];
    // Heading stays hidden until the first fare arrives, so it never sits over
    // an empty gap.
    if (priced.isEmpty) return const SizedBox.shrink();

    final bool stillLoading = _results.length < _routes.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        SectionHeader(title: 'Popular Flight Routes'),
        const SizedBox(height: 14),
        for (final (i, entry) in priced.indexed) ...[
          _PopularRouteTicket(
            route: entry.$1,
            offer: entry.$2,
            onTap: () => _openRoute(entry.$1),
          ),
          if (i != priced.length - 1) const SizedBox(height: 14),
        ],
        // A quiet spinner while the rest of the long list is still pricing.
        if (stillLoading) ...[
          const SizedBox(height: 16),
          const Center(
            child: SizedBox(
              height: 22,
              width: 22,
              child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
            ),
          ),
        ],
      ],
    );
  }

  static String _ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// A home popular-route, as a real cheapest offer cut into the shared boarding
/// pass — the same [PassTicket] the search results and My Flights use, so a
/// route looks the same here as it does once it's tapped into.
class _PopularRouteTicket extends StatelessWidget {
  const _PopularRouteTicket({
    required this.route,
    required this.offer,
    required this.onTap,
  });

  final _Route route;
  final DuffelOffer offer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final slice = offer.slices.isNotEmpty ? offer.slices.first : null;
    final segs = slice?.segments ?? const [];
    final dep = segs.isNotEmpty ? segs.first : null;
    final arr = segs.isNotEmpty ? segs.last : null;

    final String carrier = offer.owner?.name ??
        dep?.marketingCarrier?.name ??
        'Airline';
    final DateTime? departAt = dep?.departingAt;
    final DateTime? arriveAt = arr?.arrivingAt;
    final Duration? dur = _parseIso(slice?.duration);
    final int stops = slice?.stops ?? 0;
    final String flightNo = _flightNumber(dep);

    return PassTicket(
      onTap: onTap,
      title: carrier,
      stamp: departAt == null ? '—' : PassTicket.stampFor(departAt),
      main: PassPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PassRoute(
              from: _airport(route.fromCode, route.fromCity),
              to: _airport(route.toCode, route.toCity),
              label: Text(
                dur == null ? '' : Fmt.duration(dur),
                maxLines: 1,
                style: PassType.duration,
              ),
              departs: PassClock(departAt == null ? '--:--' : Fmt.time(departAt)),
              arrives: _ArrivalClock(departAt: departAt, arriveAt: arriveAt),
            ),
            const SizedBox(height: 10),
            const Divider(height: 1, thickness: 1, color: AppColors.line),
            const SizedBox(height: 10),
            PassFacts(
              first: PassFact(label: 'FLIGHT', value: flightNo),
              middle: PassFact(
                label: 'CLASS',
                value: 'Economy',
                alignment: CrossAxisAlignment.center,
              ),
              last: PassFact(
                label: 'STOPS',
                value: stops == 0 ? 'Direct' : '$stops stop${stops == 1 ? '' : 's'}',
                alignment: CrossAxisAlignment.end,
              ),
            ),
          ],
        ),
      ),
      stub: _FareStub(offer: offer),
    );
  }

  static String _flightNumber(DuffelSegment? seg) {
    if (seg == null) return '—';
    final iata = seg.marketingCarrier?.iataCode ?? '';
    final no = seg.flightNumber ?? '';
    final joined = '$iata $no'.trim();
    return joined.isEmpty ? '—' : joined;
  }

  /// ISO 8601 duration like `PT7H30M` → a [Duration].
  static Duration? _parseIso(String? iso) {
    if (iso == null) return null;
    final m = RegExp(r'PT(?:(\d+)H)?(?:(\d+)M)?').firstMatch(iso);
    if (m == null) return null;
    final h = int.tryParse(m.group(1) ?? '0') ?? 0;
    final min = int.tryParse(m.group(2) ?? '0') ?? 0;
    return Duration(hours: h, minutes: min);
  }
}

/// Arrival time with a small "+1" when the flight lands on a later calendar
/// day than it left — read straight off the Duffel timestamps.
class _ArrivalClock extends StatelessWidget {
  const _ArrivalClock({required this.departAt, required this.arriveAt});

  final DateTime? departAt;
  final DateTime? arriveAt;

  @override
  Widget build(BuildContext context) {
    if (arriveAt == null) return const PassClock('--:--');
    final int days = departAt == null
        ? 0
        : DateUtils.dateOnly(arriveAt!)
            .difference(DateUtils.dateOnly(departAt!))
            .inDays;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Flexible(child: PassClock(Fmt.time(arriveAt!))),
        if (days > 0)
          Padding(
            padding: const EdgeInsets.only(left: 2),
            child: Text('+$days',
                style: const TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary)),
          ),
      ],
    );
  }
}

/// The tear-off: the cheapest fare, large, over a barcode cut from the offer.
class _FareStub extends StatelessWidget {
  const _FareStub({required this.offer});

  final DuffelOffer offer;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 13, 12, 13),
      child: Column(
        children: [
          const Text('BEST FARE', maxLines: 1, style: PassType.overline),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(_fare(), maxLines: 1, style: PassType.price),
          ),
          const Text('per person', maxLines: 1, style: PassType.stubCaption),
          const Spacer(),
          SizedBox(
            height: 34,
            width: double.infinity,
            child: PassBarcode(value: offer.id),
          ),
        ],
      ),
    );
  }

  /// USD prints with the app's `$` grouping; any other currency keeps its code
  /// so the figure is never shown in the wrong unit.
  String _fare() {
    final cur = offer.totalCurrency.toUpperCase();
    // The customer-facing fare (markup applied), consistent with checkout.
    final value = offer.sellAmountValue;
    if (cur == 'USD' || cur.isEmpty) return Fmt.money(value, decimals: false);
    return '$cur ${Fmt.grouped(value)}';
  }
}

/// A route to quote on home.
class _Route {
  const _Route(
    this.fromCode,
    this.fromCity,
    this.toCode,
    this.toCity,
    this.date,
  );
  final String fromCode;
  final String fromCity;
  final String toCode;
  final String toCity;
  final DateTime date;
}

/// A display-only airport for the pass (code + city are all it reads).
Airport _airport(String code, String city) => Airport(
      name: city,
      fullName: city,
      city: city,
      code: code,
      country: '',
      region: WorldRegion.americas,
      lat: 0,
      lng: 0,
      utcOffset: Duration.zero,
    );
