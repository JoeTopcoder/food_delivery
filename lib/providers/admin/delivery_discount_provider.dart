import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/supabase_config.dart';

/// Admin delivery-fee waiver promo settings.
class DeliveryDiscount {
  final bool enabled;
  final double percent; // 0..100
  final DateTime? until; // null = no expiry

  const DeliveryDiscount({
    required this.enabled,
    required this.percent,
    this.until,
  });

  /// Active right now = enabled, non-zero percent, and not past the end time.
  bool get activeNow =>
      enabled &&
      percent > 0 &&
      (until == null || DateTime.now().toUtc().isBefore(until!.toUtc()));

  factory DeliveryDiscount.fromJson(Map<String, dynamic> j) {
    final untilStr = (j['until'] ?? '').toString().trim();
    return DeliveryDiscount(
      enabled: j['enabled'] == true,
      percent: (j['percent'] as num?)?.toDouble() ?? 0,
      until: untilStr.isEmpty ? null : DateTime.tryParse(untilStr),
    );
  }
}

final deliveryDiscountProvider =
    FutureProvider.autoDispose<DeliveryDiscount>((ref) async {
  final res =
      await SupabaseConfig.client.rpc('admin_get_delivery_discount');
  return DeliveryDiscount.fromJson(Map<String, dynamic>.from(res as Map));
});

class AdminDeliveryDiscountService {
  /// Save the promo. [until] is sent as UTC ISO; null clears the expiry.
  static Future<DeliveryDiscount> save({
    required bool enabled,
    required double percent,
    DateTime? until,
  }) async {
    final res =
        await SupabaseConfig.client.rpc('admin_set_delivery_discount', params: {
      'p_enabled': enabled,
      'p_percent': percent,
      'p_until': until?.toUtc().toIso8601String(),
    });
    return DeliveryDiscount.fromJson(Map<String, dynamic>.from(res as Map));
  }
}
