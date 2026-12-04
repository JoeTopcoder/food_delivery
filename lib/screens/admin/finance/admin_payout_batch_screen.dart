import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../../config/supabase_config.dart';
import '../../../config/app_constants.dart';
import '../../../utils/app_theme.dart';
import '../../../utils/app_feedback_widgets.dart';
import '../../../utils/friendly_error.dart';

/// Admin "billing run": lists every active restaurant/driver that is owed money
/// with their on-file bank details, exports it as CSV (openable in Excel) to pay
/// from the business bank account, and — when run — records a settling payout
/// for each and zeroes their balance so the next run only bills new earnings.
class AdminPayoutBatchScreen extends ConsumerStatefulWidget {
  const AdminPayoutBatchScreen({super.key});

  @override
  ConsumerState<AdminPayoutBatchScreen> createState() =>
      _AdminPayoutBatchScreenState();
}

class _AdminPayoutBatchScreenState
    extends ConsumerState<AdminPayoutBatchScreen> {
  List<Map<String, dynamic>> _preview = [];
  bool _loading = true;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res =
          await SupabaseConfig.client.rpc('preview_payout_batch');
      _preview =
          (res as List).map((e) => Map<String, dynamic>.from(e)).toList();
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  final String _sym = AppConstants.currencySymbol;

  double _sum(Iterable<Map<String, dynamic>> rows) => rows.fold(
      0.0, (s, r) => s + ((r['amount'] as num?)?.toDouble() ?? 0));

  String _csv(List<Map<String, dynamic>> rows) {
    String esc(dynamic v) {
      final s = (v ?? '').toString().replaceAll('"', '""');
      return '"$s"';
    }

    final b = StringBuffer();
    b.writeln(
        'Type,Name,Account Holder,Bank,Branch,Account Number,Account Type,Amount,Deliveries,Delivery Pay');
    for (final r in rows) {
      b.writeln([
        esc(r['entity_type']),
        esc(r['entity_name']),
        esc(r['bank_account_holder']),
        esc(r['bank_name']),
        esc(r['bank_branch']),
        esc(r['bank_account_number']),
        esc(r['bank_account_type']),
        esc(((r['amount'] as num?)?.toDouble() ?? 0).toStringAsFixed(2)),
        esc((r['delivery_count'] as num?)?.toInt() ?? ''),
        esc(r['delivery_earnings'] != null
            ? ((r['delivery_earnings'] as num).toDouble()).toStringAsFixed(2)
            : ''),
      ].join(','));
    }
    return b.toString();
  }

  Future<void> _share(List<Map<String, dynamic>> rows, String name) async {
    if (rows.isEmpty) {
      AppSnackbar.info(context, 'Nothing to export.');
      return;
    }
    try {
      final dir = await getTemporaryDirectory();
      final stamp = DateTime.now()
          .toIso8601String()
          .substring(0, 16)
          .replaceAll(':', '')
          .replaceAll('T', '_');
      final file = File('${dir.path}/$name-$stamp.csv');
      await file.writeAsString(_csv(rows));
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path)],
          subject: 'HotBite Payout Run',
          text: 'HotBite payout run — ${rows.length} payees, '
              'total $_sym${_sum(rows).toStringAsFixed(2)}',
        ),
      );
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    }
  }

  bool _isPayable(Map<String, dynamic> r) =>
      r['has_bank'] == true && ((r['amount'] as num?)?.toDouble() ?? 0) > 0.005;

  Future<void> _runBatch() async {
    final payable = _preview.where(_isPayable).toList();
    if (payable.isEmpty) {
      AppSnackbar.info(context, 'No payees with bank details to bill.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Run payout batch?'),
        content: Text(
          'This will record a settling payout for ${payable.length} payee(s) '
          'totalling $_sym${_sum(payable).toStringAsFixed(2)} and reset their '
          'balances to zero for the next run.\n\n'
          'Export the CSV and pay these amounts from your business account. '
          'This cannot be undone.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryColor,
                foregroundColor: Colors.white),
            child: const Text('Run & Export'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _running = true);
    try {
      final res = await SupabaseConfig.client.rpc('create_payout_batch');
      final billed =
          (res as List).map((e) => Map<String, dynamic>.from(e)).toList();
      await _share(billed, 'hotbite-payouts');
      // Email anyone still owed but missing bank details so they add it.
      int reminders = 0;
      try {
        final r = await SupabaseConfig.client.functions
            .invoke('send-payout-reminders');
        reminders = (r.data is Map ? r.data['sent'] : null) as int? ?? 0;
      } catch (_) {
        // Non-fatal: the payout run itself succeeded.
      }
      if (mounted) {
        AppSnackbar.success(
          context,
          'Billed ${billed.length} payee(s). Balances reset for next run.'
          '${reminders > 0 ? ' Sent $reminders bank-info reminder(s).' : ''}',
        );
      }
      await _load();
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  Future<void> _undoLast() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Undo last payout run?'),
        content: const Text(
          'This reverses the most recent payout run — restoring every payee\'s '
          'balance and float to before the run and deleting its records. '
          'Only do this if you did NOT actually send the bank payments.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFEF4444),
                foregroundColor: Colors.white),
            child: const Text('Undo'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _running = true);
    try {
      final res = await SupabaseConfig.client.rpc('reverse_payout_batch');
      final n = (res is Map ? res['reversed'] : null) ?? 0;
      if (mounted) {
        if ((n as num) > 0) {
          AppSnackbar.success(context, 'Last run reversed ($n payee(s)).');
        } else {
          AppSnackbar.info(context, 'No payout run to undo.');
        }
      }
      await _load();
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    double amt(Map<String, dynamic> r) => (r['amount'] as num?)?.toDouble() ?? 0;
    final payable = _preview.where(_isPayable).toList();
    final missing = _preview
        .where((r) => amt(r) > 0.005 && r['has_bank'] != true)
        .toList();
    final drivers =
        _preview.where((r) => r['entity_type'] == 'driver').toList();
    final restaurants =
        _preview.where((r) => r['entity_type'] == 'restaurant').toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Payout Run'),
        actions: [
          IconButton(
            tooltip: 'Undo last run',
            onPressed: _running ? null : _undoLast,
            icon: const Icon(Icons.undo_rounded),
          ),
          IconButton(
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _summary(payable, missing),
                  const SizedBox(height: 16),
                  if (drivers.isNotEmpty) ...[
                    _sectionTitle('Drivers (${drivers.length})'),
                    ...drivers.map(_autoRow),
                    const SizedBox(height: 16),
                  ],
                  if (restaurants.isNotEmpty) ...[
                    _sectionTitle('Restaurants (${restaurants.length})'),
                    ...restaurants.map(_autoRow),
                    const SizedBox(height: 16),
                  ],
                  if (_preview.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: Text('No outstanding balances.')),
                    ),
                ],
              ),
            ),
      bottomNavigationBar: _loading
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: payable.isEmpty
                            ? null
                            : () => _share(payable, 'hotbite-payouts-preview'),
                        icon: const Icon(Icons.download_rounded),
                        label: const Text('Export CSV'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton.icon(
                        onPressed:
                            _running || payable.isEmpty ? null : _runBatch,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primaryColor,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        icon: _running
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.account_balance_rounded),
                        label: const Text('Run & Export'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _summary(
      List<Map<String, dynamic>> payable, List<Map<String, dynamic>> missing) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.primaryColor.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Payable now',
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13)),
          const SizedBox(height: 2),
          Text(
            '$_sym${_sum(payable).toStringAsFixed(2)}',
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            '${payable.length} payee(s) with bank info'
            '${missing.isNotEmpty ? '  ·  ${missing.length} missing bank info' : ''}',
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12.5),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(t,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
      );

  /// Picks the row style from the entity's amount + bank status.
  Widget _autoRow(Map<String, dynamic> r) {
    final amount = (r['amount'] as num?)?.toDouble() ?? 0;
    final w = amount <= 0.005
        ? _row(r, payable: false, owes: true)
        : _row(r, payable: r['has_bank'] == true);
    // Drivers are tappable → drill into the orders that make up this payout.
    if (r['entity_type'] == 'driver') {
      return InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _showDriverOrders(
          (r['entity_id'] ?? '').toString(),
          (r['entity_name'] ?? 'Driver').toString(),
          (r['amount'] as num?)?.toDouble() ?? 0,
        ),
        child: w,
      );
    }
    return w;
  }

  /// Bottom sheet: the orders making up this driver's payout, with the amount
  /// the driver earns on each.
  Future<void> _showDriverOrders(
      String driverId, String name, double payable) async {
    if (driverId.isEmpty) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _DriverPayoutOrdersSheet(
          driverId: driverId, name: name, payableAmount: payable),
    );
  }

  Widget _row(Map<String, dynamic> r, {required bool payable, bool owes = false}) {
    final scheme = Theme.of(context).colorScheme;
    final isDriver = r['entity_type'] == 'driver';
    final amount = (r['amount'] as num?)?.toDouble() ?? 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(
            isDriver ? Icons.delivery_dining_rounded : Icons.storefront_rounded,
            color: isDriver ? const Color(0xFF6366F1) : const Color(0xFF059669),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text((r['entity_name'] ?? '—').toString(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(
                  owes
                      ? 'Balance applied to float — still owes $_sym${amount.abs().toStringAsFixed(2)}'
                      : payable
                          ? '${r['bank_name'] ?? ''} · ${r['bank_account_number'] ?? ''}'
                          : 'No bank account on file',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: payable ? scheme.onSurfaceVariant : const Color(0xFFEF4444),
                  ),
                ),
                // Drivers: show the delivery pay this payout covers.
                if (isDriver &&
                    ((r['delivery_count'] as num?)?.toInt() ?? 0) > 0) ...[
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      const Icon(Icons.delivery_dining_rounded,
                          size: 13, color: Color(0xFF6366F1)),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          '${(r['delivery_count'] as num).toInt()} deliveries · '
                          '$_sym${((r['delivery_earnings'] as num?)?.toDouble() ?? 0).toStringAsFixed(2)} delivery pay',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF6366F1),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                owes
                    ? '−$_sym${amount.abs().toStringAsFixed(2)}'
                    : '$_sym${amount.toStringAsFixed(2)}',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: owes ? const Color(0xFFEF4444) : null,
                ),
              ),
              // Pay a driver, restaurant or supermarket their unpaid earnings in
              // CASH (works even with no bank details on file).
              // earnings_balance = total_earnings − total_paid_out.
              if (((r['earnings_balance'] as num?)?.toDouble() ?? 0) > 0.005) ...[
                const SizedBox(height: 4),
                SizedBox(
                  height: 28,
                  child: OutlinedButton.icon(
                    onPressed: _running ? null : () => _payCash(r),
                    icon: const Icon(Icons.payments_rounded, size: 14),
                    label: const Text('Pay Cash',
                        style: TextStyle(fontSize: 12)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF059669),
                      side: const BorderSide(color: Color(0xFF059669)),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _payCash(Map<String, dynamic> r) async {
    final entityId = r['entity_id']?.toString();
    if (entityId == null) return;
    final isDriver = r['entity_type'] == 'driver';
    final kind = isDriver ? 'driver' : 'store';
    final balance = (r['earnings_balance'] as num?)?.toDouble() ?? 0;
    final ctrl = TextEditingController(text: balance.toStringAsFixed(2));
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Pay ${r['entity_name'] ?? kind} in cash'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Unpaid earnings: $_sym${balance.toStringAsFixed(2)}',
                style: const TextStyle(fontSize: 13)),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                prefixText: '$_sym ',
                labelText: 'Cash amount',
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Records a completed cash payout and reduces what the $kind is owed.',
              style: const TextStyle(fontSize: 11, color: Color(0xFF6B7280)),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF059669),
                foregroundColor: Colors.white),
            child: const Text('Pay Cash'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final amt = double.tryParse(ctrl.text.trim());
    if (amt == null || amt <= 0) {
      if (mounted) AppSnackbar.error(context, 'Enter a valid amount.');
      return;
    }
    setState(() => _running = true);
    try {
      await SupabaseConfig.client.rpc(
          isDriver ? 'admin_pay_driver_cash' : 'admin_pay_restaurant_cash',
          params: isDriver
              ? {'p_driver_id': entityId, 'p_amount': amt}
              : {'p_restaurant_id': entityId, 'p_amount': amt});
      if (mounted) {
        AppSnackbar.success(context,
            '${r['entity_name'] ?? 'Store'} paid $_sym${amt.toStringAsFixed(2)} cash');
      }
      await _load();
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }
}

/// The two parts of a driver's payout: delivery earnings per order, and the
/// restaurant-cost cash they fronted (negative float) being repaid per order.
class _PayoutBreakdown {
  final List<Map<String, dynamic>> orders;
  final List<Map<String, dynamic>> reimbursements;
  const _PayoutBreakdown({
    this.orders = const [],
    this.reimbursements = const [],
  });
}

// ── Driver payout orders detail sheet ──────────────────────────────────────
/// Shows the orders that make up a driver's current payout and the amount the
/// driver earns on each (base + tip + boost = total), via admin_driver_payout_orders.
class _DriverPayoutOrdersSheet extends StatefulWidget {
  final String driverId;
  final String name;
  /// The amount actually being paid this run (row headline). The order
  /// breakdown is reconciled to this, with any residual shown as a line.
  final double payableAmount;
  const _DriverPayoutOrdersSheet(
      {required this.driverId,
      required this.name,
      required this.payableAmount});

  @override
  State<_DriverPayoutOrdersSheet> createState() =>
      _DriverPayoutOrdersSheetState();
}

class _DriverPayoutOrdersSheetState extends State<_DriverPayoutOrdersSheet> {
  static final _sym = AppConstants.currencySymbol;
  late Future<_PayoutBreakdown> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_PayoutBreakdown> _load() async {
    final results = await Future.wait([
      SupabaseConfig.client.rpc(
        'admin_driver_payout_orders',
        params: {'p_driver_id': widget.driverId},
      ),
      SupabaseConfig.client.rpc(
        'admin_driver_reimbursement_orders',
        params: {'p_driver_id': widget.driverId},
      ),
    ]);
    return _PayoutBreakdown(
      orders: List<Map<String, dynamic>>.from(results[0] as List),
      reimbursements: List<Map<String, dynamic>>.from(results[1] as List),
    );
  }

  String _money(dynamic v) =>
      '$_sym${((v as num?)?.toDouble() ?? 0).toStringAsFixed(2)}';

  String _date(dynamic iso) {
    final d = DateTime.tryParse(iso?.toString() ?? '')?.toLocal();
    if (d == null) return '';
    const m = [
      'Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'
    ];
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final ap = d.hour < 12 ? 'AM' : 'PM';
    return '${m[d.month - 1]} ${d.day}, $h:${d.minute.toString().padLeft(2, '0')} $ap';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 16, right: 16, top: 12,
          bottom: 16 + MediaQuery.of(context).padding.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40, height: 4,
                decoration: BoxDecoration(
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text('${widget.name} — delivery orders',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text('Orders this payout covers, and the driver pay per order',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
            const SizedBox(height: 12),
            FutureBuilder<_PayoutBreakdown>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snap.hasError) {
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text('Could not load orders: ${snap.error}',
                        style: const TextStyle(color: Color(0xFFEF4444))),
                  );
                }
                final data = snap.data ?? const _PayoutBreakdown();
                final rows = data.orders;
                final reimb = data.reimbursements;
                if (rows.isEmpty && reimb.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text('No delivery orders for this period.',
                        style: TextStyle(color: scheme.onSurfaceVariant)),
                  );
                }
                final ordersTotal = rows.fold<double>(
                    0, (s, r) => s + ((r['total_payout'] as num?)?.toDouble() ?? 0));
                final reimbTotal = reimb.fold<double>(
                    0, (s, r) => s + ((r['amount'] as num?)?.toDouble() ?? 0));
                // Residual = what we pay minus what the orders + itemised
                // reimbursements account for. Any leftover is a ledger
                // adjustment with no order row behind it. Shown so the
                // breakdown always sums to the payout.
                final residual =
                    widget.payableAmount - ordersTotal - reimbTotal;
                final showResidual = residual.abs() > 0.005;
                final lines = rows.length +
                    reimb.length +
                    (showResidual ? 1 : 0);
                return Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final r in rows) _orderTile(context, r),
                      for (final r in reimb) _reimbursementTile(context, r),
                      if (showResidual) _residualTile(context, residual),
                      const Divider(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('$lines line${lines == 1 ? '' : 's'}',
                              style: const TextStyle(fontWeight: FontWeight.w700)),
                          Text(_money(widget.payableAmount),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF6366F1))),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  /// One order's worth of restaurant-cost cash the driver fronted and is being
  /// repaid for (makes up the driver's negative float / reimbursement).
  Widget _reimbursementTile(BuildContext context, Map<String, dynamic> r) {
    final scheme = Theme.of(context).colorScheme;
    final orderId = (r['order_id'] ?? '').toString();
    final label = orderId.isNotEmpty
        ? 'Order #${orderId.substring(0, orderId.length >= 8 ? 8 : orderId.length).toUpperCase()}'
        : (r['receipt_number'] ?? 'Reimbursement').toString();
    final amount = (r['amount'] as num?)?.toDouble() ?? 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.undo_rounded, size: 15, color: Color(0xFF059669)),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$label · reimbursement',
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(height: 2),
                Text(_date(r['paid_at']),
                    style: TextStyle(
                        fontSize: 11.5, color: scheme.onSurfaceVariant)),
                const SizedBox(height: 2),
                Text('Cash the driver paid the restaurant (repaid to driver)',
                    style: TextStyle(
                        fontSize: 11, color: scheme.onSurfaceVariant)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(_money(amount),
              style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                  color: Color(0xFF059669))),
        ],
      ),
    );
  }

  Widget _residualTile(BuildContext context, double residual) {
    final scheme = Theme.of(context).colorScheme;
    final negative = residual < 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Reimbursement',
                    style: TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(height: 2),
                Text(
                  'Cash the driver fronted to the restaurant (repaid to driver)',
                  style:
                      TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text('${negative ? '−' : ''}${_money(residual.abs())}',
              style: const TextStyle(
                  fontWeight: FontWeight.w800, fontSize: 14)),
        ],
      ),
    );
  }

  Widget _orderTile(BuildContext context, Map<String, dynamic> r) {
    final scheme = Theme.of(context).colorScheme;
    final tip = (r['tip'] as num?)?.toDouble() ?? 0;
    final boost = (r['boost_pay'] as num?)?.toDouble() ?? 0;
    // Show the actual order ID (unique) rather than the FD receipt number,
    // which can repeat across orders. Uses the app's short 8-char form.
    final orderId = (r['order_id'] ?? '').toString();
    final label = orderId.isNotEmpty
        ? 'Order #${orderId.substring(0, orderId.length >= 8 ? 8 : orderId.length).toUpperCase()}'
        : (r['receipt_number'] ?? '—').toString();
    final km = (r['distance_km'] as num?)?.toDouble() ?? 0;
    final parts = <String>[
      'Base ${_money(r['base_pay'])}',
      if (tip > 0.001) 'Tip ${_money(tip)}',
      if (boost > 0.001) 'Boost ${_money(boost)}',
      if (km > 0.001) '${km.toStringAsFixed(1)} km',
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 13)),
                const SizedBox(height: 2),
                Text(_date(r['earned_at']),
                    style: TextStyle(
                        fontSize: 11.5, color: scheme.onSurfaceVariant)),
                const SizedBox(height: 2),
                Text(parts.join('  ·  '),
                    style: TextStyle(
                        fontSize: 11, color: scheme.onSurfaceVariant)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(_money(r['total_payout']),
              style: const TextStyle(
                  fontWeight: FontWeight.w800, fontSize: 14)),
        ],
      ),
    );
  }
}
