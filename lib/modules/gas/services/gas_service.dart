// Cooking Gas module service — thin wrapper over Supabase tables + the gas_*
// SECURITY DEFINER RPCs. All pricing/stock/state logic lives in the DB; this
// only reads rows and invokes the audited RPCs.
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/gas_models.dart';

/// A payment error carrying only a clean, user-facing message. Its `toString()`
/// returns the message itself, so UI code that does `'$e'` shows nothing extra.
class _GasPayError implements Exception {
  final String message;
  _GasPayError(this.message);
  @override
  String toString() => message;
}

class GasService {
  final SupabaseClient _db;
  GasService(this._db);

  // ── Branding (admin-editable, DB-driven) ──────────────────────────────────

  /// The current gas-section branding (singleton row). Returns a sensible
  /// fallback if the row is missing so the UI never breaks.
  Future<GasBranding> getBranding() async {
    try {
      final row = await _db.from('gas_branding').select().eq('id', 1).maybeSingle();
      return row == null ? GasBranding.fallback : GasBranding.fromMap(row);
    } catch (_) {
      return GasBranding.fallback;
    }
  }

  /// Admin: update the branding singleton (upserts id = 1).
  Future<void> updateBranding({
    String? brandName,
    String? logoUrl,
    String? primaryColorHex,
    String? accentColorHex,
    String? heroTitle,
    String? heroSubtitle,
    List<String>? banners,
    bool? showBanners,
  }) async {
    final patch = <String, dynamic>{'id': 1};
    if (brandName != null) patch['brand_name'] = brandName;
    if (logoUrl != null) patch['logo_url'] = logoUrl.isEmpty ? null : logoUrl;
    if (primaryColorHex != null) patch['primary_color'] = primaryColorHex;
    if (accentColorHex != null) patch['accent_color'] = accentColorHex;
    if (heroTitle != null) patch['hero_title'] = heroTitle;
    if (heroSubtitle != null) patch['hero_subtitle'] = heroSubtitle;
    if (banners != null) patch['banners'] = banners;
    if (showBanners != null) patch['show_banners'] = showBanners;
    await _db.from('gas_branding').upsert(patch, onConflict: 'id');
  }

  // ── Customer reads ────────────────────────────────────────────────────────

  /// Live suppliers only (RLS also restricts to approved+active; we add the
  /// open/operational filter for the customer landing page).
  Future<List<GasSupplier>> getLiveSuppliers() async {
    final rows = await _db
        .from('gas_suppliers')
        .select()
        .eq('verification_status', 'approved')
        .eq('is_active', true)
        .eq('delivery_operational', true)
        .order('business_name');
    return (rows as List).map((r) => GasSupplier.fromMap(r as Map<String, dynamic>)).toList();
  }

  /// The single consumer-facing gas supplier. The whole customer gas section is
  /// white-labelled to one brand: we serve the supplier named in app_config
  /// (`gas_primary_supplier_id`); if that isn't set or isn't live, we fall back
  /// to the first live supplier. Returns null only if no supplier is live.
  Future<GasSupplier?> getPrimarySupplier() async {
    String? id;
    try {
      final cfg = await _db
          .from('app_config')
          .select('value')
          .eq('key', 'gas_primary_supplier_id')
          .maybeSingle();
      final v = cfg?['value']?.toString();
      if (v != null && v.isNotEmpty) id = v;
    } catch (_) {/* fall through to first-live */}

    if (id != null) {
      final row = await _db
          .from('gas_suppliers')
          .select()
          .eq('id', id)
          .eq('verification_status', 'approved')
          .eq('is_active', true)
          .maybeSingle();
      if (row != null) return GasSupplier.fromMap(row);
    }
    // Fallback: first live supplier.
    final live = await getLiveSuppliers();
    return live.isEmpty ? null : live.first;
  }

  Future<List<GasProduct>> getProducts(String supplierId) async {
    final rows = await _db
        .from('gas_products')
        .select()
        .eq('supplier_id', supplierId)
        .eq('is_active', true)
        .order('size_lb');
    return (rows as List).map((r) => GasProduct.fromMap(r as Map<String, dynamic>)).toList();
  }

  /// Price quote (delivery + service + total) BEFORE placing — no side effects.
  Future<Map<String, dynamic>> quote({
    required String supplierId,
    required List<GasCartLine> lines,
    required double lat,
    required double lng,
  }) async {
    final res = await _db.rpc('gas_quote', params: {
      'p_supplier': supplierId,
      'p_items': lines.map((l) => l.toItemJson()).toList(),
      'p_lat': lat,
      'p_lng': lng,
    });
    return (res as Map).cast<String, dynamic>();
  }

  // ── Placement + payment ───────────────────────────────────────────────────

  /// Places a gas order via the server-authoritative RPC. Returns the new order id.
  Future<String> placeOrder({
    required String supplierId,
    required List<GasCartLine> lines,
    required String address,
    required double lat,
    required double lng,
    String paymentMethod = 'wallet',
    String? notes,
  }) async {
    final res = await _db.rpc('place_gas_order', params: {
      'p_supplier': supplierId,
      'p_items': lines.map((l) => l.toItemJson()).toList(),
      'p_address': address,
      'p_lat': lat,
      'p_lng': lng,
      'p_payment_method': paymentMethod,
      'p_notes': notes,
    });
    return res.toString();
  }

  /// Pay an order from the HotBite wallet (audited ledger).
  Future<void> payFromWallet(String orderId) async {
    await _db.rpc('gas_pay_wallet', params: {'p_order': orderId});
  }

  /// Mark an order Cash on Delivery (collected when delivered).
  Future<void> setCashOnDelivery(String orderId) async {
    await _db.rpc('gas_set_cash', params: {'p_order': orderId});
  }

  /// Pay by saved card via the gas-pay-order edge function (Stripe).
  ///
  /// A declined/failed charge comes back as a non-2xx response, which
  /// `functions.invoke` throws as a [FunctionException] whose `details` holds
  /// the `{ "error": "<message>" }` body. We surface just that clean message
  /// (e.g. "Your card has insufficient funds") so the UI never shows a raw
  /// FunctionsHttpException dump.
  Future<void> payByCard(String orderId, String paymentMethodId) async {
    try {
      final res = await _db.functions.invoke('gas-pay-order', body: {
        'orderId': orderId,
        'method': 'stripe',
        'paymentMethodId': paymentMethodId,
      });
      final data = res.data;
      if (data is Map && data['error'] != null) {
        throw _GasPayError(data['error'].toString());
      }
    } on FunctionException catch (e) {
      final d = e.details;
      String? msg;
      if (d is Map && d['error'] != null) {
        msg = d['error'].toString();
      } else if (d != null) {
        msg = d.toString();
      }
      throw _GasPayError(msg ?? 'Card payment could not be completed.');
    }
  }

  /// Fetch a single gas order by id (owner/customer/admin per RLS).
  Future<GasOrder?> getOrder(String orderId) async {
    final row = await _db.from('gas_orders').select().eq('id', orderId).maybeSingle();
    return row == null ? null : GasOrder.fromMap(row);
  }

  // ── Orders (customer + supplier share the same table via RLS) ─────────────

  Future<List<GasOrder>> getMyOrders(String customerId) async {
    final rows = await _db
        .from('gas_orders')
        .select()
        .eq('customer_id', customerId)
        .order('placed_at', ascending: false);
    return (rows as List).map((r) => GasOrder.fromMap(r as Map<String, dynamic>)).toList();
  }

  Future<List<GasOrder>> getSupplierOrders(String supplierId) async {
    final rows = await _db
        .from('gas_orders')
        .select()
        .eq('supplier_id', supplierId)
        .order('placed_at', ascending: false);
    return (rows as List).map((r) => GasOrder.fromMap(r as Map<String, dynamic>)).toList();
  }

  /// The supplier record owned by [ownerId], if any (owner wears the supplier hat).
  Future<GasSupplier?> getSupplierForOwner(String ownerId) async {
    final row = await _db
        .from('gas_suppliers')
        .select()
        .eq('owner_id', ownerId)
        .maybeSingle();
    return row == null ? null : GasSupplier.fromMap(row);
  }

  // ── Lifecycle (role-gated inside the RPC) ─────────────────────────────────

  Future<void> transition(String orderId, String newStatus, {String? reason}) async {
    await _db.rpc('gas_order_transition',
        params: {'p_order': orderId, 'p_new': newStatus, 'p_reason': reason});
  }

  Future<void> decideExchange(String exchangeId, String decision, {String? reason}) async {
    await _db.rpc('gas_exchange_decide',
        params: {'p_exchange': exchangeId, 'p_decision': decision, 'p_reason': reason});
  }

  Future<List<Map<String, dynamic>>> getOperators(String supplierId) async {
    final rows = await _db
        .from('gas_delivery_operators')
        .select()
        .eq('supplier_id', supplierId)
        .eq('is_active', true)
        .order('name');
    return (rows as List).cast<Map<String, dynamic>>();
  }

  Future<void> assignOperator(String orderId, String operatorId, {int payoutCents = 0}) async {
    await _db.rpc('gas_assign_operator',
        params: {'p_order': orderId, 'p_operator': operatorId, 'p_payout_cents': payoutCents});
  }

  // ── Admin ─────────────────────────────────────────────────────────────────

  Future<List<GasSupplier>> getAllSuppliers() async {
    final rows = await _db.from('gas_suppliers').select().order('created_at', ascending: false);
    return (rows as List).map((r) => GasSupplier.fromMap(r as Map<String, dynamic>)).toList();
  }

  Future<void> setSupplierStatus(String supplierId, String status) async {
    await _db.from('gas_suppliers').update({'verification_status': status}).eq('id', supplierId);
  }

  Future<void> setSupplierOperational(String supplierId, bool operational) async {
    await _db.from('gas_suppliers').update({'delivery_operational': operational}).eq('id', supplierId);
  }

  /// Admin: all gas orders across every supplier (RLS admin policy permits).
  Future<List<GasOrder>> getAllOrders() async {
    final rows = await _db
        .from('gas_orders')
        .select()
        .order('placed_at', ascending: false)
        .limit(200);
    return (rows as List).map((r) => GasOrder.fromMap(r as Map<String, dynamic>)).toList();
  }

  Future<Map<String, dynamic>> getFinancials() async {
    final res = await _db.rpc('get_gas_financials_admin');
    return (res as Map).cast<String, dynamic>();
  }

  // ── Admin / supplier product management ────────────────────────────────────

  /// Every product for a supplier INCLUDING inactive ones (admin/owner view).
  /// Unlike [getProducts] this does not filter on `is_active` so the manager
  /// can re-enable a hidden product.
  Future<List<GasProduct>> getAllProducts(String supplierId) async {
    final rows = await _db
        .from('gas_products')
        .select()
        .eq('supplier_id', supplierId)
        .order('size_lb', ascending: true, nullsFirst: true)
        .order('size_label');
    return (rows as List).map((r) => GasProduct.fromMap(r as Map<String, dynamic>)).toList();
  }

  /// Update editable fields on a product. Pass only what changed; omit the rest.
  Future<void> updateProduct(
    String productId, {
    String? brand,
    String? sizeLabel,
    num? sizeLb,
    String? description,
    String? imageUrl,
    int? exchangePriceCents,
    int? newPriceCents,
    int? depositCents,
    int? stockQty,
    bool? exchangeAvailable,
    bool? newAvailable,
    bool? isActive,
  }) async {
    final patch = <String, dynamic>{};
    if (brand != null) patch['brand'] = brand;
    if (sizeLabel != null) patch['size_label'] = sizeLabel;
    if (sizeLb != null) patch['size_lb'] = sizeLb;
    if (description != null) patch['description'] = description;
    if (imageUrl != null) patch['image_url'] = imageUrl;
    if (exchangePriceCents != null) patch['exchange_price_cents'] = exchangePriceCents;
    if (newPriceCents != null) patch['new_price_cents'] = newPriceCents;
    if (depositCents != null) patch['deposit_cents'] = depositCents;
    if (stockQty != null) patch['stock_qty'] = stockQty;
    if (exchangeAvailable != null) patch['exchange_available'] = exchangeAvailable;
    if (newAvailable != null) patch['new_available'] = newAvailable;
    if (isActive != null) patch['is_active'] = isActive;
    if (patch.isEmpty) return;
    patch['updated_at'] = DateTime.now().toUtc().toIso8601String();
    await _db.from('gas_products').update(patch).eq('id', productId);
  }

  /// Add (or remove, with a negative delta) units to a product's stock.
  /// Clamps at zero so stock never goes negative.
  Future<void> addStock(String productId, int delta) async {
    final row = await _db
        .from('gas_products')
        .select('stock_qty')
        .eq('id', productId)
        .single();
    final current = (row['stock_qty'] as num?)?.toInt() ?? 0;
    final next = (current + delta) < 0 ? 0 : (current + delta);
    await _db.from('gas_products').update({
      'stock_qty': next,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', productId);
  }

  /// Create a new product for a supplier. Returns the new product id.
  Future<String> createProduct({
    required String supplierId,
    required String brand,
    required String sizeLabel,
    num? sizeLb,
    String? description,
    String? imageUrl,
    int? exchangePriceCents,
    int? newPriceCents,
    int depositCents = 0,
    int stockQty = 0,
    bool exchangeAvailable = true,
    bool newAvailable = false,
    bool isActive = true,
  }) async {
    final row = await _db.from('gas_products').insert({
      'supplier_id': supplierId,
      'brand': brand,
      'size_label': sizeLabel,
      if (sizeLb != null) 'size_lb': sizeLb,
      if (description != null) 'description': description,
      if (imageUrl != null) 'image_url': imageUrl,
      if (exchangePriceCents != null) 'exchange_price_cents': exchangePriceCents,
      if (newPriceCents != null) 'new_price_cents': newPriceCents,
      'deposit_cents': depositCents,
      'stock_qty': stockQty,
      'exchange_available': exchangeAvailable,
      'new_available': newAvailable,
      'is_active': isActive,
    }).select('id').single();
    return row['id'].toString();
  }
}
