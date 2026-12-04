import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../utils/app_feedback_widgets.dart';
import '../../../../utils/friendly_error.dart';
import '../../providers/pharmacy_providers.dart';
import '../customer/pharmacy_orders_screen.dart' show pharmacyMoney;

const _green = Color(0xFF0E9F6E);

/// Admin pharmacy management: overview KPIs, pharmacy onboarding/verification,
/// pharmacist-credential verification, and the master feature flags. All actions
/// are admin-gated server-side; flags default OFF until compliance sign-off.
class PharmacyAdminScreen extends ConsumerWidget {
  const PharmacyAdminScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Pharmacy Admin'),
          backgroundColor: _green,
          foregroundColor: Colors.white,
          bottom: const TabBar(
            isScrollable: true,
            indicatorColor: Colors.white,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            tabs: [
              Tab(text: 'Overview'),
              Tab(text: 'Pharmacies'),
              Tab(text: 'Credentials'),
              Tab(text: 'Flags'),
            ],
          ),
        ),
        body: const TabBarView(children: [
          _OverviewTab(),
          _PharmaciesTab(),
          _CredentialsTab(),
          _FlagsTab(),
        ]),
      ),
    );
  }
}

class _OverviewTab extends ConsumerWidget {
  const _OverviewTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(pharmacyAdminOverviewProvider);
    return RefreshIndicator(
      onRefresh: () => ref.refresh(pharmacyAdminOverviewProvider.future),
      child: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _err('$e'),
        data: (d) {
          int n(String k) => (d[k] as num?)?.toInt() ?? 0;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _grid([
                _Stat('Active pharmacies', '${n('pharmacies_active')}'),
                _Stat('Pending pharmacies', '${n('pharmacies_pending')}'),
                _Stat('Verified pharmacists', '${n('pharmacists_verified')}'),
                _Stat('Pending credentials', '${n('credentials_pending')}'),
                _Stat('Rx today', '${n('rx_today')}'),
                _Stat('Awaiting review', '${n('rx_awaiting_review')}'),
                _Stat('Paid orders', '${n('orders_paid')}'),
                _Stat('Delivered', '${n('orders_delivered')}'),
                _Stat('Failed/returned', '${n('orders_failed')}'),
              ]),
              const SizedBox(height: 16),
              const Text('Financials',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              _money('Gross merchandise value', n('gmv_cents')),
              _money('Pharmacy payable', n('pharmacy_payable_cents')),
              _money('Driver payable', n('driver_payable_cents')),
              _money('HotBite revenue', n('hotbite_revenue_cents')),
            ],
          );
        },
      ),
    );
  }

  Widget _grid(List<Widget> tiles) => GridView.count(
        crossAxisCount: 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 1.0,
        children: tiles,
      );

  Widget _money(String k, int cents) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(k, style: const TextStyle(fontSize: 13.5)),
          Text(pharmacyMoney(cents),
              style: const TextStyle(fontWeight: FontWeight.w800)),
        ]),
      );
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(value,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          Text(label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, color: scheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

class _PharmaciesTab extends ConsumerWidget {
  const _PharmaciesTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(adminPharmaciesProvider);
    return RefreshIndicator(
      onRefresh: () => ref.refresh(adminPharmaciesProvider.future),
      child: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _err('$e'),
        data: (list) => list.isEmpty
            ? _empty('No pharmacies registered.')
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, i) => _PharmacyAdminCard(pharmacy: list[i]),
              ),
      ),
    );
  }
}

class _PharmacyAdminCard extends ConsumerStatefulWidget {
  const _PharmacyAdminCard({required this.pharmacy});
  final Map<String, dynamic> pharmacy;
  @override
  ConsumerState<_PharmacyAdminCard> createState() => _PharmacyAdminCardState();
}

class _PharmacyAdminCardState extends ConsumerState<_PharmacyAdminCard> {
  bool _busy = false;

  Future<void> _set(String status, {bool? active}) async {
    setState(() => _busy = true);
    try {
      await ref.read(pharmacyServiceProvider).adminSetPharmacyStatus(
          widget.pharmacy['id'].toString(), status,
          active: active);
      if (mounted) AppSnackbar.success(context, 'Updated');
      ref.invalidate(adminPharmaciesProvider);
      ref.invalidate(pharmacyAdminOverviewProvider);
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.pharmacy;
    final scheme = Theme.of(context).colorScheme;
    final status = (p['verification_status'] ?? '').toString();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text((p['business_name'] ?? '—').toString(),
                  style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
            _chip(status),
          ]),
          const SizedBox(height: 4),
          Text(
              '${p['address'] ?? 'No address'} · Reg: ${p['pharmacy_reg_no'] ?? '—'}',
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
          const SizedBox(height: 10),
          if (_busy)
            const LinearProgressIndicator()
          else
            Wrap(spacing: 8, children: [
              if (status != 'approved')
                _btn('Approve', _green, () => _set('approved', active: true)),
              if (status != 'suspended')
                _btn('Suspend', const Color(0xFFF59E0B),
                    () => _set('suspended', active: false)),
              if (status != 'rejected')
                _btn('Reject', const Color(0xFFEF4444),
                    () => _set('rejected', active: false)),
              if (status != 'in_review')
                _btn('In review', scheme.onSurfaceVariant,
                    () => _set('in_review')),
            ]),
        ],
      ),
    );
  }

  Widget _btn(String label, Color color, VoidCallback onTap) => OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
            foregroundColor: color,
            side: BorderSide(color: color),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            minimumSize: Size.zero),
        child: Text(label, style: const TextStyle(fontSize: 12.5)),
      );

  Widget _chip(String status) {
    final color = status == 'approved'
        ? _green
        : status == 'rejected' || status == 'suspended'
            ? const Color(0xFFEF4444)
            : const Color(0xFFF59E0B);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(20)),
      child: Text(status,
          style: TextStyle(
              fontSize: 11, fontWeight: FontWeight.w700, color: color)),
    );
  }
}

class _CredentialsTab extends ConsumerWidget {
  const _CredentialsTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(adminPendingCredentialsProvider);
    return RefreshIndicator(
      onRefresh: () => ref.refresh(adminPendingCredentialsProvider.future),
      child: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _err('$e'),
        data: (list) => list.isEmpty
            ? _empty('No pending pharmacist credentials.')
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, i) => _CredentialCard(credential: list[i]),
              ),
      ),
    );
  }
}

class _CredentialCard extends ConsumerStatefulWidget {
  const _CredentialCard({required this.credential});
  final Map<String, dynamic> credential;
  @override
  ConsumerState<_CredentialCard> createState() => _CredentialCardState();
}

class _CredentialCardState extends ConsumerState<_CredentialCard> {
  bool _busy = false;

  Future<void> _set(String status) async {
    setState(() => _busy = true);
    try {
      await ref.read(pharmacyServiceProvider).adminSetCredentialStatus(
          widget.credential['id'].toString(), status);
      if (mounted) AppSnackbar.success(context, 'Updated');
      ref.invalidate(adminPendingCredentialsProvider);
      ref.invalidate(pharmacyAdminOverviewProvider);
    } catch (e) {
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.credential;
    final scheme = Theme.of(context).colorScheme;
    final pharmacy = (c['pharmacies'] is Map)
        ? c['pharmacies']['business_name']?.toString()
        : null;
    final user = (c['users'] is Map) ? c['users']['full_name']?.toString() : null;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(user ?? 'Pharmacist',
              style: const TextStyle(fontWeight: FontWeight.w800)),
          Text(
              '${pharmacy ?? 'Pharmacy'} · Reg ${c['registration_no'] ?? '—'}'
              '${c['expires_on'] != null ? ' · exp ${c['expires_on']}' : ''}',
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
          const SizedBox(height: 10),
          if (_busy)
            const LinearProgressIndicator()
          else
            Row(children: [
              Expanded(
                child: ElevatedButton(
                  onPressed: () => _set('approved'),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: _green, foregroundColor: Colors.white),
                  child: const Text('Verify'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _set('rejected'),
                  style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFEF4444)),
                  child: const Text('Reject'),
                ),
              ),
            ]),
        ],
      ),
    );
  }
}

class _FlagsTab extends ConsumerWidget {
  const _FlagsTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(pharmacyFlagsProvider);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => _err('$e'),
      data: (flags) {
        final keys = flags.keys.toList()..sort();
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'Live pharmacy features must stay OFF until legal, regulatory, '
                'privacy and payment-provider approvals are documented. '
                'Controlled & cold-chain must remain OFF at launch.',
                style: TextStyle(fontSize: 12),
              ),
            ),
            for (final k in keys) _FlagRow(flagKey: k, value: flags[k]!),
          ],
        );
      },
    );
  }
}

class _FlagRow extends ConsumerStatefulWidget {
  const _FlagRow({required this.flagKey, required this.value});
  final String flagKey;
  final bool value;
  @override
  ConsumerState<_FlagRow> createState() => _FlagRowState();
}

class _FlagRowState extends ConsumerState<_FlagRow> {
  late bool _on = widget.value;
  bool _busy = false;

  Future<void> _toggle(bool v) async {
    setState(() {
      _on = v;
      _busy = true;
    });
    try {
      await ref.read(pharmacyServiceProvider).adminSetFlag(widget.flagKey, v);
      ref.invalidate(pharmacyFlagsProvider);
    } catch (e) {
      setState(() => _on = !v);
      if (mounted) AppSnackbar.error(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      activeThumbColor: _green,
      title: Text(widget.flagKey, style: const TextStyle(fontSize: 13.5)),
      value: _on,
      onChanged: _busy ? null : _toggle,
    );
  }
}

Widget _err(String m) => ListView(children: [
      const SizedBox(height: 80),
      Center(
          child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('Could not load: $m',
                  style: const TextStyle(color: Color(0xFFEF4444))))),
    ]);

Widget _empty(String m) => ListView(children: [
      const SizedBox(height: 100),
      Center(child: Text(m)),
    ]);
