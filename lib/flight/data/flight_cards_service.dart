import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/models.dart';

/// Reads the signed-in user's **real** saved cards — the same `saved_cards`
/// rows the rest of the app (food/grocery checkout, wallet) uses — and maps
/// them to the flight module's [PaymentMethod] for display. Adding a card is
/// handled by the app's own Stripe add-card flow, not here; this service only
/// mirrors what is already on file and lets the traveller set a default or
/// remove one, writing straight to that shared table.
///
/// Card numbers never touch this code: `saved_cards` holds only the brand,
/// last four and the Stripe references. All calls are best-effort.
class FlightCardsService {
  FlightCardsService._();
  static final FlightCardsService instance = FlightCardsService._();

  SupabaseClient get _db => Supabase.instance.client;
  String? get _uid => _db.auth.currentUser?.id;

  static const String _table = 'saved_cards';

  /// The user's saved cards, default first, as [PaymentMethod]s. Failed /
  /// expired-verification cards are left out — only cards fit to offer.
  Future<FlightCards> load() async {
    final String? uid = _uid;
    if (uid == null) return const FlightCards(cards: [], defaultId: null);
    try {
      final List<dynamic> rows = await _db
          .from(_table)
          .select(
            'id, card_brand, last_four, cardholder_name, exp_month, exp_year, '
            'is_default, status',
          )
          .eq('user_id', uid)
          .neq('status', 'failed')
          .order('is_default', ascending: false)
          .order('created_at', ascending: false);

      final List<PaymentMethod> cards = [];
      String? defaultId;
      for (final dynamic raw in rows) {
        final Map<String, dynamic> j = raw as Map<String, dynamic>;
        final String id = j['id'].toString();
        cards.add(
          PaymentMethod(
            id: id,
            brand: _brand(j['card_brand']),
            last4: (j['last_four'] ?? '').toString(),
            holder: (j['cardholder_name'] ?? '').toString(),
            expiry: _expiry(j['exp_month'], j['exp_year']),
          ),
        );
        if (defaultId == null && j['is_default'] == true) defaultId = id;
      }
      return FlightCards(cards: cards, defaultId: defaultId ?? cards.firstOrNull?.id);
    } catch (_) {
      return const FlightCards(cards: [], defaultId: null);
    }
  }

  /// Makes [cardId] the user's default across the whole app (clears the rest).
  Future<bool> setDefault(String cardId) async {
    final String? uid = _uid;
    if (uid == null) return false;
    try {
      await _db
          .from(_table)
          .update({'is_default': false})
          .eq('user_id', uid);
      await _db.from(_table).update({'is_default': true}).eq('id', cardId);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Removes a saved card from the shared table (same as the app's wallet).
  Future<bool> remove(String cardId) async {
    final String? uid = _uid;
    if (uid == null) return false;
    try {
      await _db.from(_table).delete().eq('id', cardId).eq('user_id', uid);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Maps a stored brand string to the flight module's [CardBrand], or null
  /// for anything without a bundled logo (Discover, unknown) — the card still
  /// shows, just without a network mark.
  static CardBrand? _brand(dynamic raw) {
    switch ((raw ?? '').toString().toLowerCase()) {
      case 'visa':
        return CardBrand.visa;
      case 'mastercard':
      case 'master':
        return CardBrand.mastercard;
      case 'amex':
      case 'american_express':
        return CardBrand.amex;
      case 'jcb':
        return CardBrand.jcb;
      default:
        return null;
    }
  }

  static String _expiry(dynamic month, dynamic year) {
    final int? m = month is int ? month : int.tryParse('${month ?? ''}');
    final int? y = year is int ? year : int.tryParse('${year ?? ''}');
    if (m == null || y == null) return '••/••';
    final String mm = m.toString().padLeft(2, '0');
    final String yy = (y % 100).toString().padLeft(2, '0');
    return '$mm/$yy';
  }
}

/// A snapshot of the user's saved cards plus which one is the default.
class FlightCards {
  const FlightCards({required this.cards, required this.defaultId});
  final List<PaymentMethod> cards;
  final String? defaultId;
}
