import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../config/app_constants.dart';
import '../../../providers/admin/admin_provider.dart';
import '../../../utils/friendly_error.dart';

/// Super-admin "Top Customers" — the top 25 customers ranked by total spend
/// (delivered/completed orders), via the admin_top_customers RPC.
final _topCustomersProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final res =
      await Supabase.instance.client.rpc('admin_top_customers', params: {'p_limit': 25});
  return (res as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
});

class AdminTopCustomersScreen extends ConsumerWidget {
  const AdminTopCustomersScreen({super.key});

  String get _sym => AppConstants.currencySymbol;

  String _money(num? v) {
    final n = (v ?? 0).toDouble();
    final neg = n < 0;
    final cents = (n.abs() * 100).round();
    final whole = (cents ~/ 100).toString();
    final frac = (cents % 100).toString().padLeft(2, '0');
    final b = StringBuffer();
    for (var i = 0; i < whole.length; i++) {
      if (i > 0 && (whole.length - i) % 3 == 0) b.write(',');
      b.write(whole[i]);
    }
    return '${neg ? '-' : ''}$_sym${b.toString()}.$frac';
  }

  String _date(dynamic iso) {
    final dt = DateTime.tryParse(iso?.toString() ?? '')?.toLocal();
    if (dt == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(dt.day)}/${two(dt.month)}/${dt.year}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isSuper = ref.watch(adminIsSuperAdminProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Top Customers')),
      body: isSuper.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) =>
            const Center(child: Text('Could not verify access.')),
        data: (ok) => ok ? _body(context, ref) : _denied(),
      ),
    );
  }

  Widget _denied() => const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text('Super-admin access is required to view top customers.',
              textAlign: TextAlign.center),
        ),
      );

  Widget _body(BuildContext context, WidgetRef ref) {
    final async = ref.watch(_topCustomersProvider);
    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(_topCustomersProvider),
      child: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, __) => ListView(children: [
          const SizedBox(height: 120),
          Center(child: Text(friendlyError(e), textAlign: TextAlign.center)),
        ]),
        data: (rows) {
          if (rows.isEmpty) {
            return ListView(children: const [
              SizedBox(height: 120),
              Center(child: Text('No customer orders yet.')),
            ]);
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
            itemCount: rows.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, i) => _tile(context, i + 1, rows[i]),
          );
        },
      ),
    );
  }

  Widget _tile(BuildContext context, int rank, Map<String, dynamic> r) {
    final scheme = Theme.of(context).colorScheme;
    final name = (r['name'] ?? r['email'] ?? 'Customer').toString();
    final email = (r['email'] ?? '').toString();
    final orders = (r['orders_count'] as num?)?.toInt() ?? 0;
    final spent = r['total_spent'] as num?;
    final last = _date(r['last_order']);
    final isTop3 = rank <= 3;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: (isTop3 ? const Color(0xFFFF6B00) : scheme.primary)
                  .withValues(alpha: isTop3 ? 0.15 : 0.10),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Text('$rank',
                style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color:
                        isTop3 ? const Color(0xFFFF6B00) : scheme.primary)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 14.5)),
                if (email.isNotEmpty)
                  Text(email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 11.5, color: scheme.onSurfaceVariant)),
                const SizedBox(height: 2),
                Text(
                    '$orders order${orders == 1 ? '' : 's'}'
                    '${last.isNotEmpty ? '  ·  last $last' : ''}',
                    style: TextStyle(
                        fontSize: 11.5, color: scheme.onSurfaceVariant)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(_money(spent),
              style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  color: Color(0xFF16A34A))),
        ],
      ),
    );
  }
}
