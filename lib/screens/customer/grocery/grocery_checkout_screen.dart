// ignore_for_file: use_build_context_synchronously

import '../../../utils/est_datetime.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_stripe/flutter_stripe.dart' show StripeException;
import 'package:intl/intl.dart';
import '../../../config/app_constants.dart';
import '../../../core/utils/responsive.dart';
import '../../../models/catalog/restaurant_model.dart';
import '../../../models/user/user_model.dart';
import '../../../models/user/address_model.dart';
import '../../../models/money/saved_card_model.dart';
import '../../../providers/auth_user/user_provider.dart';
import '../../../providers/auth_user/auth_provider.dart';
import '../../../providers/rewards/promo_provider.dart';
import '../../../providers/rewards/loyalty_provider.dart';
import '../../../providers/auth_user/address_provider.dart';
import '../../../providers/money/payment_provider.dart';
import '../../../providers/money/wallet_provider.dart';
import '../../../providers/ordering/grocery_provider.dart';
import '../../../providers/platform/feature_providers.dart';
import '../../../providers/delivery/delivery_region_provider.dart';
import '../../../providers/catalog/recommendation_provider.dart';
import '../../../providers/admin/decision_engine_provider.dart';
import '../../../config/supabase_config.dart';
import '../../../utils/app_theme.dart';
import 'dart:async' show unawaited;
import '../../../utils/friendly_error.dart';
import '../../../utils/safe_state_mixin.dart';
import '../../../utils/app_feedback_widgets.dart';
import '../../../widgets/driver/outstanding_debt_banner.dart';
import '../../../features/recipient/recipient_service.dart';
import '../../../features/recipient/recipient_selector.dart';
import '../ordering/order_success_screen.dart';

class GroceryCheckoutScreen extends ConsumerStatefulWidget {
  const GroceryCheckoutScreen({super.key});

  @override
  ConsumerState<GroceryCheckoutScreen> createState() =>
      _GroceryCheckoutScreenState();
}

class _GroceryCheckoutScreenState extends ConsumerState<GroceryCheckoutScreen>
    with SafeConsumerStateMixin<GroceryCheckoutScreen> {
  final _promoCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _cardholderCtrl = TextEditingController();
  final _paymentEmailCtrl = TextEditingController();
  final _paymentPhoneCtrl = TextEditingController();
  final _cvcCtrl = TextEditingController();

  // Saved cards: at most [_maxVisibleSavedCards] are shown at once; more scroll.
  // The tile height depends on the device's text scale, so the first tile is
  // measured after layout ([_savedCardExtent], including its 8px gap).
  static const _maxVisibleSavedCards = 4;
  final _firstSavedCardKey = GlobalKey();
  final _savedCardsScrollCtrl = ScrollController();
  double? _savedCardExtent;
  String _selectedPayment = 'stripe';
  SavedCard? _selectedSavedCard;
  bool _agreeToTerms = false;
  bool _addressConfirmed = false;
  bool _applyingPromo = false;
  bool _placingOrder = false;
  bool _paymentFieldsHydrated = false;
  bool _contactlessDelivery = false;
  String? _promoError;
  DateTime? _scheduledAt;
  double _driverTip = 0;
  final _customTipCtrl = TextEditingController();
  final List<double> _presetTips = AppConstants.presetTips;

  @override
  void dispose() {
    _promoCtrl.dispose();
    _notesCtrl.dispose();
    _cardholderCtrl.dispose();
    _paymentEmailCtrl.dispose();
    _paymentPhoneCtrl.dispose();
    _cvcCtrl.dispose();
    _savedCardsScrollCtrl.dispose();
    _customTipCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final currentUser = ref.read(currentUserProvider);
    _hydratePaymentFields(currentUser);
    if (!_addressConfirmed) {
      final isPickup = ref.read(groceryIsPickupProvider);
      final selectedAddress = ref.read(selectedAddressProvider);
      if (isPickup || selectedAddress != null || currentUser?.address != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _addressConfirmed = true);
        });
      }
    }
  }

  void _hydratePaymentFields(User? currentUser) {
    if (_paymentFieldsHydrated || currentUser == null) return;
    _paymentFieldsHydrated = true;
    _cardholderCtrl.text = currentUser.name ?? '';
    _paymentEmailCtrl.text = currentUser.email ?? '';
    _paymentPhoneCtrl.text = currentUser.phone ?? '';
  }

  Future<void> _applyPromo(
    double subtotal, {
    double deliveryFee = 0,
    double taxAmount = 0,
  }) async {
    final code = _promoCtrl.text.trim();
    if (code.isEmpty) return;
    setState(() {
      _applyingPromo = true;
      _promoError = null;
    });
    try {
      final service = ref.read(promoServiceProvider);
      // No single restaurant_id — a grocery cart can span multiple stores —
      // so restaurant-scoped codes (e.g. a banner promotion) aren't checked
      // against a specific store here.
      final promo = await service.validateCode(
        code,
        subtotal,
        deliveryFee: deliveryFee,
        taxAmount: taxAmount,
      );
      if (!mounted) return;
      if (promo == null) {
        setState(() => _promoError = 'Invalid or expired code');
        ref.read(appliedPromoProvider.notifier).clear();
      } else {
        ref.read(appliedPromoProvider.notifier).apply(promo);
        FocusScope.of(context).unfocus();
      }
    } catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '');
      setState(() => _promoError = msg.isNotEmpty ? msg : friendlyError(e));
    } finally {
      if (mounted) setState(() => _applyingPromo = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(groceryCartProvider);
    ref.watch(configVersionProvider); // rebuild when admin changes app_config
    final subtotal = ref.watch(groceryCartSubtotalProvider);
    final currentUser = ref.watch(currentUserProvider);
    final currentUserId = ref.watch(currentUserIdProvider);
    final isPickup = ref.watch(groceryIsPickupProvider);

    final storeIds = cart.map((c) => c.menuItem.restaurantId).toSet().toList();
    final storeData = <String, Restaurant?>{};
    for (final sid in storeIds) {
      // Masked grocery store: name/logo anonymised, fees & coords intact.
      final sAsync = ref.watch(groceryStoreByIdProvider(sid));
      storeData[sid] = sAsync.valueOrNull;
    }

    final appliedPromo = ref.watch(appliedPromoProvider);
    final redeemPoints = currentUserId != null
        ? ref.watch(redeemPointsProvider)
        : 0;
    final loyaltyAsync = currentUserId != null
        ? ref.watch(loyaltyAccountProvider(currentUserId))
        : null;
    final selectedAddress = ref.watch(selectedAddressProvider);
    final addressAsync = currentUserId != null
        ? ref.watch(userAddressesProvider(currentUserId))
        : null;
    final savedCardsAsync = currentUserId != null
        ? ref.watch(savedCardsProvider(currentUserId))
        : null;

    final loyaltyDiscount = redeemPoints * AppConstants.loyaltyPointValue;

    // ── Recipient ────────────────────────────────────────────────────────
    // Same rule as the food checkout: a student recipient redirects delivery to
    // their school and replaces the fee with the flat student rate.
    final student = ref.watch(selectedStudentDetailProvider);
    final isStudentOrder = student != null && student.hasSchool && !isPickup;

    double activeFee = 0;
    final feeTypes = <String>{};
    // Grocery places one order per store, and the server prices each of those
    // independently — so a school run costs the flat fee once per store, the
    // same way an ordinary grocery delivery already costs a delivery fee per
    // store. Showing it once here while the server charged it per store meant
    // a two-store order quoted J$350 and took J$700.
    for (final sid in isStudentOrder ? const <String>[] : storeIds) {
      final s = storeData[sid];
      if (isPickup) {
        activeFee += s?.serviceFee ?? AppConstants.pickupServiceFee;
      } else {
        // Grocery delivery is a flat fee per store (matches grocery-order on the
        // server), not a per-km calculation.
        activeFee += AppConstants.groceryDeliveryFee;
        feeTypes.add('Flat');
      }
    }
    if (isStudentOrder) {
      activeFee = AppConstants.studentDeliveryFee * storeIds.length;
    }
    final feeTypeLabel = isStudentOrder
        ? ' (School)'
        : (feeTypes.isNotEmpty ? ' (${feeTypes.join(', ')})' : '');

    final activeSub = ref.watch(activeSubscriptionProvider).valueOrNull;
    final subEligible =
        activeSub != null &&
        activeSub.isActive &&
        activeSub.hasDeliveries &&
        !isPickup;
    final subDeliveryFree = subEligible;
    if (subDeliveryFree) activeFee = 0.0;

    // Admin delivery-fee waiver promo. grocery-order applies the same waiver to
    // its own server-computed fee, so discounting the displayed fee here keeps
    // the screen, wallet check and card charge in step with what's charged.
    if (!isPickup) {
      final deliveryDiscount =
          ref.watch(deliveryDiscountConfigProvider).valueOrNull;
      activeFee = (deliveryDiscount ??
              const DeliveryDiscountConfig(enabled: false, percent: 0))
          .apply(activeFee);
    }

    final platformServiceFee = AppConstants.calculateServiceFee(
      subtotal,
      otherCharges: activeFee,
    );

    // Tax: mirrors the server (grocery/order.ts) — the configured global
    // tax_rate applies whenever tax_enabled is on, and never on pickup.
    final effectiveTaxRate = (AppConstants.taxEnabled && !isPickup)
        ? AppConstants.taxRate
        : 0.0;
    // Tax (GCT) is charged ONLY on the delivery fee, not the product subtotal.
    final tax = activeFee * effectiveTaxRate;
    final promoDiscount =
        appliedPromo?.computeDiscount(
          subtotal,
          deliveryFee: activeFee,
          taxAmount: tax,
        ) ??
        0.0;
    final orderTotal =
        (subtotal -
                promoDiscount -
                loyaltyDiscount +
                activeFee +
                platformServiceFee +
                tax)
            .clamp(activeFee, double.infinity);
    final total = orderTotal + _driverTip;
    final outstandingDebt = ref.watch(outstandingDebtProvider);
    final grandTotal = total + outstandingDebt;

    final deliveryAddress = isStudentOrder
        ? student.schoolAddress!
        : (selectedAddress?.address ??
              currentUser?.address ??
              'No address saved');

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
          'Grocery Checkout',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurface,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: Stack(
        children: [
          SingleChildScrollView(
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            padding: EdgeInsets.only(
              bottom: 180,
              left: Responsive.horizontalPadding(context),
              right: Responsive.horizontalPadding(context),
              top: 8,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Store info ────────────────────────────────────────
                for (final sid in storeIds)
                  if (storeData[sid] != null)
                    Container(
                      padding: const EdgeInsets.all(12),
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryColor.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.storefront_rounded,
                            color: AppTheme.primaryColor,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              storeData[sid]!.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                          ),
                          Text(
                            '${cart.where((c) => c.menuItem.restaurantId == sid).fold(0, (s, c) => s + c.quantity)} items',
                            style: TextStyle(
                              fontSize: 13,
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                if (storeIds.isNotEmpty) const SizedBox(height: 4),

                // ── Delivery / Pickup ─────────────────────────────────
                if (isPickup)
                  _Section(
                    title: 'Pickup Location',
                    icon: Icons.store_rounded,
                    child: Column(
                      children: [
                        for (final sid in storeIds)
                          Container(
                            padding: const EdgeInsets.all(12),
                            margin: const EdgeInsets.only(bottom: 8),
                            decoration: BoxDecoration(
                              color: const Color(
                                0xFF10B981,
                              ).withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: const Color(
                                  0xFF10B981,
                                ).withValues(alpha: 0.25),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.store_rounded,
                                  color: Color(0xFF10B981),
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        storeData[sid]?.name ?? 'Store',
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                          color: Theme.of(
                                            context,
                                          ).colorScheme.onSurface,
                                        ),
                                      ),
                                      if (storeData[sid]?.address != null) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          storeData[sid]!.address!,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: Theme.of(
                                              context,
                                            ).colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  )
                else
                  _Section(
                    title: 'Delivery Address',
                    icon: Icons.location_on_rounded,
                    child: Column(
                      children: [
                        RecipientSelector(
                          onChanged: () =>
                              setState(() => _addressConfirmed = false),
                        ),
                        const SchoolDestinationBanner(),
                        const SizedBox(height: 6),
                        if (addressAsync != null && !isStudentOrder)
                          addressAsync.when(
                            loading: () => const SizedBox.shrink(),
                            error: (_, __) => const SizedBox.shrink(),
                            data: (addresses) => addresses.isEmpty
                                ? const SizedBox.shrink()
                                : SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: Row(
                                      children: addresses.map((a) {
                                        final sel = selectedAddress?.id == a.id;
                                        return GestureDetector(
                                          onTap: () {
                                            ref
                                                .read(
                                                  selectedAddressIdProvider
                                                      .notifier,
                                                )
                                                .select(sel ? null : a.id);
                                            setState(
                                              () => _addressConfirmed = false,
                                            );
                                          },
                                          child: _AddressChip(
                                            address: a,
                                            isSelected: sel,
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  ),
                          ),
                        // Skipped for a student order: the school banner above
                        // already names the destination, and "Manage" would
                        // offer to change an address this order does not use.
                        if (!isStudentOrder) ...[
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Theme.of(context).cardColor,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: Theme.of(
                                  context,
                                ).colorScheme.outlineVariant,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.place_rounded,
                                  color: AppTheme.primaryColor,
                                  size: 18,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    deliveryAddress,
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => Navigator.pushNamed(
                                    context,
                                    '/address-book',
                                  ),
                                  child: const Text(
                                    'Manage',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 6),
                        _AddressSlider(
                          confirmed: _addressConfirmed,
                          onConfirmed: () =>
                              setState(() => _addressConfirmed = true),
                          onReset: () =>
                              setState(() => _addressConfirmed = false),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 6),

                // ── Schedule ──────────────────────────────────────────
                _Section(
                  title: isPickup ? 'Pickup Time' : 'Delivery Time',
                  icon: Icons.schedule_rounded,
                  child: Row(
                    children: [
                      Expanded(
                        child: _TimeChip(
                          label: 'ASAP',
                          subtitle: '25-40 min',
                          selected: _scheduledAt == null,
                          onTap: () => setState(() => _scheduledAt = null),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _TimeChip(
                          label: 'Schedule',
                          subtitle: _scheduledAt != null
                              ? DateFormat(
                                  'MMM d, h:mm a',
                                ).format(_scheduledAt!)
                              : 'Pick time',
                          selected: _scheduledAt != null,
                          onTap: () => _pickSchedule(),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),

                // ── Payment ───────────────────────────────────────────
                _Section(
                  title: 'Payment Method',
                  icon: Icons.payment_rounded,
                  child: Column(
                    children: [
                      Consumer(
                        builder: (context, ref, _) {
                          final walletAsync = ref.watch(
                            walletBalanceStreamProvider,
                          );
                          final balance =
                              walletAsync.valueOrNull?.availableBalance ?? 0;
                          return _PaymentTile(
                            icon: Icons.account_balance_wallet_rounded,
                            label: 'Wallet',
                            subtitle: balance > 0
                                ? 'Balance: ${AppConstants.currencySymbol}${balance.toStringAsFixed(2)}'
                                : 'No funds — top up in your profile',
                            selected: _selectedPayment == 'wallet',
                            onTap: () {
                              if (balance > 0) {
                                setState(() => _selectedPayment = 'wallet');
                              }
                            },
                          );
                        },
                      ),
                      const SizedBox(height: 6),
                      _PaymentTile(
                        icon: Icons.credit_card_rounded,
                        label: 'Credit / Debit Card',
                        subtitle: 'Visa, Mastercard, and more',
                        selected: _selectedPayment == 'stripe',
                        onTap: () =>
                            setState(() => _selectedPayment = 'stripe'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _CardBrandChip('VISA', const Color(0xFF1A1F71)),
                            const SizedBox(width: 4),
                            _CardBrandChip('MC', const Color(0xFFEB001B)),
                          ],
                        ),
                      ),
                      // Saved cards sit directly under the Card tile (above
                      // Cash on Delivery) so they read as part of that option.
                      if (_selectedPayment == 'stripe') ...[
                        const SizedBox(height: 8),
                        if (savedCardsAsync != null)
                          savedCardsAsync.when(
                            loading: () => const AppLoadingIndicator(),
                            error: (_, __) => const SizedBox.shrink(),
                            data: (savedCards) {
                              final verified = savedCards
                                  .where((c) => c.isVerified)
                                  .toList();
                              if (verified.isEmpty) {
                                return Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.outlineVariant,
                                    ),
                                  ),
                                  child: Column(
                                    children: [
                                      Icon(
                                        Icons.credit_card_off_outlined,
                                        size: 32,
                                        color: Colors.grey.shade700,
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        'No saved cards',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w600,
                                          color: Colors.grey.shade600,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Add a card from your Wallet first',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.grey.shade700,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }
                              final cardTiles = verified.asMap().entries.map(
                                    (entry) {
                                    final card = entry.value;
                                    return Padding(
                                      key: entry.key == 0
                                          ? _firstSavedCardKey
                                          : null,
                                      padding: const EdgeInsets.only(bottom: 8),
                                      child: _SavedCardTile(
                                        card: card,
                                        selected:
                                            _selectedSavedCard?.id == card.id,
                                        onTap: () {
                                          setState(() {
                                            _selectedSavedCard = card;
                                            _cardholderCtrl.text =
                                                card.cardholderName;
                                            _paymentEmailCtrl.text = card.email;
                                            _paymentPhoneCtrl.text = card.phone;
                                            _cvcCtrl.clear();
                                          });
                                        },
                                        onDelete: () async {
                                          final confirm = await showDialog<bool>(
                                            context: context,
                                            builder: (ctx) => AlertDialog(
                                              title: const Text('Remove Card'),
                                              content: Text(
                                                'Remove card ending in ${card.lastFour}?',
                                              ),
                                              actions: [
                                                TextButton(
                                                  onPressed: () =>
                                                      Navigator.pop(ctx, false),
                                                  child: const Text('Cancel'),
                                                ),
                                                TextButton(
                                                  onPressed: () =>
                                                      Navigator.pop(ctx, true),
                                                  child: const Text(
                                                    'Remove',
                                                    style: TextStyle(
                                                      color: Colors.red,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          );
                                          if (confirm == true) {
                                            final svc = ref.read(
                                              paymentServiceProvider,
                                            );
                                            await svc.deleteSavedCard(card.id);
                                            if (_selectedSavedCard?.id ==
                                                card.id) {
                                              setState(
                                                () => _selectedSavedCard = null,
                                              );
                                            }
                                            ref.invalidate(
                                              savedCardsProvider(
                                                currentUserId!,
                                              ),
                                            );
                                          }
                                        },
                                      ),
                                    );
                                  }).toList();

                              if (cardTiles.length <= _maxVisibleSavedCards) {
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: cardTiles,
                                );
                              }
                              // Measure one tile after layout, then cap the
                              // list at exactly 4 tiles tall; the rest scroll.
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                final h = _firstSavedCardKey.currentContext
                                    ?.size
                                    ?.height;
                                if (mounted &&
                                    h != null &&
                                    h > 0 &&
                                    h != _savedCardExtent) {
                                  setState(() => _savedCardExtent = h);
                                }
                              });
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ConstrainedBox(
                                    constraints: BoxConstraints(
                                      maxHeight: (_savedCardExtent ?? 64) *
                                          _maxVisibleSavedCards,
                                    ),
                                    child: Scrollbar(
                                      controller: _savedCardsScrollCtrl,
                                      thumbVisibility: true,
                                      child: SingleChildScrollView(
                                        controller: _savedCardsScrollCtrl,
                                        padding:
                                            const EdgeInsets.only(right: 8),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: cardTiles,
                                        ),
                                      ),
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Text(
                                      'Scroll to see all ${cardTiles.length} cards',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                      ],
                      const SizedBox(height: 6),
                      _PaymentTile(
                        icon: Icons.payments_rounded,
                        label: 'Cash on Delivery',
                        subtitle: 'Pay with cash when your order arrives',
                        selected: _selectedPayment == 'cash',
                        onTap: () => setState(() => _selectedPayment = 'cash'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),

                OutstandingDebtBanner(debtAmount: outstandingDebt),
                // ── AI-Assigned Promo Banner ───────────────────────────
                if (currentUserId != null)
                  _AiPromoBanner(userId: currentUserId, subtotal: subtotal),

                // ── Promo Code ────────────────────────────────────────
                _Section(
                  title: 'Promo Code',
                  icon: Icons.discount_rounded,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (appliedPromo != null)
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: const Color(
                              0xFF10B981,
                            ).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: const Color(
                                0xFF10B981,
                              ).withValues(alpha: 0.3),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.check_circle_rounded,
                                color: Color(0xFF10B981),
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '"${appliedPromo.code}" — saved ${AppConstants.currencySymbol}${promoDiscount.toStringAsFixed(2)}',
                                  style: const TextStyle(
                                    color: Color(0xFF10B981),
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              GestureDetector(
                                onTap: () {
                                  ref
                                      .read(appliedPromoProvider.notifier)
                                      .clear();
                                  _promoCtrl.clear();
                                },
                                child: const Icon(
                                  Icons.close_rounded,
                                  size: 16,
                                  color: Color(0xFF10B981),
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _promoCtrl,
                                textCapitalization:
                                    TextCapitalization.characters,
                                decoration: InputDecoration(
                                  hintText: 'Enter promo code',
                                  errorText: _promoError,
                                  border: const OutlineInputBorder(),
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton(
                              onPressed: _applyingPromo
                                  ? null
                                  : () => _applyPromo(
                                      subtotal,
                                      deliveryFee: activeFee,
                                      taxAmount: tax,
                                    ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.primaryColor,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                              ),
                              child: _applyingPromo
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Text('Apply'),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),

                // ── Loyalty Points ────────────────────────────────────
                if (loyaltyAsync != null)
                  loyaltyAsync.when(
                    loading: () => const SizedBox.shrink(),
                    error: (_, __) => const SizedBox.shrink(),
                    data: (account) {
                      if (account == null || account.points == 0) {
                        return const SizedBox.shrink();
                      }
                      final maxRedeem = account.maxRedeemable(subtotal);
                      final maxPts =
                          (maxRedeem / AppConstants.loyaltyPointValue).floor();
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _Section(
                          title: 'Loyalty Points',
                          icon: Icons.stars_rounded,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    'You have ${account.points} pts (= ${AppConstants.currencySymbol}${account.redemptionValue.toStringAsFixed(2)})',
                                    style: const TextStyle(fontSize: 13),
                                  ),
                                  const Spacer(),
                                  Switch(
                                    value: redeemPoints > 0,
                                    onChanged: (v) {
                                      ref
                                          .read(redeemPointsProvider.notifier)
                                          .state = v
                                          ? maxPts
                                          : 0;
                                    },
                                    activeThumbColor: const Color(0xFF6366F1),
                                  ),
                                ],
                              ),
                              if (redeemPoints > 0)
                                Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: const Color(
                                      0xFF6366F1,
                                    ).withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    'Redeeming $redeemPoints pts = ${AppConstants.currencySymbol}${loyaltyDiscount.toStringAsFixed(2)} off',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF6366F1),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),

                const SizedBox(height: 6),

                // ── Contactless Delivery (hidden for pickup) ──────────
                if (!isPickup)
                  _Section(
                    title: 'Contactless Delivery',
                    icon: Icons.contactless_rounded,
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Leave order at door',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Driver will verify with a one-time PIN',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: _contactlessDelivery,
                          onChanged: (v) =>
                              setState(() => _contactlessDelivery = v),
                          activeThumbColor: AppTheme.primaryColor,
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 6),

                // ── Driver Tip (delivery only) ────────────────────────
                if (!isPickup) ...[
                  _Section(
                    title: 'Tip Your Driver',
                    icon: Icons.volunteer_activism_rounded,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '100% goes directly to your driver',
                          style: TextStyle(
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                            fontSize: 11,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 3,
                                ),
                                child: ChoiceChip(
                                  labelPadding: const EdgeInsets.symmetric(
                                    horizontal: 2,
                                  ),
                                  label: const FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      'None',
                                      style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                  selected: _driverTip == 0,
                                  selectedColor: AppTheme.primaryColor,
                                  backgroundColor: Theme.of(
                                    context,
                                  ).colorScheme.surfaceContainerHighest,
                                  labelStyle: TextStyle(
                                    color: _driverTip == 0
                                        ? Colors.white
                                        : Theme.of(
                                            context,
                                          ).colorScheme.onSurface,
                                  ),
                                  onSelected: (_) => setState(() {
                                    _driverTip = 0;
                                    _customTipCtrl.clear();
                                  }),
                                ),
                              ),
                            ),
                            ..._presetTips.map((amount) {
                              final sel = _driverTip == amount;
                              return Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 3,
                                  ),
                                  child: ChoiceChip(
                                    labelPadding: const EdgeInsets.symmetric(
                                      horizontal: 2,
                                    ),
                                    label: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        '${AppConstants.currencySymbol}${amount.toStringAsFixed(0)}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                    selected: sel,
                                    selectedColor: const Color(0xFF10B981),
                                    backgroundColor: Theme.of(
                                      context,
                                    ).colorScheme.surfaceContainerHighest,
                                    labelStyle: TextStyle(
                                      color: sel
                                          ? Colors.white
                                          : Theme.of(
                                              context,
                                            ).colorScheme.onSurface,
                                    ),
                                    onSelected: (_) => setState(() {
                                      _driverTip = sel ? 0 : amount;
                                      _customTipCtrl.clear();
                                    }),
                                  ),
                                ),
                              );
                            }),
                          ],
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _customTipCtrl,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            prefixText: '${AppConstants.currencySymbol} ',
                            hintText: 'Custom tip amount',
                            filled: true,
                            fillColor: Theme.of(
                              context,
                            ).colorScheme.surfaceContainerHighest,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(
                                color: Theme.of(
                                  context,
                                ).colorScheme.outlineVariant,
                              ),
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            isDense: true,
                          ),
                          onChanged: (val) {
                            final parsed = double.tryParse(val);
                            setState(() {
                              _driverTip = (parsed != null && parsed > 0)
                                  ? parsed
                                  : 0;
                            });
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                ],

                // ── Special Instructions ──────────────────────────────
                _Section(
                  title: 'Special Instructions',
                  icon: Icons.notes_rounded,
                  child: TextField(
                    controller: _notesCtrl,
                    maxLines: 2,
                    decoration: InputDecoration(
                      hintText:
                          'Leave at door, ring bell, substitution preferences…',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      contentPadding: const EdgeInsets.all(10),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(height: 6),

                // ── Order Summary ─────────────────────────────────────
                Container(
                  padding: EdgeInsets.all(Responsive.cardPadding(context)),
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      _SummaryRow(
                        'Subtotal',
                        '${AppConstants.currencySymbol}${subtotal.toStringAsFixed(2)}',
                      ),
                      if (promoDiscount > 0)
                        _SummaryRow(
                          'Promo (${appliedPromo!.code})',
                          '−${AppConstants.currencySymbol}${promoDiscount.toStringAsFixed(2)}',
                          valueColor: const Color(0xFF10B981),
                        ),
                      if (loyaltyDiscount > 0)
                        _SummaryRow(
                          'Loyalty points',
                          '−${AppConstants.currencySymbol}${loyaltyDiscount.toStringAsFixed(2)}',
                          valueColor: const Color(0xFF6366F1),
                        ),
                      if (isPickup)
                        // Hidden when the store charges nothing to collect.
                        activeFee > 0
                            ? _SummaryRow(
                                'Pickup Fee${storeIds.length > 1 ? ' (${storeIds.length} stores)' : ''}',
                                '${AppConstants.currencySymbol}${activeFee.toStringAsFixed(2)}',
                                valueColor: const Color(0xFF10B981),
                              )
                            : const SizedBox.shrink()
                      else
                        _SummaryRow(
                          subDeliveryFree
                              ? 'Delivery (HotBite+ FREE)'
                              : 'Delivery$feeTypeLabel${storeIds.length > 1 ? ' – ${storeIds.length} stores' : ''}',
                          subDeliveryFree
                              ? '\$0.00'
                              : '${AppConstants.currencySymbol}${activeFee.toStringAsFixed(2)}',
                          valueColor: subDeliveryFree
                              ? const Color(0xFF528BFF)
                              : null,
                        ),
                      _SummaryRow(
                        'Service Fee',
                        '${AppConstants.currencySymbol}${platformServiceFee.toStringAsFixed(2)}',
                      ),
                      if (tax > 0)
                        _SummaryRow(
                          'Tax (${(effectiveTaxRate * 100).toStringAsFixed(0)}%)',
                          '${AppConstants.currencySymbol}${tax.toStringAsFixed(2)}',
                        ),
                      if (_driverTip > 0)
                        _SummaryRow(
                          'Driver Tip',
                          '${AppConstants.currencySymbol}${_driverTip.toStringAsFixed(2)}',
                          valueColor: const Color(0xFF10B981),
                        ),
                      if (outstandingDebt > 0)
                        _SummaryRow(
                          'Outstanding Balance',
                          '+${AppConstants.currencySymbol}${outstandingDebt.toStringAsFixed(2)}',
                          valueColor: const Color(0xFFEA580C),
                        ),
                      Divider(
                        color: Theme.of(context).colorScheme.outlineVariant,
                        height: 16,
                      ),
                      _SummaryRow(
                        'Total',
                        '${AppConstants.currencySymbol}${grandTotal.toStringAsFixed(2)}',
                        isBold: true,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // ── Place Order Button + Terms ────────────────────────────────
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              color: Theme.of(context).cardColor,
              padding: EdgeInsets.fromLTRB(
                Responsive.horizontalPadding(context),
                8,
                Responsive.horizontalPadding(context),
                16,
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Checkbox(
                          value: _agreeToTerms,
                          onChanged: (v) =>
                              setState(() => _agreeToTerms = v ?? false),
                          activeColor: AppTheme.primaryColor,
                          visualDensity: VisualDensity.compact,
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                        ),
                        Expanded(
                          child: Text(
                            'I agree to the HotBite terms and conditions',
                            style: TextStyle(
                              fontSize: 12,
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    GestureDetector(
                      onTap:
                          (!_addressConfirmed &&
                              !isPickup &&
                              _agreeToTerms &&
                              cart.isNotEmpty)
                          ? () {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Please slide to confirm your delivery address first',
                                  ),
                                  backgroundColor: Colors.orange,
                                  behavior: SnackBarBehavior.floating,
                                  duration: Duration(seconds: 3),
                                ),
                              );
                            }
                          : null,
                      child: SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed:
                              _agreeToTerms &&
                                  (_addressConfirmed || isPickup) &&
                                  !_placingOrder &&
                                  cart.isNotEmpty &&
                                  currentUserId != null
                              ? () => _placeGroceryOrder(
                                  userId: currentUserId,
                                  subtotal: subtotal,
                                  deliveryFee: activeFee,
                                  tax: tax,
                                  total: total,
                                  deliveryAddress: deliveryAddress,
                                  studentId: isStudentOrder ? student.id : null,
                                  currentUser: currentUser,
                                  promoDiscount: promoDiscount,
                                  loyaltyDiscount: loyaltyDiscount,
                                  driverTip: isPickup ? 0 : _driverTip,
                                  isPickup: isPickup,
                                  outstandingDebt: outstandingDebt,
                                )
                              : null,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primaryColor,
                            foregroundColor: Colors.white,
                            disabledBackgroundColor: Colors.grey[300],
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            elevation: 0,
                          ),
                          child: _placingOrder
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    color: Colors.white,
                                  ),
                                )
                              : Text(
                                  _selectedPayment == 'stripe'
                                      ? 'Pay Now — ${AppConstants.currencySymbol}'
                                            '${grandTotal.toStringAsFixed(2)}'
                                      : '${isPickup ? "Place Pickup Order" : "Place Grocery Order"} '
                                            '— ${AppConstants.currencySymbol}'
                                            '${grandTotal.toStringAsFixed(2)}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 16,
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Schedule picker ─────────────────────────────────────────────────────

  Future<void> _pickSchedule() async {
    final now = DateTime.now();
    final earliest = now.add(const Duration(hours: 1));

    final date = await showDatePicker(
      context: context,
      initialDate: earliest,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 7)),
    );
    if (date == null || !mounted) return;

    final initialTime =
        (date.year == earliest.year &&
            date.month == earliest.month &&
            date.day == earliest.day)
        ? TimeOfDay(hour: earliest.hour, minute: earliest.minute)
        : TimeOfDay.fromDateTime(earliest);

    final time = await showTimePicker(
      context: context,
      initialTime: initialTime,
    );
    if (time == null) return;

    var chosen = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    if (chosen.isBefore(earliest)) {
      chosen = earliest;
      if (mounted) {
        AppSnackbar.info(
          context,
          'Earliest time is ${DateFormat('MMM d, h:mm a').format(toJamaicaOf(earliest))}. Adjusted.',
        );
      }
    }
    setState(() => _scheduledAt = chosen);
  }

  // ── Place grocery order (one per store) ──────────────────────────────────

  Future<void> _placeGroceryOrder({
    required String userId,
    required double subtotal,
    required double deliveryFee,
    required double tax,
    required double total,
    required String deliveryAddress,

    /// Set when the order is for a linked student; the server re-checks it.
    String? studentId,
    required User? currentUser,
    required double promoDiscount,
    required double loyaltyDiscount,
    required double driverTip,
    required bool isPickup,
    double outstandingDebt = 0,
  }) async {
    if (_placingOrder) return;

    final grandTotal = total + outstandingDebt;

    if (_selectedPayment == 'wallet') {
      final walletBalance =
          ref.read(walletBalanceStreamProvider).valueOrNull?.availableBalance ??
          0;
      if (walletBalance < grandTotal) {
        AppSnackbar.error(
          context,
          'Insufficient wallet balance (${AppConstants.currencySymbol}${walletBalance.toStringAsFixed(2)}). Top up or choose another payment method.',
        );
        return;
      }
    }

    // Delivery region check
    final selectedAddress = ref.read(selectedAddressProvider);
    final delLat = selectedAddress?.latitude ?? currentUser?.latitude;
    final delLng = selectedAddress?.longitude ?? currentUser?.longitude;

    if (!isPickup && delLat != null && delLng != null) {
      final regionService = ref.read(deliveryRegionServiceProvider);
      final inside = await regionService.isInsideActiveRegion(delLat, delLng);
      if (!inside) {
        if (mounted) {
          AppSnackbar.error(
            context,
            'Your delivery address is outside our delivery regions.',
          );
        }
        return;
      }
    }

    // ── Card: validate saved card exists BEFORE creating any orders ─────────
    String? savedCardPmId;
    if (_selectedPayment == 'stripe') {
      final savedCard = _selectedSavedCard;
      savedCardPmId = savedCard?.stripePaymentMethodId;
      if (savedCard == null || savedCardPmId == null || savedCardPmId.isEmpty) {
        AppSnackbar.warning(
          context,
          'Please add a payment card from Profile → Payment Methods to pay by card.',
        );
        return;
      }
    }

    setState(() => _placingOrder = true);

    try {
      final groceryService = ref.read(groceryServiceProvider);
      final cart = ref.read(groceryCartProvider);
      final appliedPromo = ref.read(appliedPromoProvider);
      final redeemPts = ref.read(redeemPointsProvider);

      // ── Card: charge the full total BEFORE creating any order rows ─────────
      // Same as food checkout: the Stripe Payment Sheet re-collects the CVC
      // for the saved card and confirms the charge for exactly the Pay Now
      // total. Each store's edge function verifies this PaymentIntent ID
      // before inserting its order row — payment failure cannot leave ghost
      // orders.
      String? savedCardPaymentIntentId;
      if (_selectedPayment == 'stripe' && savedCardPmId != null) {
        final paymentService = ref.read(paymentServiceProvider);
        try {
          savedCardPaymentIntentId =
              await paymentService.payOrderWithSavedCardCvc(
            orderId: 'pre_${DateTime.now().millisecondsSinceEpoch}',
            jmdAmount: grandTotal,
            paymentMethodId: savedCardPmId,
          );
        } on StripeException catch (e) {
          // Sheet cancelled or card declined — nothing was charged.
          if (mounted) {
            AppSnackbar.error(
              context,
              e.error.localizedMessage ?? 'Payment was not completed.',
            );
          }
          return; // `finally` below resets the Pay Now spinner.
        }
      }

      // Group items by store
      final Map<String, List<CartItem>> grouped = {};
      for (final item in cart) {
        grouped.putIfAbsent(item.menuItem.restaurantId, () => []).add(item);
      }

      final orderIds = <String>[];
      String? lastDeliveryOtp;
      String? lastPickupCode;
      String? firstReceiptNumber;
      double runningTotal = 0;
      bool promoApplied = false;
      bool subscriptionUsedOnAnyOrder = false;

      // Place one order per store
      for (final entry in grouped.entries) {
        final storeId = entry.key;
        final storeItems = entry.value;

        final items = storeItems
            .map(
              (c) => <String, dynamic>{
                'menu_item_id': c.menuItem.id,
                'quantity': c.quantity,
              },
            )
            .toList();

        // Promo on first order only, tip split proportionally
        final storeSubtotal = storeItems.fold(
          0.0,
          (sum, c) => sum + c.subtotal,
        );
        final tipShare = subtotal > 0
            ? driverTip * (storeSubtotal / subtotal)
            : driverTip / grouped.length;

        final result = await groceryService.placeGroceryOrder(
          storeId: storeId,
          userId: userId,
          items: items,
          isPickup: isPickup,
          paymentMethod: _selectedPayment,
          deliveryAddress: isPickup ? null : deliveryAddress,
          deliveryLatitude: isPickup ? null : delLat,
          deliveryLongitude: isPickup ? null : delLng,
          driverTip: double.parse(tipShare.toStringAsFixed(2)),
          specialInstructions: _notesCtrl.text.trim().isNotEmpty
              ? _notesCtrl.text.trim()
              : null,
          promoCode: !promoApplied ? appliedPromo?.code : null,
          paymentIntentId: savedCardPaymentIntentId,
          studentId: studentId,
          // Host Rewards: attribute grocery orders delivered to a host property.
          hostPropertyId: isPickup ? null : selectedAddress?.hostPropertyId,
        );

        final orderId =
            result['order_id'] as String? ??
            (result['order'] is Map
                ? (result['order'] as Map)['id']?.toString() ?? ''
                : '');
        if (orderId.isEmpty) {
          throw Exception('Order could not be created for one of your stores.');
        }

        orderIds.add(orderId);
        if (firstReceiptNumber == null) {
          firstReceiptNumber =
              result['receipt_number'] as String? ??
              (result['order'] is Map
                  ? (result['order'] as Map)['receipt_number']?.toString()
                  : null);
        }
        lastDeliveryOtp =
            result['delivery_otp'] as String? ??
            (result['order'] is Map
                ? (result['order'] as Map)['delivery_otp']?.toString()
                : null);
        lastPickupCode =
            result['pickup_code'] as String? ??
            (result['order'] is Map
                ? (result['order'] as Map)['pickup_code']?.toString()
                : null);
        final serverTotal =
            (result['total'] as num?)?.toDouble() ??
            (result['order'] is Map
                ? ((result['order'] as Map)['total'] as num?)?.toDouble()
                : null) ??
            0;
        runningTotal += serverTotal;
        final orderMap = result['order'] is Map
            ? (result['order'] as Map)
            : null;
        if ((result['subscription_delivery_free'] == true) ||
            (orderMap != null &&
                orderMap['subscription_delivery_free'] == true)) {
          subscriptionUsedOnAnyOrder = true;
        }
        if (!promoApplied && appliedPromo != null) promoApplied = true;
      }

      // Payment confirmed: wallet deducted atomically inside grocery-order edge
      // function; saved card pre-charged above before any order rows were created.

      // Navigate to success immediately — do this before any post-order
      // bookkeeping so the user is never left staring at a loading spinner.
      ref.read(groceryCartProvider.notifier).clearCart();
      ref.read(appliedPromoProvider.notifier).clear();
      ref.read(redeemPointsProvider.notifier).state = 0;
      ref.read(selectedAddressIdProvider.notifier).select(null);
      ref.read(groceryIsPickupProvider.notifier).state = false;
      // Refresh wallet balance — edge function deducted it server-side.
      if (_selectedPayment == 'wallet') {
        ref.invalidate(walletBalanceStreamProvider);
        ref.invalidate(walletTransactionsStreamProvider);
      }

      if (!mounted) return;
      setState(() => _placingOrder = false);

      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => OrderSuccessScreen(
            orderId: orderIds.first,
            isPickup: isPickup,
            deliveryOtp: isPickup ? lastPickupCode : lastDeliveryOtp,
            receiptNumber: firstReceiptNumber,
          ),
        ),
      );

      // Post-order bookkeeping (fire-and-forget — errors must never surface
      // to the user after a successful order).
      unawaited(
        Future(() async {
          if (appliedPromo != null) {
            try {
              await ref.read(promoServiceProvider).markUsed(appliedPromo.id);
            } catch (_) {}
          }
          if (redeemPts > 0) {
            try {
              await ref
                  .read(loyaltyServiceProvider)
                  .redeemPoints(
                    userId: userId,
                    orderId: orderIds.first,
                    points: redeemPts,
                  );
            } catch (_) {}
          }
          try {
            await ref
                .read(loyaltyServiceProvider)
                .earnPoints(
                  userId: userId,
                  orderId: orderIds.first,
                  orderTotal: runningTotal,
                );
          } catch (_) {}

          if (outstandingDebt > 0) {
            try {
              if (_selectedPayment == 'wallet') {
                await SupabaseConfig.client.rpc(
                  'wallet_deduct',
                  params: {
                    'p_user_id': userId,
                    'p_amount': outstandingDebt,
                    'p_description': 'Outstanding balance charged at checkout',
                  },
                );
              }
              await SupabaseConfig.client.rpc(
                'checkout_clear_debt_direct',
                params: {
                  'p_user_id': userId,
                  'p_amount': outstandingDebt,
                  'p_reference': orderIds.first,
                },
              );
              ref.invalidate(walletBalanceStreamProvider);
              ref.invalidate(walletTransactionsStreamProvider);
            } catch (_) {}
          }
          if (subscriptionUsedOnAnyOrder) {
            ref.invalidate(activeSubscriptionProvider);
          }
          for (final oid in orderIds) {
            ref
                .read(behaviorTrackingProvider)
                .trackOrderCompleted(
                  userId,
                  oid,
                  runningTotal / orderIds.length,
                );
          }
          if (userId.isNotEmpty) ref.invalidate(loyaltyAccountProvider(userId));
          ref.invalidate(brainEngineProvider);
          ref.invalidate(activeCouponsProvider);
          ref.invalidate(userOrdersProvider(userId));
        }),
      );
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _placingOrder = false);
    }
  }
}

// ─── Widgets ──────────────────────────────────────────────────────────────────

class _AiPromoBanner extends ConsumerWidget {
  final String userId;
  final double subtotal;

  const _AiPromoBanner({required this.userId, required this.subtotal});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final promoAsync = ref.watch(userPromoProvider(userId));

    return promoAsync.when(
      data: (promo) {
        if (promo == null) return const SizedBox.shrink();
        final discount = promo.computeDiscount(subtotal);
        final meetsMin = subtotal >= promo.minOrder;

        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF1E3A5F), Color(0xFF0F172A)],
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.smart_toy_rounded,
                  color: Color(0xFF60A5FA),
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        promo.label ?? 'You have a personalised offer!',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                      Text(
                        promo.isFreeDelivery
                            ? 'Free delivery on this order'
                            : meetsMin
                            ? 'Saves ${AppConstants.currencySymbol}${discount.toStringAsFixed(2)} on this order'
                            : 'Min order ${AppConstants.currencySymbol}${promo.minOrder.toStringAsFixed(0)} to unlock',
                        style: TextStyle(
                          color: meetsMin
                              ? const Color(0xFF86EFAC)
                              : const Color(0xFF94A3B8),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                if (meetsMin || promo.isFreeDelivery)
                  GestureDetector(
                    onTap: () async {
                      await ref
                          .read(decisionEngineServiceProvider)
                          .markPromoUsed(promo.id);
                      ref.invalidate(userPromoProvider(userId));
                      if (context.mounted) {
                        AppSnackbar.success(
                          context,
                          promo.isFreeDelivery
                              ? 'Free delivery applied!'
                              : 'Offer applied — ${AppConstants.currencySymbol}${discount.toStringAsFixed(2)} saved!',
                        );
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF3B82F6),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'Apply',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
      loading: () => const SizedBox.shrink(),
      error: (_, __) => const SizedBox.shrink(),
    );
  }
}

class _Section extends StatelessWidget {
  final String title;
  final IconData icon;
  final Widget child;
  const _Section({
    required this.title,
    required this.icon,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant,
          width: 0.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: AppTheme.primaryColor),
              const SizedBox(width: 6),
              Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );
  }
}

class _AddressChip extends StatelessWidget {
  final UserAddress address;
  final bool isSelected;
  const _AddressChip({required this.address, required this.isSelected});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(right: 8, bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isSelected
            ? AppTheme.primaryColor
            : Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isSelected
              ? AppTheme.primaryColor
              : Theme.of(context).colorScheme.outlineVariant,
        ),
      ),
      child: Text(
        address.label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: isSelected
              ? Colors.white
              : Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _TimeChip extends StatelessWidget {
  final String label;
  final String subtitle;
  final bool selected;
  final VoidCallback? onTap;
  const _TimeChip({
    required this.label,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final disabled = onTap == null;
    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: disabled ? 0.4 : 1.0,
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: selected
                ? AppTheme.primaryColor.withValues(alpha: 0.08)
                : Theme.of(context).colorScheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected
                  ? AppTheme.primaryColor
                  : Theme.of(context).colorScheme.outlineVariant,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: selected
                      ? AppTheme.primaryColor
                      : Theme.of(context).colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PaymentTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;
  final Widget? trailing;
  const _PaymentTile({
    required this.icon,
    required this.label,
    this.subtitle,
    required this.selected,
    required this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.primaryColor.withValues(alpha: 0.06)
              : Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected
                ? AppTheme.primaryColor
                : Theme.of(context).colorScheme.outlineVariant,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 27,
              height: 27,
              decoration: BoxDecoration(
                color: selected
                    ? AppTheme.primaryColor.withValues(alpha: 0.12)
                    : Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(7),
              ),
              child: Icon(
                icon,
                color: selected
                    ? AppTheme.primaryColor
                    : Theme.of(context).colorScheme.onSurfaceVariant,
                size: 16,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected
                          ? Theme.of(context).colorScheme.onSurface
                          : Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[trailing!, const SizedBox(width: 8)],
            if (selected)
              Icon(
                Icons.check_circle_rounded,
                color: AppTheme.primaryColor,
                size: 20,
              ),
          ],
        ),
      ),
    );
  }
}

class _SavedCardTile extends StatelessWidget {
  final SavedCard card;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _SavedCardTile({
    required this.card,
    required this.selected,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final brandColor = switch (card.cardBrand.toLowerCase()) {
      'visa' => const Color(0xFF1A1F71),
      'mastercard' => const Color(0xFFEB001B),
      _ => const Color(0xFF6B7280),
    };

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.primaryColor.withValues(alpha: 0.06)
              : Theme.of(context).colorScheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? AppTheme.primaryColor
                : Theme.of(context).colorScheme.outlineVariant,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 28,
              decoration: BoxDecoration(
                color: brandColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: brandColor.withValues(alpha: 0.2),
                  width: 0.5,
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                card.displayBrand,
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  color: brandColor,
                  letterSpacing: 0.5,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    card.maskedNumber,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.onSurface,
                      letterSpacing: 1.2,
                    ),
                  ),
                  Text(
                    card.cardholderName,
                    style: TextStyle(
                      fontSize: 11,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            if (card.isDefault)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                margin: const EdgeInsets.only(right: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  'Default',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF10B981),
                  ),
                ),
              ),
            GestureDetector(
              onTap: onDelete,
              child: Icon(
                Icons.delete_outline_rounded,
                size: 18,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 4),
            if (selected)
              Icon(
                Icons.check_circle_rounded,
                color: AppTheme.primaryColor,
                size: 18,
              ),
          ],
        ),
      ),
    );
  }
}

class _CardBrandChip extends StatelessWidget {
  final String label;
  final Color color;
  const _CardBrandChip(this.label, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.3), width: 0.5),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.w800,
          color: color,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  final bool isBold;
  final Color? valueColor;
  const _SummaryRow(
    this.label,
    this.value, {
    this.isBold = false,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontWeight: isBold ? FontWeight.bold : FontWeight.w400,
                fontSize: isBold ? 15 : 13,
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
              fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
              fontSize: isBold ? 15 : 13,
              color: valueColor ?? Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Slide-to-confirm address widget ───────────────────────────────────────────
class _AddressSlider extends StatefulWidget {
  final bool confirmed;
  final VoidCallback onConfirmed;
  final VoidCallback onReset;

  const _AddressSlider({
    required this.confirmed,
    required this.onConfirmed,
    required this.onReset,
  });

  @override
  State<_AddressSlider> createState() => _AddressSliderState();
}

class _AddressSliderState extends State<_AddressSlider>
    with SingleTickerProviderStateMixin {
  double _dragPosition = 0;
  late AnimationController _snapCtrl;
  late Animation<double> _snapAnim;

  static const double _thumbSize = 40;
  static const double _trackHeight = 44;

  @override
  void initState() {
    super.initState();
    _snapCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    );
  }

  @override
  void didUpdateWidget(_AddressSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.confirmed && oldWidget.confirmed) {
      _snapCtrl.stop();
      setState(() => _dragPosition = 0);
    }
  }

  @override
  void dispose() {
    _snapCtrl.dispose();
    super.dispose();
  }

  void _snapBack() {
    _snapAnim = Tween<double>(begin: _dragPosition, end: 0).animate(
      CurvedAnimation(parent: _snapCtrl, curve: Curves.easeOut),
    )..addListener(() => setState(() => _dragPosition = _snapAnim.value));
    _snapCtrl.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final confirmed = widget.confirmed;
    return LayoutBuilder(
      builder: (context, constraints) {
        final trackWidth = constraints.maxWidth;
        final maxDrag = trackWidth - _thumbSize - 8;

        return GestureDetector(
          onTap: confirmed ? widget.onReset : null,
          child: Container(
            height: _trackHeight,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              color: confirmed
                  ? const Color(0xFF10B981).withValues(alpha: 0.15)
                  : AppTheme.primaryColor.withValues(alpha: 0.08),
              border: Border.all(
                color: confirmed
                    ? const Color(0xFF10B981).withValues(alpha: 0.4)
                    : AppTheme.primaryColor.withValues(alpha: 0.25),
              ),
            ),
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                Center(
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 200),
                    opacity: confirmed
                        ? 1.0
                        : (1 -
                              (_dragPosition /
                                  maxDrag.clamp(1, double.infinity))),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          confirmed
                              ? Icons.check_circle_rounded
                              : Icons.chevron_right_rounded,
                          size: 15,
                          color: confirmed
                              ? const Color(0xFF10B981)
                              : AppTheme.primaryColor.withValues(alpha: 0.6),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          confirmed
                              ? 'Address confirmed — tap to change'
                              : 'Slide to confirm delivery address',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: confirmed
                                ? const Color(0xFF10B981)
                                : AppTheme.primaryColor.withValues(alpha: 0.7),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (!confirmed)
                  GestureDetector(
                    onHorizontalDragUpdate: (d) {
                      setState(() {
                        _dragPosition = (_dragPosition + d.delta.dx).clamp(
                          0.0,
                          maxDrag,
                        );
                      });
                      if (_dragPosition >= maxDrag) {
                        widget.onConfirmed();
                      }
                    },
                    onHorizontalDragEnd: (_) {
                      if (_dragPosition < maxDrag) _snapBack();
                    },
                    child: Padding(
                      padding: EdgeInsets.only(left: 4 + _dragPosition),
                      child: Container(
                        width: _thumbSize,
                        height: _thumbSize - 4,
                        decoration: BoxDecoration(
                          color: AppTheme.primaryColor,
                          borderRadius: BorderRadius.circular(18),
                          boxShadow: [
                            BoxShadow(
                              color: AppTheme.primaryColor.withValues(
                                alpha: 0.35,
                              ),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.chevron_right_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
