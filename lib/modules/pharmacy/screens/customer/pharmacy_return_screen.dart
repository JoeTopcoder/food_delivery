import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../utils/app_feedback_widgets.dart';
import '../../../../utils/friendly_error.dart';
import '../../models/pharmacy_models.dart';
import '../../providers/pharmacy_providers.dart';
import 'pharmacy_orders_screen.dart' show pharmacyMoney;

const _green = Color(0xFF0E9F6E);

/// Customer "Request a return": pick one of your delivered orders, say what's
/// wrong, and submit. The pharmacy sees it as an open incident to action.
class PharmacyReturnScreen extends ConsumerWidget {
  const PharmacyReturnScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders = ref.watch(myPharmacyOrdersProvider);
    final requests = ref.watch(myReturnRequestsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Request a Return'),
        backgroundColor: _green,
        foregroundColor: Colors.white,
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(myPharmacyOrdersProvider);
          ref.invalidate(myReturnRequestsProvider);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _green.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.assignment_return_rounded,
                      color: _green, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Something wrong with an order? Choose it below and tell us '
                      'what happened. The pharmacy will review and follow up.',
                      style: TextStyle(
                          fontSize: 12.5, color: Colors.grey.shade700),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            const Text('Your orders',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            orders.when(
              loading: () => const Center(
                  child: Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              )),
              error: (e, _) => Text(friendlyError(e)),
              data: (list) {
                if (list.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Center(child: Text('No orders to return yet.')),
                  );
                }
                return Column(
                  children: [
                    for (final o in list)
                      _OrderRow(
                        order: o,
                        onReturn: () => _openReturnSheet(context, ref, o),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 22),
            const Text('Return requests',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            requests.when(
              loading: () => const SizedBox.shrink(),
              error: (e, _) => Text(friendlyError(e)),
              data: (list) {
                if (list.isEmpty) {
                  return Text('You have no return requests yet.',
                      style: TextStyle(color: Colors.grey.shade600));
                }
                return Column(
                  children: [for (final r in list) _RequestRow(request: r)],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openReturnSheet(
      BuildContext context, WidgetRef ref, PharmacyOrder order) async {
    final submitted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _ReturnSheet(order: order),
    );
    if (submitted == true) {
      ref.invalidate(myReturnRequestsProvider);
    }
  }
}

class _OrderRow extends StatelessWidget {
  const _OrderRow({required this.order, required this.onReturn});
  final PharmacyOrder order;
  final VoidCallback onReturn;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: _green.withValues(alpha: 0.12),
          child: const Icon(Icons.inventory_2_rounded, color: _green),
        ),
        title: Text('Order #${order.referenceNo}',
            style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text('${order.status.toUpperCase()}  ·  '
            '${pharmacyMoney(order.totalCents)}'),
        trailing: OutlinedButton(
          style: OutlinedButton.styleFrom(
              foregroundColor: _green,
              side: const BorderSide(color: _green)),
          onPressed: onReturn,
          child: const Text('Return'),
        ),
      ),
    );
  }
}

class _RequestRow extends StatelessWidget {
  const _RequestRow({required this.request});
  final Map<String, dynamic> request;

  @override
  Widget build(BuildContext context) {
    final ref = (request['pharmacy_orders'] as Map?)?['reference_no']
            ?.toString() ??
        '';
    final status = (request['status'] ?? 'open').toString();
    final reason = (request['description'] ?? '').toString();
    final color = status == 'resolved'
        ? _green
        : (status == 'open' ? Colors.orange : Colors.blueGrey);
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: ListTile(
        leading: Icon(Icons.assignment_return_rounded, color: color),
        title: Text(ref.isEmpty ? 'Return request' : 'Order #$ref',
            style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(reason, maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(status.toUpperCase(),
              style: TextStyle(
                  color: color, fontWeight: FontWeight.w800, fontSize: 11)),
        ),
      ),
    );
  }
}

class _ReturnSheet extends ConsumerStatefulWidget {
  const _ReturnSheet({required this.order});
  final PharmacyOrder order;
  @override
  ConsumerState<_ReturnSheet> createState() => _ReturnSheetState();
}

class _ReturnSheetState extends ConsumerState<_ReturnSheet> {
  final _reason = TextEditingController();
  String? _preset;
  bool _busy = false;

  static const _presets = [
    'Wrong item delivered',
    'Damaged or expired',
    'Missing item',
    'No longer needed',
    'Other',
  ];

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final reason = [
      if (_preset != null && _preset != 'Other') _preset,
      if (_reason.text.trim().isNotEmpty) _reason.text.trim(),
    ].join(' — ');
    if (reason.isEmpty) {
      AppSnackbar.error(context, 'Pick a reason or describe the problem');
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(pharmacyServiceProvider).requestReturn(
            orderId: widget.order.id,
            reason: reason,
          );
      if (mounted) {
        AppSnackbar.success(context, 'Return request sent');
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
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + navBar),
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
            Text('Return for Order #${widget.order.referenceNo}',
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            const SizedBox(height: 16),
            const Text('Reason',
                style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in _presets)
                  ChoiceChip(
                    label: Text(p),
                    selected: _preset == p,
                    selectedColor: _green.withValues(alpha: 0.18),
                    onSelected: (_) => setState(() => _preset = p),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _reason,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Tell us more (optional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: _green,
                    padding: const EdgeInsets.symmetric(vertical: 14)),
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Text('Submit return request'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
