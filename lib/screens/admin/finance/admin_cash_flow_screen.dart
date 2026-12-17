import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../utils/app_theme.dart';
import '../../../utils/friendly_error.dart';
import '../../../config/app_constants.dart';
import '../../../providers/admin/admin_provider.dart';

/// Cash Flow: money in vs money out over time, with revenue and profit.
/// Backed by the `admin_cash_flow` RPC (reconciles with the Financials screen).
class AdminCashFlowScreen extends ConsumerStatefulWidget {
  const AdminCashFlowScreen({super.key});

  @override
  ConsumerState<AdminCashFlowScreen> createState() =>
      _AdminCashFlowScreenState();
}

class _AdminCashFlowScreenState extends ConsumerState<AdminCashFlowScreen> {
  String _gran = 'day';

  CashFlowArgs get _args {
    final now = DateTime.now();
    final to = DateTime(now.year, now.month, now.day).add(const Duration(days: 1));
    final DateTime from;
    switch (_gran) {
      case 'month':
        from = DateTime(now.year, now.month - 11, 1);
        break;
      case 'week':
        from = to.subtract(const Duration(days: 7 * 12));
        break;
      default: // day
        from = to.subtract(const Duration(days: 30));
    }
    return (from: from, to: to, gran: _gran);
  }

  String get _sym => AppConstants.currencySymbol;

  String _money(num v) {
    final neg = v < 0;
    final s = v.abs().toStringAsFixed(0);
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
      b.write(s[i]);
    }
    return '${neg ? '-' : ''}$_sym${b.toString()}';
  }

  num _n(dynamic v) => (v as num?) ?? 0;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(cashFlowProvider(_args));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cash Flow',
            style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: AppTheme.primaryColor,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: RefreshIndicator(
        color: AppTheme.primaryColor,
        onRefresh: () async => ref.invalidate(cashFlowProvider(_args)),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            _granToggle(),
            const SizedBox(height: 16),
            async.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 60),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Center(child: Text(friendlyError(e))),
              ),
              data: (d) {
                if (d.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 60),
                    child: Center(child: Text('No cash-flow data.')),
                  );
                }
                final totals =
                    (d['totals'] as Map?)?.cast<String, dynamic>() ?? const {};
                final buckets = (d['buckets'] as List?) ?? const [];
                return Column(
                  children: [
                    _summary(totals),
                    const SizedBox(height: 16),
                    _chartCard(buckets),
                    const SizedBox(height: 16),
                    _breakdownCard(totals),
                    const SizedBox(height: 16),
                    _paymentSplitCard(totals),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _granToggle() {
    const opts = [('day', 'Daily'), ('week', 'Weekly'), ('month', 'Monthly')];
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: opts.map((o) {
          final sel = _gran == o.$1;
          return Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _gran = o.$1),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: sel ? AppTheme.primaryColor : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  o.$2,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: sel
                        ? Colors.white
                        : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _summary(Map<String, dynamic> t) {
    final revenue = _n(t['revenue']);
    final profit = _n(t['profit']);
    final orders = _n(t['order_count']);
    final margin = revenue > 0 ? (profit / revenue * 100) : 0;
    return Row(
      children: [
        Expanded(
            child: _tile('Revenue', _money(revenue), const Color(0xFF0EA5E9),
                Icons.trending_up_rounded)),
        const SizedBox(width: 10),
        Expanded(
            child: _tile(
                'Profit',
                _money(profit),
                profit >= 0 ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                Icons.savings_rounded,
                sub: '${margin.toStringAsFixed(1)}% margin')),
        const SizedBox(width: 10),
        Expanded(
            child: _tile('Orders', orders.toStringAsFixed(0),
                const Color(0xFF6366F1), Icons.receipt_long_rounded)),
      ],
    );
  }

  Widget _tile(String label, String value, Color color, IconData icon,
      {String? sub}) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value,
                style: TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w800, color: color)),
          ),
          const SizedBox(height: 2),
          Text(label,
              style: const TextStyle(fontSize: 11, color: Color(0xFF9CA3AF))),
          if (sub != null)
            Text(sub,
                style: const TextStyle(fontSize: 10, color: Color(0xFF9CA3AF))),
        ],
      ),
    );
  }

  /// Simple bar chart of net cash per bucket (green positive, red negative).
  Widget _chartCard(List buckets) {
    if (buckets.isEmpty) return const SizedBox.shrink();
    final nets = buckets.map((b) => _n((b as Map)['net']).toDouble()).toList();
    final maxAbs =
        nets.fold<double>(1, (m, v) => v.abs() > m ? v.abs() : m);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Net cash per period',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          const SizedBox(height: 12),
          SizedBox(
            height: 120,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: buckets.map((b) {
                final v = _n((b as Map)['net']).toDouble();
                final frac = (v.abs() / maxAbs).clamp(0.0, 1.0);
                final pos = v >= 0;
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 1),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: pos
                                ? FractionallySizedBox(
                                    heightFactor: frac,
                                    child: _bar(const Color(0xFF10B981)))
                                : const SizedBox.shrink(),
                          ),
                        ),
                        Container(
                            height: 1,
                            color: Theme.of(context).colorScheme.outlineVariant),
                        Expanded(
                          child: Align(
                            alignment: Alignment.topCenter,
                            child: !pos
                                ? FractionallySizedBox(
                                    heightFactor: frac,
                                    child: _bar(const Color(0xFFEF4444)))
                                : const SizedBox.shrink(),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 4),
          Text('${buckets.length} periods · green = profit, red = loss',
              style: const TextStyle(fontSize: 10, color: Color(0xFF9CA3AF))),
        ],
      ),
    );
  }

  Widget _bar(Color c) => Container(
        decoration: BoxDecoration(
          color: c,
          borderRadius: BorderRadius.circular(2),
        ),
      );

  Widget _breakdownCard(Map<String, dynamic> t) {
    return _card('Where the money goes', [
      _row('Cash in (sales)', _money(_n(t['cash_in'])),
          color: const Color(0xFF10B981), bold: true),
      const SizedBox(height: 8),
      _row('Restaurant cost', '- ${_money(_n(t['restaurant_cost']))}'),
      _row('Driver pay', '- ${_money(_n(t['driver_pay']))}'),
      _row('Stripe fees', '- ${_money(_n(t['stripe_fee']))}'),
      const Divider(height: 18),
      _row('Cash out', _money(_n(t['cash_out'])),
          color: const Color(0xFFEF4444), bold: true),
      const Divider(height: 18),
      _row('Net cash (profit)', _money(_n(t['net'])),
          color: _n(t['net']) >= 0
              ? const Color(0xFF10B981)
              : const Color(0xFFEF4444),
          bold: true),
      const SizedBox(height: 12),
      // Wallet credits are a liability, not bank cash — shown separately.
      _row('Refunds & cashback (wallet credit)', _money(_n(t['refunds'])),
          muted: true),
      _row('Wallet top-ups (customer credit)', _money(_n(t['topups'])),
          muted: true),
    ]);
  }

  Widget _paymentSplitCard(Map<String, dynamic> t) {
    final card = _n(t['card_pay_in']);
    final cash = _n(t['cash_pay_in']);
    final wallet = _n(t['wallet_pay_in']);
    final total = (card + cash + wallet);
    String pct(num v) =>
        total > 0 ? '${(v / total * 100).toStringAsFixed(0)}%' : '0%';
    return _card('How customers paid', [
      _row('Card', '${_money(card)}  ·  ${pct(card)}'),
      _row('Cash', '${_money(cash)}  ·  ${pct(cash)}'),
      _row('Wallet', '${_money(wallet)}  ·  ${pct(wallet)}'),
    ]);
  }

  Widget _card(String title, List<Widget> children) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }

  Widget _row(String label, String value,
      {Color? color, bool bold = false, bool muted = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(label,
                style: TextStyle(
                    fontSize: muted ? 11.5 : 13,
                    color: muted
                        ? const Color(0xFF9CA3AF)
                        : Theme.of(context).colorScheme.onSurfaceVariant)),
          ),
          Text(value,
              style: TextStyle(
                  fontSize: muted ? 11.5 : 13,
                  fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                  color: color ??
                      (muted
                          ? const Color(0xFF9CA3AF)
                          : Theme.of(context).colorScheme.onSurface))),
        ],
      ),
    );
  }
}
