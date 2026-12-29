import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../config/app_constants.dart';
import '../../../../providers/auth_user/address_provider.dart';
import '../../../../providers/money/payment_provider.dart';
import '../../../../utils/app_feedback_widgets.dart';
import '../../../../utils/friendly_error.dart';
import '../../models/pharmacy_models.dart';
import '../../providers/pharmacy_providers.dart';
import 'pharmacy_ui.dart';
import 'pharmacy_order_success_screen.dart';
import '../../../../screens/customer/ordering/checkout_screen.dart';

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
  final bool _busy = false;

  Future<void> _pay() async {
    // Route an already-created, unpaid order through the REAL checkout screen
    // (pharmacy mode) instead of popping Stripe directly: delivery address +
    // zone guard, schedule, saved-card/wallet, then charge + mark paid.
    final o = widget.order;
    final paid = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CheckoutScreen(
          pharmacy: PharmacyCheckoutArgs(
            storeName: o.referenceNo,
            // The order total already bundles delivery + service; show it as a
            // single line so the summary total matches exactly.
            items: [
              PharmacyCheckoutLine(
                  name: 'Order ${o.referenceNo}', qty: 1, cents: o.totalCents),
            ],
            subtotalCents: o.totalCents,
            deliveryCents: 0,
            serviceCents: 0,
            onPay: (sel) async {
              final svc = ref.read(pharmacyServiceProvider);
              if (sel.paymentMethod == 'stripe') {
                final pmId = sel.card?.stripePaymentMethodId;
                if (pmId == null || pmId.isEmpty) return false;
                await ref.read(paymentServiceProvider).payOrderWithSavedCardCvc(
                      orderId:
                          'pharmacy_${DateTime.now().millisecondsSinceEpoch}',
                      jmdAmount: o.totalCents / 100.0,
                      paymentMethodId: pmId,
                      type: 'pharmacy',
                    );
              }
              await svc.paySandbox(o.id);
              ref.invalidate(myPharmacyOrdersProvider);
              return true;
            },
          ),
        ),
      ),
    );
    if (paid == true && mounted) {
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => PharmacyOrderSuccessScreen(
            referenceNo: o.referenceNo,
            totalCents: o.totalCents,
          ),
        ),
      );
    }
  }

  Widget _deliveryCode(String orderId) {
    final async = ref.watch(customerDeliveryCodeProvider(orderId));
    final code = async.asData?.value['delivery_pin']?.toString();
    if (code == null || code.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
        decoration: BoxDecoration(
          color: Pharm.green.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Pharm.green.withValues(alpha: 0.35)),
        ),
        child: Column(children: [
          const Text('Your delivery code',
              style: TextStyle(fontSize: 12.5, color: Pharm.muted)),
          const SizedBox(height: 6),
          Text(code,
              style: const TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 6,
                  color: Pharm.green)),
          const SizedBox(height: 4),
          const Text('Give this to your driver at the door to receive your order.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11.5, color: Pharm.muted)),
        ]),
      ),
    );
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
          if (const {
            'driver_assigned',
            'ready_for_pickup',
            'picked_up',
            'in_transit',
          }.contains(o.status))
            _deliveryCode(o.id),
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

  Future<void> _decline(Quote q) async {
    setState(() => _busy = true);
    try {
      await ref.read(pharmacyServiceProvider).declineQuote(q.id);
      if (mounted) {
        AppSnackbar.info(context, 'Declined \u2014 no charge');
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // Launch the REAL food checkout screen (pharmacy mode) for the approved quote:
  // delivery address + zone guard, schedule, saved-card/wallet, Pay bar. The
  // charge + accept_pharmacy_quote happen inside onPay.
  Future<void> _openCheckout(Quote q) async {
    final svc = ref.read(pharmacyServiceProvider);
    // Medication price is the pharmacist's; delivery + service are computed the
    // same way as food/OTC (distance-based delivery + service formula), not flat.
    final subtotal = q.patientCents;
    final addr0 = ref.read(selectedAddressProvider);
    int delivery = q.deliveryCents;
    int service = q.serviceFeeCents + q.taxCents;
    try {
      final fq = await svc.quoteFeeQuote(
        quoteId: q.id,
        deliveryLat: addr0?.latitude,
        deliveryLng: addr0?.longitude,
      );
      delivery = fq.deliveryCents;
      service = fq.serviceFeeCents;
    } catch (_) {/* keep quote fallback */}
    if (!mounted) return;
    final lines = q.items
        .map((it) => PharmacyCheckoutLine(
              name: [
                it.medicationName,
                if (it.strength != null && it.strength!.isNotEmpty) it.strength!,
              ].join(' '),
              qty: it.qty,
              cents: it.unitPriceCents,
            ))
        .toList();

    PharmacyOrder? placed;
    final paid = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CheckoutScreen(
          pharmacy: PharmacyCheckoutArgs(
            storeName: 'Prescription ${widget.prescription.referenceNo}',
            items: lines.isEmpty
                ? [
                    PharmacyCheckoutLine(
                        name: 'Prescription ${widget.prescription.referenceNo}',
                        qty: 1,
                        cents: subtotal)
                  ]
                : lines,
            subtotalCents: subtotal,
            deliveryCents: delivery,
            serviceCents: service,
            // Distance-based delivery + food service fee for the chosen address.
            recomputeFees: (lat, lng) async {
              final fq = await svc.quoteFeeQuote(
                  quoteId: q.id, deliveryLat: lat, deliveryLng: lng);
              return (
                deliveryCents: fq.deliveryCents,
                serviceCents: fq.serviceFeeCents
              );
            },
            onPay: (sel) async {
              // Accept first so the server prices the order authoritatively
              // (distance delivery + service), then charge exactly that total.
              final order = await svc.acceptQuote(
                q.id,
                deliveryAddress: sel.deliveryAddress,
                deliveryLat: sel.lat,
                deliveryLng: sel.lng,
                scheduledFor: sel.scheduledFor,
              );
              if (sel.paymentMethod == 'stripe') {
                final pmId = sel.card?.stripePaymentMethodId;
                if (pmId == null || pmId.isEmpty) return false;
                await ref.read(paymentServiceProvider).payOrderWithSavedCardCvc(
                      orderId: 'pharmacy_${order.id}',
                      jmdAmount: order.totalCents / 100.0,
                      paymentMethodId: pmId,
                      type: 'pharmacy',
                    );
              }
              await svc.paySandbox(order.id);
              placed = order;
              ref.invalidate(myPharmacyOrdersProvider);
              ref.invalidate(myPrescriptionsProvider);
              return true;
            },
          ),
        ),
      ),
    );

    if (paid == true && mounted) {
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => PharmacyOrderSuccessScreen(
            referenceNo: placed?.referenceNo ?? widget.prescription.referenceNo,
            totalCents: placed?.totalCents ?? 0,
          ),
        ),
      );
    }
  }

  Widget _moneyRow(String label, int cents, {bool bold = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        Expanded(
          child: Text(label,
              style: TextStyle(
                  fontWeight: bold ? FontWeight.w900 : FontWeight.w500,
                  color: color ?? (bold ? Pharm.ink : Pharm.muted),
                  fontSize: bold ? 16 : 13.5)),
        ),
        Text(pharmacyMoney(cents),
            style: TextStyle(
                fontWeight: bold ? FontWeight.w900 : FontWeight.w700,
                color: color ?? Pharm.ink,
                fontSize: bold ? 16 : 13.5)),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(latestQuoteProvider(widget.prescription.id));
    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        title: Text('Approve price',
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
              return const _Empty(
                  'No open price', 'This prescription has no price to approve.');
            }
            final expired =
                q.expiresAt != null && q.expiresAt!.isBefore(DateTime.now());
            return Column(children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text('A pharmacist priced your prescription',
                        style: Pharm.h2),
                    const SizedBox(height: 6),
                    const Text(
                        'Review the price below, then continue to checkout to '
                        'choose delivery and pay.',
                        style: TextStyle(color: Pharm.muted, height: 1.35)),
                    const SizedBox(height: 16),
                    PharmCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(widget.prescription.referenceNo,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                  color: Pharm.ink,
                                  fontSize: 16)),
                          const SizedBox(height: 10),
                          for (final it in q.items)
                            _moneyRow(
                                '${it.medicationName}'
                                '${it.strength != null && it.strength!.isNotEmpty ? ' ${it.strength}' : ''}'
                                '${it.qty > 1 ? '  \u00d7${it.qty}' : ''}',
                                it.lineCents),
                          const Divider(height: 18),
                          if (q.insuranceCents > 0)
                            _moneyRow('Insurance', -q.insuranceCents,
                                color: Pharm.green),
                          if (q.nhfCents > 0)
                            _moneyRow('NHF', -q.nhfCents, color: Pharm.green),
                          // Delivery (distance-based) + service (food formula)
                          // for the selected address — matches checkout.
                          FutureBuilder<
                              ({
                                int subtotalCents,
                                int deliveryCents,
                                int serviceFeeCents,
                                int totalCents
                              })>(
                            future: ref.read(pharmacyServiceProvider).quoteFeeQuote(
                                  quoteId: q.id,
                                  deliveryLat:
                                      ref.read(selectedAddressProvider)?.latitude,
                                  deliveryLng:
                                      ref.read(selectedAddressProvider)?.longitude,
                                ),
                            builder: (context, snap) {
                              final d = snap.data?.deliveryCents ?? q.deliveryCents;
                              final s =
                                  snap.data?.serviceFeeCents ?? q.serviceFeeCents;
                              final t = snap.data?.totalCents ?? q.totalCents;
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _moneyRow('Delivery', d),
                                  _moneyRow('Service fee', s),
                                  const Divider(height: 18),
                                  _moneyRow('Total', t, bold: true),
                                ],
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    if (expired) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFDC2626).withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: const Color(0xFFDC2626)
                                  .withValues(alpha: 0.3)),
                        ),
                        child: const Text(
                            'This price has expired. Ask the pharmacy to re-issue it.',
                            style: TextStyle(
                                color: Color(0xFFDC2626),
                                fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ],
                ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Row(children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _busy ? null : () => _decline(q),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          side: const BorderSide(color: Pharm.field),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                        child: const Text('Decline',
                            style: TextStyle(
                                color: Pharm.muted,
                                fontWeight: FontWeight.w800)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: PharmPrimaryButton(
                        label: 'Approve & checkout',
                        busy: _busy,
                        onPressed: (_busy || expired)
                            ? null
                            : () => _openCheckout(q),
                      ),
                    ),
                  ]),
                ),
              ),
            ]);
          },
        ),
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
