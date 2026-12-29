import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../models/user/address_model.dart';
import '../../../../providers/auth_user/address_provider.dart';
import '../../models/pharmacy_models.dart';
import '../../providers/pharmacy_providers.dart';
import '../../providers/selected_pharmacy_provider.dart';
import '../../providers/otc_cart_provider.dart';
import 'pharmacy_ui.dart';
import 'pharmacy_orders_screen.dart';
import 'pharmacy_otc_screen.dart';
import 'pharmacy_return_screen.dart';
import 'pharmacy_insurance_screen.dart';
import 'pharmacy_select_screen.dart';
import 'pharmacy_rx_select_screen.dart';

/// HotBite Health & Pharmacy — multi-pharmacy customer home.
///
/// The customer first chooses which pharmacy to deal with (a horizontal rail +
/// "See all"), then everything on the screen — the "Send a prescription" CTA and
/// the over-the-counter shelf preview — is scoped to that pharmacy. All
/// prescription actions are gated on the backend `pharmacy_*` flags and pause
/// when the chosen pharmacy has no pharmacist on duty.
class PharmacyLandingScreen extends ConsumerWidget {
  const PharmacyLandingScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pharmaciesAsync = ref.watch(livePharmaciesProvider);
    final selected = ref.watch(selectedPharmacyProvider);
    final addr = ref.watch(selectedAddressProvider);
    final rxPaused = selected != null && !selected.acceptingOrders;

    const hPad = EdgeInsets.symmetric(horizontal: 16);
    final content = ListView(
      padding: EdgeInsets.zero,
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        _HomeHeader(
          addressLabel: addr?.label,
          showBack: !embedded,
          onSearch: () => _open(
              context,
              PharmacyOtcScreen(pharmacy: selected, focusSearch: true)),
        ),
        const SizedBox(height: 18),
        // Pharmacy picker rail.
        Padding(
          padding: hPad,
          child: _SectionHeader(
            title: 'Choose a pharmacy',
            action: 'See all',
            onAction: () => _open(context, const PharmacySelectScreen()),
          ),
        ),
        const SizedBox(height: 12),
        _PharmacyRail(
          async: pharmaciesAsync,
          selectedId: selected?.id,
          addr: addr,
          onSelect: (p) =>
              ref.read(selectedPharmacyIdProvider.notifier).select(p.id),
        ),
        const SizedBox(height: 18),
        // Send a prescription CTA (scoped to the chosen pharmacy).
        Padding(
          padding: hPad,
          child: _SendPrescriptionCta(
            pharmacyName: selected?.businessName,
            paused: rxPaused,
            onTap: selected == null
                ? null
                : () {
                    if (rxPaused) {
                      _open(context, const PharmacyRxSelectScreen());
                    } else {
                      _open(context, const PharmacyRxSelectScreen());
                    }
                  },
          ),
        ),
        const SizedBox(height: 22),
        // OTC shelf preview for the chosen pharmacy.
        if (selected != null) ...[
          Padding(
            padding: hPad,
            child: _OtcPreviewHeader(
              pharmacyName: selected.businessName,
              onSeeAll: () =>
                  _open(context, PharmacyOtcScreen(pharmacy: selected)),
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: hPad,
            child: _OtcPreview(pharmacy: selected),
          ),
          const SizedBox(height: 22),
        ],
        const Padding(padding: hPad, child: _ActivePrescriptions()),
        const SizedBox(height: 18),
        Padding(
          padding: hPad,
          child: _InsuranceRow(
            onTap: () => _open(context, const PharmacyInsuranceScreen()),
          ),
        ),
        const SizedBox(height: 16),
      ],
    );

    final refreshable = RefreshIndicator(
      color: Pharm.green,
      onRefresh: () async {
        ref.invalidate(livePharmaciesProvider);
        ref.invalidate(refillablePrescriptionsProvider);
        ref.invalidate(myPrescriptionsProvider);
        ref.invalidate(myPharmacyOrdersProvider);
        ref.invalidate(otcProductsProvider);
        await ref.read(livePharmaciesProvider.future);
      },
      child: content,
    );

    if (embedded) return Container(color: Pharm.cream, child: refreshable);
    final cartCount = ref.watch(otcCartProvider).fold<int>(0, (s, e) => s + e.qty);
    return PharmScaffold(
      body: refreshable,
      bottomBar: _BottomNav(
        cartCount: cartCount,
        onOrders: () =>
            _open(context, const PharmacyOrdersScreen(initialTab: 1)),
        onCart: () => openOtcCart(context, ref,
            storeName: selected?.businessName ?? 'Pharmacy'),
        onReturn: () => _open(context, const PharmacyReturnScreen()),
      ),
    );
  }

  void _open(BuildContext context, Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }
}

// ── Orange storefront header ─────────────────────────────────────────────────
class _HomeHeader extends StatelessWidget {
  const _HomeHeader(
      {required this.showBack, this.addressLabel, this.onSearch});
  final bool showBack;
  final String? addressLabel;
  final VoidCallback? onSearch;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Pharm.orange,
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(30),
          bottomRight: Radius.circular(30),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (showBack) ...[
                    const PharmBackButton(),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Deliver to ${addressLabel ?? 'your address'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 14, color: Pharm.ink),
                        ),
                        const SizedBox(height: 2),
                        const Text('Pharmacies', style: Pharm.h1),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              // Search field (opens the OTC search for the chosen pharmacy).
              Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: onSearch,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 18, vertical: 18),
                    child: Row(
                      children: [
                        Icon(Icons.search_rounded, color: Pharm.muted),
                        SizedBox(width: 10),
                        Text('Search pharmacies', style: Pharm.sub),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Pharmacy picker rail ─────────────────────────────────────────────────────
class _PharmacyRail extends StatelessWidget {
  const _PharmacyRail({
    required this.async,
    required this.selectedId,
    required this.addr,
    required this.onSelect,
  });
  final AsyncValue<List<Pharmacy>> async;
  final String? selectedId;
  final UserAddress? addr;
  final ValueChanged<Pharmacy> onSelect;

  @override
  Widget build(BuildContext context) {
    return async.when(
      loading: () => const SizedBox(
          height: 150, child: Center(child: CircularProgressIndicator())),
      error: (e, _) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Text('Could not load pharmacies.', style: Pharm.sub),
      ),
      data: (list) {
        if (list.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Text('No pharmacies available right now.', style: Pharm.sub),
          );
        }
        return SizedBox(
          height: 150,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) {
              final p = list[i];
              return _RailCard(
                pharmacy: p,
                selected: p.id == selectedId,
                distanceKm: pharmDistanceKm(
                    addr?.latitude, addr?.longitude, p.latitude, p.longitude),
                onTap: () => onSelect(p),
              );
            },
          ),
        );
      },
    );
  }
}

class _RailCard extends StatelessWidget {
  const _RailCard({
    required this.pharmacy,
    required this.selected,
    required this.distanceKm,
    required this.onTap,
  });
  final Pharmacy pharmacy;
  final bool selected;
  final double? distanceKm;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // The short name for the rail (first word, e.g. "Palm Court" → keep two).
    final name = pharmacy.businessName.replaceAll(' Pharmacy', '');
    return SizedBox(
      width: 160,
      child: Material(
        color: Pharm.card,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: selected ? Pharm.ink : Colors.transparent,
                width: selected ? 2 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(17)),
                  child: PharmAwningBand(
                      color: Pharm.awningFor(pharmacy.id), height: 48),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w900,
                                    color: Pharm.ink)),
                          ),
                          if (selected)
                            Container(
                              width: 22,
                              height: 22,
                              decoration: const BoxDecoration(
                                  color: Pharm.ink, shape: BoxShape.circle),
                              child: const Icon(Icons.check_rounded,
                                  color: Colors.white, size: 14),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        distanceKm != null
                            ? '${distanceKm!.toStringAsFixed(1)} km'
                            : (pharmacy.address ?? ''),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Pharm.sub,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        pharmacy.acceptingOrders
                            ? Pharm.etaRange(pharmacy.responseTargetMins)
                            : 'Closed',
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: pharmacy.acceptingOrders
                                ? Pharm.green
                                : const Color(0xFF9B2C2C)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Send a prescription CTA ──────────────────────────────────────────────────
class _SendPrescriptionCta extends StatelessWidget {
  const _SendPrescriptionCta(
      {required this.pharmacyName, required this.paused, required this.onTap});
  final String? pharmacyName;
  final bool paused;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Pharm.green,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Send a prescription',
                        style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            color: Colors.white)),
                    const SizedBox(height: 3),
                    Text(
                      paused
                          ? 'Paused — no pharmacist on duty right now'
                          : 'To ${pharmacyName ?? 'a pharmacy'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14, color: Colors.white70),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: Colors.white),
            ],
          ),
        ),
      ),
    );
  }
}

// ── OTC preview ──────────────────────────────────────────────────────────────
class _OtcPreviewHeader extends ConsumerWidget {
  const _OtcPreviewHeader(
      {required this.pharmacyName, required this.onSeeAll});
  final String pharmacyName;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(pharmacyName,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: Pharm.h2),
              const Text('No prescription needed', style: Pharm.sub),
            ],
          ),
        ),
        TextButton(
          onPressed: onSeeAll,
          child: const Text('See all',
              style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: Pharm.rust)),
        ),
      ],
    );
  }
}

class _OtcPreview extends ConsumerWidget {
  const _OtcPreview({required this.pharmacy});
  final Pharmacy pharmacy;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(pharmacyOtcProductsProvider(pharmacy.id));
    return async.when(
      loading: () => const SizedBox(
          height: 120, child: Center(child: CircularProgressIndicator())),
      error: (e, _) =>
          Text('Could not load products.', style: Pharm.sub),
      data: (all) {
        final products = all.take(4).toList();
        if (products.isEmpty) {
          return Text('No products listed yet.', style: Pharm.sub);
        }
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 14,
            crossAxisSpacing: 14,
            childAspectRatio: 0.74,
          ),
          itemCount: products.length,
          itemBuilder: (_, i) {
            final p = products[i];
            final id = p['id'].toString();
            final qty = ref.watch(otcCartProvider.select((c) =>
                c.fold<int>(0, (s, e) => e.id == id ? s + e.qty : s)));
            return PharmOtcProductCard(
              product: p,
              qty: qty,
              onAdd: () =>
                  addOtcProduct(context, ref, p, pharmacy.businessName),
              onRemove: () =>
                  ref.read(otcCartProvider.notifier).decrement(id),
            );
          },
        );
      },
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.action,
    required this.onAction,
  });
  final String title;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(title, style: Pharm.h2),
        TextButton(
          onPressed: onAction,
          child: Text(
            action,
            style: const TextStyle(
                fontSize: 15.5, fontWeight: FontWeight.w800, color: Pharm.rust),
          ),
        ),
      ],
    );
  }
}

// ── Active prescriptions (live, above Insurance) ─────────────────────────────
class _ActivePrescriptions extends ConsumerWidget {
  const _ActivePrescriptions();

  static const _active = {
    'submitted',
    'under_review',
    'info_required',
    'verification_pending',
    'verified',
    'quotation_issued',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(myPrescriptionsProvider);
    final items = (async.valueOrNull ?? const <Prescription>[])
        .where((p) => _active.contains(p.status))
        .toList();
    if (items.isEmpty) return const SizedBox.shrink();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionHeaderText('Your prescriptions'),
        const SizedBox(height: 12),
        for (final rx in items) ...[
          _ActiveRxCard(rx: rx),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

class _SectionHeaderText extends StatelessWidget {
  const _SectionHeaderText(this.title);
  final String title;
  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: Pharm.h2,
              strutStyle:
                  const StrutStyle(forceStrutHeight: true, height: 1.35),
            ),
          ),
        ],
      );
}

class _ActiveRxCard extends StatelessWidget {
  const _ActiveRxCard({required this.rx});
  final Prescription rx;

  @override
  Widget build(BuildContext context) {
    final quoteReady = rx.status == 'quotation_issued';
    void open() => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => quoteReady
                ? ApprovePayScreen(prescription: rx)
                : PrescriptionStatusScreen(prescription: rx),
          ),
        );
    return PharmCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: open,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    rx.referenceNo.isEmpty ? 'Prescription' : rx.referenceNo,
                    style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Pharm.ink),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: Pharm.successChip,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.check_circle_rounded,
                                  color: Pharm.green, size: 15),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  rx.statusLabel,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      color: Pharm.green),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (rx.pharmacyName != null) ...[
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            rx.pharmacyName!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Pharm.sub,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            if (quoteReady)
              TextButton(
                onPressed: open,
                child: const Text('Pay now',
                    style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w900,
                        color: Pharm.rust)),
              )
            else
              const Icon(Icons.chevron_right_rounded, color: Pharm.muted),
          ],
        ),
      ),
    );
  }
}

class _InsuranceRow extends StatelessWidget {
  const _InsuranceRow({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return Material(
      color: Pharm.card,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: const Padding(
          padding: EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(Icons.verified_user_rounded, color: Pharm.green, size: 24),
              SizedBox(width: 12),
              Expanded(
                child: Text('Insurance & benefits',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Pharm.ink)),
              ),
              Icon(Icons.chevron_right_rounded, color: Pharm.muted),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Bottom nav (standalone only) ─────────────────────────────────────────────
class _BottomNav extends StatelessWidget {
  const _BottomNav({
    required this.onOrders,
    required this.onCart,
    required this.onReturn,
    this.cartCount = 0,
  });
  final VoidCallback onOrders;
  final VoidCallback onCart;
  final VoidCallback onReturn;
  final int cartCount;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Pharm.cream,
        border: Border(top: BorderSide(color: Color(0x1A2A1710))),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _navItem(Icons.local_pharmacy_rounded, 'Pharmacy',
                  active: true, onTap: () {}),
              _navItem(Icons.receipt_long_rounded, 'Orders', onTap: onOrders),
              _navItem(Icons.shopping_cart_rounded, 'Cart',
                  onTap: onCart, badge: cartCount),
              _navItem(Icons.assignment_return_rounded, 'Return',
                  onTap: onReturn),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navItem(
    IconData icon,
    String label, {
    bool active = false,
    int badge = 0,
    required VoidCallback onTap,
  }) {
    final color = active ? Pharm.rust : Pharm.muted;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(icon, size: 24, color: color),
                if (badge > 0)
                  Positioned(
                    right: -8,
                    top: -6,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      constraints:
                          const BoxConstraints(minWidth: 17, minHeight: 17),
                      decoration: const BoxDecoration(
                        color: Color(0xFFEF4444),
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '$badge',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            height: 1),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                  fontSize: 12.5, fontWeight: FontWeight.w700, color: color),
            ),
          ],
        ),
      ),
    );
  }
}
