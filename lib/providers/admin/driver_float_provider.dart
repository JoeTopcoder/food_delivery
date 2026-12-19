import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/supabase_config.dart';

/// A driver's cash-float balance, for the admin Float Management screen.
class DriverFloat {
  final String driverId;
  final String name;
  final String? phone;
  final String? email;
  final double cashFloat;
  final DateTime? lastChangeAt;

  const DriverFloat({
    required this.driverId,
    required this.name,
    this.phone,
    this.email,
    required this.cashFloat,
    this.lastChangeAt,
  });

  factory DriverFloat.fromJson(Map<String, dynamic> j) => DriverFloat(
        driverId: j['driver_id'] as String,
        name: (j['name'] as String?)?.trim().isNotEmpty == true
            ? j['name'] as String
            : 'Driver',
        phone: j['phone'] as String?,
        email: j['email'] as String?,
        cashFloat: (j['cash_float'] as num?)?.toDouble() ?? 0,
        lastChangeAt: j['last_change_at'] != null
            ? DateTime.tryParse(j['last_change_at'] as String)
            : null,
      );
}

/// Drivers that currently carry a non-zero float, largest magnitude first.
final adminDriverFloatsProvider =
    FutureProvider.autoDispose<List<DriverFloat>>((ref) async {
  final rows = await SupabaseConfig.client.rpc('admin_list_driver_floats');
  return (rows as List)
      .map((r) => DriverFloat.fromJson(r as Map<String, dynamic>))
      .toList();
});

class AdminFloatService {
  /// Adjust a driver's float by [amount] (positive adds, negative deducts).
  /// Returns the new balance.
  static Future<double> adjust({
    required String driverId,
    required double amount,
    String? note,
  }) async {
    final res = await SupabaseConfig.client.rpc('admin_adjust_driver_float',
        params: {
          'p_driver_id': driverId,
          'p_amount': amount,
          'p_note': note,
        });
    return (res as num).toDouble();
  }
}
