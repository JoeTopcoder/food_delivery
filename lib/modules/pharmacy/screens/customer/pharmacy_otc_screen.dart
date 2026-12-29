import 'package:confetti/confetti.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../providers/auth_user/address_provider.dart';
import '../../../../providers/money/payment_provider.dart';
import '../../../../utils/app_theme.dart';
import '../../models/pharmacy_models.dart';
import '../../providers/pharmacy_providers.dart';
import '../../providers/otc_cart_provider.dart';
import '../../providers/selected_pharmacy_provider.dart';
import 'pharmacy_ui.dart';
import 'pharmacy_select_screen.dart';
import 'pharmacy_orders_screen.dart' show pharmacyMoney, PharmacyOrdersScreen;
import '../../../../screens/customer/ordering/cart_screen.dart';
import '../../../../screens/customer/ordering/checkout_screen.dart';

const _green = Color(0xFF0E9F6E);

/// Over-the-counter / wellness marketplace: products legally eligible for direct
/// purchase (classification otc / general_retail / pharmacist_supervised — never
/// prescription-only). A simple single-pharmacy cart → OTC order → pay.
class PharmacyOtcScreen extends ConsumerStatefulWidget {
  const PharmacyOtcScreen({
    super.key,
    this.pharmacy,
    this.initialCategory,
    this.focusSearch = false,
  });

  /// The pharmacy whose shelf is shown. When null, the globally-selected
  /// pharmacy is used.
  final Pharmacy? pharmacy;

  /// Optional category to pre-select (from a category tile on the home grid).
  final String? initialCategory;

  /// When true the search field is shown auto-focused on open.
  final bool focusSearch;

  @override
  ConsumerState<PharmacyOtcScreen> createState() => _PharmacyOtcScreenState();
}

class _PharmacyOtcScreenState extends ConsumerState<PharmacyOtcScreen> {
  final _searchCtrl = TextEditingController();
  final _searchFocus = FocusNode();
  String _query = '';
  late String _category;
  bool _searchOpen = false;

  static const _categories = <String>[
    'All',
    'Pain and fever',
    'Cold and flu',
    'First aid',
    'Mother and baby',
  ];

  @override
  void initState() {
    super.initState();
    _category = widget.initialCategory ?? 'All';
    if (widget.focusSearch) {
      _searchOpen = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _searchFocus.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _add(Map<String, dynamic> product, String pharmacyName) =>
      addOtcProduct(context, ref, product, pharmacyName);

  void _remove(String id) => ref.read(otcCartProvider.notifier).decrement(id);

  @override
  Widget build(BuildContext context) {
    final pharmacy = widget.pharmacy ?? ref.watch(selectedPharmacyProvider);
    final cart = ref.watch(otcCartProvider);
    final cartCount = cart.fold<int>(0, (s, e) => s + e.qty);
    final color =
        pharmacy == null ? Pharm.green : Pharm.awningFor(pharmacy.id);

    if (pharmacy == null) {
      return const PharmScaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final async = ref.watch(pharmacyOtcProductsProvider(pharmacy.id));

    return PharmScaffold(
      body: Column(
        children: [
          // Awning header band with back + cart.
          Stack(
            children: [
              PharmAwningBand(color: color, height: 150),
              SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const PharmBackButton(),
                      _CartButton(
                        count: cartCount,
                        onTap: cart.isEmpty
                            ? null
                            : () => openOtcCart(context, ref,
                                storeName: pharmacy.businessName),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Pharmacy name + address + eta, with a Change control.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(pharmacy.businessName, style: Pharm.h2),
                      const SizedBox(height: 2),
                      Text(pharmacy.address ?? 'Licensed partner pharmacy',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Pharm.sub),
                      const SizedBox(height: 2),
                      Text(Pharm.etaRange(pharmacy.responseTargetMins),
                          style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: Pharm.green)),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                _ChangeButton(onTap: () => _changePharmacy(context)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          if (_searchOpen)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: TextField(
                controller: _searchCtrl,
                focusNode: _searchFocus,
                textInputAction: TextInputAction.search,
                style: Pharm.body,
                onChanged: (v) =>
                    setState(() => _query = v.trim().toLowerCase()),
                decoration: InputDecoration(
                  hintText: 'Search ${pharmacy.businessName}',
                  hintStyle: Pharm.sub,
                  prefixIcon: const Icon(Icons.search_rounded, color: Pharm.muted),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.close_rounded, color: Pharm.muted),
                    onPressed: () {
                      _searchCtrl.clear();
                      setState(() {
                        _query = '';
                        _searchOpen = false;
                      });
                    },
                  ),
                  isDense: true,
                  filled: true,
                  fillColor: Pharm.card,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: Pharm.field),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: Pharm.field),
                  ),
                ),
              ),
            ),
          // Category chips.
          SizedBox(
            height: 46,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _categories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) => PharmPill(
                label: _categories[i],
                selected: _category == _categories[i],
                onTap: () => setState(() => _category = _categories[i]),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: async.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) =>
                  Center(child: Text('Could not load: $e', style: Pharm.sub)),
              data: (all) {
                var products = _category == 'All'
                    ? all
                    : all
                        .where((p) =>
                            (p['category'] ?? '').toString().toLowerCase() ==
                            _category.toLowerCase())
                        .toList();
                if (_query.isNotEmpty) {
                  products = products.where((p) {
                    final hay = [p['name'], p['category'], p['description']]
                        .map((e) => (e ?? '').toString().toLowerCase())
                        .join(' ');
                    return hay.contains(_query);
                  }).toList();
                }
                if (products.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _query.isEmpty
                            ? 'No products in this category yet.'
                            : 'No products match “${_searchCtrl.text.trim()}”.',
                        textAlign: TextAlign.center,
                        style: Pharm.sub,
                      ),
                    ),
                  );
                }
                return GridView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  gridDelegate:
                      const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 14,
                    crossAxisSpacing: 14,
                    childAspectRatio: 0.74,
                  ),
                  itemCount: products.length,
                  itemBuilder: (_, i) {
                    final p = products[i];
                    final id = p['id'].toString();
                    final qty = ref.watch(otcCartProvider
                        .select((c) => c.fold<int>(
                            0, (s, e) => e.id == id ? s + e.qty : s)));
                    return PharmOtcProductCard(
                      product: p,
                      qty: qty,
                      onAdd: () => _add(p, pharmacy.businessName),
                      onRemove: () => _remove(id),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      bottomBar: cart.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: PharmPrimaryButton(
                  label:
                      'View basket · ${pharmacyMoney(ref.read(otcCartProvider.notifier).totalCents)} (+ fees)',
                  onPressed: () => openOtcCart(context, ref,
                      storeName: pharmacy.businessName),
                ),
              ),
            ),
    );
  }

  Future<void> _changePharmacy(BuildContext context) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const PharmacySelectScreen()),
    );
    if (mounted) setState(() {});
  }
}

/// White circular cart button with a red count badge, for the awning header.
class _CartButton extends StatelessWidget {
  const _CartButton({required this.count, required this.onTap});
  final int count;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              const Icon(Icons.shopping_bag_outlined,
                  size: 20, color: Pharm.ink),
              if (count > 0)
                Positioned(
                  right: 4,
                  top: 4,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    constraints:
                        const BoxConstraints(minWidth: 16, minHeight: 16),
                    decoration: const BoxDecoration(
                        color: Color(0xFFEF4444), shape: BoxShape.circle),
                    child: Text('$count',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            height: 1)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ChangeButton extends StatelessWidget {
  const _ChangeButton({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return Material(
      color: Pharm.card,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Pharm.field),
          ),
          child: const Text('Change',
              style: TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w800, color: Pharm.ink)),
        ),
      ),
    );
  }
}

/// Adds an OTC product to the cart, honouring the one-pharmacy-per-basket rule.
/// If the cart already holds items from a different pharmacy, a "Start a new
/// basket at X?" sheet asks before clearing. Shared by the storefront grid and
/// the home preview so both behave identically.
Future<void> addOtcProduct(BuildContext context, WidgetRef ref,
    Map<String, dynamic> product, String pharmacyName) async {
  final notifier = ref.read(otcCartProvider.notifier);
  if (notifier.isDifferentPharmacy(product)) {
    final cart = ref.read(otcCartProvider);
    final oldName = cart.isNotEmpty && cart.first.product['pharmacies'] is Map
        ? (cart.first.product['pharmacies']['business_name']?.toString() ??
            'another pharmacy')
        : 'another pharmacy';
    final count = notifier.count;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Pharm.cream,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
              20, 24, 20, 20 + MediaQuery.of(ctx).padding.bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Start a new basket at $pharmacyName?', style: Pharm.h2),
              const SizedBox(height: 12),
              Text(
                'Your basket has $count ${count == 1 ? 'item' : 'items'} '
                'from $oldName. Starting a new one will remove them.',
                style: Pharm.body,
              ),
              const SizedBox(height: 22),
              PharmPrimaryButton(
                label: 'Keep my ${oldName.replaceAll(' Pharmacy', '')} basket',
                onPressed: () => Navigator.of(ctx).pop(false),
              ),
              const SizedBox(height: 12),
              PharmOutlineButton(
                label: 'Start new basket',
                onPressed: () => Navigator.of(ctx).pop(true),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok != true) return;
    notifier.clear();
  }
  notifier.add(product);
}

/// Opens the persistent OTC cart → real Cart screen (adjust qty) → real Checkout
/// screen (address + zone guard, schedule, saved-card/wallet, Pay), both shared
/// food screens in pharmacy mode. The cart is persisted so items survive leaving
/// the shop until checkout clears them. Reusable from any pharmacy surface.
Future<void> openOtcCart(BuildContext context, WidgetRef ref,
    {String storeName = 'Over-the-Counter'}) async {
  final cart = ref.read(otcCartProvider);
  final pharmacyId = ref.read(otcCartProvider.notifier).pharmacyId;
  if (cart.isEmpty || pharmacyId == null) return;
  final fees = await ref.read(otcFeesProvider.future);
  final svc = ref.read(pharmacyServiceProvider);
  if (!context.mounted) return;

  final cartLines = cart
      .map((e) => PharmacyCartLine(
            productId: e.id,
            name: e.name,
            unitCents: e.unitCents,
            qty: e.qty,
            raw: e.product,
          ))
      .toList();

  // Distance-based delivery estimate for the customer's current address, so the
  // cart shows the same fee the checkout + order will use.
  final addr0 = ref.read(selectedAddressProvider);
  int deliveryCents = fees.deliveryCents;
  try {
    final q = await svc.otcQuote(
      pharmacyId: pharmacyId,
      items:
          cartLines.map((e) => {'product_id': e.productId, 'qty': e.qty}).toList(),
      deliveryLat: addr0?.latitude,
      deliveryLng: addr0?.longitude,
    );
    deliveryCents = q.deliveryCents;
  } catch (_) {/* keep flat fallback */}
  if (!context.mounted) return;

  final paid = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) => CartScreen(
        pharmacy: PharmacyCartArgs(
          storeName: storeName,
          items: cartLines,
          deliveryCents: deliveryCents,
          onQtyChanged: (productId, qty) =>
              ref.read(otcCartProvider.notifier).setQty(productId, qty),
          onCheckout: (items) =>
              _openOtcCheckout(context, ref, pharmacyId, fees, items, storeName),
        ),
      ),
    ),
  );
  if (paid == true) {
    ref.read(otcCartProvider.notifier).clear();
  }
}

/// Pushes the shared checkout screen for the finalised OTC lines and returns true
/// once the order is placed and paid. Delivery + service fees are computed
/// server-side the same way as food (distance-based delivery + service formula).
Future<bool> _openOtcCheckout(
  BuildContext context,
  WidgetRef ref,
  String pharmacyId,
  ({int deliveryCents, int serviceFeeCents}) fallbackFees,
  List<PharmacyCartLine> items,
  String storeName,
) async {
  final subtotalCents = items.fold<int>(0, (s, e) => s + e.lineCents);
  final checkoutLines = items
      .map((e) =>
          PharmacyCheckoutLine(name: e.name, qty: e.qty, cents: e.unitCents))
      .toList();
  final rpcItems =
      items.map((e) => {'product_id': e.productId, 'qty': e.qty}).toList();
  final svc = ref.read(pharmacyServiceProvider);

  // Initial fee estimate for the currently selected address (server quote).
  final addr0 = ref.read(selectedAddressProvider);
  int initDelivery = fallbackFees.deliveryCents;
  int initService = fallbackFees.serviceFeeCents;
  try {
    final q = await svc.otcQuote(
      pharmacyId: pharmacyId,
      items: rpcItems,
      deliveryLat: addr0?.latitude,
      deliveryLng: addr0?.longitude,
    );
    initDelivery = q.deliveryCents;
    initService = q.serviceFeeCents;
  } catch (_) {/* keep fallback */}

  // Saved health cards the customer can optionally apply (default unticked).
  var insuranceOptions = <PharmacyInsuranceOption>[];
  try {
    final mine = await ref.read(myInsuranceProvider.future);
    insuranceOptions = mine.map((r) {
      final provider =
          (r['pharmacy_insurance_providers'] as Map?)?['name']?.toString() ??
              'Provider';
      final member = (r['member_no'] ?? '').toString();
      return PharmacyInsuranceOption(
        id: r['id'].toString(),
        label: member.isEmpty ? provider : '$provider · $member',
      );
    }).toList();
  } catch (_) {/* no insurance section if it can't load */}
  if (!context.mounted) return false;

  final paid = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) => CheckoutScreen(
        pharmacy: PharmacyCheckoutArgs(
          storeName: storeName,
          items: checkoutLines,
          subtotalCents: subtotalCents,
          deliveryCents: initDelivery,
          serviceCents: initService,
          insuranceOptions: insuranceOptions,
          recomputeFees: (lat, lng) async {
            final q = await svc.otcQuote(
              pharmacyId: pharmacyId,
              items: rpcItems,
              deliveryLat: lat,
              deliveryLng: lng,
            );
            return (
              deliveryCents: q.deliveryCents,
              serviceCents: q.serviceFeeCents
            );
          },
          onPay: (sel) async {
            // Place first so the server prices the order authoritatively, then
            // charge exactly that total. A failed card leaves a 'pending' order
            // the customer can retry from the Orders tab.
            final order = await svc.placeOtcOrder(
              pharmacyId: pharmacyId,
              items: rpcItems,
              deliveryAddress: sel.deliveryAddress ?? '',
              deliveryLat: sel.lat,
              deliveryLng: sel.lng,
              scheduledFor: sel.scheduledFor,
              insuranceId: sel.insuranceId,
            );
            final total = order.totalCents;
            if (sel.paymentMethod == 'stripe') {
              final pmId = sel.card?.stripePaymentMethodId;
              if (pmId == null || pmId.isEmpty) return false;
              await ref.read(paymentServiceProvider).payOrderWithSavedCardCvc(
                    orderId: 'pharmacy_otc_${order.id}',
                    jmdAmount: total / 100.0,
                    paymentMethodId: pmId,
                    type: 'pharmacy_otc',
                  );
            }
            await svc.paySandbox(order.id);
            ref.invalidate(myPharmacyOrdersProvider);
            if (context.mounted) {
              await Navigator.of(context).push(MaterialPageRoute(
                builder: (_) =>
                    OtcOrderSuccessScreen(order: order, totalCents: total),
              ));
            }
            return true;
          },
        ),
      ),
    ),
  );
  return paid == true;
}

/// Confetti confirmation after a paid OTC order (mirrors the food OrderSuccess).
class OtcOrderSuccessScreen extends StatefulWidget {
  const OtcOrderSuccessScreen(
      {super.key, required this.order, required this.totalCents});
  final PharmacyOrder order;
  final int totalCents;

  @override
  State<OtcOrderSuccessScreen> createState() => _OtcOrderSuccessScreenState();
}

class _OtcOrderSuccessScreenState extends State<OtcOrderSuccessScreen> {
  late final ConfettiController _confettiCtrl;

  @override
  void initState() {
    super.initState();
    _confettiCtrl = ConfettiController(duration: const Duration(seconds: 3));
    _confettiCtrl.play();
  }

  @override
  void dispose() {
    _confettiCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop();
      },
      child: Scaffold(
        body: Stack(
          children: [
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 100,
                      height: 100,
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.check_circle_rounded,
                          size: 64, color: Color(0xFF10B981)),
                    ),
                    const SizedBox(height: 24),
                    Text('Order placed',
                        style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.bold,
                            color: onSurface)),
                    const SizedBox(height: 8),
                    Text('Order #${widget.order.referenceNo}',
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: muted,
                            letterSpacing: 0.5)),
                    const SizedBox(height: 12),
                    Text(
                      'You paid ${pharmacyMoney(widget.totalCents)}. The pharmacy '
                      'will pack and seal your order, then a driver brings it with '
                      'a handover code.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 15, color: muted, height: 1.5),
                    ),
                    const SizedBox(height: 40),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () => Navigator.of(context).pushReplacement(
                          MaterialPageRoute(
                              builder: (_) =>
                                  const PharmacyOrdersScreen(initialTab: 1)),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primaryColor,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                          elevation: 0,
                        ),
                        child: const Text('View Order',
                            style: TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w600)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: muted,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                          side: const BorderSide(color: Color(0xFFE5E7EB)),
                        ),
                        child: const Text('Keep Shopping',
                            style: TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Align(
              alignment: Alignment.topCenter,
              child: ConfettiWidget(
                confettiController: _confettiCtrl,
                blastDirectionality: BlastDirectionality.explosive,
                numberOfParticles: 30,
                maxBlastForce: 30,
                minBlastForce: 10,
                emissionFrequency: 0.06,
                gravity: 0.2,
                shouldLoop: false,
                colors: const [
                  _green,
                  Color(0xFF10B981),
                  Color(0xFF6366F1),
                  Color(0xFFF59E0B),
                  Color(0xFFEC4899),
                  Color(0xFF3B82F6),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
