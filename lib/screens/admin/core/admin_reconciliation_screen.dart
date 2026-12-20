import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../utils/app_theme.dart';
import '../../../utils/friendly_error.dart';
import '../../../config/app_constants.dart';
import '../../../providers/admin/reconciliation_provider.dart';

/// Admin Reconciliation board — money-integrity checks in one place:
/// wallet balance vs ledger, drivers the platform owes (negative float), and
/// delivered orders whose driver payout was never recorded. Read-only.
class AdminReconciliationScreen extends ConsumerWidget {
  const AdminReconciliationScreen({super.key});

  String _money(num v) =>
      '${AppConstants.currencySymbol}${v.toStringAsFixed(2)}';

  String _short(String? id) =>
      (id != null && id.length >= 8) ? id.substring(0, 8).toUpperCase() : (id ?? '—');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(reconciliationProvider);
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Reconciliation',
            style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.invalidate(reconciliationProvider),
          ),
        ],
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(friendlyError(e))),
        data: (s) => RefreshIndicator(
          onRefresh: () async => ref.invalidate(reconciliationProvider),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: (s.totalIssues == 0
                          ? const Color(0xFF16A34A)
                          : const Color(0xFFF59E0B))
                      .withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.totalIssues == 0
                          ? 'Books look consistent'
                          : '${s.totalIssues} item(s) to review',
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Platform owes drivers (negative float): ${_money(s.totalOwedToDrivers)}',
                      style: TextStyle(
                          fontSize: 12, color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              _section(
                context,
                title: 'Wallet vs ledger',
                subtitle: 'Balance doesn\'t match ledger sum (advisory)',
                color: const Color(0xFFF59E0B),
                items: s.walletMismatches,
                builder: (w) => ListTile(
                  dense: true,
                  title: Text(w['name']?.toString() ?? '—',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(
                      'Balance ${_money((w['balance'] as num?) ?? 0)} · Ledger ${_money((w['ledger_sum'] as num?) ?? 0)}'),
                  trailing: Text(
                    _money((w['diff'] as num?) ?? 0),
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, color: Color(0xFFF59E0B)),
                  ),
                ),
              ),
              _section(
                context,
                title: 'Platform owes driver',
                subtitle: 'Negative cash float',
                color: const Color(0xFFEF4444),
                items: s.negativeFloats,
                builder: (d) => ListTile(
                  dense: true,
                  title: Text(d['name']?.toString() ?? 'Driver',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(d['phone']?.toString() ?? '—'),
                  trailing: Text(
                    _money(((d['cash_float'] as num?) ?? 0).abs()),
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, color: Color(0xFFEF4444)),
                  ),
                ),
              ),
              _section(
                context,
                title: 'Unpaid deliveries',
                subtitle: 'Delivered but no payout recorded',
                color: const Color(0xFF8B5CF6),
                items: s.unpaidDeliveries,
                builder: (o) => ListTile(
                  dense: true,
                  title: Text(o['restaurant']?.toString() ?? '—',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(
                      '#${_short(o['order_id']?.toString())} · ${(o['has_ledger'] == true) ? 'zero payout' : 'no ledger row'}'),
                  trailing: Text(_money((o['total'] as num?) ?? 0),
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _section(
    BuildContext context, {
    required String title,
    required String subtitle,
    required Color color,
    required List<Map<String, dynamic>> items,
    required Widget Function(Map<String, dynamic>) builder,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                            color: cs.onSurface)),
                    Text(subtitle,
                        style: TextStyle(
                            fontSize: 11, color: cs.onSurfaceVariant)),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text('${items.length}',
                    style: TextStyle(
                        color: color,
                        fontWeight: FontWeight.w800,
                        fontSize: 13)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('None',
                  style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
            )
          else
            Card(
              margin: EdgeInsets.zero,
              child: Column(children: items.map(builder).toList()),
            ),
        ],
      ),
    );
  }
}
