import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/fade_in_up.dart';
import '../../core/widgets/feature_page.dart';
import '../../data/account_store.dart';
import '../../data/flight_bookings_service.dart';
import '../flight_status/widgets/status_snack.dart';
import '../home/widgets/section_header.dart';
import '../select_flight/searching_route.dart';
import '../trips/trip_detail_screen.dart';
import 'notification_feed.dart';
import 'widgets/notification_tile.dart';

/// The inbox: flight alerts, fare drops, bookings and the odd offer, today's
/// first.
///
/// Every alert leads somewhere — a flight to its live status, a booking to
/// its trip, a fare to the search that quotes it — so the inbox is a way
/// into the app rather than a list to clear. Swiping one away can be taken
/// back, and topics switched off in Profile are held back with a line
/// saying so, rather than quietly vanishing.
class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  void _open(BuildContext context, AppNotification n) {
    NotificationFeed.instance.markRead(n);
    if (n.bookingReference case final reference?) {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => TripDetailScreen(reference: reference)),
      );
    } else if (n.route case final route?) {
      Navigator.of(context).push(SearchingRoute(query: route));
    }
  }

  void _dismiss(BuildContext context, AppNotification n) {
    final NotificationFeed feed = NotificationFeed.instance;
    feed.dismiss(n);
    showStatusSnack(
      context,
      'Notification removed',
      icon: AppIcons.trashBin,
      actionLabel: 'Undo',
      onAction: () => feed.restore(n),
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<FlightBooking>>(
      stream: FlightBookingsService().myBookingsStream(),
      builder: (context, snap) {
        // Feed the inbox from the customer's real bookings as they stream in.
        // Deferred so notifyListeners never fires during this build.
        if (snap.hasData) {
          final data = snap.data!;
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => NotificationFeed.instance.setBookings(data),
          );
        }
        return _buildInbox(context);
      },
    );
  }

  Widget _buildInbox(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        NotificationFeed.instance,
        AccountStore.instance,
      ]),
      builder: (context, _) {
        final NotificationFeed feed = NotificationFeed.instance;
        final List<AppNotification> visible = feed.visible;
        final List<AppNotification> hidden = feed.hidden;
        final DateTime now = DateTime.now();
        final DateTime today = DateUtils.dateOnly(now);
        final List<(String, List<AppNotification>)> groups = [
          (
            'Today',
            [
              for (final n in visible)
                if (!n.at.isBefore(today)) n,
            ],
          ),
          (
            'Earlier',
            [
              for (final n in visible)
                if (n.at.isBefore(today)) n,
            ],
          ),
        ]..removeWhere((group) => group.$2.isEmpty);

        final int unread = feed.unreadCount;
        int order = 1;
        return FeaturePage(
          title: 'Notifications',
          children: [
            PageGutter(
              child: FadeInUp(
                child: PageIntro(
                  overline:
                      '${Fmt.weekday(now)}, '
                      '${Fmt.dayMonth(now)}',
                  title: unread == 0
                      ? 'All caught up'
                      : '$unread new ${unread == 1 ? 'alert' : 'alerts'}',
                ),
              ),
            ),
            if (visible.isEmpty)
              const FadeInUp(order: 1, child: _EmptyInbox())
            else
              for (final (String label, List<AppNotification> items)
                  in groups) ...[
                const SizedBox(height: 24),
                PageGutter(
                  child: FadeInUp(
                    order: order++,
                    // The way to clear the lot rides on the first heading,
                    // and only while there is something to clear.
                    child: SectionHeader(
                      title: label,
                      actionLabel: label == groups.first.$1 && unread > 0
                          ? 'Mark all as read'
                          : null,
                      plainAction: true,
                      onAction: feed.markAllRead,
                    ),
                  ),
                ),

                const SizedBox(height: 12),
                for (final AppNotification n in items)
                  _InboxItem(
                    key: ValueKey(n.id),
                    notification: n,
                    unread: !feed.isRead(n),
                    order: order++,
                    onTap: () => _open(context, n),
                    onDismissed: () => _dismiss(context, n),
                  ),
              ],
            if (hidden.isNotEmpty) ...[
              const SizedBox(height: 14),
              PageGutter(
                child: FadeInUp(
                  order: order,
                  child: _HiddenHint(hidden: hidden),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// One message, swipeable away.
class _InboxItem extends StatelessWidget {
  const _InboxItem({
    super.key,
    required this.notification,
    required this.unread,
    required this.order,
    required this.onTap,
    required this.onDismissed,
  });

  final AppNotification notification;
  final bool unread;
  final int order;
  final VoidCallback onTap;
  final VoidCallback onDismissed;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
      child: FadeInUp(
        order: order,
        child: Dismissible(
          key: ValueKey('dismiss-${notification.id}'),
          direction: DismissDirection.endToStart,
          onDismissed: (_) => onDismissed(),
          background: Container(
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 22),
            decoration: BoxDecoration(
              color: AppColors.danger.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(22),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Remove',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.1,
                    color: AppColors.danger,
                  ),
                ),
                SizedBox(width: 7),
                Icon(AppIcons.trashBin, size: 18, color: AppColors.danger),
              ],
            ),
          ),
          child: NotificationTile(
            notification: notification,
            unread: unread,
            onTap: onTap,
          ),
        ),
      ),
    );
  }
}

/// Said, not hidden: which alerts a switched-off topic is holding back.
class _HiddenHint extends StatelessWidget {
  const _HiddenHint({required this.hidden});

  final List<AppNotification> hidden;

  @override
  Widget build(BuildContext context) {
    final List<String> topics = {
      for (final n in hidden)
        if (n.topic != null) n.topic!.label,
    }.toList();
    final int count = hidden.length;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: AppColors.cardBorder,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(AppIcons.eyeOff, size: 16, color: AppColors.inkFaint),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '$count ${count == 1 ? 'alert' : 'alerts'} hidden — '
              '${topics.join(' and ')} ${topics.length == 1 ? 'is' : 'are'} '
              'switched off in Profile › Notifications.',
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.35,
                fontWeight: FontWeight.w500,
                color: AppColors.inkMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyInbox extends StatelessWidget {
  const _EmptyInbox();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 70, 20, 40),
      child: Column(
        children: [
          Container(
            width: 76,
            height: 76,
            decoration: const BoxDecoration(
              color: AppColors.primarySoft,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              AppIcons.bellRing,
              size: 30,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Nothing here right now',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 270),
            child: Text(
              'Gate changes, delays and fare drops land here the moment '
              'they happen.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}
