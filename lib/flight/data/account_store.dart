import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/models.dart';
import 'flight_cards_service.dart';
import 'flight_profile_service.dart';
import 'flight_travellers_service.dart';
import 'mock_data.dart';

/// Everything about the signed-in traveller that the app remembers: who they
/// are, who they fly with, how they pay, and how they like to travel.
///
/// One instance for the app. Profile edits it; the booking flow reads it to
/// fill in passengers and payment, so a traveller saved on one is offered on
/// the other. Listen to it to stay current.
class AccountStore extends ChangeNotifier {
  AccountStore._();

  static final AccountStore instance = AccountStore._();

  UserProfile _profile = _seedProfile;
  List<Traveller> _travellers = List.of(_seedTravellers);
  // Cards mirror the user's real `saved_cards`; empty until [hydrate] loads
  // them, never seeded with demo cards.
  List<PaymentMethod> _cards = const [];
  String _defaultCardId = '';
  TravelPreferences _preferences = const TravelPreferences();
  Map<NotificationTopic, bool> _notifications = Map.of(_seedNotifications);
  int _miles = MockData.seedMiles;

  /// True once [hydrate] has run for this app launch, so the booking flow and
  /// tabs can tell "nothing saved" from "not loaded yet".
  bool _hydrated = false;
  bool get isHydrated => _hydrated;

  // ── Reading ───────────────────────────────────────────────────────────────

  UserProfile get profile => _profile;

  /// The account holder first, then everyone else they have saved.
  List<Traveller> get travellers => List.unmodifiable(_travellers);

  Traveller get self => _travellers.firstWhere((t) => t.isAccountHolder);

  List<PaymentMethod> get paymentMethods => List.unmodifiable(_cards);

  PaymentMethod? get defaultPaymentMethod {
    for (final PaymentMethod card in _cards) {
      if (card.id == _defaultCardId) return card;
    }
    return _cards.isEmpty ? null : _cards.first;
  }

  TravelPreferences get preferences => _preferences;

  bool notificationOn(NotificationTopic topic) =>
      _notifications[topic] ?? false;

  // ── Membership ────────────────────────────────────────────────────────────

  /// Skyward miles banked — as shipped, exactly what the seeded trips earned
  /// ([MockData.seedMiles]).
  int get miles => _miles;

  /// Tiers and the miles each one starts at, lowest first.
  static const List<(String, int)> tiers = [
    ('Blue', 0),
    ('Silver', 1000),
    ('Gold', 2000),
    ('Platinum', 4000),
  ];

  /// "Gold"
  String get tier => tiers.lastWhere((t) => _miles >= t.$2).$1;

  /// The tier above, and how many more miles it takes — null at the top.
  (String, int)? get nextTier {
    for (final (String name, int from) in tiers) {
      if (from > _miles) return (name, from - _miles);
    }
    return null;
  }

  /// How far through the current tier, 0..1.
  double get tierProgress {
    final int index = tiers.lastIndexWhere((t) => _miles >= t.$2);
    if (index == tiers.length - 1) return 1;
    final int from = tiers[index].$2;
    final int to = tiers[index + 1].$2;
    return (_miles - from) / (to - from);
  }

  // ── Database ────────────────────────────────────────────────────────────

  /// Loads the signed-in traveller's saved profile from Supabase and overlays
  /// it on the in-memory account, so an edited name, home airport, travel
  /// preference or notification toggle survives a restart.
  ///
  /// With no saved row yet (a first-time user), the identity is seeded from the
  /// real auth user — their name and email, never the demo "Arya Pratama" — so
  /// the first thing they see is themselves, and that is what gets written on
  /// their first edit. Safe to call more than once and when signed out; it
  /// never throws into the UI.
  Future<void> hydrate() async {
    final FlightProfileRow? row = await FlightProfileService.instance.load();
    if (row == null) {
      _seedProfileFromAuth();
    } else {
      _profile = UserProfile(
        firstName: row.firstName ?? _profile.firstName,
        lastName: row.lastName ?? _profile.lastName,
        email: row.email ?? _profile.email,
        phone: row.phone ?? _profile.phone,
        homeAirport: row.homeAirport ?? _profile.homeAirport,
        avatarUrl: row.avatarUrl,
      );
      if (row.preferences != null) _preferences = row.preferences!;
      if (row.notifications != null) {
        _notifications = {..._notifications, ...row.notifications!};
      }
    }

    // Travellers: the account holder (rebuilt from the real profile so its
    // name always matches who is signed in) followed by everyone the user has
    // actually saved — never the demo travellers.
    final List<Traveller> saved = await FlightTravellersService.instance.load();
    final Traveller holder = _accountHolderFromProfile(saved);
    _travellers = [
      holder,
      for (final Traveller t in saved)
        if (!t.isAccountHolder) t,
    ];

    // Cards mirror the user's real saved_cards.
    final FlightCards cards = await FlightCardsService.instance.load();
    _cards = cards.cards;
    _defaultCardId = cards.defaultId ?? '';

    _hydrated = true;
    notifyListeners();
  }

  /// The account holder's traveller, keyed by a stable id and carrying the
  /// real profile name. Any passport / date-of-birth the user saved on their
  /// own record (an account-holder row in the DB) is kept.
  Traveller _accountHolderFromProfile(List<Traveller> saved) {
    final Traveller seedSelf = _seedTravellers.firstWhere(
      (t) => t.isAccountHolder,
    );
    final Traveller base = saved.firstWhere(
      (t) => t.isAccountHolder,
      orElse: () => seedSelf,
    );
    return base.copyWith(
      firstName: _profile.firstName,
      lastName: _profile.lastName,
    );
  }

  /// Reloads just the saved cards from the shared `saved_cards` table — called
  /// after the app's add-card flow returns.
  Future<void> refreshCards() async {
    final FlightCards cards = await FlightCardsService.instance.load();
    _cards = cards.cards;
    _defaultCardId = cards.defaultId ?? '';
    notifyListeners();
  }

  /// Fills the identity from the current Supabase user when nothing is saved.
  void _seedProfileFromAuth() {
    final User? user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    final Map<String, dynamic>? meta = user.userMetadata;
    final String full =
        (meta?['name'] ?? meta?['full_name'] ?? '').toString().trim();
    final List<String> parts = full.isEmpty ? const [] : full.split(' ');
    final String first = parts.isNotEmpty
        ? parts.first
        : (user.email?.split('@').first ?? _profile.firstName);
    final String last = parts.length > 1 ? parts.sublist(1).join(' ') : '';
    _profile = _profile.copyWith(
      firstName: first,
      lastName: last,
      email: user.email ?? _profile.email,
    );
  }

  /// Writes the current profile + preferences + notifications to Supabase,
  /// fire-and-forget. Every mutating setter calls this so the row stays in
  /// step with what the UI shows.
  void _persist() {
    // Don't overwrite the saved row with seed defaults before we've loaded it.
    if (!_hydrated) return;
    FlightProfileService.instance.save(
      profile: _profile,
      preferences: _preferences,
      notifications: _notifications,
    );
  }

  // ── Writing ───────────────────────────────────────────────────────────────

  void updateProfile(UserProfile profile) {
    _profile = profile;
    _persist();
    notifyListeners();
  }

  /// Adds the traveller, or replaces the saved one with the same id, and
  /// persists it to `flight_travellers` so it is offered on the next booking
  /// and survives a restart.
  void saveTraveller(Traveller traveller) {
    final int at = _travellers.indexWhere((t) => t.id == traveller.id);
    if (at < 0) {
      _travellers = [..._travellers, traveller];
    } else {
      _travellers = [..._travellers]..[at] = traveller;
    }
    if (_hydrated) FlightTravellersService.instance.save(traveller);
    notifyListeners();
  }

  /// The account holder cannot be removed.
  void removeTraveller(String id) {
    final bool wasReal = _travellers.any(
      (t) => t.id == id && !t.isAccountHolder,
    );
    _travellers = _travellers
        .where((t) => t.id != id || t.isAccountHolder)
        .toList();
    if (wasReal && _hydrated) FlightTravellersService.instance.remove(id);
    notifyListeners();
  }

  /// Local-only add, kept for the legacy mock checkout flow
  /// (`review_pay_screen`). Real cards come from [refreshCards]/[hydrate] off
  /// the shared `saved_cards` table, so anything added here is transient and
  /// reconciled away on the next reload. Not used by the live Duffel booking.
  void addPaymentMethod(PaymentMethod card, {bool makeDefault = false}) {
    _cards = [..._cards, card];
    if (makeDefault || _cards.length == 1) _defaultCardId = card.id;
    notifyListeners();
  }

  /// Removes a saved card from the shared `saved_cards` table (the same card
  /// list the rest of the app uses) and from the in-memory mirror.
  void removePaymentMethod(String id) {
    _cards = _cards.where((c) => c.id != id).toList();
    if (_defaultCardId == id && _cards.isNotEmpty) {
      _defaultCardId = _cards.first.id;
    }
    FlightCardsService.instance.remove(id);
    notifyListeners();
  }

  /// Makes a saved card the user's default across the whole app.
  void setDefaultPaymentMethod(String id) {
    _defaultCardId = id;
    FlightCardsService.instance.setDefault(id);
    notifyListeners();
  }

  void updatePreferences(TravelPreferences preferences) {
    _preferences = preferences;
    _persist();
    notifyListeners();
  }

  void setNotification(NotificationTopic topic, bool on) {
    _notifications = {..._notifications, topic: on};
    _persist();
    notifyListeners();
  }

  /// Banks [miles] — or, negative, takes them back off a cancelled trip.
  void earnMiles(double miles) {
    _miles += miles.floor();
    notifyListeners();
  }

  /// Back to the account as it ships. For tests, and for signing out.
  void reset() {
    _profile = _seedProfile;
    _travellers = List.of(_seedTravellers);
    _cards = const [];
    _defaultCardId = '';
    _preferences = const TravelPreferences();
    _notifications = Map.of(_seedNotifications);
    _miles = MockData.seedMiles;
    _hydrated = false;
    notifyListeners();
  }

  // ── Seed ──────────────────────────────────────────────────────────────────

  static const UserProfile _seedProfile = UserProfile(
    firstName: 'Arya',
    lastName: 'Pratama',
    email: MockData.userEmail,
    phone: '+62 812 3456 7890',
    homeAirport: MockData.dps,
    avatarUrl: MockData.userAvatar,
  );

  /// The account holder's own traveller record — the seed for the "self"
  /// passenger. Everyone else is loaded from the user's saved travellers.
  static List<Traveller> get _seedTravellers => MockData.travellers;

  static const Map<NotificationTopic, bool> _seedNotifications = {
    NotificationTopic.flightUpdates: true,
    NotificationTopic.checkIn: true,
    NotificationTopic.boarding: true,
    NotificationTopic.priceAlerts: true,
    NotificationTopic.offers: false,
  };
}
