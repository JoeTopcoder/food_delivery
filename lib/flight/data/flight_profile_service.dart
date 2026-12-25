import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/models.dart';

/// Reads and writes the signed-in traveller's profile + preferences to the
/// `flight_profiles` table (one row per user, own-row RLS).
///
/// This is the only thing in the flight module that persists the account:
/// [AccountStore] holds it in memory for the running app and delegates here to
/// load it on start and save it on every edit. All calls are best-effort — a
/// signed-out user or a network blip leaves the in-memory (seed/overlay) copy
/// untouched rather than throwing into the UI.
class FlightProfileService {
  FlightProfileService._();
  static final FlightProfileService instance = FlightProfileService._();

  SupabaseClient get _db => Supabase.instance.client;
  String? get _uid => _db.auth.currentUser?.id;

  static const String _table = 'flight_profiles';

  /// The saved row for the current user, or null when signed out / none yet.
  Future<FlightProfileRow?> load() async {
    final String? uid = _uid;
    if (uid == null) return null;
    try {
      final Map<String, dynamic>? row = await _db
          .from(_table)
          .select()
          .eq('user_id', uid)
          .maybeSingle();
      if (row == null) return null;
      return FlightProfileRow.fromJson(row);
    } catch (_) {
      return null;
    }
  }

  /// Upserts the current user's profile + preferences. Returns true on success.
  Future<bool> save({
    required UserProfile profile,
    required TravelPreferences preferences,
    required Map<NotificationTopic, bool> notifications,
  }) async {
    final String? uid = _uid;
    if (uid == null) return false;
    try {
      await _db.from(_table).upsert({
        'user_id': uid,
        'first_name': profile.firstName,
        'last_name': profile.lastName,
        'email': profile.email,
        'phone': profile.phone,
        'avatar_url': profile.avatarUrl,
        'home_airport': {
          'code': profile.homeAirport.code,
          'name': profile.homeAirport.name,
          'fullName': profile.homeAirport.fullName,
          'city': profile.homeAirport.city,
          'country': profile.homeAirport.country,
        },
        'seat_preference': preferences.seat.name,
        'meal_preference': preferences.meal.name,
        'cabin_class': preferences.cabin.name,
        'currency': preferences.currency,
        'language': preferences.language,
        'notifications': {
          for (final NotificationTopic t in NotificationTopic.values)
            t.name: notifications[t] ?? false,
        },
      }, onConflict: 'user_id');
      return true;
    } catch (_) {
      return false;
    }
  }
}

/// A decoded `flight_profiles` row, mapped back onto the module's own models.
/// Every field is nullable — a brand-new user has no row, and older rows may
/// predate a column — so callers overlay only what is present.
class FlightProfileRow {
  const FlightProfileRow({
    this.firstName,
    this.lastName,
    this.email,
    this.phone,
    this.avatarUrl,
    this.homeAirport,
    this.preferences,
    this.notifications,
  });

  final String? firstName;
  final String? lastName;
  final String? email;
  final String? phone;
  final String? avatarUrl;
  final Airport? homeAirport;
  final TravelPreferences? preferences;
  final Map<NotificationTopic, bool>? notifications;

  factory FlightProfileRow.fromJson(Map<String, dynamic> j) {
    return FlightProfileRow(
      firstName: _str(j['first_name']),
      lastName: _str(j['last_name']),
      email: _str(j['email']),
      phone: _str(j['phone']),
      avatarUrl: _str(j['avatar_url']),
      homeAirport: _airport(j['home_airport']),
      preferences: _prefs(j),
      notifications: _notifications(j['notifications']),
    );
  }

  static String? _str(dynamic v) {
    if (v == null) return null;
    final String s = v.toString();
    return s.isEmpty ? null : s;
  }

  /// Rebuilds a home [Airport] from the stored code/name/city. Geo and
  /// timezone fields are neutral defaults — the same ones the live airport
  /// picker uses — because a code is all we persist.
  static Airport? _airport(dynamic v) {
    if (v is! Map) return null;
    final String code = (v['code'] ?? '').toString();
    if (code.isEmpty) return null;
    final String name = (v['name'] ?? code).toString();
    return Airport(
      name: name,
      fullName: (v['fullName'] ?? name).toString(),
      city: (v['city'] ?? name).toString(),
      code: code,
      country: (v['country'] ?? '').toString(),
      region: WorldRegion.asia,
      lat: 0,
      lng: 0,
      utcOffset: Duration.zero,
    );
  }

  static TravelPreferences? _prefs(Map<String, dynamic> j) {
    if (j['seat_preference'] == null &&
        j['meal_preference'] == null &&
        j['cabin_class'] == null &&
        j['currency'] == null &&
        j['language'] == null) {
      return null;
    }
    const TravelPreferences base = TravelPreferences();
    return base.copyWith(
      seat: _enumByName(
        SeatPreference.values,
        j['seat_preference'],
      ),
      meal: _enumByName(MealPreference.values, j['meal_preference']),
      cabin: _enumByName(CabinClass.values, j['cabin_class']),
      currency: _str(j['currency']),
      language: _str(j['language']),
    );
  }

  static Map<NotificationTopic, bool>? _notifications(dynamic v) {
    if (v is! Map) return null;
    return {
      for (final NotificationTopic t in NotificationTopic.values)
        if (v.containsKey(t.name)) t: v[t.name] == true,
    };
  }

  /// Looks an enum value up by its `.name`, null if absent or unknown.
  static T? _enumByName<T extends Enum>(List<T> values, dynamic raw) {
    if (raw == null) return null;
    final String name = raw.toString();
    for (final T v in values) {
      if (v.name == name) return v;
    }
    return null;
  }
}
