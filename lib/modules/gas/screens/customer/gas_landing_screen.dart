import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/gas_models.dart';
import '../../providers/gas_providers.dart';
import '../../widgets/gas_ui.dart';
import '../../widgets/gas_bottom_nav.dart';
import 'gas_supplier_screen.dart';
import 'gas_orders_screen.dart';

/// Cooking Gas landing — the vertical is white-labelled to a SINGLE supplier
/// (Fesco): customers never pick a supplier; they land straight on its branded
/// storefront.
class GasLandingScreen extends ConsumerWidget {
  const GasLandingScreen({super.key, this.embedded = false});

  /// When true, this is hosted inside the main app bottom nav, so it omits its
  /// own Scaffold app bar + bottom nav (the host provides them).
  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final supplierAsync = ref.watch(gasPrimarySupplierProvider);
    final body = supplierAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => RefreshIndicator(
        onRefresh: () async => ref.refresh(gasPrimarySupplierProvider.future),
        child: ListView(children: [_ErrorBox(message: '$e')]),
      ),
      data: (supplier) {
        if (supplier == null) {
          return RefreshIndicator(
            onRefresh: () async => ref.refresh(gasPrimarySupplierProvider.future),
            child: ListView(children: const [SizedBox(height: 80), _EmptyState()]),
          );
        }
        // Straight to the single Fesco storefront.
        return GasStorefront(supplier: supplier);
      },
    );

    final b = ref.watch(gasBrandingProvider).valueOrNull ?? GasBranding.fallback;

    if (embedded) return SafeArea(bottom: false, child: body);
    return Scaffold(
      appBar: GasBrand.brandAppBar(context,
          name: b.brandName, logoUrl: b.logoUrl, color: b.primaryColor, actions: [
        IconButton(
          tooltip: 'My gas orders',
          icon: const Icon(Icons.receipt_long_rounded),
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const GasOrdersScreen())),
        ),
      ]),
      bottomNavigationBar: const GasBottomNav(current: 3),
      body: body,
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 48),
        child: Column(children: [
          Icon(Icons.local_fire_department_outlined, size: 56, color: Theme.of(context).hintColor),
          const SizedBox(height: 12),
          const Text('Gas delivery is unavailable right now', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text('Please check back soon.',
              textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).hintColor)),
        ]),
      );
}

class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message});
  final String message;
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 20),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.red.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12)),
        child: Text('Could not load suppliers.\n$message', style: const TextStyle(color: Colors.red)),
      );
}
