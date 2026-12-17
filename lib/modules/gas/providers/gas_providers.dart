import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgresChangeEvent;
import '../../../config/supabase_config.dart';
import '../../../providers/auth_user/auth_provider.dart';
import '../models/gas_models.dart';
import '../services/gas_service.dart';

final gasServiceProvider = Provider<GasService>((ref) => GasService(SupabaseConfig.client));

/// Live gas suppliers for the customer landing page.
final gasLiveSuppliersProvider = FutureProvider.autoDispose<List<GasSupplier>>((ref) {
  ref.keepAlive();
  return ref.watch(gasServiceProvider).getLiveSuppliers();
});

/// Admin-editable branding for the gas section (DB-driven). autoDispose so each
/// time the gas screen opens it re-fetches — branding edits apply with no app
/// rebuild. A gas_branding Realtime subscription refreshes an open screen too.
final gasBrandingProvider = FutureProvider.autoDispose<GasBranding>((ref) async {
  final svc = ref.watch(gasServiceProvider);
  final channel = SupabaseConfig.client.channel('gas_branding_live');
  channel.onPostgresChanges(
    event: PostgresChangeEvent.all,
    schema: 'public',
    table: 'gas_branding',
    callback: (_) => ref.invalidateSelf(),
  );
  channel.subscribe();
  ref.onDispose(() => SupabaseConfig.client.removeChannel(channel));
  return svc.getBranding();
});

/// The single white-labelled consumer gas supplier (Fesco). The customer gas
/// section routes everything to this one supplier/brand.
final gasPrimarySupplierProvider = FutureProvider.autoDispose<GasSupplier?>((ref) {
  ref.keepAlive();
  return ref.watch(gasServiceProvider).getPrimarySupplier();
});

/// Active products for a supplier.
final gasProductsProvider =
    FutureProvider.autoDispose.family<List<GasProduct>, String>((ref, supplierId) {
  return ref.watch(gasServiceProvider).getProducts(supplierId);
});

/// All products for a supplier INCLUDING inactive ones (admin/owner manager).
final adminGasProductsProvider =
    FutureProvider.autoDispose.family<List<GasProduct>, String>((ref, supplierId) {
  return ref.watch(gasServiceProvider).getAllProducts(supplierId);
});

/// A single gas order by id (for the checkout screen).
final gasOrderProvider =
    FutureProvider.autoDispose.family<GasOrder?, String>((ref, orderId) {
  return ref.watch(gasServiceProvider).getOrder(orderId);
});

/// The current customer's gas orders.
final myGasOrdersProvider = FutureProvider.autoDispose<List<GasOrder>>((ref) {
  final uid = ref.watch(currentUserIdProvider);
  if (uid == null) return Future.value(const <GasOrder>[]);
  return ref.watch(gasServiceProvider).getMyOrders(uid);
});

/// The supplier record owned by the current user (owner = supplier hat), if any.
final myGasSupplierProvider = FutureProvider.autoDispose<GasSupplier?>((ref) {
  final uid = ref.watch(currentUserIdProvider);
  if (uid == null) return Future.value(null);
  return ref.watch(gasServiceProvider).getSupplierForOwner(uid);
});

/// Orders for a supplier dashboard.
final supplierGasOrdersProvider =
    FutureProvider.autoDispose.family<List<GasOrder>, String>((ref, supplierId) {
  return ref.watch(gasServiceProvider).getSupplierOrders(supplierId);
});

/// Admin: all suppliers (any status).
final allGasSuppliersProvider = FutureProvider.autoDispose<List<GasSupplier>>((ref) {
  return ref.watch(gasServiceProvider).getAllSuppliers();
});

/// Admin: all gas orders across suppliers.
final allGasOrdersProvider = FutureProvider.autoDispose<List<GasOrder>>((ref) {
  return ref.watch(gasServiceProvider).getAllOrders();
});

/// Admin: financial rollup.
final gasFinancialsProvider = FutureProvider.autoDispose<Map<String, dynamic>>((ref) {
  return ref.watch(gasServiceProvider).getFinancials();
});
