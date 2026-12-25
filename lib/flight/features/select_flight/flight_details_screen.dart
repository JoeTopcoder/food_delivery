import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../data/duffel_service.dart';
import '../booking/flight_booking_screen.dart';

/// A Google-Flights-style breakdown of a single offer: every leg with its
/// times, airports, flight number, operating carrier, aircraft, cabin and the
/// included baggage — plus the layover between connecting flights.
///
/// Everything shown here is real Duffel data. We deliberately do NOT show
/// amenity icons (power / wi-fi / entertainment / meals / legroom): Duffel's
/// standard offers don't return those, so guessing them would be dishonest.
class FlightDetailsScreen extends StatelessWidget {
  const FlightDetailsScreen({
    super.key,
    required this.offer,
    required this.passengerRefs,
    required this.cabin,
  });

  final DuffelOffer offer;
  final List<DuffelPassengerRef> passengerRefs;
  final String cabin;

  @override
  Widget build(BuildContext context) {
    final carrier = offer.owner?.name ??
        offer.slices.firstOrNull?.segments.firstOrNull?.marketingCarrier?.name ??
        'Airline';
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: const Text('Flight details',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(carrier,
                    style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: AppColors.ink)),
              ),
              Text('${offer.totalCurrency} ${offer.sellAmountValue.toStringAsFixed(2)}',
                  style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: AppColors.primary)),
            ],
          ),
          const SizedBox(height: 16),
          for (var s = 0; s < offer.slices.length; s++) ...[
            if (offer.slices.length > 1) _SliceHeader(slice: offer.slices[s]),
            _SliceDetail(slice: offer.slices[s]),
            if (s != offer.slices.length - 1) const SizedBox(height: 20),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: SizedBox(
          height: 52,
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => FlightBookingScreen(
                  offer: offer,
                  passengerRefs: passengerRefs,
                  cabin: cabin,
                ),
              ),
            ),
            child: Text(
                'Select · ${offer.totalCurrency} ${offer.sellAmountValue.toStringAsFixed(2)}',
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w800)),
          ),
        ),
      ),
    );
  }
}

class _SliceHeader extends StatelessWidget {
  const _SliceHeader({required this.slice});
  final DuffelSlice slice;

  @override
  Widget build(BuildContext context) {
    final from = slice.origin?.cityName ?? slice.origin?.iataCode ?? '';
    final to = slice.destination?.cityName ?? slice.destination?.iataCode ?? '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text('$from → $to',
          style: const TextStyle(
              fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.ink)),
    );
  }
}

class _SliceDetail extends StatelessWidget {
  const _SliceDetail({required this.slice});
  final DuffelSlice slice;

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    for (var i = 0; i < slice.segments.length; i++) {
      children.add(_SegmentCard(segment: slice.segments[i]));
      final layover = slice.layoverAfter(i);
      if (layover != null) {
        final at = slice.segments[i].destination;
        children.add(_LayoverRow(
          duration: layover,
          airport: at?.cityName ?? at?.iataCode ?? 'connection',
        ));
      }
    }
    return Column(children: children);
  }
}

class _SegmentCard extends StatelessWidget {
  const _SegmentCard({required this.segment});
  final DuffelSegment segment;

  @override
  Widget build(BuildContext context) {
    final seg = segment;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 12,
              offset: const Offset(0, 4)),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Endpoint(
            time: _hhmm(seg.departingAt),
            code: seg.origin?.iataCode ?? '',
            place: seg.origin?.name ?? seg.origin?.cityName ?? '',
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                const SizedBox(width: 2),
                Icon(Icons.flight_rounded,
                    size: 16, color: AppColors.primary.withValues(alpha: 0.7)),
                const SizedBox(width: 10),
                Text(_dur(seg.duration),
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink.withValues(alpha: 0.6))),
              ],
            ),
          ),
          _Endpoint(
            time: _hhmm(seg.arrivingAt),
            code: seg.destination?.iataCode ?? '',
            place: seg.destination?.name ?? seg.destination?.cityName ?? '',
          ),
          const Divider(height: 24),
          _factRow(Icons.confirmation_number_outlined,
              [seg.flightLabel, _carrierName(seg)].where((s) => s.isNotEmpty).join(' · ')),
          if (seg.isCodeshare)
            _factRow(Icons.handshake_outlined,
                'Operated by ${seg.operatingCarrier?.name ?? ''}'),
          if ((seg.aircraftName ?? '').isNotEmpty)
            _factRow(Icons.airlines_outlined, seg.aircraftName!),
          if ((seg.cabinMarketingName ?? seg.cabinClass ?? '').isNotEmpty)
            _factRow(Icons.airline_seat_recline_normal_outlined,
                _titleCase(seg.cabinMarketingName ?? seg.cabinClass!)),
          if (seg.baggages.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final b in seg.baggages)
                  if (b.quantity > 0) _BagChip(label: '${b.quantity}× ${b.label}'),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static String _carrierName(DuffelSegment s) => s.marketingCarrier?.name ?? '';

  Widget _factRow(IconData icon, String text) {
    if (text.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: AppColors.ink.withValues(alpha: 0.55)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text,
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink)),
          ),
        ],
      ),
    );
  }

  static String _titleCase(String s) => s
      .split(' ')
      .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
      .join(' ');
}

class _Endpoint extends StatelessWidget {
  const _Endpoint({required this.time, required this.code, required this.place});
  final String time;
  final String code;
  final String place;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 56,
          child: Text(time,
              style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: AppColors.ink)),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(code,
                  style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary)),
              if (place.isNotEmpty)
                Text(place,
                    style: TextStyle(
                        fontSize: 12,
                        color: AppColors.ink.withValues(alpha: 0.7))),
            ],
          ),
        ),
      ],
    );
  }
}

class _LayoverRow extends StatelessWidget {
  const _LayoverRow({required this.duration, required this.airport});
  final Duration duration;
  final String airport;

  @override
  Widget build(BuildContext context) {
    final h = duration.inHours;
    final m = duration.inMinutes % 60;
    final dur = [if (h > 0) '${h}h', if (m > 0 || h == 0) '${m}m'].join(' ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          const SizedBox(width: 8),
          Icon(Icons.schedule_rounded,
              size: 16, color: AppColors.ink.withValues(alpha: 0.55)),
          const SizedBox(width: 10),
          Expanded(
            child: Text('$dur layover in $airport',
                style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink.withValues(alpha: 0.7))),
          ),
        ],
      ),
    );
  }
}

class _BagChip extends StatelessWidget {
  const _BagChip({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.luggage_outlined, size: 14, color: AppColors.primary),
          const SizedBox(width: 6),
          Text(label,
              style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary)),
        ],
      ),
    );
  }
}

String _hhmm(DateTime? d) => d == null
    ? '--:--'
    : '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// ISO 8601 duration like `PT7H30M` → `7h 30m`.
String _dur(String? iso) {
  if (iso == null) return '';
  final m = RegExp(r'PT(?:(\d+)H)?(?:(\d+)M)?').firstMatch(iso);
  if (m == null) return '';
  final h = m.group(1);
  final min = m.group(2);
  return [if (h != null) '${h}h', if (min != null) '${min}m'].join(' ');
}
