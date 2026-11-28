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
