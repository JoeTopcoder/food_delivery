import 'dart:io' show Platform;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../services/platform/app_update_service.dart';
import '../../utils/app_logger.dart';

/// Shows an update prompt if [decision] calls for one.
///
/// - [UpdateLevel.forced]: a blocking dialog with only "Update Now" — the user
///   cannot dismiss it or back out until they update.
/// - [UpdateLevel.optional]: a dismissible dialog with "Update" and "Later".
///
/// Safe to call unconditionally; it no-ops for [UpdateLevel.none].
Future<void> showUpdatePromptIfNeeded(
  BuildContext context,
  AppUpdateDecision decision,
) async {
  if (decision.level == UpdateLevel.none) return;
  if (!context.mounted) return;

  final forced = decision.level == UpdateLevel.forced;

  await showDialog<void>(
    context: context,
    barrierDismissible: !forced,
    builder: (ctx) => PopScope(
      canPop: !forced, // forced update can't be backed out of
      child: AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFFF6B00).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.system_update_rounded,
                  color: Color(0xFFFF6B00)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(forced ? 'Update required' : 'Update available'),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              forced
                  ? 'A newer version of HotBite is required to keep ordering. '
                      'Please update to continue.'
                  : 'A new version of HotBite is available with the latest '
                      'improvements. Update now for the best experience.',
              style: const TextStyle(height: 1.35),
            ),
            if (decision.latestVersion.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                'Version ${decision.latestVersion}'
                '${decision.currentVersion.isNotEmpty ? '  •  you have ${decision.currentVersion}' : ''}',
                style: TextStyle(fontSize: 12, color: Colors.grey[600]),
              ),
            ],
          ],
        ),
        actions: [
          if (!forced)
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Later'),
            ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFFF6B00),
            ),
            onPressed: () async {
              await _openStore(decision.storeUrl);
              // For an optional update, close the dialog after sending them off.
              // A forced dialog stays up so they come back to a blocked app
              // until the new version is installed.
              if (!forced && ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('Update Now'),
          ),
        ],
      ),
    ),
  );
}

/// Opens the right store for the device. On Android it tries the market://
/// scheme first (opens the Play Store app directly), then falls back to the
/// configured https URL. On iOS it opens the configured App Store URL.
Future<void> _openStore(String storeUrl) async {
  try {
    if (Platform.isAndroid) {
      final market = Uri.parse(
          'market://details?id=${AppUpdateService.androidPackageId}');
      if (await canLaunchUrl(market)) {
        await launchUrl(market, mode: LaunchMode.externalApplication);
        return;
      }
    }
    if (storeUrl.isNotEmpty) {
      await launchUrl(Uri.parse(storeUrl),
          mode: LaunchMode.externalApplication);
    }
  } catch (e) {
    AppLogger.warning('Failed to open store: $e');
  }
}
