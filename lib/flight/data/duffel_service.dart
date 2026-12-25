import 'package:supabase_flutter/supabase_flutter.dart';

/// Real flight data via Duffel, proxied through the `duffel` edge function.
///
/// The Duffel API key lives only in the edge function's secret
/// (`DUFFEL_API_KEY`) — never in the app. This service just invokes that
/// function and maps its trimmed JSON into typed models.
///
/// Flow:
///   1. [search] — create an offer request, get a list of [DuffelOffer]s and
///      the passenger ids Duffel assigned (needed at booking time).
///   2. [getOffer] — re-fetch the chosen offer so its price is current before
///      you take payment.
///   3. [createOrder] — book it. (Payment is Duffel `balance`; charge the
///      customer yourself first — see the booking flow.)
class DuffelService {
  DuffelService([SupabaseClient? client])
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<Map<String, dynamic>> _invoke(Map<String, dynamic> body) async {
    // Duffel rate-limits bursts (HTTP 429). Retry a few times with a growing
    // backoff so a transient limit heals itself instead of surfacing as an
    // error — important when several searches run close together.
    const maxAttempts = 4;
    for (var attempt = 1; ; attempt++) {
      try {
        final res = await _client.functions.invoke('duffel', body: body);
        final data = res.data;
        if (data is Map && data['error'] != null) {
          final msg = data['error'].toString();
          if (_isRateLimit(msg) && attempt < maxAttempts) {
            await Future<void>.delayed(_backoff(attempt));
            continue;
          }
          throw DuffelException(msg);
        }
        if (data is! Map) {
          throw const DuffelException('Unexpected response from flight service');
        }
        return Map<String, dynamic>.from(data);
      } catch (e) {
        if (e is DuffelException) rethrow;
        // A 429 from the edge function surfaces as a FunctionsHttpException
        // whose text carries the status/code.
        if (_isRateLimit(e.toString())) {
          if (attempt < maxAttempts) {
            await Future<void>.delayed(_backoff(attempt));
            continue;
          }
          throw const DuffelException(
              'The flight service is busy right now. Please try again in a moment.');
        }
        rethrow;
      }
    }
  }

  static bool _isRateLimit(String s) {
    final l = s.toLowerCase();
    return s.contains('429') ||
        l.contains('rate limit') ||
        l.contains('rate_limit') ||
        l.contains('too many requests');
  }

  /// 0.8s, 2s, 4.2s … — enough to clear a short Duffel rate window.
  static Duration _backoff(int attempt) =>
      Duration(milliseconds: 200 + 600 * attempt * attempt);

  /// Search for flights. [slices] is one entry per leg; pass a second slice for
  /// a return trip. [passengers] uses Duffel's shape: `{'type': 'adult'}` for
  /// adults, `{'age': 9}` for anyone under 18.
  Future<DuffelSearchResult> search({
    required List<DuffelSliceQuery> slices,
    required List<Map<String, dynamic>> passengers,
    String cabinClass = 'economy',
  }) async {
    final data = await _invoke({
      'action': 'search',
      'slices': slices.map((s) => s.toJson()).toList(),
      'passengers': passengers,
      'cabin_class': cabinClass,
    });
    final offers = (data['offers'] as List? ?? [])
        .map((o) => DuffelOffer.fromJson(Map<String, dynamic>.from(o as Map)))
        .toList();
    final pax = (data['passengers'] as List? ?? [])
        .map((p) => DuffelPassengerRef.fromJson(Map<String, dynamic>.from(p as Map)))
        .toList();
    return DuffelSearchResult(
      offerRequestId: data['offer_request_id'] as String? ?? '',
      offers: offers,
      passengers: pax,
    );
  }

  /// Live city/airport suggestions for the search pickers. Returns only
  /// bookable places (those with an IATA code), airports before cities.
  Future<List<DuffelPlace>> placeSuggestions(String query) async {
    if (query.trim().length < 2) return [];
    final data = await _invoke({'action': 'places', 'query': query});
    final places = (data['places'] as List? ?? [])
        .where((p) => p != null)
        .map((p) => DuffelPlace.fromJson(Map<String, dynamic>.from(p as Map)))
        .where((p) => p.iataCode.isNotEmpty)
        .toList();
    places.sort((a, b) {
      // Airports first, then cities.
      final at = a.type == 'airport' ? 0 : 1;
      final bt = b.type == 'airport' ? 0 : 1;
      return at.compareTo(bt);
    });
    return places;
  }

  /// Re-fetch a single offer to get its latest price before booking.
  Future<DuffelOffer> getOffer(String offerId) async {
    final data = await _invoke({'action': 'get_offer', 'offer_id': offerId});
    return DuffelOffer.fromJson(Map<String, dynamic>.from(data['offer'] as Map));
  }

  /// The seat map(s) for an offer — one per segment. Each carries the cabin
  /// layout and, on the seats that can be pre-booked, a service id + price.
  /// Many airlines return nothing here (seat assigned at check-in).
  Future<List<DuffelSeatMap>> seatMaps(String offerId) async {
    final data = await _invoke({'action': 'seat_maps', 'offer_id': offerId});
    return (data['seat_maps'] as List? ?? [])
        .where((m) => m != null)
        .map((m) => DuffelSeatMap.fromJson(Map<String, dynamic>.from(m as Map)))
        .toList();
  }

  /// Book [offerId]. [passengers] must each carry the `id` from [search]'s
  /// passenger refs, plus name/dob/contact. [amount]/[currency] must match the
  /// freshly-fetched offer.
  Future<DuffelOrder> createOrder({
    required String offerId,
    required List<Map<String, dynamic>> passengers,
    required String amount,
    required String currency,
    List<Map<String, dynamic>> services = const [],
  }) async {
    final data = await _invoke({
      'action': 'create_order',
      'selected_offers': [offerId],
      'passengers': passengers,
      'payments': [
        {'type': 'balance', 'currency': currency, 'amount': amount},
      ],
      if (services.isNotEmpty) 'services': services,
    });
    return DuffelOrder.fromJson(Map<String, dynamic>.from(data['order'] as Map));
  }

  /// The live status of an order — its `available_actions` and whether it has
  /// been cancelled (at Duffel, however that happened). Used to reconcile the
  /// app's saved bookings with reality.
  Future<DuffelOrderStatus> orderStatus(String orderId) async {
    final data = await _invoke({'action': 'get_order', 'order_id': orderId});
    final o = Map<String, dynamic>.from(data['order'] as Map);
    return DuffelOrderStatus(
      id: (o['id'] ?? '').toString(),
      availableActions: (o['available_actions'] as List? ?? [])
          .map((e) => e.toString())
          .toList(),
      cancelledAt: _date(o['cancelled_at']),
    );
  }

  /// Quote a cancellation: the refund amount/destination, before confirming.
  /// Nothing is cancelled yet. Re-quote if the quote expires.
  Future<DuffelCancellation> cancelQuote(String orderId) async {
    final data = await _invoke({'action': 'cancel_quote', 'order_id': orderId});
    final map = Map<String, dynamic>.from(data['cancellation'] as Map);
    // Fold our cancellation fee (returned alongside the quote) into the model.
    map['cancellation_fee'] = data['cancellation_fee'];
    return DuffelCancellation.fromJson(map);
  }

  /// Confirm a cancellation quote — this actually cancels the order and applies
  /// the refund. Must be the most recent quote or Duffel rejects it as stale.
  Future<DuffelCancellation> cancelConfirm(String cancellationId) async {
    final data = await _invoke(
        {'action': 'cancel_confirm', 'cancellation_id': cancellationId});
    return DuffelCancellation.fromJson(
        Map<String, dynamic>.from(data['cancellation'] as Map));
  }
}

/// An order's live status, for reconciling saved bookings against Duffel.
class DuffelOrderStatus {
  const DuffelOrderStatus({
    required this.id,
    this.availableActions = const [],
    this.cancelledAt,
  });
  final String id;
  final List<String> availableActions;
  final DateTime? cancelledAt;

  bool get isCancelled => cancelledAt != null;
  bool get canCancel => availableActions.contains('cancel');
}

/// A cancellation quote/confirmation. [confirmedAt] is null until confirmed.
class DuffelCancellation {
  const DuffelCancellation({
    required this.id,
    this.orderId,
    this.refundAmount,
    this.refundCurrency,
    this.refundTo,
    this.expiresAt,
    this.confirmedAt,
    this.cancellationFee = 0,
  });
  final String id;
  final String? orderId;
  final String? refundAmount;
  final String? refundCurrency;

  /// "original_form_of_payment" | "airline_credits" | "voucher" | …
  final String? refundTo;
  final DateTime? expiresAt;
  final DateTime? confirmedAt;

  /// HotBite's flat cancellation fee, kept out of the customer's card refund.
  final double cancellationFee;

  double get refundValue => double.tryParse(refundAmount ?? '') ?? 0;

  /// What the customer gets back on their card: the Duffel net refund minus our
  /// fee, never below zero. (Also capped at what they paid, server-side.)
  double get customerRefundValue =>
      (refundValue - cancellationFee).clamp(0, double.infinity).toDouble();

  bool get isConfirmed => confirmedAt != null;

  factory DuffelCancellation.fromJson(Map<String, dynamic> j) =>
      DuffelCancellation(
        id: (j['id'] ?? '').toString(),
        orderId: j['order_id'] as String?,
        refundAmount: j['refund_amount']?.toString(),
        refundCurrency: j['refund_currency']?.toString(),
        refundTo: j['refund_to'] as String?,
        expiresAt: _date(j['expires_at']),
        confirmedAt: _date(j['confirmed_at']),
        cancellationFee: (j['cancellation_fee'] as num?)?.toDouble() ?? 0,
      );
}

class DuffelException implements Exception {
  const DuffelException(this.message);
  final String message;
  @override
  String toString() => message;
}

// ── Query types ─────────────────────────────────────────────────────────────

class DuffelSliceQuery {
  const DuffelSliceQuery({
    required this.origin,
    required this.destination,
    required this.departureDate,
  });

  /// IATA code of an airport (e.g. `JFK`) or city (e.g. `NYC`).
  final String origin;
  final String destination;

  /// `YYYY-MM-DD`.
  final String departureDate;

  Map<String, dynamic> toJson() => {
        'origin': origin,
        'destination': destination,
        'departure_date': departureDate,
      };
}

// ── Response models ──────────────────────────────────────────────────────────

class DuffelSearchResult {
  const DuffelSearchResult({
    required this.offerRequestId,
    required this.offers,
    required this.passengers,
  });
  final String offerRequestId;
  final List<DuffelOffer> offers;
  final List<DuffelPassengerRef> passengers;
}

class DuffelPassengerRef {
  const DuffelPassengerRef({required this.id, this.type, this.age});
  final String id;
  final String? type;
  final int? age;
  factory DuffelPassengerRef.fromJson(Map<String, dynamic> j) =>
      DuffelPassengerRef(
        id: j['id'] as String,
        type: j['type'] as String?,
        age: (j['age'] as num?)?.toInt(),
      );
}

class DuffelOffer {
  const DuffelOffer({
    required this.id,
    required this.totalAmount,
    required this.totalCurrency,
    this.liveMode = false,
    this.taxAmount,
    this.baseAmount,
    this.expiresAt,
    this.owner,
    this.identityDocumentsRequired = false,
    this.slices = const [],
    this.baggageServices = const [],
    this.sellAmount,
  });

  final String id;

  /// False for test-mode offers (fake tickets). Controls whether a real card
  /// charge is required before booking.
  final bool liveMode;

  /// The real Duffel net fare — what we pay Duffel for the ticket.
  final String totalAmount;

  /// What the customer sees and pays (HotBite's fare markup applied by the
  /// `duffel` edge function). Null before the function was upgraded — callers
  /// use [sellAmountValue], which falls back to the net.
  final String? sellAmount;
  final String totalCurrency;
  final String? taxAmount;
  final String? baseAmount;
  final DateTime? expiresAt;
  final DuffelCarrier? owner;
  final bool identityDocumentsRequired;
  final List<DuffelSlice> slices;

  /// Bookable baggage add-ons (populated by get_offer).
  final List<DuffelBaggageService> baggageServices;

  double get totalAmountValue => double.tryParse(totalAmount) ?? 0;

  /// The customer-facing fare (markup applied); the net when no markup is set.
  double get sellAmountValue =>
      double.tryParse(sellAmount ?? '') ?? totalAmountValue;

  factory DuffelOffer.fromJson(Map<String, dynamic> j) => DuffelOffer(
        id: j['id'] as String,
        liveMode: j['live_mode'] == true,
        totalAmount: (j['total_amount'] ?? '0').toString(),
        sellAmount: j['sell_amount']?.toString(),
        totalCurrency: (j['total_currency'] ?? '').toString(),
        taxAmount: j['tax_amount']?.toString(),
        baseAmount: j['base_amount']?.toString(),
        expiresAt: _date(j['expires_at']),
        owner: j['owner'] == null
            ? null
            : DuffelCarrier.fromJson(Map<String, dynamic>.from(j['owner'] as Map)),
        identityDocumentsRequired:
            j['passenger_identity_documents_required'] == true,
        slices: (j['slices'] as List? ?? [])
            .where((s) => s != null)
            .map((s) => DuffelSlice.fromJson(Map<String, dynamic>.from(s as Map)))
            .toList(),
        baggageServices: (j['available_services'] as List? ?? [])
            .where((s) => s != null)
            .map((s) =>
                DuffelBaggageService.fromJson(Map<String, dynamic>.from(s as Map)))
            .toList(),
      );
}

/// A bookable baggage add-on from an offer's available services.
class DuffelBaggageService {
  const DuffelBaggageService({
    required this.id,
    this.totalAmount,
    this.totalCurrency,
    this.maximumQuantity = 1,
    this.baggageType,
    this.passengerIds = const [],
    this.segmentIds = const [],
    this.sellAmount,
  });
  final String id;

  /// The real Duffel net price — what Duffel bills for the bag.
  final String? totalAmount;

  /// What the customer pays (ancillary markup applied); null → use [sellValue].
  final String? sellAmount;
  final String? totalCurrency;
  final int maximumQuantity;

  /// "checked" | "carry_on".
  final String? baggageType;
  final List<String> passengerIds;
  final List<String> segmentIds;

  double get amountValue => double.tryParse(totalAmount ?? '') ?? 0;

  /// Customer-facing price (markup applied); the net when no markup is set.
  double get sellValue => double.tryParse(sellAmount ?? '') ?? amountValue;

  /// "Checked bag" / "Carry-on bag".
  String get label => switch (baggageType) {
        'checked' => 'Checked bag',
        'carry_on' => 'Carry-on bag',
        _ => 'Extra bag',
      };

  factory DuffelBaggageService.fromJson(Map<String, dynamic> j) =>
      DuffelBaggageService(
        id: (j['id'] ?? '').toString(),
        totalAmount: j['total_amount']?.toString(),
        sellAmount: j['sell_amount']?.toString(),
        totalCurrency: j['total_currency']?.toString(),
        maximumQuantity: (j['maximum_quantity'] as num?)?.toInt() ?? 1,
        baggageType: j['baggage_type'] as String?,
        passengerIds: (j['passenger_ids'] as List? ?? [])
            .map((e) => e.toString())
            .toList(),
        segmentIds: (j['segment_ids'] as List? ?? [])
            .map((e) => e.toString())
            .toList(),
      );
}

class DuffelSlice {
  const DuffelSlice({
    this.origin,
    this.destination,
    this.duration,
    this.fareBrandName,
    this.segments = const [],
  });
  final DuffelPlace? origin;
  final DuffelPlace? destination;

  /// ISO 8601 duration, e.g. `PT7H30M`.
  final String? duration;
  final String? fareBrandName;
  final List<DuffelSegment> segments;

  int get stops => segments.isEmpty ? 0 : segments.length - 1;

  /// The layover between segment [i] and segment [i+1] — the gap on the ground
  /// at the connecting airport. Null when the times aren't known.
  Duration? layoverAfter(int i) {
    if (i < 0 || i + 1 >= segments.length) return null;
    final arrive = segments[i].arrivingAt;
    final depart = segments[i + 1].departingAt;
    if (arrive == null || depart == null) return null;
    final d = depart.difference(arrive);
    return d.isNegative ? null : d;
  }

  factory DuffelSlice.fromJson(Map<String, dynamic> j) => DuffelSlice(
        origin: _place(j['origin']),
        destination: _place(j['destination']),
        duration: j['duration'] as String?,
        fareBrandName: j['fare_brand_name'] as String?,
        segments: (j['segments'] as List? ?? [])
            .where((s) => s != null)
            .map((s) => DuffelSegment.fromJson(Map<String, dynamic>.from(s as Map)))
            .toList(),
      );
}

class DuffelSegment {
  const DuffelSegment({
    this.id,
    this.origin,
    this.destination,
    this.departingAt,
    this.arrivingAt,
    this.duration,
    this.marketingCarrier,
    this.flightNumber,
    this.operatingCarrier,
    this.operatingFlightNumber,
    this.aircraftName,
    this.cabinClass,
    this.cabinMarketingName,
    this.baggages = const [],
  });
  final String? id;
  final DuffelPlace? origin;
  final DuffelPlace? destination;
  final DateTime? departingAt;
  final DateTime? arrivingAt;
  final String? duration;
  final DuffelCarrier? marketingCarrier;
  final String? flightNumber;

  /// The airline operating the aircraft, when it differs from the marketing
  /// carrier (a codeshare). Null when the same airline operates it.
  final DuffelCarrier? operatingCarrier;
  final String? operatingFlightNumber;
  final String? aircraftName;

  /// Duffel cabin class for this leg ("economy", "business", …).
  final String? cabinClass;

  /// The airline's marketed cabin name, e.g. "Economy Basic".
  final String? cabinMarketingName;

  /// Included baggage allowance for this leg.
  final List<DuffelBaggageAllowance> baggages;

  /// "CM 417" style display label for the marketing flight.
  String get flightLabel {
    final code = marketingCarrier?.iataCode ?? '';
    final num = flightNumber ?? '';
    return [code, num].where((s) => s.isNotEmpty).join(' ');
  }

  /// True when a different airline flies the metal (show "Operated by …").
  bool get isCodeshare {
    final op = operatingCarrier?.iataCode;
    final mk = marketingCarrier?.iataCode;
    return op != null && mk != null && op != mk;
  }

  factory DuffelSegment.fromJson(Map<String, dynamic> j) => DuffelSegment(
        id: j['id'] as String?,
        origin: _place(j['origin']),
        destination: _place(j['destination']),
        departingAt: _date(j['departing_at']),
        arrivingAt: _date(j['arriving_at']),
        duration: j['duration'] as String?,
        marketingCarrier: j['marketing_carrier'] == null
            ? null
            : DuffelCarrier.fromJson(
                Map<String, dynamic>.from(j['marketing_carrier'] as Map)),
        flightNumber: j['marketing_carrier_flight_number'] as String?,
        operatingCarrier: j['operating_carrier'] == null
            ? null
            : DuffelCarrier.fromJson(
                Map<String, dynamic>.from(j['operating_carrier'] as Map)),
        operatingFlightNumber: j['operating_carrier_flight_number'] as String?,
        aircraftName: j['aircraft'] == null
            ? null
            : (j['aircraft'] as Map)['name'] as String?,
        cabinClass: j['cabin_class'] as String?,
        cabinMarketingName: j['cabin_class_marketing_name'] as String?,
        baggages: (j['baggages'] as List? ?? [])
            .where((b) => b != null)
            .map((b) =>
                DuffelBaggageAllowance.fromJson(Map<String, dynamic>.from(b as Map)))
            .toList(),
      );
}

/// Included baggage on a segment: a type and how many pieces are free.
class DuffelBaggageAllowance {
  const DuffelBaggageAllowance({required this.type, required this.quantity});

  /// "checked" | "carry_on".
  final String type;
  final int quantity;

  /// "Carry-on" / "Checked bag" label.
  String get label => switch (type) {
        'checked' => 'Checked bag',
        'carry_on' => 'Carry-on bag',
        _ => 'Baggage',
      };

  factory DuffelBaggageAllowance.fromJson(Map<String, dynamic> j) =>
      DuffelBaggageAllowance(
        type: (j['type'] ?? '').toString(),
        quantity: (j['quantity'] as num?)?.toInt() ?? 0,
      );
}

class DuffelPlace {
  const DuffelPlace({
    required this.iataCode,
    this.name,
    this.cityName,
    this.type,
    this.countryCode,
  });
  final String iataCode;
  final String? name;
  final String? cityName;

  /// "airport" or "city" (set on place suggestions).
  final String? type;
  final String? countryCode;

  factory DuffelPlace.fromJson(Map<String, dynamic> j) => DuffelPlace(
        iataCode: (j['iata_code'] ?? '').toString(),
        name: j['name'] as String?,
        cityName: j['city_name'] as String?,
        type: j['type'] as String?,
        countryCode: j['country_code'] as String?,
      );
}

class DuffelCarrier {
  const DuffelCarrier({required this.name, this.iataCode, this.logoSymbolUrl});
  final String name;
  final String? iataCode;
  final String? logoSymbolUrl;
  factory DuffelCarrier.fromJson(Map<String, dynamic> j) => DuffelCarrier(
        name: (j['name'] ?? '').toString(),
        iataCode: j['iata_code'] as String?,
        logoSymbolUrl: j['logo_symbol_url'] as String?,
      );
}

class DuffelOrder {
  const DuffelOrder({
    required this.id,
    this.bookingReference,
    this.totalAmount,
    this.baseAmount,
    this.taxAmount,
    this.totalCurrency,
    this.createdAt,
    this.slices = const [],
    this.services = const [],
    this.passengers = const [],
  });
  final String id;
  final String? bookingReference;
  final String? totalAmount;

  /// The fare (before taxes) and the taxes/fees, for the price breakdown.
  final String? baseAmount;
  final String? taxAmount;
  final String? totalCurrency;
  final DateTime? createdAt;
  final List<DuffelSlice> slices;

  /// The full passenger manifest (name + date of birth).
  final List<DuffelOrderPassenger> passengers;

  /// Add-ons booked with the order (seats). Each seat carries its designator.
  final List<DuffelBookedService> services;

  /// The seat designator booked on the first segment, if any — what the
  /// boarding pass shows (e.g. "12A").
  String? get firstSeatDesignator {
    for (final s in services) {
      if (s.type == 'seat' && (s.designator ?? '').isNotEmpty) {
        return s.designator;
      }
    }
    return null;
  }

  factory DuffelOrder.fromJson(Map<String, dynamic> j) => DuffelOrder(
        id: j['id'] as String,
        bookingReference: j['booking_reference'] as String?,
        totalAmount: j['total_amount']?.toString(),
        baseAmount: j['base_amount']?.toString(),
        taxAmount: j['tax_amount']?.toString(),
        totalCurrency: j['total_currency']?.toString(),
        createdAt: _date(j['created_at']),
        slices: (j['slices'] as List? ?? [])
            .where((s) => s != null)
            .map((s) => DuffelSlice.fromJson(Map<String, dynamic>.from(s as Map)))
            .toList(),
        passengers: (j['passengers'] as List? ?? [])
            .where((p) => p != null)
            .map((p) =>
                DuffelOrderPassenger.fromJson(Map<String, dynamic>.from(p as Map)))
            .toList(),
        services: (j['services'] as List? ?? [])
            .where((s) => s != null)
            .map((s) =>
                DuffelBookedService.fromJson(Map<String, dynamic>.from(s as Map)))
            .toList(),
      );
}

/// A passenger on a booked order: their name and date of birth.
class DuffelOrderPassenger {
  const DuffelOrderPassenger({
    required this.id,
    this.givenName,
    this.familyName,
    this.bornOn,
  });
  final String id;
  final String? givenName;
  final String? familyName;

  /// `YYYY-MM-DD`.
  final String? bornOn;

  String get fullName =>
      [givenName, familyName].where((s) => (s ?? '').isNotEmpty).join(' ').trim();

  factory DuffelOrderPassenger.fromJson(Map<String, dynamic> j) =>
      DuffelOrderPassenger(
        id: (j['id'] ?? '').toString(),
        givenName: j['given_name'] as String?,
        familyName: j['family_name'] as String?,
        bornOn: j['born_on'] as String?,
      );
}

/// An add-on booked onto an order (a seat, a bag). For a seat, [designator] is
/// the seat number to print on the pass.
class DuffelBookedService {
  const DuffelBookedService({
    required this.id,
    this.type,
    this.designator,
    this.segmentIds = const [],
    this.passengerIds = const [],
  });
  final String id;
  final String? type;
  final String? designator;
  final List<String> segmentIds;
  final List<String> passengerIds;

  factory DuffelBookedService.fromJson(Map<String, dynamic> j) =>
      DuffelBookedService(
        id: (j['id'] ?? '').toString(),
        type: j['type'] as String?,
        designator: j['designator'] as String?,
        segmentIds: (j['segment_ids'] as List? ?? [])
            .map((e) => e.toString())
            .toList(),
        passengerIds: (j['passenger_ids'] as List? ?? [])
            .map((e) => e.toString())
            .toList(),
      );
}

// ── Seat maps ────────────────────────────────────────────────────────────────

/// A seat map for one segment of an offer.
class DuffelSeatMap {
  const DuffelSeatMap({
    required this.id,
    this.segmentId,
    this.sliceId,
    this.cabins = const [],
  });
  final String id;
  final String? segmentId;
  final String? sliceId;
  final List<DuffelCabin> cabins;

  factory DuffelSeatMap.fromJson(Map<String, dynamic> j) => DuffelSeatMap(
        id: (j['id'] ?? '').toString(),
        segmentId: j['segment_id'] as String?,
        sliceId: j['slice_id'] as String?,
        cabins: (j['cabins'] as List? ?? [])
            .where((c) => c != null)
            .map((c) => DuffelCabin.fromJson(Map<String, dynamic>.from(c as Map)))
            .toList(),
      );
}

class DuffelCabin {
  const DuffelCabin({this.deck, this.aisles, this.cabinClass, this.rows = const []});
  final int? deck;
  final int? aisles;
  final String? cabinClass;
  final List<DuffelSeatRow> rows;

  factory DuffelCabin.fromJson(Map<String, dynamic> j) => DuffelCabin(
        deck: (j['deck'] as num?)?.toInt(),
        aisles: (j['aisles'] as num?)?.toInt(),
        cabinClass: j['cabin_class'] as String?,
        rows: (j['rows'] as List? ?? [])
            .where((r) => r != null)
            .map((r) => DuffelSeatRow.fromJson(Map<String, dynamic>.from(r as Map)))
            .toList(),
      );
}

class DuffelSeatRow {
  const DuffelSeatRow({this.sections = const []});
  final List<DuffelSeatSection> sections;

  factory DuffelSeatRow.fromJson(Map<String, dynamic> j) => DuffelSeatRow(
        sections: (j['sections'] as List? ?? [])
            .where((s) => s != null)
            .map((s) =>
                DuffelSeatSection.fromJson(Map<String, dynamic>.from(s as Map)))
            .toList(),
      );
}

class DuffelSeatSection {
  const DuffelSeatSection({this.elements = const []});
  final List<DuffelSeatElement> elements;

  factory DuffelSeatSection.fromJson(Map<String, dynamic> j) => DuffelSeatSection(
        elements: (j['elements'] as List? ?? [])
            .where((e) => e != null)
            .map((e) =>
                DuffelSeatElement.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

/// One element in a seat-map row: a seat, an aisle gap, an exit row, lavatory…
class DuffelSeatElement {
  const DuffelSeatElement({
    required this.type,
    this.designator,
    this.name,
    this.services = const [],
  });

  /// "seat", "empty", "exit_row", "lavatory", "galley", "bassinet", "stairs"…
  final String type;
  final String? designator;
  final String? name;

  /// The bookable services for this seat (empty when it can't be pre-booked).
  final List<DuffelSeatService> services;

  bool get isSeat => type == 'seat';
  bool get isAvailable => isSeat && services.isNotEmpty;

  /// The cheapest bookable service for this seat, if any.
  DuffelSeatService? get cheapest {
    if (services.isEmpty) return null;
    final sorted = [...services]
      ..sort((a, b) => a.amountValue.compareTo(b.amountValue));
    return sorted.first;
  }

  factory DuffelSeatElement.fromJson(Map<String, dynamic> j) => DuffelSeatElement(
        type: (j['type'] ?? '').toString(),
        designator: j['designator'] as String?,
        name: j['name'] as String?,
        services: (j['available_services'] as List? ?? [])
            .where((s) => s != null)
            .map((s) =>
                DuffelSeatService.fromJson(Map<String, dynamic>.from(s as Map)))
            .toList(),
      );
}

/// A bookable seat service: its id (passed to create_order) and its price.
class DuffelSeatService {
  const DuffelSeatService({
    required this.id,
    this.passengerId,
    this.totalAmount,
    this.totalCurrency,
    this.sellAmount,
  });
  final String id;
  final String? passengerId;

  /// The real Duffel net price — what Duffel bills for the seat.
  final String? totalAmount;

  /// What the customer pays (ancillary markup applied); null → use [sellValue].
  final String? sellAmount;
  final String? totalCurrency;

  double get amountValue => double.tryParse(totalAmount ?? '') ?? 0;

  /// Customer-facing price (markup applied); the net when no markup is set.
  double get sellValue => double.tryParse(sellAmount ?? '') ?? amountValue;

  factory DuffelSeatService.fromJson(Map<String, dynamic> j) => DuffelSeatService(
        id: (j['id'] ?? '').toString(),
        passengerId: j['passenger_id'] as String?,
        totalAmount: j['total_amount']?.toString(),
        sellAmount: j['sell_amount']?.toString(),
        totalCurrency: j['total_currency']?.toString(),
      );
}

// ── helpers ─────────────────────────────────────────────────────────────────

DuffelPlace? _place(dynamic v) => v == null
    ? null
    : DuffelPlace.fromJson(Map<String, dynamic>.from(v as Map));

DateTime? _date(dynamic v) =>
    v == null ? null : DateTime.tryParse(v.toString());
