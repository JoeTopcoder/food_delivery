import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../providers/auth_user/address_provider.dart';
import '../../models/pharmacy_models.dart';
import '../../providers/pharmacy_providers.dart';
import 'pharmacy_ui.dart';
import 'pharmacy_upload_screen.dart';
import 'pharmacy_orders_screen.dart';
import 'pharmacy_refill_screen.dart';
import 'pharmacy_otc_screen.dart';
import 'pharmacy_insurance_screen.dart';

/// HotBite Health & Pharmacy — customer storefront (home).
///
/// Orange storefront header, a forest-green "Have a prescription?" card that
/// opens the upload wizard, a refill shortcut and an OTC category grid. All
/// prescription actions are gated on the backend `pharmacy_*` flags; the screen
/// only ever shows live pharmacies (RLS hides the rest). No medical data here.
class PharmacyLandingScreen extends ConsumerWidget {
  const PharmacyLandingScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pharmaciesAsync = ref.watch(livePharmaciesProvider);
    final refillAsync = ref.watch(refillablePrescriptionsProvider);
    final address = ref.watch(selectedAddressProvider);
    final pharmacy = pharmaciesAsync.valueOrNull?.isNotEmpty == true
        ? pharmaciesAsync.value!.first
        : null;
    final hasRefill = (refillAsync.valueOrNull ?? const []).isNotEmpty;

    // A flat ListView: every section is a direct child, so no inner Column ever
    // receives unbounded height (the fault that broke layout + scrolling before).
    const hPad = EdgeInsets.symmetric(horizontal: 16);
    final content = ListView(
      padding: EdgeInsets.zero,
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        _Header(
          pharmacy: pharmacy,
          showBack: !embedded,
          deliverLabel: address?.label,
          deliverAddress: address?.address,
          prescriptionCard: _PrescriptionCard(
              onSend: () => _open(context, PharmacyUploadScreen(pharmacy: pharmacy))),
        ),
        const SizedBox(height: 16),
        if (hasRefill) ...[
          Padding(
            padding: hPad,
            child: _RefillCard(
              patientName: refillAsync.value!.first.pharmacyName ?? 'Repeat prescription',
              onRefill: () => _open(context, const PharmacyRefillScreen()),
            ),
          ),
          const SizedBox(height: 20),
        ],
        Padding(
          padding: hPad,
          child: _SectionHeader(
            title: 'No prescription needed',
            action: 'See all',
            onAction: () => _open(context, const PharmacyOtcScreen()),
          ),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: hPad,
          child: _OtcGrid(
              onOpen: (title) => _open(context, PharmacyOtcScreen(title: title))),
        ),
        const SizedBox(height: 14),
        const Padding(padding: hPad, child: _ActivePrescriptions()),
        Padding(
          padding: hPad,
          child: _InsuranceRow(
              onTap: () => _open(context, const PharmacyInsuranceScreen())),
        ),
        const SizedBox(height: 16),
      ],
    );

    if (embedded) return Container(color: Pharm.cream, child: content);
    return PharmScaffold(
      body: content,
      bottomBar: _BottomNav(
        onOrders: () => _open(context, const PharmacyOrdersScreen(initialTab: 1)),
        onWallet: () => Navigator.of(context).pushNamed('/wallet'),
        onAccount: () => Navigator.of(context).maybePop(),
      ),
    );
  }

  void _open(BuildContext context, Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }
}

// ── Orange storefront header ─────────────────────────────────────────────────
class _Header extends StatelessWidget {
  const _Header({
    required this.pharmacy,
    required this.showBack,
    required this.prescriptionCard,
    this.deliverLabel,
    this.deliverAddress,
  });
  final Pharmacy? pharmacy;
  final bool showBack;
  final Widget prescriptionCard;
  final String? deliverLabel;
  final String? deliverAddress;

  @override
  Widget build(BuildContext context) {
    final name = pharmacy?.businessName ?? 'HotBite Pharmacy';
    final address = pharmacy?.address ?? 'Licensed partner pharmacy';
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
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (showBack) ...[const PharmBackButton(), const SizedBox(width: 12)],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Deliver to',
                            style: TextStyle(fontSize: 13.5, color: Pharm.ink)),
                        Text(
                          deliverLabel?.trim().isNotEmpty == true
                              ? deliverLabel!.trim()
                              : (deliverAddress?.trim().isNotEmpty == true
                                  ? deliverAddress!.trim()
                                  : 'Add your address'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w800, color: Pharm.ink),
                        ),
                        if (deliverLabel?.trim().isNotEmpty == true &&
                            deliverAddress?.trim().isNotEmpty == true)
                          Text(
                            deliverAddress!.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12.5, color: Pharm.ink),
                          ),
                      ],
                    ),
                  ),
                  const _CircleIcon(Icons.search_rounded),
                ],
              ),
              const SizedBox(height: 18),
              Text(name, style: Pharm.h1),
              const SizedBox(height: 4),
              Text(address, style: const TextStyle(fontSize: 15, color: Pharm.ink)),
              const SizedBox(height: 18),
              prescriptionCard,
            ],
          ),
        ),
      ),
    );
  }
}

class _CircleIcon extends StatelessWidget {
  const _CircleIcon(this.icon);
  final IconData icon;
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
      child: Icon(icon, size: 20, color: Pharm.ink),
    );
  }
}

// ── Green "Have a prescription?" card ────────────────────────────────────────
class _PrescriptionCard extends StatelessWidget {
  const _PrescriptionCard({required this.onSend});
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Pharm.green,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Center(
                  child: Text('Rx',
                      style: TextStyle(
                          fontSize: 26, fontWeight: FontWeight.w900, color: Pharm.green)),
                ),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Have a prescription?',
                        style: TextStyle(
                            fontSize: 20, fontWeight: FontWeight.w900, color: Colors.white)),
                    SizedBox(height: 4),
                    Text(
                      'Send a photo. A pharmacist checks and prices it before you pay.',
                      style: TextStyle(fontSize: 14, color: Colors.white, height: 1.3),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 56,
            child: Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: onSend,
                child: const Center(
                  child: Text('Send prescription',
                      style: TextStyle(
                          fontSize: 16.5, fontWeight: FontWeight.w800, color: Pharm.green)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Refill shortcut ──────────────────────────────────────────────────────────
class _RefillCard extends StatelessWidget {
  const _RefillCard({required this.patientName, required this.onRefill});
  final String patientName;
  final VoidCallback onRefill;

  @override
  Widget build(BuildContext context) {
    return PharmCard(
      padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
      child: Row(
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Repeat prescription ready',
                    style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: Pharm.ink)),
                SizedBox(height: 2),
                Text('Reorder from your prescription history',
                    style: TextStyle(fontSize: 13.5, color: Pharm.muted)),
              ],
            ),
          ),
          TextButton(
            onPressed: onRefill,
            child: const Text('Refill',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: Pharm.rust)),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.action, required this.onAction});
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
          child: Text(action,
              style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: Pharm.rust)),
        ),
      ],
    );
  }
}

// ── OTC category grid ────────────────────────────────────────────────────────
class _OtcGrid extends StatelessWidget {
  const _OtcGrid({required this.onOpen});
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    const cats = [
      ('Pain and fever', Icons.medication_rounded, Color(0xFFF59E0B)),
      ('Cold and flu', Icons.local_drink_rounded, Color(0xFFF08A3C)),
      ('First aid', Icons.healing_rounded, Color(0xFFF2A65A)),
      ('Mother and baby', Icons.child_friendly_rounded, Color(0xFFF07A2E)),
    ];
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 1.35,
      children: [
        for (final c in cats)
          Material(
            color: Pharm.card,
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => onOpen(c.$1),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(c.$2, size: 30, color: c.$3),
                    const Spacer(),
                    Text(c.$1,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800, color: Pharm.ink)),
                  ],
                ),
              ),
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
        const SizedBox(height: 16),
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
          Expanded(child: Text(title, style: Pharm.h2)),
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
                  Text(rx.referenceNo.isEmpty ? 'Prescription' : rx.referenceNo,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w800, color: Pharm.ink)),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      PharmChip(label: rx.statusLabel),
                      if (rx.pharmacyName != null) ...[
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(rx.pharmacyName!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Pharm.sub),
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
                        fontSize: 15.5, fontWeight: FontWeight.w900, color: Pharm.rust)),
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
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Pharm.ink)),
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
  const _BottomNav({required this.onOrders, required this.onWallet, required this.onAccount});
  final VoidCallback onOrders;
  final VoidCallback onWallet;
  final VoidCallback onAccount;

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
              _navItem(Icons.home_rounded, 'Home', active: true, onTap: () {}),
              _navItem(Icons.receipt_long_rounded, 'Orders', onTap: onOrders),
              _navItem(Icons.account_balance_wallet_rounded, 'Wallet', onTap: onWallet),
              _navItem(Icons.person_rounded, 'Account', onTap: onAccount),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navItem(IconData icon, String label, {bool active = false, required VoidCallback onTap}) {
    final color = active ? Pharm.rust : Pharm.muted;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 24, color: color),
            const SizedBox(height: 4),
            Text(label,
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: color)),
          ],
        ),
      ),
    );
  }
}
