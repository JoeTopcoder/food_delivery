import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../utils/app_feedback_widgets.dart';
import '../../../../utils/friendly_error.dart';
import '../../models/pharmacy_models.dart';
import '../../providers/pharmacy_providers.dart';

const _green = Color(0xFF0E9F6E);

/// Driver view of pharmacy deliveries. Minimal, PIN-less data (never
/// prescriptions, medication names, diagnoses or clinical notes). The driver
/// enters the pickup PIN (handed over at the pharmacy) and the delivery PIN
/// (given by the recipient); both are verified server-side.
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
            _actionButton('Confirm pickup (PIN)', () => _enterPin(pickup: true))
          else if (d.awaitingHandover)
            _actionButton('Confirm delivery (PIN)', () => _enterPin(pickup: false)),
        ],
      ),
    );
  }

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
