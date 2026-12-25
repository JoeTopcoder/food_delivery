import 'package:confetti/confetti.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../config/app_constants.dart';
import '../../../../providers/auth_user/address_provider.dart';
import '../../../../providers/auth_user/auth_provider.dart';
import '../../../../providers/money/payment_provider.dart';
import '../../../../providers/money/wallet_provider.dart';
import '../../../../models/user/address_model.dart';
import '../../../../utils/app_theme.dart';
import '../../../../utils/app_feedback_widgets.dart';
import '../../../../utils/friendly_error.dart';
import '../../models/pharmacy_models.dart';
import '../../providers/pharmacy_providers.dart';
import 'pharmacy_orders_screen.dart' show pharmacyMoney, PharmacyOrdersScreen;

const _green = Color(0xFF0E9F6E);

/// Over-the-counter / wellness marketplace: products legally eligible for direct
/// purchase (classification otc / general_retail / pharmacist_supervised — never
/// prescription-only). A simple single-pharmacy cart → OTC order → pay.
class PharmacyOtcScreen extends ConsumerStatefulWidget {
  const PharmacyOtcScreen({super.key, this.title = 'Over-the-Counter'});
  final String title;
  @override
  ConsumerState<PharmacyOtcScreen> createState() => _PharmacyOtcScreenState();
}

class _PharmacyOtcScreenState extends ConsumerState<PharmacyOtcScreen> {
  // productId -> {product, qty}; constrained to one pharmacy per order.
  final Map<String, Map<String, dynamic>> _cart = {};
  String? _cartPharmacyId;

  int get _totalCents => _cart.values.fold(
      0, (s, e) => s + ((e['product']['price_cents'] as num).toInt() * (e['qty'] as int)));

  void _add(Map<String, dynamic> product) {
    final pid = product['pharmacy_id'].toString();
    if (_cartPharmacyId != null && _cartPharmacyId != pid) {
      AppSnackbar.info(context,
          'Your cart has items from another pharmacy. Clear it to switch.');
      return;
    }
    setState(() {
      _cartPharmacyId = pid;
      final id = product['id'].toString();
      final existing = _cart[id];
      _cart[id] = {
        'product': product,
        'qty': ((existing?['qty'] as int?) ?? 0) + 1,
      };
    });
  }

  void _remove(String id) {
    setState(() {
      final e = _cart[id];
      if (e == null) return;
      final q = (e['qty'] as int) - 1;
      if (q <= 0) {
        _cart.remove(id);
      } else {
        _cart[id] = {'product': e['product'], 'qty': q};
      }
      if (_cart.isEmpty) _cartPharmacyId = null;
    });
  }

  Future<void> _checkout() async {
    // Food-style checkout screen (delivery address, payment, summary, Pay Now).
    final items = _cart.values
        .map((e) => {
              'product': e['product'] as Map<String, dynamic>,
              'qty': e['qty'] as int,
            })
        .toList();
    final paid = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => OtcCheckoutScreen(
          pharmacyId: _cartPharmacyId!,
          items: items,
        ),
      ),
    );
    if (paid == true && mounted) {
      setState(() {
        _cart.clear();
        _cartPharmacyId = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(otcProductsProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        backgroundColor: _green,
        foregroundColor: Colors.white,
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Could not load: $e')),
        data: (all) {
          // When opened from a category tile, show only that category.
          const categories = {
            'Pain and fever', 'Cold and flu', 'First aid', 'Mother and baby',
          };
          final products = categories.contains(widget.title)
              ? all
                  .where((p) =>
                      (p['category'] ?? '').toString().toLowerCase() ==
                      widget.title.toLowerCase())
                  .toList()
              : all;
          if (products.isEmpty) {
            return const Center(
                child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('No products available yet.'),
            ));
          }
          return GridView.builder(
            padding: const EdgeInsets.all(16),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.72,
            ),
            itemCount: products.length,
            itemBuilder: (_, i) {
              final p = products[i];
              final id = p['id'].toString();
              final qty = (_cart[id]?['qty'] as int?) ?? 0;
              return _ProductCard(
                product: p,
                qty: qty,
                onAdd: () => _add(p),
                onRemove: () => _remove(id),
              );
            },
          );
        },
      ),
      bottomNavigationBar: _cart.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: ElevatedButton(
                  onPressed: _checkout,
                  style: ElevatedButton.styleFrom(
                      backgroundColor: _green,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14)),
                  child: Text(
                      'Checkout · ${pharmacyMoney(_totalCents)} (+ fees)'),
                ),
              ),
            ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({
    required this.product,
    required this.qty,
    required this.onAdd,
    required this.onRemove,
  });
  final Map<String, dynamic> product;
  final int qty;
  final VoidCallback onAdd;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final price = (product['price_cents'] as num?)?.toInt() ?? 0;
    final img = product['image_url']?.toString();
    final pharmacy = (product['pharmacies'] is Map)
        ? product['pharmacies']['business_name']?.toString()
        : null;
    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(14)),
              child: img != null && img.isNotEmpty
                  ? Image.network(img,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => _ph(scheme))
                  : _ph(scheme),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text((product['name'] ?? '').toString(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 13.5)),
                if (pharmacy != null)
                  Text(pharmacy,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          TextStyle(fontSize: 11, color: scheme.onSurfaceVariant)),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(pharmacyMoney(price),
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                    if (qty == 0)
                      InkWell(
                        onTap: onAdd,
                        child: const CircleAvatar(
                            radius: 14,
                            backgroundColor: _green,
                            child: Icon(Icons.add_rounded,
                                size: 18, color: Colors.white)),
                      )
                    else
                      Row(children: [
                        InkWell(
                            onTap: onRemove,
                            child: const Icon(Icons.remove_circle_outline_rounded,
                                color: _green)),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Text('$qty',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800)),
                        ),
                        InkWell(
                            onTap: onAdd,
                            child: const Icon(Icons.add_circle_rounded,
                                color: _green)),
                      ]),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _ph(ColorScheme scheme) => Container(
        color: scheme.surfaceContainerHighest,
        child: Icon(Icons.medication_rounded,
            size: 36, color: scheme.onSurfaceVariant),
      );
}

/// OTC checkout — mirrors the food/prescription checkout look (delivery address,
/// delivery time, payment method, order summary, terms, "Pay Now" bar) and is a
/// true Pay Now: places the OTC order then settles it (sandbox) in one tap.
class OtcCheckoutScreen extends ConsumerStatefulWidget {
  const OtcCheckoutScreen({
    super.key,
    required this.pharmacyId,
    required this.items, // [{product: {...}, qty: int}]
  });
  final String pharmacyId;
  final List<Map<String, dynamic>> items;

  @override
  ConsumerState<OtcCheckoutScreen> createState() => _OtcCheckoutScreenState();
}

class _OtcCheckoutScreenState extends ConsumerState<OtcCheckoutScreen> {
  bool _busy = false;
  int _method = 1; // 0 card, 1 wallet
  bool _agree = false;
  bool _addressConfirmed = false;
  bool _scheduled = false;
  final _notesCtrl = TextEditingController();

  int get _subtotalCents => widget.items.fold(
      0,
      (s, e) =>
          s +
          ((e['product']['price_cents'] as num).toInt() * (e['qty'] as int)));

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _payNow(int total) async {
    final selected = ref.read(selectedAddressProvider);
    final address = selected?.address.trim() ?? '';
    if (address.isEmpty) {
      AppSnackbar.info(context, 'Add a delivery address in your account first.');
      return;
    }
    setState(() => _busy = true);
    try {
      final svc = ref.read(pharmacyServiceProvider);
      final payload = widget.items
          .map((e) => {
                'product_id': e['product']['id'].toString(),
                'qty': e['qty'] as int,
              })
          .toList();
      // 1) Create the pharmacy order (pending payment).
      final order = await svc.placeOtcOrder(
        pharmacyId: widget.pharmacyId,
        items: payload,
        deliveryAddress: address,
      );

      // 2) Collect payment. Card → live Stripe Payment Sheet; Wallet → in-app.
      if (_method == 0) {
        final user = ref.read(currentUserProvider);
        final intentId = await ref.read(paymentServiceProvider).presentPharmacyStripeSheet(
              pharmacyOrderId: order.id,
              amount: total / 100.0,
              customerEmail: user?.email,
              customerName: user?.name,
            );
        if (intentId == null) {
          // User cancelled the card sheet — order stays unpaid on the Orders tab.
          ref.invalidate(myPharmacyOrdersProvider);
          if (mounted) {
            AppSnackbar.info(context,
                'Payment cancelled. Your order is saved — pay it on the Orders tab.');
            Navigator.pop(context, true);
          }
          return;
        }
      }

      // 3) Mark the pharmacy order paid so the pharmacy can start packing.
      await svc.paySandbox(order.id);
      ref.invalidate(myPharmacyOrdersProvider);
      if (!mounted) return;

      // 4) Celebrate + show the order.
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => OtcOrderSuccessScreen(order: order, totalCents: total),
        ),
      );
      if (mounted) Navigator.pop(context, true); // back to OTC, clear cart
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final feesAsync = ref.watch(otcFeesProvider);
    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        title: Text('Checkout',
            style: TextStyle(
                fontWeight: FontWeight.w800,
                color: Theme.of(context).colorScheme.onSurface)),
        centerTitle: true,
      ),
      body: SafeArea(
        child: feesAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('Could not load: $e')),
          data: (fees) {
            final total =
                _subtotalCents + fees.deliveryCents + fees.serviceFeeCents;
            final canPay = !_busy && _agree && _addressConfirmed;
            return Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                    children: [
                      _addressSection(),
                      const SizedBox(height: 12),
                      _deliveryTimeSection(),
                      const SizedBox(height: 12),
                      _paymentSection(),
                      const SizedBox(height: 12),
                      _summarySection(fees.deliveryCents, fees.serviceFeeCents,
                          total),
                      const SizedBox(height: 12),
                      _instructionsSection(),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
                _agreeRow(),
                _payBar(total, canPay),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _section(String title, IconData icon, Widget child) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.colorScheme.outlineVariant, width: 0.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(icon, size: 16, color: AppTheme.primaryColor),
            const SizedBox(width: 6),
            Text(title,
                style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: theme.colorScheme.onSurface)),
          ]),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }

  Widget _addressSection() {
    final userId = ref.watch(currentUserIdProvider);
    final addrsAsync =
        userId == null ? null : ref.watch(userAddressesProvider(userId));
    final selected = ref.watch(selectedAddressProvider);
    final addrs = addrsAsync?.valueOrNull ?? const <UserAddress>[];
    return _section(
      'Delivery Address',
      Icons.location_on_rounded,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (addrs.length > 1)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final a in addrs)
                  _AddrChip(
                    label: a.label.isEmpty ? 'Address' : a.label,
                    selected: selected?.id == a.id,
                    onTap: () => ref
                        .read(selectedAddressIdProvider.notifier)
                        .select(a.id),
                  ),
              ],
            ),
          if (addrs.length > 1) const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                  width: 0.6),
            ),
            child: Row(children: [
              const Icon(Icons.location_on_rounded,
                  color: Colors.redAccent, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  selected?.address.trim().isNotEmpty == true
                      ? selected!.address.trim()
                      : 'Add a delivery address in your account',
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, fontSize: 13.5),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 10),
          InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: selected == null
                ? null
                : () => setState(() => _addressConfirmed = !_addressConfirmed),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: _addressConfirmed
                    ? const Color(0xFFD9F0E3)
                    : const Color(0xFFF1F1F3),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(
                  _addressConfirmed
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 18,
                  color: _addressConfirmed
                      ? const Color(0xFF0F8A4F)
                      : Colors.grey,
                ),
                const SizedBox(width: 8),
                Text(
                  _addressConfirmed
                      ? 'Address confirmed — tap to change'
                      : 'Confirm delivery address',
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: _addressConfirmed
                          ? const Color(0xFF0B5E37)
                          : Colors.black87),
                ),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _deliveryTimeSection() {
    return _section(
      'Delivery Time',
      Icons.schedule_rounded,
      Row(children: [
        Expanded(
            child: _timeBox('ASAP', 'Once packed & sealed', !_scheduled,
                () => setState(() => _scheduled = false))),
        const SizedBox(width: 10),
        Expanded(
            child: _timeBox('Schedule', 'Pick a time', _scheduled,
                () => setState(() => _scheduled = true))),
      ]),
    );
  }

  Widget _timeBox(String title, String sub, bool selected, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
              color: selected
                  ? AppTheme.primaryColor
                  : Theme.of(context).colorScheme.outlineVariant,
              width: selected ? 1.4 : 0.6),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: selected ? AppTheme.primaryColor : Colors.black87)),
          const SizedBox(height: 2),
          Text(sub, style: const TextStyle(fontSize: 12, color: Colors.grey)),
        ]),
      ),
    );
  }

  Widget _paymentSection() {
    final walletAsync = ref.watch(walletBalanceStreamProvider);
    final bal = walletAsync.valueOrNull?.balance ?? 0;
    return _section(
      'Payment Method',
      Icons.payment_rounded,
      Column(children: [
        _payMethod(1, Icons.account_balance_wallet_rounded, 'Wallet',
            'Balance: ${AppConstants.currencySymbol}${bal.toStringAsFixed(2)}'),
        const SizedBox(height: 8),
        _payMethod(0, Icons.credit_card_rounded, 'Credit / Debit Card',
            'Visa, Mastercard, and more'),
      ]),
    );
  }

  Widget _summarySection(int deliveryCents, int serviceFeeCents, int total) {
    return _section(
      'Order Summary',
      Icons.receipt_long_rounded,
      Column(children: [
        for (var i = 0; i < widget.items.length; i++) ...[
          if (i > 0) const Divider(height: 20),
          _itemRow(widget.items[i]),
        ],
        const Divider(height: 24),
        _line('Subtotal', _subtotalCents),
        _line('Delivery', deliveryCents),
        _line('Service Fee', serviceFeeCents),
        const Divider(height: 20),
        _line('Total', total, bold: true),
      ]),
    );
  }

  Widget _instructionsSection() {
    return _section(
      'Special Instructions',
      Icons.notes_rounded,
      TextField(
        controller: _notesCtrl,
        maxLines: 2,
        decoration: InputDecoration(
          hintText: 'Leave at gate, call on arrival…',
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        ),
      ),
    );
  }

  Widget _agreeRow() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(children: [
        Checkbox(
          value: _agree,
          onChanged: (v) => setState(() => _agree = v ?? false),
        ),
        const Expanded(
          child: Text('I agree to the HotBite terms and conditions',
              style: TextStyle(fontSize: 14)),
        ),
      ]),
    );
  }

  Widget _payBar(int total, bool canPay) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
      child: SizedBox(
        width: double.infinity,
        height: 54,
        child: ElevatedButton(
          onPressed: canPay ? () => _payNow(total) : null,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.primaryColor,
            disabledBackgroundColor: const Color(0xFFD9D9DD),
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          child: _busy
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                      strokeWidth: 2.4, color: Colors.white))
              : Text('Pay Now — ${pharmacyMoney(total)}',
                  style:
                      const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        ),
      ),
    );
  }

  Widget _itemRow(Map<String, dynamic> it) {
    final p = it['product'] as Map<String, dynamic>;
    final qty = it['qty'] as int;
    final line = (p['price_cents'] as num).toInt() * qty;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text((p['name'] ?? '').toString(),
                  style:
                      const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text('Qty $qty',
                  style: const TextStyle(fontSize: 12.5, color: Colors.grey)),
            ],
          ),
        ),
        Text(pharmacyMoney(line),
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
      ],
    );
  }

  Widget _line(String k, int cents, {bool bold = false}) {
    final color = bold ? Colors.black : Colors.black87;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k,
              style: TextStyle(
                  fontSize: bold ? 18 : 14,
                  fontWeight: bold ? FontWeight.w900 : FontWeight.w500,
                  color: color)),
          Text(pharmacyMoney(cents),
              style: TextStyle(
                  fontSize: bold ? 18 : 14,
                  fontWeight: bold ? FontWeight.w900 : FontWeight.w700,
                  color: color)),
        ],
      ),
    );
  }

  Widget _payMethod(int value, IconData icon, String title, String sub) {
    final selected = _method == value;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => setState(() => _method = value),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
              color: selected
                  ? AppTheme.primaryColor
                  : Theme.of(context).colorScheme.outlineVariant,
              width: selected ? 1.4 : 0.6),
        ),
        child: Row(
          children: [
            Icon(icon, color: AppTheme.primaryColor, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w700)),
                  Text(sub,
                      style:
                          const TextStyle(fontSize: 12.5, color: Colors.grey)),
                ],
              ),
            ),
            Icon(
              selected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: selected ? AppTheme.primaryColor : Colors.grey,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }
}

class _AddrChip extends StatelessWidget {
  const _AddrChip(
      {required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? AppTheme.primaryColor : const Color(0xFFEDEDF0),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(label,
            style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: selected ? Colors.white : Colors.black87)),
      ),
    );
  }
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
