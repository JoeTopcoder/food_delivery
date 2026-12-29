import 'package:material_ui/material_ui.dart';
import '../../../widgets/common/app_cached_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/utils/responsive.dart';
import '../../../config/app_constants.dart';
import '../../../models/catalog/restaurant_model.dart';
import '../../../models/catalog/cart_recommendation_model.dart';
import '../../../providers/auth_user/user_provider.dart';
import '../../../providers/auth_user/auth_provider.dart';
import '../../../providers/auth_user/address_provider.dart';
import '../../../providers/platform/feature_providers.dart';
import '../../../providers/delivery/delivery_region_provider.dart';
import '../../../services/driver/delivery_fee_service.dart';
import '../../../utils/app_theme.dart';
import '../../../utils/context_extensions.dart';

/// One editable line in a pharmacy cart (OTC / no-prescription products).
class PharmacyCartLine {
  final String productId;
  final String name;
  final int unitCents;
  int qty;
  final Map<String, dynamic> raw;
  PharmacyCartLine({
    required this.productId,
    required this.name,
    required this.unitCents,
    required this.qty,
    required this.raw,
  });
  int get lineCents => unitCents * qty;
}

/// Drives [CartScreen] in "pharmacy mode": the same cart UX (adjust quantities,
/// running subtotal, proceed to checkout) for OTC products. [onCheckout] is
/// handed the final lines and returns true once the order is paid.
class PharmacyCartArgs {
  final String storeName;
  final List<PharmacyCartLine> items;
  /// Distance-based delivery fee (cents) for the customer's current address.
  /// The service fee is derived live from (subtotal + delivery) with the same
  /// formula the food checkout uses, so it tracks quantity changes in the cart.
  final int deliveryCents;
  final Future<bool> Function(List<PharmacyCartLine> items) onCheckout;
  /// Called whenever a line quantity changes in the cart, so the persistent OTC
  /// cart stays in sync even if the customer backs out without checking out.
  final void Function(String productId, int qty)? onQtyChanged;
  const PharmacyCartArgs({
    required this.storeName,
    required this.items,
    required this.deliveryCents,
    required this.onCheckout,
    this.onQtyChanged,
  });
}

class CartScreen extends ConsumerStatefulWidget {
  const CartScreen({super.key, this.pharmacy});

  /// When non-null the screen renders the pharmacy OTC cart instead of the food
  /// cart. The food path is untouched when this is null.
  final PharmacyCartArgs? pharmacy;

  @override
  ConsumerState<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends ConsumerState<CartScreen> {
  // Pharmacy mode: a local, editable copy of the OTC lines.
  List<PharmacyCartLine> _pcItems = [];
  bool _pcBusy = false;

  @override
  void initState() {
    super.initState();
    if (widget.pharmacy != null) {
      _pcItems = widget.pharmacy!.items
          .map((e) => PharmacyCartLine(
                productId: e.productId,
                name: e.name,
                unitCents: e.unitCents,
                qty: e.qty,
                raw: e.raw,
              ))
          .toList();
    }
  }

  String _pcMoney(int cents) =>
      '${AppConstants.currencySymbol}${(cents / 100).toStringAsFixed(2)}';

  int get _pcSubtotal =>
      _pcItems.fold(0, (s, e) => s + e.lineCents);

  void _pcSetQty(PharmacyCartLine line, int delta) {
    setState(() {
      line.qty += delta;
      if (line.qty <= 0) _pcItems.remove(line);
    });
    widget.pharmacy?.onQtyChanged?.call(line.productId, line.qty <= 0 ? 0 : line.qty);
  }

  Future<void> _pcCheckout(PharmacyCartArgs args) async {
    final items = _pcItems.where((e) => e.qty > 0).toList();
    if (items.isEmpty) return;
    setState(() => _pcBusy = true);
    try {
      final paid = await args.onCheckout(items);
      if (mounted && paid) Navigator.pop(context, true);
    } finally {
      if (mounted) setState(() => _pcBusy = false);
    }
  }

  Widget _buildPharmacyCart(BuildContext context, PharmacyCartArgs args) {
    final scheme = Theme.of(context).colorScheme;
    final empty = _pcItems.isEmpty;
    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        title: Text('Cart',
            style: TextStyle(
                color: scheme.onSurface, fontWeight: FontWeight.w700)),
      ),
      body: empty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.shopping_cart_outlined,
                      size: 80, color: Colors.grey[600]),
                  const SizedBox(height: 16),
                  Text('Your cart is empty',
                      style: TextStyle(
                          fontSize: Responsive.headingMedium(context),
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurfaceVariant)),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primaryColor,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 32, vertical: 12)),
                    child: const Text('Continue Shopping',
                        style: TextStyle(color: Colors.white)),
                  ),
                ],
              ),
            )
          : ListView(
              padding: EdgeInsets.fromLTRB(
                Responsive.horizontalPadding(context),
                Responsive.spacingSmall(context),
                Responsive.horizontalPadding(context),
                Responsive.spacingSmall(context),
              ),
              children: [
                Text(args.storeName,
                    style: TextStyle(
                        fontSize: Responsive.headingSmall(context),
                        fontWeight: FontWeight.w800,
                        color: scheme.onSurface)),
                const SizedBox(height: 10),
                for (final line in _pcItems) _pcRow(line, scheme),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    borderRadius: BorderRadius.circular(
                        Responsive.cardRadius(context)),
                    border: Border.all(color: scheme.outlineVariant, width: 0.5),
                  ),
                  child: Builder(builder: (_) {
                    final service = _pcServiceCents(args.deliveryCents);
                    return Column(children: [
                      _pcSummaryRow('Subtotal', _pcSubtotal, scheme),
                      const SizedBox(height: 4),
                      _pcSummaryRow('Delivery', args.deliveryCents, scheme),
                      const SizedBox(height: 4),
                      _pcSummaryRow('Service Fee', service, scheme),
                      Divider(height: 18, color: scheme.outlineVariant),
                      _pcSummaryRow('Total',
                          _pcSubtotal + args.deliveryCents + service, scheme,
                          bold: true),
                    ]);
                  }),
                ),
              ],
            ),
      bottomNavigationBar: empty
          ? null
          : SafeArea(
              child: Padding(
                padding: EdgeInsets.all(Responsive.horizontalPadding(context)),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _pcBusy ? null : () => _pcCheckout(args),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryColor,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      elevation: 0,
                    ),
                    child: _pcBusy
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                                strokeWidth: 2.2, color: Colors.white))
                        : Text(
                            'Proceed to Checkout · ${_pcMoney(_pcSubtotal + args.deliveryCents + _pcServiceCents(args.deliveryCents))}',
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 16)),
                  ),
                ),
              ),
            ),
    );
  }

  /// Service fee (cents) on (subtotal + delivery), same formula as the food
  /// checkout — mirrors the server's pharmacy_otc_service_cents exactly.
  int _pcServiceCents(int deliveryCents) {
    final fee = AppConstants.calculateServiceFee(
      _pcSubtotal / 100.0,
      otherCharges: deliveryCents / 100.0,
    );
    return (fee * 100).round();
  }

  Widget _pcSummaryRow(String label, int cents, ColorScheme scheme,
      {bool bold = false}) {
    final size = bold
        ? Responsive.headingSmall(context)
        : Responsive.bodyText(context);
    return Row(children: [
      Expanded(
        child: Text(label,
            style: TextStyle(
                fontSize: size,
                fontWeight: bold ? FontWeight.w800 : FontWeight.w400,
                color: bold ? scheme.onSurface : scheme.onSurfaceVariant)),
      ),
      Text(_pcMoney(cents),
          style: TextStyle(
              fontSize: size,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w700,
              color: scheme.onSurface)),
    ]);
  }

  Widget _pcRow(PharmacyCartLine line, ColorScheme scheme) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(Responsive.cardRadius(context)),
        border: Border.all(color: scheme.outlineVariant, width: 0.5),
      ),
      child: Row(children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: AppTheme.primaryColor.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(Icons.medication_rounded,
              color: AppTheme.primaryColor, size: 22),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(line.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: Responsive.bodyText(context),
                      color: scheme.onSurface)),
              const SizedBox(height: 2),
              Text(_pcMoney(line.unitCents),
                  style: TextStyle(
                      fontSize: Responsive.smallText(context),
                      color: scheme.onSurfaceVariant)),
            ],
          ),
        ),
        Row(children: [
          _pcQtyBtn(Icons.remove_rounded, () => _pcSetQty(line, -1)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text('${line.qty}',
                style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: Responsive.bodyText(context),
                    color: scheme.onSurface)),
          ),
          _pcQtyBtn(Icons.add_rounded, () => _pcSetQty(line, 1)),
        ]),
      ]),
    );
  }

  Widget _pcQtyBtn(IconData icon, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: AppTheme.primaryColor,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, color: Colors.white, size: 18),
      ),
    );
  }

  String? _buildCustomizationSummary(CartItem cartItem) {
    final parts = <String>[];
    // Skip any option/side whose text is already part of the item name, so a
    // choice like "Fricassee" isn't repeated under a "Curry/Fricassee …" item.
    final nameLc = cartItem.menuItem.name.toLowerCase();
    for (final side in cartItem.selectedSides) {
      if (nameLc.contains(side.name.toLowerCase())) continue;
      parts.add(side.name);
    }
    for (final choices in cartItem.selectedOptions.values) {
      for (final c in choices) {
        if (nameLc.contains(c.name.toLowerCase())) continue;
        parts.add(c.name);
      }
    }
    if (cartItem.notes != null && cartItem.notes!.trim().isNotEmpty) {
      parts.add('Note: ${cartItem.notes!.trim()}');
    }
    return parts.isEmpty ? null : parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    if (widget.pharmacy != null) {
      return _buildPharmacyCart(context, widget.pharmacy!);
    }
    final scheme = Theme.of(context).colorScheme;
    final cartItems = ref.watch(cartProvider);
    final subtotal = ref.watch(cartSubtotalProvider);
    // HotBite+ member saving on this cart (regular − charged member price).
    final memberSavings = ref.watch(cartProvider).fold<double>(
      0,
      (s, c) => s + (c.menuItem.price - c.menuItem.discountedPrice) * c.quantity,
    );
    final currentUser = ref.watch(currentUserProvider);
    final currentUserId = ref.watch(currentUserIdProvider);
    final isPickup = ref.watch(isPickupProvider);
    final defaultAddrAsync = currentUserId != null
        ? ref.watch(defaultAddressProvider(currentUserId))
        : null;
    final deliveryAddress =
        defaultAddrAsync?.valueOrNull?.address ??
        currentUser?.address ??
        'No address saved';
    final cartNotifier = ref.read(cartProvider.notifier);
    final restaurantCount = cartNotifier.restaurantCount;
    final isMultiRestaurant = restaurantCount > 1;

    final restaurantId = cartItems.isNotEmpty
        ? cartItems.first.menuItem.restaurantId
        : null;
    final restaurantAsync = restaurantId != null
        ? ref.watch(restaurantByIdProvider(restaurantId))
        : const AsyncValue<Restaurant?>.data(null);
    final restaurant = restaurantAsync.valueOrNull;

    // Multi-restaurant feature flags
    final multiEnabled =
        ref.watch(multiRestaurantEnabledProvider).valueOrNull ?? false;
    final extraStopFee = ref.watch(extraStopFeeProvider).valueOrNull ?? 2.0;
    final totalExtraStopFee = isMultiRestaurant
        ? extraStopFee * (restaurantCount - 1)
        : 0.0;

    // Admin-configured delivery fee (local haversine + admin config)
    final delAddr = defaultAddrAsync?.valueOrNull;
    final delLat = delAddr?.latitude ?? currentUser?.latitude;
    final delLng = delAddr?.longitude ?? currentUser?.longitude;
    final hasCoords = delLat != null && delLng != null;

    // AI cart recommendations — fetch when multi-restaurant is enabled & cart has items
    final cartRestaurantIds = cartItems
        .map((i) => i.menuItem.restaurantId)
        .toSet()
        .toList();
    final cartRecs =
        (multiEnabled && currentUserId != null && cartRestaurantIds.isNotEmpty)
        ? (ref
                  .watch(
                    cartRecommendationsProvider((
                      userId: currentUserId,
                      cartRestaurantIds: cartRestaurantIds,
                      lat: delLat,
                      lng: delLng,
                    )),
                  )
                  .valueOrNull ??
              [])
        : <CartRecommendation>[];

    // For multi-restaurant: calculate fee from each restaurant → customer and sum.
    // For single restaurant: use the existing single provider.
    double baseDeliveryFee;
    double? distanceKm;
    bool feeLoading = false;

    if (isMultiRestaurant && !isPickup && hasCoords) {
      double multiTotal = 0.0;
      for (final restId in cartNotifier.restaurantIds) {
        final restInfo = ref.watch(restaurantByIdProvider(restId)).valueOrNull;
        final feeKey = restInfo != null
            ? '$restId|$delLat|$delLng|${restInfo.latitude ?? ''}|${restInfo.longitude ?? ''}|${restInfo.deliveryFee ?? ''}'
            : '';
        if (feeKey.isEmpty) {
          multiTotal += AppConstants.defaultDeliveryFee;
          continue;
        }
        final fa = ref.watch(deliveryFeeProvider(feeKey));
        if (fa.isLoading) feeLoading = true;
        multiTotal +=
            fa.valueOrNull?.deliveryFee ?? AppConstants.defaultDeliveryFee;
      }
      baseDeliveryFee = multiTotal;
    } else {
      final hasRestCoords = hasCoords && restaurantId != null;
      final feeKey = hasRestCoords
          ? '$restaurantId|$delLat|$delLng|${restaurant?.latitude ?? ''}|${restaurant?.longitude ?? ''}|${restaurant?.deliveryFee ?? ''}'
          : '';
      final feeAsync = feeKey.isNotEmpty && !isPickup
          ? ref.watch(deliveryFeeProvider(feeKey))
          : const AsyncValue<DeliveryFeeResult?>.data(null);
      if (hasRestCoords && !isPickup && feeAsync.isLoading) feeLoading = true;
      final feeResult = feeAsync.valueOrNull;
      baseDeliveryFee =
          feeResult?.deliveryFee ?? AppConstants.defaultDeliveryFee;
      distanceKm = feeResult?.distanceKm;
    }

    // ── Group order discount (60 % of regular delivery fee) ─────────
    final groupParticipantCount = ref.watch(groupOrderParticipantCountProvider);
    final isGroupOrder = groupParticipantCount > 0;
    final deliveryFee = isGroupOrder ? baseDeliveryFee * 0.60 : baseDeliveryFee;

    final pickupServiceFee =
        restaurant?.serviceFee ?? AppConstants.pickupServiceFee;

    // ── HotBite+ subscription benefit ──────────────────────────────
    final activeSub = ref.watch(activeSubscriptionProvider).valueOrNull;
    final subEligible =
        activeSub != null &&
        activeSub.isActive &&
        activeSub.hasDeliveries &&
        !isPickup;
    final subDeliveryFree = subEligible;
    final subServiceDiscount = subEligible
        ? (pickupServiceFee * activeSub.serviceFeeDiscount)
        : 0.0;

    final rawFee = isPickup
        ? (pickupServiceFee - subServiceDiscount).clamp(0.0, double.infinity)
        : deliveryFee;
    final activeFee = subDeliveryFree ? 0.0 : rawFee;

    final platformServiceFee = AppConstants.calculateServiceFee(
      subtotal,
      otherCharges: activeFee + totalExtraStopFee,
    );
    // Zone-based tax (mirrors checkout): needs delivery coords to resolve the zone.
    final taxKey = hasCoords ? '$delLat|$delLng' : null;
    final zoneTax =
        taxKey != null ? ref.watch(zoneTaxProvider(taxKey)).valueOrNull : null;
    final effectiveTaxRate = zoneTax?.taxRate ?? 0.0;
    // Tax (GCT) is charged ONLY on the delivery fee, not the food subtotal.
    final tax = activeFee * effectiveTaxRate;
    final total =
        subtotal + activeFee + platformServiceFee + totalExtraStopFee + tax;

    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        leading: IconButton(
          icon: Icon(
            Icons.arrow_back,
            color: Theme.of(context).colorScheme.onSurface,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Shopping Cart',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurface,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: cartItems.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.shopping_cart_outlined,
                    size: 80,
                    color: Colors.grey[700],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Your cart is empty',
                    style: TextStyle(
                      fontSize: Responsive.headingMedium(context),
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 32),
                  ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primaryColor,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 32,
                        vertical: 12,
                      ),
                    ),
                    child: const Text(
                      'Continue Shopping',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ],
              ),
            )
          : SingleChildScrollView(
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              child: Column(
                children: [
                  // ── Delivery / Pickup Toggle ──────────────────────
                  Container(
                    margin: EdgeInsets.fromLTRB(
                      Responsive.horizontalPadding(context),
                      Responsive.spacingSmall(context),
                      Responsive.horizontalPadding(context),
                      0,
                    ),
                    padding: EdgeInsets.all(
                      Responsive.spacingSmall(context) * 0.5,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(
                        Responsive.cardRadius(context),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () =>
                                ref.read(isPickupProvider.notifier).state =
                                    false,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: EdgeInsets.symmetric(
                                vertical: Responsive.spacingSmall(context),
                              ),
                              decoration: BoxDecoration(
                                color: !isPickup
                                    ? AppTheme.primaryColor
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(
                                  Responsive.cardRadius(context) - 2,
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.delivery_dining_rounded,
                                    size: 18,
                                    color: !isPickup
                                        ? Colors.white
                                        : Theme.of(
                                            context,
                                          ).colorScheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Delivery',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: Responsive.bodyText(context),
                                      color: !isPickup
                                          ? Colors.white
                                          : Theme.of(
                                              context,
                                            ).colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: GestureDetector(
                            onTap: () =>
                                ref.read(isPickupProvider.notifier).state =
                                    true,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              padding: EdgeInsets.symmetric(
                                vertical: Responsive.spacingSmall(context),
                              ),
                              decoration: BoxDecoration(
                                color: isPickup
                                    ? AppTheme.primaryColor
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(
                                  Responsive.cardRadius(context) - 2,
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.store_rounded,
                                    size: 18,
                                    color: isPickup
                                        ? Colors.white
                                        : Theme.of(
                                            context,
                                          ).colorScheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Pickup',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: Responsive.bodyText(context),
                                      color: isPickup
                                          ? Colors.white
                                          : Theme.of(
                                              context,
                                            ).colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),

                  // ── Address / Pickup Location ─────────────────────
                  if (isPickup)
                    Container(
                      margin: EdgeInsets.fromLTRB(
                        Responsive.horizontalPadding(context),
                        0,
                        Responsive.horizontalPadding(context),
                        0,
                      ),
                      padding: EdgeInsets.all(Responsive.cardPadding(context)),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(
                          Responsive.cardRadius(context),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.store_rounded,
                            color: Color(0xFF10B981),
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Pick up from',
                                  style: TextStyle(
                                    fontSize: Responsive.smallText(context),
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                Text(
                                  restaurant?.name ?? 'Restaurant',
                                  style: TextStyle(
                                    fontSize: Responsive.bodyText(context),
                                    fontWeight: FontWeight.w600,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurface,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    GestureDetector(
                      onTap: () =>
                          Navigator.pushNamed(context, '/address-book'),
                      child: Container(
                        margin: EdgeInsets.fromLTRB(
                          Responsive.horizontalPadding(context),
                          0,
                          Responsive.horizontalPadding(context),
                          0,
                        ),
                        padding: EdgeInsets.all(
                          Responsive.cardPadding(context),
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryColor.withValues(alpha: 0.07),
                          borderRadius: BorderRadius.circular(
                            Responsive.cardRadius(context),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.location_on_rounded,
                              color: AppTheme.primaryColor,
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Deliver to',
                                    style: TextStyle(
                                      fontSize: Responsive.smallText(context),
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  Text(
                                    deliveryAddress,
                                    style: TextStyle(
                                      fontSize: Responsive.bodyText(context),
                                      fontWeight: FontWeight.w600,
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onSurface,
                                    ),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                              size: 20,
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 8),

                  // Multi-restaurant banner
                  if (multiEnabled && isMultiRestaurant)
                    Container(
                      margin: EdgeInsets.fromLTRB(
                        Responsive.horizontalPadding(context),
                        0,
                        Responsive.horizontalPadding(context),
                        8,
                      ),
                      padding: EdgeInsets.symmetric(
                        horizontal: Responsive.spacingSmall(context),
                        vertical: Responsive.spacingSmall(context) * 0.6,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(
                          Responsive.cardRadius(context),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.restaurant_rounded,
                            color: AppTheme.primaryColor,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Multi-restaurant order – $restaurantCount restaurants',
                              style: TextStyle(
                                fontSize: Responsive.smallText(context),
                                fontWeight: FontWeight.w600,
                                color: AppTheme.primaryColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                  // Cart Items grouped by restaurant
                  if (multiEnabled && isMultiRestaurant)
                    ...cartNotifier.itemsByRestaurant.entries.map((entry) {
                      final restId = entry.key;
                      final items = entry.value;
                      final restSubtotal = cartNotifier.subtotalForRestaurant(
                        restId,
                      );
                      final restAsync = ref.watch(
                        restaurantByIdProvider(restId),
                      );
                      final restName =
                          restAsync.valueOrNull?.name ?? 'Restaurant';
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Restaurant section header
                          Container(
                            margin: EdgeInsets.fromLTRB(
                              Responsive.horizontalPadding(context),
                              4,
                              Responsive.horizontalPadding(context),
                              0,
                            ),
                            padding: EdgeInsets.symmetric(
                              horizontal: Responsive.spacingSmall(context),
                              vertical: Responsive.spacingSmall(context) * 0.6,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(
                                Responsive.cardRadius(context),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.store_rounded,
                                  size: 16,
                                  color: scheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    restName,
                                    overflow: TextOverflow.ellipsis,
                                    maxLines: 1,
                                    style: TextStyle(
                                      fontSize: Responsive.smallText(context),
                                      fontWeight: FontWeight.w700,
                                      color: scheme.onSurface,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${AppConstants.currencySymbol}${restSubtotal.toStringAsFixed(2)}',
                                  style: TextStyle(
                                    fontSize: Responsive.smallText(context),
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.priceColor,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                GestureDetector(
                                  onTap: () {
                                    showDialog<bool>(
                                      context: context,
                                      builder: (_) => AlertDialog(
                                        title: const Text('Remove restaurant?'),
                                        content: Text(
                                          'Remove all items from $restName?',
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.pop(context, false),
                                            child: const Text('Cancel'),
                                          ),
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.pop(context, true),
                                            child: const Text(
                                              'Remove',
                                              style: TextStyle(
                                                color: Colors.red,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ).then((confirmed) {
                                      if (confirmed == true) {
                                        ref
                                            .read(cartProvider.notifier)
                                            .removeRestaurantGroup(restId);
                                      }
                                    });
                                  },
                                  child: Icon(
                                    Icons.close,
                                    size: 16,
                                    color: Colors.red.shade400,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // Items under this restaurant
                          ...items.map(
                            (cartItem) => _CartItemWidget(
                              name: cartItem.menuItem.name,
                              imageUrl: cartItem.menuItem.imageUrl,
                              quantity: cartItem.quantity,
                              price: cartItem.menuItem.discountedPrice,
                              originalPrice: cartItem.menuItem.price,
                              customizationSummary: _buildCustomizationSummary(
                                cartItem,
                              ),
                              onRemove: () => ref
                                  .read(cartProvider.notifier)
                                  .removeItem(cartItem.menuItem.id),
                              onQuantityChanged: (q) => ref
                                  .read(cartProvider.notifier)
                                  .updateQuantity(cartItem.menuItem.id, q),
                            ),
                          ),
                        ],
                      );
                    })
                  else
                    ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: cartItems.length,
                      itemBuilder: (context, index) {
                        final cartItem = cartItems[index];
                        return _CartItemWidget(
                          name: cartItem.menuItem.name,
                          imageUrl: cartItem.menuItem.imageUrl,
                          quantity: cartItem.quantity,
                          price: cartItem.menuItem.discountedPrice,
                          originalPrice: cartItem.menuItem.price,
                          customizationSummary: _buildCustomizationSummary(
                            cartItem,
                          ),
                          onRemove: () => ref
                              .read(cartProvider.notifier)
                              .removeItem(cartItem.menuItem.id),
                          onQuantityChanged: (q) => ref
                              .read(cartProvider.notifier)
                              .updateQuantity(cartItem.menuItem.id, q),
                        );
                      },
                    ),
                  // AI recommendation banner
                  if (cartRecs.isNotEmpty)
                    _CartRecommendationBanner(recommendations: cartRecs),

                  // Price Breakdown
                  Container(
                    margin: EdgeInsets.all(
                      Responsive.horizontalPadding(context),
                    ),
                    padding: EdgeInsets.all(Responsive.cardPadding(context)),
                    decoration: BoxDecoration(
                      color: Theme.of(context).cardColor,
                      borderRadius: BorderRadius.circular(
                        Responsive.cardRadius(context),
                      ),
                    ),
                    child: Column(
                      children: [
                        // Group order discount banner
                        if (isGroupOrder) ...[
                          Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: Responsive.spacingSmall(context),
                              vertical: Responsive.spacingSmall(context) * 0.5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(
                                0xFF10B981,
                              ).withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(
                                Responsive.cardRadius(context) - 2,
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.groups_rounded,
                                  color: Color(0xFF10B981),
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Group Order – 40% delivery discount ($groupParticipantCount members)',
                                    style: TextStyle(
                                      fontSize: Responsive.smallText(context),
                                      fontWeight: FontWeight.w600,
                                      color: const Color(0xFF10B981),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                        // HotBite+ banner
                        if (subDeliveryFree) ...[
                          Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: Responsive.spacingSmall(context),
                              vertical: Responsive.spacingSmall(context) * 0.5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(
                                0xFF528BFF,
                              ).withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(
                                Responsive.cardRadius(context) - 2,
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.star_rounded,
                                  color: Color(0xFF528BFF),
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'HotBite+ Free Delivery Applied',
                                  style: TextStyle(
                                    fontSize: Responsive.smallText(context),
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF528BFF),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                        _PriceRow(
                          context.l10n.subtotal,
                          '${AppConstants.currencySymbol}${subtotal.toStringAsFixed(2)}',
                        ),
                        if (memberSavings > 0) ...[
                          const SizedBox(height: 8),
                          _PriceRow(
                            '⭐ HotBite+ Member Savings',
                            '−${AppConstants.currencySymbol}${memberSavings.toStringAsFixed(2)}',
                          ),
                        ],
                        const SizedBox(height: 8),
                        if (isGroupOrder) ...[
                          _PriceRow(
                            'Delivery (Group 40% off – $groupParticipantCount members)',
                            feeLoading
                                ? 'Calculating…'
                                : '${AppConstants.currencySymbol}${deliveryFee.toStringAsFixed(2)}',
                            valueColor: const Color(0xFF10B981),
                          ),
                        ] else if (isPickup)
                          // Hidden when the restaurant charges nothing to
                          // collect, which is most of them.
                          rawFee > 0
                              ? _PriceRow(
                                  subServiceDiscount > 0
                                      ? 'Pickup Fee (HotBite+ ${(activeSub!.serviceFeeDiscount * 100).toInt()}% off)'
                                      : 'Pickup Fee',
                                  '${AppConstants.currencySymbol}${rawFee.toStringAsFixed(2)}',
                                  valueColor: subServiceDiscount > 0
                                      ? const Color(0xFF528BFF)
                                      : const Color(0xFF10B981),
                                )
                              : const SizedBox.shrink()
                        else
                          _PriceRow(
                            subDeliveryFree
                                ? 'Delivery (HotBite+ FREE)'
                                : isMultiRestaurant
                                ? 'Delivery (per restaurant)${distanceKm != null ? ' – ${distanceKm.toStringAsFixed(1)} km' : ''}'
                                : 'Delivery${distanceKm != null ? ' (KM) – ${distanceKm.toStringAsFixed(1)} km' : ' (Base)'}',
                            feeLoading
                                ? 'Calculating…'
                                : subDeliveryFree
                                ? '\$0.00'
                                : '${AppConstants.currencySymbol}${deliveryFee.toStringAsFixed(2)}',
                            valueColor: subDeliveryFree
                                ? const Color(0xFF528BFF)
                                : null,
                          ),
                        const SizedBox(height: 8),
                        _PriceRow(
                          'Service Fee',
                          '${AppConstants.currencySymbol}${platformServiceFee.toStringAsFixed(2)}',
                        ),
                        if (multiEnabled && isMultiRestaurant) ...[
                          const SizedBox(height: 8),
                          _PriceRow(
                            'Multi-stop Fee (${restaurantCount - 1} extra stop${restaurantCount - 1 > 1 ? 's' : ''})',
                            '${AppConstants.currencySymbol}${totalExtraStopFee.toStringAsFixed(2)}',
                          ),
                        ],
                        if (tax > 0) ...[
                          const SizedBox(height: 8),
                          _PriceRow(
                            'Tax (${(effectiveTaxRate * 100).toStringAsFixed(0)}%)',
                            '${AppConstants.currencySymbol}${tax.toStringAsFixed(2)}',
                          ),
                        ],
                        Divider(color: scheme.outlineVariant, height: 16),
                        _PriceRow(
                          'Total',
                          '${AppConstants.currencySymbol}${total.toStringAsFixed(2)}',
                          isBold: true,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 8),
                ],
              ),
            ),

      // Pinned to the bottom of the SCREEN via bottomNavigationBar rather than
      // a Positioned inside a Stack. The Stack sized itself to the scroll
      // view's content, so with a short cart "bottom: 0" landed mid-screen with
      // dead space beneath it, and the total scrolled out of sight — on the one
      // screen where the amount should always be visible.
      bottomNavigationBar: cartItems.isEmpty
          ? null
          : _CheckoutBar(
              total: total,
              onPressed: () => Navigator.pushNamed(
                context,
                isMultiRestaurant ? '/multi-restaurant-checkout' : '/checkout',
              ),
            ),
    );
  }
}

/// Sticky cart footer: the amount payable and the single action that spends it.
class _CheckoutBar extends StatelessWidget {
  const _CheckoutBar({required this.total, required this.onPressed});

  final double total;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Total',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    '${AppConstants.currencySymbol}${total.toStringAsFixed(2)}',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: scheme.onSurface,
                      letterSpacing: -0.5,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: ElevatedButton(
                  onPressed: onPressed,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 0,
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'Proceed to Checkout',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                          letterSpacing: 0.1,
                        ),
                      ),
                      SizedBox(width: 8),
                      Icon(Icons.arrow_forward_rounded, size: 19),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CartItemWidget extends StatelessWidget {
  final String name;
  final String? imageUrl;
  final int quantity;
  final double price;
  final double? originalPrice;
  final String? customizationSummary;
  final VoidCallback onRemove;
  final Function(int) onQuantityChanged;

  const _CartItemWidget({
    required this.name,
    this.imageUrl,
    required this.quantity,
    required this.price,
    this.originalPrice,
    this.customizationSummary,
    required this.onRemove,
    required this.onQuantityChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: EdgeInsets.symmetric(
        horizontal: Responsive.horizontalPadding(context),
        vertical: Responsive.spacing(context) * 0.375,
      ),
      padding: EdgeInsets.all(Responsive.cardPadding(context)),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(Responsive.cardRadius(context)),
        border: Border.all(color: Theme.of(context).dividerColor, width: 0.7),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(
                Responsive.cardRadius(context) - 2,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(
                Responsive.cardRadius(context) - 2,
              ),
              child: AppCachedImage(
                url: imageUrl?.isNotEmpty == true ? imageUrl : null,
                decodeWidth: 120,
              ),
            ),
          ),
          const SizedBox(width: 12),
          // Name spans the full remaining width; price + controls sit below it.
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: Responsive.bodyText(context),
                        ),
                      ),
                    ),
                    SizedBox(
                      height: 32,
                      width: 32,
                      child: IconButton(
                        icon: const Icon(Icons.close, size: 18, color: Colors.red),
                        onPressed: onRemove,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                    ),
                  ],
                ),
                if (customizationSummary != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    customizationSummary!,
                    style: TextStyle(
                      fontSize: Responsive.smallText(context),
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        runSpacing: 2,
                        children: [
                          if (originalPrice != null && originalPrice! > price)
                            Text(
                              '${AppConstants.currencySymbol}${(originalPrice! * quantity).toStringAsFixed(2)}',
                              style: TextStyle(
                                fontSize: Responsive.smallText(context),
                                color: Theme.of(context).colorScheme.onSurfaceVariant,
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                          Text(
                            '${AppConstants.currencySymbol}${(price * quantity).toStringAsFixed(2)}',
                            style: TextStyle(
                              color: AppTheme.priceColor,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: Theme.of(context).dividerColor),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.remove, size: 16),
                            onPressed: () => onQuantityChanged(quantity - 1),
                            constraints: const BoxConstraints(
                              minHeight: 28,
                              minWidth: 28,
                            ),
                            padding: EdgeInsets.zero,
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Text('$quantity'),
                          ),
                          IconButton(
                            icon: const Icon(Icons.add, size: 16),
                            onPressed: () => onQuantityChanged(quantity + 1),
                            constraints: const BoxConstraints(
                              minHeight: 28,
                              minWidth: 28,
                            ),
                            padding: EdgeInsets.zero,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PriceRow extends StatelessWidget {
  final String label;
  final String value;
  final bool isBold;
  final Color? valueColor;

  const _PriceRow(
    this.label,
    this.value, {
    this.isBold = false,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: isBold
                  ? Responsive.bodyText(context)
                  : Responsive.smallText(context),
              fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
              color: Theme.of(
                context,
              ).colorScheme.onSurface.withValues(alpha: isBold ? 1.0 : 0.75),
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: TextStyle(
            fontSize: isBold
                ? Responsive.bodyText(context)
                : Responsive.smallText(context),
            fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
            color: valueColor ?? Theme.of(context).colorScheme.onSurface,
          ),
        ),
      ],
    );
  }
}

// ── AI Cart Recommendation Banner ─────────────────────────────────────────────

class _CartRecommendationBanner extends StatelessWidget {
  final List<CartRecommendation> recommendations;
  const _CartRecommendationBanner({required this.recommendations});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            AppTheme.primaryColor.withValues(alpha: 0.08),
            AppTheme.primaryColor.withValues(alpha: 0.03),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.primaryColor.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: Row(
              children: [
                Icon(
                  Icons.auto_awesome_rounded,
                  size: 16,
                  color: AppTheme.primaryColor,
                ),
                const SizedBox(width: 6),
                Text(
                  'Add from a nearby restaurant',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: AppTheme.primaryColor,
                  ),
                ),
              ],
            ),
          ),

          // Restaurant cards
          ...recommendations.map((rec) => _RecommendationCard(rec: rec)),

          const SizedBox(height: 4),
        ],
      ),
    );
  }
}

class _RecommendationCard extends StatelessWidget {
  final CartRecommendation rec;
  const _RecommendationCard({required this.rec});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return InkWell(
      onTap: () => Navigator.pushNamed(
        context,
        '/restaurant-detail',
        arguments: rec.restaurantId,
      ),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
        child: Row(
          children: [
            // Thumbnail
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: rec.imageUrl != null && rec.imageUrl!.isNotEmpty
                  ? AppCachedImage(url: rec.imageUrl, width: 52, height: 52)
                  : _PlaceholderThumb(),
            ),
            const SizedBox(width: 12),

            // Info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    rec.restaurantName,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    rec.reason,
                    style: TextStyle(
                      fontSize: 11,
                      color: scheme.onSurfaceVariant,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      if (rec.rating != null) ...[
                        const Icon(
                          Icons.star_rounded,
                          size: 12,
                          color: Color(0xFFF59E0B),
                        ),
                        const SizedBox(width: 2),
                        Text(
                          rec.rating!.toStringAsFixed(1),
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      if (rec.distanceKm != null) ...[
                        Icon(
                          Icons.place_outlined,
                          size: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          '${rec.distanceKm!.toStringAsFixed(1)} km',
                          style: TextStyle(
                            fontSize: 11,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      if (rec.estimatedDeliveryTime != null)
                        Text(
                          '${rec.estimatedDeliveryTime} min',
                          style: TextStyle(
                            fontSize: 11,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),

            // CTA arrow
            Icon(
              Icons.arrow_forward_ios_rounded,
              size: 14,
              color: AppTheme.primaryColor,
            ),
          ],
        ),
      ),
    );
  }
}

class _PlaceholderThumb extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
    width: 52,
    height: 52,
    decoration: BoxDecoration(
      color: AppTheme.primaryColor.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Icon(
      Icons.restaurant_rounded,
      color: AppTheme.primaryColor,
      size: 24,
    ),
  );
}
