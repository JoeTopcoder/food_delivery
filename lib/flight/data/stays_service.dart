import 'package:supabase_flutter/supabase_flutter.dart';

import 'duffel_service.dart' show DuffelException;

/// Real accommodation data via Duffel Stays, proxied through the same `duffel`
/// edge function (new `stays_*` actions). The Duffel key stays server-side.
///
/// Flow mirrors Duffel's four steps:
///   1. [suggest]  — place search for the destination field (→ coordinates)
///   2. [search]   — accommodation around coordinates for the dates/guests
///   3. [rates]    — all rooms + rates for one chosen result
///   4. [quote]    — re-price + confirm a rate before charging
///   5. [book]     — finalise the booking from a quote
///
/// Prices carry a `sellAmount` (what the customer pays, markup applied) and a
/// `totalAmount` (the Duffel net), exactly like flights.
class StaysService {
  StaysService([SupabaseClient? client])
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  Future<Map<String, dynamic>> _invoke(Map<String, dynamic> body) async {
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
          throw const DuffelException('Unexpected response from stays service');
        }
        return Map<String, dynamic>.from(data);
      } catch (e) {
        if (e is DuffelException) rethrow;
        if (_isRateLimit(e.toString()) && attempt < maxAttempts) {
          await Future<void>.delayed(_backoff(attempt));
          continue;
        }
        rethrow;
      }
    }
  }

  static bool _isRateLimit(String s) {
    final l = s.toLowerCase();
    return s.contains('429') ||
        l.contains('rate limit') ||
        l.contains('too many requests');
  }

  static Duration _backoff(int attempt) =>
      Duration(milliseconds: 200 + 600 * attempt * attempt);

  /// Destination suggestions (cities, areas, properties) for the search field.
  Future<List<StaySuggestion>> suggest(String query) async {
    if (query.trim().length < 2) return const [];
    final data = await _invoke({'action': 'stays_suggestions', 'query': query});
    final list = (data['suggestions'] as List? ?? []);
    return list
        .whereType<Map>()
        .map((m) => StaySuggestion.fromJson(Map<String, dynamic>.from(m)))
        .where((s) => s.latitude != null && s.longitude != null)
        .toList();
  }

  /// Available accommodation around [latitude]/[longitude].
  Future<List<StayResult>> search({
    required double latitude,
    required double longitude,
    required DateTime checkIn,
    required DateTime checkOut,
    int rooms = 1,
    int adults = 2,
    double radius = 8,
  }) async {
    final data = await _invoke({
      'action': 'stays_search',
      'latitude': latitude,
      'longitude': longitude,
      'radius': radius,
      'rooms': rooms,
      'check_in_date': _date(checkIn),
      'check_out_date': _date(checkOut),
      'guests': [for (var i = 0; i < adults; i++) {'type': 'adult'}],
    });
    final list = (data['results'] as List? ?? []);
    return list
        .whereType<Map>()
        .map((m) => StayResult.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }

  /// All rooms + rates for a chosen search result.
  Future<StayResult> rates(String searchResultId) async {
    final data = await _invoke({
      'action': 'stays_rates',
      'search_result_id': searchResultId,
    });
    final m = data['result'];
    if (m is! Map) throw const DuffelException('No rates returned');
    return StayResult.fromJson(Map<String, dynamic>.from(m));
  }

  /// Quote a rate (re-prices and confirms availability).
  Future<StayQuote> quote(String rateId) async {
    final data = await _invoke({'action': 'stays_quote', 'rate_id': rateId});
    final m = data['quote'];
    if (m is! Map) throw const DuffelException('No quote returned');
    return StayQuote.fromJson(Map<String, dynamic>.from(m));
  }

  /// Book a quote.
  Future<StayBooking> book({
    required String quoteId,
    required List<StayGuest> guests,
    required String email,
    required String phoneNumber,
    String? specialRequests,
  }) async {
    final data = await _invoke({
      'action': 'stays_book',
      'quote_id': quoteId,
      'email': email,
      'phone_number': phoneNumber,
      'guests': [for (final g in guests) g.toJson()],
      if (specialRequests != null && specialRequests.trim().isNotEmpty)
        'accommodation_special_requests': specialRequests.trim(),
    });
    final m = data['booking'];
    if (m is! Map) throw const DuffelException('Booking failed');
    return StayBooking.fromJson(Map<String, dynamic>.from(m));
  }

  /// Persist a confirmed booking for the signed-in user (best-effort — a save
  /// hiccup must never hide a booking that already went through at Duffel).
  Future<void> saveBooking(
    StayBooking b, {
    String? guestName,
    double? amountPaid,
    String? stripePaymentIntentId,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;
    await _client.from('stay_bookings').upsert({
      'user_id': userId,
      'duffel_booking_id': b.id,
      'reference': b.reference,
      'status': b.status,
      'accommodation_name': b.accommodationName,
      'address': b.address,
      'city': b.city,
      'photo_url': b.photo,
      'check_in_date': b.checkInDate,
      'check_out_date': b.checkOutDate,
      'rooms': b.rooms,
      'guest_name': guestName,
      'total_amount': b.totalAmount == null ? null : double.tryParse(b.totalAmount!),
      'total_currency': b.currency,
      if (amountPaid != null) 'amount_paid': amountPaid,
      if (stripePaymentIntentId != null)
        'stripe_payment_intent_id': stripePaymentIntentId,
      'key_collection': b.keyCollection,
    }, onConflict: 'duffel_booking_id');
  }

  static String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

// ── Models ──────────────────────────────────────────────────────────────────

class StaySuggestion {
  const StaySuggestion({
    required this.name,
    this.type,
    this.latitude,
    this.longitude,
    this.cityName,
    this.countryCode,
  });

  final String name;
  final String? type;
  final double? latitude;
  final double? longitude;
  final String? cityName;
  final String? countryCode;

  String get subtitle => [cityName, countryCode]
      .where((s) => (s ?? '').trim().isNotEmpty)
      .join(', ');

  factory StaySuggestion.fromJson(Map<String, dynamic> j) => StaySuggestion(
        name: (j['name'] ?? '').toString(),
        type: j['type'] as String?,
        latitude: (j['latitude'] as num?)?.toDouble(),
        longitude: (j['longitude'] as num?)?.toDouble(),
        cityName: j['city_name'] as String?,
        countryCode: j['country_code'] as String?,
      );
}

class StayResult {
  const StayResult({
    required this.id,
    required this.accommodation,
    this.checkInDate,
    this.checkOutDate,
    this.rooms,
    this.cheapestTotalAmount,
    this.cheapestSellAmount,
    this.currency,
  });

  final String id; // search_result_id
  final StayAccommodation accommodation;
  final String? checkInDate;
  final String? checkOutDate;
  final int? rooms;
  final String? cheapestTotalAmount;
  final String? cheapestSellAmount;
  final String? currency;

  /// What the customer pays (markup applied) when known, else the net.
  String? get displayFrom => cheapestSellAmount ?? cheapestTotalAmount;

  factory StayResult.fromJson(Map<String, dynamic> j) => StayResult(
        id: (j['id'] ?? '').toString(),
        checkInDate: j['check_in_date'] as String?,
        checkOutDate: j['check_out_date'] as String?,
        rooms: (j['rooms'] as num?)?.toInt(),
        cheapestTotalAmount: j['cheapest_rate_total_amount']?.toString(),
        cheapestSellAmount: j['cheapest_rate_sell_amount']?.toString(),
        currency: j['cheapest_rate_currency'] as String?,
        accommodation: StayAccommodation.fromJson(
            Map<String, dynamic>.from(j['accommodation'] as Map? ?? {})),
      );
}

class StayAccommodation {
  const StayAccommodation({
    required this.name,
    this.rating,
    this.reviewScore,
    this.photos = const [],
    this.description,
    this.address,
    this.city,
    this.amenities = const [],
    this.checkInInformation,
    this.rooms = const [],
  });

  final String name;
  final num? rating; // star rating
  final num? reviewScore;
  final List<String> photos;
  final String? description;
  final String? address;
  final String? city;
  final List<String> amenities;
  final String? checkInInformation;
  final List<StayRoom> rooms;

  factory StayAccommodation.fromJson(Map<String, dynamic> j) {
    final loc = Map<String, dynamic>.from(j['location'] as Map? ?? {});
    return StayAccommodation(
      name: (j['name'] ?? 'Hotel').toString(),
      rating: j['rating'] as num?,
      reviewScore: j['review_score'] as num?,
      photos: (j['photos'] as List? ?? []).map((e) => e.toString()).toList(),
      description: j['description'] as String?,
      address: loc['address'] as String?,
      city: loc['city'] as String?,
      amenities: (j['amenities'] as List? ?? []).map((e) => e.toString()).toList(),
      checkInInformation: j['check_in_information']?.toString(),
      rooms: (j['rooms'] as List? ?? [])
          .whereType<Map>()
          .map((m) => StayRoom.fromJson(Map<String, dynamic>.from(m)))
          .toList(),
    );
  }
}

class StayRoom {
  const StayRoom({required this.name, this.rates = const []});
  final String name;
  final List<StayRate> rates;

  factory StayRoom.fromJson(Map<String, dynamic> j) => StayRoom(
        name: (j['name'] ?? 'Room').toString(),
        rates: (j['rates'] as List? ?? [])
            .whereType<Map>()
            .map((m) => StayRate.fromJson(Map<String, dynamic>.from(m)))
            .toList(),
      );
}

class StayRate {
  const StayRate({
    required this.id,
    this.totalAmount,
    this.sellAmount,
    this.currency,
    this.boardType,
    this.refundable = false,
  });

  final String id; // rate_id
  final String? totalAmount;
  final String? sellAmount;
  final String? currency;
  final String? boardType;
  final bool refundable;

  String? get displayAmount => sellAmount ?? totalAmount;

  String get boardLabel => switch (boardType) {
        'room_only' => 'Room only',
        'breakfast' => 'Breakfast included',
        'half_board' => 'Half board',
        'full_board' => 'Full board',
        'all_inclusive' => 'All inclusive',
        _ => 'Room only',
      };

  factory StayRate.fromJson(Map<String, dynamic> j) {
    final timeline = (j['cancellation_timeline'] as List? ?? []);
    // Refundable if any timeline entry returns a non-zero refund.
    final refundable = timeline.whereType<Map>().any((c) {
      final r = double.tryParse((c['refund_amount'] ?? '0').toString()) ?? 0;
      return r > 0;
    });
    return StayRate(
      id: (j['id'] ?? '').toString(),
      totalAmount: j['total_amount']?.toString(),
      sellAmount: j['sell_amount']?.toString(),
      currency: j['total_currency'] as String?,
      boardType: j['board_type'] as String?,
      refundable: refundable,
    );
  }
}

class StayQuote {
  const StayQuote({
    required this.id,
    this.liveMode = false,
    this.totalAmount,
    this.sellAmount,
    this.currency,
    this.checkInDate,
    this.checkOutDate,
    this.boardType,
    this.accommodationName,
  });

  final String id; // quote_id
  final bool liveMode;
  final String? totalAmount;
  final String? sellAmount;
  final String? currency;
  final String? checkInDate;
  final String? checkOutDate;
  final String? boardType;
  final String? accommodationName;

  String? get displayAmount => sellAmount ?? totalAmount;

  factory StayQuote.fromJson(Map<String, dynamic> j) => StayQuote(
        id: (j['id'] ?? '').toString(),
        liveMode: j['live_mode'] == true,
        totalAmount: j['total_amount']?.toString(),
        sellAmount: j['sell_amount']?.toString(),
        currency: j['total_currency'] as String?,
        checkInDate: j['check_in_date'] as String?,
        checkOutDate: j['check_out_date'] as String?,
        boardType: j['board_type'] as String?,
        accommodationName: j['accommodation_name'] as String?,
      );
}

class StayGuest {
  const StayGuest({required this.givenName, required this.familyName, this.bornOn});
  final String givenName;
  final String familyName;
  final String? bornOn; // YYYY-MM-DD

  Map<String, dynamic> toJson() => {
        'given_name': givenName,
        'family_name': familyName,
        if (bornOn != null && bornOn!.isNotEmpty) 'born_on': bornOn,
      };
}

class StayBooking {
  const StayBooking({
    required this.id,
    this.reference,
    this.status = 'confirmed',
    this.totalAmount,
    this.sellAmount,
    this.currency,
    this.checkInDate,
    this.checkOutDate,
    this.rooms,
    this.accommodationName,
    this.address,
    this.city,
    this.photo,
    this.keyCollection,
  });

  final String id;
  final String? reference;
  final String status;
  final String? totalAmount;
  final String? sellAmount;
  final String? currency;
  final String? checkInDate;
  final String? checkOutDate;
  final int? rooms;
  final String? accommodationName;
  final String? address;
  final String? city;
  final String? photo;
  final String? keyCollection;

  factory StayBooking.fromJson(Map<String, dynamic> j) {
    final acc = Map<String, dynamic>.from(j['accommodation'] as Map? ?? {});
    return StayBooking(
      id: (j['id'] ?? '').toString(),
      reference: j['reference'] as String?,
      status: (j['status'] ?? 'confirmed').toString(),
      totalAmount: j['total_amount']?.toString(),
      sellAmount: j['sell_amount']?.toString(),
      currency: j['total_currency'] as String?,
      checkInDate: j['check_in_date'] as String?,
      checkOutDate: j['check_out_date'] as String?,
      rooms: (j['rooms'] as num?)?.toInt(),
      accommodationName: acc['name'] as String?,
      address: acc['address'] as String?,
      city: acc['city'] as String?,
      photo: acc['photo'] as String?,
      keyCollection: (j['key_collection'] is Map)
          ? (j['key_collection']['instructions'] as String?)
          : null,
    );
  }
}
