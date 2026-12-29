import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../config/app_constants.dart';
import '../../../widgets/common/smart_home_widgets.dart' show appClosureProvider;
import '../../../models/user/address_model.dart';
import '../../../models/ordering/order_model.dart';
import '../../../providers/auth_user/address_provider.dart';
import '../../../providers/auth_user/auth_provider.dart';
import '../../../providers/auth_user/user_provider.dart';
import '../../../providers/money/wallet_provider.dart';
import '../../../providers/money/payment_provider.dart';
import '../../../providers/platform/feature_providers.dart';
import '../../../providers/delivery/delivery_region_provider.dart';
import '../../../providers/rewards/loyalty_provider.dart';
import '../../../models/money/saved_card_model.dart';
import '../../../utils/app_feedback_widgets.dart';
import '../../../utils/friendly_error.dart';
import 'web_customer_cards_page.dart';

class WebCustomerCheckoutPage extends ConsumerStatefulWidget {
  final VoidCallback onBack;
  final VoidCallback onOrderPlaced;

  const WebCustomerCheckoutPage({
    super.key,
    required this.onBack,
    required this.onOrderPlaced,
  });

  @override
  ConsumerState<WebCustomerCheckoutPage> createState() => _WebCustomerCheckoutPageState();
}

class _WebCustomerCheckoutPageState extends ConsumerState<WebCustomerCheckoutPage> {
  String _paymentMethod = 'cash';
  String? _selectedAddressId;
  String? _selectedCardId; // verified saved card chosen for 'stripe' payment
  final _addressCtrl   = TextEditingController();
  final _notesCtrl     = TextEditingController();
  final _promoCtrl     = TextEditingController();
  final _customTipCtrl = TextEditingController();
  double _tip = 0;
  bool _placingOrder = false;
  bool _promoApplied = false;
  String? _promoError;
  bool _contactless = false;
  DateTime? _scheduledFor;
  bool _priorityDelivery = false;
  bool _isPickup = false;

  List<double> get _presetTips => AppConstants.presetTips;

  @override
  void dispose() {
    _addressCtrl.dispose();
    _notesCtrl.dispose();
    _promoCtrl.dispose();
    _customTipCtrl.dispose();
    super.dispose();
  }

  Widget _tipChip(String label, bool selected, VoidCallback onTap) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: selected ? const Color(0xFF10B981) : Colors.white,
              border: Border.all(color: selected ? const Color(0xFF10B981) : const Color(0xFFE2E8F0)),
              borderRadius: BorderRadius.circular(10),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : const Color(0xFF475569))),
            ),
          ),
        ),
      ),
    );
  }

  Widget _typeChip(String label, IconData icon, bool selected, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: selected ? const Color(0xFF155EEF).withValues(alpha: 0.08) : Colors.white,
            border: Border.all(color: selected ? const Color(0xFF155EEF) : const Color(0xFFE2E8F0), width: selected ? 1.5 : 1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, size: 18, color: selected ? const Color(0xFF155EEF) : const Color(0xFF94A3B8)),
            const SizedBox(width: 8),
            Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700,
                color: selected ? const Color(0xFF155EEF) : const Color(0xFF475569))),
          ]),
        ),
      ),
    );
  }

  Widget _scheduleChip(String label, bool selected, VoidCallback? onTap) {
    final disabled = onTap == null;
    final bg = selected
        ? const Color(0xFF155EEF)
        : (disabled ? const Color(0xFFF1F5F9) : Colors.white);
    final fg = selected
        ? Colors.white
        : (disabled ? const Color(0xFFCBD5E1) : const Color(0xFF475569));
    return Opacity(
      opacity: disabled && !selected ? 0.7 : 1,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          decoration: BoxDecoration(
            color: bg,
            border: Border.all(color: selected ? const Color(0xFF155EEF) : const Color(0xFFE2E8F0)),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(selected ? Icons.schedule_rounded : Icons.flash_on_rounded, size: 15, color: fg),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: fg)),
          ]),
        ),
      ),
    );
  }

  String _formatSchedule(DateTime dt) {
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final ampm = dt.hour < 12 ? 'AM' : 'PM';
    final m = dt.minute.toString().padLeft(2, '0');
    final months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return '${months[dt.month - 1]} ${dt.day}, $h:$m $ampm';
  }

  Future<void> _pickSchedule() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _scheduledFor ?? now.add(const Duration(hours: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 7)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_scheduledFor ?? now.add(const Duration(hours: 1))),
    );
    if (time == null || !mounted) return;
    final picked = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    if (picked.isBefore(now)) {
      AppSnackbar.warning(context, 'Please choose a future time.');
      return;
    }
    setState(() => _scheduledFor = picked);
  }

  Future<void> _placeOrder() async {
    final userId = ref.read(currentUserIdProvider);
    if (userId == null) return;

    final cart = ref.read(cartProvider);
    if (cart.isEmpty) return;

    final restaurantId = cart.first.menuItem.restaurantId;
    final currentUser  = ref.read(currentUserProvider);

    // Resolve delivery address
    final addresses = ref.read(userAddressesProvider(userId)).valueOrNull ?? [];
    UserAddress? selectedAddr;
    if (_selectedAddressId != null) {
      selectedAddr = addresses.firstWhere((a) => a.id == _selectedAddressId,
          orElse: () => addresses.first);
    } else if (addresses.isNotEmpty) {
      selectedAddr = addresses.firstWhere((a) => a.isDefault, orElse: () => addresses.first);
    }
    final deliveryAddress = selectedAddr?.address ?? _addressCtrl.text.trim();
    final deliveryLat     = selectedAddr?.latitude  ?? currentUser?.latitude  ?? 0.0;
    final deliveryLng     = selectedAddr?.longitude ?? currentUser?.longitude ?? 0.0;

    if (!_isPickup && deliveryAddress.isEmpty) {
      AppSnackbar.error(context, 'Please enter a delivery address');
      return;
    }

    // Wallet balance check
    if (_paymentMethod == 'wallet') {
      final walletBalance = ref.read(walletBalanceStreamProvider).valueOrNull?.availableBalance ?? 0;
      final subtotal = ref.read(cartSubtotalProvider);
      if (walletBalance < subtotal) {
        AppSnackbar.error(context,
            'Insufficient wallet balance (${AppConstants.currencySymbol}${walletBalance.toStringAsFixed(2)}). '
            'Please top up or choose another payment method.');
        return;
      }
    }

    // Card payment: resolve the verified saved card to charge. The server
    // (place-order) charges it off-session, exactly like the mobile app.
    String? savedCardPmId;
    if (_paymentMethod == 'stripe') {
      final card = _resolveSelectedCard(userId);
      savedCardPmId = card?.stripePaymentMethodId;
      if (card == null || savedCardPmId == null || savedCardPmId.isEmpty) {
        AppSnackbar.warning(context,
            'Add and verify a card under Payment Cards to pay by card.');
        return;
      }
    }

    setState(() => _placingOrder = true);

    try {
      // Refresh session (best-effort, don't block on failure)
      try { await Supabase.instance.client.auth.refreshSession(); } catch (_) {}

      final orderService = ref.read(orderServiceProvider);
      final calcService  = ref.read(orderCalculationServiceProvider);

      // Build items payload for server calculation
      final serverItems = cart.map((c) => <String, dynamic>{
        'menu_item_id': c.menuItem.id,
        'quantity': c.quantity,
        'side_ids': c.selectedSides.map((s) => s.id).toList(),
        'choice_ids': c.selectedOptions.values
            .expand((choices) => choices)
            .map((o) => o.id)
            .toList(),
      }).toList();

      final redeemPoints = ref.read(redeemPointsProvider);
      final priorityCfg  = ref.read(priorityDeliveryConfigProvider).valueOrNull;
      final priorityFee  = (!_isPickup && _priorityDelivery && (priorityCfg?.available ?? false))
          ? (priorityCfg?.fee ?? 0.0) : 0.0;

      // Server-verified pricing
      final breakdown = await calcService.calculate(
        restaurantId: restaurantId,
        userId: userId,
        items: serverItems,
        promoCode: _promoApplied && _promoCtrl.text.trim().isNotEmpty ? _promoCtrl.text.trim() : null,
        redeemPoints: redeemPoints,
        driverTip: _tip,
        paymentMethod: _paymentMethod,
        isPickup: _isPickup,
        deliveryLatitude: deliveryLat != 0 ? deliveryLat : null,
        deliveryLongitude: deliveryLng != 0 ? deliveryLng : null,
      );

      final double subtotal    = breakdown?.subtotal    ?? ref.read(cartSubtotalProvider);
      final double deliveryFee = breakdown?.deliveryFee ?? 3.0;
      final double tax         = breakdown?.taxAmount   ?? 0.0;
      final double discount    = breakdown?.promoDiscount ?? 0.0;
      final double total       = (breakdown?.grandTotal  ?? (subtotal + deliveryFee + tax - discount + _tip)) + priorityFee;

      // Build OrderItem list
      const uuid = Uuid();
      final orderItems = cart.map((c) => OrderItem(
        id: uuid.v4(),
        menuItemId: c.menuItem.id,
        itemName: c.menuItem.name,
        price: c.menuItem.discountedPrice,
        quantity: c.quantity,
        notes: c.notes,
      )).toList();

      final order = await orderService.createOrder(
        userId: userId,
        restaurantId: restaurantId,
        items: orderItems,
        subtotal: subtotal,
        deliveryFee: deliveryFee,
        taxAmount: tax,
        discount: discount > 0 ? discount.toDouble() : null,
        totalAmount: total,
        deliveryAddress: deliveryAddress,
        deliveryLatitude: deliveryLat,
        deliveryLongitude: deliveryLng,
        notes: _notesCtrl.text.trim().isNotEmpty ? _notesCtrl.text.trim() : null,
        paymentMethod: _paymentMethod,
        savedCardPaymentMethodId: savedCardPmId,
        driverTip: _tip > 0 ? _tip : null,
        promoCode: _promoApplied && _promoCtrl.text.trim().isNotEmpty ? _promoCtrl.text.trim() : null,
        contactlessDelivery: _contactless,
        scheduledFor: _scheduledFor,
        isPickup: _isPickup,
        priorityFee: priorityFee,
      );
      ref.read(redeemPointsProvider.notifier).state = 0;

      if (order == null) throw Exception('Order could not be created. Please try again.');

      ref.read(cartProvider.notifier).clearCart();

      if (!mounted) return;
      setState(() => _placingOrder = false);
      _showSuccess(order.id);

    } catch (e) {
      if (!mounted) return;
      setState(() => _placingOrder = false);
      AppSnackbar.error(context, friendlyError(e));
    }
  }

  void _showSuccess(String orderId) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 72, height: 72,
            decoration: const BoxDecoration(color: Color(0xFF10B981), shape: BoxShape.circle),
            child: const Icon(Icons.check_rounded, color: Colors.white, size: 40),
          ),
          const SizedBox(height: 16),
          const Text('Order Placed!', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Color(0xFF1E293B))),
          const SizedBox(height: 8),
          Text('Order #${orderId.substring(0, 8).toUpperCase()}', style: const TextStyle(fontSize: 13, color: Color(0xFF64748B))),
          const SizedBox(height: 4),
          const Text('Your order has been sent to the restaurant.', textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: Color(0xFF64748B))),
        ]),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () { Navigator.pop(context); widget.onOrderPlaced(); },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Track Order', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final userId      = ref.watch(currentUserIdProvider);
    final cart        = ref.watch(cartProvider);
    final subtotal    = ref.watch(cartSubtotalProvider);
    final walletAsync = ref.watch(walletBalanceStreamProvider);
    final addrAsync   = userId != null ? ref.watch(userAddressesProvider(userId)) : null;

    // Resolve the delivery address/coords the same way _placeOrder does, so the
    // live breakdown is calculated for the address that will actually be used.
    final currentUser = ref.watch(currentUserProvider);
    final addresses   = addrAsync?.valueOrNull ?? [];
    UserAddress? selectedAddr;
    if (_selectedAddressId != null && addresses.isNotEmpty) {
      selectedAddr = addresses.firstWhere((a) => a.id == _selectedAddressId,
          orElse: () => addresses.first);
    } else if (addresses.isNotEmpty) {
      selectedAddr =
          addresses.firstWhere((a) => a.isDefault, orElse: () => addresses.first);
    }
    final delLat = selectedAddr?.latitude  ?? currentUser?.latitude  ?? 0.0;
    final delLng = selectedAddr?.longitude ?? currentUser?.longitude ?? 0.0;
    final restaurantId = cart.isNotEmpty ? cart.first.menuItem.restaurantId : '';
    final hasCoords = delLat != 0 && delLng != 0;

    // ── Breakdown computed with the SAME providers/math as the mobile
    // checkout, so the web shows identical figures. ──────────────────────────
    final restaurantObj = restaurantId.isNotEmpty
        ? ref.watch(restaurantByIdProvider(restaurantId)).valueOrNull
        : null;

    // Delivery fee: distance-based, via deliveryFeeProvider (same as mobile).
    // Pickup orders pay no delivery fee.
    final feeKey = (!_isPickup && hasCoords)
        ? '$restaurantId|$delLat|$delLng|${restaurantObj?.latitude ?? ''}|${restaurantObj?.longitude ?? ''}|${restaurantObj?.deliveryFee ?? ''}'
        : '';
    final feeAsync = feeKey.isNotEmpty
        ? ref.watch(deliveryFeeProvider(feeKey))
        : const AsyncValue.data(null);
    final feeLoading = feeKey.isNotEmpty && feeAsync.isLoading;
    final deliveryFee = _isPickup ? 0.0 : (feeAsync.valueOrNull?.deliveryFee ?? AppConstants.defaultDeliveryFee);

    // Tax (GCT) is charged on the delivery fee using the zone rate (same as mobile).
    final zoneTax = (!_isPickup && hasCoords) ? ref.watch(zoneTaxProvider('$delLat|$delLng')).valueOrNull : null;
    final tax = deliveryFee * (zoneTax?.taxRate ?? 0.0);

    // Platform service fee (same formula as mobile).
    final serviceFee = AppConstants.calculateServiceFee(subtotal, otherCharges: deliveryFee);

    // Loyalty points redemption (server-authoritative; shown for parity).
    final loyaltyAccount = userId != null ? ref.watch(loyaltyAccountProvider(userId)).valueOrNull : null;
    final redeemPoints = ref.watch(redeemPointsProvider);
    final loyaltyDiscount = redeemPoints * AppConstants.loyaltyPointValue;

    // Customer Priority Delivery (opt-in paid upgrade; not for pickup).
    final priorityCfg = ref.watch(priorityDeliveryConfigProvider).valueOrNull;
    final priorityAvailable = !_isPickup && (priorityCfg?.available ?? false);
    final priorityFee = (_priorityDelivery && priorityAvailable) ? (priorityCfg?.fee ?? 0.0) : 0.0;

    final total = (subtotal + deliveryFee + serviceFee + tax + _tip + priorityFee - loyaltyDiscount)
        .clamp(0.0, double.infinity);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(children: [
            IconButton(
              icon: const Icon(Icons.arrow_back_rounded),
              onPressed: widget.onBack,
              style: IconButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFF1E293B),
              ),
            ),
            const SizedBox(width: 12),
            const Text('Checkout', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: Color(0xFF1E293B))),
          ]),
          const SizedBox(height: 24),

          // Two column layout
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Left col
              Expanded(
                flex: 3,
                child: Column(children: [
                  // Cart Items
                  _Section(
                    title: 'Your Items (${cart.length})',
                    child: Column(children: cart.map((c) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(children: [
                        Container(
                          width: 48, height: 48,
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF3ED),
                            borderRadius: BorderRadius.circular(8),
                            image: c.menuItem.imageUrl != null
                                ? DecorationImage(image: NetworkImage(c.menuItem.imageUrl!), fit: BoxFit.cover)
                                : null,
                          ),
                          child: c.menuItem.imageUrl == null
                              ? const Icon(Icons.fastfood_rounded, color: Color(0xFF155EEF), size: 22)
                              : null,
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(c.menuItem.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF1E293B))),
                          if (c.selectedSides.isNotEmpty)
                            Text(c.selectedSides.map((s) => s.name).join(', '),
                                style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
                        ])),
                        Text('x${c.quantity}', style: const TextStyle(fontSize: 13, color: Color(0xFF64748B))),
                        const SizedBox(width: 16),
                        Text('${AppConstants.currencySymbol}${(c.menuItem.discountedPrice * c.quantity).toStringAsFixed(2)}',
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFF1E293B))),
                      ]),
                    )).toList()),
                  ),
                  const SizedBox(height: 16),

                  // Delivery / Pickup toggle
                  _Section(
                    title: 'Order Type',
                    child: Row(children: [
                      _typeChip('Delivery', Icons.delivery_dining_rounded, !_isPickup,
                          () => setState(() => _isPickup = false)),
                      const SizedBox(width: 10),
                      _typeChip('Pickup', Icons.store_rounded, _isPickup,
                          () => setState(() => _isPickup = true)),
                    ]),
                  ),
                  const SizedBox(height: 16),

                  // Pickup location (shown when pickup)
                  if (_isPickup)
                    _Section(
                      title: 'Pickup Location',
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981).withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.25)),
                        ),
                        child: Row(children: [
                          const Icon(Icons.store_rounded, color: Color(0xFF10B981), size: 18),
                          const SizedBox(width: 10),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(restaurantObj?.name ?? 'Restaurant',
                                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF1E293B))),
                            if (restaurantObj?.address != null)
                              Text(restaurantObj!.address!,
                                  style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                          ])),
                        ]),
                      ),
                    ),

                  // Delivery address (hidden for pickup)
                  if (!_isPickup)
                  _Section(
                    title: 'Delivery Address',
                    child: addrAsync == null
                        ? _addressInput()
                        : addrAsync.when(
                            loading: () => const AppLoadingIndicator(),
                            error: (_, __) => _addressInput(),
                            data: (addrs) => addrs.isEmpty
                                ? _addressInput()
                                : Column(children: [
                                    ...addrs.map((a) {
                                      final effectiveSelected = (_selectedAddressId == a.id) ||
                                          (_selectedAddressId == null && a.isDefault);
                                      return GestureDetector(
                                        onTap: () => setState(() => _selectedAddressId = a.id),
                                        child: Container(
                                          margin: const EdgeInsets.only(bottom: 8),
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: effectiveSelected
                                                ? const Color(0xFF155EEF).withValues(alpha: 0.05)
                                                : const Color(0xFFF8FAFC),
                                            borderRadius: BorderRadius.circular(10),
                                            border: Border.all(
                                              color: effectiveSelected
                                                  ? const Color(0xFF155EEF)
                                                  : const Color(0xFFE2E8F0),
                                              width: effectiveSelected ? 1.5 : 1,
                                            ),
                                          ),
                                          child: Row(children: [
                                            Icon(Icons.location_on_rounded, size: 18,
                                                color: effectiveSelected ? const Color(0xFF155EEF) : const Color(0xFF94A3B8)),
                                            const SizedBox(width: 10),
                                            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                              Text(a.address, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: Color(0xFF1E293B))),
                                              Text(a.label, style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8))),
                                            ])),
                                            if (effectiveSelected) const Icon(Icons.check_circle_rounded, size: 18, color: Color(0xFF155EEF)),
                                          ]),
                                        ),
                                      );
                                    }),
                                    const Divider(height: 16),
                                    _addressInput(hint: 'Or enter a different address...'),
                                  ]),
                          ),
                  ),
                  const SizedBox(height: 16),

                  // Payment method
                  _Section(
                    title: 'Payment Method',
                    child: Column(children: [
                      _PaymentOption(
                        value: 'cash',
                        groupValue: _paymentMethod,
                        label: 'Cash on Delivery',
                        subtitle: 'Pay when your order arrives',
                        icon: Icons.payments_outlined,
                        onChanged: (v) => setState(() => _paymentMethod = v!),
                      ),
                      const SizedBox(height: 8),
                      walletAsync.when(
                        loading: () => const SizedBox.shrink(),
                        error: (_, __) => const SizedBox.shrink(),
                        data: (wallet) => _PaymentOption(
                          value: 'wallet',
                          groupValue: _paymentMethod,
                          label: 'Wallet',
                          subtitle: 'Balance: ${AppConstants.currencySymbol}${(wallet?.availableBalance ?? 0).toStringAsFixed(2)}',
                          icon: Icons.account_balance_wallet_outlined,
                          onChanged: (v) => setState(() => _paymentMethod = v!),
                        ),
                      ),
                      const SizedBox(height: 8),
                      // ── Card payment: charges a verified saved card (same
                      // server off-session flow as mobile). ─────────────────
                      _PaymentOption(
                        value: 'stripe',
                        groupValue: _paymentMethod,
                        label: 'Credit / Debit Card',
                        subtitle: 'Pay now with a saved card',
                        icon: Icons.credit_card_rounded,
                        onChanged: (v) => setState(() => _paymentMethod = v!),
                      ),
                      if (_paymentMethod == 'stripe') _cardPicker(userId),
                    ]),
                  ),
                  const SizedBox(height: 16),

                  // Driver tip (presets + custom, same as mobile)
                  if (!_isPickup) ...[
                    _Section(
                      title: 'Tip Your Driver',
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('100% goes directly to your driver',
                            style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8))),
                        const SizedBox(height: 10),
                        Row(children: [
                          _tipChip('None', _tip == 0, () => setState(() { _tip = 0; _customTipCtrl.clear(); })),
                          ..._presetTips.map((amount) {
                            final selected = _tip == amount;
                            return _tipChip(
                              '${AppConstants.currencySymbol}${amount.toStringAsFixed(0)}',
                              selected,
                              () => setState(() { _tip = selected ? 0 : amount; _customTipCtrl.clear(); }),
                            );
                          }),
                        ]),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _customTipCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: InputDecoration(
                            prefixText: '${AppConstants.currencySymbol} ',
                            hintText: 'Custom tip amount',
                            hintStyle: const TextStyle(color: Color(0xFFCBD5E1)),
                            isDense: true,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFF155EEF), width: 1.5)),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          ),
                          onChanged: (val) {
                            final parsed = double.tryParse(val);
                            setState(() => _tip = (parsed != null && parsed > 0) ? parsed : 0);
                          },
                        ),
                      ]),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Promo code
                  _Section(
                    title: 'Promo Code',
                    child: Row(children: [
                      Expanded(
                        child: TextField(
                          controller: _promoCtrl,
                          onChanged: (_) => setState(() { _promoApplied = false; _promoError = null; }),
                          decoration: InputDecoration(
                            hintText: 'Enter promo code',
                            hintStyle: const TextStyle(color: Color(0xFFCBD5E1)),
                            errorText: _promoError,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFF155EEF), width: 1.5)),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton(
                        onPressed: () {
                          if (_promoCtrl.text.trim().isEmpty) return;
                          setState(() { _promoApplied = true; _promoError = null; });
                          AppSnackbar.show(context, message: 'Promo applied — discount calculated at checkout', type: AppSnackbarType.success);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1E293B),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: Text(_promoApplied ? 'Applied ✓' : 'Apply'),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 16),

                  // Notes
                  _Section(
                    title: 'Special Instructions',
                    child: TextField(
                      controller: _notesCtrl,
                      maxLines: 2,
                      decoration: InputDecoration(
                        hintText: 'e.g. No onions, extra sauce...',
                        hintStyle: const TextStyle(color: Color(0xFFCBD5E1)),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFF155EEF), width: 1.5)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Contactless delivery
                  _Section(
                    title: 'Contactless Delivery',
                    child: GestureDetector(
                      onTap: () => setState(() => _contactless = !_contactless),
                      child: Row(children: [
                        Icon(_contactless ? Icons.check_circle_rounded : Icons.circle_outlined,
                            size: 22, color: _contactless ? const Color(0xFF155EEF) : const Color(0xFFCBD5E1)),
                        const SizedBox(width: 12),
                        const Expanded(child: Text('Leave my order at the door',
                            style: TextStyle(fontSize: 14, color: Color(0xFF334155)))),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Schedule for later. When the restaurant is closed, ASAP is
                  // disabled and the order is forced to a scheduled slot (same
                  // rule as the mobile app).
                  Builder(builder: (context) {
                    // Platform-wide "closed today" (admin App Closure) counts as
                    // closed here too, so ASAP is disabled and a scheduled slot is
                    // forced — matching the store-hours rule.
                    final appClosedToday = ref.watch(appClosureProvider).maybeWhen(
                          data: (c) => c['closed_today'] == true,
                          orElse: () => false,
                        );
                    final isClosed = appClosedToday ||
                        (restaurantObj != null && !restaurantObj.isCurrentlyOpen);
                    if (isClosed && _scheduledFor == null) {
                      final earliest = restaurantObj?.nextSchedulableTime;
                      if (earliest != null) {
                        Future.microtask(() {
                          if (mounted && _scheduledFor == null) {
                            setState(() => _scheduledFor = earliest);
                          }
                        });
                      }
                    }
                    return _Section(
                      title: _isPickup ? 'Pickup Time' : 'Delivery Time',
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        if (isClosed) ...[
                          Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFF6B5A).withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: const Color(0xFFFF6B5A).withValues(alpha: 0.3)),
                            ),
                            child: Text(
                              'This restaurant is currently closed. ${restaurantObj?.nextOpenLabel ?? ''}. Your order will be scheduled.',
                              style: const TextStyle(fontSize: 12.5, color: Color(0xFFC2410C), fontWeight: FontWeight.w500),
                            ),
                          ),
                        ],
                        Row(children: [
                          _scheduleChip(
                            'ASAP',
                            _scheduledFor == null && !isClosed,
                            isClosed ? null : () => setState(() => _scheduledFor = null),
                          ),
                          const SizedBox(width: 8),
                          _scheduleChip(
                            _scheduledFor == null ? 'Schedule' : _formatSchedule(_scheduledFor!),
                            _scheduledFor != null || isClosed,
                            _pickSchedule,
                          ),
                        ]),
                      ]),
                    );
                  }),

                  // Loyalty points
                  if (loyaltyAccount != null && loyaltyAccount.points > 0) ...[
                    const SizedBox(height: 16),
                    _Section(
                      title: 'Loyalty Points',
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(child: Text(
                            'You have ${loyaltyAccount.points} pts (= ${AppConstants.currencySymbol}${loyaltyAccount.redemptionValue.toStringAsFixed(2)})',
                            style: const TextStyle(fontSize: 13, color: Color(0xFF334155)))),
                          Switch(
                            value: redeemPoints > 0,
                            activeThumbColor: const Color(0xFF6366F1),
                            onChanged: (v) {
                              final maxPts = (loyaltyAccount.maxRedeemable(subtotal) / AppConstants.loyaltyPointValue).floor();
                              ref.read(redeemPointsProvider.notifier).state = v ? maxPts : 0;
                            },
                          ),
                        ]),
                        if (redeemPoints > 0)
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(color: const Color(0xFF6366F1).withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
                            child: Text('Redeeming $redeemPoints pts = ${AppConstants.currencySymbol}${loyaltyDiscount.toStringAsFixed(2)} off',
                                style: const TextStyle(fontSize: 12, color: Color(0xFF6366F1), fontWeight: FontWeight.w600)),
                          ),
                      ]),
                    ),
                  ],

                  // Priority delivery
                  if (priorityAvailable) ...[
                    const SizedBox(height: 16),
                    _Section(
                      title: 'Delivery Speed',
                      child: GestureDetector(
                        onTap: () => setState(() => _priorityDelivery = !_priorityDelivery),
                        child: Row(children: [
                          Icon(_priorityDelivery ? Icons.check_circle_rounded : Icons.circle_outlined,
                              size: 22, color: _priorityDelivery ? const Color(0xFF155EEF) : const Color(0xFFCBD5E1)),
                          const SizedBox(width: 12),
                          const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('Priority Delivery ⚡', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF334155))),
                            Text('Your order is prioritized for faster delivery', style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
                          ])),
                          Text('+${AppConstants.currencySymbol}${(priorityCfg?.fee ?? 0).toStringAsFixed(0)}',
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF155EEF))),
                        ]),
                      ),
                    ),
                  ],
                ]),
              ),

              const SizedBox(width: 24),

              // Right col — Order summary
              SizedBox(
                width: 300,
                child: _Section(
                  title: 'Order Summary',
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _SummaryRow('Subtotal', '${AppConstants.currencySymbol}${subtotal.toStringAsFixed(2)}'),
                    const SizedBox(height: 8),
                    if (!_isPickup) ...[
                      _SummaryRow('Delivery Fee',
                          feeLoading ? 'Calculating…' : '${AppConstants.currencySymbol}${deliveryFee.toStringAsFixed(2)}'),
                      const SizedBox(height: 8),
                    ],
                    _SummaryRow('Service Fee', '${AppConstants.currencySymbol}${serviceFee.toStringAsFixed(2)}'),
                    if (priorityFee > 0) ...[
                      const SizedBox(height: 8),
                      _SummaryRow('Priority Delivery', '${AppConstants.currencySymbol}${priorityFee.toStringAsFixed(2)}'),
                    ],
                    if (loyaltyDiscount > 0) ...[
                      const SizedBox(height: 8),
                      _SummaryRow('Loyalty Discount', '-${AppConstants.currencySymbol}${loyaltyDiscount.toStringAsFixed(2)}', color: const Color(0xFF6366F1)),
                    ],
                    if (_tip > 0) ...[
                      const SizedBox(height: 8),
                      _SummaryRow('Driver Tip', '${AppConstants.currencySymbol}${_tip.toStringAsFixed(2)}'),
                    ],
                    if (_promoApplied) ...[
                      const SizedBox(height: 8),
                      const _SummaryRow('Promo', 'Applied ✓', color: Color(0xFF10B981)),
                    ],
                    const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Divider()),
                    Row(children: [
                      const Text('Total', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF1E293B))),
                      const Spacer(),
                      Text(feeLoading ? '…' : '${AppConstants.currencySymbol}${total.toStringAsFixed(2)}',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF155EEF))),
                    ]),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _placingOrder || cart.isEmpty ? null : _placeOrder,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF155EEF),
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: const Color(0xFFCBD5E1),
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: _placingOrder
                            ? const SizedBox(height: 20, width: 20,
                                child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                            : const Text('Place Order', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      const Icon(Icons.lock_outline_rounded, size: 13, color: Color(0xFF94A3B8)),
                      const SizedBox(width: 4),
                      Text('Secured checkout', style: TextStyle(fontSize: 11, color: Colors.grey.shade400)),
                    ]),
                  ]),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// The verified saved card the order will be charged to: the one the user
  /// tapped, else the default, else the first verified card.
  SavedCard? _resolveSelectedCard(String userId) {
    final cards = ref.read(savedCardsProvider(userId)).valueOrNull ?? const <SavedCard>[];
    final verified = cards.where((c) => c.isVerified).toList();
    if (verified.isEmpty) return null;
    if (_selectedCardId != null) {
      for (final c in verified) {
        if (c.id == _selectedCardId) return c;
      }
    }
    return verified.firstWhere((c) => c.isDefault, orElse: () => verified.first);
  }

  Widget _cardPicker(String? userId) {
    if (userId == null) return const SizedBox.shrink();
    final cardsAsync = ref.watch(savedCardsProvider(userId));
    return cardsAsync.when(
      loading: () => const Padding(
        padding: EdgeInsets.only(top: 8),
        child: LinearProgressIndicator(minHeight: 2),
      ),
      error: (_, __) => const SizedBox.shrink(),
      data: (cards) {
        final verified = cards.where((c) => c.isVerified).toList();
        if (verified.isEmpty) {
          final hasPending = cards.any((c) => c.isPending);
          // No verified card yet — let the customer add (and verify) one right
          // here on the checkout screen, same flow as the Wallet / Cards page.
          return Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (hasPending) ...[
                  Row(children: [
                    const Icon(Icons.info_outline_rounded, size: 16, color: Color(0xFFF59E0B)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'You have a card awaiting verification. Enter the small charged amount below to verify it before paying by card.',
                        style: const TextStyle(fontSize: 12, color: Color(0xFF92400E)),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 8),
                ],
                const WebSavedCardsSection(),
              ],
            ),
          );
        }
        final effectiveId = (_selectedCardId != null && verified.any((c) => c.id == _selectedCardId))
            ? _selectedCardId
            : verified.firstWhere((c) => c.isDefault, orElse: () => verified.first).id;
        return Column(
          children: verified.map((card) {
            final selected = card.id == effectiveId;
            return GestureDetector(
              onTap: () => setState(() => _selectedCardId = card.id),
              child: Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: selected ? const Color(0xFF635BFF).withValues(alpha: 0.05) : Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: selected ? const Color(0xFF635BFF) : const Color(0xFFE2E8F0),
                    width: selected ? 1.5 : 1,
                  ),
                ),
                child: Row(children: [
                  Icon(Icons.credit_card_rounded, size: 18,
                      color: selected ? const Color(0xFF635BFF) : const Color(0xFF94A3B8)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text('${card.displayBrand} •••• ${card.lastFour}',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF1E293B))),
                  ),
                  if (card.isDefault)
                    const Padding(
                      padding: EdgeInsets.only(right: 8),
                      child: Text('Default', style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8))),
                    ),
                  if (selected) const Icon(Icons.check_circle_rounded, size: 18, color: Color(0xFF635BFF)),
                ]),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _addressInput({String hint = 'Enter your delivery address'}) {
    return TextField(
      controller: _addressCtrl,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Color(0xFFCBD5E1)),
        prefixIcon: const Icon(Icons.location_on_outlined, color: Color(0xFF155EEF)),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: Color(0xFF155EEF), width: 1.5)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
    );
  }
}

// ── Helpers ───────────────────────────────────────────────────────────────────

class _Section extends StatelessWidget {
  final String title;
  final Widget child;
  const _Section({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xFF1E293B))),
        const SizedBox(height: 14),
        child,
      ]),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? color;
  const _SummaryRow(this.label, this.value, {this.color});

  @override
  Widget build(BuildContext context) {
    final c = color ?? const Color(0xFF64748B);
    return Row(children: [
      Text(label, style: TextStyle(fontSize: 13, color: c)),
      const Spacer(),
      Text(value, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: c)),
    ]);
  }
}

class _PaymentOption extends StatelessWidget {
  final String value;
  final String groupValue;
  final String label;
  final String subtitle;
  final IconData icon;
  final ValueChanged<String?> onChanged;
  const _PaymentOption({
    required this.value,
    required this.groupValue,
    required this.label,
    required this.subtitle,
    required this.icon,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final selected = value == groupValue;
    return GestureDetector(
      onTap: () => onChanged(value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF155EEF).withValues(alpha: 0.05) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? const Color(0xFF155EEF) : const Color(0xFFE2E8F0), width: selected ? 1.5 : 1),
        ),
        child: Row(children: [
          Icon(icon, size: 22, color: selected ? const Color(0xFF155EEF) : const Color(0xFF94A3B8)),
          const SizedBox(width: 12),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600,
                color: selected ? const Color(0xFF1E293B) : const Color(0xFF475569))),
            Text(subtitle, style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
          ]),
          const Spacer(),
          Container(
            width: 20, height: 20,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? const Color(0xFF155EEF) : const Color(0xFFCBD5E1),
                width: 2,
              ),
            ),
            child: selected ? Center(
              child: Container(
                width: 10, height: 10,
                decoration: const BoxDecoration(color: Color(0xFF155EEF), shape: BoxShape.circle),
              ),
            ) : null,
          ),
        ]),
      ),
    );
  }
}
