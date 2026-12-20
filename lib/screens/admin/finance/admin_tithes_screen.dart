import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../config/app_constants.dart';
import '../../../config/supabase_config.dart';
import '../../../providers/admin/ai_staff_provider.dart';
import '../../../utils/app_theme.dart';
import '../../../utils/app_feedback_widgets.dart';
import '../../../utils/friendly_error.dart';

/// The current calendar quarter (every 3 months), Jamaica time.
({DateTime start, DateTime end, String label}) currentQuarter() {
  final jamNow = DateTime.now().toUtc().subtract(const Duration(hours: 5));
  final qIdx = (jamNow.month - 1) ~/ 3; // 0..3
  final startMonth = qIdx * 3 + 1;
  final start = DateTime(jamNow.year, startMonth, 1);
  final end = DateTime(jamNow.year, startMonth + 3, 0); // last day of quarter
  const names = ['Jan–Mar', 'Apr–Jun', 'Jul–Sep', 'Oct–Dec'];
  return (
    start: start,
    end: end,
    label: 'Q${qIdx + 1} ${jamNow.year} (${names[qIdx]})',
  );
}

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _money(num v) {
  final neg = v < 0;
  final s = v.abs().toStringAsFixed(2);
  final parts = s.split('.');
  final b = StringBuffer();
  for (var i = 0; i < parts[0].length; i++) {
    if (i > 0 && (parts[0].length - i) % 3 == 0) b.write(',');
    b.write(parts[0][i]);
  }
  return '${neg ? '-' : ''}${AppConstants.currencySymbol}${b.toString()}.${parts[1]}';
}

/// Tithe payments recorded for a given quarter (keyed by its start date Y-M-D).
final tithePaymentsProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>((ref, periodStart) async {
  final rows = await SupabaseConfig.client
      .from('tithe_payments')
      .select()
      .eq('period_start', periodStart)
      .order('paid_at', ascending: false);
  return (rows as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
});

class AdminTithesScreen extends ConsumerWidget {
  const AdminTithesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final q = currentQuarter();
    // 10% of platform revenue for the CURRENT quarter. The stats provider has
    // realtime + a periodic fallback, so this refreshes through the day.
    final statsAsync = ref.watch(adminOverviewStatsProvider('quarter'));
    final paymentsAsync = ref.watch(tithePaymentsProvider(_ymd(q.start)));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tithes', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: RefreshIndicator(
        color: AppTheme.primaryColor,
        onRefresh: () async {
          ref.invalidate(adminOverviewStatsProvider('quarter'));
          ref.invalidate(tithePaymentsProvider(_ymd(q.start)));
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            statsAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Could not load revenue: ${friendlyError(e)}'),
              ),
              data: (s) {
                // Tithes are based on ACCRUAL platform revenue (earned on
                // delivered orders), NOT the cash-basis figure. The cash-basis
                // number adds back unpaid driver pay, so it would rise/fall when
                // a driver is paid out or a payout is reversed. The tithe must
                // only grow as orders are delivered and never move on a payout,
                // so use accounting_net_revenue.
                final revenue =
                    (s['accounting_net_revenue'] as num?)?.toDouble() ??
                        (s['platform_revenue'] as num?)?.toDouble() ??
                        0;
                final due = revenue > 0 ? revenue * 0.10 : 0.0;
                final paid = paymentsAsync.valueOrNull?.fold<double>(
                        0,
                        (sum, p) =>
                            sum + ((p['amount_paid'] as num?)?.toDouble() ?? 0)) ??
                    0;
                final outstanding = (due - paid) > 0 ? (due - paid) : 0.0;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      q.label,
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      '10% of platform revenue · updates daily',
                      style: TextStyle(
                          fontSize: 12, color: Colors.grey.shade600),
                    ),
                    const SizedBox(height: 16),
                    _bigCard('Tithe due this quarter (10%)', _money(due),
                        const Color(0xFF7C3AED)),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _smallCard('Platform revenue (basis)',
                              _money(revenue), const Color(0xFF2563EB)),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _smallCard(
                              'Outstanding',
                              _money(outstanding),
                              outstanding > 0.005
                                  ? const Color(0xFFDC2626)
                                  : const Color(0xFF10B981)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _smallCard('Paid this quarter', _money(paid),
                        const Color(0xFF10B981)),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 50,
                      child: ElevatedButton.icon(
                        onPressed: () => _recordPayment(
                          context, ref, q, revenue, due, outstanding,
                        ),
                        icon: const Icon(Icons.volunteer_activism_rounded),
                        label: const Text('Record Tithe Payment'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF7C3AED),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    const Text('Payment history',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 8),
                    _historyList(paymentsAsync),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _historyList(AsyncValue<List<Map<String, dynamic>>> payments) {
    return payments.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(12),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      ),
      error: (e, _) => Text('History unavailable: ${friendlyError(e)}',
          style: const TextStyle(fontSize: 12, color: Colors.grey)),
      data: (list) {
        if (list.isEmpty) {
          return Text('No payments recorded for this quarter yet.',
              style: TextStyle(fontSize: 13, color: Colors.grey.shade600));
        }
        return Column(
          children: list.map((p) {
            final paidAt = DateTime.tryParse(p['paid_at']?.toString() ?? '');
            final note = (p['note'] as String?)?.trim();
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(Icons.check_circle_rounded,
                    color: Color(0xFF10B981)),
                title: Text(_money((p['amount_paid'] as num?) ?? 0),
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text([
                  if (paidAt != null)
                    '${paidAt.toLocal().year}-${paidAt.toLocal().month.toString().padLeft(2, '0')}-${paidAt.toLocal().day.toString().padLeft(2, '0')}',
                  if (note != null && note.isNotEmpty) note,
                ].join(' · ')),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Future<void> _recordPayment(
    BuildContext context,
    WidgetRef ref,
    ({DateTime start, DateTime end, String label}) q,
    double revenue,
    double due,
    double outstanding,
  ) async {
    final amtCtrl = TextEditingController(
        text: outstanding > 0 ? outstanding.toStringAsFixed(2) : '');
    final noteCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Record Tithe Payment'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('${q.label}\nDue (10%): ${_money(due)}',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
            const SizedBox(height: 12),
            TextField(
              controller: amtCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Amount paid (${AppConstants.currencySymbol})',
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: noteCtrl,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          ElevatedButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Save')),
        ],
      ),
    );
    if (ok != true) return;
    final amt = double.tryParse(amtCtrl.text.trim().replaceAll(',', ''));
    if (amt == null || amt <= 0) {
      if (context.mounted) {
        AppSnackbar.error(context, 'Enter a valid payment amount');
      }
      return;
    }
    try {
      await SupabaseConfig.client.rpc('admin_record_tithe_payment', params: {
        'p_period_start': _ymd(q.start),
        'p_period_end': _ymd(q.end),
        'p_period_label': q.label,
        'p_revenue_basis': revenue,
        'p_amount_due': due,
        'p_amount_paid': amt,
        'p_note': noteCtrl.text.trim().isEmpty ? null : noteCtrl.text.trim(),
      });
      ref.invalidate(tithePaymentsProvider(_ymd(q.start)));
      if (context.mounted) {
        AppSnackbar.success(context, 'Tithe payment recorded');
      }
    } catch (e) {
      if (context.mounted) AppSnackbar.error(context, friendlyError(e));
    }
  }

  Widget _bigCard(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [color, color.withValues(alpha: 0.75)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(color: Colors.white70, fontSize: 13)),
          const SizedBox(height: 6),
          Text(value,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 30,
                  fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _smallCard(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(fontSize: 11, color: Colors.grey.shade700)),
          const SizedBox(height: 4),
          Text(value,
              style: TextStyle(
                  fontSize: 17, fontWeight: FontWeight.bold, color: color)),
        ],
      ),
    );
  }
}
