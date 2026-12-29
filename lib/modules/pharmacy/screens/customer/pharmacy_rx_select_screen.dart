import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../models/user/address_model.dart';
import '../../../../providers/auth_user/address_provider.dart';
import '../../models/pharmacy_models.dart';
import '../../providers/pharmacy_providers.dart';
import '../../providers/selected_pharmacy_provider.dart';
import 'pharmacy_ui.dart';
import 'pharmacy_upload_screen.dart';

/// "Send a prescription — which pharmacy should fill it?"
///
/// The customer picks exactly one pharmacy; the prescription is sent only to it.
/// Continuing opens the upload wizard bound to that pharmacy. A pharmacy that
/// isn't accepting prescriptions (closed / no pharmacist on duty) can't be
/// chosen.
class PharmacyRxSelectScreen extends ConsumerStatefulWidget {
  const PharmacyRxSelectScreen({super.key});

  @override
  ConsumerState<PharmacyRxSelectScreen> createState() =>
      _PharmacyRxSelectScreenState();
}

class _PharmacyRxSelectScreenState
    extends ConsumerState<PharmacyRxSelectScreen> {
  String? _chosenId;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(livePharmaciesProvider);
    final addr = ref.watch(selectedAddressProvider);
    // Default the choice to the globally-selected pharmacy the first time.
    _chosenId ??= ref.read(selectedPharmacyProvider)?.id;

    return PharmScaffold(
      body: SafeArea(
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(
              child: Text('Could not load pharmacies.\n$e',
                  textAlign: TextAlign.center, style: Pharm.sub)),
          data: (list) {
            if (list.isEmpty) {
              return const Center(
                  child: Text('No pharmacies available right now.',
                      style: Pharm.sub));
            }
            Pharmacy chosen = list.firstWhere((p) => p.id == _chosenId,
                orElse: () => list.first);
            final canContinue = chosen.acceptingOrders;
            final firstWord = chosen.businessName.trim().split(' ').first;
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Row(
                    children: [
                      const PharmBackButton(),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Send a prescription', style: Pharm.h2),
                            Text('Which pharmacy should fill it?',
                                style: Pharm.sub),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    children: [
                      for (final p in list) ...[
                        PharmacyTile(
                          name: p.businessName,
                          subtitle: _subtitle(p, addr),
                          statusLine: p.acceptingOrders
                              ? Pharm.etaRange(p.responseTargetMins)
                              : 'Not taking prescriptions now',
                          closed: !p.acceptingOrders,
                          color: Pharm.awningFor(p.id),
                          selected: p.id == chosen.id,
                          onTap: () => setState(() => _chosenId = p.id),
                        ),
                        const SizedBox(height: 12),
                      ],
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: Pharm.successChip,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text.rich(
                          TextSpan(
                            style: const TextStyle(
                                fontSize: 15.5,
                                color: Pharm.greenDeep,
                                height: 1.4),
                            children: [
                              TextSpan(
                                text: 'Only ${chosen.businessName} will see it. ',
                                style:
                                    const TextStyle(fontWeight: FontWeight.w900),
                              ),
                              const TextSpan(
                                text:
                                    'If they cannot fill it, you can choose another '
                                    'pharmacy. Nothing is sent to anyone else '
                                    'without asking you.',
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                    child: PharmPrimaryButton(
                      label: 'Continue with $firstWord',
                      color: Pharm.green,
                      onPressed: canContinue
                          ? () {
                              ref
                                  .read(selectedPharmacyIdProvider.notifier)
                                  .select(chosen.id);
                              Navigator.of(context).pushReplacement(
                                MaterialPageRoute(
                                  builder: (_) =>
                                      PharmacyUploadScreen(pharmacy: chosen),
                                ),
                              );
                            }
                          : null,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  String _subtitle(Pharmacy p, UserAddress? addr) {
    final dist = pharmDistanceKm(
        addr?.latitude, addr?.longitude, p.latitude, p.longitude);
    final where = (p.address ?? '').trim();
    if (dist != null) {
      final d = '${dist.toStringAsFixed(1)} km';
      return where.isEmpty ? d : '$where · $d';
    }
    return where.isEmpty ? 'Licensed partner pharmacy' : where;
  }
}
