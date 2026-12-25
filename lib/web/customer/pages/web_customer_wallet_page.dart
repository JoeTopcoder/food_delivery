import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../config/app_constants.dart';
import '../../../providers/money/wallet_provider.dart';
import '../../../utils/app_feedback_widgets.dart';
import '../../../utils/friendly_error.dart';
import 'web_customer_cards_page.dart';

class WebCustomerWalletPage extends ConsumerWidget {
  const WebCustomerWalletPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final walletAsync = ref.watch(walletBalanceStreamProvider);
    final txAsync = ref.watch(walletTransactionsStreamProvider);
    final isMobile = MediaQuery.of(context).size.width < 600;
    final pad = isMobile ? 16.0 : 32.0;

    return SingleChildScrollView(
      padding: EdgeInsets.all(pad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('My Wallet', style: TextStyle(fontSize: isMobile ? 22 : 26, fontWeight: FontWeight.w800, color: const Color(0xFF1E293B))),
          const Text('Manage your wallet balance and transactions', style: TextStyle(color: Color(0xFF64748B), fontSize: 14)),
          const SizedBox(height: 20),

          // Balance cards — row on wide screens, stacked on phones.
          walletAsync.when(
            loading: () => const SizedBox(height: 120, child: AppLoadingIndicator()),
            error: (e, _) => AppErrorState(message: friendlyError(e)),
            data: (wallet) {
              final cards = [
                _BalanceCard(
                  label: 'Available Balance',
                  amount: wallet?.balance ?? 0,
                  color: const Color(0xFF155EEF),
                  icon: Icons.account_balance_wallet_rounded,
                ),
                _BalanceCard(
                  label: 'Cashback Balance',
                  amount: wallet?.cashbackBalance ?? 0,
                  color: const Color(0xFF10B981),
                  icon: Icons.redeem_rounded,
                ),
                _BalanceCard(
                  label: 'Outstanding Debt',
                  amount: wallet?.debtBalance ?? 0,
                  color: const Color(0xFFEF4444),
                  icon: Icons.warning_amber_rounded,
                ),
              ];
              if (isMobile) {
                return Column(
                  children: [
                    for (var i = 0; i < cards.length; i++) ...[
                      if (i > 0) const SizedBox(height: 12),
                      cards[i],
                    ],
                  ],
                );
              }
              return Row(children: [
                Expanded(child: cards[0]),
                const SizedBox(width: 16),
                Expanded(child: cards[1]),
                const SizedBox(width: 16),
                Expanded(child: cards[2]),
              ]);
            },
          ),
          const SizedBox(height: 24),

          // Saved cards + Add Card (same flow as mobile Payment & Wallet)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 8, offset: const Offset(0, 2))],
            ),
            child: const WebSavedCardsSection(),
          ),
          const SizedBox(height: 24),

          // Transaction history
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 8, offset: const Offset(0, 2))],
            ),
            child: Column(children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                decoration: const BoxDecoration(
                  color: Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.only(topLeft: Radius.circular(16), topRight: Radius.circular(16)),
                ),
                child: const Row(children: [
                  Text('Transaction History', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFF1E293B))),
                ]),
              ),
              const Divider(height: 1, color: Color(0xFFE2E8F0)),
              txAsync.when(
                loading: () => const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(strokeWidth: 2))),
                error: (e, _) => Padding(padding: const EdgeInsets.all(24), child: AppErrorState(message: friendlyError(e))),
                data: (txs) {
                  if (txs.isEmpty) {
                    return const Padding(padding: EdgeInsets.all(40), child: Center(child: Text('No transactions yet', style: TextStyle(color: Color(0xFF94A3B8)))));
                  }
                  return ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: txs.length,
                    separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFFE2E8F0)),
                    itemBuilder: (_, i) {
                      final tx = txs[i];
                      final isCredit = tx.amount > 0;
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                        child: Row(children: [
                          Container(
                            width: 40, height: 40,
                            decoration: BoxDecoration(
                              color: isCredit ? const Color(0xFF10B981).withValues(alpha: 0.1) : const Color(0xFFEF4444).withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              isCredit ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
                              color: isCredit ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(tx.description ?? (isCredit ? 'Credit' : 'Debit'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF1E293B))),
                            Text(_formatDate(tx.createdAt), style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
                          ])),
                          Text(
                            '${isCredit ? "+" : ""}${AppConstants.currencySymbol}${tx.amount.toStringAsFixed(2)}',
                            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: isCredit ? const Color(0xFF10B981) : const Color(0xFFEF4444)),
                          ),
                        ]),
                      );
                    },
                  );
                },
              ),
            ]),
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime dt) {
    final months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year}';
  }
}

class _BalanceCard extends StatelessWidget {
  final String label;
  final double amount;
  final Color color;
  final IconData icon;

  const _BalanceCard({required this.label, required this.amount, required this.color, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 8)],
      ),
      child: Row(children: [
        Container(
          width: 48, height: 48,
          decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, color: color, size: 24),
        ),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
          const SizedBox(height: 4),
          Text('${AppConstants.currencySymbol}${amount.toStringAsFixed(2)}',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: color)),
        ])),
      ]),
    );
  }
}
