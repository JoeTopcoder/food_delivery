import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/models.dart';

/// Reads and writes the signed-in user's saved travellers to the
/// `flight_travellers` table (own-row RLS). The booking flow reuses these to
/// fill passenger forms, so a traveller saved once is offered on every trip.
///
/// All calls are best-effort: signed out, or a failed call, leaves the
/// in-memory list untouched rather than throwing into the UI.
class FlightTravellersService {
  FlightTravellersService._();
  static final FlightTravellersService instance = FlightTravellersService._();

  SupabaseClient get _db => Supabase.instance.client;
  String? get _uid => _db.auth.currentUser?.id;

  static const String _table = 'flight_travellers';

  /// Every saved traveller for the current user, account holder first.
  Future<List<Traveller>> load() async {
    final String? uid = _uid;
    if (uid == null) return const [];
    try {
      final List<dynamic> rows = await _db
          .from(_table)
          .select()
          .eq('user_id', uid)
          .order('is_account_holder', ascending: false)
          .order('updated_at', ascending: true);
      return rows
          .map((r) => _fromJson(r as Map<String, dynamic>))
          .toList(growable: false);
    } catch (_) {
      return const [];
    }
  }

  /// Inserts or updates one traveller (keyed by user + its stable id).
  Future<bool> save(Traveller t) async {
    final String? uid = _uid;
    if (uid == null) return false;
    try {
      await _db.from(_table).upsert({
        'user_id': uid,
        'traveller_id': t.id,
        'title': t.title,
        'first_name': t.firstName,
        'last_name': t.lastName,
        'traveller_type': t.type.name,
        'date_of_birth': _date(t.dateOfBirth),
        'nationality': t.nationality,
        'passport_number': t.passportNumber,
        'passport_expiry': _date(t.passportExpiry),
        'is_account_holder': t.isAccountHolder,
      }, onConflict: 'user_id,traveller_id');
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Removes a saved traveller by its stable id. The account holder is never
  /// deletable and is filtered out before this is called.
  Future<bool> remove(String travellerId) async {
    final String? uid = _uid;
    if (uid == null) return false;
    try {
      await _db
          .from(_table)
          .delete()
          .eq('user_id', uid)
          .eq('traveller_id', travellerId);
      return true;
    } catch (_) {
      return false;
    }
  }

  static String? _date(DateTime? d) =>
      d?.toUtc().toIso8601String().split('T').first;

  static DateTime? _parseDate(dynamic v) {
    if (v == null) return null;
    return DateTime.tryParse(v.toString());
  }

  static Traveller _fromJson(Map<String, dynamic> j) {
    return Traveller(
      id: (j['traveller_id'] ?? '').toString(),
      title: (j['title'] ?? 'Mr').toString(),
      firstName: (j['first_name'] ?? '').toString(),
      lastName: (j['last_name'] ?? '').toString(),
      type: _type(j['traveller_type']),
      dateOfBirth: _parseDate(j['date_of_birth']),
      nationality: (j['nationality'] ?? 'Indonesia').toString(),
      passportNumber: ((j['passport_number'] as String?)?.trim().isNotEmpty ??
              false)
          ? j['passport_number'] as String
          : null,
      passportExpiry: _parseDate(j['passport_expiry']),
      isAccountHolder: j['is_account_holder'] == true,
    );
  }

  static TravellerType _type(dynamic raw) {
    final String name = (raw ?? '').toString();
    for (final TravellerType t in TravellerType.values) {
      if (t.name == name) return t;
    }
    return TravellerType.adult;
  }
}
