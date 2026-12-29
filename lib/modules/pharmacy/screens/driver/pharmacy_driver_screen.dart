import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../utils/app_feedback_widgets.dart';
import '../../../../utils/friendly_error.dart';
import '../../models/pharmacy_models.dart';
import '../../providers/pharmacy_providers.dart';

const _green = Color(0xFF0E9F6E);

/// Driver view of pharmacy deliveries. Minimal data (never prescriptions,
/// medication names, diagnoses or clinical notes). At pickup the driver SHOWS
/// the pickup code and the pharmacy confirms it; at the door the recipient shows
/// the delivery PIN and the driver enters it. Both are verified server-side.
class PharmacyDriverScreen extends ConsumerWidget {
  const PharmacyDriverScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(driverDeliveriesProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pharmacy Deliveries'),
        backgroundColor: _green,
        foregroundColor: Colors.white,
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(driverDeliveriesProvider.future),
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ListView(children: [
            const SizedBox(height: 80),
            Center(child: Text('Could not load: $e')),
          ]),
          data: (list) {
            if (list.isEmpty) {
              return ListView(children: const [
                SizedBox(height: 100),
                Icon(Icons.local_shipping_outlined, size: 48, color: Colors.grey),
                SizedBox(height: 12),
                Center(child: Text('No pharmacy deliveries assigned.')),
              ]);
            }
            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (_, i) => _DeliveryCard(delivery: list[i]),
            );
          },
        ),
      ),
    );
  }
}

class _DeliveryCard extends ConsumerStatefulWidget {
  const _DeliveryCard({required this.delivery});
  final PharmacyDelivery delivery;
  @override
  ConsumerState<_DeliveryCard> createState() => _DeliveryCardState();
}

class _DeliveryCardState extends ConsumerState<_DeliveryCard> {
  bool _busy = false;

  Future<void> _enterPin({required bool pickup}) async {
    final pin = await _askPin(pickup
        ? 'Enter the pickup PIN from the pharmacy'
        : 'Enter the PIN from the recipient');
    if (pin == null || pin.isEmpty) return;
    setState(() => _busy = true);
    try {
      final svc = ref.read(pharmacyServiceProvider);
      if (pickup) {
        await svc.verifyPickup(widget.delivery.id, pin);
        if (mounted) AppSnackbar.success(context, 'Pickup confirmed');
      } else {
        await svc.verifyDelivery(widget.delivery.id, pin);
        if (mounted) AppSnackbar.success(context, 'Delivered — thank you!');
      }
      ref.invalidate(driverDeliveriesProvider);
    } catch (e) {
      final msg = friendlyError(e);
      if (mounted) {
        AppSnackbar.error(
            context, msg.contains('bad_pin') ? 'Incorrect PIN' : msg);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reportFailure() async {
    final result = await showModalBottomSheet<({String reason, bool ret})>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const _FailureSheet(),
    );
    if (result == null) return;
    setState(() => _busy = true);
    try {
      await ref.read(pharmacyServiceProvider).reportDeliveryFailure(
            widget.delivery.id,
            result.reason,
            requiresReturn: result.ret,
          );
      if (mounted) {
        AppSnackbar.success(
            context, result.ret ? 'Marked for return' : 'Delivery marked failed');
      }
      ref.invalidate(driverDeliveriesProvider);
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _askPin(String label) {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(label),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: const InputDecoration(
              labelText: 'PIN', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.delivery;
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text(d.orderReference,
                  style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                  color: _green.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(20)),
              child: Text(d.statusLabel,
                  style: const TextStyle(
                      fontSize: 11.5, fontWeight: FontWeight.w700, color: _green)),
            ),
          ]),
          const SizedBox(height: 10),
          _row(Icons.store_mall_directory_rounded, 'Pickup',
              d.pickupAddress ?? '—'),
          _row(Icons.location_on_rounded, 'Deliver to', d.dropoffAddress ?? '—'),
          _row(Icons.person_rounded, 'Recipient', d.authorizedRecipient ?? '—'),
          _row(Icons.inventory_2_rounded, 'Packages', '${d.packageCount}'),
          if (d.handlingFlags.isNotEmpty)
            _row(Icons.warning_amber_rounded, 'Handling',
                d.handlingFlags.join(', ')),
          if (!d.leaveUnattendedAllowed)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('Must hand directly to the recipient.',
                  style: TextStyle(
                      fontSize: 11.5,
                      color: scheme.onSurfaceVariant,
                      fontStyle: FontStyle.italic)),
            ),
          const SizedBox(height: 12),
          if (d.awaitingPickup)
            _pickupCodeBox(d.pickupPin)
          else if (d.awaitingHandover)
            _actionButton('Confirm delivery (PIN)', () => _enterPin(pickup: false)),
          if (d.awaitingPickup || d.awaitingHandover)
            Align(
              alignment: Alignment.center,
              child: TextButton.icon(
                onPressed: _busy ? null : _reportFailure,
                icon: const Icon(Icons.report_problem_outlined,
                    size: 18, color: Colors.redAccent),
                label: const Text("Can't complete delivery",
                    style: TextStyle(color: Colors.redAccent)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _pickupCodeBox(String? pin) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
        decoration: BoxDecoration(
          color: _green.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _green.withValues(alpha: 0.4)),
        ),
        child: Column(children: [
          const Text('Show this pickup code to the pharmacy',
              style: TextStyle(fontSize: 12.5, color: _green)),
          const SizedBox(height: 6),
          Text(pin ?? '••••••',
              style: const TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 6,
                  color: _green)),
          const SizedBox(height: 4),
          const Text('The pharmacy confirms it, then releases your order.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11.5, color: Colors.black54)),
        ]),
      );

  Widget _actionButton(String label, VoidCallback onTap) => SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          onPressed: _busy ? null : onTap,
          style: ElevatedButton.styleFrom(
              backgroundColor: _green,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12)),
          icon: _busy
              ? const SizedBox(
                  height: 16,
                  width: 16,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.pin_rounded),
          label: Text(label),
        ),
      );

  Widget _row(IconData icon, String k, String v) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 16, color: scheme.onSurfaceVariant),
        const SizedBox(width: 8),
        SizedBox(
            width: 78,
            child: Text(k,
                style: TextStyle(
                    fontSize: 12.5,
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600))),
        Expanded(child: Text(v, style: const TextStyle(fontSize: 12.5))),
      ]),
    );
  }
}

/// Reason sheet for a driver who can't complete a delivery. A common reason can
/// be tapped, or free text entered. "Package already with me" forces a return.
class _FailureSheet extends StatefulWidget {
  const _FailureSheet();
  @override
  State<_FailureSheet> createState() => _FailureSheetState();
}

class _FailureSheetState extends State<_FailureSheet> {
  static const _reasons = [
    'Recipient not available',
    'Wrong / incomplete address',
    'Recipient refused delivery',
    'Could not verify recipient',
    'Safety concern',
  ];
  final _other = TextEditingController();
  String? _picked;
  bool _requiresReturn = false;

  @override
  void dispose() {
    _other.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.of(context).viewInsets.bottom;
    final navBar = MediaQuery.of(context).padding.bottom;
    final reason = (_picked == 'Other' ? _other.text.trim() : _picked) ?? '';
    final canSubmit = reason.isNotEmpty;
    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + navBar),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 14),
            const Text("Can't complete delivery",
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            Text('Tell the pharmacy what happened. No medication details needed.',
                style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
            const SizedBox(height: 14),
            for (final r in [..._reasons, 'Other'])
              InkWell(
                onTap: () => setState(() => _picked = r),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Icon(
                        _picked == r
                            ? Icons.radio_button_checked
                            : Icons.radio_button_unchecked,
                        color: _picked == r ? _green : Colors.grey,
                        size: 22,
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Text(r)),
                    ],
                  ),
                ),
              ),
            if (_picked == 'Other')
              TextField(
                controller: _other,
                autofocus: true,
                maxLength: 200,
                decoration: const InputDecoration(
                    labelText: 'Reason', border: OutlineInputBorder()),
                onChanged: (_) => setState(() {}),
              ),
            SwitchListTile(
              activeThumbColor: _green,
              contentPadding: EdgeInsets.zero,
              title: const Text('Package already collected (needs return)'),
              value: _requiresReturn,
              onChanged: (v) => setState(() => _requiresReturn = v),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: Colors.redAccent,
                    padding: const EdgeInsets.symmetric(vertical: 14)),
                onPressed: canSubmit
                    ? () => Navigator.pop(context,
                        (reason: reason, ret: _requiresReturn))
                    : null,
                child: const Text('Report'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
