import 'dart:convert';
import 'dart:typed_data';
import '../../config/supabase_config.dart';
import '../../models/driver/driver_model.dart';
import '../../utils/app_logger.dart';

/// Fetches the driver-contract template, personalises it per driver, and
/// records drawn signatures. One shared template (app_config), signed per
/// driver (driver_contract_signatures).
class DriverContractService {
  static const String _templateKey = 'driver_contract_template';
  static const String _company = 'HotBite Delivery Limited';

  static const String _fallbackTemplate = '''
HOTBITE DELIVERY — INDEPENDENT DRIVER AGREEMENT

This Agreement is made between {{company}} and {{driver_name}} ("the Driver").

By signing below, the Driver confirms they have read, understood and agree to
provide delivery services as an independent contractor, to obey all road-traffic
laws, and to handle orders and cash responsibly.

Vehicle type: {{vehicle_type}}
Plate number: {{plate_number}}
Driver's licence: {{license_number}}

Signed on {{date}}.''';

  /// Raw template text from app_config (falls back to a built-in default).
  Future<String> fetchTemplate() async {
    try {
      final row = await SupabaseConfig.client
          .from('app_config')
          .select('value')
          .eq('key', _templateKey)
          .maybeSingle();
      final raw = (row?['value'] as String?)?.trim();
      if (raw == null || raw.isEmpty) return _fallbackTemplate;
      // Strip surrounding JSON quotes if the value was stored quoted.
      if (raw.length >= 2 && raw.startsWith('"') && raw.endsWith('"')) {
        return jsonDecode(raw) as String;
      }
      return raw;
    } catch (e) {
      AppLogger.error('fetchTemplate failed: $e');
      return _fallbackTemplate;
    }
  }

  /// Substitutes the driver's details into the template placeholders.
  String personalise(String template, Driver driver) {
    String val(String? s) => (s == null || s.trim().isEmpty) ? '—' : s.trim();
    final now = DateTime.now();
    final date = '${now.day}/${now.month}/${now.year}';
    return template
        .replaceAll('{{company}}', _company)
        .replaceAll('{{driver_name}}', val(driver.fullName))
        .replaceAll('{{vehicle_type}}', val(driver.vehicleType))
        .replaceAll(
            '{{plate_number}}', val(driver.plateNumber ?? driver.licensePlate))
        .replaceAll('{{license_number}}', val(driver.licenseNumber))
        .replaceAll('{{date}}', date);
  }

  /// Latest signature for a driver, or null if not signed.
  Future<Map<String, dynamic>?> fetchSignature(String driverId) async {
    try {
      final row = await SupabaseConfig.client
          .from('driver_contract_signatures')
          .select('id, signed_name, signature_png, contract_text, signed_at')
          .eq('driver_id', driverId)
          .order('signed_at', ascending: false)
          .limit(1)
          .maybeSingle();
      return row == null ? null : Map<String, dynamic>.from(row);
    } catch (e) {
      AppLogger.error('fetchSignature failed: $e');
      rethrow;
    }
  }

  /// Records a signature. [pngBytes] is the drawn signature image.
  Future<void> submitSignature({
    required String driverId,
    required String signedName,
    required Uint8List pngBytes,
    required String contractText,
    String? device,
  }) async {
    final base64Png = base64Encode(pngBytes);
    await SupabaseConfig.client.from('driver_contract_signatures').insert({
      'driver_id': driverId,
      'signed_name': signedName,
      'signature_png': base64Png,
      'contract_text': contractText,
      'device': device,
    });
    AppLogger.info('Driver $driverId signed contract');
  }
}
