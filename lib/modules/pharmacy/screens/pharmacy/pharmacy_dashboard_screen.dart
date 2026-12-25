import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../utils/app_feedback_widgets.dart';
import '../../../../utils/friendly_error.dart';
import '../../models/pharmacy_models.dart';
import '../../providers/pharmacy_providers.dart';
import '../customer/pharmacy_orders_screen.dart' show pharmacyMoney;
import 'pharmacy_products_screen.dart';

const _green = Color(0xFF0E9F6E);

/// The branch the pharmacy user is currently viewing, when they staff more than
/// one. Null = default to the first. Kept at module scope so the whole dashboard
/// (queue, orders, products) follows the selection.
final selectedPharmacyIdProvider = StateProvider.autoDispose<String?>((_) => null);

/// Pharmacy-side home: the review queue and paid orders to release, for the
/// pharmacy the signed-in user owns/staffs. Clinical actions (verify, quote,
/// release) are enforced server-side on verified-pharmacist identity.
class PharmacyDashboardScreen extends ConsumerWidget {
  const PharmacyDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(myPharmaciesProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pharmacy'),
        backgroundColor: _green,
        foregroundColor: Colors.white,
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Could not load: $e')),
        data: (pharmacies) {
          if (pharmacies.isEmpty) {
            return const Center(
                child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                  'No pharmacy is linked to your account yet. An administrator '
                  'activates pharmacy partners.',
                  textAlign: TextAlign.center),
            ));
          }
          final selectedId = ref.watch(selectedPharmacyIdProvider);
          final selected = pharmacies.firstWhere(
            (p) => p.id == selectedId,
            orElse: () => pharmacies.first,
          );
          return Column(
            children: [
              if (pharmacies.length > 1)
                Container(
                  width: double.infinity,
                  color: _green.withValues(alpha: 0.06),
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  child: Row(
                    children: [
                      const Icon(Icons.store_mall_directory_outlined,
                          size: 20, color: _green),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            isExpanded: true,
                            value: selected.id,
                            items: [
                              for (final p in pharmacies)
                                DropdownMenuItem(
                                  value: p.id,
                                  child: Text(p.businessName,
                                      overflow: TextOverflow.ellipsis),
                                ),
                            ],
                            onChanged: (v) => ref
                                .read(selectedPharmacyIdProvider.notifier)
                                .state = v,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              Expanded(child: _PharmacyHome(pharmacy: selected)),
            ],
          );
        },
      ),
    );
  }
}

class _PharmacyHome extends ConsumerWidget {
  const _PharmacyHome({required this.pharmacy});
  final Pharmacy pharmacy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queue = ref.watch(reviewQueueProvider(pharmacy.id));
    final orders = ref.watch(ordersToPrepareProvider(pharmacy.id));
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(reviewQueueProvider(pharmacy.id));
        ref.invalidate(ordersToPrepareProvider(pharmacy.id));
        ref.invalidate(failedReturnsProvider(pharmacy.id));
      },
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(pharmacy.businessName,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: _green,
                side: const BorderSide(color: _green),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              icon: const Icon(Icons.inventory_2_outlined),
              label: const Text('Products & Inventory'),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => PharmacyProductsScreen(
                    pharmacyId: pharmacy.id,
                    pharmacyName: pharmacy.businessName,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          const _SectionHeader('Prescriptions to review'),
          queue.when(
            loading: () => const _Loading(),
            error: (e, _) => _ErrText('$e'),
            data: (list) => list.isEmpty
                ? const _EmptyLine('Nothing waiting for review.')
                : Column(
                    children: [
                      for (final rx in list)
                        _QueueTile(
                          title: rx.referenceNo,
                          subtitle: rx.statusLabel,
                          highlight: rx.status == 'submitted',
                          onTap: () async {
                            await Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (_) => PrescriptionReviewScreen(
                                        prescriptionId: rx.id,
                                        pharmacyId: pharmacy.id)));
                            ref.invalidate(reviewQueueProvider(pharmacy.id));
                            ref.invalidate(ordersToPrepareProvider(pharmacy.id));
                          },
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: 20),
          const _SectionHeader('Awaiting driver'),
          _AwaitingDriverSection(pharmacyId: pharmacy.id),
          const SizedBox(height: 20),
          const _SectionHeader('Failed / returns'),
          Consumer(builder: (context, ref, _) {
            final fr = ref.watch(failedReturnsProvider(pharmacy.id));
            return fr.when(
              loading: () => const _Loading(),
              error: (e, _) => _ErrText('$e'),
              data: (list) => list.isEmpty
                  ? const _EmptyLine('No failed deliveries or returns.')
                  : Column(
                      children: [
                        for (final d in list)
                          _QueueTile(
                            title: (d['pharmacy_orders']
                                    as Map?)?['reference_no']?.toString() ??
                                'Delivery',
                            subtitle: '${d['status'] == 'return_required' ? 'Return required' : d['status'] == 'returned' ? 'Returned' : 'Failed'} · ${d['dropoff_address'] ?? ''}',
                            highlight: d['status'] == 'return_required',
                            onTap: () {},
                          ),
                      ],
                    ),
            );
          }),
          const SizedBox(height: 20),
          const _SectionHeader('Paid orders to release'),
          orders.when(
            loading: () => const _Loading(),
            error: (e, _) => _ErrText('$e'),
            data: (list) => list.isEmpty
                ? const _EmptyLine('No orders awaiting release.')
                : Column(
                    children: [
                      for (final o in list)
                        _ReleaseTile(order: o, pharmacyId: pharmacy.id),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _ReleaseTile extends ConsumerStatefulWidget {
  const _ReleaseTile({required this.order, required this.pharmacyId});
  final PharmacyOrder order;
  final String pharmacyId;
  @override
  ConsumerState<_ReleaseTile> createState() => _ReleaseTileState();
}

class _ReleaseTileState extends ConsumerState<_ReleaseTile> {
  bool _busy = false;

  Future<void> _release() async {
    setState(() => _busy = true);
    try {
      await ref.read(pharmacyServiceProvider).authorizeRelease(widget.order.id);
      if (mounted) {
        AppSnackbar.success(context, 'Released for dispatch');
      }
      ref.invalidate(ordersToPrepareProvider(widget.pharmacyId));
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.order.referenceNo,
                    style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(
                    '${widget.order.statusLabel} · ${pharmacyMoney(widget.order.totalCents)}',
                    style:
                        TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
              ],
            ),
          ),
          ElevatedButton(
            onPressed: _busy ? null : _release,
            style: ElevatedButton.styleFrom(
                backgroundColor: _green, foregroundColor: Colors.white),
            child: _busy
                ? const SizedBox(
                    height: 16,
                    width: 16,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : const Text('Release'),
          ),
        ],
      ),
    );
  }
}

class _AwaitingDriverSection extends ConsumerWidget {
  const _AwaitingDriverSection({required this.pharmacyId});
  final String pharmacyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(unassignedDeliveriesProvider(pharmacyId));
    return async.when(
      loading: () => const _Loading(),
      error: (e, _) => _ErrText('$e'),
      data: (list) {
        if (list.isEmpty) {
          return const _EmptyLine('No deliveries awaiting a driver.');
        }
        return Column(
          children: [
            for (final d in list)
              _AwaitingDriverTile(delivery: d, pharmacyId: pharmacyId),
          ],
        );
      },
    );
  }
}

class _AwaitingDriverTile extends ConsumerStatefulWidget {
  const _AwaitingDriverTile(
      {required this.delivery, required this.pharmacyId});
  final Map<String, dynamic> delivery;
  final String pharmacyId;
  @override
  ConsumerState<_AwaitingDriverTile> createState() =>
      _AwaitingDriverTileState();
}

class _AwaitingDriverTileState extends ConsumerState<_AwaitingDriverTile> {
  bool _busy = false;

  Future<void> _assign() async {
    final svc = ref.read(pharmacyServiceProvider);
    List<Map<String, dynamic>> drivers;
    try {
      drivers = await svc.availableDrivers();
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
      return;
    }
    if (!mounted) return;
    if (drivers.isEmpty) {
      AppSnackbar.info(context, 'No approved drivers available.');
      return;
    }
    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Assign a driver',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            ),
            for (final dr in drivers)
              ListTile(
                leading: Icon(Icons.delivery_dining_rounded,
                    color: dr['is_online'] == true ? _green : Colors.grey),
                title: Text((dr['full_name'] ?? 'Driver').toString()),
                subtitle:
                    Text(dr['is_online'] == true ? 'Online' : 'Offline'),
                onTap: () => Navigator.pop(ctx, dr['user_id'].toString()),
              ),
          ],
        ),
      ),
    );
    if (picked == null) return;
    setState(() => _busy = true);
    try {
      await svc.assignDriver(widget.delivery['id'].toString(), picked);
      if (mounted) AppSnackbar.success(context, 'Driver assigned');
      ref.invalidate(unassignedDeliveriesProvider(widget.pharmacyId));
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ref0 = (widget.delivery['pharmacy_orders'] is Map)
        ? widget.delivery['pharmacy_orders']['reference_no']?.toString()
        : null;
    final pin = widget.delivery['pickup_pin']?.toString();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(ref0 ?? 'Order',
                    style: const TextStyle(fontWeight: FontWeight.w800)),
                if (pin != null)
                  Text('Pickup PIN for the driver: $pin',
                      style: TextStyle(
                          fontSize: 12, color: scheme.onSurfaceVariant)),
              ],
            ),
          ),
          ElevatedButton(
            onPressed: _busy ? null : _assign,
            style: ElevatedButton.styleFrom(
                backgroundColor: _green, foregroundColor: Colors.white),
            child: _busy
                ? const SizedBox(
                    height: 16,
                    width: 16,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : const Text('Assign'),
          ),
        ],
      ),
    );
  }
}

/// Prescription review: patient info, document viewer (signed URLs), verify /
/// reject / request info, and — once verified — the quote builder.
class PrescriptionReviewScreen extends ConsumerStatefulWidget {
  const PrescriptionReviewScreen(
      {super.key, required this.prescriptionId, required this.pharmacyId});
  final String prescriptionId;
  final String pharmacyId;
  @override
  ConsumerState<PrescriptionReviewScreen> createState() =>
      _PrescriptionReviewScreenState();
}

class _PrescriptionReviewScreenState
    extends ConsumerState<PrescriptionReviewScreen> {
  bool _busy = false;

  Future<void> _decide(String decision) async {
    String? note;
    if (decision != 'verified') {
      note = await _askNote(decision == 'rejected'
          ? 'Reason for rejection'
          : 'What information is needed?');
      if (note == null) return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(pharmacyServiceProvider).reviewPrescription(
            prescriptionId: widget.prescriptionId,
            decision: decision,
            internalNote: note,
            prescriberVerified: decision == 'verified',
          );
      if (mounted) {
        AppSnackbar.success(context, 'Saved');
        ref.invalidate(prescriptionDetailProvider(widget.prescriptionId));
      }
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _askNote(String label) {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(label),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _openDocument(String docId) async {
    try {
      final url = await ref.read(pharmacyServiceProvider).documentUrl(docId);
      if (!mounted) return;
      showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          child: InteractiveViewer(
            child: Image.network(url, fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('Could not display document'),
                    )),
          ),
        ),
      );
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    }
  }

  Future<void> _buildQuote() async {
    final issued = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => _QuoteBuilderSheet(prescriptionId: widget.prescriptionId),
    );
    if (issued == true && mounted) {
      ref.invalidate(prescriptionDetailProvider(widget.prescriptionId));
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(prescriptionDetailProvider(widget.prescriptionId));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Review Prescription'),
        backgroundColor: _green,
        foregroundColor: Colors.white,
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Could not load: $e')),
        data: (d) => _detail(context, d),
      ),
    );
  }

  Widget _detail(BuildContext context, Map<String, dynamic> d) {
    final scheme = Theme.of(context).colorScheme;
    final status = (d['status'] ?? '').toString();
    final patient = (d['patient'] is Map)
        ? Map<String, dynamic>.from(d['patient'])
        : <String, dynamic>{};
    final docs = (d['documents'] as List?) ?? [];
    final canQuote = status == 'verified' || status == 'quotation_issued';

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text((d['reference_no'] ?? '').toString(),
                  style:
                      const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              const SizedBox(height: 4),
              Text('Status: $status',
                  style: TextStyle(color: scheme.onSurfaceVariant)),
              const Divider(height: 24),
              const Text('Patient',
                  style: TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              _kv('Name', (patient['full_name'] ?? '—').toString()),
              _kv('Date of birth', (patient['date_of_birth'] ?? '—').toString()),
              _kv('Relationship', (patient['relationship'] ?? '—').toString()),
              _kv('Delivery', (d['delivery_address'] ?? '—').toString()),
              _kv('Patient attested',
                  (d['patient_attested'] == true) ? 'Yes' : 'No'),
              const Divider(height: 24),
              Text('Documents (${docs.length})',
                  style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final doc in docs.cast<Map>())
                    OutlinedButton.icon(
                      onPressed: () => _openDocument(doc['id'].toString()),
                      icon: const Icon(Icons.description_rounded),
                      label: Text('Page ${doc['page_no'] ?? ''}'),
                    ),
                ],
              ),
              if ((d['reject_reason'] ?? '').toString().isNotEmpty) ...[
                const SizedBox(height: 14),
                Text('Note: ${d['reject_reason']}',
                    style: const TextStyle(color: Color(0xFFEF4444))),
              ],
            ],
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: canQuote
                ? ElevatedButton.icon(
                    onPressed: _busy ? null : _buildQuote,
                    style: ElevatedButton.styleFrom(
                        backgroundColor: _green,
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(48)),
                    icon: const Icon(Icons.request_quote_rounded),
                    label: Text(status == 'quotation_issued'
                        ? 'Revise quote'
                        : 'Build quote'),
                  )
                : Row(children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _busy ? null : () => _decide('info_required'),
                        child: const Text('Info'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _busy ? null : () => _decide('rejected'),
                        style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFEF4444)),
                        child: const Text('Reject'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton(
                        onPressed: _busy ? null : () => _decide('verified'),
                        style: ElevatedButton.styleFrom(
                            backgroundColor: _green,
                            foregroundColor: Colors.white),
                        child: const Text('Verify'),
                      ),
                    ),
                  ]),
          ),
        ),
      ],
    );
  }

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
              width: 120,
              child: Text(k,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600))),
          Expanded(child: Text(v, style: const TextStyle(fontSize: 13))),
        ]),
      );
}

class _QuoteBuilderSheet extends ConsumerStatefulWidget {
  const _QuoteBuilderSheet({required this.prescriptionId});
  final String prescriptionId;
  @override
  ConsumerState<_QuoteBuilderSheet> createState() => _QuoteBuilderSheetState();
}

class _QuoteItemDraft {
  final nameCtrl = TextEditingController();
  final strengthCtrl = TextEditingController();
  final qtyCtrl = TextEditingController(text: '1');
  final priceCtrl = TextEditingController(); // dollars
}

class _QuoteBuilderSheetState extends ConsumerState<_QuoteBuilderSheet> {
  final List<_QuoteItemDraft> _items = [_QuoteItemDraft()];
  final _prepCtrl = TextEditingController(text: '30');
  bool _busy = false;

  Future<void> _issue() async {
    final items = <Map<String, dynamic>>[];
    for (final it in _items) {
      final name = it.nameCtrl.text.trim();
      final qty = int.tryParse(it.qtyCtrl.text.trim()) ?? 0;
      final price = double.tryParse(it.priceCtrl.text.trim()) ?? 0;
      if (name.isEmpty || qty <= 0 || price <= 0) continue;
      items.add({
        'medication_name': name,
        if (it.strengthCtrl.text.trim().isNotEmpty)
          'strength': it.strengthCtrl.text.trim(),
        'classification': 'prescription_only',
        'qty': qty,
        'unit_price_cents': (price * 100).round(),
      });
    }
    if (items.isEmpty) {
      AppSnackbar.info(context, 'Add at least one medication with a price.');
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(pharmacyServiceProvider).issueQuote(
            prescriptionId: widget.prescriptionId,
            items: items,
            prepMins: int.tryParse(_prepCtrl.text.trim()),
          );
      if (mounted) {
        AppSnackbar.success(context, 'Quote issued');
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
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 14,
        bottom: 16 +
            MediaQuery.of(context).viewInsets.bottom +
            MediaQuery.of(context).padding.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Build quote',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('Delivery, service fee and totals are calculated automatically.',
              style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 12),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (int i = 0; i < _items.length; i++) _itemRow(i),
                TextButton.icon(
                  onPressed: () =>
                      setState(() => _items.add(_QuoteItemDraft())),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add medication'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _prepCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'Prep estimate (min)',
                      border: OutlineInputBorder()),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _busy ? null : _issue,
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
                  : const Text('Issue quote'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _itemRow(int i) {
    final it = _items[i];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        children: [
          Row(children: [
            Expanded(
              flex: 3,
              child: TextField(
                controller: it.nameCtrl,
                decoration: const InputDecoration(
                    labelText: 'Medication', border: OutlineInputBorder()),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: TextField(
                controller: it.strengthCtrl,
                decoration: const InputDecoration(
                    labelText: 'Strength', border: OutlineInputBorder()),
              ),
            ),
            if (_items.length > 1)
              IconButton(
                onPressed: () => setState(() => _items.removeAt(i)),
                icon: const Icon(Icons.close_rounded),
              ),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: TextField(
                controller: it.qtyCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'Qty', border: OutlineInputBorder()),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: it.priceCtrl,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                    labelText: 'Unit price', border: OutlineInputBorder()),
              ),
            ),
          ]),
        ],
      ),
    );
  }
}

// ── shared bits ──────────────────────────────────────────────────────────────
class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);
  final String title;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Text(title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
      );
}

class _QueueTile extends StatelessWidget {
  const _QueueTile(
      {required this.title,
      required this.subtitle,
      required this.highlight,
      required this.onTap});
  final String title;
  final String subtitle;
  final bool highlight;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(14),
      ),
      child: ListTile(
        leading: Icon(Icons.description_rounded,
            color: highlight ? _green : scheme.onSurfaceVariant),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();
  @override
  Widget build(BuildContext context) => const Padding(
      padding: EdgeInsets.all(20),
      child: Center(child: CircularProgressIndicator()));
}

class _EmptyLine extends StatelessWidget {
  const _EmptyLine(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(text,
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      );
}

class _ErrText extends StatelessWidget {
  const _ErrText(this.message);
  final String message;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(message, style: const TextStyle(color: Color(0xFFEF4444))),
      );
}
