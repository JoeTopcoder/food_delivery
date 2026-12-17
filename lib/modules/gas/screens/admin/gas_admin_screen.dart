import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/gas_models.dart';
import '../../providers/gas_providers.dart';
import 'gas_supplier_products_screen.dart';

/// Admin Cooking Gas operations — supplier verification + financial rollup.
class GasAdminScreen extends ConsumerWidget {
  const GasAdminScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Cooking Gas — Admin'),
          bottom: const TabBar(
              isScrollable: true,
              tabs: [Tab(text: 'Orders'), Tab(text: 'Suppliers'), Tab(text: 'Financials'), Tab(text: 'Branding')]),
        ),
        body: const TabBarView(children: [_OrdersTab(), _SuppliersTab(), _FinancialsTab(), _BrandingTab()]),
      ),
    );
  }
}

class _OrdersTab extends ConsumerWidget {
  const _OrdersTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(allGasOrdersProvider);
    return RefreshIndicator(
      onRefresh: () async => ref.refresh(allGasOrdersProvider.future),
      child: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ListView(children: [Padding(padding: const EdgeInsets.all(24), child: Text('$e'))]),
        data: (orders) {
          if (orders.isEmpty) {
            return ListView(children: const [SizedBox(height: 120), Center(child: Text('No gas orders yet.'))]);
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: orders.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, i) {
              final o = orders[i];
              return Card(
                child: ListTile(
                  leading: const Icon(Icons.propane_tank_rounded, color: Color(0xFFFF5A1F)),
                  title: Text('#${o.id.substring(0, 8)} · ${gasMoney(o.totalCents)}',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('${o.statusLabel} · payment: ${o.paymentStatus}'
                      '${o.deliveryAddress != null ? '\n${o.deliveryAddress}' : ''}'),
                  isThreeLine: o.deliveryAddress != null,
                  trailing: Text(
                    o.placedAt != null
                        ? '${o.placedAt!.toLocal()}'.split('.').first.substring(5)
                        : '',
                    style: TextStyle(fontSize: 11, color: Theme.of(context).hintColor),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _SuppliersTab extends ConsumerWidget {
  const _SuppliersTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(allGasSuppliersProvider);
    return RefreshIndicator(
      onRefresh: () async => ref.refresh(allGasSuppliersProvider.future),
      child: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ListView(children: [Padding(padding: const EdgeInsets.all(24), child: Text('$e'))]),
        data: (suppliers) {
          if (suppliers.isEmpty) {
            return ListView(children: const [SizedBox(height: 120), Center(child: Text('No gas suppliers onboarded.'))]);
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: suppliers.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (_, i) => _AdminSupplierCard(supplier: suppliers[i]),
          );
        },
      ),
    );
  }
}

class _AdminSupplierCard extends ConsumerStatefulWidget {
  const _AdminSupplierCard({required this.supplier});
  final GasSupplier supplier;
  @override
  ConsumerState<_AdminSupplierCard> createState() => _AdminSupplierCardState();
}

class _AdminSupplierCardState extends ConsumerState<_AdminSupplierCard> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() a) async {
    setState(() => _busy = true);
    try {
      await a();
      ref.invalidate(allGasSuppliersProvider);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.supplier;
    final svc = ref.read(gasServiceProvider);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(s.businessName, style: const TextStyle(fontWeight: FontWeight.w700))),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: (s.verificationStatus == 'approved' ? const Color(0xFF059669) : Colors.orange)
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(s.verificationStatus,
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700,
                          color: s.verificationStatus == 'approved' ? const Color(0xFF047857) : Colors.orange.shade800)),
                ),
              ],
            ),
            if (s.address != null) Text(s.address!, style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
            Row(children: [
              Icon(s.deliveryOperational ? Icons.check_circle : Icons.cancel,
                  size: 14, color: s.deliveryOperational ? const Color(0xFF059669) : Colors.red),
              const SizedBox(width: 4),
              Text('Delivery ${s.deliveryOperational ? 'operational' : 'not operational'}',
                  style: const TextStyle(fontSize: 12)),
            ]),
            const SizedBox(height: 8),
            if (_busy) const LinearProgressIndicator() else Wrap(spacing: 8, children: [
              FilledButton.tonalIcon(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => GasSupplierProductsScreen(supplier: s),
                )),
                icon: const Icon(Icons.inventory_2_outlined, size: 18),
                label: const Text('Manage products'),
              ),
              if (s.verificationStatus != 'approved')
                FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: const Color(0xFF059669)),
                  onPressed: () => _run(() => svc.setSupplierStatus(s.id, 'approved')),
                  child: const Text('Approve'),
                ),
              if (s.verificationStatus == 'approved')
                OutlinedButton(
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                  onPressed: () => _run(() => svc.setSupplierStatus(s.id, 'suspended')),
                  child: const Text('Suspend'),
                ),
              OutlinedButton(
                onPressed: () => _run(() => svc.setSupplierOperational(s.id, !s.deliveryOperational)),
                child: Text(s.deliveryOperational ? 'Mark not operational' : 'Mark operational'),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

class _FinancialsTab extends ConsumerWidget {
  const _FinancialsTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(gasFinancialsProvider);
    return RefreshIndicator(
      onRefresh: () async => ref.refresh(gasFinancialsProvider.future),
      child: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ListView(children: [Padding(padding: const EdgeInsets.all(24), child: Text('$e'))]),
        data: (f) {
          int c(String k) => (f[k] as num?)?.toInt() ?? 0;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('Last 30 days', style: TextStyle(color: Theme.of(context).hintColor)),
              const SizedBox(height: 10),
              _stat('Orders (paid)', '${c('orders')}'),
              _stat('Cash collected', gasMoney(c('cash_collected_cents'))),
              const Divider(),
              _stat('Merchandise (GMV)', gasMoney(c('gmv_items_cents'))),
              _stat('Platform commission', gasMoney(c('commission_cents'))),
              _stat('Service fees', gasMoney(c('service_fee_cents'))),
              _stat('Delivery', gasMoney(c('delivery_cents'))),
              const Divider(),
              _stat('Supplier liability (owed)', gasMoney(c('supplier_liability_cents'))),
              _stat('Operator payout liability', gasMoney(c('operator_payout_liability_cents'))),
              _stat('Deposit liability (refundable)', gasMoney(c('deposits_liability_cents'))),
              const Divider(),
              _stat('Platform revenue (recognised)', gasMoney(c('platform_revenue_cents')), bold: true),
              const SizedBox(height: 16),
              Text('Deposits and unpaid payouts are liabilities, not profit.',
                  style: TextStyle(fontSize: 12, color: Theme.of(context).hintColor)),
            ],
          );
        },
      ),
    );
  }

  Widget _stat(String a, String b, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(a, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w400)),
            Text(b, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w600)),
          ],
        ),
      );
}

/// Admin editor for the customer gas-section branding. Saves to the DB so the
/// look updates live on customers' phones with NO app rebuild.
class _BrandingTab extends ConsumerStatefulWidget {
  const _BrandingTab();
  @override
  ConsumerState<_BrandingTab> createState() => _BrandingTabState();
}

class _BrandingTabState extends ConsumerState<_BrandingTab> {
  final _name = TextEditingController();
  final _logo = TextEditingController();
  final _primary = TextEditingController();
  final _accent = TextEditingController();
  final _heroTitle = TextEditingController();
  final _heroSub = TextEditingController();
  final _banners = <String>[];
  bool _showBanners = true;
  bool _loaded = false;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _logo, _primary, _accent, _heroTitle, _heroSub]) {
      c.dispose();
    }
    super.dispose();
  }

  void _hydrate(GasBranding b) {
    if (_loaded) return;
    _loaded = true;
    _name.text = b.brandName;
    _logo.text = b.logoUrl ?? '';
    _primary.text = b.primaryColorHex;
    _accent.text = b.accentColorHex;
    _heroTitle.text = b.heroTitle;
    _heroSub.text = b.heroSubtitle;
    _banners
      ..clear()
      ..addAll(b.banners);
    _showBanners = b.showBanners;
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      await ref.read(gasServiceProvider).updateBranding(
            brandName: _name.text.trim(),
            logoUrl: _logo.text.trim(),
            primaryColorHex: _primary.text.trim(),
            accentColorHex: _accent.text.trim(),
            heroTitle: _heroTitle.text.trim(),
            heroSubtitle: _heroSub.text.trim(),
            banners: List<String>.from(_banners),
            showBanners: _showBanners,
          );
      ref.invalidate(gasBrandingProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Branding saved — live on customer app now.')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addBanner() async {
    final ctrl = TextEditingController();
    final url = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add banner image URL'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'https://…/banner.jpg'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Add')),
        ],
      ),
    );
    if (url != null && url.isNotEmpty) setState(() => _banners.add(url));
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(gasBrandingProvider);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ListView(children: [Padding(padding: const EdgeInsets.all(24), child: Text('$e'))]),
      data: (b) {
        _hydrate(b);
        final primaryColor = gasHexColor(_primary.text, const Color(0xFF0C57A7));
        final accentColor = gasHexColor(_accent.text, const Color(0xFFE2231A));
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          children: [
            const Text('Customer gas section branding',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text('Changes apply on customers\' phones without a new app update.',
                style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor)),
            const SizedBox(height: 16),
            _tf(_name, 'Brand name'),
            const SizedBox(height: 10),
            _tf(_logo, 'Logo URL (optional — blank shows brand name)'),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: _tf(_primary, 'Primary colour (hex)', onChanged: (_) => setState(() {}))),
              const SizedBox(width: 10),
              _swatch(primaryColor),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: _tf(_accent, 'Accent colour (hex)', onChanged: (_) => setState(() {}))),
              const SizedBox(width: 10),
              _swatch(accentColor),
            ]),
            const SizedBox(height: 10),
            _tf(_heroTitle, 'Hero title (shown when no banners)'),
            const SizedBox(height: 10),
            _tf(_heroSub, 'Hero subtitle'),
            const SizedBox(height: 6),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Show promo banner carousel'),
              value: _showBanners,
              onChanged: (v) => setState(() => _showBanners = v),
            ),
            const Divider(height: 24),
            Row(children: [
              const Expanded(child: Text('Promo banners', style: TextStyle(fontWeight: FontWeight.w800))),
              TextButton.icon(onPressed: _addBanner, icon: const Icon(Icons.add), label: const Text('Add')),
            ]),
            const SizedBox(height: 6),
            if (_banners.isEmpty)
              Padding(padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text('No banners. The hero title/subtitle will show instead.',
                      style: TextStyle(color: Theme.of(context).hintColor))),
            for (int i = 0; i < _banners.length; i++)
              Card(
                key: ValueKey(_banners[i] + i.toString()),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.network(_banners[i], width: 48, height: 60, fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(width: 48, height: 60,
                              color: Colors.grey.withValues(alpha: 0.2),
                              child: const Icon(Icons.broken_image_outlined))),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text(_banners[i], maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5))),
                    IconButton(
                      icon: const Icon(Icons.arrow_upward, size: 20),
                      onPressed: i == 0 ? null : () => setState(() {
                        final v = _banners.removeAt(i);
                        _banners.insert(i - 1, v);
                      }),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, size: 20, color: Colors.red),
                      onPressed: () => setState(() => _banners.removeAt(i)),
                    ),
                  ]),
                ),
              ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _busy ? null : _save,
                child: _busy
                    ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Save branding'),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _tf(TextEditingController c, String label, {void Function(String)? onChanged}) => TextField(
        controller: c,
        onChanged: onChanged,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), isDense: true),
      );

  Widget _swatch(Color c) => Container(
        width: 44, height: 44,
        decoration: BoxDecoration(
          color: c,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.black26),
        ),
      );
}
