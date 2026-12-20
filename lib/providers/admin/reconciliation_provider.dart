import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/supabase_config.dart';

/// Money-integrity snapshot for the admin Reconciliation board. Backed by the
/// admin_reconciliation RPC.
class Reconciliation {
  final List<Map<String, dynamic>> walletMismatches;
  final List<Map<String, dynamic>> negativeFloats;
  final List<Map<String, dynamic>> unpaidDeliveries;
  final double totalOwedToDrivers;
  final DateTime generatedAt;

  const Reconciliation({
    required this.walletMismatches,
    required this.negativeFloats,
    required this.unpaidDeliveries,
    required this.totalOwedToDrivers,
    required this.generatedAt,
  });

  int get totalIssues =>
      walletMismatches.length +
      negativeFloats.length +
      unpaidDeliveries.length;

  static List<Map<String, dynamic>> _list(dynamic v) => (v as List?)
          ?.map((e) => Map<String, dynamic>.from(e as Map))
          .toList() ??
      <Map<String, dynamic>>[];

  factory Reconciliation.fromJson(Map<String, dynamic> j) => Reconciliation(
        walletMismatches: _list(j['wallet_mismatches']),
        negativeFloats: _list(j['negative_floats']),
        unpaidDeliveries: _list(j['unpaid_deliveries']),
        totalOwedToDrivers:
            (j['total_owed_to_drivers'] as num?)?.toDouble() ?? 0,
        generatedAt:
            DateTime.tryParse(j['generated_at']?.toString() ?? '') ??
                DateTime.now(),
      );
}

final reconciliationProvider =
    FutureProvider.autoDispose<Reconciliation>((ref) async {
  final res = await SupabaseConfig.client.rpc('admin_reconciliation');
  return Reconciliation.fromJson(Map<String, dynamic>.from(res as Map));
});
