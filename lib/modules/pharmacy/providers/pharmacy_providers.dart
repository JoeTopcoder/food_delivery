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
