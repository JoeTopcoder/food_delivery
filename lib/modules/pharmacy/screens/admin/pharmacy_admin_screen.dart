import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../utils/app_feedback_widgets.dart';
import '../../../../utils/friendly_error.dart';
import '../../providers/pharmacy_providers.dart';
import '../customer/pharmacy_orders_screen.dart' show pharmacyMoney;

const _green = Color(0xFF0E9F6E);

/// Admin pharmacy management: overview KPIs, pharmacy onboarding/verification,
/// pharmacist-credential verification, and the master feature flags. All actions
/// are admin-gated server-side; flags default OFF until compliance sign-off.
class PharmacyAdminScreen extends ConsumerWidget {
  const PharmacyAdminScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 8,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Pharmacy Admin'),
          backgroundColor: _green,
          foregroundColor: Colors.white,
          bottom: const TabBar(
            isScrollable: true,
            indicatorColor: Colors.white,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            tabs: [
              Tab(text: 'Overview'),
              Tab(text: 'Orders'),
              Tab(text: 'Prescriptions'),
              Tab(text: 'Returns'),
              Tab(text: 'Products'),
              Tab(text: 'Pharmacies'),
              Tab(text: 'Credentials'),
              Tab(text: 'Flags'),
            ],
          ),
        ),
        body: const TabBarView(children: [
          _OverviewTab(),
          _OrdersTab(),
          _PrescriptionsTab(),
          _ReturnsTab(),
          _ProductsTab(),
          _PharmaciesTab(),
          _CredentialsTab(),
          _FlagsTab(),
        ]),
      ),
    );
  }
}

class _OverviewTab extends ConsumerWidget {
  const _OverviewTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(pharmacyAdminOverviewProvider);
    return RefreshIndicator(
      onRefresh: () => ref.refresh(pharmacyAdminOverviewProvider.future),
      child: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _err('$e'),
        data: (d) {
          int n(String k) => (d[k] as num?)?.toInt() ?? 0;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _grid([
                _Stat('Active pharmacies', '${n('pharmacies_active')}'),
                _Stat('Pending pharmacies', '${n('pharmacies_pending')}'),
                _Stat('Verified pharmacists', '${n('pharmacists_verified')}'),
                _Stat('Pending credentials', '${n('credentials_pending')}'),
                _Stat('Rx today', '${n('rx_today')}'),
                _Stat('Awaiting review', '${n('rx_awaiting_review')}'),
                _Stat('Paid orders', '${n('orders_paid')}'),
                _Stat('Delivered', '${n('orders_delivered')}'),
                _Stat('Failed/returned', '${n('orders_failed')}'),
              ]),
              const SizedBox(height: 16),
              const Text('Financials',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              _money('Gross merchandise value', n('gmv_cents')),
              _money('Pharmacy payable', n('pharmacy_payable_cents')),
              _money('Driver payable', n('driver_payable_cents')),
              _money('HotBite revenue', n('hotbite_revenue_cents')),
            ],
          );
        },
      ),
    );
  }

  Widget _grid(List<Widget> tiles) => GridView.count(
        crossAxisCount: 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1.0,
        children: tiles,
      );

  Widget _money(String k, int cents) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(k, style: const TextStyle(fontSize: 13.5)),
          Text(pharmacyMoney(cents),
              style: const TextStyle(fontWeight: FontWeight.w800)),
        ]),
      );
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(value,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          Text(label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, color: scheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

class _PharmaciesTab extends ConsumerWidget {
  const _PharmaciesTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(adminPharmaciesProvider);
    return RefreshIndicator(
      onRefresh: () => ref.refresh(adminPharmaciesProvider.future),
      child: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _err('$e'),
        data: (list) => list.isEmpty
            ? _empty('No pharmacies registered.')
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, i) => _PharmacyAdminCard(pharmacy: list[i]),
              ),
      ),
    );
  }
}

class _PharmacyAdminCard extends ConsumerStatefulWidget {
  const _PharmacyAdminCard({required this.pharmacy});
  final Map<String, dynamic> pharmacy;
  @override
  ConsumerState<_PharmacyAdminCard> createState() => _PharmacyAdminCardState();
}

class _PharmacyAdminCardState extends ConsumerState<_PharmacyAdminCard> {
  bool _busy = false;

  Future<void> _set(String status, {bool? active}) async {
    setState(() => _busy = true);
    try {
      await ref.read(pharmacyServiceProvider).adminSetPharmacyStatus(
          widget.pharmacy['id'].toString(), status,
          active: active);
      if (mounted) AppSnackbar.success(context, 'Updated');
      ref.invalidate(adminPharmaciesProvider);
      ref.invalidate(pharmacyAdminOverviewProvider);
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.pharmacy;
    final scheme = Theme.of(context).colorScheme;
    final status = (p['verification_status'] ?? '').toString();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text((p['business_name'] ?? '—').toString(),
                  style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
            _chip(status),
          ]),
          const SizedBox(height: 4),
          Text(
              '${p['address'] ?? 'No address'} · Reg: ${p['pharmacy_reg_no'] ?? '—'}',
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
          const SizedBox(height: 10),
          if (_busy)
            const LinearProgressIndicator()
          else
            Wrap(spacing: 8, children: [
              if (status != 'approved')
                _btn('Approve', _green, () => _set('approved', active: true)),
              if (status != 'suspended')
                _btn('Suspend', const Color(0xFFF59E0B),
                    () => _set('suspended', active: false)),
              if (status != 'rejected')
                _btn('Reject', const Color(0xFFEF4444),
                    () => _set('rejected', active: false)),
              if (status != 'in_review')
                _btn('In review', scheme.onSurfaceVariant,
                    () => _set('in_review')),
            ]),
        ],
      ),
    );
  }

  Widget _btn(String label, Color color, VoidCallback onTap) => OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
            foregroundColor: color,
            side: BorderSide(color: color),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            minimumSize: Size.zero),
        child: Text(label, style: const TextStyle(fontSize: 12.5)),
      );

  Widget _chip(String status) {
    final color = status == 'approved'
        ? _green
        : status == 'rejected' || status == 'suspended'
            ? const Color(0xFFEF4444)
            : const Color(0xFFF59E0B);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(20)),
      child: Text(status,
          style: TextStyle(
              fontSize: 11, fontWeight: FontWeight.w700, color: color)),
    );
  }
}

class _CredentialsTab extends ConsumerWidget {
  const _CredentialsTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(adminPendingCredentialsProvider);
    return RefreshIndicator(
      onRefresh: () => ref.refresh(adminPendingCredentialsProvider.future),
      child: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _err('$e'),
        data: (list) => list.isEmpty
            ? _empty('No pending pharmacist credentials.')
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, i) => _CredentialCard(credential: list[i]),
              ),
      ),
    );
  }
}

class _CredentialCard extends ConsumerStatefulWidget {
  const _CredentialCard({required this.credential});
  final Map<String, dynamic> credential;
  @override
  ConsumerState<_CredentialCard> createState() => _CredentialCardState();
}

class _CredentialCardState extends ConsumerState<_CredentialCard> {
  bool _busy = false;

  Future<void> _set(String status) async {
    setState(() => _busy = true);
    try {
      await ref.read(pharmacyServiceProvider).adminSetCredentialStatus(
          widget.credential['id'].toString(), status);
      if (mounted) AppSnackbar.success(context, 'Updated');
      ref.invalidate(adminPendingCredentialsProvider);
      ref.invalidate(pharmacyAdminOverviewProvider);
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.credential;
    final scheme = Theme.of(context).colorScheme;
    final pharmacy = (c['pharmacies'] is Map)
        ? c['pharmacies']['business_name']?.toString()
        : null;
    final user = (c['users'] is Map) ? c['users']['name']?.toString() : null;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(user ?? 'Pharmacist',
              style: const TextStyle(fontWeight: FontWeight.w800)),
          Text(
              '${pharmacy ?? 'Pharmacy'} · Reg ${c['registration_no'] ?? '—'}'
              '${c['expires_on'] != null ? ' · exp ${c['expires_on']}' : ''}',
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
          const SizedBox(height: 10),
          if (_busy)
            const LinearProgressIndicator()
          else
            Row(children: [
              Expanded(
                child: ElevatedButton(
                  onPressed: () => _set('approved'),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: _green, foregroundColor: Colors.white),
                  child: const Text('Verify'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _set('rejected'),
                  style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFEF4444)),
                  child: const Text('Reject'),
                ),
              ),
            ]),
        ],
      ),
    );
  }
}

class _FlagsTab extends ConsumerWidget {
  const _FlagsTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(pharmacyFlagsProvider);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => _err('$e'),
      data: (flags) {
        final keys = flags.keys.toList()..sort();
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'Live pharmacy features must stay OFF until legal, regulatory, '
                'privacy and payment-provider approvals are documented. '
                'Controlled & cold-chain must remain OFF at launch.',
                style: TextStyle(fontSize: 12),
              ),
            ),
            for (final k in keys) _FlagRow(flagKey: k, value: flags[k]!),
          ],
        );
      },
    );
  }
}

class _FlagRow extends ConsumerStatefulWidget {
  const _FlagRow({required this.flagKey, required this.value});
  final String flagKey;
  final bool value;
  @override
  ConsumerState<_FlagRow> createState() => _FlagRowState();
}

class _FlagRowState extends ConsumerState<_FlagRow> {
  late bool _on = widget.value;
  bool _busy = false;

  Future<void> _toggle(bool v) async {
    setState(() {
      _on = v;
      _busy = true;
    });
    try {
      await ref.read(pharmacyServiceProvider).adminSetFlag(widget.flagKey, v);
      ref.invalidate(pharmacyFlagsProvider);
    } catch (e) {
      setState(() => _on = !v);
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      activeThumbColor: _green,
      title: Text(widget.flagKey, style: const TextStyle(fontSize: 13.5)),
      value: _on,
      onChanged: _busy ? null : _toggle,
    );
  }
}

// ── Shared helpers for the operational tabs ───────────────────────────────────
Widget _pill(String text, Color color) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(20)),
      child: Text(text,
          style:
              TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
    );

Color _statusColor(String s) {
  switch (s) {
    case 'delivered':
    case 'resolved':
    case 'verified':
    case 'completed':
      return _green;
    case 'cancelled':
    case 'delivery_failed':
    case 'rejected':
    case 'returned':
    case 'return_required':
    case 'closed':
      return const Color(0xFFEF4444);
    default:
      return const Color(0xFFF59E0B);
  }
}

String _money(int? cents) => pharmacyMoney((cents ?? 0));

String _fmtDate(dynamic iso) {
  if (iso == null) return '';
  final d = DateTime.tryParse(iso.toString())?.toLocal();
  if (d == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
}

/// A horizontally scrollable status filter. Passing null clears the filter.
class _StatusFilter extends StatelessWidget {
  const _StatusFilter(
      {required this.options, required this.selected, required this.onSelect});
  final List<String> options;
  final String? selected;
  final ValueChanged<String?> onSelect;
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        children: [
          _c('All', selected == null, () => onSelect(null)),
          for (final o in options)
            _c(o.replaceAll('_', ' '), selected == o, () => onSelect(o)),
        ],
      ),
    );
  }

  Widget _c(String label, bool on, VoidCallback tap) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(label, style: const TextStyle(fontSize: 12)),
          selected: on,
          onSelected: (_) => tap(),
          selectedColor: _green.withValues(alpha: 0.2),
        ),
      );
}

// ── Orders ────────────────────────────────────────────────────────────────────
class _OrdersTab extends ConsumerStatefulWidget {
  const _OrdersTab();
  @override
  ConsumerState<_OrdersTab> createState() => _OrdersTabState();
}

class _OrdersTabState extends ConsumerState<_OrdersTab> {
  String? _status;
  @override
  Widget build(BuildContext context) {
    final async = ref.watch(adminOrdersProvider(_status));
    return Column(children: [
      _StatusFilter(
        options: const [
          'awaiting_preparation', 'preparing', 'ready_for_pickup',
          'in_transit', 'delivered', 'delivery_failed', 'cancelled', 'returned',
        ],
        selected: _status,
        onSelect: (s) => setState(() => _status = s),
      ),
      Expanded(
        child: RefreshIndicator(
          onRefresh: () => ref.refresh(adminOrdersProvider(_status).future),
          child: async.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => _err('$e'),
            data: (list) => list.isEmpty
                ? _empty('No orders.')
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) => _OrderCard(order: list[i]),
                  ),
          ),
        ),
      ),
    ]);
  }
}

class _OrderCard extends ConsumerWidget {
  const _OrderCard({required this.order});
  final Map<String, dynamic> order;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final o = order;
    final status = (o['status'] ?? '').toString();
    final pay = (o['payment_status'] ?? '').toString();
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => _openOrder(context, ref, o['id'].toString()),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text('#${o['reference_no'] ?? o['id']}',
                  style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
            _pill(status.replaceAll('_', ' '), _statusColor(status)),
          ]),
          const SizedBox(height: 4),
          Text(
              '${o['pharmacy_name'] ?? '—'} · ${o['customer_name'] ?? '—'}'
              ' · ${(o['order_kind'] ?? '').toString()}',
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
          const SizedBox(height: 6),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(_fmtDate(o['placed_at']),
                style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant)),
            Row(children: [
              _pill(pay, _statusColor(pay)),
              const SizedBox(width: 8),
              Text(_money((o['total_cents'] as num?)?.toInt()),
                  style: const TextStyle(fontWeight: FontWeight.w800)),
            ]),
          ]),
        ]),
      ),
    );
  }
}

Future<void> _openOrder(BuildContext context, WidgetRef ref, String orderId) async {
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _OrderDetailSheet(orderId: orderId),
  );
}

class _OrderDetailSheet extends ConsumerWidget {
  const _OrderDetailSheet({required this.orderId});
  final String orderId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final media = MediaQuery.of(context);
    final async = ref.watch(adminOrderDetailProvider(orderId));
    return Padding(
      padding: EdgeInsets.only(
          left: 16, right: 16, bottom: 16 + media.padding.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: media.size.height * 0.85),
        child: async.when(
          loading: () => const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CircularProgressIndicator())),
          error: (e, _) => Padding(
              padding: const EdgeInsets.all(24),
              child: Text(friendlyError(e))),
          data: (d) {
            final o = Map<String, dynamic>.from(d['order'] as Map);
            final items = (d['items'] as List?) ?? const [];
            final status = (o['status'] ?? '').toString();
            return SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('#${o['reference_no'] ?? orderId}',
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 2),
                  Text('${o['pharmacy_name'] ?? '—'} · ${o['customer_name'] ?? '—'}',
                      style: const TextStyle(fontSize: 13)),
                  if ((o['customer_phone'] ?? '').toString().isNotEmpty)
                    Text(o['customer_phone'].toString(),
                        style: const TextStyle(fontSize: 12.5)),
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 6, children: [
                    _pill(status.replaceAll('_', ' '), _statusColor(status)),
                    _pill((o['payment_status'] ?? '').toString(),
                        _statusColor((o['payment_status'] ?? '').toString())),
                  ]),
                  const SizedBox(height: 10),
                  if ((o['delivery_address'] ?? '').toString().isNotEmpty) ...[
                    const Text('Deliver to',
                        style: TextStyle(fontWeight: FontWeight.w800)),
                    Text(o['delivery_address'].toString()),
                    const SizedBox(height: 10),
                  ],
                  const Text('Items',
                      style: TextStyle(fontWeight: FontWeight.w800)),
                  for (final it in items)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                                child: Text(
                                    '${it['qty'] ?? 1}× ${it['medication_name'] ?? '—'}')),
                            Text(_money(((it['unit_price_cents'] as num?)?.toInt() ?? 0) *
                                ((it['qty'] as num?)?.toInt() ?? 1))),
                          ]),
                    ),
                  const Divider(height: 24),
                  _row('Medication', _money((o['medication_cents'] as num?)?.toInt())),
                  _row('Delivery', _money((o['delivery_cents'] as num?)?.toInt())),
                  _row('Service fee', _money((o['service_fee_cents'] as num?)?.toInt())),
                  _row('Total', _money((o['total_cents'] as num?)?.toInt()),
                      bold: true),
                  const SizedBox(height: 16),
                  const Text('Update status',
                      style: TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  _OrderStatusSetter(orderId: orderId, current: status),
                  const SizedBox(height: 8),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _row(String k, String v, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(k,
              style: TextStyle(
                  fontWeight: bold ? FontWeight.w900 : FontWeight.w400)),
          Text(v,
              style: TextStyle(
                  fontWeight: bold ? FontWeight.w900 : FontWeight.w700)),
        ]),
      );
}

class _OrderStatusSetter extends ConsumerStatefulWidget {
  const _OrderStatusSetter({required this.orderId, required this.current});
  final String orderId;
  final String current;
  @override
  ConsumerState<_OrderStatusSetter> createState() => _OrderStatusSetterState();
}

class _OrderStatusSetterState extends ConsumerState<_OrderStatusSetter> {
  static const _statuses = [
    'awaiting_preparation', 'preparing', 'release_pending', 'ready_for_pickup',
    'driver_assigned', 'driver_arrived', 'picked_up', 'in_transit',
    'delivered', 'delivery_failed', 'return_required', 'returned', 'cancelled',
  ];
  bool _busy = false;

  Future<void> _set(String s) async {
    if (s == widget.current) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(pharmacyServiceProvider)
          .adminSetOrderStatus(widget.orderId, s);
      ref.invalidate(adminOrderDetailProvider(widget.orderId));
      ref.invalidate(adminOrdersProvider);
      if (mounted) {
        AppSnackbar.success(context, 'Status updated');
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_busy) return const LinearProgressIndicator();
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final s in _statuses)
        OutlinedButton(
          onPressed: s == widget.current ? null : () => _set(s),
          style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              minimumSize: Size.zero),
          child: Text(s.replaceAll('_', ' '),
              style: const TextStyle(fontSize: 12)),
        ),
    ]);
  }
}

// ── Prescriptions ─────────────────────────────────────────────────────────────
class _PrescriptionsTab extends ConsumerStatefulWidget {
  const _PrescriptionsTab();
  @override
  ConsumerState<_PrescriptionsTab> createState() => _PrescriptionsTabState();
}

class _PrescriptionsTabState extends ConsumerState<_PrescriptionsTab> {
  String? _status;
  @override
  Widget build(BuildContext context) {
    final async = ref.watch(adminPrescriptionsProvider(_status));
    return Column(children: [
      _StatusFilter(
        options: const [
          'submitted', 'under_review', 'verification_pending', 'verified',
          'quotation_issued', 'completed', 'rejected', 'expired', 'cancelled',
        ],
        selected: _status,
        onSelect: (s) => setState(() => _status = s),
      ),
      Expanded(
        child: RefreshIndicator(
          onRefresh: () =>
              ref.refresh(adminPrescriptionsProvider(_status).future),
          child: async.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => _err('$e'),
            data: (list) => list.isEmpty
                ? _empty('No prescriptions.')
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) => _RxCard(rx: list[i]),
                  ),
          ),
        ),
      ),
    ]);
  }
}

class _RxCard extends StatelessWidget {
  const _RxCard({required this.rx});
  final Map<String, dynamic> rx;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final status = (rx['status'] ?? '').toString();
    final allergies = (rx['allergies'] ?? '').toString();
    final meds = (rx['current_medications'] ?? '').toString();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text('#${rx['reference_no'] ?? rx['id']}',
                style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
          _pill(status.replaceAll('_', ' '), _statusColor(status)),
        ]),
        const SizedBox(height: 4),
        Text('${rx['pharmacy_name'] ?? '—'} · ${rx['customer_name'] ?? '—'}',
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 6, children: [
          _pill('${rx['doc_count'] ?? 0} image(s)', scheme.onSurfaceVariant),
          _pill('${rx['quote_count'] ?? 0} quote(s)', scheme.onSurfaceVariant),
        ]),
        if (allergies.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text('Allergies: $allergies', style: const TextStyle(fontSize: 12)),
        ],
        if (meds.isNotEmpty)
          Text('Other meds: $meds', style: const TextStyle(fontSize: 12)),
        const SizedBox(height: 4),
        Text(_fmtDate(rx['submitted_at'] ?? rx['created_at']),
            style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant)),
        if ((rx['reject_reason'] ?? '').toString().isNotEmpty)
          Text('Rejected: ${rx['reject_reason']}',
              style: const TextStyle(fontSize: 12, color: Color(0xFFEF4444))),
      ]),
    );
  }
}

// ── Returns / incidents ───────────────────────────────────────────────────────
class _ReturnsTab extends ConsumerStatefulWidget {
  const _ReturnsTab();
  @override
  ConsumerState<_ReturnsTab> createState() => _ReturnsTabState();
}

class _ReturnsTabState extends ConsumerState<_ReturnsTab> {
  String? _status;
  @override
  Widget build(BuildContext context) {
    final async = ref.watch(adminReturnsProvider(_status));
    return Column(children: [
      _StatusFilter(
        options: const ['open', 'investigating', 'resolved', 'closed'],
        selected: _status,
        onSelect: (s) => setState(() => _status = s),
      ),
      Expanded(
        child: RefreshIndicator(
          onRefresh: () => ref.refresh(adminReturnsProvider(_status).future),
          child: async.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => _err('$e'),
            data: (list) => list.isEmpty
                ? _empty('No returns or incidents.')
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) => _ReturnCard(incident: list[i]),
                  ),
          ),
        ),
      ),
    ]);
  }
}

class _ReturnCard extends ConsumerStatefulWidget {
  const _ReturnCard({required this.incident});
  final Map<String, dynamic> incident;
  @override
  ConsumerState<_ReturnCard> createState() => _ReturnCardState();
}

class _ReturnCardState extends ConsumerState<_ReturnCard> {
  bool _busy = false;

  Future<void> _set(String status) async {
    setState(() => _busy = true);
    try {
      await ref
          .read(pharmacyServiceProvider)
          .adminResolveIncident(widget.incident['id'].toString(), status);
      ref.invalidate(adminReturnsProvider);
      if (mounted) AppSnackbar.success(context, 'Updated');
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.incident;
    final scheme = Theme.of(context).colorScheme;
    final status = (c['status'] ?? '').toString();
    final type = (c['incident_type'] ?? '').toString();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(type.replaceAll('_', ' '),
                style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
          _pill(status, _statusColor(status)),
        ]),
        const SizedBox(height: 4),
        Text(
            '${c['pharmacy_name'] ?? '—'}'
            '${c['order_reference'] != null ? ' · #${c['order_reference']}' : ''}'
            ' · ${c['reporter_name'] ?? 'customer'}',
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
        if ((c['description'] ?? '').toString().isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(c['description'].toString()),
        ],
        const SizedBox(height: 4),
        Text(_fmtDate(c['created_at']),
            style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant)),
        const SizedBox(height: 10),
        if (_busy)
          const LinearProgressIndicator()
        else
          Wrap(spacing: 8, children: [
            if (status != 'investigating')
              _actBtn('Investigate', const Color(0xFFF59E0B),
                  () => _set('investigating')),
            if (status != 'resolved')
              _actBtn('Resolve', _green, () => _set('resolved')),
            if (status != 'closed')
              _actBtn('Close', scheme.onSurfaceVariant, () => _set('closed')),
          ]),
      ]),
    );
  }

  Widget _actBtn(String label, Color color, VoidCallback onTap) => OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
            foregroundColor: color,
            side: BorderSide(color: color),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            minimumSize: Size.zero),
        child: Text(label, style: const TextStyle(fontSize: 12.5)),
      );
}

// ── OTC products ──────────────────────────────────────────────────────────────
class _ProductsTab extends ConsumerStatefulWidget {
  const _ProductsTab();
  @override
  ConsumerState<_ProductsTab> createState() => _ProductsTabState();
}

class _ProductsTabState extends ConsumerState<_ProductsTab> {
  final _ctrl = TextEditingController();
  String? _query;
  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(adminOtcProductsProvider(_query));
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
        child: TextField(
          controller: _ctrl,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            isDense: true,
            hintText: 'Search product, category or pharmacy',
            prefixIcon: const Icon(Icons.search, size: 20),
            border:
                OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onSubmitted: (v) =>
              setState(() => _query = v.trim().isEmpty ? null : v.trim()),
        ),
      ),
      Expanded(
        child: RefreshIndicator(
          onRefresh: () => ref.refresh(adminOtcProductsProvider(_query).future),
          child: async.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => _err('$e'),
            data: (list) => list.isEmpty
                ? _empty('No products.')
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) => _ProductCard(product: list[i]),
                  ),
          ),
        ),
      ),
    ]);
  }
}

class _ProductCard extends ConsumerStatefulWidget {
  const _ProductCard({required this.product});
  final Map<String, dynamic> product;
  @override
  ConsumerState<_ProductCard> createState() => _ProductCardState();
}

class _ProductCardState extends ConsumerState<_ProductCard> {
  bool _busy = false;

  Future<void> _toggle(bool v) async {
    setState(() => _busy = true);
    try {
      await ref
          .read(pharmacyServiceProvider)
          .adminSetOtcActive(widget.product['id'].toString(), v);
      ref.invalidate(adminOtcProductsProvider);
      if (mounted) AppSnackbar.success(context, v ? 'Enabled' : 'Disabled');
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final scheme = Theme.of(context).colorScheme;
    final active = p['is_active'] == true;
    final stock = (p['stock_qty'] as num?)?.toInt() ?? 0;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text((p['name'] ?? '—').toString(),
                style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(
                '${p['pharmacy_name'] ?? '—'} · ${p['category'] ?? '—'}',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
            const SizedBox(height: 4),
            Row(children: [
              Text(_money((p['price_cents'] as num?)?.toInt()),
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(width: 10),
              _pill('stock $stock',
                  stock > 0 ? _green : const Color(0xFFEF4444)),
              if (p['age_restricted'] == true) ...[
                const SizedBox(width: 8),
                _pill('18+', const Color(0xFFF59E0B)),
              ],
            ]),
          ]),
        ),
        if (_busy)
          const SizedBox(
              width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
        else
          Switch(
              value: active, activeThumbColor: _green, onChanged: _toggle),
      ]),
    );
  }
}

Widget _err(String m) => ListView(children: [
      const SizedBox(height: 80),
      Center(
          child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('Could not load: $m',
                  style: const TextStyle(color: Color(0xFFEF4444))))),
    ]);

Widget _empty(String m) => ListView(children: [
      const SizedBox(height: 100),
      Center(child: Text(m)),
    ]);
