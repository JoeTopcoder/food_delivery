import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/supabase_config.dart';

/// Snapshot of everything currently stuck in operations, for the admin
/// "Stuck Operations" live monitor. Backed by the admin_stuck_operations RPC.
class StuckOps {
  final List<Map<String, dynamic>> readyUnassigned;
  final List<Map<String, dynamic>> pendingUnaccepted;
  final List<Map<String, dynamic>> failedPayments;
  final List<Map<String, dynamic>> idleDrivers;
  final DateTime generatedAt;

  const StuckOps({
    required this.readyUnassigned,
    required this.pendingUnaccepted,
    required this.failedPayments,
    required this.idleDrivers,
    required this.generatedAt,
  });

  int get totalIssues =>
      readyUnassigned.length +
      pendingUnaccepted.length +
      failedPayments.length;

  static List<Map<String, dynamic>> _list(dynamic v) => (v as List?)
          ?.map((e) => Map<String, dynamic>.from(e as Map))
          .toList() ??
      <Map<String, dynamic>>[];

  factory StuckOps.fromJson(Map<String, dynamic> j) => StuckOps(
        readyUnassigned: _list(j['ready_unassigned']),
        pendingUnaccepted: _list(j['pending_unaccepted']),
        failedPayments: _list(j['failed_payments']),
        idleDrivers: _list(j['idle_online_drivers']),
        generatedAt:
            DateTime.tryParse(j['generated_at']?.toString() ?? '') ??
                DateTime.now(),
      );
}

/// Live view of stuck operations. autoDispose so it re-runs each time the
/// screen is opened; the screen also offers manual refresh.
final stuckOperationsProvider =
    FutureProvider.autoDispose<StuckOps>((ref) async {
  final res = await SupabaseConfig.client.rpc('admin_stuck_operations');
  return StuckOps.fromJson(Map<String, dynamic>.from(res as Map));
});
