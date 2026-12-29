import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../../../providers/auth_user/auth_provider.dart';
import '../../../../providers/comms/chat_provider.dart';
import '../../../../utils/app_feedback_widgets.dart';
import '../../../../utils/friendly_error.dart';
import '../../models/pharmacy_models.dart';
import '../../providers/pharmacy_providers.dart';
import '../../../../screens/restaurant/orders/barcode_scan_screen.dart';
import '../customer/pharmacy_orders_screen.dart' show pharmacyMoney;
import 'pharmacy_products_screen.dart';
import 'shift/pharmacist_shift_flow.dart';

// ── Pharmacist console palette (matches the brand mockups) ───────────────────
class _Pc {
  static const bg = Color(0xFFEFF3F0);
  static const panel = Color(0xFF0E4D38); // deep green cards/headers
  static const brand = Color(0xFF13694F); // primary buttons / active nav
  static const ink = Color(0xFF14201A);
  static const muted = Color(0xFF6B7B73);
  static const line = Color(0xFFE2E8E4);
  static const accent = Color(0xFFE2601C); // orange seal / hand-over
  static const accentSoft = Color(0xFFF6D9A6);
  static const paidBg = Color(0xFFD5E8DD);
  static const allergyBg = Color(0xFFFBE3E1);
  static const allergyText = Color(0xFFB3261E);
  static const warnBg = Color(0xFFFAE6D2);
  static const warnText = Color(0xFFB3540E);
}

final selectedPharmacyIdProvider = StateProvider.autoDispose<String?>((_) => null);

/// Pharmacy-side console — a 5-tab store app (Orders · Returns · Products ·
/// Hours · Payouts). Only a pharmacist (owner/manager) reaches it; clinical
/// actions are enforced server-side on verified-pharmacist identity.
class PharmacyDashboardScreen extends ConsumerWidget {
  const PharmacyDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gate = ref.watch(managesPharmacyProvider);
    return gate.when(
      loading: () => const Scaffold(
          backgroundColor: _Pc.bg,
          body: Center(child: CircularProgressIndicator())),
      error: (e, _) =>
          Scaffold(backgroundColor: _Pc.bg, body: Center(child: Text('$e'))),
      data: (ok) => ok ? const _Gate() : const _NotPharmacist(),
    );
  }
}

class _Gate extends ConsumerWidget {
  const _Gate();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(myPharmaciesProvider);
    return async.when(
      loading: () => const Scaffold(
          backgroundColor: _Pc.bg,
          body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(
          backgroundColor: _Pc.bg, body: Center(child: Text('Could not load: $e'))),
      data: (pharmacies) {
        if (pharmacies.isEmpty) {
          return const _NotPharmacist();
        }
        final selId = ref.watch(selectedPharmacyIdProvider);
        final pharmacy = pharmacies.firstWhere((p) => p.id == selId,
            orElse: () => pharmacies.first);
        return PharmacistShiftGate(
            pharmacy: pharmacy, child: _Shell(pharmacy: pharmacy));
      },
    );
  }
}

// ── Bottom-nav shell ─────────────────────────────────────────────────────────
class _Shell extends ConsumerStatefulWidget {
  const _Shell({required this.pharmacy});
  final Pharmacy pharmacy;
  @override
  ConsumerState<_Shell> createState() => _ShellState();
}

class _ShellState extends ConsumerState<_Shell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final p = widget.pharmacy;
    final tabs = [
      _OrdersTab(pharmacy: p),
      _ReturnsTab(pharmacy: p),
      _ProductsTab(pharmacy: p),
      _HoursTab(pharmacy: p),
      _PayoutsTab(pharmacy: p),
    ];
    return Scaffold(
      backgroundColor: _Pc.bg,
      body: SafeArea(bottom: false, child: IndexedStack(index: _tab, children: tabs)),
      bottomNavigationBar: _BottomNav(
        index: _tab,
        onTap: (i) => setState(() => _tab = i),
      ),
    );
  }
}

class _BottomNav extends StatelessWidget {
  const _BottomNav({required this.index, required this.onTap});
  final int index;
  final ValueChanged<int> onTap;

  static const _items = [
    (Icons.receipt_long_outlined, 'Orders'),
    (Icons.u_turn_left_rounded, 'Returns'),
    (Icons.medication_outlined, 'Products'),
    (Icons.schedule_outlined, 'Hours'),
    (Icons.credit_card_outlined, 'Payouts'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: _Pc.line)),
      ),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            for (int i = 0; i < _items.length; i++)
              Expanded(
                child: _NavItem(
                  icon: _items[i].$1,
                  label: _items[i].$2,
                  active: index == i,
                  onTap: () => onTap(i),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem(
      {required this.icon,
      required this.label,
      required this.active,
      required this.onTap});
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: active ? _Pc.brand : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22, color: active ? Colors.white : _Pc.ink),
            const SizedBox(height: 4),
            Text(label,
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: active ? Colors.white : _Pc.ink)),
          ],
        ),
      ),
    );
  }
}

// ── Shared screen scaffolding ────────────────────────────────────────────────
class _TabHeader extends StatelessWidget {
  const _TabHeader({required this.title, required this.subtitle, this.trailing});
  final String title;
  final String subtitle;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 30, fontWeight: FontWeight.w900, color: _Pc.ink)),
                const SizedBox(height: 2),
                Text(subtitle,
                    style: const TextStyle(fontSize: 15, color: _Pc.muted)),
              ],
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

Widget _whiteCard(Widget child, {EdgeInsets? padding}) => Container(
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _Pc.line),
      ),
      child: child,
    );

// ═════════════════════════════════════════════════════════════════════════════
// ORDERS TAB
// ═════════════════════════════════════════════════════════════════════════════
class _OrdersTab extends ConsumerStatefulWidget {
  const _OrdersTab({required this.pharmacy});
  final Pharmacy pharmacy;
  @override
  ConsumerState<_OrdersTab> createState() => _OrdersTabState();
}

class _OrdersTabState extends ConsumerState<_OrdersTab> {
  int _seg = 0; // 0 Check, 1 Customer, 2 Pack, 3 Driver
  bool _togglingOpen = false;

  Future<void> _toggleOpen(bool currentlyOpen) async {
    if (_togglingOpen) return;
    setState(() => _togglingOpen = true);
    try {
      await ref
          .read(pharmacyServiceProvider)
          .setAcceptingOrders(widget.pharmacy.id, !currentlyOpen);
      ref.invalidate(myPharmaciesProvider);
      if (mounted) {
        AppSnackbar.success(
            context, !currentlyOpen ? 'Now open for orders' : 'Closed for orders');
      }
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _togglingOpen = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.pharmacy;
    final queue = ref.watch(reviewQueueProvider(p.id));
    final orders = ref.watch(ordersToPrepareProvider(p.id));
    final drivers = ref.watch(unassignedDeliveriesProvider(p.id));
    final done = ref.watch(completedTodayProvider(p.id));

    List<Prescription> check = const [];
    List<Prescription> customer = const [];
    queue.whenData((list) {
      check = list
          .where((r) => const {
                'submitted',
                'under_review',
                'verification_pending',
                'verified'
              }.contains(r.status))
          .toList();
      customer = list
          .where((r) =>
              const {'info_required', 'quotation_issued'}.contains(r.status))
          .toList();
    });
    final packList = orders.valueOrNull ?? const [];
    final driverList = drivers.valueOrNull ?? const [];
    final doneList = done.valueOrNull ?? const [];

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(reviewQueueProvider(p.id));
        ref.invalidate(ordersToPrepareProvider(p.id));
        ref.invalidate(unassignedDeliveriesProvider(p.id));
        ref.invalidate(completedTodayProvider(p.id));
      },
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          _TabHeader(
            title: 'Orders',
            subtitle: _friendlyNow(),
            trailing: InkWell(
              borderRadius: BorderRadius.circular(22),
              onTap: _togglingOpen ? null : () => _toggleOpen(p.acceptingOrders),
              child: _StatusPill(open: p.acceptingOrders),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: _Segmented(
              index: _seg,
              onTap: (i) => setState(() => _seg = i),
              items: [
                ('Check', check.length),
                ('Customer', customer.length),
                ('Pack', packList.length),
                ('Driver', driverList.length),
                ('Done', doneList.length),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: _segBody(
                check, customer, packList, driverList, doneList, queue, orders, done),
          ),
        ],
      ),
    );
  }

  Widget _segBody(
    List<Prescription> check,
    List<Prescription> customer,
    List<PharmacyOrder> pack,
    List<Map<String, dynamic>> driver,
    List<PharmacyOrder> doneList,
    AsyncValue queue,
    AsyncValue orders,
    AsyncValue done,
  ) {
    switch (_seg) {
      case 0:
        if (queue.isLoading) return const _Loading();
        if (check.isEmpty) return const _EmptyCard('Nothing to check right now.');
        return Column(
            children: [for (final r in check) _CheckCard(prescription: r, pharmacy: widget.pharmacy)]);
      case 1:
        if (customer.isEmpty) {
          return const _EmptyCard('No orders waiting on a customer.');
        }
        return Column(
            children: [
              for (final r in customer)
                _CustomerCard(prescription: r, pharmacy: widget.pharmacy)
            ]);
      case 2:
        if (orders.isLoading) return const _Loading();
        if (pack.isEmpty) return const _EmptyCard('Nothing to pack.');
        return Column(
            children: [for (final o in pack) _PackCard(order: o, pharmacy: widget.pharmacy)]);
      case 3:
        if (driver.isEmpty) return const _EmptyCard('No orders waiting for a driver.');
        return Column(
            children: [for (final d in driver) _DriverCard(delivery: d, pharmacy: widget.pharmacy)]);
      default:
        if (done.isLoading) return const _Loading();
        if (doneList.isEmpty) {
          return const _EmptyCard('No completed orders yet today.');
        }
        final total = doneList.fold<int>(0, (s, o) => s + o.totalCents);
        return Column(children: [
          _whiteCard(Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('${doneList.length} delivered today',
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800, color: _Pc.ink)),
              Text(pharmacyMoney(total),
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w900, color: _Pc.ink)),
            ],
          )),
          const SizedBox(height: 12),
          for (final o in doneList) _CompletedCard(order: o),
        ]);
    }
  }
}

class _CompletedCard extends StatelessWidget {
  const _CompletedCard({required this.order});
  final PharmacyOrder order;
  @override
  Widget build(BuildContext context) {
    final t = order.deliveredAt?.toLocal();
    final time = t == null
        ? ''
        : '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: _whiteCard(Row(children: [
        const Icon(Icons.check_circle_rounded, color: _Pc.brand, size: 22),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(order.referenceNo,
                style: const TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w800, color: _Pc.ink)),
            if (time.isNotEmpty)
              Text('Delivered $time',
                  style: const TextStyle(fontSize: 12.5, color: _Pc.muted)),
          ]),
        ),
        Text(pharmacyMoney(order.totalCents),
            style: const TextStyle(
                fontSize: 15, fontWeight: FontWeight.w900, color: _Pc.ink)),
      ])),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.open});
  final bool open;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      decoration: BoxDecoration(
          color: open ? _Pc.paidBg : _Pc.line,
          borderRadius: BorderRadius.circular(22)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(
                color: open ? _Pc.brand : _Pc.muted, shape: BoxShape.circle)),
        const SizedBox(width: 7),
        Text(open ? 'Open' : 'Closed',
            style: TextStyle(
                fontWeight: FontWeight.w800,
                color: open ? _Pc.brand : _Pc.muted)),
      ]),
    );
  }
}

class _Segmented extends StatelessWidget {
  const _Segmented(
      {required this.index, required this.onTap, required this.items});
  final int index;
  final ValueChanged<int> onTap;
  final List<(String, int)> items;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
          color: _Pc.line.withValues(alpha: 0.7),
          borderRadius: BorderRadius.circular(14)),
      child: Row(
        children: [
          for (int i = 0; i < items.length; i++)
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => onTap(i),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: index == i ? _Pc.brand : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    children: [
                      Text('${items[i].$2}',
                          style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w900,
                              color: index == i ? Colors.white : _Pc.ink)),
                      Text(items[i].$1,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: index == i ? Colors.white : _Pc.ink)),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CheckCard extends ConsumerWidget {
  const _CheckCard({required this.prescription, required this.pharmacy});
  final Prescription prescription;
  final Pharmacy pharmacy;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = prescription;
    final name = (r.patientName?.trim().isNotEmpty ?? false)
        ? r.patientName!.trim()
        : r.referenceNo;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: _whiteCard(Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w800, color: _Pc.ink)),
                const SizedBox(height: 4),
                Text(r.statusLabel,
                    style: const TextStyle(fontSize: 14, color: _Pc.ink)),
                const SizedBox(height: 2),
                Text('${r.referenceNo}, ${_ago(r.submittedAt)}',
                    style: const TextStyle(fontSize: 13, color: _Pc.muted)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          _GreenButton(
            label: 'Check',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ReviewWizardScreen(
                    prescriptionId: r.id, pharmacyId: pharmacy.id),
              ),
            ).then((_) {
              ref.invalidate(reviewQueueProvider(pharmacy.id));
              ref.invalidate(ordersToPrepareProvider(pharmacy.id));
            }),
          ),
        ],
      )),
    );
  }
}

class _CustomerCard extends ConsumerWidget {
  const _CustomerCard({required this.prescription, required this.pharmacy});
  final Prescription prescription;
  final Pharmacy pharmacy;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = prescription;
    final name = (r.patientName?.trim().isNotEmpty ?? false)
        ? r.patientName!.trim()
        : r.referenceNo;
    // Tappable: re-open the review wizard so the pharmacist can take the next
    // action on an order that's waiting on the customer — continue the review
    // and (re-)send the price once the customer has replied.
    void open() => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ReviewWizardScreen(
                prescriptionId: r.id, pharmacyId: pharmacy.id),
          ),
        ).then((_) {
          ref.invalidate(reviewQueueProvider(pharmacy.id));
          ref.invalidate(ordersToPrepareProvider(pharmacy.id));
        });
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: open,
          child: _whiteCard(Row(children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: _Pc.ink)),
                  const SizedBox(height: 4),
                  Text('${r.referenceNo}, ${_ago(r.submittedAt)}',
                      style: const TextStyle(fontSize: 13, color: _Pc.muted)),
                ],
              ),
            ),
            _Chip(
                label: r.status == 'quotation_issued' ? 'Price sent' : 'Waiting',
                bg: _Pc.warnBg,
                fg: _Pc.warnText),
            const SizedBox(width: 6),
            const Icon(Icons.chevron_right_rounded, color: _Pc.muted),
          ])),
        ),
      ),
    );
  }
}

class _PackCard extends ConsumerWidget {
  const _PackCard({required this.order, required this.pharmacy});
  final PharmacyOrder order;
  final Pharmacy pharmacy;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: _whiteCard(Row(children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(order.referenceNo,
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800, color: _Pc.ink)),
              const SizedBox(height: 4),
              Text('${order.statusLabel} · ${pharmacyMoney(order.totalCents)}',
                  style: const TextStyle(fontSize: 13, color: _Pc.muted)),
            ],
          ),
        ),
        _GreenButton(
          label: 'Pack',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) =>
                  PackHandoverScreen(order: order, pharmacyId: pharmacy.id),
            ),
          ).then((_) => ref.invalidate(ordersToPrepareProvider(pharmacy.id))),
        ),
      ])),
    );
  }
}

class _DriverCard extends ConsumerStatefulWidget {
  const _DriverCard({required this.delivery, required this.pharmacy});
  final Map<String, dynamic> delivery;
  final Pharmacy pharmacy;
  @override
  ConsumerState<_DriverCard> createState() => _DriverCardState();
}

class _DriverCardState extends ConsumerState<_DriverCard> {
  bool _busy = false;

  Future<void> _assign() async {
    final svc = ref.read(pharmacyServiceProvider);
    List<Map<String, dynamic>> drivers;
    try {
      drivers = await svc.availableDrivers();
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
      return;
    }
    if (!mounted) return;
    if (drivers.isEmpty) {
      AppSnackbar.info(context, 'No approved drivers available.');
      return;
    }
    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Assign a driver',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ),
          for (final dr in drivers)
            ListTile(
              leading: Icon(Icons.delivery_dining_rounded,
                  color: dr['is_online'] == true ? _Pc.brand : Colors.grey),
              title: Text((dr['full_name'] ?? 'Driver').toString()),
              subtitle: Text(dr['is_online'] == true ? 'Online' : 'Offline'),
              onTap: () => Navigator.pop(ctx, dr['user_id'].toString()),
            ),
        ]),
      ),
    );
    if (picked == null) return;
    setState(() => _busy = true);
    try {
      await svc.assignDriver(widget.delivery['id'].toString(), picked);
      if (mounted) AppSnackbar.success(context, 'Driver assigned');
      ref.invalidate(unassignedDeliveriesProvider(widget.pharmacy.id));
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmPickup() async {
    final pin = await _askPickupPin();
    if (pin == null || pin.isEmpty) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(pharmacyServiceProvider)
          .confirmPickupAsPharmacy(widget.delivery['id'].toString(), pin);
      if (mounted) AppSnackbar.success(context, 'Pickup confirmed');
      ref.invalidate(unassignedDeliveriesProvider(widget.pharmacy.id));
    } catch (e) {
      final msg = friendlyError(e);
      if (mounted) {
        AppSnackbar.error(
            context, msg.contains('bad_pin') ? 'Incorrect code' : msg);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _askPickupPin() {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm driver pickup'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Ask the driver for their pickup code and enter it here.',
              style: TextStyle(fontSize: 13)),
          const SizedBox(height: 12),
          TextField(
            controller: ctrl,
            keyboardType: TextInputType.number,
            autofocus: true,
            decoration: const InputDecoration(
                labelText: 'Driver pickup code', border: OutlineInputBorder()),
          ),
        ]),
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
    final ref0 = (d['pharmacy_orders'] is Map)
        ? d['pharmacy_orders']['reference_no']?.toString()
        : null;
    final status = (d['status'] ?? 'unassigned').toString();
    final assigned = status == 'assigned' || status == 'arrived_pickup';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: _whiteCard(Row(children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(ref0 ?? 'Order',
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800, color: _Pc.ink)),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                    assigned
                        ? 'Driver assigned — enter their code to release'
                        : 'Waiting for a driver',
                    style: const TextStyle(fontSize: 13, color: _Pc.muted)),
              ),
            ],
          ),
        ),
        _GreenButton(
          label: _busy ? '…' : (assigned ? 'Confirm pickup' : 'Assign'),
          onTap: _busy ? null : (assigned ? _confirmPickup : _assign),
        ),
      ])),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// REVIEW WIZARD  (Check → Review → Medicines & price → send)
// ═════════════════════════════════════════════════════════════════════════════
class ReviewWizardScreen extends ConsumerStatefulWidget {
  const ReviewWizardScreen(
      {super.key, required this.prescriptionId, required this.pharmacyId});
  final String prescriptionId;
  final String pharmacyId;
  @override
  ConsumerState<ReviewWizardScreen> createState() => _ReviewWizardScreenState();
}

class _MedDraft {
  final nameCtrl = TextEditingController();
  final doseCtrl = TextEditingController();
  final qtyCtrl = TextEditingController(text: '30');
  final priceCtrl = TextEditingController();
  void dispose() {
    nameCtrl.dispose();
    doseCtrl.dispose();
    qtyCtrl.dispose();
    priceCtrl.dispose();
  }
}

class _ReviewWizardScreenState extends ConsumerState<ReviewWizardScreen> {
  int _step = 0; // 0 review, 1 medicines
  int _page = 0;
  int _turns = 0;
  final _reviewChecks = <String, bool>{
    'Doctor, signature and date are valid': false,
    'Not filled before, here or elsewhere': false,
    'Not a controlled drug': false,
  };
  final List<_MedDraft> _meds = [_MedDraft()];
  final _medChecks = <String, bool>{
    'Allergy and interactions checked': false,
    'Driver must collect the paper original': false,
  };
  bool _busy = false;
  bool _calling = false;

  @override
  void dispose() {
    for (final m in _meds) {
      m.dispose();
    }
    super.dispose();
  }

  // Place an in-app voice call to the customer (account holder) through the
  // HotBite call system — same Agora pipeline the driver/customer use. The
  // prescription id doubles as the call's order ref; initiate_call tolerates a
  // non-order id and simply creates an unlinked call.
  Future<void> _callCustomer(Map<String, dynamic> d) async {
    if (_calling) return;
    final customerId = (d['customer_id'] ?? '').toString();
    if (customerId.isEmpty) {
      AppSnackbar.warning(context, 'No customer account on this prescription.');
      return;
    }
    final patient = (d['patient'] is Map)
        ? Map<String, dynamic>.from(d['patient'])
        : <String, dynamic>{};
    final name = (patient['full_name'] ?? 'Customer').toString();
    setState(() => _calling = true);
    try {
      final call = await ref.read(chatServiceProvider).initiateCall(
            orderId: widget.prescriptionId,
            receiverId: customerId,
          );
      if (!mounted) return;
      Navigator.pushNamed(context, '/call', arguments: {
        'call': call,
        'isCaller': true,
        'otherPartyName': name,
      });
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _calling = false);
    }
  }

  int get _total {
    var c = 0;
    for (final m in _meds) {
      final q = int.tryParse(m.qtyCtrl.text.trim()) ?? 0;
      final p = double.tryParse(m.priceCtrl.text.trim()) ?? 0;
      c += (q * p * 100).round();
    }
    return c;
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(prescriptionDetailProvider(widget.prescriptionId));
    return Scaffold(
      backgroundColor: _Pc.bg,
      body: SafeArea(
        child: async.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('Could not load: $e')),
          data: (d) => _step == 0 ? _review(d) : _medicines(d),
        ),
      ),
    );
  }

  // ── patient header shared by both steps ──
  Widget _topBar(Map<String, dynamic> d, {required int step}) {
    final patient = (d['patient'] is Map)
        ? Map<String, dynamic>.from(d['patient'])
        : <String, dynamic>{};
    final name = (patient['full_name'] ?? 'Patient').toString();
    final age = _ageFrom(patient['date_of_birth']);
    final ref0 = (d['reference_no'] ?? '').toString();
    final allergy = (d['allergies'] ?? patient['allergies'] ?? '')
        .toString()
        .trim();
    final title = step == 0
        ? (age == null ? name : '$name, $age')
        : 'Medicines and price';
    final sub = step == 0
        ? ref0
        : (allergy.isNotEmpty ? '$name, allergy: $allergy' : name);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 16, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _BackCircle(onTap: () {
            if (step == 1) {
              setState(() => _step = 0);
            } else {
              Navigator.maybePop(context);
            }
          }),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 26, fontWeight: FontWeight.w900, color: _Pc.ink)),
                const SizedBox(height: 2),
                Text(sub, style: const TextStyle(fontSize: 14, color: _Pc.muted)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _ProgressDots(active: step),
        ],
      ),
    );
  }

  // ── STEP 0: review ──
  Widget _review(Map<String, dynamic> d) {
    final patient = (d['patient'] is Map)
        ? Map<String, dynamic>.from(d['patient'])
        : <String, dynamic>{};
    final allergy = (d['allergies'] ?? patient['allergies'] ?? '')
        .toString()
        .trim();
    final otherMeds = (d['current_medications'] ?? '').toString().trim();
    final docs = (d['documents'] as List?) ?? const [];
    final nhf = d['has_nhf'] == true || patient['nhf_card'] == true;
    final ins = d['insurance'] is Map
        ? Map<String, dynamic>.from(d['insurance'])
        : null;
    return Column(
      children: [
        _topBar(d, step: 0),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            children: [
              Wrap(spacing: 8, runSpacing: 8, children: [
                if (allergy.isNotEmpty)
                  _Chip(label: 'Allergy: $allergy', bg: _Pc.allergyBg, fg: _Pc.allergyText),
                if (nhf) _Chip(label: 'NHF card added', bg: _Pc.paidBg, fg: _Pc.brand),
                if (ins != null)
                  _Chip(
                      label: 'Health card: ${ins['provider'] ?? ''}'
                          '${(ins['member_no'] ?? '').toString().isNotEmpty ? ' · ${ins['member_no']}' : ''}',
                      bg: _Pc.paidBg,
                      fg: _Pc.brand),
                _Chip(
                    label: 'Other medicines: '
                        '${otherMeds.isEmpty ? 'none' : otherMeds}',
                    bg: _Pc.line,
                    fg: _Pc.ink),
              ]),
              const SizedBox(height: 14),
              _RxViewer(
                docs: docs,
                page: _page,
                turns: _turns,
                onRotate: () => setState(() => _turns = (_turns + 1) % 4),
                onPage: docs.length > 1
                    ? () => setState(() => _page = (_page + 1) % docs.length)
                    : null,
                onFull: () => _full(docs),
              ),
              const SizedBox(height: 14),
              _whiteCard(Column(children: [
                for (final k in _reviewChecks.keys)
                  _CheckRow(
                      label: k,
                      value: _reviewChecks[k]!,
                      onChanged: (v) => setState(() => _reviewChecks[k] = v)),
              ])),
            ],
          ),
        ),
        _bottomBar(Column(children: [
          if (!_reviewChecks.values.every((v) => v))
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text('Tick all 3 checks above to add medicines',
                  style: TextStyle(fontSize: 13, color: _Pc.muted)),
            ),
          _GreenWide(
            label: 'Next: add medicines',
            onTap: _reviewChecks.values.every((v) => v)
                ? () => setState(() => _step = 1)
                : null,
          ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
                child: _GhostWide(
                    label: _calling ? 'Calling…' : 'Call customer',
                    onTap: _calling ? null : () => _callCustomer(d))),
            const SizedBox(width: 10),
            Expanded(
                child: _GhostWide(
                    label: 'Cannot fill it',
                    onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => CannotFillScreen(
                                  prescriptionId: widget.prescriptionId,
                                  pharmacyId: widget.pharmacyId,
                                  patientName:
                                      (patient['full_name'] ?? '').toString(),
                                  reference: (d['reference_no'] ?? '').toString())),
                        ).then((done) {
                          if (done == true && mounted) Navigator.maybePop(context);
                        }))),
          ]),
        ])),
      ],
    );
  }

  // ── STEP 1: medicines & price ──
  Widget _medicines(Map<String, dynamic> d) {
    return Column(
      children: [
        _topBar(d, step: 1),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            children: [
              for (int i = 0; i < _meds.length; i++) _medCard(i),
              _DashedAdd(onTap: () => setState(() => _meds.add(_MedDraft()))),
              const SizedBox(height: 14),
              _whiteCard(Column(children: [
                for (final k in _medChecks.keys)
                  _CheckRow(
                      label: k,
                      value: _medChecks[k]!,
                      onChanged: (v) => setState(() => _medChecks[k] = v)),
              ])),
            ],
          ),
        ),
        _bottomBar(Column(children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Medicines total',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: _Pc.ink)),
                Text(pharmacyMoney(_total),
                    style: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w900, color: _Pc.ink)),
              ],
            ),
          ),
          _GreenWide(
            label: 'Approve and send price',
            onTap: (_busy || !_medChecks.values.every((v) => v) || _total <= 0)
                ? null
                : () => _send(d),
          ),
        ])),
      ],
    );
  }

  Widget _medCard(int i) {
    final m = _meds[i];
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: _whiteCard(Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: TextField(
                controller: m.nameCtrl,
                onChanged: (_) => setState(() {}),
                style: const TextStyle(
                    fontSize: 18, fontWeight: FontWeight.w800, color: _Pc.ink),
                decoration: _bare('Medicine & strength'),
              ),
            ),
            if (_meds.length > 1)
              InkWell(
                onTap: () => setState(() => _meds.removeAt(i)),
                child: const Icon(Icons.close_rounded, size: 20, color: _Pc.muted),
              ),
          ]),
          const SizedBox(height: 10),
          _OutlineField(controller: m.doseCtrl, hint: 'e.g. 1 tablet daily'),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
                child: _LabeledField(
                    label: 'Tablets',
                    controller: m.qtyCtrl,
                    number: true,
                    onChanged: () => setState(() {}))),
            const SizedBox(width: 12),
            Expanded(
                child: _LabeledField(
                    label: 'Price, J\$',
                    controller: m.priceCtrl,
                    number: true,
                    onChanged: () => setState(() {}))),
          ]),
        ],
      )),
    );
  }

  Future<void> _send(Map<String, dynamic> d) async {
    final items = <Map<String, dynamic>>[];
    for (final m in _meds) {
      final name = m.nameCtrl.text.trim();
      final q = int.tryParse(m.qtyCtrl.text.trim()) ?? 0;
      final p = double.tryParse(m.priceCtrl.text.trim()) ?? 0;
      if (name.isEmpty || q <= 0 || p <= 0) continue;
      items.add({
        'medication_name': name,
        'classification': 'prescription_only',
        'qty': q,
        'unit_price_cents': (p * 100).round(),
      });
    }
    if (items.isEmpty) {
      AppSnackbar.info(context, 'Add at least one medicine with a price.');
      return;
    }
    final signed = await requirePinSignOff(context, ref,
        title: 'Confirm with your PIN',
        subtitle: 'Your sign-off to verify and price this prescription.');
    if (!signed || !mounted) return;
    setState(() => _busy = true);
    try {
      final svc = ref.read(pharmacyServiceProvider);
      final status = (d['status'] ?? '').toString();
      if (const {'submitted', 'under_review', 'info_required', 'verification_pending'}
          .contains(status)) {
        await svc.reviewPrescription(
            prescriptionId: widget.prescriptionId,
            decision: 'verified',
            prescriberVerified: true);
      }
      await svc.issueQuote(prescriptionId: widget.prescriptionId, items: items);
      if (!mounted) return;
      AppSnackbar.success(context, 'Price sent to the customer');
      ref.invalidate(reviewQueueProvider(widget.pharmacyId));
      Navigator.maybePop(context);
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _full(List docs) async {
    if (docs.isEmpty) return;
    final docId = (docs[_page.clamp(0, docs.length - 1)] as Map)['id'].toString();
    try {
      final url = await ref.read(pharmacyServiceProvider).documentUrl(docId);
      if (!mounted) return;
      showDialog<void>(
        context: context,
        builder: (_) => Dialog(
          backgroundColor: Colors.black,
          insetPadding: const EdgeInsets.all(12),
          child: InteractiveViewer(
            maxScale: 5,
            child: RotatedBox(
                quarterTurns: _turns,
                child: Image.network(url, fit: BoxFit.contain)),
          ),
        ),
      );
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    }
  }

  Widget _bottomBar(Widget child) => Container(
        width: double.infinity,
        color: _Pc.bg,
        padding: EdgeInsets.fromLTRB(
            16, 8, 16, 12 + MediaQuery.of(context).padding.bottom),
        child: child,
      );
}

// ── Cannot fill it ──
class CannotFillScreen extends ConsumerStatefulWidget {
  const CannotFillScreen({
    super.key,
    required this.prescriptionId,
    required this.pharmacyId,
    required this.patientName,
    required this.reference,
  });
  final String prescriptionId;
  final String pharmacyId;
  final String patientName;
  final String reference;
  @override
  ConsumerState<CannotFillScreen> createState() => _CannotFillScreenState();
}

class _CannotFillScreenState extends ConsumerState<CannotFillScreen> {
  int _sel = 0;
  final _note = TextEditingController();
  bool _busy = false;

  // (title, subtitle, decision, customer message)
  static const _reasons = [
    ('Photo is not readable', 'Asks for a new photo', 'info_required',
      'We could not read part of your prescription. Please send a new photo in good light, with all four corners showing.'),
    ('A medicine is out of stock', 'Offers part of the order', 'info_required',
      'One of your medicines is out of stock. We can supply the rest — reply to confirm, or we can hold the order.'),
    ('Doctor must be contacted', 'Puts the order on hold', 'info_required',
      'We need to confirm a detail with your doctor before we can fill this. We will update you shortly.'),
    ('Prescription is out of date', 'Closes the order', 'rejected',
      'This prescription is out of date, so we cannot fill it. Please upload a current prescription.'),
    ('Controlled drug, not for delivery', 'Closes the order', 'rejected',
      'This medicine is a controlled drug and cannot be delivered. Please collect it in person from a pharmacy.'),
  ];

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final r = _reasons[_sel];
    setState(() => _busy = true);
    try {
      await ref.read(pharmacyServiceProvider).reviewPrescription(
            prescriptionId: widget.prescriptionId,
            decision: r.$3,
            internalNote:
                _note.text.trim().isEmpty ? r.$1 : _note.text.trim(),
          );
      if (!mounted) return;
      AppSnackbar.success(context, 'Sent to the customer');
      ref.invalidate(reviewQueueProvider(widget.pharmacyId));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final msg = _reasons[_sel].$4;
    return Scaffold(
      backgroundColor: _Pc.bg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 16, 8),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _BackCircle(onTap: () => Navigator.maybePop(context)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Cannot fill it',
                          style: TextStyle(
                              fontSize: 26, fontWeight: FontWeight.w900, color: _Pc.ink)),
                      const SizedBox(height: 2),
                      Text('${widget.reference}, ${widget.patientName}',
                          style: const TextStyle(fontSize: 14, color: _Pc.muted)),
                    ],
                  ),
                ),
              ]),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                children: [
                  for (int i = 0; i < _reasons.length; i++)
                    _RadioCard(
                      title: _reasons[i].$1,
                      sub: _reasons[i].$2,
                      selected: _sel == i,
                      onTap: () => setState(() => _sel = i),
                    ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                        color: _Pc.paidBg, borderRadius: BorderRadius.circular(16)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('The customer will get',
                            style: TextStyle(
                                fontWeight: FontWeight.w800, color: _Pc.ink)),
                        const SizedBox(height: 6),
                        Text(msg,
                            style: const TextStyle(
                                color: _Pc.ink, height: 1.4, fontSize: 14.5)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                  16, 8, 16, 12 + MediaQuery.of(context).padding.bottom),
              child: Column(children: [
                _OutlineField(controller: _note, hint: 'Note for the pharmacy only'),
                const SizedBox(height: 10),
                _GreenWide(label: 'Send to customer', onTap: _busy ? null : _send),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// PACK AND HAND OVER
// ═════════════════════════════════════════════════════════════════════════════
class PackHandoverScreen extends ConsumerStatefulWidget {
  const PackHandoverScreen(
      {super.key, required this.order, required this.pharmacyId});
  final PharmacyOrder order;
  final String pharmacyId;
  @override
  ConsumerState<PackHandoverScreen> createState() => _PackHandoverScreenState();
}

class _PackHandoverScreenState extends ConsumerState<PackHandoverScreen> {
  final _checks = <String, bool>{
    'Dispensed and labelled': false,
    'Leaflets and receipt inside': false,
    'Sealed': false,
    'Return envelope given': false,
  };
  static const _subs = {
    'Dispensed and labelled': 'Final check by the pharmacist',
    'Leaflets and receipt inside': 'For health card claims',
    'Sealed': 'Photo saved',
    'Return envelope given': 'For the paper original',
  };
  final _code = TextEditingController();
  bool _busy = false;

  String get _seal {
    final h = widget.order.id.hashCode.abs() % 1000000;
    final s = h.toString().padLeft(6, '0');
    return '${s.substring(0, 2)} ${s.substring(2)}';
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  bool get _ready =>
      _checks.values.every((v) => v) && _code.text.trim().length == 4;

  Future<void> _release() async {
    final signed = await requirePinSignOff(context, ref,
        title: 'Confirm with your PIN',
        subtitle: 'Your sign-off to authorise this release to the driver.');
    if (!signed || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(pharmacyServiceProvider).authorizeRelease(widget.order.id);
      if (!mounted) return;
      AppSnackbar.success(context, 'Released to the driver');
      ref.invalidate(ordersToPrepareProvider(widget.pharmacyId));
      Navigator.pop(context);
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    return Scaffold(
      backgroundColor: _Pc.bg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 16, 8),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _BackCircle(onTap: () => Navigator.maybePop(context)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Pack and hand over',
                          style: TextStyle(
                              fontSize: 25, fontWeight: FontWeight.w900, color: _Pc.ink)),
                      const SizedBox(height: 2),
                      Text(o.referenceNo,
                          style: const TextStyle(fontSize: 14, color: _Pc.muted)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _Chip(label: 'Paid', bg: _Pc.paidBg, fg: _Pc.brand),
              ]),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                children: [
                  // Seal card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                        color: _Pc.panel, borderRadius: BorderRadius.circular(18)),
                    child: Row(children: [
                      const _MiniBag(),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Seal $_seal',
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w900)),
                            const SizedBox(height: 6),
                            const Text('No medicine names on the outside of the bag.',
                                style: TextStyle(color: Colors.white70, height: 1.35)),
                            const SizedBox(height: 12),
                            InkWell(
                              onTap: () => showDialog<void>(
                                context: context,
                                builder: (c) => AlertDialog(
                                  title: Text('Label · Seal $_seal'),
                                  content: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(o.referenceNo,
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w900, fontSize: 18)),
                                      const SizedBox(height: 8),
                                      Text('Seal $_seal',
                                          style: const TextStyle(fontSize: 16)),
                                      const SizedBox(height: 8),
                                      const Text(
                                          'No medicine names on the outside of the bag. '
                                          'Keep the paper original inside for the driver to collect.'),
                                    ],
                                  ),
                                  actions: [
                                    TextButton(
                                        onPressed: () => Navigator.pop(c),
                                        child: const Text('Close')),
                                  ],
                                ),
                              ),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 18, vertical: 10),
                                decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(10)),
                                child: const Text('Print label',
                                    style: TextStyle(
                                        color: _Pc.brand, fontWeight: FontWeight.w800)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 14),
                  _whiteCard(Column(children: [
                    for (final k in _checks.keys)
                      _StepCheck(
                        title: k,
                        sub: _subs[k] ?? '',
                        value: _checks[k]!,
                        onTap: () => setState(() => _checks[k] = !_checks[k]!),
                      ),
                  ])),
                  const SizedBox(height: 14),
                  // Hand to driver
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: _Pc.accent, width: 1.6),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Container(
                            width: 56,
                            height: 56,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                                color: _Pc.accentSoft,
                                borderRadius: BorderRadius.circular(14)),
                            child: const Text('DW',
                                style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 18,
                                    color: _Pc.ink)),
                          ),
                          const SizedBox(width: 14),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Hand to the driver',
                                    style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 16,
                                        color: _Pc.ink)),
                                SizedBox(height: 3),
                                Text('Match their face, then enter their code.',
                                    style: TextStyle(color: _Pc.muted, fontSize: 13)),
                              ],
                            ),
                          ),
                        ]),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _code,
                          onChanged: (_) => setState(() {}),
                          keyboardType: TextInputType.number,
                          maxLength: 4,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 26,
                              letterSpacing: 18,
                              color: _Pc.ink),
                          decoration: InputDecoration(
                            counterText: '',
                            hintText: '0 0 0 0',
                            hintStyle: const TextStyle(
                                letterSpacing: 10, color: _Pc.muted),
                            enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(color: _Pc.brand)),
                            focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(color: _Pc.brand, width: 1.8)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                  16, 8, 16, 12 + MediaQuery.of(context).padding.bottom),
              child: _GreenWide(
                label: _ready ? 'Release to the driver' : 'Enter all 4 digits to release',
                onTap: (_busy || !_ready) ? null : _release,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// RETURNS TAB
// ═════════════════════════════════════════════════════════════════════════════
class _ReturnsTab extends ConsumerWidget {
  const _ReturnsTab({required this.pharmacy});
  final Pharmacy pharmacy;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(failedReturnsProvider(pharmacy.id));
    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(failedReturnsProvider(pharmacy.id)),
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          const _TabHeader(title: 'Returns', subtitle: 'Bags and paper originals'),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            child: async.when(
              loading: () => const _Loading(),
              error: (e, _) => _EmptyCard('$e'),
              data: (list) {
                final bags = list
                    .where((d) => const {'return_required', 'returned'}
                        .contains((d['status'] ?? '').toString()))
                    .toList();
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (bags.isEmpty)
                      const _EmptyCard('No bags coming back right now.')
                    else
                      for (final d in bags) _ReturnBagCard(delivery: d, pharmacyId: pharmacy.id),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ReturnBagCard extends ConsumerWidget {
  const _ReturnBagCard({required this.delivery, required this.pharmacyId});
  final Map<String, dynamic> delivery;
  final String pharmacyId;

  Future<void> _resolve(BuildContext context, WidgetRef ref, String action) async {
    final id = (delivery['id'] ?? '').toString();
    if (id.isEmpty) return;
    try {
      await ref.read(pharmacyServiceProvider).resolveReturn(id, action);
      ref.invalidate(failedReturnsProvider(pharmacyId));
      if (context.mounted) {
        AppSnackbar.success(
            context,
            action == 'returned'
                ? 'Bag marked received'
                : 'Broken seal flagged — bag held');
      }
    } catch (e) {
      if (context.mounted) AppSnackbar.error(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = delivery;
    final ref0 = (d['pharmacy_orders'] is Map)
        ? d['pharmacy_orders']['reference_no']?.toString()
        : null;
    final addr = (d['dropoff_address'] ?? '').toString();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: _whiteCard(Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Expanded(
              child: Text('Bag coming back',
                  style: TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w900, color: _Pc.ink)),
            ),
            _Chip(label: 'Return', bg: _Pc.warnBg, fg: _Pc.warnText),
          ]),
          const SizedBox(height: 8),
          Text(ref0 ?? 'Order',
              style: const TextStyle(fontWeight: FontWeight.w800, color: _Pc.ink)),
          if (addr.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(addr, style: const TextStyle(color: _Pc.muted, fontSize: 13)),
            ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: _Pc.bg, borderRadius: BorderRadius.circular(12)),
            child: const Text(
                'Scan the bag and check the seal. The pharmacist then decides: keep it for another delivery, or cancel and refund.',
                style: TextStyle(color: _Pc.ink, height: 1.4)),
          ),
          const SizedBox(height: 12),
          _GreenWide(
              label: 'Mark bag received',
              onTap: () => _resolve(context, ref, 'returned')),
          const SizedBox(height: 8),
          Center(
            child: TextButton(
              onPressed: () => _resolve(context, ref, 'seal_broken'),
              child: const Text('Seal is broken',
                  style: TextStyle(color: _Pc.allergyText, fontWeight: FontWeight.w800)),
            ),
          ),
        ],
      )),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// PRODUCTS TAB
// ═════════════════════════════════════════════════════════════════════════════
class _ProductsTab extends ConsumerStatefulWidget {
  const _ProductsTab({required this.pharmacy});
  final Pharmacy pharmacy;
  @override
  ConsumerState<_ProductsTab> createState() => _ProductsTabState();
}

class _ProductsTabState extends ConsumerState<_ProductsTab> {
  String _q = '';
  String _cat = 'All';
  static const _cats = ['All', 'Pain and fever', 'Cold and flu', 'First aid', 'Mother and baby'];

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(managedProductsProvider(widget.pharmacy.id));
    return RefreshIndicator(
      onRefresh: () async =>
          ref.invalidate(managedProductsProvider(widget.pharmacy.id)),
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          _TabHeader(
            title: 'Products',
            subtitle: 'No prescription needed',
            trailing: _GreenButton(
              label: 'Add',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => PharmacyProductsScreen(
                      pharmacyId: widget.pharmacy.id,
                      pharmacyName: widget.pharmacy.businessName),
                ),
              ).then((_) =>
                  ref.invalidate(managedProductsProvider(widget.pharmacy.id))),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _Pc.line)),
                  child: TextField(
                    onChanged: (v) => setState(() => _q = v.toLowerCase()),
                    decoration: const InputDecoration(
                        hintText: 'Find a product',
                        border: InputBorder.none,
                        hintStyle: TextStyle(color: _Pc.muted)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              InkWell(
                onTap: () async {
                  final code = await Navigator.push<String>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const BarcodeScanScreen(
                          title: 'Scan to find a product',
                          subtitle: 'Point at the barcode on the pack'),
                    ),
                  );
                  if (code != null && code.trim().isNotEmpty && mounted) {
                    setState(() => _q = code.trim().toLowerCase());
                  }
                },
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                  decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _Pc.line)),
                  child: const Text('Scan',
                      style: TextStyle(fontWeight: FontWeight.w700, color: _Pc.ink)),
                ),
              ),
            ]),
          ),
          SizedBox(
            height: 46,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final c in _cats)
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: _CatChip(
                        label: c,
                        selected: _cat == c,
                        onTap: () => setState(() => _cat = c)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: async.when(
              loading: () => const _Loading(),
              error: (e, _) => _EmptyCard('$e'),
              data: (all) {
                var list = all;
                if (_cat != 'All') {
                  list = list
                      .where((p) =>
                          (p['category'] ?? '').toString().toLowerCase() ==
                          _cat.toLowerCase())
                      .toList();
                }
                if (_q.isNotEmpty) {
                  list = list
                      .where((p) =>
                          (p['name'] ?? '').toString().toLowerCase().contains(_q) ||
                          (p['barcode'] ?? '').toString().toLowerCase().contains(_q))
                      .toList();
                }
                if (list.isEmpty) return const _EmptyCard('No products found.');
                return _whiteCard(
                  padding: EdgeInsets.zero,
                  Column(
                    children: [
                      for (int i = 0; i < list.length; i++) ...[
                        if (i > 0) const Divider(height: 1, color: _Pc.line),
                        _ProductRow(product: list[i], pharmacyId: widget.pharmacy.id),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ProductRow extends ConsumerStatefulWidget {
  const _ProductRow({required this.product, required this.pharmacyId});
  final Map<String, dynamic> product;
  final String pharmacyId;
  @override
  ConsumerState<_ProductRow> createState() => _ProductRowState();
}

class _ProductRowState extends ConsumerState<_ProductRow> {
  late bool _active = widget.product['is_active'] == true;
  bool _busy = false;

  Future<void> _toggle(bool v) async {
    setState(() {
      _active = v;
      _busy = true;
    });
    try {
      await ref
          .read(pharmacyServiceProvider)
          .setProductActive(widget.product['id'].toString(), v);
    } catch (e) {
      if (mounted) {
        setState(() => _active = !v);
        AppSnackbar.error(context, friendlyError(e));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;
    final price = (p['price_cents'] as num?)?.toInt() ?? 0;
    final stock = (p['stock_qty'] as num?)?.toInt() ?? 0;
    final (stockLabel, stockColor) = stock <= 0
        ? ('Out of stock', _Pc.allergyText)
        : stock < 5
            ? ('Only $stock left', _Pc.allergyText)
            : ('$stock in stock', _Pc.muted);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text((p['name'] ?? '').toString(),
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w800, color: _Pc.ink)),
                const SizedBox(height: 4),
                Row(children: [
                  Text(pharmacyMoney(price),
                      style: const TextStyle(color: _Pc.ink, fontWeight: FontWeight.w600)),
                  const SizedBox(width: 10),
                  Text(stockLabel,
                      style: TextStyle(
                          color: stockColor,
                          fontWeight:
                              stock < 5 ? FontWeight.w800 : FontWeight.w400)),
                ]),
              ],
            ),
          ),
          Switch(
            value: _active,
            activeThumbColor: Colors.white,
            activeTrackColor: _Pc.brand,
            onChanged: _busy ? null : _toggle,
          ),
        ],
      ),
    );
  }
}

class _CatChip extends StatelessWidget {
  const _CatChip({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: onTap,
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          color: selected ? _Pc.panel : Colors.white,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: selected ? _Pc.panel : _Pc.line),
        ),
        child: Text(label,
            style: TextStyle(
                fontWeight: FontWeight.w700,
                color: selected ? Colors.white : _Pc.ink)),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// HOURS TAB
// ═════════════════════════════════════════════════════════════════════════════
class _HoursTab extends ConsumerStatefulWidget {
  const _HoursTab({required this.pharmacy});
  final Pharmacy pharmacy;
  @override
  ConsumerState<_HoursTab> createState() => _HoursTabState();
}

class _HoursTabState extends ConsumerState<_HoursTab> {
  late bool _rx = widget.pharmacy.acceptingOrders;
  bool _store = true;
  bool _busy = false;

  Future<void> _setRx(bool v) async {
    final prev = _rx;
    setState(() {
      _rx = v;
      _busy = true;
    });
    try {
      await ref
          .read(pharmacyServiceProvider)
          .setAcceptingOrders(widget.pharmacy.id, v);
      ref.invalidate(myPharmaciesProvider);
      if (mounted) {
        AppSnackbar.success(
            context, v ? 'Open for prescription orders' : 'Prescription orders paused');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _rx = prev);
        AppSnackbar.error(context, friendlyError(e));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static const _hours = [
    ('Monday to Saturday', '8:00 am to 9:00 pm'),
    ('Sunday', '9:00 am to 6:00 pm'),
    ('Boxing Day, 26 Dec', '10:00 am to 4:00 pm'),
    ("New Year's Day, 1 Jan", '10:00 am to 4:00 pm'),
  ];

  @override
  Widget build(BuildContext context) {
    final name = ref.watch(currentUserProvider)?.name;
    final who = (name == null || name.trim().isEmpty) ? 'Pharmacist' : name.trim();
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        const _TabHeader(title: 'Hours and duty', subtitle: 'When customers can order'),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
                color: _Pc.panel, borderRadius: BorderRadius.circular(18)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Pharmacist on duty',
                    style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Text(who,
                    style: const TextStyle(
                        color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900)),
                const SizedBox(height: 4),
                Text('Signed in ${_clock(DateTime.now())}',
                    style: const TextStyle(color: Colors.white70)),
                const SizedBox(height: 14),
                InkWell(
                  onTap: () async {
                    final yes = await showDialog<bool>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: const Text('Change pharmacist?'),
                        content: const Text(
                            'This signs you out so another pharmacist can sign in on this device.'),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(c, false),
                              child: const Text('Cancel')),
                          TextButton(
                              onPressed: () => Navigator.pop(c, true),
                              child: const Text('Sign out')),
                        ],
                      ),
                    );
                    if (yes == true) {
                      await ref.read(authNotifierProvider.notifier).signOut();
                    }
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: double.infinity,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                        color: Colors.white, borderRadius: BorderRadius.circular(12)),
                    child: const Text('Change pharmacist',
                        style: TextStyle(color: _Pc.brand, fontWeight: FontWeight.w800)),
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: _whiteCard(Column(children: [
            _ToggleRow(
              title: 'Prescription orders',
              sub: 'Pause if no pharmacist is signed in',
              value: _rx,
              onChanged: _busy ? null : (v) => _setRx(v),
            ),
            const Divider(height: 1, color: _Pc.line),
            _ToggleRow(
              title: 'Store items',
              sub: 'No prescription needed',
              value: _store,
              onChanged: (v) => setState(() => _store = v),
            ),
          ])),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          child: _whiteCard(Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Delivery hours',
                  style: TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w900, color: _Pc.ink)),
              const SizedBox(height: 8),
              for (int i = 0; i < _hours.length; i++) ...[
                if (i > 0) const Divider(height: 1, color: _Pc.line),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(_hours[i].$1,
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, color: _Pc.ink, fontSize: 15)),
                      Text(_hours[i].$2,
                          style: const TextStyle(color: _Pc.brand, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
              ],
            ],
          )),
        ),
      ],
    );
  }
}

class _ToggleRow extends StatelessWidget {
  const _ToggleRow(
      {required this.title,
      required this.sub,
      required this.value,
      required this.onChanged});
  final String title;
  final String sub;
  final bool value;
  final ValueChanged<bool>? onChanged;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w800, color: _Pc.ink)),
              const SizedBox(height: 2),
              Text(sub, style: const TextStyle(color: _Pc.muted, fontSize: 13)),
            ],
          ),
        ),
        Switch(
          value: value,
          activeThumbColor: Colors.white,
          activeTrackColor: _Pc.brand,
          onChanged: onChanged,
        ),
      ]),
    );
  }
}

// ═════════════════════════════════════════════════════════════════════════════
// PAYOUTS TAB  (live, computed from paid orders)
// ═════════════════════════════════════════════════════════════════════════════
class _PayoutsTab extends ConsumerWidget {
  const _PayoutsTab({required this.pharmacy});
  final Pharmacy pharmacy;

  String _csvCell(Object? v) {
    final s = (v ?? '').toString().replaceAll('"', '""');
    return '"$s"';
  }

  Future<void> _downloadStatement(
      BuildContext context, List<Map<String, dynamic>> orders) async {
    try {
      final b = StringBuffer('Reference,Date,Amount (JMD),Payment status\n');
      var total = 0;
      for (final o in orders) {
        final cents = (o['total_cents'] as num?)?.toInt() ?? 0;
        total += cents;
        final t = DateTime.tryParse((o['placed_at'] ?? '').toString());
        final date = t == null
            ? ''
            : '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
        b.writeln([
          _csvCell(o['reference_no']),
          _csvCell(date),
          _csvCell((cents / 100).toStringAsFixed(2)),
          _csvCell(o['payment_status']),
        ].join(','));
      }
      b.writeln([
        _csvCell('TOTAL'),
        _csvCell('${orders.length} orders'),
        _csvCell((total / 100).toStringAsFixed(2)),
        _csvCell(''),
      ].join(','));

      final dir = await getTemporaryDirectory();
      final stamp = DateTime.now();
      final fname =
          'Pharmacy-Statement-${stamp.year}${stamp.month.toString().padLeft(2, '0')}${stamp.day.toString().padLeft(2, '0')}.csv';
      final file = File('${dir.path}/$fname');
      await file.writeAsString(b.toString());
      await SharePlus.instance.share(ShareParams(
        files: [XFile(file.path)],
        subject: '${pharmacy.businessName} — payout statement',
        text:
            '${pharmacy.businessName} payout statement — ${orders.length} paid orders, ${pharmacyMoney(total)} before commission.',
      ));
    } catch (e) {
      if (context.mounted) AppSnackbar.error(context, friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(payoutOrdersProvider(pharmacy.id));
    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(payoutOrdersProvider(pharmacy.id)),
      child: async.when(
        loading: () => ListView(children: const [SizedBox(height: 200), _Loading()]),
        error: (e, _) => ListView(children: [const SizedBox(height: 40), _EmptyCard('$e')]),
        data: (orders) {
          // Group by local day.
          final byDay = <DateTime, List<Map<String, dynamic>>>{};
          var grand = 0;
          for (final o in orders) {
            final t = DateTime.tryParse((o['placed_at'] ?? '').toString());
            if (t == null) continue;
            final day = DateTime(t.year, t.month, t.day);
            byDay.putIfAbsent(day, () => []).add(o);
            grand += (o['total_cents'] as num?)?.toInt() ?? 0;
          }
          final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));
          final shown = days.take(7).toList();
          final rangeSub = shown.isEmpty
              ? 'No paid orders yet'
              : '${_dayShort(shown.last)} to ${_dayShort(shown.first)}';
          final totalOrders = orders.length;

          return ListView(
            padding: EdgeInsets.zero,
            children: [
              _TabHeader(title: 'Payouts', subtitle: rangeSub),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                      color: _Pc.panel, borderRadius: BorderRadius.circular(18)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Next payout, before commission',
                          style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 6),
                      Text(pharmacyMoney(grand),
                          style: const TextStyle(
                              color: Colors.white, fontSize: 40, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 4),
                      const Text('Paid out to your linked account',
                          style: TextStyle(color: Colors.white70)),
                    ],
                  ),
                ),
              ),
              if (shown.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                  child: _whiteCard(
                    padding: EdgeInsets.zero,
                    Column(children: [
                      for (int i = 0; i < shown.length; i++) ...[
                        if (i > 0) const Divider(height: 1, color: _Pc.line),
                        _payoutRow(shown[i], byDay[shown[i]]!),
                      ],
                    ]),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                child: _whiteCard(Column(children: [
                  _sumRow('$totalOrders orders', pharmacyMoney(grand)),
                  const SizedBox(height: 8),
                  _sumRow('Refunds', '−${pharmacyMoney(0)}'),
                  const SizedBox(height: 8),
                  _sumRow('HotBite commission', 'set by admin'),
                ])),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                child: _GhostWide(
                    label: 'Download statement',
                    onTap: orders.isEmpty
                        ? null
                        : () => _downloadStatement(context, orders)),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 16, 16, 28),
                child: Text('NHF and insurance claims are settled outside HotBite.',
                    style: TextStyle(color: _Pc.muted)),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _payoutRow(DateTime day, List<Map<String, dynamic>> rows) {
    var sum = 0;
    for (final r in rows) {
      sum += (r['total_cents'] as num?)?.toInt() ?? 0;
    }
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_dayLong(day),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w800, color: _Pc.ink)),
              const SizedBox(height: 3),
              Text('${rows.length} order${rows.length == 1 ? '' : 's'}',
                  style: const TextStyle(color: _Pc.muted)),
            ],
          ),
        ),
        Text(pharmacyMoney(sum),
            style: const TextStyle(
                fontSize: 18, fontWeight: FontWeight.w900, color: _Pc.ink)),
      ]),
    );
  }

  Widget _sumRow(String k, String v) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k, style: const TextStyle(fontSize: 15, color: _Pc.ink)),
          Text(v,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: _Pc.ink)),
        ],
      );
}

// ═════════════════════════════════════════════════════════════════════════════
// Small shared widgets
// ═════════════════════════════════════════════════════════════════════════════
class _GreenButton extends StatelessWidget {
  const _GreenButton({required this.label, required this.onTap});
  final String label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    return ElevatedButton(
      onPressed: onTap,
      style: ElevatedButton.styleFrom(
        backgroundColor: _Pc.brand,
        foregroundColor: Colors.white,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      child: Text(label, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
    );
  }
}

class _GreenWide extends StatelessWidget {
  const _GreenWide({required this.label, required this.onTap});
  final String label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: _Pc.brand,
          disabledBackgroundColor: const Color(0xFFCBDDD5),
          foregroundColor: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        child: Text(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
      ),
    );
  }
}

class _GhostWide extends StatelessWidget {
  const _GhostWide({required this.label, required this.onTap});
  final String label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: _Pc.ink,
          backgroundColor: Colors.white,
          side: const BorderSide(color: _Pc.line),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        child: Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.bg, required this.fg});
  final String label;
  final Color bg;
  final Color fg;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
        child: Text(label,
            style: TextStyle(fontWeight: FontWeight.w800, color: fg, fontSize: 13.5)),
      );
}

class _CheckRow extends StatelessWidget {
  const _CheckRow(
      {required this.label, required this.value, required this.onChanged});
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(children: [
          _box(value),
          const SizedBox(width: 12),
          Expanded(
            child: Text(label,
                style: const TextStyle(
                    fontSize: 15.5, fontWeight: FontWeight.w600, color: _Pc.ink)),
          ),
        ]),
      ),
    );
  }

  static Widget _box(bool value) => Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          color: value ? _Pc.brand : Colors.white,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: value ? _Pc.brand : _Pc.line, width: 1.6),
        ),
        child: value ? const Icon(Icons.check_rounded, size: 17, color: Colors.white) : null,
      );
}

class _StepCheck extends StatelessWidget {
  const _StepCheck(
      {required this.title,
      required this.sub,
      required this.value,
      required this.onTap});
  final String title;
  final String sub;
  final bool value;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: value ? _Pc.brand : Colors.white,
              shape: BoxShape.circle,
              border: value ? null : Border.all(color: _Pc.line, width: 1.6),
            ),
            child: value
                ? const Icon(Icons.check_rounded, size: 18, color: Colors.white)
                : null,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w800, color: _Pc.ink)),
                const SizedBox(height: 2),
                Text(sub, style: const TextStyle(color: _Pc.muted, fontSize: 13.5)),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}

class _RadioCard extends StatelessWidget {
  const _RadioCard(
      {required this.title,
      required this.sub,
      required this.selected,
      required this.onTap});
  final String title;
  final String sub;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
                color: selected ? _Pc.brand : _Pc.line, width: selected ? 1.8 : 1),
          ),
          child: Row(children: [
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                    color: selected ? _Pc.brand : _Pc.muted, width: 2),
              ),
              child: selected
                  ? Center(
                      child: Container(
                        width: 12,
                        height: 12,
                        decoration: const BoxDecoration(
                            color: _Pc.brand, shape: BoxShape.circle),
                      ),
                    )
                  : null,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w800, color: _Pc.ink)),
                  const SizedBox(height: 2),
                  Text(sub, style: const TextStyle(color: _Pc.muted, fontSize: 13.5)),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _RxViewer extends ConsumerWidget {
  const _RxViewer({
    required this.docs,
    required this.page,
    required this.turns,
    required this.onRotate,
    required this.onPage,
    required this.onFull,
  });
  final List docs;
  final int page;
  final int turns;
  final VoidCallback onRotate;
  final VoidCallback? onPage;
  final VoidCallback onFull;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final has = docs.isNotEmpty;
    final idx = page.clamp(0, has ? docs.length - 1 : 0);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: const Color(0xFF14241C), borderRadius: BorderRadius.circular(18)),
      child: Column(
        children: [
          SizedBox(
            // Full-size preview when there's an image; compact when empty so the
            // review checklist below stays on screen without scrolling.
            height: has ? 300 : 96,
            child: Center(
              child: has
                  ? _DocImage(
                      key: ValueKey('$idx-$turns'),
                      docId: (docs[idx] as Map)['id'].toString(),
                      turns: turns)
                  : const Text('No document uploaded',
                      style: TextStyle(color: Colors.white70)),
            ),
          ),
          const SizedBox(height: 14),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            _ViewerBtn('Full screen', onFull),
            const SizedBox(width: 12),
            _ViewerBtn('Rotate', onRotate),
            const SizedBox(width: 12),
            _ViewerBtn(
                has && docs.length > 1 ? 'Page ${(idx % docs.length) + 1} of ${docs.length}' : 'Page 1',
                onPage),
          ]),
        ],
      ),
    );
  }
}

class _DocImage extends ConsumerWidget {
  const _DocImage({super.key, required this.docId, required this.turns});
  final String docId;
  final int turns;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FutureBuilder<String>(
      future: ref.read(pharmacyServiceProvider).documentUrl(docId),
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const CircularProgressIndicator(color: Colors.white54);
        }
        if (!snap.hasData) {
          return const Text('Could not load document',
              style: TextStyle(color: Colors.white70));
        }
        return ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: RotatedBox(
            quarterTurns: turns,
            child: Image.network(snap.data!, fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const Text('Could not load document',
                    style: TextStyle(color: Colors.white70))),
          ),
        );
      },
    );
  }
}

class _ViewerBtn extends StatelessWidget {
  const _ViewerBtn(this.label, this.onTap);
  final String label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF26382E),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Text(label,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
        ),
      ),
    );
  }
}

class _ProgressDots extends StatelessWidget {
  const _ProgressDots({required this.active});
  final int active; // 0 or 1
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        _dot(active == 0),
        const SizedBox(width: 6),
        _dot(active == 1),
      ]),
    );
  }

  Widget _dot(bool on) => Container(
        width: on ? 26 : 18,
        height: 6,
        decoration: BoxDecoration(
            color: on ? _Pc.brand : _Pc.line, borderRadius: BorderRadius.circular(4)),
      );
}

class _BackCircle extends StatelessWidget {
  const _BackCircle({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: const Padding(
          padding: EdgeInsets.all(12),
          child: Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: _Pc.brand),
        ),
      ),
    );
  }
}

class _DashedAdd extends StatelessWidget {
  const _DashedAdd({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _Pc.brand.withValues(alpha: 0.5)),
        ),
        child: const Center(
          child: Text('Add medicine',
              style: TextStyle(color: _Pc.brand, fontWeight: FontWeight.w800, fontSize: 15)),
        ),
      ),
    );
  }
}

class _OutlineField extends StatelessWidget {
  const _OutlineField({required this.controller, required this.hint});
  final TextEditingController controller;
  final String hint;
  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      style: const TextStyle(fontWeight: FontWeight.w600, color: _Pc.ink),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: _Pc.muted),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: _Pc.line)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: _Pc.brand)),
      ),
    );
  }
}

class _LabeledField extends StatelessWidget {
  const _LabeledField(
      {required this.label,
      required this.controller,
      required this.number,
      required this.onChanged});
  final String label;
  final TextEditingController controller;
  final bool number;
  final VoidCallback onChanged;
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: _Pc.muted, fontSize: 13)),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          onChanged: (_) => onChanged(),
          keyboardType:
              number ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
          style: const TextStyle(fontWeight: FontWeight.w800, color: _Pc.ink, fontSize: 16),
          decoration: InputDecoration(
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _Pc.line)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _Pc.brand)),
          ),
        ),
      ],
    );
  }
}

InputDecoration _bare(String hint) => InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: _Pc.muted),
      isDense: true,
      border: InputBorder.none,
      contentPadding: EdgeInsets.zero,
    );

class _MiniBag extends StatelessWidget {
  const _MiniBag();
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 92,
      height: 110,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(8)),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
                color: _Pc.accent, borderRadius: BorderRadius.circular(4)),
            child: const Text('SEAL',
                style: TextStyle(color: Colors.white, fontSize: 7, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
                color: const Color(0xFFFCEFE3), borderRadius: BorderRadius.circular(4)),
            child: const Column(children: [
              SizedBox(height: 2),
              _TinyBarcode(),
            ]),
          ),
        ],
      ),
    );
  }
}

class _TinyBarcode extends StatelessWidget {
  const _TinyBarcode();
  @override
  Widget build(BuildContext context) {
    const widths = [2.0, 1.0, 2.0, 1.0, 3.0, 1.0, 1.0, 2.0, 1.0, 2.0, 3.0, 1.0, 2.0, 1.0];
    return SizedBox(
      height: 24,
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (int i = 0; i < widths.length; i++)
          Container(
            width: widths[i],
            height: 24,
            color: i.isEven ? const Color(0xFF231A12) : Colors.transparent,
          ),
      ]),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();
  @override
  Widget build(BuildContext context) =>
      const Padding(padding: EdgeInsets.all(28), child: Center(child: CircularProgressIndicator()));
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => _whiteCard(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Center(
            child: Text(text,
                textAlign: TextAlign.center,
                style: const TextStyle(color: _Pc.muted, fontSize: 14.5)),
          ),
        ),
      );
}

class _NotPharmacist extends StatelessWidget {
  const _NotPharmacist();
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _Pc.bg,
      appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: _Pc.ink,
          elevation: 0.5,
          title: const Text('Pharmacy')),
      body: const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.lock_outline_rounded, size: 48, color: _Pc.muted),
            SizedBox(height: 14),
            Text('Pharmacist access only',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: _Pc.ink)),
            SizedBox(height: 8),
            Text(
                'The Pharmacy Dashboard is limited to registered pharmacists. '
                'Ask an administrator to link your account as a pharmacist.',
                textAlign: TextAlign.center,
                style: TextStyle(color: _Pc.muted, height: 1.4)),
          ]),
        ),
      ),
    );
  }
}

// ── formatting helpers ──
const _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];

String _clock(DateTime t) {
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final m = t.minute.toString().padLeft(2, '0');
  return '$h:$m ${t.hour < 12 ? 'am' : 'pm'}';
}

String _friendlyNow() {
  final t = DateTime.now();
  return '${_weekdays[t.weekday - 1]}, ${_clock(t)}';
}

String _dayShort(DateTime d) => '${d.day} ${_months[d.month - 1]}';
String _dayLong(DateTime d) => '${_weekdays[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]}';

String _ago(DateTime? t) {
  if (t == null) return 'just now';
  final diff = DateTime.now().difference(t);
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
  if (diff.inHours < 24) return '${diff.inHours} h ago';
  return _dayShort(t);
}

int? _ageFrom(dynamic dob) {
  if (dob == null) return null;
  final d = DateTime.tryParse(dob.toString());
  if (d == null) return null;
  final now = DateTime.now();
  var a = now.year - d.year;
  if (now.month < d.month || (now.month == d.month && now.day < d.day)) a--;
  return (a >= 0 && a < 130) ? a : null;
}
