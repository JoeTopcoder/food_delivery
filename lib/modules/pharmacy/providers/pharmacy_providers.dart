import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/pharmacy_models.dart';
import '../services/pharmacy_service.dart';

final pharmacyServiceProvider = Provider<PharmacyService>((_) => pharmacyService);

/// Live (approved + active) pharmacies for discovery/selection.
final livePharmaciesProvider = FutureProvider.autoDispose<List<Pharmacy>>((ref) {
  return ref.watch(pharmacyServiceProvider).livePharmacies();
});

/// The signed-in customer's patient profiles (self + authorized dependents).
final myPatientsProvider = FutureProvider.autoDispose<List<PatientProfile>>((ref) {
  return ref.watch(pharmacyServiceProvider).myPatients();
});

/// The customer's submitted prescriptions (for tracking / quote review).
final myPrescriptionsProvider =
    FutureProvider.autoDispose<List<Prescription>>((ref) {
  return ref.watch(pharmacyServiceProvider).myPrescriptions();
});

/// The customer's pharmacy orders.
final myPharmacyOrdersProvider =
    FutureProvider.autoDispose<List<PharmacyOrder>>((ref) {
  return ref.watch(pharmacyServiceProvider).myOrders();
});

/// The latest open quote for a prescription (null if none issued).
final latestQuoteProvider =
    FutureProvider.autoDispose.family<Quote?, String>((ref, prescriptionId) {
  return ref.watch(pharmacyServiceProvider).latestIssuedQuote(prescriptionId);
});

// ── Pharmacy side ─────────────────────────────────────────────────────────────
/// Pharmacies the signed-in user owns or staffs.
final myPharmaciesProvider = FutureProvider.autoDispose<List<Pharmacy>>((ref) {
  return ref.watch(pharmacyServiceProvider).myPharmacies();
});

/// Review queue for a pharmacy.
final reviewQueueProvider =
    FutureProvider.autoDispose.family<List<Prescription>, String>((ref, pharmacyId) {
  return ref.watch(pharmacyServiceProvider).reviewQueue(pharmacyId);
});

/// Paid orders a pharmacy still needs to prepare / release.
final ordersToPrepareProvider =
    FutureProvider.autoDispose.family<List<PharmacyOrder>, String>((ref, pharmacyId) {
  return ref.watch(pharmacyServiceProvider).ordersToPrepare(pharmacyId);
});

/// Full review detail for one prescription (patient + documents).
final prescriptionDetailProvider =
    FutureProvider.autoDispose.family<Map<String, dynamic>, String>((ref, id) {
  return ref.watch(pharmacyServiceProvider).prescriptionDetail(id);
});

/// Deliveries awaiting a driver (pharmacy side).
final unassignedDeliveriesProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>((ref, pharmacyId) {
  return ref.watch(pharmacyServiceProvider).unassignedDeliveries(pharmacyId);
});

// ── Driver side ───────────────────────────────────────────────────────────────
/// The signed-in driver's assigned pharmacy deliveries.
final driverDeliveriesProvider =
    FutureProvider.autoDispose<List<PharmacyDelivery>>((ref) {
  return ref.watch(pharmacyServiceProvider).driverDeliveries();
});

/// Completed prescriptions eligible for refill.
final refillablePrescriptionsProvider =
    FutureProvider.autoDispose<List<Prescription>>((ref) {
  return ref.watch(pharmacyServiceProvider).refillablePrescriptions();
});

/// Active OTC products across live pharmacies.
final otcProductsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
  return ref.watch(pharmacyServiceProvider).otcProducts();
});

// ── Admin side ────────────────────────────────────────────────────────────────
final pharmacyAdminOverviewProvider =
    FutureProvider.autoDispose<Map<String, dynamic>>((ref) {
  return ref.watch(pharmacyServiceProvider).adminOverview();
});

final adminPharmaciesProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
  return ref.watch(pharmacyServiceProvider).adminPharmacies();
});

final adminPendingCredentialsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
  return ref.watch(pharmacyServiceProvider).adminPendingCredentials();
});

final pharmacyFlagsProvider =
    FutureProvider.autoDispose<Map<String, bool>>((ref) {
  return ref.watch(pharmacyServiceProvider).pharmacyFlags();
});
