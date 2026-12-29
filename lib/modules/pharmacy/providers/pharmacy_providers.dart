import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/pharmacy_models.dart';
import '../models/shift_models.dart';
import '../services/pharmacy_service.dart';

final pharmacyServiceProvider = Provider<PharmacyService>((_) => pharmacyService);

/// Live (approved + active) pharmacies for discovery/selection. Realtime so the
/// customer sees prescription availability (accepting_orders, driven by the
/// pharmacist's shift) update without a reload.
final livePharmaciesProvider = StreamProvider.autoDispose<List<Pharmacy>>((ref) {
  return ref.watch(pharmacyServiceProvider).livePharmaciesStream();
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

/// The customer's own return requests (incidents they reported).
final myReturnRequestsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
  return ref.watch(pharmacyServiceProvider).myReturnRequests();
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

/// True ONLY for a pharmacist (or pharmacy owner/manager) — gates the
/// "Pharmacy Dashboard" entry point and route. Plain customers and junior
/// pharmacy staff (cashier/assistant/fulfilment) never reach the clinical
/// console. Enforced again server-side by the pharmacy RPCs.
final managesPharmacyProvider = FutureProvider.autoDispose<bool>((ref) async {
  return ref.watch(pharmacyServiceProvider).isPharmacist();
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

/// Completed (delivered) orders today, for the pharmacy's end-of-day view.
final completedTodayProvider = FutureProvider.autoDispose
    .family<List<PharmacyOrder>, String>((ref, pharmacyId) {
  return ref.watch(pharmacyServiceProvider).completedToday(pharmacyId);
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

/// Active OTC products for one pharmacy (filtered from the live catalogue), for
/// the single-pharmacy storefront / home preview.
final pharmacyOtcProductsProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>((ref, pharmacyId) async {
  final all = await ref.watch(otcProductsProvider.future);
  return all
      .where((p) => p['pharmacy_id'].toString() == pharmacyId)
      .toList();
});

/// Delivery + service fee (cents) for OTC orders, from pharmacy_settings.
final otcFeesProvider =
    FutureProvider.autoDispose<({int deliveryCents, int serviceFeeCents})>((ref) {
  return ref.watch(pharmacyServiceProvider).otcFees();
});

/// All OTC products (active + inactive) for a pharmacy the user manages.
final managedProductsProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>((ref, pharmacyId) {
  return ref.watch(pharmacyServiceProvider).managedProducts(pharmacyId);
});

/// Pharmacy-side: deliveries that failed or need a return.
final failedReturnsProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>((ref, pharmacyId) {
  return ref.watch(pharmacyServiceProvider).failedReturns(pharmacyId);
});

/// Paid orders feeding the Payouts tab.
final payoutOrdersProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>((ref, pharmacyId) {
  return ref.watch(pharmacyServiceProvider).paidOrdersForPayout(pharmacyId);
});

/// Active insurance/benefit providers for the capture picker.
final insuranceProvidersProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
  return ref.watch(pharmacyServiceProvider).insuranceProviders();
});

/// The signed-in customer's saved insurance records.
final myInsuranceProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
  return ref.watch(pharmacyServiceProvider).myInsurance();
});

// ── Shift control ─────────────────────────────────────────────────────────────
/// The signed-in pharmacist's current open shift (null if none). Used to gate
/// the console UI and restore state after an app restart.
final activeShiftProvider = FutureProvider.autoDispose<ActiveShift?>((ref) {
  return ref.watch(pharmacyServiceProvider).activeShift();
});

/// Open shifts at a pharmacy (manager/owner view).
final pharmacyShiftsProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>((ref, pharmacyId) {
  return ref.watch(pharmacyServiceProvider).pharmacyShifts(pharmacyId);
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

// Admin operational oversight. `.family` arg is the status filter (null = all).
final adminOrdersProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String?>((ref, status) {
  return ref.watch(pharmacyServiceProvider).adminOrders(status: status);
});

final adminOrderDetailProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, String>((ref, orderId) {
  return ref.watch(pharmacyServiceProvider).adminOrderDetail(orderId);
});

final adminPrescriptionsProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String?>((ref, status) {
  return ref.watch(pharmacyServiceProvider).adminPrescriptions(status: status);
});

final adminReturnsProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String?>((ref, status) {
  return ref.watch(pharmacyServiceProvider).adminReturns(status: status);
});

final adminOtcProductsProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String?>((ref, query) {
  return ref.watch(pharmacyServiceProvider).adminOtcProducts(query: query);
});

/// The customer's delivery code for an order, to present to the driver.
final customerDeliveryCodeProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, String>((ref, orderId) {
  return ref.watch(pharmacyServiceProvider).customerDeliveryCode(orderId);
});
