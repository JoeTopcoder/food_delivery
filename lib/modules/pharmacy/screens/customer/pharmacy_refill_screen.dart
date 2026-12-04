import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../utils/app_feedback_widgets.dart';
import '../../../../utils/friendly_error.dart';
import '../../models/pharmacy_models.dart';
import '../../providers/pharmacy_providers.dart';

const _green = Color(0xFF0E9F6E);

/// Request a refill from a prior completed prescription. A refill is still a
/// pharmacist review request (never auto-dispensed) — it returns to the queue.
class PharmacyRefillScreen extends ConsumerWidget {
  const PharmacyRefillScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(refillablePrescriptionsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Request a Refill'),
        backgroundColor: _green,
        foregroundColor: Colors.white,
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(refillablePrescriptionsProvider.future),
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
                Icon(Icons.refresh_rounded, size: 48, color: Colors.grey),
                SizedBox(height: 12),
                Center(child: Text('No completed prescriptions to refill yet.')),
              ]);
            }
            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) => _RefillCard(prescription: list[i]),
            );
          },
        ),
      ),
    );
  }
}

class _RefillCard extends ConsumerStatefulWidget {
  const _RefillCard({required this.prescription});
  final Prescription prescription;
  @override
  ConsumerState<_RefillCard> createState() => _RefillCardState();
}

class _RefillCardState extends ConsumerState<_RefillCard> {
  bool _busy = false;

  Future<void> _request() async {
    setState(() => _busy = true);
    try {
      final rx =
          await ref.read(pharmacyServiceProvider).requestRefill(widget.prescription.id);
      if (mounted) {
        AppSnackbar.success(context, 'Refill requested — ${rx.referenceNo}');
        ref.invalidate(myPrescriptionsProvider);
      }
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.prescription;
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(p.referenceNo,
                  style: const TextStyle(fontWeight: FontWeight.w800)),
              Text(p.pharmacyName ?? 'Pharmacy',
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
            ],
          ),
        ),
        ElevatedButton(
          onPressed: _busy ? null : _request,
          style: ElevatedButton.styleFrom(
              backgroundColor: _green, foregroundColor: Colors.white),
          child: _busy
              ? const SizedBox(
                  height: 16,
                  width: 16,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white))
              : const Text('Refill'),
        ),
      ]),
    );
  }
}
