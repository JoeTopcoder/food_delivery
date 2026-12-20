import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../utils/app_theme.dart';
import '../../../utils/friendly_error.dart';
import '../../../config/app_constants.dart';
import '../../../providers/admin/stuck_operations_provider.dart';

/// Admin "Stuck Operations" monitor — one screen that answers "is anything
/// stuck right now?": ready orders with no driver, orders the restaurant
/// hasn't accepted, card payments that never completed, and idle online
/// drivers. Read-only; pull to refresh.
class AdminStuckOperationsScreen extends ConsumerWidget {
  const AdminStuckOperationsScreen({super.key});

  String _money(num v) =>
      '${AppConstants.currencySymbol}${v.toStringAsFixed(2)}';

  String _short(String? id) =>
      (id != null && id.length >= 8) ? id.substring(0, 8).toUpperCase() : (id ?? '—');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(stuckOperationsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Stuck Operations',
            style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.invalidate(stuckOperationsProvider),
          ),
        ],
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(friendlyError(e))),
        data: (s) => RefreshIndicator(
          onRefresh: () async => ref.invalidate(stuckOperationsProvider),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              _banner(context, s),
              const SizedBox(height: 16),
              _section(
                context,
                title: 'Ready — no driver',
                subtitle: 'Marked ready but unclaimed',
                color: const Color(0xFFEF4444),
                icon: Icons.delivery_dining_rounded,
                items: s.readyUnassigned,
                builder: (o) => _orderTile(
                  context,
                  title: o['restaurant']?.toString() ?? '—',
                  orderId: o['order_id']?.toString(),
                  trailing: '${o['minutes'] ?? 0} min',
                  sub: 'Fee ${_money((o['delivery_fee'] as num?) ?? 0)}',
                ),
              ),
              _section(
                context,
                title: 'Awaiting restaurant',
                subtitle: 'Pending — not yet accepted',
                color: const Color(0xFFF59E0B),
                icon: Icons.storefront_rounded,
                items: s.pendingUnaccepted,
                builder: (o) => _orderTile(
                  context,
                  title: o['restaurant']?.toString() ?? '—',
                  orderId: o['order_id']?.toString(),
                  trailing: '${o['minutes'] ?? 0} min',
                  sub: 'Total ${_money((o['total'] as num?) ?? 0)}',
                ),
              ),
              _section(
                context,
                title: 'Payment not completed',
                subtitle: 'Card/Stripe orders still unpaid',
                color: const Color(0xFF8B5CF6),
                icon: Icons.credit_card_off_rounded,
                items: s.failedPayments,
                builder: (o) => _orderTile(
                  context,
                  title: o['restaurant']?.toString() ?? '—',
                  orderId: o['order_id']?.toString(),
                  trailing: '${o['minutes'] ?? 0} min',
                  sub:
                      '${o['payment_method'] ?? '—'} · ${o['payment_status'] ?? '—'} · ${_money((o['total'] as num?) ?? 0)}',
                ),
              ),
              _section(
                context,
                title: 'Idle online drivers',
                subtitle: 'Available but no active order',
                color: const Color(0xFF3B82F6),
                icon: Icons.person_pin_circle_rounded,
                items: s.idleDrivers,
                builder: (d) => ListTile(
                  dense: true,
                  leading: const Icon(Icons.two_wheeler_rounded, size: 20),
                  title: Text(d['name']?.toString() ?? 'Driver',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(d['phone']?.toString() ?? '—'),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () =>
                    Navigator.of(context).pushNamed('/admin-orders'),
                icon: const Icon(Icons.receipt_long_rounded),
                label: const Text('Open all orders'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _banner(BuildContext context, StuckOps s) {
    final ok = s.totalIssues == 0;
    final color = ok ? const Color(0xFF16A34A) : const Color(0xFFEF4444);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(ok ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
              color: color, size: 32),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ok ? 'All clear' : '${s.totalIssues} issue(s) need attention',
                  style: TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w800, color: color),
                ),
                const SizedBox(height: 2),
                Text(
                  ok
                      ? 'No stuck orders or payments right now.'
                      : 'Ready ${s.readyUnassigned.length} · Pending ${s.pendingUnaccepted.length} · Pay ${s.failedPayments.length} · Idle ${s.idleDrivers.length}',
                  style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _section(
    BuildContext context, {
    required String title,
    required String subtitle,
    required Color color,
    required IconData icon,
    required List<Map<String, dynamic>> items,
    required Widget Function(Map<String, dynamic>) builder,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                            color: Theme.of(context).colorScheme.onSurface)),
                    Text(subtitle,
                        style: TextStyle(
                            fontSize: 11,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant)),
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
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 13)),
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

  Widget _orderTile(
    BuildContext context, {
    required String title,
    required String? orderId,
    required String trailing,
    required String sub,
  }) {
    return ListTile(
      dense: true,
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text('#${_short(orderId)} · $sub'),
      trailing: Text(trailing,
          style: const TextStyle(
              fontWeight: FontWeight.w800, color: Color(0xFFEF4444))),
    );
  }
}
