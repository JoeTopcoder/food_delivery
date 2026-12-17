import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/gas_models.dart';
import '../../providers/gas_providers.dart';

/// Admin/owner view of a single gas supplier's catalogue: list products, edit
/// prices/availability, add to stock, and add new products.
class GasSupplierProductsScreen extends ConsumerWidget {
  const GasSupplierProductsScreen({super.key, required this.supplier});
  final GasSupplier supplier;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(adminGasProductsProvider(supplier.id));
    return Scaffold(
      appBar: AppBar(
        title: Text(supplier.businessName),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(20),
          child: Padding(
            padding: EdgeInsets.only(bottom: 6),
            child: Text('Products & stock', style: TextStyle(fontSize: 12, color: Colors.white70)),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditor(context, ref, null),
        icon: const Icon(Icons.add),
        label: const Text('Add product'),
      ),
      body: RefreshIndicator(
        onRefresh: () async => ref.refresh(adminGasProductsProvider(supplier.id).future),
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ListView(children: [Padding(padding: const EdgeInsets.all(24), child: Text('$e'))]),
          data: (products) {
            if (products.isEmpty) {
              return ListView(children: const [
                SizedBox(height: 120),
                Center(child: Text('No products yet.\nTap “Add product” to create one.',
                    textAlign: TextAlign.center)),
              ]);
            }
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              itemCount: products.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (_, i) => _ProductCard(
                supplierId: supplier.id,
                product: products[i],
                onEdit: () => _openEditor(context, ref, products[i]),
              ),
            );
          },
        ),
      ),
    );
  }

  void _openEditor(BuildContext context, WidgetRef ref, GasProduct? existing) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ProductEditorSheet(supplierId: supplier.id, existing: existing),
    );
  }
}

class _ProductCard extends ConsumerStatefulWidget {
  const _ProductCard({required this.supplierId, required this.product, required this.onEdit});
  final String supplierId;
  final GasProduct product;
  final VoidCallback onEdit;
  @override
  ConsumerState<_ProductCard> createState() => _ProductCardState();
}

class _ProductCardState extends ConsumerState<_ProductCard> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() a) async {
    setState(() => _busy = true);
    try {
      await a();
      ref.invalidate(adminGasProductsProvider(widget.supplierId));
      ref.invalidate(gasProductsProvider(widget.supplierId));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final svc = ref.read(gasServiceProvider);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    width: 54,
                    height: 54,
                    color: const Color(0xFFF1F1F4),
                    child: p.imageUrl != null && p.imageUrl!.isNotEmpty
                        ? Image.network(p.imageUrl!, fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) =>
                                const Icon(Icons.propane_tank_rounded, color: Color(0xFFFF5A1F)))
                        : const Icon(Icons.propane_tank_rounded, color: Color(0xFFFF5A1F)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${p.brand} · ${p.sizeLabel}',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                      const SizedBox(height: 2),
                      Wrap(spacing: 6, runSpacing: 4, children: [
                        if (p.exchangePriceCents != null)
                          _pill('Exchange ${gasMoney(p.exchangePriceCents!)}', const Color(0xFF059669)),
                        if (p.newAvailable && p.newPriceCents != null)
                          _pill('New ${gasMoney(p.newPriceCents!)}', const Color(0xFF2563EB)),
                        if (p.depositCents > 0)
                          _pill('Deposit ${gasMoney(p.depositCents)}', const Color(0xFF7C3AED)),
                      ]),
                    ],
                  ),
                ),
                if (!p.isActive)
                  _pill('hidden', Colors.grey),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(p.inStock ? Icons.inventory_2_rounded : Icons.report_gmailerrorred_rounded,
                    size: 16, color: p.inStock ? const Color(0xFF059669) : Colors.red),
                const SizedBox(width: 6),
                Text('Stock: ${p.stockQty}',
                    style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: p.inStock ? null : Colors.red)),
              ],
            ),
            const SizedBox(height: 8),
            if (_busy)
              const LinearProgressIndicator()
            else
              Wrap(spacing: 8, children: [
                OutlinedButton.icon(
                  onPressed: () => _addStockDialog(context),
                  icon: const Icon(Icons.add_box_outlined, size: 18),
                  label: const Text('Add stock'),
                ),
                OutlinedButton.icon(
                  onPressed: widget.onEdit,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Edit'),
                ),
                TextButton(
                  onPressed: () =>
                      _run(() => svc.updateProduct(p.id, isActive: !p.isActive)),
                  child: Text(p.isActive ? 'Hide' : 'Show'),
                ),
              ]),
          ],
        ),
      ),
    );
  }

  Future<void> _addStockDialog(BuildContext context) async {
    final ctrl = TextEditingController(text: '10');
    final add = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Add stock — ${widget.product.sizeLabel}'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Units to add',
            helperText: 'Use a negative number to remove units',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, int.tryParse(ctrl.text.trim())),
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    if (add != null && add != 0) {
      await _run(() => ref.read(gasServiceProvider).addStock(widget.product.id, add));
    }
  }

  Widget _pill(String text, Color c) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
        child: Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: c)),
      );
}

/// Create / edit sheet. Prices are entered in whole dollars and converted to
/// cents on save.
class _ProductEditorSheet extends ConsumerStatefulWidget {
  const _ProductEditorSheet({required this.supplierId, this.existing});
  final String supplierId;
  final GasProduct? existing;
  @override
  ConsumerState<_ProductEditorSheet> createState() => _ProductEditorSheetState();
}

class _ProductEditorSheetState extends ConsumerState<_ProductEditorSheet> {
  late final TextEditingController _brand;
  late final TextEditingController _size;
  late final TextEditingController _sizeLb;
  late final TextEditingController _desc;
  late final TextEditingController _image;
  late final TextEditingController _exchange;
  late final TextEditingController _new;
  late final TextEditingController _deposit;
  late final TextEditingController _stock;
  bool _exchangeAvailable = true;
  bool _newAvailable = false;
  bool _isActive = true;
  bool _busy = false;

  static String _dollars(int? cents) => cents == null ? '' : (cents / 100.0).toStringAsFixed(2);

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _brand = TextEditingController(text: e?.brand ?? '');
    _size = TextEditingController(text: e?.sizeLabel ?? '');
    _sizeLb = TextEditingController();
    _desc = TextEditingController(text: e?.description ?? '');
    _image = TextEditingController(text: e?.imageUrl ?? '');
    _exchange = TextEditingController(text: _dollars(e?.exchangePriceCents));
    _new = TextEditingController(text: _dollars(e?.newPriceCents));
    _deposit = TextEditingController(text: _dollars(e?.depositCents == 0 ? null : e?.depositCents));
    _stock = TextEditingController(text: (e?.stockQty ?? 0).toString());
    _exchangeAvailable = e?.exchangeAvailable ?? true;
    _newAvailable = e?.newAvailable ?? false;
    _isActive = e?.isActive ?? true;
  }

  @override
  void dispose() {
    for (final c in [_brand, _size, _sizeLb, _desc, _image, _exchange, _new, _deposit, _stock]) {
      c.dispose();
    }
    super.dispose();
  }

  int? _cents(TextEditingController c) {
    final t = c.text.trim();
    if (t.isEmpty) return null;
    final d = double.tryParse(t);
    return d == null ? null : (d * 100).round();
  }

  Future<void> _save() async {
    final brand = _brand.text.trim();
    final size = _size.text.trim();
    if (brand.isEmpty || size.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Brand and size are required.')));
      return;
    }
    setState(() => _busy = true);
    final svc = ref.read(gasServiceProvider);
    try {
      final sizeLb = num.tryParse(_sizeLb.text.trim());
      if (widget.existing == null) {
        await svc.createProduct(
          supplierId: widget.supplierId,
          brand: brand,
          sizeLabel: size,
          sizeLb: sizeLb,
          description: _desc.text.trim().isEmpty ? null : _desc.text.trim(),
          imageUrl: _image.text.trim().isEmpty ? null : _image.text.trim(),
          exchangePriceCents: _cents(_exchange),
          newPriceCents: _cents(_new),
          depositCents: _cents(_deposit) ?? 0,
          stockQty: int.tryParse(_stock.text.trim()) ?? 0,
          exchangeAvailable: _exchangeAvailable,
          newAvailable: _newAvailable,
          isActive: _isActive,
        );
      } else {
        await svc.updateProduct(
          widget.existing!.id,
          brand: brand,
          sizeLabel: size,
          sizeLb: sizeLb,
          description: _desc.text.trim(),
          imageUrl: _image.text.trim(),
          exchangePriceCents: _cents(_exchange),
          newPriceCents: _cents(_new),
          depositCents: _cents(_deposit) ?? 0,
          stockQty: int.tryParse(_stock.text.trim()),
          exchangeAvailable: _exchangeAvailable,
          newAvailable: _newAvailable,
          isActive: _isActive,
        );
      }
      ref.invalidate(adminGasProductsProvider(widget.supplierId));
      ref.invalidate(gasProductsProvider(widget.supplierId));
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.existing != null;
    final insets = MediaQuery.of(context).viewInsets.bottom;
    final navBar = MediaQuery.of(context).padding.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(16, 4, 16, 16 + navBar),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(editing ? 'Edit product' : 'New product',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: _field(_brand, 'Brand', hint: 'e.g. Fesco')),
                const SizedBox(width: 10),
                Expanded(child: _field(_size, 'Size label', hint: 'e.g. 25 lb')),
              ]),
              const SizedBox(height: 10),
              _field(_sizeLb, 'Size (lb, numeric — optional, for sorting)',
                  keyboard: const TextInputType.numberWithOptions(decimal: true)),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: _field(_exchange, 'Exchange price',
                    prefix: '\$', keyboard: const TextInputType.numberWithOptions(decimal: true))),
                const SizedBox(width: 10),
                Expanded(child: _field(_new, 'New-cylinder price',
                    prefix: '\$', keyboard: const TextInputType.numberWithOptions(decimal: true))),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: _field(_deposit, 'Deposit (new only)',
                    prefix: '\$', keyboard: const TextInputType.numberWithOptions(decimal: true))),
                const SizedBox(width: 10),
                Expanded(child: _field(_stock, 'Stock qty', keyboard: TextInputType.number)),
              ]),
              const SizedBox(height: 10),
              _field(_image, 'Image URL (optional)'),
              const SizedBox(height: 10),
              _field(_desc, 'Description (optional)', maxLines: 2),
              const SizedBox(height: 6),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Exchange available'),
                value: _exchangeAvailable,
                onChanged: (v) => setState(() => _exchangeAvailable = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('New-cylinder purchase available'),
                value: _newAvailable,
                onChanged: (v) => setState(() => _newAvailable = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Visible to customers'),
                value: _isActive,
                onChanged: (v) => setState(() => _isActive = v),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _busy ? null : _save,
                  child: _busy
                      ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(editing ? 'Save changes' : 'Create product'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field(TextEditingController c, String label,
          {String? hint, String? prefix, TextInputType? keyboard, int maxLines = 1}) =>
      TextField(
        controller: c,
        keyboardType: keyboard,
        maxLines: maxLines,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          prefixText: prefix,
          border: const OutlineInputBorder(),
          isDense: true,
        ),
      );
}
