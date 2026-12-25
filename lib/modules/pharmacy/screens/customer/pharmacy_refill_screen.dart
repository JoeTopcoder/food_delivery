import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../utils/app_feedback_widgets.dart';
import '../../../../utils/friendly_error.dart';
import '../../models/pharmacy_models.dart';
import '../../providers/pharmacy_providers.dart';
import 'pharmacy_ui.dart';

/// Request a refill from a prior completed prescription. A refill is still a
/// pharmacist review request (never auto-dispensed) — it returns to the queue.
class PharmacyRefillScreen extends ConsumerWidget {
  const PharmacyRefillScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(refillablePrescriptionsProvider);
    return PharmScaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
              child: Row(children: const [
                PharmBackButton(),
                SizedBox(width: 12),
                Text('Refills', style: Pharm.h2),
              ]),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () => ref.refresh(refillablePrescriptionsProvider.future),
                child: async.when(
                  loading: () => const Center(child: CircularProgressIndicator(color: Pharm.green)),
                  error: (e, _) => ListView(children: [
                    const SizedBox(height: 80),
                    Center(child: Text('Could not load: $e', style: Pharm.sub)),
                  ]),
                  data: (list) {
                    return ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      children: [
                        if (list.isEmpty)
                          const Padding(
                            padding: EdgeInsets.only(top: 80),
                            child: Column(children: [
                              Icon(Icons.refresh_rounded, size: 52, color: Pharm.muted),
                              SizedBox(height: 14),
                              Center(child: Text('No repeat prescriptions yet', style: Pharm.title)),
                              SizedBox(height: 4),
                              Center(
                                child: Text('Completed prescriptions you can reorder show here.',
                                    textAlign: TextAlign.center, style: Pharm.sub),
                              ),
                            ]),
                          )
                        else
                          for (final rx in list) ...[
                            _RefillCard(prescription: rx),
                            const SizedBox(height: 14),
                          ],
                        if (list.isNotEmpty)
                          const Padding(
                            padding: EdgeInsets.fromLTRB(4, 6, 4, 0),
                            child: Text(
                              'A pharmacist checks every refill before it is packed. '
                              'A reminder never places an order by itself.',
                              style: Pharm.sub,
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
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
      final rx = await ref.read(pharmacyServiceProvider).requestRefill(widget.prescription.id);
      if (mounted) {
        AppSnackbar.success(context, 'Refill requested — ${rx.referenceNo}');
        ref.invalidate(myPrescriptionsProvider);
        ref.invalidate(refillablePrescriptionsProvider);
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
    return PharmCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(p.pharmacyName ?? 'Repeat prescription',
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: Pharm.ink)),
          const SizedBox(height: 2),
          Text('Reference ${p.referenceNo}', style: Pharm.sub),
          const SizedBox(height: 16),
          PharmPrimaryButton(
            label: 'Request refill',
            busy: _busy,
            onPressed: _busy ? null : _request,
          ),
        ],
      ),
    );
  }
}
