import 'package:material_ui/material_ui.dart';

import 'package:food_driver/utils/friendly_error.dart';
import '../../core/theme/app_colors.dart';
import '../../data/duffel_service.dart';
import '../../models/models.dart';
import 'flight_details_screen.dart';

/// Live flight results, powered by Duffel (via the `duffel` edge function).
///
/// This is the real-data counterpart to the mock [SelectFlightScreen]. It takes
/// the same [TripQuery] the search form builds, turns it into a Duffel offer
/// request, and lists the offers that come back — real carriers, prices, times
/// and stops.
class DuffelResultsScreen extends StatefulWidget {
  const DuffelResultsScreen({super.key, required this.query});

  final TripQuery query;

  @override
  State<DuffelResultsScreen> createState() => _DuffelResultsScreenState();
}

class _DuffelResultsScreenState extends State<DuffelResultsScreen> {
  final DuffelService _duffel = DuffelService();
  late Future<DuffelSearchResult> _future;

  @override
  void initState() {
    super.initState();
    _future = _runSearch();
  }

  Future<DuffelSearchResult> _runSearch() {
    final q = widget.query;
    // Multi-city → one slice per leg, in order. One-way/round-trip → the
    // outbound plus an optional return slice.
    final slices = q.isMultiCity
        ? [
            for (final leg in q.legs)
              DuffelSliceQuery(
                origin: leg.from.code,
                destination: leg.to.code,
                departureDate: _ymd(leg.date),
              ),
          ]
        : <DuffelSliceQuery>[
            DuffelSliceQuery(
              origin: q.from.code,
              destination: q.to.code,
              departureDate: _ymd(q.date),
            ),
            if (q.returnDate != null)
              DuffelSliceQuery(
                origin: q.to.code,
                destination: q.from.code,
                departureDate: _ymd(q.returnDate!),
              ),
          ];
    final passengers = List.generate(
      q.passengers < 1 ? 1 : q.passengers,
      (_) => <String, dynamic>{'type': 'adult'},
    );
    return _duffel.search(
      slices: slices,
      passengers: passengers,
      cabinClass: _cabin(q.cabin),
    );
  }

  void _retry() => setState(() => _future = _runSearch());

  @override
  Widget build(BuildContext context) {
    final q = widget.query;
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(q.isMultiCity ? q.itinerary : '${q.from.code} → ${q.to.code}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            Text(
              q.isMultiCity
                  ? '${q.legs.length} flights · ${q.passengers} pax · ${q.cabin.label}'
                  : '${_ymd(q.date)} · ${q.passengers} pax · ${q.cabin.label}',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Colors.white70),
            ),
          ],
        ),
      ),
      body: FutureBuilder<DuffelSearchResult>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const _Centered(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                CircularProgressIndicator(color: AppColors.primary),
                SizedBox(height: 16),
                Text('Searching live flights…',
                    style: TextStyle(color: AppColors.ink, fontWeight: FontWeight.w600)),
              ]),
            );
          }
          if (snap.hasError) {
            return _Centered(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.error_outline_rounded, size: 48, color: Colors.redAccent),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Text(
                    friendlyError(snap.error),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.ink),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
                  onPressed: _retry,
                  child: const Text('Try again'),
                ),
              ]),
            );
          }
          final offers = snap.data?.offers ?? [];
          if (offers.isEmpty) {
            return const _Centered(
              child: Text('No flights found for this route and date.',
                  style: TextStyle(color: AppColors.ink)),
            );
          }
          final passengerRefs = snap.data?.passengers ?? const [];
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            itemCount: offers.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (_, i) => _OfferCard(
              offer: offers[i],
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => FlightDetailsScreen(
                    offer: offers[i],
                    passengerRefs: passengerRefs,
                    cabin: q.cabin.label,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  static String _ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static String _cabin(CabinClass c) => switch (c) {
        CabinClass.economy => 'economy',
        CabinClass.business => 'business',
        CabinClass.first => 'first',
      };
}

class _OfferCard extends StatelessWidget {
  const _OfferCard({required this.offer, required this.onTap});
  final DuffelOffer offer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final outbound = offer.slices.isNotEmpty ? offer.slices.first : null;
    final carrier = offer.owner?.name ?? outbound?.segments.firstOrNull?.marketingCarrier?.name ?? 'Airline';

    return GestureDetector(
      onTap: onTap,
      child: Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(carrier,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.ink)),
              ),
              Text('${offer.totalCurrency} ${offer.sellAmountValue.toStringAsFixed(2)}',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.primary)),
            ],
          ),
          const SizedBox(height: 12),
          for (final slice in offer.slices) ...[
            _SliceRow(slice: slice),
            if (slice != offer.slices.last) const Divider(height: 20),
          ],
        ],
      ),
      ),
    );
  }
}

class _SliceRow extends StatelessWidget {
  const _SliceRow({required this.slice});
  final DuffelSlice slice;

  @override
  Widget build(BuildContext context) {
    final segs = slice.segments;
    final dep = segs.firstOrNull;
    final arr = segs.isNotEmpty ? segs.last : null;
    final stops = slice.stops;
    return Row(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_hhmm(dep?.departingAt), style: _timeStyle),
            Text(slice.origin?.iataCode ?? dep?.origin?.iataCode ?? '',
                style: _codeStyle),
          ],
        ),
        Expanded(
          child: Column(
            children: [
              Text(_dur(slice.duration), style: _metaStyle),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(children: [
                  const SizedBox(width: 8),
                  Expanded(child: Container(height: 1, color: AppColors.ink.withValues(alpha: 0.2))),
                  const Icon(Icons.flight_rounded, size: 16, color: AppColors.primary),
                  Expanded(child: Container(height: 1, color: AppColors.ink.withValues(alpha: 0.2))),
                  const SizedBox(width: 8),
                ]),
              ),
              Text(stops == 0 ? 'Direct' : '$stops stop${stops == 1 ? '' : 's'}',
                  style: _metaStyle.copyWith(
                      color: stops == 0 ? Colors.green.shade700 : AppColors.ink.withValues(alpha: 0.6))),
            ],
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(_hhmm(arr?.arrivingAt), style: _timeStyle),
            Text(slice.destination?.iataCode ?? arr?.destination?.iataCode ?? '',
                style: _codeStyle),
          ],
        ),
      ],
    );
  }

  static const _timeStyle = TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.ink);
  static const _codeStyle = TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.primary);
  static final _metaStyle = TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.ink.withValues(alpha: 0.6));

  static String _hhmm(DateTime? d) =>
      d == null ? '--:--' : '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  /// ISO 8601 duration like `PT7H30M` → `7h 30m`.
  static String _dur(String? iso) {
    if (iso == null) return '';
    final m = RegExp(r'PT(?:(\d+)H)?(?:(\d+)M)?').firstMatch(iso);
    if (m == null) return '';
    final h = m.group(1);
    final min = m.group(2);
    return [if (h != null) '${h}h', if (min != null) '${min}m'].join(' ');
  }
}

class _Centered extends StatelessWidget {
  const _Centered({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Center(child: child);
}
