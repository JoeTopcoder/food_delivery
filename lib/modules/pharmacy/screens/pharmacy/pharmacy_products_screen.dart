import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../config/app_constants.dart';
import '../../../../utils/app_feedback_widgets.dart';
import '../../../../utils/friendly_error.dart';
import '../../providers/pharmacy_providers.dart';
import '../customer/pharmacy_orders_screen.dart' show pharmacyMoney;
import '../../../../screens/restaurant/orders/barcode_scan_screen.dart';

const _green = Color(0xFF0E9F6E);
const _lowStockThreshold = 5;

/// Pharmacy-side product & inventory management (Dashboard 04 + 05).
/// Lists every OTC product for the pharmacy (active + inactive), with inline
/// stock controls, an active toggle, and an add/edit sheet. Writes go straight
/// to `pharmacy_otc_products` — RLS `can_manage_pharmacy(pharmacy_id)` is the
/// gate, so only authorized staff of THIS pharmacy can change it.
class PharmacyProductsScreen extends ConsumerWidget {
  const PharmacyProductsScreen({
    super.key,
    required this.pharmacyId,
    required this.pharmacyName,
  });

  final String pharmacyId;
  final String pharmacyName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(managedProductsProvider(pharmacyId));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Products & Inventory'),
        backgroundColor: _green,
        foregroundColor: Colors.white,
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: _green,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Add product'),
        onPressed: () => _openEditor(context, ref, null),
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(friendlyError(e), textAlign: TextAlign.center),
          ),
        ),
        data: (products) {
          final lowCount = products
              .where((p) =>
                  (p['is_active'] == true) &&
                  ((p['stock_qty'] as int? ?? 0) <= _lowStockThreshold))
              .length;
          return RefreshIndicator(
            onRefresh: () async =>
                ref.invalidate(managedProductsProvider(pharmacyId)),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              children: [
                Text(pharmacyName,
                    style: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w900)),
                const SizedBox(height: 4),
                Text('${products.length} product(s)'
                    '${lowCount > 0 ? '  ·  $lowCount low/out of stock' : ''}',
                    style: TextStyle(
                        color: lowCount > 0 ? Colors.orange.shade800 : Colors.grey)),
                const SizedBox(height: 16),
                if (products.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 48),
                    child: Center(
                        child: Text(
                            'No products yet. Tap “Add product” to list one.',
                            textAlign: TextAlign.center)),
                  )
                else
                  for (final p in products)
                    _ProductTile(
                      pharmacyId: pharmacyId,
                      product: p,
                      onEdit: () => _openEditor(context, ref, p),
                    ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _openEditor(
      BuildContext context, WidgetRef ref, Map<String, dynamic>? product) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) =>
          _ProductEditor(pharmacyId: pharmacyId, product: product),
    );
    if (saved == true) ref.invalidate(managedProductsProvider(pharmacyId));
  }
}

class _ProductTile extends ConsumerStatefulWidget {
  const _ProductTile({
    required this.pharmacyId,
    required this.product,
    required this.onEdit,
  });
  final String pharmacyId;
  final Map<String, dynamic> product;
  final VoidCallback onEdit;

  @override
  ConsumerState<_ProductTile> createState() => _ProductTileState();
}

class _ProductTileState extends ConsumerState<_ProductTile> {
  bool _busy = false;

  Map<String, dynamic> get p => widget.product;

  Future<void> _mutate(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
      ref.invalidate(managedProductsProvider(widget.pharmacyId));
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final svc = ref.read(pharmacyServiceProvider);
    final stock = p['stock_qty'] as int? ?? 0;
    final active = p['is_active'] == true;
    final priceCents = (p['price_cents'] as num?)?.toInt() ?? 0;
    final (Color sBg, Color sFg, String sLabel) = stock <= 0
        ? (Colors.red.shade50, Colors.red.shade700, 'Out of stock')
        : stock <= _lowStockThreshold
            ? (Colors.orange.shade50, Colors.orange.shade800, 'Low: $stock')
            : (Colors.green.shade50, _green, 'In stock: $stock');

    return Opacity(
      opacity: active ? 1 : 0.55,
      child: Card(
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: Colors.grey.shade200),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text('${p['name'] ?? ''}',
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 15)),
                  ),
                  Text(pharmacyMoney(priceCents),
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, color: _green)),
                ],
              ),
              if ((p['category'] as String?)?.isNotEmpty == true) ...[
                const SizedBox(height: 2),
                Text('${p['category']}',
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                        color: sBg, borderRadius: BorderRadius.circular(20)),
                    child: Text(sLabel,
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w700, color: sFg)),
                  ),
                  if (p['age_restricted'] == true) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                          color: Colors.purple.shade50,
                          borderRadius: BorderRadius.circular(20)),
                      child: Text('18+',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Colors.purple.shade700)),
                    ),
                  ],
                  const Spacer(),
                  // Quick stock adjust
                  _StepBtn(
                    icon: Icons.remove,
                    onTap: _busy || stock <= 0
                        ? null
                        : () => _mutate(() => svc.setStock(p['id'], stock - 1)),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text('$stock',
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                  _StepBtn(
                    icon: Icons.add,
                    onTap: _busy
                        ? null
                        : () => _mutate(() => svc.setStock(p['id'], stock + 1)),
                  ),
                ],
              ),
              const Divider(height: 18),
              Row(
                children: [
                  TextButton.icon(
                    onPressed: _busy ? null : widget.onEdit,
                    icon: const Icon(Icons.edit, size: 18),
                    label: const Text('Edit'),
                  ),
                  const Spacer(),
                  const Text('Listed', style: TextStyle(fontSize: 12)),
                  Switch(
                    activeThumbColor: _green,
                    value: active,
                    onChanged: _busy
                        ? null
                        : (v) => _mutate(() => svc.setProductActive(p['id'], v)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StepBtn extends StatelessWidget {
  const _StepBtn({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: onTap == null ? Colors.grey.shade100 : _green.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon,
            size: 18, color: onTap == null ? Colors.grey : _green),
      ),
    );
  }
}

/// Add / edit sheet. Returns true (popped) when a save succeeded.
class _ProductEditor extends ConsumerStatefulWidget {
  const _ProductEditor({required this.pharmacyId, this.product});
  final String pharmacyId;
  final Map<String, dynamic>? product;

  @override
  ConsumerState<_ProductEditor> createState() => _ProductEditorState();
}

class _ProductEditorState extends ConsumerState<_ProductEditor> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _price;
  late final TextEditingController _desc;
  late final TextEditingController _category;
  late final TextEditingController _stock;
  late final TextEditingController _image;
  late final TextEditingController _barcode;
  bool _ageRestricted = false;
  bool _active = true;
  bool _busy = false;

  bool get _isEdit => widget.product != null;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    _name = TextEditingController(text: p?['name']?.toString() ?? '');
    _price = TextEditingController(
        text: p == null
            ? ''
            : (((p['price_cents'] as num?)?.toInt() ?? 0) / 100)
                .toStringAsFixed(2));
    _desc = TextEditingController(text: p?['description']?.toString() ?? '');
    _category = TextEditingController(text: p?['category']?.toString() ?? '');
    _stock = TextEditingController(text: (p?['stock_qty'] ?? 0).toString());
    _image = TextEditingController(text: p?['image_url']?.toString() ?? '');
    _barcode = TextEditingController(text: p?['barcode']?.toString() ?? '');
    _ageRestricted = p?['age_restricted'] == true;
    _active = p == null ? true : p['is_active'] == true;
  }

  @override
  void dispose() {
    for (final c in [_name, _price, _desc, _category, _stock, _image, _barcode]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _scanBarcode() async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => const BarcodeScanScreen(
            title: 'Scan product barcode',
            subtitle: 'Point at the barcode on the pack'),
      ),
    );
    if (code != null && code.trim().isNotEmpty && mounted) {
      setState(() => _barcode.text = code.trim());
    }
  }

  int _toCents(String v) =>
      ((double.tryParse(v.trim().replaceAll(',', '')) ?? 0) * 100).round();

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final svc = ref.read(pharmacyServiceProvider);
    try {
      final cents = _toCents(_price.text);
      final qty = int.tryParse(_stock.text.trim()) ?? 0;
      if (_isEdit) {
        await svc.updateProduct(
          widget.product!['id'],
          name: _name.text,
          priceCents: cents,
          description: _desc.text,
          category: _category.text,
          stockQty: qty,
          ageRestricted: _ageRestricted,
          isActive: _active,
          imageUrl: _image.text,
          barcode: _barcode.text,
        );
      } else {
        await svc.createProduct(
          pharmacyId: widget.pharmacyId,
          name: _name.text,
          priceCents: cents,
          description: _desc.text,
          category: _category.text,
          stockQty: qty,
          ageRestricted: _ageRestricted,
          imageUrl: _image.text,
          barcode: _barcode.text,
          isActive: _active,
        );
      }
      if (mounted) {
        AppSnackbar.success(context, _isEdit ? 'Product updated' : 'Product added');
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmDelete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete product?'),
        content: Text('“${_name.text}” will be removed permanently.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await ref.read(pharmacyServiceProvider).deleteProduct(widget.product!['id']);
      if (mounted) {
        AppSnackbar.success(context, 'Product deleted');
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.of(context).viewInsets.bottom;
    final navBar = MediaQuery.of(context).padding.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: ConstrainedBox(
        constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.9),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + navBar),
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(2)),
                  ),
                ),
                const SizedBox(height: 14),
                Text(_isEdit ? 'Edit product' : 'Add product',
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w900)),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                      labelText: 'Product name *', border: OutlineInputBorder()),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _price,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                            labelText: 'Price (${AppConstants.currencySymbol}) *',
                            border: const OutlineInputBorder()),
                        validator: (v) {
                          final n =
                              double.tryParse((v ?? '').trim().replaceAll(',', ''));
                          if (n == null || n <= 0) return 'Enter a price';
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _stock,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'Stock qty', border: OutlineInputBorder()),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return null;
                          final n = int.tryParse(v.trim());
                          if (n == null || n < 0) return 'Invalid';
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _category,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                      labelText: 'Category (e.g. Personal care)',
                      border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _desc,
                  maxLines: 3,
                  decoration: const InputDecoration(
                      labelText: 'Description', border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _image,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                      labelText: 'Image URL (optional)',
                      border: OutlineInputBorder()),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _barcode,
                  decoration: InputDecoration(
                    labelText: 'Barcode (optional)',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.qr_code_scanner_rounded),
                      tooltip: 'Scan barcode',
                      onPressed: _scanBarcode,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                SwitchListTile(
                  activeThumbColor: _green,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Age restricted (18+)'),
                  value: _ageRestricted,
                  onChanged: (v) => setState(() => _ageRestricted = v),
                ),
                SwitchListTile(
                  activeThumbColor: _green,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Listed (visible to customers)'),
                  value: _active,
                  onChanged: (v) => setState(() => _active = v),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                        backgroundColor: _green,
                        padding: const EdgeInsets.symmetric(vertical: 14)),
                    onPressed: _busy ? null : _save,
                    child: _busy
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white))
                        : Text(_isEdit ? 'Save changes' : 'Add product'),
                  ),
                ),
                if (_isEdit) ...[
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: TextButton.icon(
                      onPressed: _busy ? null : _confirmDelete,
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                      label: const Text('Delete product',
                          style: TextStyle(color: Colors.red)),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
