import 'package:supabase_flutter/supabase_flutter.dart';

import 'duffel_service.dart' show DuffelException;

/// Duffel Cars (rental), proxied through the `duffel` edge function
/// (`cars_*` actions). Flow: search → quote → book. Prices carry a
/// `sellAmount` (customer, markup applied) and `totalAmount` (Duffel net).
class CarsService {
  CarsService([SupabaseClient? client])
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
          throw const DuffelException('Unexpected response from cars service');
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
    return s.contains('429') || l.contains('rate limit') || l.contains('too many requests');
  }

  static Duration _backoff(int attempt) =>
      Duration(milliseconds: 200 + 600 * attempt * attempt);

  Future<List<CarRate>> search({
    required double latitude,
    required double longitude,
    required DateTime pickup,
    required DateTime dropoff,
    required int driverAge,
    String residenceCountryCode = 'JM',
    double radius = 8,
  }) async {
    final data = await _invoke({
      'action': 'cars_search',
      'latitude': latitude,
      'longitude': longitude,
      'radius': radius,
      'pickup_date': _date(pickup),
      'pickup_time': _time(pickup),
      'dropoff_date': _date(dropoff),
      'dropoff_time': _time(dropoff),
      'driver_age': driverAge,
      'residence_country_code': residenceCountryCode,
    });
    return (data['rates'] as List? ?? [])
        .whereType<Map>()
        .map((m) => CarRate.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }

  Future<CarQuote> quote(String rateId) async {
    final data = await _invoke({'action': 'cars_quote', 'rate_id': rateId});
    final m = data['quote'];
    if (m is! Map) throw const DuffelException('No quote returned');
    return CarQuote.fromJson(Map<String, dynamic>.from(m));
  }

  Future<CarBooking> book({
    required String quoteId,
    required String givenName,
    required String familyName,
    required String email,
    required String phoneNumber,
    String? dateOfBirth,
  }) async {
    final data = await _invoke({
      'action': 'cars_book',
      'quote_id': quoteId,
      'driver': [
        {
          'given_name': givenName,
          'family_name': familyName,
          'email': email,
          'phone_number': phoneNumber,
          if (dateOfBirth != null && dateOfBirth.isNotEmpty) 'date_of_birth': dateOfBirth,
        }
      ],
    });
    final m = data['booking'];
    if (m is! Map) throw const DuffelException('Booking failed');
    return CarBooking.fromJson(Map<String, dynamic>.from(m));
  }

  /// Persist a confirmed booking (best-effort).
  Future<void> saveBooking(
    CarBooking b, {
    String? driverName,
    double? amountPaid,
    String? stripePaymentIntentId,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return;
    await _client.from('car_bookings').upsert({
      'user_id': userId,
      'duffel_booking_id': b.id,
      'reference': b.reference,
      'status': b.status,
      'vehicle_name': b.vehicle?.name,
      'vehicle_image_url': b.vehicle?.imageUrl,
      'payment_type': b.paymentType,
      'pickup_location': b.pickupLocation?.name,
      'dropoff_location': b.dropoffLocation?.name,
      'pickup_date': b.pickupDate,
      'pickup_time': b.pickupTime,
      'dropoff_date': b.dropoffDate,
      'dropoff_time': b.dropoffTime,
      'driver_name': driverName ?? b.driverName,
      'total_amount': b.totalAmount == null ? null : double.tryParse(b.totalAmount!),
      'total_currency': b.currency,
      if (amountPaid != null) 'amount_paid': amountPaid,
      if (stripePaymentIntentId != null) 'stripe_payment_intent_id': stripePaymentIntentId,
    }, onConflict: 'duffel_booking_id');
  }

  static String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  static String _time(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

// ── Models ──────────────────────────────────────────────────────────────────

class CarVehicle {
  const CarVehicle({
    required this.name,
    this.category,
    this.imageUrl,
    this.transmission,
    this.fuelType,
    this.airConditioning,
    this.passengerCapacity,
    this.bagCapacity,
    this.doorCount,
  });
  final String name;
  final String? category;
  final String? imageUrl;
  final String? transmission;
  final String? fuelType;
  final bool? airConditioning;
  final int? passengerCapacity;
  final int? bagCapacity;
  final int? doorCount;

  factory CarVehicle.fromJson(Map<String, dynamic> j) => CarVehicle(
        name: (j['name'] ?? 'Vehicle').toString(),
        category: j['category'] as String?,
        imageUrl: j['image_url'] as String?,
        transmission: j['transmission'] as String?,
        fuelType: j['fuel_type'] as String?,
        airConditioning: j['air_conditioning'] as bool?,
        passengerCapacity: (j['passenger_capacity'] as num?)?.toInt(),
        bagCapacity: (j['bag_capacity'] as num?)?.toInt(),
        doorCount: (j['door_count'] as num?)?.toInt(),
      );
}

class CarLocation {
  const CarLocation({this.name, this.address, this.phoneNumber});
  final String? name;
  final String? address;
  final String? phoneNumber;

  factory CarLocation.fromJson(Map<String, dynamic> j) => CarLocation(
        name: j['name'] as String?,
        address: j['address'] as String?,
        phoneNumber: j['phone_number'] as String?,
      );
  static CarLocation? tryFrom(dynamic v) =>
      v is Map ? CarLocation.fromJson(Map<String, dynamic>.from(v)) : null;
}

String carPaymentLabel(String? t) => switch (t) {
      'prepaid' => 'Pay now',
      'guarantee' => 'Card to reserve · pay at counter',
      _ => 'Pay at counter',
    };

class CarRate {
  const CarRate({
    required this.id,
    this.liveMode = false,
    this.totalAmount,
    this.sellAmount,
    this.currency,
    this.paymentType,
    this.supplierName,
    this.vehicle,
    this.pickupLocation,
    this.dropoffLocation,
  });
  final String id;
  final bool liveMode;
  final String? totalAmount;
  final String? sellAmount;
  final String? currency;
  final String? paymentType;
  final String? supplierName;
  final CarVehicle? vehicle;
  final CarLocation? pickupLocation;
  final CarLocation? dropoffLocation;

  String? get displayAmount => sellAmount ?? totalAmount;
  bool get isPrepaid => paymentType == 'prepaid';

  factory CarRate.fromJson(Map<String, dynamic> j) => CarRate(
        id: (j['id'] ?? '').toString(),
        liveMode: j['live_mode'] == true,
        totalAmount: j['total_amount']?.toString(),
        sellAmount: j['sell_amount']?.toString(),
        currency: j['total_currency'] as String?,
        paymentType: j['payment_type'] as String?,
        supplierName: j['supplier_name'] as String?,
        vehicle: j['vehicle'] is Map ? CarVehicle.fromJson(Map<String, dynamic>.from(j['vehicle'])) : null,
        pickupLocation: CarLocation.tryFrom(j['pickup_location']),
        dropoffLocation: CarLocation.tryFrom(j['dropoff_location']),
      );
}

class CarQuote {
  const CarQuote({
    required this.id,
    this.liveMode = false,
    this.totalAmount,
    this.sellAmount,
    this.currency,
    this.paymentType,
    this.pickupDate,
    this.pickupTime,
    this.dropoffDate,
    this.dropoffTime,
    this.vehicle,
    this.pickupLocation,
    this.dropoffLocation,
  });
  final String id;
  final bool liveMode;
  final String? totalAmount;
  final String? sellAmount;
  final String? currency;
  final String? paymentType;
  final String? pickupDate;
  final String? pickupTime;
  final String? dropoffDate;
  final String? dropoffTime;
  final CarVehicle? vehicle;
  final CarLocation? pickupLocation;
  final CarLocation? dropoffLocation;

  String? get displayAmount => sellAmount ?? totalAmount;
  bool get isPrepaid => paymentType == 'prepaid';

  factory CarQuote.fromJson(Map<String, dynamic> j) => CarQuote(
        id: (j['id'] ?? '').toString(),
        liveMode: j['live_mode'] == true,
        totalAmount: j['total_amount']?.toString(),
        sellAmount: j['sell_amount']?.toString(),
        currency: j['total_currency'] as String?,
        paymentType: j['payment_type'] as String?,
        pickupDate: j['pickup_date'] as String?,
        pickupTime: j['pickup_time'] as String?,
        dropoffDate: j['dropoff_date'] as String?,
        dropoffTime: j['dropoff_time'] as String?,
        vehicle: j['vehicle'] is Map ? CarVehicle.fromJson(Map<String, dynamic>.from(j['vehicle'])) : null,
        pickupLocation: CarLocation.tryFrom(j['pickup_location']),
        dropoffLocation: CarLocation.tryFrom(j['dropoff_location']),
      );
}

class CarBooking {
  const CarBooking({
    required this.id,
    this.reference,
    this.status = 'confirmed',
    this.confirmedAt,
    this.totalAmount,
    this.sellAmount,
    this.currency,
    this.paymentType,
    this.pickupDate,
    this.pickupTime,
    this.dropoffDate,
    this.dropoffTime,
    this.driverName,
    this.vehicle,
    this.pickupLocation,
    this.dropoffLocation,
  });
  final String id;
  final String? reference;
  final String status;
  final String? confirmedAt;
  final String? totalAmount;
  final String? sellAmount;
  final String? currency;
  final String? paymentType;
  final String? pickupDate;
  final String? pickupTime;
  final String? dropoffDate;
  final String? dropoffTime;
  final String? driverName;
  final CarVehicle? vehicle;
  final CarLocation? pickupLocation;
  final CarLocation? dropoffLocation;

  factory CarBooking.fromJson(Map<String, dynamic> j) => CarBooking(
        id: (j['id'] ?? '').toString(),
        reference: j['reference'] as String?,
        status: (j['status'] ?? 'confirmed').toString(),
        confirmedAt: j['confirmed_at'] as String?,
        totalAmount: j['total_amount']?.toString(),
        sellAmount: j['sell_amount']?.toString(),
        currency: j['total_currency'] as String?,
        paymentType: j['payment_type'] as String?,
        pickupDate: j['pickup_date'] as String?,
        pickupTime: j['pickup_time'] as String?,
        dropoffDate: j['dropoff_date'] as String?,
        dropoffTime: j['dropoff_time'] as String?,
        driverName: j['driver_name'] as String?,
        vehicle: j['vehicle'] is Map ? CarVehicle.fromJson(Map<String, dynamic>.from(j['vehicle'])) : null,
        pickupLocation: CarLocation.tryFrom(j['pickup_location']),
        dropoffLocation: CarLocation.tryFrom(j['dropoff_location']),
      );
}
