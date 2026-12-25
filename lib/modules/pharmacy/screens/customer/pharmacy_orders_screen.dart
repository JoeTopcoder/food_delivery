import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../config/app_constants.dart';
import '../../../../providers/auth_user/address_provider.dart';
import '../../../../providers/auth_user/auth_provider.dart';
import '../../../../providers/money/wallet_provider.dart';
import '../../../../models/user/address_model.dart';
import '../../../../utils/app_theme.dart';
import '../../../../utils/app_feedback_widgets.dart';
import '../../../../utils/friendly_error.dart';
import '../../models/pharmacy_models.dart';
import '../../providers/pharmacy_providers.dart';
import 'pharmacy_ui.dart';

String pharmacyMoney(int cents) =>
    '${AppConstants.currencySymbol}${(cents / 100).toStringAsFixed(0)}';

/// "My Pharmacy" — the customer's prescriptions and orders, styled to the
/// HotBite Pharmacy design. A prescription in review shows a status timeline;
/// a ready quote opens Approve & Pay; a placed order shows its state. All driven
/// by the live pharmacy_* state machines.
class PharmacyOrdersScreen extends ConsumerStatefulWidget {
  const PharmacyOrdersScreen({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  ConsumerState<PharmacyOrdersScreen> createState() => _PharmacyOrdersScreenState();
}

class _PharmacyOrdersScreenState extends ConsumerState<PharmacyOrdersScreen> {
  late int _tab = widget.initialTab;

  @override
  Widget build(BuildContext context) {
    return PharmScaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
              child: Row(
                children: [
                  const PharmBackButton(),
                  const SizedBox(width: 12),
                  const Text('My Pharmacy', style: Pharm.h2),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: _Segmented(
                index: _tab,
                labels: const ['Prescriptions', 'Orders'],
                onChanged: (i) => setState(() => _tab = i),
              ),
            ),
            Expanded(child: _tab == 0 ? const _PrescriptionsTab() : const _OrdersTab()),
          ],
        ),
      ),
    );
  }
}

class _Segmented extends StatelessWidget {
  const _Segmented({required this.index, required this.labels, required this.onChanged});
  final int index;
  final List<String> labels;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: Pharm.card,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => onChanged(i),
                child: Container(
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i == index ? Pharm.green : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(labels[i],
                      style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: i == index ? Colors.white : Pharm.muted)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Prescriptions ────────────────────────────────────────────────────────────
class _PrescriptionsTab extends ConsumerWidget {
  const _PrescriptionsTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(myPrescriptionsProvider);
    return RefreshIndicator(
      onRefresh: () => ref.refresh(myPrescriptionsProvider.future),
      child: async.when(
        loading: () => const Center(child: CircularProgressIndicator(color: Pharm.green)),
        error: (e, _) => _Error('$e'),
        data: (list) {
          if (list.isEmpty) {
            return const _Empty('No prescriptions yet', 'Send a prescription to get started.');
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (_, i) => _PrescriptionCard(rx: list[i]),
          );
        },
      ),
    );
  }
}

class _PrescriptionCard extends ConsumerWidget {
  const _PrescriptionCard({required this.rx});
  final Prescription rx;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quoteReady = rx.status == 'quotation_issued';
    Future<void> openTimeline() async {
      await Navigator.push(
          context, MaterialPageRoute(builder: (_) => PrescriptionStatusScreen(prescription: rx)));
      ref.invalidate(myPrescriptionsProvider);
      ref.invalidate(myPharmacyOrdersProvider);
    }
    Future<void> openCheckout() async {
      await Navigator.push(
          context, MaterialPageRoute(builder: (_) => ApprovePayScreen(prescription: rx)));
      ref.invalidate(myPrescriptionsProvider);
      ref.invalidate(myPharmacyOrdersProvider);
    }

    return Material(
      color: Pharm.card,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: quoteReady ? openCheckout : openTimeline,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(
                  child: Text(rx.referenceNo,
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w900, color: Pharm.ink)),
                ),
                _Pill(label: rx.statusLabel, highlight: quoteReady),
              ]),
              const SizedBox(height: 4),
              Text(rx.pharmacyName ?? 'Pharmacy', style: Pharm.sub),
              const SizedBox(height: 14),
              if (quoteReady)
                Row(children: [
                  Expanded(
                    child: PharmPrimaryButton(label: 'Pay now', onPressed: openCheckout),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 52,
                    height: 60,
                    child: Material(
                      color: Pharm.card,
                      borderRadius: BorderRadius.circular(16),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: openTimeline,
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: Pharm.field),
                          ),
                          child: const Icon(Icons.timeline_rounded, color: Pharm.green),
                        ),
                      ),
                    ),
                  ),
                ])
              else
                Row(children: const [
                  Icon(Icons.schedule_rounded, size: 18, color: Pharm.muted),
                  SizedBox(width: 6),
                  Text('Tap to track your request', style: Pharm.sub),
                ]),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Orders ───────────────────────────────────────────────────────────────────
class _OrdersTab extends ConsumerWidget {
  const _OrdersTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(myPharmacyOrdersProvider);
    return RefreshIndicator(
      onRefresh: () => ref.refresh(myPharmacyOrdersProvider.future),
      child: async.when(
        loading: () => const Center(child: CircularProgressIndicator(color: Pharm.green)),
        error: (e, _) => _Error('$e'),
        data: (list) {
          if (list.isEmpty) {
            return const _Empty('No orders yet', 'Approved quotes appear here as orders.');
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (_, i) => _OrderCard(order: list[i]),
          );
        },
      ),
    );
  }
}

class _OrderCard extends ConsumerStatefulWidget {
  const _OrderCard({required this.order});
  final PharmacyOrder order;
  @override
  ConsumerState<_OrderCard> createState() => _OrderCardState();
}

class _OrderCardState extends ConsumerState<_OrderCard> {
  bool _busy = false;

  Future<void> _pay() async {
    setState(() => _busy = true);
    try {
      await ref.read(pharmacyServiceProvider).paySandbox(widget.order.id);
      if (mounted) AppSnackbar.success(context, 'Payment confirmed');
      ref.invalidate(myPharmacyOrdersProvider);
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    final paid = o.paymentStatus == 'paid';
    return PharmCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text(o.referenceNo,
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w900, color: Pharm.ink)),
            ),
            Text(pharmacyMoney(o.totalCents),
                style: const TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w900, color: Pharm.ink)),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            _Pill(label: o.statusLabel, highlight: o.status == 'delivered'),
            const SizedBox(width: 8),
            _Pill(label: paid ? 'Paid' : 'Payment due', highlight: paid),
          ]),
          if (o.needsPayment) ...[
            const SizedBox(height: 14),
            PharmPrimaryButton(
              label: 'Pay ${pharmacyMoney(o.totalCents)}',
              busy: _busy,
              onPressed: _busy ? null : _pay,
            ),
          ],
        ],
      ),
    );
  }
}

// ── Status timeline (mockup: "A pharmacist is checking your prescription") ────
class PrescriptionStatusScreen extends ConsumerWidget {
  const PrescriptionStatusScreen({super.key, required this.prescription});
  final Prescription prescription;

  int _activeStep(String status) {
    switch (status) {
      case 'submitted':
      case 'under_review':
      case 'info_required':
      case 'verification_pending':
        return 1; // pharmacist check
      case 'verified':
      case 'quotation_issued':
        return 2; // approve the price
      case 'completed':
        return 3; // packed / accepted
      default:
        return 1;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rx = prescription;
    final active = _activeStep(rx.status);
    final quoteReady = rx.status == 'quotation_issued';
    final steps = const [
      ('Prescription sent', 'Pages received'),
      ('Pharmacist check', 'Medicines, doses and allergies'),
      ('You approve the price', 'Pay by card or wallet'),
      ('Packed and sealed', 'By the pharmacy team'),
      ('On the way', 'Live tracking and a handover code'),
    ];
    return PharmScaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 16, 4),
              child: Row(children: [
                const PharmBackButton(),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(rx.referenceNo, style: Pharm.h2),
                      Text(rx.pharmacyName ?? 'Pharmacy',
                          style: const TextStyle(fontSize: 13.5, color: Pharm.muted)),
                    ],
                  ),
                ),
              ]),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Pharm.green,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          quoteReady
                              ? 'Your price is ready to approve'
                              : 'A pharmacist is checking your prescription',
                          style: const TextStyle(
                              fontSize: 23, fontWeight: FontWeight.w900, color: Colors.white, height: 1.1),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          quoteReady
                              ? 'Review the medicines and price, then approve to pay.'
                              : 'You have not been charged. We will send you the price to approve.',
                          style: const TextStyle(fontSize: 14.5, color: Colors.white, height: 1.35),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  PharmCard(
                    child: Column(
                      children: [
                        for (var i = 0; i < steps.length; i++)
                          _StepRow(
                            title: steps[i].$1,
                            subtitle: steps[i].$2,
                            done: i < active,
                            current: i == active,
                            last: i == steps.length - 1,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (quoteReady)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                child: PharmPrimaryButton(
                  label: 'Pay now',
                  onPressed: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => ApprovePayScreen(prescription: rx))),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.title,
    required this.subtitle,
    required this.done,
    required this.current,
    required this.last,
  });
  final String title;
  final String subtitle;
  final bool done;
  final bool current;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final active = done || current;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: done
                      ? Pharm.green
                      : current
                          ? Pharm.rust
                          : Colors.transparent,
                  border: Border.all(
                      color: done
                          ? Pharm.green
                          : current
                              ? Pharm.rust
                              : Pharm.field,
                      width: 2),
                ),
                child: done
                    ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
                    : current
                        ? const Center(
                            child: CircleAvatar(radius: 4, backgroundColor: Colors.white))
                        : null,
              ),
              if (!last)
                Expanded(
                  child: Container(
                    width: 2,
                    color: done ? Pharm.green : Pharm.field,
                  ),
                ),
            ],
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                          color: active ? Pharm.ink : Pharm.muted)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: Pharm.sub),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Approve and pay (mockup 3) ───────────────────────────────────────────────
class ApprovePayScreen extends ConsumerStatefulWidget {
  const ApprovePayScreen({super.key, required this.prescription});
  final Prescription prescription;
  @override
  ConsumerState<ApprovePayScreen> createState() => _ApprovePayScreenState();
}

/// Backwards-compatible alias (older callers referenced QuoteReviewScreen).
class QuoteReviewScreen extends ApprovePayScreen {
  const QuoteReviewScreen({super.key, required super.prescription});
}

class _ApprovePayScreenState extends ConsumerState<ApprovePayScreen> {
  bool _busy = false;
  int _method = 0; // 0 card, 1 wallet
  bool _agree = false;
  bool _addressConfirmed = false;
  bool _scheduled = false;
  final _notesCtrl = TextEditingController();

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _approveAndPay(Quote q) async {
    setState(() => _busy = true);
    try {
      final svc = ref.read(pharmacyServiceProvider);
      final order = await svc.acceptQuote(q.id);
      await svc.paySandbox(order.id);
      ref.invalidate(myPharmacyOrdersProvider);
      ref.invalidate(myPrescriptionsProvider);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          backgroundColor: Pharm.card,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Row(children: const [
            Icon(Icons.check_circle_rounded, color: Pharm.green, size: 28),
            SizedBox(width: 10),
            Text('Paid', style: TextStyle(fontWeight: FontWeight.w900, color: Pharm.ink)),
          ]),
          content: Text(
            'Order ${order.referenceNo} is paid. The pharmacy will pack and seal '
            'it, then a driver brings it with a handover code.',
            style: const TextStyle(color: Pharm.muted, height: 1.35),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Done',
                  style: TextStyle(fontWeight: FontWeight.w800, color: Pharm.rust, fontSize: 16)),
            ),
          ],
        ),
      );
      if (mounted) {
        Navigator.pop(context); // approve screen
        Navigator.pop(context); // timeline
      }
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _decline(Quote q) async {
    setState(() => _busy = true);
    try {
      await ref.read(pharmacyServiceProvider).declineQuote(q.id);
      if (mounted) {
        AppSnackbar.info(context, 'Declined — no charge');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(latestQuoteProvider(widget.prescription.id));
    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        title: Text('Checkout',
            style: TextStyle(
                fontWeight: FontWeight.w800,
                color: Theme.of(context).colorScheme.onSurface)),
        centerTitle: true,
      ),
      body: SafeArea(
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => _Error('$e'),
          data: (q) {
            if (q == null) {
              return const _Empty('No open price', 'This prescription has no price to approve.');
            }
            final expired = q.expiresAt != null && q.expiresAt!.isBefore(DateTime.now());
            final canPay = !_busy && !expired && _agree && _addressConfirmed;
            return Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                    children: [
                      _pharmacistBanner(),
                      const SizedBox(height: 12),
                      _addressSection(),
                      const SizedBox(height: 12),
                      _deliveryTimeSection(),
                      const SizedBox(height: 12),
                      _paymentSection(),
                      const SizedBox(height: 12),
                      _prescriptionSection(q),
                      const SizedBox(height: 12),
                      _instructionsSection(),
                      if (expired) ...[
                        const SizedBox(height: 12),
                        _section(
                          'Price expired',
                          Icons.schedule_rounded,
                          const Text('This price has expired — request a new one.',
                              style: TextStyle(color: Colors.red, fontWeight: FontWeight.w700)),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Center(
                        child: TextButton(
                          onPressed: _busy ? null : () => _decline(q),
                          child: const Text('Decline, no charge',
                              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                        ),
                      ),
                    ],
                  ),
                ),
                _agreeRow(),
                _payBar(q, canPay),
              ],
            );
          },
        ),
      ),
    );
  }

  // ── section shell (mirrors food checkout _Section) ─────────────────────────
  Widget _section(String title, IconData icon, Widget child) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.colorScheme.outlineVariant, width: 0.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(icon, size: 16, color: AppTheme.primaryColor),
            const SizedBox(width: 6),
            Text(title,
                style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: theme.colorScheme.onSurface)),
          ]),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }

  Widget _pharmacistBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFE6F4EC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF9FD2B4), width: 0.6),
      ),
      child: Row(children: [
        const Icon(Icons.verified_rounded, color: Color(0xFF0F8A4F), size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            'Checked by a ${widget.prescription.pharmacyName ?? 'registered'} pharmacist',
            style: const TextStyle(
                fontWeight: FontWeight.w700, color: Color(0xFF0B5E37), fontSize: 13.5),
          ),
        ),
      ]),
    );
  }

  Widget _addressSection() {
    final userId = ref.watch(currentUserIdProvider);
    final addrsAsync =
        userId == null ? null : ref.watch(userAddressesProvider(userId));
    final selected = ref.watch(selectedAddressProvider);
    final addrs = addrsAsync?.valueOrNull ?? const <UserAddress>[];
    return _section(
      'Delivery Address',
      Icons.location_on_rounded,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (addrs.length > 1)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final a in addrs)
                  _AddrChip(
                    label: a.label.isEmpty ? 'Address' : a.label,
                    selected: selected?.id == a.id,
                    onTap: () => ref
                        .read(selectedAddressIdProvider.notifier)
                        .select(a.id),
                  ),
              ],
            ),
          if (addrs.length > 1) const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant, width: 0.6),
            ),
            child: Row(children: [
              const Icon(Icons.location_on_rounded, color: Colors.redAccent, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  selected?.address.trim().isNotEmpty == true
                      ? selected!.address.trim()
                      : 'Add a delivery address in your account',
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 10),
          InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: selected == null
                ? null
                : () => setState(() => _addressConfirmed = !_addressConfirmed),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: _addressConfirmed ? const Color(0xFFD9F0E3) : const Color(0xFFF1F1F3),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(
                  _addressConfirmed
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 18,
                  color: _addressConfirmed ? const Color(0xFF0F8A4F) : Colors.grey,
                ),
                const SizedBox(width: 8),
                Text(
                  _addressConfirmed ? 'Address confirmed — tap to change' : 'Confirm delivery address',
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: _addressConfirmed ? const Color(0xFF0B5E37) : Colors.black87),
                ),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _deliveryTimeSection() {
    return _section(
      'Delivery Time',
      Icons.schedule_rounded,
      Row(children: [
        Expanded(child: _timeBox('ASAP', 'Once packed & sealed', !_scheduled, () => setState(() => _scheduled = false))),
        const SizedBox(width: 10),
        Expanded(child: _timeBox('Schedule', 'Pick a time', _scheduled, () => setState(() => _scheduled = true))),
      ]),
    );
  }

  Widget _timeBox(String title, String sub, bool selected, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
              color: selected ? AppTheme.primaryColor : Theme.of(context).colorScheme.outlineVariant,
              width: selected ? 1.4 : 0.6),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: selected ? AppTheme.primaryColor : Colors.black87)),
          const SizedBox(height: 2),
          Text(sub, style: const TextStyle(fontSize: 12, color: Colors.grey)),
        ]),
      ),
    );
  }

  Widget _paymentSection() {
    final walletAsync = ref.watch(walletBalanceStreamProvider);
    final bal = walletAsync.valueOrNull?.balance ?? 0;
    return _section(
      'Payment Method',
      Icons.payment_rounded,
      Column(children: [
        _payMethod(1, Icons.account_balance_wallet_rounded, 'Wallet',
            'Balance: ${AppConstants.currencySymbol}${bal.toStringAsFixed(2)}'),
        const SizedBox(height: 8),
        _payMethod(0, Icons.credit_card_rounded, 'Credit / Debit Card', 'Visa, Mastercard, and more'),
      ]),
    );
  }

  Widget _prescriptionSection(Quote q) {
    return _section(
      'Your prescription',
      Icons.medication_rounded,
      Column(children: [
        for (var i = 0; i < q.items.length; i++) ...[
          if (i > 0) const Divider(height: 20),
          _itemRow(q.items[i]),
        ],
        const Divider(height: 24),
        _line('Subtotal', q.medicationCents),
        if (q.insuranceCents > 0) _line('Insurance', -q.insuranceCents, green: true),
        if (q.nhfCents > 0) _line('NHF / health card', -q.nhfCents, green: true),
        _line('Delivery', q.deliveryCents),
        _line('Service Fee', q.serviceFeeCents),
        if (q.taxCents > 0) _line('Tax', q.taxCents),
        const Divider(height: 20),
        _line('Total', q.totalCents, bold: true),
      ]),
    );
  }

  Widget _instructionsSection() {
    return _section(
      'Special Instructions',
      Icons.notes_rounded,
      TextField(
        controller: _notesCtrl,
        maxLines: 2,
        decoration: InputDecoration(
          hintText: 'Leave at gate, call on arrival…',
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        ),
      ),
    );
  }

  Widget _agreeRow() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(children: [
        Checkbox(
          value: _agree,
          onChanged: (v) => setState(() => _agree = v ?? false),
        ),
        const Expanded(
          child: Text('I agree to the HotBite terms and conditions',
              style: TextStyle(fontSize: 14)),
        ),
      ]),
    );
  }

  Widget _payBar(Quote q, bool canPay) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
      child: SizedBox(
        width: double.infinity,
        height: 54,
        child: ElevatedButton(
          onPressed: canPay ? () => _approveAndPay(q) : null,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.primaryColor,
            disabledBackgroundColor: const Color(0xFFD9D9DD),
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          child: _busy
              ? const SizedBox(
                  width: 22, height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
              : Text('Pay Now — ${pharmacyMoney(q.totalCents)}',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        ),
      ),
    );
  }

  Widget _itemRow(QuoteItem it) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text([it.medicationName, if (it.strength != null) it.strength].join(' '),
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(
                '${it.qty}${it.dosageForm != null ? ' ${it.dosageForm}' : ''}'
                '${it.available ? '' : ' · currently unavailable'}',
                style: const TextStyle(fontSize: 12.5, color: Colors.grey),
              ),
            ],
          ),
        ),
        Text(pharmacyMoney(it.lineCents),
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
      ],
    );
  }

  Widget _line(String k, int cents, {bool bold = false, bool green = false}) {
    final color = green ? const Color(0xFF0F8A4F) : (bold ? Colors.black : Colors.black87);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k,
              style: TextStyle(
                  fontSize: bold ? 18 : 14,
                  fontWeight: bold ? FontWeight.w900 : FontWeight.w500,
                  color: color)),
          Text('${cents < 0 ? '– ' : ''}${pharmacyMoney(cents.abs())}',
              style: TextStyle(
                  fontSize: bold ? 18 : 14,
                  fontWeight: bold ? FontWeight.w900 : FontWeight.w700,
                  color: color)),
        ],
      ),
    );
  }

  Widget _payMethod(int value, IconData icon, String title, String sub) {
    final selected = _method == value;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => setState(() => _method = value),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
              color: selected ? AppTheme.primaryColor : Theme.of(context).colorScheme.outlineVariant,
              width: selected ? 1.4 : 0.6),
        ),
        child: Row(
          children: [
            Icon(icon, color: AppTheme.primaryColor, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  Text(sub, style: const TextStyle(fontSize: 12.5, color: Colors.grey)),
                ],
              ),
            ),
            Icon(
              selected ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
              color: selected ? AppTheme.primaryColor : Colors.grey,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }
}

// ── address chip (checkout, mirrors food checkout) ───────────────────────────
class _AddrChip extends StatelessWidget {
  const _AddrChip({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? AppTheme.primaryColor : const Color(0xFFEDEDF0),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(label,
            style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: selected ? Colors.white : Colors.black87)),
      ),
    );
  }
}

// ── shared bits ──────────────────────────────────────────────────────────────
class _Pill extends StatelessWidget {
  const _Pill({required this.label, this.highlight = false});
  final String label;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: highlight ? Pharm.successChip : const Color(0xFFF0E4D7),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label,
          style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: highlight ? Pharm.green : Pharm.muted)),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.title, this.subtitle);
  final String title;
  final String subtitle;
  @override
  Widget build(BuildContext context) {
    return ListView(
      children: [
        const SizedBox(height: 90),
        const Icon(Icons.medication_outlined, size: 52, color: Pharm.muted),
        const SizedBox(height: 14),
        Center(child: Text(title, style: Pharm.title)),
        const SizedBox(height: 4),
        Center(child: Text(subtitle, style: Pharm.sub)),
      ],
    );
  }
}

class _Error extends StatelessWidget {
  const _Error(this.message);
  final String message;
  @override
  Widget build(BuildContext context) => ListView(children: [
        const SizedBox(height: 90),
        Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text('Could not load: $message',
                style: const TextStyle(color: Pharm.rust)),
          ),
        ),
      ]);
}
