import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One line in the OTC cart: the raw product row + a quantity.
class OtcCartItem {
  OtcCartItem({required this.product, required this.qty});

  final Map<String, dynamic> product;
  final int qty;

  String get id => product['id'].toString();
  String get pharmacyId => product['pharmacy_id'].toString();
  String get name => (product['name'] ?? 'Item').toString();
  int get unitCents => (product['price_cents'] as num?)?.toInt() ?? 0;
  int get lineCents => unitCents * qty;

  OtcCartItem copyWith({int? qty}) =>
      OtcCartItem(product: product, qty: qty ?? this.qty);

  Map<String, dynamic> toJson() => {'product': product, 'qty': qty};

  factory OtcCartItem.fromJson(Map<String, dynamic> j) => OtcCartItem(
        product: Map<String, dynamic>.from(j['product'] as Map),
        qty: (j['qty'] as num).toInt(),
      );
}

/// Persistent OTC cart, backed by SharedPreferences so items survive navigation
/// away from the shop and an app restart until the customer checks out. Mirrors
/// the food [CartNotifier] pattern. Constrained to one pharmacy per order.
class OtcCartNotifier extends StateNotifier<List<OtcCartItem>> {
  OtcCartNotifier() : super([]) {
    _load();
  }

  static const _storageKey = 'pharmacy_otc_cart';

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        state = (jsonDecode(raw) as List)
            .map((e) => OtcCartItem.fromJson(e as Map<String, dynamic>))
            .toList();
      }
    } catch (_) {/* start empty on any decode error */}
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          _storageKey, jsonEncode(state.map((e) => e.toJson()).toList()));
    } catch (_) {}
  }

  /// The single pharmacy this cart is bound to (null when empty).
  String? get pharmacyId => state.isEmpty ? null : state.first.pharmacyId;

  int get totalCents => state.fold(0, (s, e) => s + e.lineCents);

  /// Total item count (sum of quantities) — drives the cart badge.
  int get count => state.fold(0, (s, e) => s + e.qty);

  int qtyOf(String productId) {
    for (final e in state) {
      if (e.id == productId) return e.qty;
    }
    return 0;
  }

  /// Returns true if [product] belongs to a different pharmacy than the one the
  /// cart is already bound to (caller should prompt to clear).
  bool isDifferentPharmacy(Map<String, dynamic> product) {
    final pid = pharmacyId;
    return pid != null && pid != product['pharmacy_id'].toString();
  }

  void add(Map<String, dynamic> product) {
    final id = product['id'].toString();
    final idx = state.indexWhere((e) => e.id == id);
    if (idx >= 0) {
      final next = [...state];
      next[idx] = next[idx].copyWith(qty: next[idx].qty + 1);
      state = next;
    } else {
      state = [...state, OtcCartItem(product: product, qty: 1)];
    }
    _persist();
  }

  void decrement(String productId) {
    final idx = state.indexWhere((e) => e.id == productId);
    if (idx < 0) return;
    final q = state[idx].qty - 1;
    final next = [...state];
    if (q <= 0) {
      next.removeAt(idx);
    } else {
      next[idx] = next[idx].copyWith(qty: q);
    }
    state = next;
    _persist();
  }

  void setQty(String productId, int qty) {
    final idx = state.indexWhere((e) => e.id == productId);
    if (idx < 0) return;
    final next = [...state];
    if (qty <= 0) {
      next.removeAt(idx);
    } else {
      next[idx] = next[idx].copyWith(qty: qty);
    }
    state = next;
    _persist();
  }

  void clear() {
    state = [];
    _persist();
  }
}

final otcCartProvider =
    StateNotifierProvider<OtcCartNotifier, List<OtcCartItem>>(
        (ref) => OtcCartNotifier());
