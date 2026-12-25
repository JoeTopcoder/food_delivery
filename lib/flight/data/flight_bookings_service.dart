import 'package:supabase_flutter/supabase_flutter.dart';

import 'duffel_service.dart';

/// A flight booking the customer actually made (a persisted Duffel order).
class FlightBooking {
  const FlightBooking({
    required this.id,
    required this.duffelOrderId,
    this.bookingReference,
    this.totalAmount,
    this.totalCurrency,
    this.origin,
    this.destination,
    this.departingAt,
    this.carrier,
    this.status = 'confirmed',
    this.createdAt,
    this.passengerName,
    this.flightNumber,
    this.arrivingAt,
    this.cabin,
    this.originCity,
    this.destinationCity,
    this.seat,
    this.refundAmount,
    this.refundCurrency,
    this.amountPaid,
    this.details,
  });

  final String id;
  final String duffelOrderId;
  final String? bookingReference;
  final String? totalAmount;
  final String? totalCurrency;
  final String? origin;
  final String? destination;
  final DateTime? departingAt;
  final String? carrier;
  final String status;
  final DateTime? createdAt;
  final String? passengerName;
  final String? flightNumber;
  final DateTime? arrivingAt;
  final String? cabin;
  final String? originCity;
  final String? destinationCity;
  final String? seat;
  final String? refundAmount;
  final String? refundCurrency;

  /// What the customer paid us (markup included); null for older rows.
  final String? amountPaid;

  /// The full manifest (passengers, legs, seats, price breakdown) captured at
  /// booking. Null for bookings made before this was stored.
  final FlightBookingDetails? details;

  /// The figure to show the customer: what they paid us (markup included) when
  /// known, otherwise the stored Duffel total (older rows).
  String? get displayAmount => amountPaid ?? totalAmount;

  bool get isCancelled => status == 'cancelled';
  bool get isPast =>
      !isCancelled && departingAt != null && departingAt!.isBefore(DateTime.now());
  bool get isUpcoming => !isCancelled && !isPast;

  factory FlightBooking.fromRow(Map<String, dynamic> r) => FlightBooking(
        id: r['id'] as String,
        duffelOrderId: r['duffel_order_id'] as String? ?? '',
        bookingReference: r['booking_reference'] as String?,
        totalAmount: r['total_amount']?.toString(),
        totalCurrency: r['total_currency'] as String?,
        origin: r['origin'] as String?,
        destination: r['destination'] as String?,
        departingAt: r['departing_at'] == null ? null : DateTime.tryParse(r['departing_at'].toString()),
        carrier: r['carrier'] as String?,
        status: r['status'] as String? ?? 'confirmed',
        createdAt: r['created_at'] == null ? null : DateTime.tryParse(r['created_at'].toString()),
        passengerName: r['passenger_name'] as String?,
        flightNumber: r['flight_number'] as String?,
        arrivingAt: r['arriving_at'] == null ? null : DateTime.tryParse(r['arriving_at'].toString()),
        cabin: r['cabin'] as String?,
        originCity: r['origin_city'] as String?,
        destinationCity: r['destination_city'] as String?,
        seat: r['seat'] as String?,
        refundAmount: r['refund_amount']?.toString(),
        refundCurrency: r['refund_currency'] as String?,
        amountPaid: r['amount_paid']?.toString(),
        details: FlightBookingDetails.tryFrom(r['details']),
      );
}

/// The booked order, flattened for the booking details screen. Parsed from
/// `flight_bookings.details` (JSONB). Null for older bookings without it.
class FlightBookingDetails {
  const FlightBookingDetails({
    this.baseAmount,
    this.taxAmount,
    this.totalAmount,
    this.currency,
    this.passengers = const [],
    this.slices = const [],
    this.seats = const [],
  });

  final String? baseAmount;
  final String? taxAmount;
  final String? totalAmount;
  final String? currency;
  final List<BookingPassenger> passengers;
  final List<BookingSlice> slices;
  final List<BookingSeat> seats;

  bool get hasPriceBreakdown => baseAmount != null && taxAmount != null;

  /// The seat a passenger holds on a segment, if any.
  String? seatFor(String passengerId, String? segmentId) {
    for (final s in seats) {
      if (s.passengerId == passengerId &&
          (segmentId == null || s.segmentId == null || s.segmentId == segmentId)) {
        return s.designator;
      }
    }
    return null;
  }

  /// Accepts the JSONB value Supabase returns (a Map), or null.
  static FlightBookingDetails? tryFrom(dynamic v) {
    if (v is! Map) return null;
    final j = Map<String, dynamic>.from(v);
    return FlightBookingDetails(
      baseAmount: j['base_amount']?.toString(),
      taxAmount: j['tax_amount']?.toString(),
      totalAmount: j['total_amount']?.toString(),
      currency: j['currency'] as String?,
      passengers: (j['passengers'] as List? ?? [])
          .whereType<Map>()
          .map((p) => BookingPassenger.fromJson(Map<String, dynamic>.from(p)))
          .toList(),
      slices: (j['slices'] as List? ?? [])
          .whereType<Map>()
          .map((s) => BookingSlice.fromJson(Map<String, dynamic>.from(s)))
          .toList(),
      seats: (j['seats'] as List? ?? [])
          .whereType<Map>()
          .map((s) => BookingSeat.fromJson(Map<String, dynamic>.from(s)))
          .toList(),
    );
  }
}

class BookingPassenger {
  const BookingPassenger({required this.id, this.givenName, this.familyName, this.bornOn});
  final String id;
  final String? givenName;
  final String? familyName;
  final String? bornOn;

  String get fullName => [givenName, familyName]
      .where((s) => (s ?? '').trim().isNotEmpty)
      .join(' ')
      .trim();

  factory BookingPassenger.fromJson(Map<String, dynamic> j) => BookingPassenger(
        id: (j['id'] ?? '').toString(),
        givenName: j['given_name'] as String?,
        familyName: j['family_name'] as String?,
        bornOn: j['born_on'] as String?,
      );
}

class BookingSlice {
  const BookingSlice({
    this.origin,
    this.originCity,
    this.destination,
    this.destinationCity,
    this.duration,
    this.fareBrand,
    this.segments = const [],
  });
  final String? origin;
  final String? originCity;
  final String? destination;
  final String? destinationCity;
  final String? duration;
  final String? fareBrand;
  final List<BookingSegment> segments;

  String get routeLabel => '${origin ?? '—'} → ${destination ?? '—'}';

  factory BookingSlice.fromJson(Map<String, dynamic> j) => BookingSlice(
        origin: j['origin'] as String?,
        originCity: j['origin_city'] as String?,
        destination: j['destination'] as String?,
        destinationCity: j['destination_city'] as String?,
        duration: j['duration'] as String?,
        fareBrand: j['fare_brand'] as String?,
        segments: (j['segments'] as List? ?? [])
            .whereType<Map>()
            .map((s) => BookingSegment.fromJson(Map<String, dynamic>.from(s)))
            .toList(),
      );
}

class BookingSegment {
  const BookingSegment({
    this.id,
    this.origin,
    this.destination,
    this.departingAt,
    this.arrivingAt,
    this.duration,
    this.carrier,
    this.flightNumber,
    this.aircraft,
    this.cabin,
    this.baggages = const [],
  });
  final String? id;
  final String? origin;
  final String? destination;
  final DateTime? departingAt;
  final DateTime? arrivingAt;
  final String? duration;
  final String? carrier;
  final String? flightNumber;
  final String? aircraft;
  final String? cabin;
  final List<BookingBaggage> baggages;

  factory BookingSegment.fromJson(Map<String, dynamic> j) => BookingSegment(
        id: j['id'] as String?,
        origin: j['origin'] as String?,
        destination: j['destination'] as String?,
        departingAt:
            j['departing_at'] == null ? null : DateTime.tryParse(j['departing_at'].toString()),
        arrivingAt:
            j['arriving_at'] == null ? null : DateTime.tryParse(j['arriving_at'].toString()),
        duration: j['duration'] as String?,
        carrier: j['carrier'] as String?,
        flightNumber: j['flight_number'] as String?,
        aircraft: j['aircraft'] as String?,
        cabin: j['cabin'] as String?,
        baggages: (j['baggages'] as List? ?? [])
            .whereType<Map>()
            .map((b) => BookingBaggage.fromJson(Map<String, dynamic>.from(b)))
            .toList(),
      );
}

class BookingBaggage {
  const BookingBaggage({required this.type, required this.quantity});
  final String type;
  final int quantity;

  String get label => switch (type) {
        'checked' => 'Checked bag',
        'carry_on' => 'Carry-on',
        _ => 'Baggage',
      };

  factory BookingBaggage.fromJson(Map<String, dynamic> j) => BookingBaggage(
        type: (j['type'] ?? '').toString(),
        quantity: (j['quantity'] as num?)?.toInt() ?? 0,
      );
}

class BookingSeat {
  const BookingSeat({this.passengerId, this.segmentId, this.designator});
  final String? passengerId;
  final String? segmentId;
  final String? designator;

  factory BookingSeat.fromJson(Map<String, dynamic> j) => BookingSeat(
        passengerId: j['passenger_id'] as String?,
        segmentId: j['segment_id'] as String?,
        designator: j['designator'] as String?,
      );
}

/// Reads and writes the customer's real flight bookings (`flight_bookings`).
class FlightBookingsService {
  FlightBookingsService([SupabaseClient? client])
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  /// Save a freshly-created Duffel order for the signed-in user. [passengerName]
  /// is the lead passenger (for the boarding pass); [cabin] the cabin class.
  Future<void> saveOrder(
    DuffelOrder order, {
    String? passengerName,
    String? cabin,
    String? seat,
    double? amountPaid,
    String? stripePaymentIntentId,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return; // booking requires auth; nothing to attach to.

    final slice = order.slices.isNotEmpty ? order.slices.first : null;
    final segs = slice?.segments ?? const [];
    final firstSeg = segs.isNotEmpty ? segs.first : null;
    final lastSeg = segs.isNotEmpty ? segs.last : null;

    await _client.from('flight_bookings').upsert({
      'user_id': userId,
      'duffel_order_id': order.id,
      'booking_reference': order.bookingReference,
      'total_amount': order.totalAmount == null ? null : double.tryParse(order.totalAmount!),
      // What the customer actually paid us (fare + add-ons, markup included).
      // total_amount above stays the Duffel net, so margin = amount_paid − net.
      if (amountPaid != null) 'amount_paid': amountPaid,
      if (stripePaymentIntentId != null)
        'stripe_payment_intent_id': stripePaymentIntentId,
      'total_currency': order.totalCurrency,
      'origin': slice?.origin?.iataCode,
      'destination': slice?.destination?.iataCode,
      'origin_city': slice?.origin?.cityName ?? slice?.origin?.name,
      'destination_city': slice?.destination?.cityName ?? slice?.destination?.name,
      'departing_at': firstSeg?.departingAt?.toIso8601String(),
      'arriving_at': lastSeg?.arrivingAt?.toIso8601String(),
      'carrier': firstSeg?.marketingCarrier?.name,
      'flight_number': _flightNo(firstSeg),
      'passenger_name': passengerName,
      'cabin': cabin,
      // Prefer an explicit seat; otherwise read it back off the booked order.
      'seat': seat ?? order.firstSeatDesignator,
      // The full manifest for the Arajet-style booking details view: every
      // passenger (name + DOB), every flight leg with times/fare/baggage, each
      // passenger's seat, and the fare/taxes/total breakdown.
      'details': _buildDetails(order),
      'status': 'confirmed',
    }, onConflict: 'duffel_order_id');
  }

  /// Flatten a booked [DuffelOrder] into the JSON we store in
  /// `flight_bookings.details` and render on the booking details screen.
  static Map<String, dynamic> _buildDetails(DuffelOrder order) {
    final seats = [
      for (final s in order.services)
        if (s.type == 'seat' && (s.designator ?? '').isNotEmpty)
          {
            'passenger_id':
                s.passengerIds.isNotEmpty ? s.passengerIds.first : null,
            'segment_id': s.segmentIds.isNotEmpty ? s.segmentIds.first : null,
            'designator': s.designator,
          },
    ];
    return {
      'base_amount': order.baseAmount,
      'tax_amount': order.taxAmount,
      'total_amount': order.totalAmount,
      'currency': order.totalCurrency,
      'passengers': [
        for (final p in order.passengers)
          {
            'id': p.id,
            'given_name': p.givenName,
            'family_name': p.familyName,
            'born_on': p.bornOn,
          },
      ],
      'slices': [
        for (final sl in order.slices)
          {
            'origin': sl.origin?.iataCode,
            'origin_city': sl.origin?.cityName ?? sl.origin?.name,
            'destination': sl.destination?.iataCode,
            'destination_city': sl.destination?.cityName ?? sl.destination?.name,
            'duration': sl.duration,
            'fare_brand': sl.fareBrandName,
            'segments': [
              for (final seg in sl.segments)
                {
                  'id': seg.id,
                  'origin': seg.origin?.iataCode,
                  'destination': seg.destination?.iataCode,
                  'departing_at': seg.departingAt?.toIso8601String(),
                  'arriving_at': seg.arrivingAt?.toIso8601String(),
                  'duration': seg.duration,
                  'carrier': seg.marketingCarrier?.name,
                  'flight_number': seg.flightLabel,
                  'aircraft': seg.aircraftName,
                  'cabin': seg.cabinMarketingName,
                  'baggages': [
                    for (final b in seg.baggages)
                      {'type': b.type, 'quantity': b.quantity},
                  ],
                },
            ],
          },
      ],
      'seats': seats,
    };
  }

  /// "GA 159" from a segment's carrier IATA + flight number, when both exist.
  static String? _flightNo(DuffelSegment? seg) {
    if (seg == null) return null;
    final code = seg.marketingCarrier?.iataCode;
    final num = seg.flightNumber;
    if (num == null || num.isEmpty) return null;
    return code == null || code.isEmpty ? num : '$code $num';
  }

  /// The signed-in user's bookings, newest first.
  Future<List<FlightBooking>> myBookings() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return [];
    final rows = await _client
        .from('flight_bookings')
        .select()
        .eq('user_id', userId)
        .order('created_at', ascending: false);
    return (rows as List)
        .map((r) => FlightBooking.fromRow(Map<String, dynamic>.from(r as Map)))
        .toList();
  }

  /// Live stream of the signed-in user's bookings (Supabase Realtime), newest
  /// first — so a cancellation shows up the instant the row changes. Empty
  /// stream when signed out.
  Stream<List<FlightBooking>> myBookingsStream() {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return Stream.value(const []);
    return _client
        .from('flight_bookings')
        .stream(primaryKey: ['id'])
        .eq('user_id', userId)
        .order('created_at', ascending: false)
        .map((rows) => rows
            .map((r) => FlightBooking.fromRow(Map<String, dynamic>.from(r)))
            .toList());
  }

  /// Reconcile saved bookings with Duffel: for each non-cancelled order, ask
  /// Duffel its real status and flip the row to cancelled if it was cancelled
  /// anywhere (the app, the Duffel dashboard, or the airline). Best-effort and
  /// quiet — a lookup that fails just leaves the row as-is. Realtime then pushes
  /// any change to open lists. Returns how many rows it flipped.
  Future<int> reconcileCancellations([DuffelService? duffel]) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return 0;
    final svc = duffel ?? DuffelService();
    List<FlightBooking> active;
    try {
      active = (await myBookings()).where((b) => !b.isCancelled).toList();
    } catch (_) {
      return 0;
    }
    var flipped = 0;
    for (final b in active) {
      if (b.duffelOrderId.isEmpty) continue;
      try {
        final status = await svc.orderStatus(b.duffelOrderId);
        if (status.isCancelled) {
          await markCancelled(b.duffelOrderId);
          flipped++;
        }
      } catch (_) {
        // Leave this one; try the rest.
      }
    }
    return flipped;
  }

  /// Refund the customer's card after a Duffel cancellation is confirmed. The
  /// `stripe-payment` function computes the real amount (Duffel net refund −
  /// cancellation fee, capped at what they paid) and updates the row's refund
  /// fields. Returns the amount refunded to the card, or null on failure /
  /// nothing to refund. Best-effort: the airline cancellation already stands.
  Future<double?> refundCancelledToCard({
    required String duffelOrderId,
    required double duffelRefund,
  }) async {
    try {
      final res = await _client.functions.invoke('stripe-payment', body: {
        'action': 'refund_flight',
        'duffel_order_id': duffelOrderId,
        'duffel_refund': duffelRefund,
      });
      final data = res.data;
      if (data is Map && data['success'] == true) {
        return (data['refund_amount'] as num?)?.toDouble() ?? 0;
      }
    } catch (_) {/* leave it; admin can refund manually */}
    return null;
  }

  /// Mark a booking cancelled after Duffel confirms the cancellation. Writes the
  /// refund quote too so the UI can show what was returned. Realtime then pushes
  /// the change to any open list.
  Future<void> markCancelled(
    String duffelOrderId, {
    double? refundAmount,
    String? refundCurrency,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;
    await _client
        .from('flight_bookings')
        .update({
          'status': 'cancelled',
          'cancelled_at': DateTime.now().toUtc().toIso8601String(),
          if (refundAmount != null) 'refund_amount': refundAmount,
          if (refundCurrency != null) 'refund_currency': refundCurrency,
        })
        .eq('duffel_order_id', duffelOrderId)
        .eq('user_id', userId);
  }
}
