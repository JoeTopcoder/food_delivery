import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../config/app_constants.dart';
import '../../../../utils/app_feedback_widgets.dart';
import '../../../../utils/friendly_error.dart';
import '../../models/pharmacy_models.dart';
import '../../providers/pharmacy_providers.dart';

String pharmacyMoney(int cents) =>
    '${AppConstants.currencySymbol}${(cents / 100).toStringAsFixed(2)}';

const _green = Color(0xFF0E9F6E);

/// "My Pharmacy" — tracks the customer's prescriptions and orders. A prescription
/// with a ready quote links to the quote review; an order awaiting payment can
/// be paid (sandbox). Reflects the live pharmacy_* state machines.
class PharmacyOrdersScreen extends ConsumerWidget {
  const PharmacyOrdersScreen({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 2,
      initialIndex: initialTab,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('My Pharmacy'),
          backgroundColor: _green,
          foregroundColor: Colors.white,
          bottom: const TabBar(
            indicatorColor: Colors.white,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            tabs: [Tab(text: 'Prescriptions'), Tab(text: 'Orders')],
          ),
        ),
        body: TabBarView(
          children: [
            _PrescriptionsTab(),
            _OrdersTab(),
          ],
        ),
      ),
    );
  }
}

class _PrescriptionsTab extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(myPrescriptionsProvider);
    return RefreshIndicator(
      onRefresh: () => ref.refresh(myPrescriptionsProvider.future),
      child: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _Error('$e'),
        data: (list) {
          if (list.isEmpty) {
            return const _Empty('No prescriptions yet',
                'Upload a prescription to get started.');
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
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
    final scheme = Theme.of(context).colorScheme;
    final quoteReady = rx.status == 'quotation_issued';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text(rx.referenceNo,
                  style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
            _StatusChip(label: rx.statusLabel, highlight: quoteReady),
          ]),
          const SizedBox(height: 4),
          Text(rx.pharmacyName ?? 'Pharmacy',
              style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant)),
          if (quoteReady) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                    backgroundColor: _green, foregroundColor: Colors.white),
                onPressed: () async {
                  await Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => QuoteReviewScreen(prescription: rx)));
                  ref.invalidate(myPrescriptionsProvider);
                  ref.invalidate(myPharmacyOrdersProvider);
                },
                icon: const Icon(Icons.receipt_long_rounded),
                label: const Text('Review quote'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _OrdersTab extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(myPharmacyOrdersProvider);
    return RefreshIndicator(
      onRefresh: () => ref.refresh(myPharmacyOrdersProvider.future),
      child: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _Error('$e'),
        data: (list) {
          if (list.isEmpty) {
            return const _Empty('No orders yet',
                'Accepted quotes appear here as orders.');
          }
          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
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
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
                child: Text(o.referenceNo,
                    style: const TextStyle(fontWeight: FontWeight.w800))),
            Text(pharmacyMoney(o.totalCents),
                style: const TextStyle(fontWeight: FontWeight.w800)),
          ]),
          const SizedBox(height: 6),
          Row(children: [
            _StatusChip(label: o.statusLabel, highlight: o.status == 'delivered'),
            const SizedBox(width: 8),
            _StatusChip(
                label: o.paymentStatus == 'paid' ? 'Paid' : 'Payment due',
                highlight: o.paymentStatus == 'paid'),
          ]),
          if (o.needsPayment) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                    backgroundColor: _green, foregroundColor: Colors.white),
                onPressed: _busy ? null : _pay,
                icon: _busy
                    ? const SizedBox(
                        height: 16,
                        width: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.lock_rounded),
                label: Text('Pay ${pharmacyMoney(o.totalCents)}'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Quote review — shows the pharmacist's itemised quote + cost breakdown and
/// lets the customer accept (→ order) or decline. Accept uses the live
/// accept_pharmacy_quote RPC; payment then happens on the Orders tab.
class QuoteReviewScreen extends ConsumerStatefulWidget {
  const QuoteReviewScreen({super.key, required this.prescription});
  final Prescription prescription;
  @override
  ConsumerState<QuoteReviewScreen> createState() => _QuoteReviewScreenState();
}

class _QuoteReviewScreenState extends ConsumerState<QuoteReviewScreen> {
  bool _busy = false;

  Future<void> _accept(Quote q) async {
    setState(() => _busy = true);
    try {
      final order = await ref.read(pharmacyServiceProvider).acceptQuote(q.id);
      if (!mounted) return;
      ref.invalidate(myPharmacyOrdersProvider);
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Quote accepted'),
          content: Text(
              'Order ${order.referenceNo} created. Pay on the Orders tab to '
              'start preparation.'),
          actions: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                  backgroundColor: _green, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      if (mounted) Navigator.pop(context);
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
        AppSnackbar.info(context, 'Quote declined');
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
        title: const Text('Your Quote'),
        backgroundColor: _green,
        foregroundColor: Colors.white,
      ),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _Error('$e'),
        data: (q) {
          if (q == null) {
            return const _Empty('No open quote',
                'This prescription has no quote awaiting your review.');
          }
          return _QuoteBody(
            quote: q,
            busy: _busy,
            onAccept: () => _accept(q),
            onDecline: () => _decline(q),
          );
        },
      ),
    );
  }
}

class _QuoteBody extends StatelessWidget {
  const _QuoteBody({
    required this.quote,
    required this.busy,
    required this.onAccept,
    required this.onDecline,
  });
  final Quote quote;
  final bool busy;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final expired =
        quote.expiresAt != null && quote.expiresAt!.isBefore(DateTime.now());
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text('Medications',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              for (final it in quote.items)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              [
                                it.medicationName,
                                if (it.strength != null) it.strength,
                              ].join(' '),
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            Text(
                              '${it.qty} × ${pharmacyMoney(it.unitPriceCents)}'
                              '${it.dosageForm != null ? ' · ${it.dosageForm}' : ''}'
                              '${it.available ? '' : ' · unavailable'}',
                              style: TextStyle(
                                  fontSize: 12, color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      Text(pharmacyMoney(it.lineCents),
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              const Divider(height: 24),
              _line('Medication', quote.medicationCents),
              if (quote.insuranceCents > 0)
                _line('Insurance', -quote.insuranceCents),
              if (quote.nhfCents > 0) _line('NHF', -quote.nhfCents),
              _line('Your medication cost', quote.patientCents),
              _line('Delivery', quote.deliveryCents),
              _line('Service fee', quote.serviceFeeCents),
              if (quote.taxCents > 0) _line('Tax', quote.taxCents),
              const Divider(height: 24),
              _line('Total payable', quote.totalCents, bold: true),
              if (quote.prepEstimateMins != null) ...[
                const SizedBox(height: 10),
                Text('Estimated preparation: ${quote.prepEstimateMins} min',
                    style:
                        TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
              ],
              if (quote.expiresAt != null) ...[
                const SizedBox(height: 4),
                Text(
                  expired
                      ? 'This quote has expired.'
                      : 'Valid until ${_fmt(quote.expiresAt!)}',
                  style: TextStyle(
                      fontSize: 12,
                      color: expired ? const Color(0xFFEF4444) : scheme.onSurfaceVariant),
                ),
              ],
            ],
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: busy ? null : onDecline,
                  child: const Text('Decline'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: ElevatedButton(
                  onPressed: (busy || expired) ? null : onAccept,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _green,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  child: busy
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : Text('Accept · ${pharmacyMoney(quote.totalCents)}'),
                ),
              ),
            ]),
          ),
        ),
      ],
    );
  }

  Widget _line(String k, int cents, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(k,
                style: TextStyle(
                    fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
                    fontSize: bold ? 15 : 13.5)),
            Text(pharmacyMoney(cents),
                style: TextStyle(
                    fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                    fontSize: bold ? 15 : 13.5)),
          ],
        ),
      );

  static String _fmt(DateTime d) {
    final l = d.toLocal();
    final h = l.hour % 12 == 0 ? 12 : l.hour % 12;
    final ap = l.hour < 12 ? 'AM' : 'PM';
    return '${l.month}/${l.day} $h:${l.minute.toString().padLeft(2, '0')} $ap';
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, this.highlight = false});
  final String label;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: highlight
            ? _green.withValues(alpha: 0.15)
            : scheme.surfaceContainerHighest.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label,
          style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: highlight ? _green : scheme.onSurfaceVariant)),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.title, this.subtitle);
  final String title;
  final String subtitle;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      children: [
        const SizedBox(height: 80),
        Icon(Icons.medication_outlined,
            size: 48, color: scheme.onSurfaceVariant),
        const SizedBox(height: 12),
        Center(
            child: Text(title,
                style: const TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w700))),
        const SizedBox(height: 4),
        Center(
            child: Text(subtitle,
                style: TextStyle(color: scheme.onSurfaceVariant))),
      ],
    );
  }
}

class _Error extends StatelessWidget {
  const _Error(this.message);
  final String message;
  @override
  Widget build(BuildContext context) => ListView(children: [
        const SizedBox(height: 80),
        Center(
            child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('Could not load: $message',
              style: const TextStyle(color: Color(0xFFEF4444))),
        )),
      ]);
}
