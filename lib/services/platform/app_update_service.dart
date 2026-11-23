import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../utils/app_logger.dart';

/// How out of date the installed app is.
enum UpdateLevel {
  /// Up to date (or check disabled / not applicable).
  none,

  /// A newer version exists — prompt, but let them keep using the app.
  optional,

  /// Installed version is below the minimum supported — block until updated.
  forced,
}

class AppUpdateDecision {
  final UpdateLevel level;
  final String currentVersion;
  final String latestVersion;
  final String storeUrl;
  const AppUpdateDecision({
    required this.level,
    required this.currentVersion,
    required this.latestVersion,
    required this.storeUrl,
  });

  static const none = AppUpdateDecision(
    level: UpdateLevel.none,
    currentVersion: '',
    latestVersion: '',
    storeUrl: '',
  );
}

/// Checks the installed app version against server-configured minimum / latest
/// versions (`app_config`) and decides whether to prompt an update.
///
/// Config keys (per platform, live-tunable without a release):
///   update_check_enabled          'true' | 'false'
///   min_version_android/ios       below this → FORCED update (blocking)
///   latest_version_android/ios    below this → OPTIONAL prompt
///   android_store_url / ios_store_url   where "Update" sends the user
class AppUpdateService {
  final SupabaseClient _client;
  AppUpdateService(this._client);

  /// Android Play Store listing id (applicationId). Used to open the Play app
  /// directly via the market:// scheme before falling back to the https URL.
  static const androidPackageId = 'sevendash.app';

  Future<AppUpdateDecision> check() async {
    // Web has no app store / installed-version concept.
    if (kIsWeb) return AppUpdateDecision.none;

    try {
      final isAndroid = Platform.isAndroid;
      final isIOS = Platform.isIOS;
      if (!isAndroid && !isIOS) return AppUpdateDecision.none;

      final rows = await _client
          .from('app_config')
          .select('key, value')
          .inFilter('key', [
            'update_check_enabled',
            'min_version_android', 'latest_version_android', 'android_store_url',
            'min_version_ios', 'latest_version_ios', 'ios_store_url',
          ])
          .timeout(const Duration(seconds: 5));

      final cfg = <String, String>{
        for (final r in (rows as List))
          (r['key'] as String): ((r['value'] ?? '') as String).trim(),
      };

      if ((cfg['update_check_enabled'] ?? 'true') != 'true') {
        return AppUpdateDecision.none;
      }

      final info = await PackageInfo.fromPlatform();
      final current = info.version; // e.g. "1.1.3"

      final minV = isAndroid ? cfg['min_version_android'] : cfg['min_version_ios'];
      final latestV =
          isAndroid ? cfg['latest_version_android'] : cfg['latest_version_ios'];
      final storeUrl =
          (isAndroid ? cfg['android_store_url'] : cfg['ios_store_url']) ?? '';

      UpdateLevel level = UpdateLevel.none;
      if (minV != null && minV.isNotEmpty && _compare(current, minV) < 0) {
        level = UpdateLevel.forced;
      } else if (latestV != null &&
          latestV.isNotEmpty &&
          _compare(current, latestV) < 0) {
        level = UpdateLevel.optional;
      }

      // Can't send anyone to the store without a URL (e.g. iOS not published).
      if (level != UpdateLevel.none && storeUrl.isEmpty) {
        AppLogger.warning('Update $level but no store URL for this platform');
        return AppUpdateDecision.none;
      }

      return AppUpdateDecision(
        level: level,
        currentVersion: current,
        latestVersion: latestV ?? current,
        storeUrl: storeUrl,
      );
    } catch (e) {
      // Never block the app over a failed update check.
      AppLogger.warning('Update check failed: $e');
      return AppUpdateDecision.none;
    }
  }

  /// Compares two dotted versions ("1.2.3"). Returns <0 if [a] < [b], 0 if
  /// equal, >0 if [a] > [b]. Missing/garbage segments count as 0, so "1.2"
  /// == "1.2.0" and a malformed value never forces an update by accident.
  static int _compare(String a, String b) {
    final pa = a.split('.');
    final pb = b.split('.');
    final n = pa.length > pb.length ? pa.length : pb.length;
    for (var i = 0; i < n; i++) {
      final na = i < pa.length ? (int.tryParse(pa[i].trim()) ?? 0) : 0;
      final nb = i < pb.length ? (int.tryParse(pb[i].trim()) ?? 0) : 0;
      if (na != nb) return na < nb ? -1 : 1;
    }
    return 0;
  }
}
