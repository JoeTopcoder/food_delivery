import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../models/user/address_model.dart';
import '../../../../providers/auth_user/address_provider.dart';
import '../../models/pharmacy_models.dart';
import '../../providers/pharmacy_providers.dart';
import '../../providers/selected_pharmacy_provider.dart';
import 'pharmacy_ui.dart';

/// "All pharmacies" — searchable, filterable list where the customer picks which
/// pharmacy to shop / order from. Selecting one updates the global selection and
/// returns to the caller. Closed pharmacies show their next opening instead of an
/// ETA and cannot be selected.
class PharmacySelectScreen extends ConsumerStatefulWidget {
  const PharmacySelectScreen({super.key});

  @override
  ConsumerState<PharmacySelectScreen> createState() =>
      _PharmacySelectScreenState();
}

class _PharmacySelectScreenState extends ConsumerState<PharmacySelectScreen> {
  String _query = '';
  bool _openOnly = false;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(livePharmaciesProvider);
    final selectedId = ref.watch(selectedPharmacyProvider)?.id;
    final addr = ref.watch(selectedAddressProvider);
    final areaLabel = (addr?.label ?? 'your area').trim();

    return PharmScaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const PharmBackButton(),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('All pharmacies', style: Pharm.h2),
                        Text('Near $areaLabel',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Pharm.sub),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _SearchField(
                hint: 'Pharmacy name or area',
                onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  PharmPill(
                      label: 'All',
                      selected: !_openOnly,
                      onTap: () => setState(() => _openOnly = false)),
                  const SizedBox(width: 10),
                  PharmPill(
                      label: 'Open now',
                      selected: _openOnly,
                      onTap: () => setState(() => _openOnly = true)),
                ],
              ),
              const SizedBox(height: 16),
              Expanded(
                child: async.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) =>
                      Center(child: Text('Could not load pharmacies.\n$e',
                          textAlign: TextAlign.center, style: Pharm.sub)),
                  data: (all) {
                    var list = all;
                    if (_openOnly) {
                      list = list.where((p) => p.acceptingOrders).toList();
                    }
                    if (_query.isNotEmpty) {
                      list = list.where((p) {
                        final hay =
                            '${p.businessName} ${p.address ?? ''}'.toLowerCase();
                        return hay.contains(_query);
                      }).toList();
                    }
                    if (list.isEmpty) {
                      return Center(
                        child: Text('No pharmacies match your search.',
                            style: Pharm.sub),
                      );
                    }
                    return ListView.separated(
                      padding: const EdgeInsets.only(bottom: 24),
                      itemCount: list.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (_, i) {
                        final p = list[i];
                        return PharmacyTile(
                          name: p.businessName,
                          subtitle: _subtitle(p, addr),
                          statusLine: p.acceptingOrders
                              ? Pharm.etaRange(p.responseTargetMins)
                              : 'Closed right now',
                          closed: !p.acceptingOrders,
                          color: Pharm.awningFor(p.id),
                          selected: p.id == selectedId,
                          onTap: () {
                            ref
                                .read(selectedPharmacyIdProvider.notifier)
                                .select(p.id);
                            Navigator.of(context).pop(p.id);
                          },
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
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

class _SearchField extends StatelessWidget {
  const _SearchField({required this.hint, required this.onChanged});
  final String hint;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) {
    return TextField(
      onChanged: onChanged,
      style: Pharm.body,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: Pharm.sub,
        filled: true,
        fillColor: Pharm.card,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Pharm.field),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Pharm.field),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Pharm.ink),
        ),
      ),
    );
  }
}
