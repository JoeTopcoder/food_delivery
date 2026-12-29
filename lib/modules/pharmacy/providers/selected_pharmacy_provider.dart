import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/pharmacy_models.dart';
import 'pharmacy_providers.dart';

/// The pharmacy the customer is currently shopping / sending a prescription to.
/// Persisted so the choice survives app restarts. Holds just the id; the
/// resolved [Pharmacy] comes from [selectedPharmacyProvider] below (so it always
/// reflects the live row, and falls back gracefully if that pharmacy goes away).
class SelectedPharmacyNotifier extends StateNotifier<String?> {
  SelectedPharmacyNotifier() : super(null) {
    _load();
  }

  static const _key = 'pharmacy_selected_id';

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final id = prefs.getString(_key);
      if (id != null && id.isNotEmpty) state = id;
    } catch (_) {/* ignore */}
  }

  Future<void> select(String id) async {
    state = id;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, id);
    } catch (_) {/* ignore */}
  }
}

final selectedPharmacyIdProvider =
    StateNotifierProvider<SelectedPharmacyNotifier, String?>(
        (_) => SelectedPharmacyNotifier());

/// The resolved selected pharmacy: the one whose id was chosen, or — when none
/// is chosen yet or the chosen one is no longer live — the first (nearest) live
/// pharmacy. Null only while the list is loading or genuinely empty.
final selectedPharmacyProvider = Provider<Pharmacy?>((ref) {
  final list = ref.watch(livePharmaciesProvider).valueOrNull ?? const [];
  if (list.isEmpty) return null;
  final id = ref.watch(selectedPharmacyIdProvider);
  if (id != null) {
    for (final p in list) {
      if (p.id == id) return p;
    }
  }
  return list.first;
});
