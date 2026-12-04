import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../utils/app_feedback_widgets.dart';
import '../../../../utils/friendly_error.dart';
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
  bool _busy = false;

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
    final address = await _askAddress();
    if (address == null || address.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      final items = _cart.entries
          .map((e) => {'product_id': e.key, 'qty': e.value['qty']})
          .toList();
      final order = await ref.read(pharmacyServiceProvider).placeOtcOrder(
            pharmacyId: _cartPharmacyId!,
            items: items,
            deliveryAddress: address.trim(),
          );
      if (!mounted) return;
      setState(() {
        _cart.clear();
        _cartPharmacyId = null;
      });
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Order placed'),
          content: Text('Order ${order.referenceNo} created. Pay on the Orders '
              'tab to start preparation.'),
          actions: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: _green, foregroundColor: Colors.white),
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) =>
                            const PharmacyOrdersScreen(initialTab: 1)));
              },
              child: const Text('Go to orders'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _askAddress() {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delivery address'),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Place order'),
          ),
        ],
      ),
    );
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
        data: (products) {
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
                  onPressed: _busy ? null : _checkout,
                  style: ElevatedButton.styleFrom(
                      backgroundColor: _green,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14)),
                  child: _busy
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : Text(
                          'Place order · ${pharmacyMoney(_totalCents)} (+ fees)'),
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
