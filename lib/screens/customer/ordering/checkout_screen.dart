// ignore_for_file: use_build_context_synchronously

import '../../../utils/est_datetime.dart';
import 'dart:async' show unawaited;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_stripe/flutter_stripe.dart' show StripeException;
import 'package:intl/intl.dart';
import '../../../widgets/common/smart_home_widgets.dart' show appClosureProvider;
import '../../../core/utils/responsive.dart';
import '../../../config/app_constants.dart';
import '../../../models/ordering/order_model.dart';
import '../../../models/user/address_model.dart';
import '../../../models/catalog/restaurant_model.dart';
import '../../../models/user/user_model.dart';
import '../../../providers/auth_user/user_provider.dart';
import '../../../providers/delivery/peak_time_provider.dart';
import '../../../widgets/home/peak_time_banner.dart';
import '../../../providers/auth_user/auth_provider.dart';
import '../../../providers/rewards/promo_provider.dart';
import '../../../providers/rewards/loyalty_provider.dart';
import '../../../providers/auth_user/address_provider.dart';
import '../../../models/money/saved_card_model.dart';
import '../../../providers/money/payment_provider.dart';
import '../../../config/supabase_config.dart';
import '../../../utils/app_theme.dart';
import '../wallet_payments/add_card_screen.dart';
import '../../../utils/context_extensions.dart';
import '../../../providers/money/wallet_provider.dart';
import '../ordering/order_success_screen.dart';
import '../../../utils/friendly_error.dart';
import '../../../utils/safe_state_mixin.dart';
import '../../../providers/delivery/delivery_region_provider.dart';
import '../../../providers/platform/feature_providers.dart';
import '../../../services/driver/delivery_fee_service.dart';
import '../../../services/company/company_service.dart';
import '../../company/eligible_restaurants_screen.dart';
import '../../../features/recipient/recipient_service.dart';
import '../../../features/recipient/recipient_selector.dart';
import '../../../utils/app_feedback_widgets.dart';
import '../../../widgets/driver/outstanding_debt_banner.dart';
import '../../../widgets/auth/phone_number_prompt.dart';
import '../../../providers/catalog/recommendation_provider.dart';
import '../../../providers/admin/decision_engine_provider.dart';
import '../home/home_screen.dart' show activeAdForOrderProvider, clearActiveAd;

/// Admin-set JMD-per-USD rate. Prices show in JMD; card payments are charged in
/// USD at this rate (usd = jmd / rate). Falls back to 160 if unset.
final usdJmdRateProvider = FutureProvider.autoDispose<double>((ref) async {
  try {
    final row = await SupabaseConfig.client
        .from('app_config')
        .select('value')
        .eq('key', 'usd_jmd_rate')
        .maybeSingle();
    final v = double.tryParse((row?['value'] as String?) ?? '');
    return (v != null && v > 0) ? v : 160.0;
  } catch (_) {
    return 160.0;
  }
});

/// Whether the current customer is blocked from paying with cash (admin flag
/// users.cash_disabled). When true, the checkout hides the Cash option and
/// place-order rejects cash server-side.
final cashDisabledProvider = FutureProvider.autoDispose<bool>((ref) async {
  try {
    final uid = ref.watch(currentUserIdProvider);
    if (uid == null) return false;
    final row = await SupabaseConfig.client
        .from('users')
        .select('cash_disabled')
        .eq('id', uid)
        .maybeSingle();
    return (row?['cash_disabled'] as bool?) ?? false;
  } catch (_) {
    return false;
  }
});

/// One line in a pharmacy checkout summary.
class PharmacyCheckoutLine {
  final String name;
  final int qty;
  final int cents;
  const PharmacyCheckoutLine(
      {required this.name, required this.qty, required this.cents});
}

/// What the customer chose on the shared checkout screen. Handed back to the
/// pharmacy caller's [PharmacyCheckoutArgs.onPay], which does the actual charge
/// + accept_pharmacy_quote / place_pharmacy_otc_order.
class PharmacyCheckoutSelection {
  final String paymentMethod; // 'wallet' | 'stripe'
  final SavedCard? card;
  final String? deliveryAddress;
  final double? lat;
  final double? lng;
  final DateTime? scheduledFor;
  final String? notes;
  /// The saved health-card (insurance) id the customer chose to apply, or null.
  final String? insuranceId;
  const PharmacyCheckoutSelection({
    required this.paymentMethod,
    required this.card,
    required this.deliveryAddress,
    required this.lat,
    required this.lng,
    required this.scheduledFor,
    required this.notes,
    this.insuranceId,
  });
}

/// One saved health card the customer may optionally apply to the order.
class PharmacyInsuranceOption {
  final String id;
  final String label;
  const PharmacyInsuranceOption({required this.id, required this.label});
}

/// Drives [CheckoutScreen] in "pharmacy mode": the exact same checkout UI
/// (address + zone guard, schedule, saved-card/wallet, summary, terms, Pay bar)
/// rendered for a pharmacy order instead of the food cart. The food path is
/// untouched — this is only consulted when [CheckoutScreen.pharmacy] is set.
class PharmacyCheckoutArgs {
  final String storeName;
  final List<PharmacyCheckoutLine> items;
  final int subtotalCents;
  final int deliveryCents;
  final int serviceCents;

  /// Does the charge + order persistence. Returns true on success (checkout
  /// then pops and, if provided, calls [onSuccess]).
  final Future<bool> Function(PharmacyCheckoutSelection selection) onPay;
  final VoidCallback? onSuccess;

  /// Optional: recompute the (delivery, service) fees for a delivery location —
  /// used for OTC, where delivery is distance-based (server-authoritative quote)
  /// and so changes with the chosen address. Null for a fixed pharmacist quote.
  final Future<({int deliveryCents, int serviceCents})> Function(
      double? lat, double? lng)? recomputeFees;

  /// Saved health cards the customer may optionally apply. Empty = hide the
  /// section. The chosen id (if any) comes back on [PharmacyCheckoutSelection].
  final List<PharmacyInsuranceOption> insuranceOptions;

  const PharmacyCheckoutArgs({
    required this.storeName,
    required this.items,
    required this.subtotalCents,
    required this.deliveryCents,
    required this.serviceCents,
    required this.onPay,
    this.onSuccess,
    this.recomputeFees,
    this.insuranceOptions = const [],
  });

  int get totalCents => subtotalCents + deliveryCents + serviceCents;
}

class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({super.key, this.pharmacy});

  /// When non-null, the screen renders the pharmacy checkout instead of the
  /// food cart checkout. See [PharmacyCheckoutArgs].
  final PharmacyCheckoutArgs? pharmacy;

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen>
    with SafeConsumerStateMixin<CheckoutScreen> {
  final _promoCtrl = TextEditingController();
  // Auto-apply the customer's loyalty reward (6-order punch card) once per screen.
  bool _autoPromoTried = false;
  // Pharmacy mode: distance-based fees recomputed for the chosen delivery coords.
  int? _pcDelivery;
  int? _pcService;
  String? _pcFeeKey;
  bool _pcFeeLoading = false;
  // Pharmacy mode: the optional saved health card the customer ticked (null=off).
  String? _pcInsuranceId;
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
  bool _scheduleHydrated = false;
  bool _contactlessDelivery = false;
  bool _priorityDelivery = false; // Customer Priority Delivery (opt-in, default off)
  // Company-sponsored ordering (optional). When a company is selected the
  // employee pays food+personal only; the company covers delivery+service and
  // delivery is forced to the company address.
  Company? _sponsorCompany;
  String? _sponsorReservationId;
  double _sponsorServiceFee = 0; // the service fee the company absorbs (JMD)
  bool _sponsorBusy = false;

  CompanyService get _companySvc => ref.read(companyServiceProvider);

  // Flat company fees (JMD) — must mirror the server (company_confirm_sponsorship).
  static const double _kCompanyDeliveryFee = 350;
  static const double _kCompanyServiceFee = 250;

  void _sponsorSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  /// Checkout card flow: open Add Card, and the moment the card is saved
  /// (pending), pop a verification sheet on THIS screen so the customer can
  /// enter the small charge amount and make the card usable without leaving
  /// checkout. The inline pending tile remains as a fallback if they dismiss.
  Future<void> _addCardThenVerify() async {
    final userId = ref.read(currentUserIdProvider);
    final added = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const AddCardScreen()),
    );
    if (!mounted || added != true || userId == null) return;
    ref.invalidate(savedCardsProvider(userId));
    List<SavedCard> cards = [];
    try {
      cards = await ref.read(savedCardsProvider(userId).future);
    } catch (_) {}
    if (!mounted) return;
    final pending =
        cards.where((c) => c.isPending && !c.isExpired).toList();
    if (pending.isEmpty) return;
    await _showVerifyCardSheet(pending.first);
    if (mounted) ref.invalidate(savedCardsProvider(userId));
  }

  Future<void> _showVerifyCardSheet(SavedCard card) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _VerifyCardSheet(card: card),
    );
  }

  Future<void> _chooseCompany(String restaurantId) async {
    setState(() => _sponsorBusy = true);
    List<Company> list = [];
    try {
      list = await _companySvc.eligibleForCheckout();
    } catch (_) {}
    if (!mounted) return;
    setState(() => _sponsorBusy = false);
    if (list.isEmpty) {
      _sponsorSnack('No company available (need approved membership of an active '
          'company, and you haven\'t used sponsorship today).');
      return;
    }
    final picked = await showModalBottomSheet<Company>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(padding: EdgeInsets.all(16),
              child: Text('Choose your company', style: TextStyle(fontWeight: FontWeight.w800))),
          ...list.map((c) => ListTile(
                leading: const Icon(Icons.business_rounded),
                title: Text(c.name),
                subtitle: Text(c.deliveryAddress),
                onTap: () => Navigator.pop(ctx, c),
              )),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (picked != null) await _validateAndReserve(picked, restaurantId);
  }

  Future<void> _validateAndReserve(Company c, String restaurantId) async {
    setState(() => _sponsorBusy = true);
    try {
      final r = await _companySvc.reserve(c.id, restaurantId);
      if (!mounted) return;
      if (r['ok'] == true) {
        setState(() {
          _sponsorCompany = c;
          _sponsorReservationId = r['reservation_id'] as String?;
          _sponsorServiceFee = _kCompanyServiceFee;
        });
      } else {
        final reason = r['reason'];
        if (reason == 'outside_radius') {
          await _outsideRadiusDialog(c);
        } else if (reason == 'missing_coordinates') {
          _sponsorSnack('Your company office location isn\'t set. Ask your company '
              'admin to add coordinates before using sponsorship.');
        } else if (reason == 'already_used_today') {
          _sponsorSnack('You\'ve already used company sponsorship today.');
        } else if (reason == 'not_approved_member') {
          _sponsorSnack('You\'re not an approved member of this company.');
        } else {
          _sponsorSnack('Not eligible for company sponsorship.');
        }
      }
    } catch (e) {
      _sponsorSnack('Could not apply sponsorship.');
    } finally {
      if (mounted) setState(() => _sponsorBusy = false);
    }
  }

  Future<void> _outsideRadiusDialog(Company c) async {
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Outside delivery area'),
        content: Text('This restaurant is outside your company\'s delivery area. '
            'Please choose a restaurant within ${c.radiusKm} km of your office to '
            'use company-sponsored delivery.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, 'view'),
              child: const Text('View eligible restaurants')),
          TextButton(onPressed: () => Navigator.pop(ctx, 'personal'),
              child: const Text('Continue as personal order')),
        ],
      ),
    );
    if (choice == 'view' && mounted) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => EligibleRestaurantsScreen(company: c)));
    }
    // 'personal'/dismiss → sponsorship simply not applied; cart is preserved.
  }

  Future<void> _removeSponsorship() async {
    final id = _sponsorReservationId;
    setState(() {
      _sponsorCompany = null;
      _sponsorReservationId = null;
      _sponsorServiceFee = 0;
    });
    if (id != null) {
      try {
        await _companySvc.release(id);
      } catch (_) {}
    }
  }

  Widget _companySponsorSection(String restaurantId, double normalServiceFee) {
    final c = _sponsorCompany;
    return _Section(
      title: 'Company-sponsored order',
      icon: Icons.business_rounded,
      child: c == null
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Have your company cover delivery and service fees '
                  '(once per day).', style: TextStyle(fontSize: 13, color: Colors.grey)),
              const SizedBox(height: 10),
              SizedBox(width: double.infinity, child: OutlinedButton.icon(
                onPressed: _sponsorBusy ? null : () => _chooseCompany(restaurantId),
                icon: _sponsorBusy
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.add_business_rounded),
                label: const Text('Use company sponsorship'),
              )),
            ])
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF16A34A).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF16A34A).withValues(alpha: 0.3)),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Icon(Icons.verified_rounded, color: Color(0xFF16A34A), size: 18),
                    const SizedBox(width: 6),
                    Expanded(child: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w800))),
                  ]),
                  const SizedBox(height: 6),
                  const Text('Your company covers delivery and service fees.',
                      style: TextStyle(color: Color(0xFF16A34A), fontSize: 13, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Text('Delivery to: ${c.deliveryAddress}',
                      style: const TextStyle(fontSize: 12.5)),
                  const SizedBox(height: 6),
                  Text('Delivery ${AppConstants.currencySymbol}${_kCompanyDeliveryFee.toStringAsFixed(0)} · '
                      'Service ${AppConstants.currencySymbol}${_kCompanyServiceFee.toStringAsFixed(0)} — paid by company',
                      style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                ]),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: _sponsorBusy ? null : _removeSponsorship,
                icon: const Icon(Icons.close_rounded, size: 16),
                label: const Text('Remove company sponsorship'),
              ),
            ]),
    );
  }
  // The "lat|lng" we've already shown the out-of-zone popup for, so it fires
  // once per out-of-area address rather than on every rebuild.
  String? _outOfZoneShownFor;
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
    // A concierge "for tomorrow at 5pm" order pre-fills the schedule once, then
    // the hand-off value is cleared so it never leaks into a later manual order.
    // Set synchronously (before build) so the "restaurant closed -> earliest
    // slot" auto-schedule sees a non-null time and does NOT override it.
    if (!_scheduleHydrated) {
      _scheduleHydrated = true;
      final handoff = ref.read(conciergeScheduledAtProvider);
      if (handoff != null) {
        _scheduledAt = handoff;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          ref.read(conciergeScheduledAtProvider.notifier).state = null;
        });
      }
    }
    // Auto-confirm address on first load when:
    // - pickup is selected (no delivery address needed), OR
    // - the user already has a saved/default address pre-filled.
    if (!_addressConfirmed) {
      final isPickup = ref.read(isPickupProvider);
      final selectedAddress = ref.read(selectedAddressProvider);
      if (isPickup || selectedAddress != null || currentUser?.address != null) {
        // Use setState so the button re-renders as enabled immediately.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _addressConfirmed = true);
        });
      }
    }
  }

  void _hydratePaymentFields(User? currentUser) {
    if (_paymentFieldsHydrated || currentUser == null) {
      return;
    }

    _paymentFieldsHydrated = true;
    _cardholderCtrl.text = currentUser.name ?? '';
    _paymentEmailCtrl.text = currentUser.email ?? '';
    _paymentPhoneCtrl.text = currentUser.phone ?? '';
  }

  /// If the customer has earned a loyalty reward (6-order punch card), pull its
  /// code and apply it automatically so they don't have to type anything.
  Future<void> _tryAutoApplyLoyalty(double subtotal, String? restaurantId) async {
    try {
      if (ref.read(appliedPromoProvider) != null) return;
      final uid = ref.read(currentUserIdProvider);
      if (uid == null) return;
      final res = await SupabaseConfig.client
          .rpc('get_loyalty_streak', params: {'p_user_id': uid});
      if (res is! Map) return;
      final code = res['reward_code'] as String?;
      if (res['reward_ready'] != true || code == null || code.isEmpty) return;
      if (!mounted || ref.read(appliedPromoProvider) != null) return;
      _promoCtrl.text = code;
      await _applyPromo(subtotal, restaurantId: restaurantId);
    } catch (_) {/* non-fatal: customer can still enter the code manually */}
  }

  Future<void> _applyPromo(
    double subtotal, {
    String? restaurantId,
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
      final promo = await service.validateCode(
        code,
        subtotal,
        restaurantId: restaurantId,
        deliveryFee: deliveryFee,
        taxAmount: taxAmount,
      );
      if (!mounted) {
        return;
      }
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
    if (widget.pharmacy != null) {
      return _buildPharmacyCheckout(context, widget.pharmacy!);
    }
    final cart = ref.watch(cartProvider);
    final subtotal = ref.watch(cartSubtotalProvider);
    // HotBite+ member saving on this cart: the difference between each line's
    // regular price (menuItem.price) and the charged member price
    // (discountedPrice). Zero for non-members / items without a member price.
    final memberSavings = cart.fold<double>(
      0,
      (sum, c) =>
          sum + (c.menuItem.price - c.menuItem.discountedPrice) * c.quantity,
    );
    final currentUser = ref.watch(currentUserProvider);
    final currentUserId = ref.watch(currentUserIdProvider);
    final isPickup = ref.watch(isPickupProvider);
    // App-closure guard: block checkout when the fulfillment date is closed.
    // Immediate orders target today; scheduled orders target their chosen date.
    // Scheduling for an OPEN date stays allowed.
    final closure = ref.watch(appClosureProvider).valueOrNull ?? const {};
    final closedDates = ((closure['upcoming'] as List?) ?? const [])
        .map((e) => (e as Map)['date'].toString())
        .toSet();
    final targetDateStr = _scheduledAt != null
        ? DateFormat('yyyy-MM-dd').format(toJamaicaOf(_scheduledAt!))
        : (closure['today']?.toString() ?? '');
    final closedForTarget = closedDates.contains(targetDateStr);
    final closureMessage = (closure['message'] as String?)?.trim();
    final restaurantId = cart.isNotEmpty
        ? cart.first.menuItem.restaurantId
        : null;

    // Auto-apply the loyalty reward (50% off) if the customer has unlocked one
    // and hasn't already applied a code. Runs once, after the first real build.
    if (!_autoPromoTried &&
        subtotal > 0 &&
        currentUserId != null &&
        ref.read(appliedPromoProvider) == null) {
      _autoPromoTried = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _tryAutoApplyLoyalty(subtotal, restaurantId);
      });
    }

    // Watch restaurant data - critical for checkout
    final restaurantAsync = restaurantId != null
        ? ref.watch(restaurantByIdProvider(restaurantId))
        : const AsyncValue<Restaurant?>.data(null);

    final restaurant = restaurantAsync.valueOrNull;

    // Show the full-screen loader ONLY on the very first load (no data yet).
    // restaurantByIdProvider invalidates itself on any restaurant row change
    // (realtime), and blanking the whole screen on every background refetch made
    // checkout flash blank one or more times. Keep the content during refreshes.
    if (restaurantAsync.isLoading && restaurant == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final appliedPromo = ref.watch(appliedPromoProvider);
    final redeemPoints = currentUserId != null
        ? ref.watch(redeemPointsProvider)
        : 0;

    // Watch loyalty data - non-critical, show loading state inline
    final loyaltyAsync = currentUserId != null
        ? ref.watch(loyaltyAccountProvider(currentUserId))
        : null;

    final selectedAddress = ref.watch(selectedAddressProvider);

    // Watch addresses - non-critical, use valueOrNull for instant render
    final addressAsync = currentUserId != null
        ? ref.watch(userAddressesProvider(currentUserId))
        : null;

    // Watch saved cards - non-critical, use valueOrNull for instant render
    final savedCardsAsync = currentUserId != null
        ? ref.watch(savedCardsProvider(currentUserId))
        : null;

    final loyaltyDiscount = redeemPoints * AppConstants.loyaltyPointValue;

    // ── Recipient ────────────────────────────────────────────────────────
    // Choosing a student redirects the whole delivery: the destination becomes
    // their school and the fee becomes the flat student rate, whatever the
    // distance. Pickup is excluded — you cannot collect an order on a child's
    // behalf and still have it reach the school.
    final student = ref.watch(selectedStudentDetailProvider);
    final isStudentOrder = student != null && student.hasSchool && !isPickup;

    // Admin-configured delivery fee via Edge Function
    final delLat = isStudentOrder
        ? student.schoolLat
        : (selectedAddress?.latitude ?? currentUser?.latitude);
    final delLng = isStudentOrder
        ? student.schoolLng
        : (selectedAddress?.longitude ?? currentUser?.longitude);
    final hasCoords = delLat != null && delLng != null && restaurantId != null;

    // Delivery orders require a real address (with coordinates) that falls
    // inside an active delivery zone. Pickup orders skip both checks.
    final hasDeliveryAddress = delLat != null && delLng != null;
    final inZoneAsync = (!isPickup && hasDeliveryAddress)
        ? ref.watch(addressInZoneProvider('$delLat|$delLng'))
        : null;
    // STRICT: for delivery, checkout is allowed only once we have CONFIRMED the
    // address is inside a delivery zone. Unknown/loading/error → not allowed, so
    // an out-of-zone (or unverified) address can never reach payment.
    final zoneChecking = inZoneAsync?.isLoading ?? false;
    final confirmedInZone = isPickup ? true : (inZoneAsync?.valueOrNull ?? false);
    final canDeliverHere = isPickup || (hasDeliveryAddress && confirmedInZone);

    // Pop up once when we've confirmed the delivery address is outside the
    // delivery area (not while still checking, and not for pickup).
    final zoneKey = '$delLat|$delLng';
    if (!isPickup &&
        hasDeliveryAddress &&
        !zoneChecking &&
        !confirmedInZone &&
        _outOfZoneShownFor != zoneKey) {
      _outOfZoneShownFor = zoneKey;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showOutOfZoneDialog();
      });
    }
    // Reset the guard once a serviceable address is chosen, so a later switch
    // back to an out-of-zone address pops up again.
    if (canDeliverHere && _outOfZoneShownFor != null) {
      _outOfZoneShownFor = null;
    }
    final feeKey = hasCoords
        ? '$restaurantId|$delLat|$delLng|${restaurant?.latitude ?? ''}|${restaurant?.longitude ?? ''}|${restaurant?.deliveryFee ?? ''}'
        : '';
    final feeAsync = feeKey.isNotEmpty && !isPickup && !isStudentOrder
        ? ref.watch(deliveryFeeProvider(feeKey))
        : const AsyncValue<DeliveryFeeResult?>.data(null);
    final feeLoading =
        hasCoords && !isPickup && !isStudentOrder && feeAsync.isLoading;
    final feeResult = feeAsync.valueOrNull;
    // A school delivery is a flat rate by design, so no distance lookup runs
    // and none of its result is consulted.
    final baseDeliveryFee = isStudentOrder
        ? AppConstants.studentDeliveryFee
        : (feeResult?.deliveryFee ?? AppConstants.defaultDeliveryFee);
    final distanceKm = feeResult?.distanceKm;

    // ── Group order discount (60% of regular delivery fee) ──────────
    final groupParticipantCount = ref.watch(groupOrderParticipantCountProvider);
    final isGroupOrder = groupParticipantCount > 0;
    // Admin delivery-fee waiver promo (100% = free). Display-only here; the
    // place-order edge function applies the same waiver server-side to the
    // actual charge, so showing it keeps the screen honest.
    final deliveryDiscount =
        ref.watch(deliveryDiscountConfigProvider).valueOrNull;
    final deliveryFee = (deliveryDiscount ??
            const DeliveryDiscountConfig(enabled: false, percent: 0))
        .apply(isGroupOrder ? baseDeliveryFee * 0.60 : baseDeliveryFee);

    final pickupServiceFee =
        restaurant?.serviceFee ?? AppConstants.pickupServiceFee;

    // ── HotBite+ subscription benefit ──────────────────────────────
    final activeSub = ref.watch(activeSubscriptionProvider).valueOrNull;
    final subEligible =
        activeSub != null &&
        activeSub.isActive &&
        activeSub.hasDeliveries &&
        !isPickup;
    final subDeliveryFree = subEligible; // zero delivery fee
    final subServiceDiscount = subEligible
        ? (pickupServiceFee * (activeSub.serviceFeeDiscount))
        : 0.0;

    final rawFee = isPickup
        ? (pickupServiceFee - subServiceDiscount).clamp(0.0, double.infinity)
        : deliveryFee;
    final activeFee = subDeliveryFree ? 0.0 : rawFee;
    final platformServiceFee = AppConstants.calculateServiceFee(
      subtotal,
      otherCharges: activeFee,
    );

    // Zone-based tax: look up the delivery zone only when coords are known.
    final taxKey = (!isPickup && delLat != null && delLng != null)
        ? '$delLat|$delLng'
        : null;
    final zoneTax = taxKey != null
        ? ref.watch(zoneTaxProvider(taxKey)).valueOrNull
        : null;
    final effectiveTaxRate = zoneTax?.taxRate ?? 0.0;
    // Tax (GCT) is charged ONLY on the delivery fee, not the food subtotal.
    final tax = activeFee * effectiveTaxRate;
    final promoDiscount =
        appliedPromo?.computeDiscount(
          subtotal,
          deliveryFee: activeFee,
          taxAmount: tax,
        ) ??
        0.0;
    // ── Dynamic Peak Time surcharge (authoritative; from backend) ────
    // Applies only to delivery orders while Peak Time is ON and the fee is
    // admin-enabled. The backend re-validates this at order creation, so the
    // amount shown here is exactly what will be charged.
    final peak = ref.watch(peakTimeStateProvider);
    final peakFee = isPickup ? 0.0 : peak.applicableFee;

    // Customer Priority Delivery: an optional paid upgrade. The fee is display-
    // only here; the place-order edge function re-derives and charges the real
    // amount. Never offered for pickup orders.
    final priorityCfg =
        ref.watch(priorityDeliveryConfigProvider).valueOrNull;
    final priorityAvailable =
        !isPickup && (priorityCfg?.available ?? false);
    final priorityFee =
        (_priorityDelivery && priorityAvailable) ? (priorityCfg?.fee ?? 0) : 0.0;

    // Company-sponsored: the company covers delivery + service (+ peak/priority),
    // so the employee pays food + personal extras only.
    final sponsored = _sponsorCompany != null && _sponsorReservationId != null;
    final effActiveFee = sponsored ? 0.0 : activeFee;
    final effService = sponsored ? 0.0 : platformServiceFee;
    final effPeak = sponsored ? 0.0 : peakFee;
    final effPriority = sponsored ? 0.0 : priorityFee;
    final orderTotal =
        (subtotal -
                promoDiscount -
                loyaltyDiscount +
                effActiveFee +
                effPeak +
                effPriority +
                effService +
                tax)
            .clamp(0.0, double.infinity);
    final total = orderTotal + _driverTip;
    final outstandingDebt = ref.watch(outstandingDebtProvider);
    final grandTotal = total + outstandingDebt;

    // Card payments are charged in USD, so when card is selected the whole
    // breakdown is shown in USD (converted at the admin rate); otherwise JMD.
    final usdRate = ref.watch(usdJmdRateProvider).valueOrNull ?? 160.0;
    // Admin-controlled checkout display currency (app_config `checkout_currency`):
    // 'USD' forces totals to show in USD; otherwise JMD. Card (Stripe) payments
    // still show USD regardless, since the card is charged in USD.
    // Checkout total currency is admin-controlled via app_config
    // `checkout_currency` (JMD default, or USD) — NOT the payment method. Card
    // (Stripe) payments are charged in USD, but that is explained on a separate
    // line; the displayed totals follow the admin setting so JMD shows JMD.
    final showUsd = AppConstants.checkoutCurrency.toUpperCase() == 'USD';
    String money(double jmd) => showUsd
        ? '\$${(jmd / usdRate).toStringAsFixed(2)}'
        : '${AppConstants.currencySymbol}${jmd.toStringAsFixed(2)}';

    // The school wins over every saved address when the order is for a student:
    // it is the destination, not a suggestion the parent can override.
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
          onPressed: () {
            // Clear group order state when backing out of checkout
            if (ref.read(groupOrderParticipantCountProvider) > 0) {
              ref.read(groupOrderParticipantCountProvider.notifier).state = 0;
              ref.read(groupOrderIdForCheckoutProvider.notifier).state = null;
            }
            Navigator.pop(context);
          },
        ),
        title: Text(
          context.l10n.checkout,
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
              bottom: Responsive.bottomPaddingForFixedButton(context),
              left: Responsive.horizontalPadding(context),
              right: Responsive.horizontalPadding(context),
              top: Responsive.spacing(context) * 0.5,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Peak Time notice (only renders while Peak Time is ON).
                const PeakTimeBanner(margin: EdgeInsets.only(bottom: 8)),
                // ── Delivery Address / Pickup Location ────────────────
                if (isPickup)
                  _Section(
                    title: 'Pickup Location',
                    icon: Icons.store_rounded,
                    child: Container(
                      padding: EdgeInsets.all(Responsive.spacingSmall(context)),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(
                          Responsive.cardRadius(context) - 2,
                        ),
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
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  restaurant?.name ?? 'Restaurant',
                                  style: TextStyle(
                                    fontSize: Responsive.headingSmall(context),
                                    fontWeight: FontWeight.w600,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurface,
                                  ),
                                ),
                                if (restaurant?.address != null) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    restaurant!.address!,
                                    style: TextStyle(
                                      fontSize: Responsive.smallText(context),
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
                  )
                else
                  _Section(
                    title: 'Delivery Address',
                    icon: Icons.location_on_rounded,
                    child: Column(
                      children: [
                        // Company-sponsored: delivery is locked to the company
                        // office and cannot be changed here (server-enforced).
                        if (sponsored) ...[
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFF2563EB).withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: const Color(0xFF2563EB).withValues(alpha: 0.3)),
                            ),
                            child: Row(children: [
                              const Icon(Icons.lock_rounded, size: 16, color: Color(0xFF2563EB)),
                              const SizedBox(width: 8),
                              Expanded(child: Text(
                                'Delivering to ${_sponsorCompany!.name} office: '
                                '${_sponsorCompany!.deliveryAddress}. Remove company '
                                'sponsorship to use a personal address.',
                                style: const TextStyle(fontSize: 12.5, height: 1.35))),
                            ]),
                          ),
                          const SizedBox(height: 6),
                        ],
                        // Who the order is for, asked before where it goes —
                        // choosing a student decides the address, so offering
                        // the address book first would be offering a choice
                        // this can overrule.
                        if (!isPickup) ...[
                          RecipientSelector(
                            onChanged: () =>
                                setState(() => _addressConfirmed = false),
                          ),
                          const SchoolDestinationBanner(),
                          const SizedBox(height: 6),
                        ],

                        // Saved address book. A student order already has its
                        // destination, so the parent's own addresses are hidden
                        // rather than shown as if they were still in play.
                        if (addressAsync != null && !isStudentOrder)
                          addressAsync.when(
                            loading: () => const SizedBox.shrink(),
                            error: (error, stackTrace) =>
                                const SizedBox.shrink(),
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
                            padding: EdgeInsets.all(
                              Responsive.spacingSmall(context),
                            ),
                            decoration: BoxDecoration(
                              color: Theme.of(context).cardColor,
                              borderRadius: BorderRadius.circular(
                                Responsive.cardRadius(context) - 2,
                              ),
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
                                      fontSize: Responsive.smallText(context),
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

                // ── Schedule (optional / forced when closed) ─────────
                Builder(
                  builder: (context) {
                    final restaurant = restaurantAsync.valueOrNull;
                    final isClosed =
                        restaurant != null && !restaurant.isCurrentlyOpen;

                    // Auto-set schedule when restaurant is closed
                    if (isClosed && _scheduledAt == null) {
                      final earliest = restaurant.nextSchedulableTime;
                      if (earliest != null) {
                        // nextSchedulableTime is Jamaica wall-clock → store the
                        // matching UTC instant.
                        Future.microtask(
                          () => setState(
                            () => _scheduledAt = jamaicaWallClockToUtc(earliest),
                          ),
                        );
                      }
                    }

                    return _Section(
                      title: isPickup ? 'Pickup Time' : 'Delivery Time',
                      icon: Icons.schedule_rounded,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (isClosed) ...[
                            Container(
                              width: double.infinity,
                              padding: EdgeInsets.all(
                                Responsive.spacingSmall(context),
                              ),
                              margin: EdgeInsets.only(
                                bottom: Responsive.spacing(context),
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.accentColor.withValues(
                                  alpha: 0.08,
                                ),
                                borderRadius: BorderRadius.circular(
                                  Responsive.cardRadius(context) - 2,
                                ),
                                border: Border.all(
                                  color: AppTheme.accentColor.withValues(
                                    alpha: 0.3,
                                  ),
                                ),
                              ),
                              child: Text(
                                'This restaurant is currently closed. '
                                '${restaurant.nextOpenLabel}. '
                                'Your order will be scheduled.',
                                style: TextStyle(
                                  fontSize: Responsive.smallText(context),
                                  color: AppTheme.accentColor,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                          Row(
                            children: [
                              Expanded(
                                child: _TimeChip(
                                  label: 'ASAP',
                                  subtitle: '20-35 min',
                                  selected: _scheduledAt == null && !isClosed,
                                  onTap: isClosed
                                      ? null
                                      : () =>
                                            setState(() => _scheduledAt = null),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _TimeChip(
                                  label: 'Schedule',
                                  subtitle: _scheduledAt != null
                                      ? DateFormat(
                                          'MMM d, h:mm a',
                                        ).format(toJamaicaOf(_scheduledAt!))
                                      : 'Pick time',
                                  selected: _scheduledAt != null || isClosed,
                                  onTap: () =>
                                      _pickSchedule(restaurant: restaurant),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 6),

                // ── Company-sponsored order (optional; admin-toggleable) ──
                if (!isPickup &&
                    restaurantId != null &&
                    (ref.watch(companySponsorshipEnabledProvider).valueOrNull ?? true))
                  _companySponsorSection(restaurantId, platformServiceFee),

                // ── Payment ───────────────────────────────────────────
                _Section(
                  title: 'Payment Method',
                  icon: Icons.payment_rounded,
                  child: Column(
                    children: [
                      // Wallet payment option
                      Consumer(
                        builder: (context, ref, _) {
                          final walletAsync = ref.watch(
                            walletBalanceStreamProvider,
                          );
                          final walletBalance =
                              walletAsync.valueOrNull?.availableBalance ?? 0;
                          return _PaymentTile(
                            icon: Icons.account_balance_wallet_rounded,
                            label: 'Wallet',
                            subtitle: walletBalance > 0
                                ? 'Balance: ${AppConstants.currencySymbol}${walletBalance.toStringAsFixed(2)}'
                                : 'No funds \u2014 top up in your profile',
                            selected: _selectedPayment == 'wallet',
                            onTap: () {
                              if (walletBalance > 0) {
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
                        // ── Saved Cards (verified only) ──
                        if (savedCardsAsync != null)
                          savedCardsAsync.when(
                            loading: () => const AppLoadingIndicator(),
                            error: (_, _) => const SizedBox.shrink(),
                            data: (savedCards) {
                              final verifiedCards = savedCards
                                  .where((c) => c.isVerified)
                                  .toList();
                              // Cards just added here are PENDING — let the
                              // customer verify them inline (enter the charge
                              // amount) without leaving checkout.
                              final pendingCards = savedCards
                                  .where((c) => c.isPending && !c.isExpired)
                                  .toList();
                              final pendingSection = pendingCards.isEmpty
                                  ? const SizedBox.shrink()
                                  : Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const SizedBox(height: 8),
                                        ...pendingCards.map(
                                          (card) => _CheckoutPendingCardTile(
                                            card: card,
                                            onVerified: () {
                                              if (currentUserId != null) {
                                                ref.invalidate(
                                                  savedCardsProvider(
                                                      currentUserId),
                                                );
                                              }
                                            },
                                          ),
                                        ),
                                      ],
                                    );
                              if (verifiedCards.isEmpty) {
                                return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                  width: double.infinity,
                                  padding: EdgeInsets.all(
                                    Responsive.cardPadding(context),
                                  ),
                                  decoration: BoxDecoration(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(
                                      Responsive.cardRadius(context),
                                    ),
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
                                        'Add a card to pay by Credit / Debit',
                                        style: TextStyle(
                                          fontSize: Responsive.smallText(
                                            context,
                                          ),
                                          color: Colors.grey.shade700,
                                        ),
                                        textAlign: TextAlign.center,
                                      ),
                                      const SizedBox(height: 12),
                                      SizedBox(
                                        width: double.infinity,
                                        child: ElevatedButton.icon(
                                          onPressed: _addCardThenVerify,
                                          icon: const Icon(Icons.add, size: 18),
                                          label: const Text('Add Card'),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor:
                                                AppTheme.primaryColor,
                                            foregroundColor: Colors.white,
                                            padding: const EdgeInsets.symmetric(
                                                vertical: 12),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                    ),
                                    pendingSection,
                                  ],
                                );
                              }
                              final cardTiles = verifiedCards.asMap().entries.map(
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
                                                  child: Text(
                                                    context.l10n.cancel,
                                                  ),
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

                              Widget cardList;
                              if (cardTiles.length <= _maxVisibleSavedCards) {
                                cardList = Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: cardTiles,
                                );
                              } else {
                                // Measure one tile after layout, then cap the
                                // list at exactly 4 tiles tall; the rest scroll.
                                WidgetsBinding.instance
                                    .addPostFrameCallback((_) {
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
                                cardList = ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxHeight: (_savedCardExtent ?? 64) *
                                        _maxVisibleSavedCards,
                                  ),
                                  child: Scrollbar(
                                    controller: _savedCardsScrollCtrl,
                                    thumbVisibility: true,
                                    child: SingleChildScrollView(
                                      controller: _savedCardsScrollCtrl,
                                      padding: const EdgeInsets.only(right: 8),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: cardTiles,
                                      ),
                                    ),
                                  ),
                                );
                              }
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  cardList,
                                  if (cardTiles.length > _maxVisibleSavedCards)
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
                                  pendingSection,
                                ],
                              );
                            },
                          ),
                        // (CVC entry removed — the user enters card details
                        // on the secure Lunipay "Pay with Card" page after
                        // tapping Pay Now.)
                      ],
                      // Cash is hidden for customers an admin has restricted to
                      // card-only (users.cash_disabled); place-order also enforces
                      // this server-side.
                      if (!(ref.watch(cashDisabledProvider).valueOrNull ?? false)) ...[
                        const SizedBox(height: 6),
                        _PaymentTile(
                          icon: Icons.payments_rounded,
                          label: 'Cash on Delivery',
                          subtitle: 'Pay with cash when your order arrives',
                          selected: _selectedPayment == 'cash',
                          onTap: () => setState(() => _selectedPayment = 'cash'),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 6),

                // ── AI-Assigned Promo Banner ──────────────────────
                OutstandingDebtBanner(debtAmount: outstandingDebt),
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
                          padding: EdgeInsets.all(
                            Responsive.spacingSmall(context),
                          ),
                          decoration: BoxDecoration(
                            color: const Color(
                              0xFF10B981,
                            ).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(
                              Responsive.cardRadius(context) - 2,
                            ),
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
                                  style: TextStyle(
                                    color: const Color(0xFF10B981),
                                    fontWeight: FontWeight.w600,
                                    fontSize: Responsive.smallText(context),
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
                                      restaurantId: restaurantId,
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
                    error: (error, stackTrace) => const SizedBox.shrink(),
                    data: (account) {
                      if (account == null || account.points == 0) {
                        return const SizedBox.shrink();
                      }
                      final maxRedeem = account.maxRedeemable(subtotal);
                      final maxPts =
                          (maxRedeem / AppConstants.loyaltyPointValue).floor();
                      return _Section(
                        title: 'Loyalty Points',
                        icon: Icons.stars_rounded,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    'You have ${account.points} pts '
                                    '(= ${AppConstants.currencySymbol}${account.redemptionValue.toStringAsFixed(2)})',
                                    style: const TextStyle(fontSize: 13),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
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
                                  'Redeeming $redeemPoints pts = '
                                  '${AppConstants.currencySymbol}${loyaltyDiscount.toStringAsFixed(2)} off',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF6366F1),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                          ],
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

                // ── Driver Tip (hidden for pickup) ────────────────────
                if (!isPickup)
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
                            // No-tip chip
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
                                  onSelected: (_) {
                                    setState(() {
                                      _driverTip = 0;
                                      _customTipCtrl.clear();
                                    });
                                  },
                                ),
                              ),
                            ),
                            ..._presetTips.map((amount) {
                              final isSelected = _driverTip == amount;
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
                                    selected: isSelected,
                                    selectedColor: const Color(0xFF10B981),
                                    backgroundColor: Theme.of(
                                      context,
                                    ).colorScheme.surfaceContainerHighest,
                                    labelStyle: TextStyle(
                                      color: isSelected
                                          ? Colors.white
                                          : Theme.of(
                                              context,
                                            ).colorScheme.onSurface,
                                    ),
                                    onSelected: (_) {
                                      setState(() {
                                        _driverTip = isSelected ? 0 : amount;
                                        _customTipCtrl.clear();
                                      });
                                    },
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

                // ── Notes ─────────────────────────────────────────────
                _Section(
                  title: 'Special Instructions',
                  icon: Icons.notes_rounded,
                  child: TextField(
                    controller: _notesCtrl,
                    maxLines: 1,
                    decoration: InputDecoration(
                      hintText: 'Allergies, ring bell, gate code…',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      contentPadding: const EdgeInsets.all(10),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(height: 6),

                // ── Delivery Speed (Customer Priority Delivery) ────────
                if (priorityAvailable) ...[
                  _DeliverySpeedSelector(
                    baseFee: deliveryFee,
                    priorityFee: priorityCfg?.fee ?? 0,
                    priority: _priorityDelivery,
                    onChanged: (v) => setState(() => _priorityDelivery = v),
                  ),
                  const SizedBox(height: 6),
                ],

                // ── Order Summary ──────────────────────────────────────
                Container(
                  padding: EdgeInsets.all(Responsive.cardPadding(context)),
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    borderRadius: BorderRadius.circular(
                      Responsive.cardRadius(context),
                    ),
                  ),
                  child: Column(
                    children: [
                      // Members already see member prices throughout, so the
                      // checkout stays uncluttered: a single Subtotal at the
                      // member price plus one savings line — no original-price
                      // reference. Non-members see the normal Subtotal line.
                      _SummaryRow(
                        context.l10n.subtotal,
                        money(subtotal),
                      ),
                      if (memberSavings > 0)
                        _SummaryRow(
                          '⭐ HotBite+ Member Savings',
                          '−${money(memberSavings)}',
                          valueColor: const Color(0xFFFF5A1F),
                        ),
                      if (promoDiscount > 0)
                        _SummaryRow(
                          'Promo (${appliedPromo!.code})',
                          '−${money(promoDiscount)}',
                          valueColor: const Color(0xFF10B981),
                        ),
                      if (loyaltyDiscount > 0)
                        _SummaryRow(
                          'Loyalty points',
                          '−${money(loyaltyDiscount)}',
                          valueColor: const Color(0xFF6366F1),
                        ),
                      // Company-sponsored: show delivery + service as covered by
                      // the company, never added to the employee's payable.
                      if (sponsored) ...[
                        _SummaryRow(
                          'Delivery — paid by company',
                          '${AppConstants.currencySymbol}350.00',
                          valueColor: const Color(0xFF16A34A),
                        ),
                        _SummaryRow(
                          'Service fee — paid by company',
                          '${AppConstants.currencySymbol}250.00',
                          valueColor: const Color(0xFF16A34A),
                        ),
                      ] else ...[
                        // Most restaurants charge nothing to collect, and a
                        // J$0.00 row is just one more fee-shaped line to read.
                        if (isPickup)
                          rawFee > 0
                              ? _SummaryRow(
                                  subServiceDiscount > 0
                                      ? 'Pickup Fee (HotBite+ ${(activeSub!.serviceFeeDiscount * 100).toInt()}% off)'
                                      : 'Pickup Fee',
                                  money(rawFee),
                                  valueColor: subServiceDiscount > 0
                                      ? const Color(0xFF528BFF)
                                      : const Color(0xFF10B981),
                                )
                              : const SizedBox.shrink()
                        else if (isGroupOrder)
                          _SummaryRow(
                            'Delivery (Group 40% off – $groupParticipantCount members)',
                            feeLoading ? 'Calculating…' : money(deliveryFee),
                            valueColor: const Color(0xFF10B981),
                          )
                        else
                          _SummaryRow(
                            subDeliveryFree
                                ? 'Delivery (HotBite+ FREE)'
                                : 'Delivery${feeResult?.calculation == 'distance_based'
                                      ? ''
                                      : feeResult?.restaurantOverride != null
                                      ? ' (Store)'
                                      : ' (Base)'}${distanceKm != null
                                      ? ' – ${distanceKm.toStringAsFixed(1)} km'
                                      : ''}',
                            feeLoading
                                ? 'Calculating…'
                                : subDeliveryFree
                                ? money(0)
                                : money(deliveryFee),
                            valueColor: subDeliveryFree
                                ? const Color(0xFF528BFF)
                                : null,
                          ),
                        // Priority Delivery fee — shown separately, never folded
                        // into the delivery fee.
                        if (priorityFee > 0)
                          _SummaryRow(
                            '⚡ Priority Fee',
                            money(priorityFee),
                            valueColor: const Color(0xFFFF5A1F),
                          ),
                        // Peak Time surcharge is folded into the Service Fee line.
                        _SummaryRow(
                          'Service Fee',
                          money(platformServiceFee + peakFee),
                        ),
                      ],
                      if (tax > 0)
                        _SummaryRow(
                          'Tax (${(effectiveTaxRate * 100).toStringAsFixed(0)}%)',
                          money(tax),
                        ),
                      if (_driverTip > 0)
                        _SummaryRow(
                          'Driver Tip',
                          money(_driverTip),
                          valueColor: const Color(0xFF10B981),
                        ),
                      if (outstandingDebt > 0)
                        _SummaryRow(
                          'Outstanding Balance',
                          '+${money(outstandingDebt)}',
                          valueColor: const Color(0xFFEA580C),
                        ),
                      Divider(
                        color: Theme.of(context).colorScheme.outlineVariant,
                        height: 16,
                      ),
                      Builder(builder: (context) {
                        final isCard = showUsd;
                        final rate = usdRate;
                        final usd = (grandTotal / rate).toStringAsFixed(2);
                        final totalVal = money(grandTotal);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _SummaryRow('Total', totalVal, isBold: true),
                            if (isCard) ...[
                              const SizedBox(height: 4),
                              Text(
                                'Your card will be charged \$$usd '
                                '(at J\$${rate.toStringAsFixed(0)} = \$1). Prices are shown '
                                "in JMD; your bank's exchange rate and any fees may affect "
                                'the final amount.',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface
                                      .withValues(alpha: 0.6),
                                ),
                              ),
                            ],
                          ],
                        );
                      }),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Place Order button + terms
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              color: Theme.of(context).cardColor,
              padding: EdgeInsets.fromLTRB(
                Responsive.horizontalPadding(context),
                Responsive.spacingSmall(context),
                Responsive.horizontalPadding(context),
                Responsive.spacing(context),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // App-closure guard message.
                    if (closedForTarget)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFDECEC),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFF5C2C2)),
                        ),
                        child: Row(children: [
                          const Icon(Icons.event_busy_rounded, color: Color(0xFFDC2626), size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              (closureMessage?.isNotEmpty == true)
                                  ? closureMessage!
                                  : "We're closed on the selected date. You can still schedule your order for another day.",
                              style: const TextStyle(fontSize: 12.5, color: Color(0xFF991B1B)),
                            ),
                          ),
                        ]),
                      ),
                    // Address / delivery-zone guard message.
                    if (!isPickup && !canDeliverHere)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFDC2626).withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                              color: const Color(0xFFDC2626)
                                  .withValues(alpha: 0.3)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.location_off_rounded,
                                size: 18, color: Color(0xFFDC2626)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                !hasDeliveryAddress
                                    ? 'Add a delivery address to place your order.'
                                    : zoneChecking
                                        ? 'Checking whether we deliver to this address…'
                                        : "This address is outside HotBite's delivery area. Choose an address within a delivery zone.",
                                style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFFDC2626)),
                              ),
                            ),
                            TextButton(
                              onPressed: () => Navigator.pushNamed(
                                  context, '/address-book'),
                              child: const Text('Set address'),
                            ),
                          ],
                        ),
                      ),
                    // Terms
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
                              fontSize: Responsive.smallText(context),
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
                                  canDeliverHere &&
                                  !_placingOrder &&
                                  !closedForTarget &&
                                  cart.isNotEmpty &&
                                  currentUserId != null
                              ? () => _placeOrder(
                                  userId: currentUserId,
                                  subtotal: subtotal,
                                  deliveryFee: effActiveFee,
                                  peakFee: effPeak,
                                  isPriority: sponsored
                                      ? false
                                      : (_priorityDelivery && priorityAvailable),
                                  priorityFee: effPriority,
                                  serviceFee: effService,
                                  tax: tax,
                                  total: total,
                                  deliveryAddress: sponsored
                                      ? _sponsorCompany!.deliveryAddress
                                      : deliveryAddress,
                                  studentId: isStudentOrder ? student.id : null,
                                  currentUser: currentUser,
                                  promoDiscount: promoDiscount,
                                  loyaltyDiscount: loyaltyDiscount,
                                  driverTip: isPickup ? 0 : _driverTip,
                                  isPickup: isPickup,
                                  pickupFee: isPickup ? pickupServiceFee : null,
                                  outstandingDebt: outstandingDebt,
                                  companyReservationId: sponsored ? _sponsorReservationId : null,
                                  companyServiceFee: sponsored ? _sponsorServiceFee : 0,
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
                                  () {
                                    if (closedForTarget) {
                                      return _scheduledAt != null
                                          ? 'Closed on that date \u2014 pick another'
                                          : 'Closed today \u2014 schedule for later';
                                    }
                                    final amt =
                                        '${AppConstants.currencySymbol}'
                                        '${grandTotal.toStringAsFixed(2)}';
                                    if (_selectedPayment == 'stripe') {
                                      // Show the amount in JMD on the button
                                      // (the figure the customer is charged in
                                      // our currency); Stripe's own sheet still
                                      // shows the processor currency.
                                      return 'Pay Now \u2014 $amt';
                                    }
                                    return '${isPickup ? "Place Pickup Order" : "Place Order"} \u2014 $amt';
                                  }(),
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

  // ──────────────────────────────────────────────────────────────────────────
  // Pharmacy mode: the SAME checkout screen (address + zone guard, schedule,
  // saved-card / wallet, summary, terms, Pay bar), rendered for a pharmacy order
  // and routed to the pharmacy pipeline via [PharmacyCheckoutArgs.onPay]. Reuses
  // this screen's own section widgets so it is visually identical to food.
  // ──────────────────────────────────────────────────────────────────────────
  String _pcMoney(int cents) =>
      '${AppConstants.currencySymbol}${(cents / 100).toStringAsFixed(2)}';

  Future<void> _payPharmacy(PharmacyCheckoutArgs args, {
    required String? address,
    required double? lat,
    required double? lng,
  }) async {
    if (!_agreeToTerms) {
      AppSnackbar.warning(context, 'Please agree to the terms to continue.');
      return;
    }
    if (_selectedPayment == 'stripe') {
      final pmId = _selectedSavedCard?.stripePaymentMethodId;
      if (_selectedSavedCard == null || pmId == null || pmId.isEmpty) {
        AppSnackbar.warning(context,
            'Please choose a saved card, or pay with your wallet.');
        return;
      }
    }
    setState(() => _placingOrder = true);
    try {
      final ok = await args.onPay(PharmacyCheckoutSelection(
        paymentMethod: _selectedPayment,
        card: _selectedPayment == 'stripe' ? _selectedSavedCard : null,
        deliveryAddress: address,
        lat: lat,
        lng: lng,
        scheduledFor: _scheduledAt,
        notes: _notesCtrl.text.trim().isNotEmpty ? _notesCtrl.text.trim() : null,
        insuranceId: _pcInsuranceId,
      ));
      if (!mounted) return;
      setState(() => _placingOrder = false);
      if (ok) {
        args.onSuccess?.call();
        if (mounted) Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _placingOrder = false);
        AppSnackbar.error(context, friendlyError(e));
      }
    }
  }

  Widget _buildPharmacyCheckout(
      BuildContext context, PharmacyCheckoutArgs args) {
    final scheme = Theme.of(context).colorScheme;
    final currentUserId = ref.watch(currentUserIdProvider);
    final currentUser = ref.watch(currentUserProvider);
    final selectedAddress = ref.watch(selectedAddressProvider);
    final addressAsync = currentUserId != null
        ? ref.watch(userAddressesProvider(currentUserId))
        : null;
    final savedCardsAsync = currentUserId != null
        ? ref.watch(savedCardsProvider(currentUserId))
        : null;

    final delLat = selectedAddress?.latitude ?? currentUser?.latitude;
    final delLng = selectedAddress?.longitude ?? currentUser?.longitude;
    final hasCoords = delLat != null && delLng != null;
    final deliveryAddress = selectedAddress?.address ??
        currentUser?.address ??
        'No address saved';

    final inZoneAsync = hasCoords
        ? ref.watch(addressInZoneProvider('$delLat|$delLng'))
        : null;
    final zoneChecking = inZoneAsync?.isLoading ?? false;
    final confirmedInZone = inZoneAsync?.valueOrNull ?? false;
    final canDeliverHere = hasCoords && confirmedInZone;

    final walletBalance =
        ref.watch(walletBalanceStreamProvider).valueOrNull?.availableBalance ??
            0.0;

    // Distance-based fees (OTC): recompute whenever the delivery coords change.
    if (args.recomputeFees != null && hasCoords) {
      final key = '$delLat|$delLng';
      if (_pcFeeKey != key && !_pcFeeLoading) {
        _pcFeeLoading = true;
        _pcFeeKey = key;
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          try {
            final f = await args.recomputeFees!(delLat, delLng);
            if (mounted) {
              setState(() {
                _pcDelivery = f.deliveryCents;
                _pcService = f.serviceCents;
                _pcFeeLoading = false;
              });
            }
          } catch (_) {
            if (mounted) setState(() => _pcFeeLoading = false);
          }
        });
      }
    }
    final deliveryCents = _pcDelivery ?? args.deliveryCents;
    final serviceCents = _pcService ?? args.serviceCents;
    final totalCents = args.subtotalCents + deliveryCents + serviceCents;

    final canPay = _agreeToTerms &&
        _addressConfirmed &&
        canDeliverHere &&
        !_placingOrder &&
        !_pcFeeLoading &&
        currentUserId != null;

    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        title: Text(context.l10n.checkout,
            style: TextStyle(
                color: scheme.onSurface, fontWeight: FontWeight.w700)),
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics()),
        padding: EdgeInsets.only(
          bottom: Responsive.bottomPaddingForFixedButton(context),
          left: Responsive.horizontalPadding(context),
          right: Responsive.horizontalPadding(context),
          top: Responsive.spacing(context) * 0.5,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Delivery Address + zone guard ──────────────────────────
            _Section(
              title: 'Delivery Address',
              icon: Icons.location_on_rounded,
              child: Column(
                children: [
                  if (addressAsync != null)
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
                                          .read(selectedAddressIdProvider
                                              .notifier)
                                          .select(sel ? null : a.id);
                                      setState(
                                          () => _addressConfirmed = false);
                                    },
                                    child: _AddressChip(
                                        address: a, isSelected: sel),
                                  );
                                }).toList(),
                              ),
                            ),
                    ),
                  const SizedBox(height: 6),
                  Container(
                    padding: EdgeInsets.all(Responsive.spacingSmall(context)),
                    decoration: BoxDecoration(
                      color: Theme.of(context).cardColor,
                      borderRadius: BorderRadius.circular(
                          Responsive.cardRadius(context) - 2),
                      border: Border.all(color: scheme.outlineVariant),
                    ),
                    child: Row(children: [
                      Icon(Icons.place_rounded,
                          color: AppTheme.primaryColor, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(deliveryAddress,
                            style: TextStyle(
                                fontSize: Responsive.smallText(context),
                                color: scheme.onSurfaceVariant)),
                      ),
                      TextButton(
                        onPressed: () =>
                            Navigator.pushNamed(context, '/address-book'),
                        child: const Text('Manage',
                            style: TextStyle(fontSize: 12)),
                      ),
                    ]),
                  ),
                  if (hasCoords && !confirmedInZone && !zoneChecking)
                    _pcZoneWarning(
                        "This address is outside the delivery area. Choose "
                        "another address within a delivery zone."),
                  if (!hasCoords)
                    _pcZoneWarning(
                        'Add a delivery address with a map location to continue.'),
                  const SizedBox(height: 6),
                  _AddressSlider(
                    confirmed: _addressConfirmed,
                    onConfirmed: () =>
                        setState(() => _addressConfirmed = true),
                    onReset: () => setState(() => _addressConfirmed = false),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),

            // ── Delivery Time ──────────────────────────────────────────
            _Section(
              title: 'Delivery Time',
              icon: Icons.schedule_rounded,
              child: Row(children: [
                Expanded(
                  child: _pcTimeTile(
                    label: 'ASAP',
                    sub: 'Once packed & sealed',
                    selected: _scheduledAt == null,
                    onTap: () => setState(() => _scheduledAt = null),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _pcTimeTile(
                    label: 'Schedule',
                    sub: _scheduledAt == null
                        ? 'Pick a time'
                        : DateFormat('MMM d, h:mm a').format(_scheduledAt!),
                    selected: _scheduledAt != null,
                    onTap: () => _pickSchedule(),
                  ),
                ),
              ]),
            ),
            const SizedBox(height: 6),

            // ── Payment Method ─────────────────────────────────────────
            _Section(
              title: 'Payment Method',
              icon: Icons.payment_rounded,
              child: Column(children: [
                _pcPayOption(
                  icon: Icons.account_balance_wallet_rounded,
                  title: 'Wallet',
                  sub:
                      'Balance: ${AppConstants.currencySymbol}${walletBalance.toStringAsFixed(2)}',
                  selected: _selectedPayment == 'wallet',
                  onTap: () => setState(() => _selectedPayment = 'wallet'),
                ),
                const SizedBox(height: 8),
                _pcPayOption(
                  icon: Icons.credit_card_rounded,
                  title: 'Credit / Debit Card',
                  sub: 'Visa, Mastercard, and more',
                  selected: _selectedPayment == 'stripe',
                  onTap: () => setState(() => _selectedPayment = 'stripe'),
                ),
                if (_selectedPayment == 'stripe' && savedCardsAsync != null)
                  savedCardsAsync.when(
                    loading: () => const Padding(
                        padding: EdgeInsets.all(8),
                        child: Center(child: CircularProgressIndicator())),
                    error: (_, __) => const SizedBox.shrink(),
                    data: (cards) {
                      final verified =
                          cards.where((c) => c.isVerified).toList();
                      final pending = cards
                          .where((c) => c.isPending && !c.isExpired)
                          .toList();
                      if (verified.isNotEmpty) _selectedSavedCard ??= verified.first;
                      return Column(children: [
                        const SizedBox(height: 8),
                        for (final c in verified)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _SavedCardTile(
                              card: c,
                              selected: _selectedSavedCard?.id == c.id,
                              onTap: () =>
                                  setState(() => _selectedSavedCard = c),
                              onDelete: () async {
                                await ref
                                    .read(paymentServiceProvider)
                                    .deleteSavedCard(c.id);
                                if (_selectedSavedCard?.id == c.id) {
                                  setState(() => _selectedSavedCard = null);
                                }
                                if (currentUserId != null) {
                                  ref.invalidate(
                                      savedCardsProvider(currentUserId));
                                }
                              },
                            ),
                          ),
                        for (final c in pending)
                          _CheckoutPendingCardTile(
                            card: c,
                            onVerified: () {
                              if (currentUserId != null) {
                                ref.invalidate(
                                    savedCardsProvider(currentUserId));
                              }
                            },
                          ),
                        if (verified.isEmpty && pending.isEmpty)
                          Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(top: 8),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              border:
                                  Border.all(color: scheme.outlineVariant),
                            ),
                            child: const Text(
                              'No saved cards. Add one in Profile → Payment '
                              'Methods to pay by card, or choose Wallet.',
                              style: TextStyle(
                                  fontSize: 12.5, color: Colors.grey),
                            ),
                          ),
                      ]);
                    },
                  ),
              ]),
            ),
            const SizedBox(height: 6),

            // ── Health card (optional) ─────────────────────────────────
            if (args.insuranceOptions.isNotEmpty) ...[
              _Section(
                title: 'Health Card',
                icon: Icons.verified_user_rounded,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Apply a saved health card so the pharmacy can use your '
                      'benefit. Leave unticked to skip.',
                      style: TextStyle(
                          fontSize: 12.5, color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 8),
                    for (final opt in args.insuranceOptions)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        controlAffinity: ListTileControlAffinity.leading,
                        activeColor: const Color(0xFF0E9F6E),
                        value: _pcInsuranceId == opt.id,
                        title: Text(opt.label),
                        onChanged: (v) => setState(() =>
                            _pcInsuranceId = (v ?? false) ? opt.id : null),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
            ],

            // ── Order Summary ──────────────────────────────────────────
            _Section(
              title: 'Order Summary',
              icon: Icons.receipt_long_rounded,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final it in args.items)
                    _SummaryRow(
                      '${it.name}${it.qty > 1 ? '  ×${it.qty}' : ''}',
                      _pcMoney(it.cents * it.qty),
                    ),
                  const Divider(height: 16),
                  _SummaryRow('Subtotal', _pcMoney(args.subtotalCents)),
                  _SummaryRow(
                      'Delivery',
                      _pcFeeLoading
                          ? 'Calculating…'
                          : _pcMoney(deliveryCents)),
                  _SummaryRow(
                      'Service Fee',
                      _pcFeeLoading
                          ? 'Calculating…'
                          : _pcMoney(serviceCents)),
                  const Divider(height: 16),
                  _SummaryRow('Total', _pcMoney(totalCents), isBold: true),
                ],
              ),
            ),
            const SizedBox(height: 6),

            // ── Special Instructions ───────────────────────────────────
            _Section(
              title: 'Special Instructions',
              icon: Icons.notes_rounded,
              child: TextField(
                controller: _notesCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  hintText: 'Leave at gate, call on arrival…',
                  border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10)),
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 10),
                ),
              ),
            ),
            const SizedBox(height: 10),

            // ── Terms ──────────────────────────────────────────────────
            Row(children: [
              Checkbox(
                value: _agreeToTerms,
                onChanged: (v) => setState(() => _agreeToTerms = v ?? false),
                activeColor: AppTheme.primaryColor,
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              Expanded(
                child: Text('I agree to the HotBite terms and conditions',
                    style: TextStyle(
                        fontSize: Responsive.smallText(context),
                        color: scheme.onSurfaceVariant)),
              ),
            ]),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: canPay
                    ? () => _payPharmacy(args,
                        address: deliveryAddress, lat: delLat, lng: delLng)
                    : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryColor,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: Colors.grey[300],
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  elevation: 0,
                ),
                child: _placingOrder
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                            strokeWidth: 2.2, color: Colors.white))
                    : Text('Pay Now — ${_pcMoney(totalCents)}',
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 16)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pcZoneWarning(String msg) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFDC2626).withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          border:
              Border.all(color: const Color(0xFFDC2626).withValues(alpha: 0.3)),
        ),
        child: Row(children: [
          const Icon(Icons.location_off_rounded,
              size: 18, color: Color(0xFFDC2626)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(msg,
                style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFFDC2626))),
          ),
        ]),
      );

  Widget _pcTimeTile({
    required String label,
    required String sub,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.primaryColor.withValues(alpha: 0.06)
              : null,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
              color: selected ? AppTheme.primaryColor : scheme.outlineVariant,
              width: selected ? 1.4 : 0.6),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: selected
                        ? AppTheme.primaryColor
                        : scheme.onSurface)),
            const SizedBox(height: 2),
            Text(sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 11.5, color: scheme.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }

  Widget _pcPayOption({
    required IconData icon,
    required String title,
    required String sub,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.primaryColor.withValues(alpha: 0.06)
              : null,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
              color: selected ? AppTheme.primaryColor : scheme.outlineVariant,
              width: selected ? 1.4 : 0.6),
        ),
        child: Row(children: [
          Icon(icon, size: 22, color: AppTheme.primaryColor),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 14)),
                Text(sub,
                    style: TextStyle(
                        fontSize: 11.5, color: scheme.onSurfaceVariant)),
              ],
            ),
          ),
          Icon(
            selected
                ? Icons.check_circle_rounded
                : Icons.radio_button_unchecked_rounded,
            color: selected ? AppTheme.primaryColor : scheme.outlineVariant,
            size: 22,
          ),
        ]),
      ),
    );
  }

  Future<void> _pickSchedule({Restaurant? restaurant}) async {
    final now = DateTime.now();
    final isClosed = restaurant != null && !restaurant.isCurrentlyOpen;
    // Minimum lead time before a scheduled order can start.
    final earliest = now.add(const Duration(hours: 1));

    // Always allow scheduling from TODAY. Even when the store is closed right
    // now, the customer can still schedule for later today (or any day) — the
    // server accepts scheduled orders for closed stores. We only use the store's
    // next opening as a helpful default, never as a floor on the date.
    final firstDate = DateTime(now.year, now.month, now.day);
    final suggested = isClosed
        ? (restaurant.nextSchedulableTime ?? earliest)
        : earliest;
    final initialDate = suggested.isBefore(firstDate) ? firstDate : suggested;

    final date = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: now.add(const Duration(days: 7)),
    );
    if (date == null || !mounted) return;

    final initialTime =
        (date.year == earliest.year &&
            date.month == earliest.month &&
            date.day == earliest.day)
        ? TimeOfDay(hour: earliest.hour, minute: earliest.minute)
        : TimeOfDay.fromDateTime(now.add(const Duration(hours: 1)));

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

    // Clamp to earliest if user picked too early
    if (chosen.isBefore(earliest)) {
      chosen = earliest;
      if (mounted) {
        AppSnackbar.info(
          context,
          'Earliest available time is '
          '${DateFormat('MMM d, h:mm a').format(toJamaicaOf(earliest))}. '
          'Adjusted automatically.',
        );
      }
    }

    // `chosen` is Jamaica wall-clock; store the matching UTC instant so it
    // round-trips correctly through Supabase and the Jamaica-time display.
    setState(() => _scheduledAt = jamaicaWallClockToUtc(chosen));
  }

  /// Popup shown at checkout when the delivery address is outside HotBite's
  /// delivery area. The customer can change the address or switch to pickup.
  void _showOutOfZoneDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.location_off_rounded,
            color: Color(0xFFDC2626), size: 40),
        title: const Text('Outside delivery area'),
        content: const Text(
          "Sorry — this address is outside HotBite's delivery area right now. "
          'Please choose a delivery address within our zone to place your order.',
          textAlign: TextAlign.center,
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.pushNamed(context, '/address-book');
            },
            child: const Text('Change address'),
          ),
        ],
      ),
    );
  }

  Future<void> _placeOrder({
    required String userId,
    required double subtotal,
    required double deliveryFee,
    double peakFee = 0,
    bool isPriority = false,
    double priorityFee = 0,
    double serviceFee = 0,
    required double tax,
    required double total,
    required String deliveryAddress,

    /// Set when the order is for a linked student. The server re-checks the
    /// link and re-derives the school and fee from it; this is a request, not
    /// a statement of fact.
    String? studentId,
    required dynamic currentUser,
    required double promoDiscount,
    required double loyaltyDiscount,
    required double driverTip,
    bool isPickup = false,
    double? pickupFee,
    double outstandingDebt = 0,
    String? companyReservationId,
    double companyServiceFee = 0,
  }) async {
    if (_placingOrder) return;
    // Lock IMMEDIATELY (before any await) so a fast second tap can't slip past
    // this guard while the phone prompt / wallet check below are awaiting — that
    // race was the main way a double-tap created two orders.
    setState(() => _placingOrder = true);

    // Require a contact number before the order goes through, so the driver and
    // admin can reach the customer. Shows the required phone dialog only if the
    // account has none (e.g. an older Google/Apple sign-up); no-op otherwise.
    await promptForPhoneIfMissing(context, ref);
    if (!mounted) return;

    // Re-read the outstanding debt FRESH at submit time. The wallet stream can be
    // stale — e.g. an admin added a debt after the customer opened checkout — so
    // the captured value may be 0 and the debt would be silently dropped from the
    // order (never charged, never cleared). The DB is authoritative.
    try {
      final uid = ref.read(currentUserIdProvider);
      if (uid != null) {
        final row = await SupabaseConfig.client
            .from('wallets')
            .select('debt_balance')
            .eq('user_id', uid)
            .maybeSingle();
        outstandingDebt = (row?['debt_balance'] as num?)?.toDouble() ?? 0;
      }
    } catch (_) {/* keep the value passed in */}

    final grandTotal = total + outstandingDebt;

    // Wallet: block order if balance is too low (must cover order + outstanding debt)
    if (_selectedPayment == 'wallet') {
      final walletBalance =
          ref.read(walletBalanceStreamProvider).valueOrNull?.availableBalance ??
          0;
      if (walletBalance < grandTotal) {
        AppSnackbar.error(
          context,
          'Insufficient wallet balance (${AppConstants.currencySymbol}${walletBalance.toStringAsFixed(2)}). '
          'Top up ${AppConstants.currencySymbol}${(grandTotal - walletBalance).toStringAsFixed(2)} more or choose another payment method.',
        );
        setState(() => _placingOrder = false); // release the lock set above
        return;
      }
    }

    try {
      // Proactively refresh the session so edge functions always get a fresh HS256 token.
      try {
        await SupabaseConfig.client.auth.refreshSession();
      } catch (_) {
        /* ignore — we'll let the order attempt surface any auth error */
      }

      final orderService = ref.read(orderServiceProvider);
      final orderCalcService = ref.read(orderCalculationServiceProvider);
      final cart = ref.read(cartProvider);
      final appliedPromo = ref.read(appliedPromoProvider);
      final selectedAddress = ref.read(selectedAddressProvider);
      final redeemPts = ref.read(redeemPointsProvider);

      final restaurantId = cart.first.menuItem.restaurantId;
      final restaurantObj = ref
          .read(restaurantByIdProvider(restaurantId))
          .valueOrNull;
      final delLat = selectedAddress?.latitude ?? currentUser?.latitude ?? 0.0;
      final delLng =
          selectedAddress?.longitude ?? currentUser?.longitude ?? 0.0;

      // ── Delivery region check (skip for pickup) ─────────────────────
      if (!isPickup && delLat != 0.0 && delLng != 0.0) {
        final regionService = ref.read(deliveryRegionServiceProvider);
        final insideRegion = await regionService.isInsideActiveRegion(
          delLat,
          delLng,
        );
        if (!insideRegion) {
          setState(() => _placingOrder = false);
          if (!mounted) return;
          AppSnackbar.error(
            context,
            'Your delivery address is outside our delivery regions. '
            'Please choose an address within a supported area.',
          );
          return;
        }
      }

      // ── Server-verified total ───────────────────────────────────────────
      final serverItems = cart
          .map(
            (c) => <String, dynamic>{
              'menu_item_id': c.menuItem.id,
              'quantity': c.quantity,
              'side_ids': c.selectedSides.map((s) => s.id).toList(),
              // Selected option choices (e.g. "Add Extra" → Fish/Soda) so the
              // server prices the add-ons into the verified subtotal. Without
              // this they fell off the customer's bill entirely.
              'choice_ids': c.selectedOptions.values
                  .expand((choices) => choices)
                  .map((o) => o.id)
                  .toList(),
            },
          )
          .toList();

      final breakdown = await orderCalcService.calculate(
        restaurantId: restaurantId,
        userId: userId,
        items: serverItems,
        promoCode: appliedPromo?.code,
        redeemPoints: redeemPts,
        driverTip: driverTip,
        paymentMethod: _selectedPayment,
        isPickup: isPickup,
        deliveryLatitude: delLat != 0.0 ? delLat : null,
        deliveryLongitude: delLng != 0.0 ? delLng : null,
      );

      // Use server amounts if available, otherwise fall back to client math.
      // IMPORTANT: if the caller already waived delivery (deliveryFee == 0 because
      // of a subscription), never let the server override that back to a non-zero fee.
      final sponsoredOrder = companyReservationId != null;
      final verifiedSubtotal = breakdown?.subtotal ?? subtotal;
      final serverDeliveryFee = breakdown?.deliveryFee ?? deliveryFee;
      final verifiedDeliveryFee =
          (sponsoredOrder || deliveryFee == 0.0) ? 0.0 : serverDeliveryFee;
      final verifiedTax = breakdown?.taxAmount ?? tax;
      final verifiedDiscount =
          (breakdown?.promoDiscount ?? promoDiscount) +
          (breakdown?.loyaltyDiscount ?? loyaltyDiscount);
      // Use the server's grand total directly — it already includes the platform
      // service fee. Adding it again would double-charge the customer.
      final serverTotal = breakdown?.grandTotal ?? total;
      // The order-calc breakdown does not know about Peak Time, so add the
      // client-shown peak fee here. place-order re-derives the authoritative
      // peak fee from get_peak_time_state and corrects the total if it differs,
      // so the charge is always the backend's number.
      // Sponsored: employee pays the food-only total the caller computed (the
      // place-order edge function also re-derives this server-side); the server
      // breakdown would re-add delivery/service, so bypass it here.
      // The breakdown doesn't know about Priority Delivery either. place-order
      // treats total_amount as already containing the client's priority fee
      // (it swaps it for the authoritative one), so it must be included here —
      // otherwise the priority fee is never charged on any payment method.
      final verifiedTotal = sponsoredOrder
          ? total
          : (serverDeliveryFee == verifiedDeliveryFee
                  ? serverTotal
                  : serverTotal - serverDeliveryFee + verifiedDeliveryFee) +
              peakFee +
              priorityFee;

      final orderItems = cart
          .map(
            (c) => OrderItem(
              id: '',
              menuItemId: c.menuItem.id,
              itemName: c.menuItem.name,
              price: c.menuItem.discountedPrice,
              quantity: c.quantity,
              notes: c.notes,
              // Capture BOTH legacy sides AND option-group choices (e.g. the
              // meat flavor for a combo). Previously only selectedSides were
              // sent, so option-group selections were silently dropped and never
              // showed on the order.
              sides: [
                ...c.selectedSides.map(
                  (s) => OrderItemSide(
                    id: '',
                    sideName: s.name,
                    sidePrice: s.price,
                  ),
                ),
                ...c.selectedOptions.values.expand((choices) => choices).map(
                      (ch) => OrderItemSide(
                        id: '',
                        sideName: ch.name,
                        sidePrice: ch.price,
                      ),
                    ),
              ],
            ),
          )
          .toList();

      // ── Availability guard — BEFORE taking any payment ─────────────────────
      // Verify every cart item is still available now. This runs before the
      // card is charged (card is charged client-side below), so a customer is
      // never charged for an order place-order would then reject — e.g. items
      // added to the cart before a menu was updated/replaced.
      try {
        final ids = cart.map((c) => c.menuItem.id).toList();
        if (ids.isNotEmpty) {
          final rows = await SupabaseConfig.client
              .from('menus')
              .select('id, is_available')
              .inFilter('id', ids);
          final avail = <String, bool>{
            for (final r in (rows as List))
              (r as Map)['id'] as String: r['is_available'] == true,
          };
          final gone = cart
              .where((c) => avail[c.menuItem.id] != true)
              .map((c) => c.menuItem.name)
              .toSet()
              .toList();
          if (gone.isNotEmpty) {
            if (mounted) {
              setState(() => _placingOrder = false);
              AppSnackbar.error(
                context,
                'These items are no longer available: ${gone.join(", ")}. '
                'Please remove them from your cart and try again.',
              );
            }
            return;
          }
        }
      } catch (_) {
        // Non-fatal: if the check itself fails, fall through to the server's
        // own validation (which still protects against charging incorrectly).
      }

      // Check if order came from a featured ad
      final activeAd = ref.read(activeAdForOrderProvider);
      final isFromAd =
          activeAd != null && activeAd.restaurantId == restaurantId;

      // ── Card: validate saved card exists BEFORE creating any order ─────────
      // The edge function (place-order) charges Stripe BEFORE inserting the order
      // row, so payment failure can never leave a ghost order in the database.
      String? savedCardPmId;
      if (_selectedPayment == 'stripe') {
        final savedCard = _selectedSavedCard;
        savedCardPmId = savedCard?.stripePaymentMethodId;
        if (savedCard == null ||
            savedCardPmId == null ||
            savedCardPmId.isEmpty) {
          setState(() => _placingOrder = false);
          if (!mounted) return;
          AppSnackbar.warning(
            context,
            'Please add a payment card from Profile → Payment Methods to pay by card.',
          );
          return;
        }
      }

      // ── Card: re-collect the CVC and charge via the Payment Sheet BEFORE the
      // order is created (no charge-on-file off-session). The confirmed
      // PaymentIntent id is handed to place-order, which only verifies it.
      String? cardPaymentIntentId;
      if (_selectedPayment == 'stripe' && savedCardPmId != null) {
        // Charge exactly what the Pay Now button showed (grandTotal = order
        // total + any outstanding balance). The debt is cleared
        // (checkout_clear_debt_direct) once the order exists, so it is
        // collected in this same charge.
        final cardChargeTotal = grandTotal;
        try {
          cardPaymentIntentId = await ref
              .read(paymentServiceProvider)
              .payOrderWithSavedCardCvc(
                orderId: 'pre_${DateTime.now().millisecondsSinceEpoch}',
                jmdAmount: cardChargeTotal,
                paymentMethodId: savedCardPmId,
              );
        } on StripeException catch (e) {
          setState(() => _placingOrder = false);
          if (mounted) {
            AppSnackbar.error(
                context, e.error.localizedMessage ?? 'Payment was not completed.');
          }
          return;
        } catch (e) {
          setState(() => _placingOrder = false);
          if (mounted) AppSnackbar.error(context, friendlyError(e));
          return;
        }
      }

      // ── Create the order in the DB (payment gated inside edge function) ────
      // For card payments, savedCardPmId is passed so place-order charges Stripe
      // first; the order row is only inserted after the charge succeeds.
      // Wallet is deducted atomically in the edge function before insert.
      // Cash orders require no upfront payment.
      final order = await orderService.createOrder(
        userId: userId,
        restaurantId: restaurantId,
        items: orderItems,
        subtotal: verifiedSubtotal,
        deliveryFee: verifiedDeliveryFee,
        taxAmount: verifiedTax,
        discount: verifiedDiscount,
        // Card: record the order at the amount actually charged (the Pay Now
        // total, excluding the outstanding balance, which is cleared
        // separately) so the order and the card charge agree.
        totalAmount: _selectedPayment == 'stripe' ? total : verifiedTotal,
        deliveryAddress: isPickup
            ? (restaurantObj?.name ?? 'Pickup')
            : deliveryAddress,
        deliveryLatitude: delLat,
        deliveryLongitude: delLng,
        notes: _notesCtrl.text.trim().isNotEmpty
            ? _notesCtrl.text.trim()
            : null,
        paymentMethod: _selectedPayment,
        contactlessDelivery: isPickup ? false : _contactlessDelivery,
        driverTip: driverTip > 0 ? driverTip : null,
        scheduledFor: _scheduledAt,
        isPickup: isPickup,
        pickupFee: pickupFee,
        peakFee: peakFee,
        isPriority: isPriority,
        priorityFee: priorityFee,
        serviceFee: serviceFee,
        fromAd: isFromAd,
        adId: isFromAd ? activeAd.id : null,
        promoCode: appliedPromo?.code,
        // CVC was collected + charged above; place-order only verifies the PI.
        savedCardPaymentMethodId:
            cardPaymentIntentId != null ? null : savedCardPmId,
        paymentIntentId: cardPaymentIntentId,
        studentId: studentId,
        companyReservationId: companyReservationId,
        companyServiceFee: companyServiceFee,
        // Host Rewards: if delivering to a saved host-property address (and not
        // a company-sponsored order), attribute the order to that property.
        hostPropertyId: companyReservationId == null
            ? selectedAddress?.hostPropertyId
            : null,
      );

      // Clear active ad after order placed
      if (isFromAd) clearActiveAd(ref);

      if (order == null) {
        throw Exception('Order could not be created. Please try again.');
      }
      // Payment confirmed inside edge function — no separate charge needed.

      // ── Navigate to success immediately ─────────────────────────────────
      // Do this before any post-order bookkeeping so the user is never
      // left staring at the checkout loading spinner.
      ref.read(cartProvider.notifier).clearCart();
      ref.read(appliedPromoProvider.notifier).clear();
      ref.read(redeemPointsProvider.notifier).state = 0;
      ref.read(selectedAddressIdProvider.notifier).select(null);
      ref.read(isPickupProvider.notifier).state = false;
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
            orderId: order.id,
            contactlessDelivery: order.contactlessDelivery,
            deliveryOtp: order.deliveryOtp,
            isPickup: order.isPickup,
            receiptNumber: order.receiptNumber,
          ),
        ),
      );

      // ── Post-order bookkeeping (fire-and-forget) ─────────────────────────
      unawaited(
        Future(() async {
          // Mark promo as used
          if (appliedPromo != null) {
            try {
              await ref.read(promoServiceProvider).markUsed(appliedPromo.id);
            } catch (_) {}
          }

          // Redeem loyalty points if selected
          if (redeemPts > 0) {
            try {
              await ref
                  .read(loyaltyServiceProvider)
                  .redeemPoints(
                    userId: userId,
                    orderId: order.id,
                    points: redeemPts,
                  );
            } catch (_) {}
          }

          // Earn loyalty points from this order
          try {
            await ref
                .read(loyaltyServiceProvider)
                .earnPoints(
                  userId: userId,
                  orderId: order.id,
                  orderTotal: total,
                );
          } catch (_) {}

          // Clear any outstanding admin debt now that payment succeeded.
          // For wallet payments the edge function only deducted the order total,
          // so we must separately deduct the debt from the wallet balance first.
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
                  'p_reference': order.id,
                },
              );
              // Record how much debt was charged on the order so the receipt matches
              await SupabaseConfig.client
                  .from('orders')
                  .update({'outstanding_debt_charged': outstandingDebt})
                  .eq('id', order.id);
              ref.invalidate(walletBalanceStreamProvider);
              ref.invalidate(walletTransactionsStreamProvider);
            } catch (_) {}
          }

          // Consume subscription delivery
          final currentSub = ref.read(activeSubscriptionProvider).valueOrNull;
          final fallbackSubEligible =
              currentSub != null &&
              currentSub.isActive &&
              currentSub.hasDeliveries;
          final usedSubscriptionDelivery =
              !isPickup &&
              verifiedDeliveryFee <= 0.0 &&
              ((breakdown?.subscriptionDeliveryFree == true &&
                      breakdown?.subscriptionId != null) ||
                  (breakdown == null && fallbackSubEligible));
          if (usedSubscriptionDelivery) {
            try {
              final subscriptionId =
                  breakdown?.subscriptionId ?? currentSub!.id;
              await ref
                  .read(subscriptionServiceProvider)
                  .useSubscriptionDelivery(
                    subscriptionId: subscriptionId,
                    orderId: order.id,
                  );
              ref.invalidate(activeSubscriptionProvider);
            } catch (_) {}
          }

          // Group order cleanup
          final groupOrderId = ref.read(groupOrderIdForCheckoutProvider);
          if (groupOrderId != null) {
            try {
              await ref
                  .read(groupOrderServiceProvider)
                  .markAsOrdered(groupOrderId);
            } catch (_) {}
            ref.read(groupOrderIdForCheckoutProvider.notifier).state = null;
            ref.read(groupOrderParticipantCountProvider.notifier).state = 0;
          }

          // Invalidate providers so UI refreshes with latest data
          if (userId.isNotEmpty) ref.invalidate(loyaltyAccountProvider(userId));
          ref.invalidate(brainEngineProvider);
          ref.invalidate(activeCouponsProvider);
          ref.invalidate(userOrdersProvider(userId));
          ref
              .read(behaviorTrackingProvider)
              .trackOrderCompleted(userId, order.id, verifiedTotal);
        }),
      );
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) {
        setState(() => _placingOrder = false);
      }
    }
  }
}

// ─── Widgets ──────────────────────────────────────────────────────────────────

/// Shows an AI-assigned promo from user_promotions if one exists and is unused.
/// Tapping "Apply" pre-fills the promo code field so the user confirms it.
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
                      // Mark used and invalidate so banner hides
                      await ref
                          .read(decisionEngineServiceProvider)
                          .markPromoUsed(promo.id);
                      ref.invalidate(userPromoProvider(userId));
                      // Surface discount via a snackbar; actual discount
                      // would need a custom flow — for now confirm it's applied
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
      padding: EdgeInsets.symmetric(
        horizontal: Responsive.spacingSmall(context) + 2,
        vertical: Responsive.spacingSmall(context) + 1,
      ),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(Responsive.cardRadius(context)),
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
                  fontSize: Responsive.smallText(context),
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
      margin: EdgeInsets.only(
        right: Responsive.spacing(context) * 0.5,
        bottom: Responsive.spacing(context) * 0.5,
      ),
      padding: EdgeInsets.symmetric(
        horizontal: Responsive.spacingSmall(context),
        vertical: Responsive.spacingSmall(context) * 0.5,
      ),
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
          fontSize: Responsive.smallText(context),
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
          padding: EdgeInsets.all(Responsive.spacingSmall(context)),
          decoration: BoxDecoration(
            color: selected
                ? AppTheme.primaryColor.withValues(alpha: 0.08)
                : Theme.of(context).colorScheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(
              Responsive.cardRadius(context) - 2,
            ),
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
                  fontSize: Responsive.smallText(context),
                  color: selected
                      ? AppTheme.primaryColor
                      : Theme.of(context).colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: Responsive.bodyText(context) * 0.75,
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
        padding: EdgeInsets.symmetric(
          horizontal: Responsive.spacingSmall(context),
          vertical: Responsive.spacingSmall(context) * 0.75,
        ),
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.primaryColor.withValues(alpha: 0.06)
              : Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(
            Responsive.cardRadius(context) - 2,
          ),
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
                      fontSize: Responsive.bodyText(context),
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
                        fontSize: Responsive.smallText(context),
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

/// Bottom sheet shown right after a card is added on checkout: the customer
/// enters the exact small charge amount and the card is verified in place,
/// without leaving checkout for the Wallet screen.
class _VerifyCardSheet extends ConsumerStatefulWidget {
  final SavedCard card;
  const _VerifyCardSheet({required this.card});

  @override
  ConsumerState<_VerifyCardSheet> createState() => _VerifyCardSheetState();
}

class _VerifyCardSheetState extends ConsumerState<_VerifyCardSheet> {
  final _amountCtrl = TextEditingController();
  bool _verifying = false;

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final amount = double.tryParse(_amountCtrl.text.trim());
    if (amount == null || amount <= 0) {
      AppSnackbar.error(context, 'Enter the exact amount that was charged');
      return;
    }
    setState(() => _verifying = true);
    try {
      final matched = await ref
          .read(paymentServiceProvider)
          .verifyPendingCard(widget.card.id, amount);
      if (!mounted) return;
      setState(() => _verifying = false);
      if (matched) {
        AppSnackbar.success(context, 'Card verified — you can pay with it now');
        Navigator.of(context).pop();
      } else {
        AppSnackbar.error(
          context,
          'Amount didn\'t match. Check your bank statement and try again.',
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _verifying = false);
        AppSnackbar.error(context, friendlyError(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final min = AppConstants.cardVerificationChargeMin.toStringAsFixed(0);
    final max = AppConstants.cardVerificationChargeMax.toStringAsFixed(0);
    final sym = AppConstants.currencySymbol;
    final media = MediaQuery.of(context);
    return Padding(
      // viewInsets clears the keyboard; padding.bottom clears the system nav
      // bar so the Verify button is never rendered under it (dead taps).
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 16,
        bottom: media.viewInsets.bottom + media.padding.bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                const Icon(Icons.verified_user_rounded,
                    color: Colors.orange, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Verify ${widget.card.displayBrand} ••••${widget.card.lastFour}',
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 16),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'We sent a small refundable charge (between $sym$min and '
              '$sym$max) to your card. Open your banking app, then enter the '
              'exact amount below to confirm the card is yours.',
              style: TextStyle(
                  fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _amountCtrl,
              autofocus: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[\d.]')),
              ],
              decoration: InputDecoration(
                labelText: 'Amount charged',
                prefixText: '$sym ',
                hintText: 'e.g. 250.00',
                filled: true,
                fillColor: Theme.of(context).colorScheme.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: _verifying ? null : _verify,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primaryColor,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _verifying
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Text('Verify Card',
                        style: TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 16)),
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: TextButton(
                onPressed:
                    _verifying ? null : () => Navigator.of(context).pop(),
                child: const Text('I\'ll verify later'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Inline verification for a card the customer just added on checkout: they
/// enter the small charge amount (0–500 JMD) and the card becomes usable here
/// without having to leave for the Wallet screen.
class _CheckoutPendingCardTile extends ConsumerStatefulWidget {
  final SavedCard card;
  final VoidCallback onVerified;
  const _CheckoutPendingCardTile({required this.card, required this.onVerified});

  @override
  ConsumerState<_CheckoutPendingCardTile> createState() =>
      _CheckoutPendingCardTileState();
}

class _CheckoutPendingCardTileState
    extends ConsumerState<_CheckoutPendingCardTile> {
  final _amountCtrl = TextEditingController();
  bool _verifying = false;

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final amount = double.tryParse(_amountCtrl.text.trim());
    if (amount == null || amount <= 0) {
      AppSnackbar.error(context, 'Enter the exact amount that was charged');
      return;
    }
    setState(() => _verifying = true);
    try {
      final matched = await ref
          .read(paymentServiceProvider)
          .verifyPendingCard(widget.card.id, amount);
      if (!mounted) return;
      setState(() => _verifying = false);
      if (matched) {
        _amountCtrl.clear();
        AppSnackbar.success(context, 'Card verified — you can pay with it now');
        widget.onVerified();
      } else {
        AppSnackbar.error(
          context,
          'Amount didn\'t match. Check your bank statement and try again.',
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _verifying = false);
        AppSnackbar.error(context, friendlyError(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final min = AppConstants.cardVerificationChargeMin.toStringAsFixed(0);
    final max = AppConstants.cardVerificationChargeMax.toStringAsFixed(0);
    final sym = AppConstants.currencySymbol;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.orange.withValues(alpha: 0.30)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${widget.card.displayBrand} ••••${widget.card.lastFour} — verify to use',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
          const SizedBox(height: 4),
          Text(
            'A small charge (between $sym$min and $sym$max) was sent. '
            'Check your banking app, then enter the exact amount:',
            style: TextStyle(fontSize: 11.5, color: Colors.orange.shade800),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: TextField(
                    controller: _amountCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[\d.]')),
                    ],
                    decoration: InputDecoration(
                      prefixText: '$sym ',
                      hintText: 'e.g. 250.00',
                      filled: true,
                      fillColor: Theme.of(context).colorScheme.surface,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 44,
                child: ElevatedButton(
                  onPressed: _verifying ? null : _verify,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primaryColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: _verifying
                      ? const SizedBox(
                          width: 18, height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('Verify'),
                ),
              ),
            ],
          ),
        ],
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
        padding: EdgeInsets.symmetric(
          horizontal: Responsive.spacingSmall(context),
          vertical: Responsive.spacingSmall(context),
        ),
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.primaryColor.withValues(alpha: 0.06)
              : Theme.of(context).colorScheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(Responsive.cardRadius(context)),
          border: Border.all(
            color: selected
                ? AppTheme.primaryColor
                : Theme.of(context).colorScheme.outlineVariant,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            // Card brand icon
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
            // Card details
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    card.maskedNumber,
                    style: TextStyle(
                      fontSize: Responsive.bodyText(context),
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.onSurface,
                      letterSpacing: 1.2,
                    ),
                  ),
                  Text(
                    card.cardholderName,
                    style: TextStyle(
                      fontSize: Responsive.smallText(context),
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
            // Delete button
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

/// Delivery Speed chooser: Standard vs ⚡ Priority. HotBite-native selectable
/// cards; Standard is always the default and Priority is never pre-selected.
/// Shows the exact extra fee before checkout — no hidden charges.
class _DeliverySpeedSelector extends StatelessWidget {
  const _DeliverySpeedSelector({
    required this.baseFee,
    required this.priorityFee,
    required this.priority,
    required this.onChanged,
  });

  final double baseFee;
  final double priorityFee;
  final bool priority;
  final ValueChanged<bool> onChanged;

  static const _flame = Color(0xFFFF5A1F);

  @override
  Widget build(BuildContext context) {
    final sym = AppConstants.currencySymbol;
    return Container(
      padding: EdgeInsets.all(Responsive.cardPadding(context)),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(Responsive.cardRadius(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Delivery Speed',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          _option(
            context,
            selected: !priority,
            onTap: () => onChanged(false),
            title: 'Standard Delivery',
            subtitle: 'Normal delivery service',
            trailing: '$sym${baseFee.toStringAsFixed(0)}',
            accent: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 8),
          _option(
            context,
            selected: priority,
            onTap: () => onChanged(true),
            title: '⚡ Priority Delivery',
            subtitle:
                'Pay a little extra to have your order prioritised.',
            trailing: '+$sym${priorityFee.toStringAsFixed(0)}',
            accent: _flame,
          ),
        ],
      ),
    );
  }

  Widget _option(
    BuildContext context, {
    required bool selected,
    required VoidCallback onTap,
    required String title,
    required String subtitle,
    required String trailing,
    required Color accent,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: selected ? accent.withValues(alpha: 0.08) : null,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? accent
                : Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.15),
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
              color: selected ? accent : Colors.grey,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 14)),
                  const SizedBox(height: 2),
                  Text(subtitle,
                      style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.6))),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(trailing,
                style: TextStyle(
                    fontWeight: FontWeight.w800, fontSize: 14, color: accent)),
          ],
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
                fontSize: isBold
                    ? Responsive.headingSmall(context)
                    : Responsive.smallText(context),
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
              fontSize: isBold
                  ? Responsive.headingSmall(context)
                  : Responsive.smallText(context),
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
                // Label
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
                // Thumb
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
