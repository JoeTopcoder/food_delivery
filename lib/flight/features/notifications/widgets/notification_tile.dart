import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/icon_tile.dart';
import '../../../core/widgets/press_effect.dart';
import '../../../data/mock_data.dart';
import '../../../models/models.dart';
import '../notification_feed.dart';

/// One message in the inbox: its mark, what happened, when, and — for the
/// ones that lead somewhere — where a tap goes.
///
/// Each kind wears its own glyph, and the well takes a colour only where the
/// app already gives that colour a meaning: red for a delay, green for a
/// landing or a confirmed booking, brand blue for a flight
/// that is boarding now. Everything else stays in the soft brand tint, so
/// the colours that do appear still say something.
class NotificationTile extends StatelessWidget {
  const NotificationTile({
    super.key,
    required this.notification,
    required this.unread,
    this.onTap,
  });

  final AppNotification notification;
  final bool unread;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (IconData icon, Color fill, Color ink) = _mark(notification.kind);
    final (IconData, String)? about = _about;

    return PressEffect(
      onTap: onTap,
      scale: 0.985,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(22),
          border: AppColors.cardBorder,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            IconTile(
              icon: icon,
              size: 42,
              iconSize: 19,
              background: fill,
              foreground: ink,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          notification.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: unread
                                ? FontWeight.w700
                                : FontWeight.w600,
                            letterSpacing: -0.2,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        ago(notification.at),
                        maxLines: 1,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: AppColors.inkFaint,
                        ),
                      ),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOut,
                        child: unread
                            ? Container(
                                key: const ValueKey('unread'),
                                margin: const EdgeInsets.only(left: 7),
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  color: AppColors.primary,
                                  shape: BoxShape.circle,
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    notification.body,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.38,
                      fontWeight: FontWeight.w500,
                      letterSpacing: -0.05,
                      color: unread ? AppColors.inkMuted : AppColors.inkFaint,
                    ),
                  ),
                  if (about != null) ...[
                    const SizedBox(height: 9),
                    _AboutTag(icon: about.$1, label: about.$2),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// What the message is about, as a small tag under it — the flight, the
  /// booking, the fare's date — so a title like "Gate assigned" never has
  /// to be read twice to know whose gate.
  (IconData, String)? get _about {
    final AppNotification n = notification;
    if (n.flight case final flight?) {
      return (AppIcons.plane, '${flight.code} · ${flight.route}');
    }
    if (n.bookingReference case final reference?) {
      return (AppIcons.ticketsIdle, reference);
    }
    if (n.route case final route?) {
      return (
        AppIcons.calendar,
        '${Fmt.weekday(route.date)}, ${Fmt.dayMonth(route.date)} · '
            '${route.cabin.label}',
      );
    }
    return null;
  }

  static (IconData, Color, Color) _mark(NotificationKind kind) =>
      switch (kind) {
        NotificationKind.checkIn => (
          AppIcons.checkIn,
          AppColors.primarySoft,
          AppColors.primary,
        ),
        NotificationKind.gate => (
          AppIcons.gateAssigned,
          AppColors.primarySoft,
          AppColors.primary,
        ),
        NotificationKind.delay => (
          AppIcons.timer,
          AppColors.danger.withValues(alpha: 0.1),
          AppColors.danger,
        ),
        NotificationKind.boarding => (
          AppIcons.boardingAlarm,
          AppColors.primary,
          Colors.white,
        ),
        NotificationKind.landed => (
          AppIcons.landing,
          AppColors.success.withValues(alpha: 0.12),
          AppColors.success,
        ),
        NotificationKind.priceDrop => (
          AppIcons.trendDown,
          AppColors.primarySoft,
          AppColors.primary,
        ),
        NotificationKind.booking => (
          AppIcons.ticketsIdle,
          AppColors.success.withValues(alpha: 0.12),
          AppColors.success,
        ),
        NotificationKind.offer => (
          AppIcons.discount,
          AppColors.surfaceAlt,
          AppColors.ink,
        ),
      };

  /// "Just now", "18m ago", "3h ago", "Yesterday", "30 Aug" — against the
  /// app's clock.
  static String ago(DateTime at) {
    final DateTime now = MockData.now;
    final Duration since = now.difference(at);
    if (since.inMinutes < 1) return 'Just now';
    if (since.inMinutes < 60) return '${since.inMinutes}m ago';
    final DateTime today = DateTime(now.year, now.month, now.day);
    if (!at.isBefore(today)) return '${since.inHours}h ago';
    if (!at.isBefore(today.subtract(const Duration(days: 1)))) {
      return 'Yesterday';
    }
    return Fmt.dayMonth(at);
  }
}

/// The small grey tag under a message — [SoftTag]'s shape, with a label
/// that gives way to an ellipsis rather than pushing out of the card at a
/// large text size.
class _AboutTag extends StatelessWidget {
  const _AboutTag({required this.icon, required this.label});

  final IconData icon;

  /// "JT 714 · DPS–CGK"
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(100),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: AppColors.inkMuted),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.05,
                color: AppColors.inkMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
