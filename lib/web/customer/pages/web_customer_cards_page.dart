import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../config/app_constants.dart';
import '../../../models/money/saved_card_model.dart';
import '../../../providers/auth_user/auth_provider.dart';
import '../../../providers/money/payment_provider.dart';
import '../../../utils/app_feedback_widgets.dart';
import '../../../utils/friendly_error.dart';
// Web-only Stripe.js card field; stub keeps the mobile build compiling.
import 'stripe_web_card_stub.dart'
    if (dart.library.html) 'stripe_web_card.dart' as stripe_web;

/// Web card management — mirrors the mobile app's add-card + verification flow.
///
/// Add card runs the SAME server flow as mobile:
///   createVerificationCharge → Stripe.confirmSetupIntent → completeVerificationCharge
///   → savePendingCard. A small refundable amount is charged; the customer then
///   confirms that exact amount here to verify the card (verifyPendingCard).
///
/// The only platform difference from mobile is the Stripe widget: web uses
/// [CardField] (flutter_stripe_web) instead of CardFormField. All service calls
/// and edge functions are identical.
class WebCustomerCardsPage extends ConsumerWidget {
  const WebCustomerCardsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return const SingleChildScrollView(
      padding: EdgeInsets.all(32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Payment Cards', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: Color(0xFF1E293B))),
          Text('Add and verify the cards you pay with', style: TextStyle(color: Color(0xFF64748B), fontSize: 14)),
          SizedBox(height: 24),
          WebSavedCardsSection(),
        ],
      ),
    );
  }
}

/// Reusable "Saved Cards" block — header + Add Card + verified/pending list.
/// Used on the standalone Payment Cards page AND embedded in the Wallet screen
/// (the mobile app shows cards inside the Payment & Wallet screen).
class WebSavedCardsSection extends ConsumerWidget {
  const WebSavedCardsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userId = ref.watch(currentUserIdProvider);
    if (userId == null) return const SizedBox.shrink();
    final cardsAsync = ref.watch(savedCardsProvider(userId));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Container(
            width: 40, height: 40,
            decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(10)),
            child: const Icon(Icons.credit_card_rounded, color: Color(0xFF475569), size: 20),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Text('Saved Cards', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF1E293B))),
          ),
          OutlinedButton.icon(
            onPressed: () => _openAddCard(context, ref, userId),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Add Card'),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFF155EEF),
              side: const BorderSide(color: Color(0xFF155EEF)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ]),
        const SizedBox(height: 16),
        cardsAsync.when(
          loading: () => const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(strokeWidth: 2))),
          error: (e, _) => AppErrorState(message: friendlyError(e), onRetry: () => ref.invalidate(savedCardsProvider(userId))),
          data: (cards) {
            if (cards.isEmpty) {
              return _EmptyState(onAdd: () => _openAddCard(context, ref, userId));
            }
            return ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: cards.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (_, i) => _CardTile(
                card: cards[i],
                onVerify: () => _openVerify(context, ref, userId, cards[i]),
                onSetDefault: () => _setDefault(context, ref, userId, cards[i]),
                onDelete: () => _delete(context, ref, userId, cards[i]),
              ),
            );
          },
        ),
      ],
    );
  }

  void _openAddCard(BuildContext context, WidgetRef ref, String userId) {
    showDialog(context: context, builder: (_) => _AddCardDialog(userId: userId));
  }

  void _openVerify(BuildContext context, WidgetRef ref, String userId, SavedCard card) {
    showDialog(context: context, builder: (_) => _VerifyCardDialog(userId: userId, card: card));
  }

  Future<void> _setDefault(BuildContext context, WidgetRef ref, String userId, SavedCard card) async {
    try {
      await ref.read(paymentServiceProvider).setDefaultCard(userId, card.id);
      ref.invalidate(savedCardsProvider(userId));
      if (context.mounted) AppSnackbar.success(context, 'Default card updated');
    } catch (e) {
      if (context.mounted) AppSnackbar.error(context, friendlyError(e));
    }
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, String userId, SavedCard card) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Remove Card'),
        content: Text('Remove the ${card.displayBrand} card ending in ${card.lastFour}?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444), foregroundColor: Colors.white),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ref.read(paymentServiceProvider).deleteSavedCard(card.id);
      ref.invalidate(savedCardsProvider(userId));
      if (context.mounted) AppSnackbar.success(context, 'Card removed');
    } catch (e) {
      if (context.mounted) AppSnackbar.error(context, friendlyError(e));
    }
  }
}

// ── Card tile ──────────────────────────────────────────────────────────────

class _CardTile extends StatelessWidget {
  final SavedCard card;
  final VoidCallback onVerify;
  final VoidCallback onSetDefault;
  final VoidCallback onDelete;
  const _CardTile({required this.card, required this.onVerify, required this.onSetDefault, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final (statusLabel, statusColor) = switch (card.status) {
      'verified' => ('Verified', const Color(0xFF10B981)),
      'pending'  => ('Pending verification', const Color(0xFFF59E0B)),
      'failed'   => ('Verification failed', const Color(0xFFEF4444)),
      _          => (card.status, const Color(0xFF94A3B8)),
    };
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Row(children: [
        Container(
          width: 46, height: 46,
          decoration: BoxDecoration(color: const Color(0xFF635BFF).withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
          child: const Icon(Icons.credit_card_rounded, color: Color(0xFF635BFF)),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text('${card.displayBrand} •••• ${card.lastFour}',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xFF1E293B))),
              if (card.isDefault) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: const Color(0xFF635BFF).withValues(alpha: 0.1), borderRadius: BorderRadius.circular(6)),
                  child: const Text('Default', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Color(0xFF635BFF))),
                ),
              ],
            ]),
            const SizedBox(height: 4),
            Row(children: [
              Container(width: 8, height: 8, decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle)),
              const SizedBox(width: 6),
              Text(statusLabel, style: TextStyle(fontSize: 12, color: statusColor, fontWeight: FontWeight.w600)),
              if (card.isPending && card.verificationAttempts > 0) ...[
                const SizedBox(width: 8),
                Text('(${card.verificationAttempts}/3 attempts)', style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8))),
              ],
            ]),
          ]),
        ),
        if (card.isPending)
          ElevatedButton(
            onPressed: onVerify,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFF59E0B),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Verify'),
          ),
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert_rounded, color: Color(0xFF94A3B8)),
          onSelected: (v) {
            if (v == 'default') onSetDefault();
            if (v == 'delete') onDelete();
          },
          itemBuilder: (_) => [
            if (card.isVerified && !card.isDefault)
              const PopupMenuItem(value: 'default', child: Text('Set as default')),
            const PopupMenuItem(value: 'delete', child: Text('Remove card', style: TextStyle(color: Color(0xFFEF4444)))),
          ],
        ),
      ]),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final VoidCallback onAdd;
  const _EmptyState({required this.onAdd});
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.credit_card_off_rounded, size: 56, color: Color(0xFFE2E8F0)),
        const SizedBox(height: 12),
        const Text('No cards yet', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Color(0xFF94A3B8))),
        const SizedBox(height: 4),
        const Text('Add a card to pay faster at checkout', style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 13)),
        const SizedBox(height: 16),
        ElevatedButton.icon(
          onPressed: onAdd,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: const Text('Add Card'),
          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF635BFF), foregroundColor: Colors.white),
        ),
      ]),
    );
  }
}

// ── Add card dialog (Stripe verification flow — same as mobile) ──────────────

class _AddCardDialog extends ConsumerStatefulWidget {
  final String userId;
  const _AddCardDialog({required this.userId});
  @override
  ConsumerState<_AddCardDialog> createState() => _AddCardDialogState();
}

class _AddCardDialogState extends ConsumerState<_AddCardDialog> {
  final _nameCtrl = TextEditingController();
  bool _stripeReady = false;
  bool _saving = false;
  bool _cardComplete = false;

  @override
  void initState() {
    super.initState();
    stripe_web.initStripeWeb(AppConstants.stripePublishableKey);
    _stripeReady = true;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_cardComplete) return;
    setState(() => _saving = true);
    try {
      final authUser = Supabase.instance.client.auth.currentUser;
      final email = authUser?.email ?? '';
      final metaName = authUser?.userMetadata?['name'] as String? ?? 'Customer';
      final cardholderName = _nameCtrl.text.trim().isNotEmpty ? _nameCtrl.text.trim() : metaName;
      final phone = authUser?.phone ?? '';

      final paymentService = ref.read(paymentServiceProvider);

      // 1. Server creates the verification SetupIntent (+ small refundable charge).
      final setup = await paymentService.createVerificationCharge(
        customerEmail: email,
        customerName: metaName,
        cardholderName: cardholderName,
        phone: phone.isNotEmpty ? phone : null,
      );
      final clientSecret = (setup['clientSecret'] ?? setup['client_secret']) as String?;
      final setupIntentId = (setup['setupIntentId'] ?? setup['setup_intent_id']) as String?;
      if (clientSecret == null || clientSecret.isEmpty || setupIntentId == null) {
        throw Exception('Unable to start card verification.');
      }

      // 2. Confirm the SetupIntent with the entered card (Stripe.js on web).
      await stripe_web.confirmCardSetupWeb(
        clientSecret: clientSecret,
        name: cardholderName,
        email: email.isNotEmpty ? email : null,
        phone: phone.isNotEmpty ? phone : null,
      );

      // 3. Complete the verification server-side and read back the card details.
      final result = await paymentService.completeVerificationCharge(
        setupIntentId: setupIntentId,
        cardholderName: cardholderName,
        email: email.isNotEmpty ? email : null,
        phone: phone.isNotEmpty ? phone : null,
      );
      final verificationId = (result['verificationId'] ?? result['verification_id']) as String?;
      final paymentMethodId = (result['paymentMethodId'] ?? result['payment_method_id']) as String?;
      final cardBrand = (result['cardBrand'] ?? result['card_brand']) as String? ?? 'card';
      final lastFour = (result['lastFour'] ?? result['last_four']) as String? ?? '****';
      final customerId = (result['stripeCustomerId'] ?? result['customerId']) as String?;
      if (verificationId == null || verificationId.isEmpty) {
        throw Exception('Unable to verify card setup.');
      }

      // 4. Save the card as pending (customer confirms the amount to verify).
      final saved = await paymentService.savePendingCard(
        userId: widget.userId,
        cardBrand: cardBrand,
        lastFour: lastFour,
        cardholderName: cardholderName,
        email: email,
        phone: phone,
        verificationId: verificationId,
        expiresAt: DateTime.now().toUtc().add(const Duration(hours: 24)),
        stripePaymentMethodId: paymentMethodId,
        stripeCustomerId: customerId,
      );
      if (saved == null) throw Exception('Failed to save card.');

      ref.invalidate(savedCardsProvider(widget.userId));
      if (!mounted) return;
      Navigator.pop(context);
      AppSnackbar.success(context,
          'Card added. A small refundable amount was charged — tap Verify and enter that exact amount to activate the card.');
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: SizedBox(
        width: 440,
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                width: 40, height: 40,
                decoration: BoxDecoration(color: const Color(0xFF635BFF).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                child: const Icon(Icons.credit_card_rounded, color: Color(0xFF635BFF), size: 20),
              ),
              const SizedBox(width: 12),
              const Expanded(child: Text('Add Payment Card', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: Color(0xFF1E293B)))),
              IconButton(icon: const Icon(Icons.close), onPressed: _saving ? null : () => Navigator.pop(context)),
            ]),
            const SizedBox(height: 16),
            TextField(
              controller: _nameCtrl,
              decoration: InputDecoration(
                labelText: 'Cardholder Name',
                prefixIcon: const Icon(Icons.person_outline_rounded, size: 20),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
            const SizedBox(height: 14),
            if (_stripeReady)
              Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  border: Border.all(color: const Color(0xFFDDDDDD)),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: stripe_web.stripeCardField(
                  onChange: (complete) {
                    if (mounted) setState(() => _cardComplete = complete);
                  },
                ),
              )
            else
              const SizedBox(height: 54, child: Center(child: CircularProgressIndicator(strokeWidth: 2))),
            const SizedBox(height: 10),
            const Row(children: [
              Icon(Icons.lock_rounded, size: 12, color: Color(0xFF10B981)),
              SizedBox(width: 5),
              Expanded(child: Text('Secured by Stripe · A small verification charge will be refunded',
                  style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8)))),
            ]),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: (_cardComplete && !_saving) ? _save : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF635BFF),
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: const Color(0xFFCBD5E1),
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: _saving
                    ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                    : const Text('Save Card', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

// ── Verify card dialog (enter the charged amount — same as mobile) ───────────

class _VerifyCardDialog extends ConsumerStatefulWidget {
  final String userId;
  final SavedCard card;
  const _VerifyCardDialog({required this.userId, required this.card});
  @override
  ConsumerState<_VerifyCardDialog> createState() => _VerifyCardDialogState();
}

class _VerifyCardDialogState extends ConsumerState<_VerifyCardDialog> {
  final _amountCtrl = TextEditingController();
  bool _checking = false;

  @override
  void dispose() {
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final amount = double.tryParse(_amountCtrl.text.trim().replaceAll(RegExp(r'[^0-9.]'), ''));
    if (amount == null || amount <= 0) {
      AppSnackbar.error(context, 'Enter the exact amount charged to your card');
      return;
    }
    setState(() => _checking = true);
    try {
      final ok = await ref.read(paymentServiceProvider).verifyPendingCard(widget.card.id, amount);
      ref.invalidate(savedCardsProvider(widget.userId));
      if (!mounted) return;
      if (ok) {
        Navigator.pop(context);
        AppSnackbar.success(context, 'Card verified — you can now pay with it at checkout.');
      } else {
        setState(() => _checking = false);
        AppSnackbar.error(context, 'That amount did not match. Check your card statement and try again.');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _checking = false);
        AppSnackbar.error(context, friendlyError(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: SizedBox(
        width: 420,
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Expanded(child: Text('Verify Card', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: Color(0xFF1E293B)))),
              IconButton(icon: const Icon(Icons.close), onPressed: _checking ? null : () => Navigator.pop(context)),
            ]),
            const SizedBox(height: 6),
            Text('We charged a small refundable amount to your ${widget.card.displayBrand} card ending in ${widget.card.lastFour}. '
                'Check your card statement and enter that exact amount below.',
                style: const TextStyle(fontSize: 13, color: Color(0xFF64748B), height: 1.5)),
            const SizedBox(height: 18),
            TextField(
              controller: _amountCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Amount charged',
                prefixText: AppConstants.currencySymbol,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              ),
            ),
            if (widget.card.verificationAttempts > 0) ...[
              const SizedBox(height: 10),
              Text('${3 - widget.card.verificationAttempts} attempt(s) remaining',
                  style: const TextStyle(fontSize: 12, color: Color(0xFFF59E0B), fontWeight: FontWeight.w600)),
            ],
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _checking ? null : _verify,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: _checking
                    ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                    : const Text('Verify Card', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
