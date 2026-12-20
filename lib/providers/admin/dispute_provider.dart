import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/supabase_config.dart';

class DisputeOrder {
  final String orderId;
  final String restaurant;
  final String customer;
  final String status;
  final double total;
  final String? paymentMethod;
  final DateTime createdAt;

  const DisputeOrder({
    required this.orderId,
    required this.restaurant,
    required this.customer,
    required this.status,
    required this.total,
    this.paymentMethod,
    required this.createdAt,
  });

  factory DisputeOrder.fromJson(Map<String, dynamic> j) => DisputeOrder(
        orderId: j['order_id']?.toString() ?? '',
        restaurant: j['restaurant']?.toString() ?? '—',
        customer: j['customer']?.toString() ?? '—',
        status: j['status']?.toString() ?? '—',
        total: (j['total_amount'] as num?)?.toDouble() ?? 0,
        paymentMethod: j['payment_method']?.toString(),
        createdAt:
            DateTime.tryParse(j['created_at']?.toString() ?? '') ??
                DateTime.now(),
      );
}

/// Search/recent orders for the dispute center. Query by order-id prefix,
/// customer name/email, or restaurant.
final disputeLookupProvider = FutureProvider.autoDispose
    .family<List<DisputeOrder>, String>((ref, query) async {
  final rows = await SupabaseConfig.client.rpc('admin_dispute_lookup',
      params: {'p_query': query.trim().isEmpty ? null : query.trim()});
  return (rows as List)
      .map((r) => DisputeOrder.fromJson(Map<String, dynamic>.from(r as Map)))
      .toList();
});

/// Full charge + refund detail for one order.
final disputeDetailProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, String>((ref, orderId) async {
  final res = await SupabaseConfig.client
      .rpc('admin_dispute_detail', params: {'p_order_id': orderId});
  return Map<String, dynamic>.from(res as Map);
});

class AdminDisputeService {
  /// Issue a refund through the existing audited admin_refund_order RPC.
  static Future<void> refund({
    required String orderId,
    required double amount,
    required String reason,
    required String adminId,
    bool toWallet = true,
  }) async {
    await SupabaseConfig.client.rpc('admin_refund_order', params: {
      'p_order_id': orderId,
      'p_amount': amount,
      'p_reason': reason,
      'p_admin_id': adminId,
      'p_to_wallet': toWallet,
    });
  }
}
