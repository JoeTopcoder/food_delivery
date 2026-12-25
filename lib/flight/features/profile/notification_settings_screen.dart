import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_icons.dart';
import '../../core/widgets/fade_in_up.dart';
import '../../core/widgets/feature_page.dart';
import '../../data/account_store.dart';
import '../../models/models.dart';
import 'widgets/profile_kit.dart';

/// Which messages reach the phone — one switch per kind, each saying exactly
/// what it sends, so switching one off is a decision rather than a guess.
///
/// Named apart from the notifications inbox the home bell opens: that is
/// what has been sent, this is what may be.
class NotificationSettingsScreen extends StatelessWidget {
  const NotificationSettingsScreen({super.key});

  static IconData _iconFor(NotificationTopic topic) => switch (topic) {
    NotificationTopic.flightUpdates => AppIcons.flightTracking,
    NotificationTopic.checkIn => AppIcons.checkIn,
    NotificationTopic.boarding => AppIcons.ticketsIdle,
    NotificationTopic.priceAlerts => AppIcons.trendDown,
    NotificationTopic.offers => AppIcons.discount,
  };

  /// Trip messages first, then the ones that sell.
  static const List<NotificationTopic> _trip = [
    NotificationTopic.flightUpdates,
    NotificationTopic.checkIn,
    NotificationTopic.boarding,
  ];
  static const List<NotificationTopic> _deals = [
    NotificationTopic.priceAlerts,
    NotificationTopic.offers,
  ];

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AccountStore.instance,
      builder: (context, _) {
        final AccountStore account = AccountStore.instance;

        Widget group(List<NotificationTopic> topics) => MenuGroup(
          children: [
            for (final NotificationTopic topic in topics)
              MenuRow(
                icon: _iconFor(topic),
                label: topic.label,
                subtitle: topic.description,
                onTap: () => account.setNotification(
                  topic,
                  !account.notificationOn(topic),
                ),
                trailing: BrandSwitch(
                  value: account.notificationOn(topic),
                  onChanged: (on) => account.setNotification(topic, on),
                ),
              ),
          ],
        );

        return FeaturePage(
          title: 'Notifications',
          children: [
            const FadeInUp(
              child: PageGutter(
                child: PageIntro(
                  title: 'What we tell you',
                  subtitle: 'Choose which messages reach your phone.',
                ),
              ),
            ),
            const SizedBox(height: 24),
            const FadeInUp(
              order: 1,
              child: PageGutter(
                child: BlockHeading(
                  title: 'Your trips',
                  caption: 'Time-critical — we suggest keeping these on',
                ),
              ),
            ),
            const SizedBox(height: 12),
            FadeInUp(order: 2, child: PageGutter(child: group(_trip))),
            const SizedBox(height: 26),
            const FadeInUp(
              order: 3,
              child: PageGutter(
                child: BlockHeading(
                  title: 'Fares & offers',
                  caption: 'Never more than one a week',
                ),
              ),
            ),
            const SizedBox(height: 12),
            FadeInUp(order: 4, child: PageGutter(child: group(_deals))),
            const SizedBox(height: 20),
            FadeInUp(
              order: 5,
              child: PageGutter(
                child: InfoNote(
                  icon: AppIcons.mail,
                  text:
                      'Booking confirmations and receipts always go to '
                      '${account.profile.email}, whatever is switched off '
                      'here.',
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
