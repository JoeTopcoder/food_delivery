import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../config/supabase_config.dart';

/// A single app_config change, for the admin Config Audit screen.
class ConfigChange {
  final String key;
  final String? oldValue;
  final String? newValue;
  final String action; // insert | update | delete
  final String changedByName;
  final DateTime changedAt;

  const ConfigChange({
    required this.key,
    this.oldValue,
    this.newValue,
    required this.action,
    required this.changedByName,
    required this.changedAt,
  });

  factory ConfigChange.fromJson(Map<String, dynamic> j) => ConfigChange(
        key: j['config_key']?.toString() ?? '—',
        oldValue: j['old_value']?.toString(),
        newValue: j['new_value']?.toString(),
        action: j['action']?.toString() ?? 'update',
        changedByName: j['changed_by_name']?.toString() ?? 'System',
        changedAt:
            DateTime.tryParse(j['changed_at']?.toString() ?? '') ??
                DateTime.now(),
      );
}

final configAuditProvider =
    FutureProvider.autoDispose<List<ConfigChange>>((ref) async {
  final rows = await SupabaseConfig.client.rpc('admin_list_config_audit');
  return (rows as List)
      .map((r) => ConfigChange.fromJson(Map<String, dynamic>.from(r as Map)))
      .toList();
});
