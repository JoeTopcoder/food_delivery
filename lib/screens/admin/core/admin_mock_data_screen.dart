import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../utils/app_theme.dart';
import '../../../utils/app_feedback_widgets.dart';
import '../../../utils/friendly_error.dart';
import '../../../config/app_constants.dart';
import '../../../providers/admin/mock_data_provider.dart';

/// Admin Test Data hygiene — see how much mock/test data exists and delete
/// mock orders (and their dependent rows) one at a time. The backend refuses
/// to delete anything not flagged as mock, so real orders are never at risk.
class AdminMockDataScreen extends ConsumerWidget {
  const AdminMockDataScreen({super.key});

  String _money(num v) =>
      '${AppConstants.currencySymbol}${v.toStringAsFixed(2)}';

  String _short(String id) =>
      id.length >= 8 ? id.substring(0, 8).toUpperCase() : id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summaryAsync = ref.watch(mockDataSummaryProvider);
    final ordersAsync = ref.watch(mockOrdersProvider);
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Test Data',
            style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              ref.invalidate(mockDataSummaryProvider);
              ref.invalidate(mockOrdersProvider);
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(mockDataSummaryProvider);
          ref.invalidate(mockOrdersProvider);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            summaryAsync.when(
              loading: () => const Center(
                  child: Padding(
                      padding: EdgeInsets.all(20),
                      child: CircularProgressIndicator())),
              error: (e, _) => Text(friendlyError(e)),
              data: (m) => Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _countTile(context, 'Orders', m['orders'] ?? 0),
                  _countTile(
                      context, 'Wallet tx', m['wallet_transactions'] ?? 0),
                  _countTile(
                      context, 'Driver earnings', m['driver_earnings'] ?? 0),
                  _countTile(context, 'Wallets', m['wallets'] ?? 0),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Text('Mock orders',
                style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: cs.onSurface)),
            const SizedBox(height: 8),
            ordersAsync.when(
              loading: () => const Center(
                  child: Padding(
                      padding: EdgeInsets.all(20),
                      child: CircularProgressIndicator())),
              error: (e, _) => Text(friendlyError(e)),
              data: (orders) => orders.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Text('No mock orders — all clean.',
                            style: TextStyle(color: cs.onSurfaceVariant)),
                      ),
                    )
                  : Column(
                      children: orders
                          .map((o) => Card(
                                margin: const EdgeInsets.only(bottom: 10),
                                child: ListTile(
                                  title: Text(o.restaurant,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w600)),
                                  subtitle: Text(
                                      '#${_short(o.orderId)} · ${o.status} · ${_money(o.total)}'),
                                  trailing: IconButton(
                                    icon: const Icon(Icons.delete_outline_rounded,
                                        color: Color(0xFFEF4444)),
                                    onPressed: () =>
                                        _confirmDelete(context, ref, o),
                                  ),
                                ),
                              ))
                          .toList(),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _countTile(BuildContext context, String label, int count) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: (MediaQuery.of(context).size.width - 44) / 2,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$count',
              style: const TextStyle(
                  fontSize: 22, fontWeight: FontWeight.w800)),
          Text(label,
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
        ],
      ),
    );
  }

  void _confirmDelete(BuildContext context, WidgetRef ref, MockOrder o) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete mock order?'),
        content: Text(
            'This permanently removes mock order #${_short(o.orderId)} '
            '(${o.restaurant}) and its items/earnings. Real orders are never '
            'affected.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFEF4444)),
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await AdminMockDataService.deleteMockOrder(o.orderId);
                ref.invalidate(mockOrdersProvider);
                ref.invalidate(mockDataSummaryProvider);
                if (context.mounted) {
                  AppSnackbar.success(context, 'Mock order deleted');
                }
              } catch (e) {
                if (context.mounted) {
                  AppSnackbar.error(context, friendlyError(e));
                }
              }
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}
