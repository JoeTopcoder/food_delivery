import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../utils/app_theme.dart';
import '../../../utils/app_feedback_widgets.dart';
import '../../../utils/friendly_error.dart';
import '../../../config/app_constants.dart';
import '../../../providers/auth_user/auth_provider.dart';
import '../../../providers/admin/dispute_provider.dart';

/// Admin Dispute & Refund center — look up an order, see its charges and what
/// has already been refunded, and issue a refund through the audited
/// admin_refund_order RPC (over-refund guarded, wallet adjust logged).
class AdminDisputeCenterScreen extends ConsumerStatefulWidget {
  const AdminDisputeCenterScreen({super.key});

  @override
  ConsumerState<AdminDisputeCenterScreen> createState() =>
      _AdminDisputeCenterScreenState();
}

class _AdminDisputeCenterScreenState
    extends ConsumerState<AdminDisputeCenterScreen> {
  String _query = '';

  String _money(num v) =>
      '${AppConstants.currencySymbol}${v.toStringAsFixed(2)}';
  String _short(String id) =>
      id.length >= 8 ? id.substring(0, 8).toUpperCase() : id;

  @override
  Widget build(BuildContext context) {
    final results = ref.watch(disputeLookupProvider(_query));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Disputes & Refunds',
            style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              decoration: InputDecoration(
                hintText: 'Search order #, customer, or restaurant',
                prefixIcon: const Icon(Icons.search_rounded),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12)),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          Expanded(
            child: results.when(
              loading: () =>
                  const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text(friendlyError(e))),
              data: (orders) => orders.isEmpty
                  ? const Center(child: Text('No matching orders'))
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                      itemCount: orders.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final o = orders[i];
                        return ListTile(
                          title: Text(o.restaurant,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w600)),
                          subtitle: Text(
                              '#${_short(o.orderId)} · ${o.customer} · ${o.status}'),
                          trailing: Text(_money(o.total),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700)),
                          onTap: () => _openDetail(o.orderId),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }

  void _openDetail(String orderId) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _DetailSheet(orderId: orderId),
    );
  }
}

class _DetailSheet extends ConsumerWidget {
  final String orderId;
  const _DetailSheet({required this.orderId});

  String _money(num v) =>
      '${AppConstants.currencySymbol}${v.toStringAsFixed(2)}';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(disputeDetailProvider(orderId));
    final media = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: media.viewInsets.bottom + media.padding.bottom + 20,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: media.size.height * 0.85),
        child: SingleChildScrollView(
          child: detail.when(
            loading: () => const Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: CircularProgressIndicator())),
            error: (e, _) => Text(friendlyError(e)),
            data: (d) {
              final total = (d['total_amount'] as num?) ?? 0;
              final refunded = (d['refunded_total'] as num?) ?? 0;
              final remaining = (d['refundable_remaining'] as num?) ?? 0;
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(d['restaurant']?.toString() ?? '—',
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold)),
                  Text('${d['customer']} · ${d['status']}',
                      style: TextStyle(
                          color:
                              Theme.of(context).colorScheme.onSurfaceVariant)),
                  const SizedBox(height: 16),
                  _row('Subtotal', _money((d['subtotal'] as num?) ?? 0)),
                  _row('Delivery fee', _money((d['delivery_fee'] as num?) ?? 0)),
                  _row('Total', _money(total), bold: true),
                  _row('Payment',
                      '${d['payment_method'] ?? '—'} · ${d['payment_status'] ?? '—'}'),
                  const Divider(height: 24),
                  _row('Already refunded', _money(refunded),
                      color: const Color(0xFFF59E0B)),
                  _row('Refundable remaining', _money(remaining),
                      color: const Color(0xFF16A34A), bold: true),
                  const SizedBox(height: 16),
                  if (remaining <= 0)
                    const Text('Fully refunded — nothing left to refund.',
                        style: TextStyle(fontWeight: FontWeight.w600))
                  else
                    _RefundForm(orderId: orderId, maxAmount: remaining.toDouble()),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _row(String label, String value,
      {bool bold = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label),
          Text(value,
              style: TextStyle(
                  fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
                  color: color)),
        ],
      ),
    );
  }
}

class _RefundForm extends ConsumerStatefulWidget {
  final String orderId;
  final double maxAmount;
  const _RefundForm({required this.orderId, required this.maxAmount});

  @override
  ConsumerState<_RefundForm> createState() => _RefundFormState();
}

class _RefundFormState extends ConsumerState<_RefundForm> {
  final _amountCtrl = TextEditingController();
  final _reasonCtrl = TextEditingController();
  bool _toWallet = true;
  bool _saving = false;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Issue refund',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        const SizedBox(height: 10),
        TextField(
          controller: _amountCtrl,
          keyboardType:
              const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
          ],
          decoration: InputDecoration(
            labelText:
                'Amount (max ${AppConstants.currencySymbol}${widget.maxAmount.toStringAsFixed(2)})',
            prefixText: AppConstants.currencySymbol,
            border: const OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _reasonCtrl,
          decoration: const InputDecoration(
            labelText: 'Reason',
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        const SizedBox(height: 10),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Refund to customer wallet'),
          subtitle: Text(_toWallet
              ? 'Credits the customer\'s in-app wallet'
              : 'Records a manual/offline refund only'),
          value: _toWallet,
          onChanged: (v) => setState(() => _toWallet = v),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: AppTheme.primaryColor),
            onPressed: _saving ? null : _submit,
            child: _saving
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : const Text('Issue refund'),
          ),
        ),
      ],
    );
  }

  Future<void> _submit() async {
    final amount = double.tryParse(_amountCtrl.text.trim());
    if (amount == null || amount <= 0) {
      AppSnackbar.error(context, 'Enter a valid amount');
      return;
    }
    if (amount > widget.maxAmount + 0.001) {
      AppSnackbar.error(context, 'Amount exceeds refundable remaining');
      return;
    }
    final reason = _reasonCtrl.text.trim();
    if (reason.isEmpty) {
      AppSnackbar.error(context, 'Enter a reason');
      return;
    }
    final adminId = ref.read(currentUserIdProvider);
    if (adminId == null) {
      AppSnackbar.error(context, 'Not signed in');
      return;
    }
    setState(() => _saving = true);
    try {
      await AdminDisputeService.refund(
        orderId: widget.orderId,
        amount: amount,
        reason: reason,
        adminId: adminId,
        toWallet: _toWallet,
      );
      ref.invalidate(disputeDetailProvider(widget.orderId));
      if (mounted) Navigator.pop(context);
      if (mounted) AppSnackbar.success(context, 'Refund issued');
    } catch (e) {
      if (mounted) setState(() => _saving = false);
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    }
  }
}
