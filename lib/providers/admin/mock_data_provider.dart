import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/supabase_config.dart';

class MockOrder {
  final String orderId;
  final String restaurant;
  final String status;
  final double total;
  final DateTime createdAt;

  const MockOrder({
    required this.orderId,
    required this.restaurant,
    required this.status,
    required this.total,
    required this.createdAt,
  });

  factory MockOrder.fromJson(Map<String, dynamic> j) => MockOrder(
        orderId: j['order_id']?.toString() ?? '',
        restaurant: j['restaurant']?.toString() ?? '—',
        status: j['status']?.toString() ?? '—',
        total: (j['total_amount'] as num?)?.toDouble() ?? 0,
        createdAt:
            DateTime.tryParse(j['created_at']?.toString() ?? '') ??
                DateTime.now(),
      );
}

/// Counts of mock rows across the money tables.
final mockDataSummaryProvider =
    FutureProvider.autoDispose<Map<String, int>>((ref) async {
  final res = await SupabaseConfig.client.rpc('admin_mock_data_summary');
  final m = Map<String, dynamic>.from(res as Map);
  return m.map((k, v) => MapEntry(k, (v as num?)?.toInt() ?? 0));
});

/// Orders flagged as mock/test data.
final mockOrdersProvider =
    FutureProvider.autoDispose<List<MockOrder>>((ref) async {
  final rows = await SupabaseConfig.client.rpc('admin_list_mock_orders');
  return (rows as List)
      .map((r) => MockOrder.fromJson(Map<String, dynamic>.from(r as Map)))
      .toList();
});

class AdminMockDataService {
  /// Delete a single mock order and its dependent rows. The RPC refuses any
  /// order not flagged is_mock_data.
  static Future<void> deleteMockOrder(String orderId) async {
    await SupabaseConfig.client
        .rpc('admin_delete_mock_order', params: {'p_order_id': orderId});
  }
}
