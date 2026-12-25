import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/brand_tab_page.dart';
import '../../core/widgets/fade_in_up.dart';
import '../../core/widgets/press_effect.dart';
import '../../core/widgets/user_avatar.dart';
import '../../data/account_store.dart';
import '../../data/trip_store.dart';
import '../../models/models.dart';
import '../auth/login_screen.dart';
import 'change_password_screen.dart';
import 'contact_screen.dart';
import 'data/passport_rules.dart';
import 'data/security_store.dart';
import 'edit_profile_screen.dart';
import 'help_centre_screen.dart';
import 'language_currency_screen.dart';
import 'notification_settings_screen.dart';
import 'payment_methods_screen.dart';
import 'security_screen.dart';
import 'terms_screen.dart';
import 'travel_documents_screen.dart';
import 'travel_preferences_screen.dart';
import 'travellers_screen.dart';
import 'widgets/profile_kit.dart';
import 'widgets/rate_sheet.dart';

/// The account tab: who you are, where you have been, and every setting the
/// app keeps for you.
///
/// Calm on purpose. The traveller sits on the canvas itself rather than in a
/// card, the three numbers under them are counted off the trips (nothing to
/// earn, nothing to chase), and everything else is a grouped list — one
/// look, one icon colour, one chevron — so the page reads like a settings
/// screen people already know how to use.
///
/// Live off the stores: an edited name, a new card or a trip that has just
/// landed shows here the moment it happens, with no refresh.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  /// Every store the tab reads, as one, so a change to any rebuilds it.
  static final Listenable _stores = Listenable.merge([
    AccountStore.instance,
    TripStore.instance,
    SecurityStore.instance,
  ]);

  /// The tab bar's title — the root draws the bar, so the tab says once what
  /// goes in it.
  static const String barTitle = 'Profile';

  /// The tab bar's action: the settings shortcuts.
  static Widget barAction(BuildContext context) => BrandTabAction(
    icon: AppIcons.settings,
    tooltip: 'Settings',
    onTap: () => _openSettings(context),
  );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _stores,
      builder: (context, _) {
        final AccountStore account = AccountStore.instance;
        final TripStore trips = TripStore.instance;

        return BrandTabPage(
          title: ProfileScreen.barTitle,
          action: ProfileScreen.barAction(context),
          children: [
            FadeInUp(
              order: 1,
              child: _Identity(
                profile: account.profile,
                onEdit: () => openPage(context, const EditProfileScreen()),
              ),
            ),
            const SizedBox(height: 24),
            FadeInUp(
              order: 2,
              child: _TravelStats(flown: trips.past, ahead: trips.upcoming),
            ),
            const SizedBox(height: 30),
            FadeInUp(
              order: 3,
              child: _Section(
                title: 'Account',
                child: _AccountGroup(account: account),
              ),
            ),
            const SizedBox(height: 26),
            FadeInUp(
              order: 4,
              child: _Section(
                title: 'Preferences',
                child: _PreferencesGroup(account: account),
              ),
            ),
            const SizedBox(height: 26),
            const FadeInUp(
              order: 5,
              child: _Section(title: 'Security', child: _SecurityGroup()),
            ),
            const SizedBox(height: 26),
            const FadeInUp(
              order: 6,
              child: _Section(title: 'Support', child: _SupportGroup()),
            ),
            const SizedBox(height: 26),
            FadeInUp(
              order: 7,
              child: _SignOutButton(onTap: () => _signOut(context)),
            ),
            const SizedBox(height: 22),
            const FadeInUp(order: 8, child: _VersionLine()),
          ],
        );
      },
    );
  }

  /// The gear: a shortcut to the settings that change how the app behaves,
  /// rather than who you are.
  static void _openSettings(BuildContext context) {
    void go(BuildContext sheet, Widget page) {
      Navigator.of(sheet).pop();
      openPage(context, page);
    }

    showAppSheet<void>(
      context,
      title: 'Settings',
      subtitle: 'How the app looks after you',
      children: [
        Builder(
          builder: (sheet) => Column(
            children: [
              SheetAction(
                icon: AppIcons.bell,
                label: 'Notifications',
                subtitle: 'Flight updates, check-in and offers',
                onTap: () => go(sheet, const NotificationSettingsScreen()),
              ),
              SheetAction(
                icon: AppIcons.planeOutline,
                label: 'Travel preferences',
                subtitle: 'Seat, meal, cabin and home airport',
                onTap: () => go(sheet, const TravelPreferencesScreen()),
              ),
              SheetAction(
                icon: AppIcons.shield,
                label: 'Security & privacy',
                subtitle: 'Password, Face ID and devices',
                onTap: () => go(sheet, const SecurityScreen()),
              ),
              SheetAction(
                icon: AppIcons.language,
                label: 'Language & currency',
                subtitle: 'How the app reads and prices',
                onTap: () => go(sheet, const LanguageCurrencyScreen()),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Back to the front door. Trips and settings stay with the account, so
  /// nothing is reset — the next sign-in finds everything where it was.
  static Future<void> _signOut(BuildContext context) async {
    final bool confirmed = await showConfirmSheet(
      context,
      title: 'Sign out of Skyward?',
      message:
          'Your trips, travellers and cards stay with your account — sign '
          'back in to pick up where you left off.',
      confirmLabel: 'Sign out',
      icon: AppIcons.logout,
    );
    if (!confirmed || !context.mounted) return;
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 420),
        pageBuilder: (_, _, _) => const LoginScreen(),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: child,
        ),
      ),
      (_) => false,
    );
  }
}

// ── Who you are ─────────────────────────────────────────────────────────────

/// The traveller, centred on the canvas: portrait, name, how to reach them
/// and where they fly from — then the one thing to do about it.
///
/// No card around it. The groups below are cards; the person is not one more
/// of them, and the open canvas is what makes the header feel unhurried.
class _Identity extends StatelessWidget {
  const _Identity({required this.profile, required this.onEdit});

  final UserProfile profile;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const SizedBox(height: 6),
        PressEffect(
          onTap: onEdit,
          scale: 0.96,
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.surface,
              border: Border.all(color: AppColors.lineOnCanvas),
            ),
            child: UserAvatar(
              name: profile.fullName,
              imageUrl: profile.avatarUrl,
              size: 88,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          profile.fullName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 23,
            height: 1.15,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          profile.email,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
            letterSpacing: -0.1,
            color: AppColors.inkMuted,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(AppIcons.location, size: 14, color: AppColors.primary),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                'Flies from ${profile.homeAirport.city} · '
                '${profile.homeAirport.code}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.05,
                  color: AppColors.inkMuted,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        PressEffect(
          onTap: onEdit,
          scale: 0.95,
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(100),
              border: AppColors.cardBorder,
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(AppIcons.edit, size: 15, color: AppColors.primary),
                SizedBox(width: 8),
                Text(
                  'Edit profile',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.1,
                    color: AppColors.ink,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Three honest numbers off the trip store — what has been flown, how many
/// cities it touched, and what is still to come. Counted, never awarded:
/// there is no balance here to grow.
class _TravelStats extends StatelessWidget {
  const _TravelStats({required this.flown, required this.ahead});

  final List<Booking> flown;
  final List<Booking> ahead;

  @override
  Widget build(BuildContext context) {
    // Every city a flown leg left from or landed in, home included — a
    // connection counts too, since the traveller was there.
    final Set<String> cities = {
      for (final Booking b in flown)
        for (final Flight f in b.flights) ...[f.from.city, f.to.city],
    };

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: AppColors.cardBorder,
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Expanded(
              child: _Stat(
                key: const ValueKey('stat-flown'),
                value: flown.length,
                label: flown.length == 1 ? 'Trip flown' : 'Trips flown',
              ),
            ),
            const _StatDivider(),
            Expanded(
              child: _Stat(
                key: const ValueKey('stat-cities'),
                value: cities.length,
                label: cities.length == 1 ? 'City' : 'Cities',
              ),
            ),
            const _StatDivider(),
            Expanded(
              child: _Stat(
                key: const ValueKey('stat-upcoming'),
                value: ahead.length,
                label: 'Upcoming',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({super.key, required this.value, required this.label});

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$value',
            maxLines: 1,
            style: const TextStyle(
              fontSize: 22,
              height: 1.15,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.4,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: AppColors.inkFaint,
            ),
          ),
        ],
      ),
    );
  }
}

/// The hairline between two numbers, held off the card's top and foot.
class _StatDivider extends StatelessWidget {
  const _StatDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      margin: const EdgeInsets.symmetric(vertical: 4),
      color: AppColors.line,
    );
  }
}

// ── The lists ───────────────────────────────────────────────────────────────

/// A quiet label over a group — small and muted, so the rows carry the page
/// and the headings only sort them.
class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 6, bottom: 10),
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.05,
              color: AppColors.inkMuted,
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// Who you are and how you pay — the things a booking is filled in from.
class _AccountGroup extends StatelessWidget {
  const _AccountGroup({required this.account});

  final AccountStore account;

  @override
  Widget build(BuildContext context) {
    final int people = account.travellers.length;
    final int cards = account.paymentMethods.length;
    final Traveller self = account.self;

    return MenuGroup(
      alignDividers: true,
      children: [
        MenuRow(
          icon: AppIcons.user,
          label: 'Personal information',
          accent: true,
          onTap: () => openPage(context, const EditProfileScreen()),
        ),
        MenuRow(
          icon: AppIcons.people,
          label: 'Saved travellers',
          value: '$people',
          accent: true,
          onTap: () => openPage(context, const TravellersScreen()),
        ),
        MenuRow(
          icon: AppIcons.card,
          label: 'Payment methods',
          value: switch (cards) {
            0 => 'None',
            1 => '1 card',
            _ => '$cards cards',
          },
          accent: true,
          onTap: () => openPage(context, const PaymentMethodsScreen()),
        ),
        MenuRow(
          icon: AppIcons.passportCard,
          label: 'Travel documents',
          value: self.passportExpiry == null
              ? 'Add passport'
              : switch (PassportRules.healthOf(self.passportExpiry!)) {
                  PassportHealth.valid => 'Valid',
                  PassportHealth.renewSoon => 'Renew soon',
                  PassportHealth.atRisk => 'Expiring',
                  PassportHealth.expired => 'Expired',
                },
          accent: true,
          onTap: () => openPage(context, const TravelDocumentsScreen()),
        ),
      ],
    );
  }
}

/// How the traveller likes to fly, and how the app talks to them.
class _PreferencesGroup extends StatelessWidget {
  const _PreferencesGroup({required this.account});

  final AccountStore account;

  @override
  Widget build(BuildContext context) {
    final int on = NotificationTopic.values
        .where(account.notificationOn)
        .length;
    final TravelPreferences prefs = account.preferences;

    return MenuGroup(
      alignDividers: true,
      children: [
        MenuRow(
          icon: AppIcons.planeOutline,
          label: 'Travel preferences',
          value: switch (prefs.seat) {
            SeatPreference.any => 'Any seat',
            final SeatPreference seat => '${seat.label} seat',
          },
          accent: true,
          onTap: () => openPage(context, const TravelPreferencesScreen()),
        ),
        MenuRow(
          icon: AppIcons.bell,
          label: 'Notifications',
          value: on == 0 ? 'Off' : '$on on',
          accent: true,
          onTap: () => openPage(context, const NotificationSettingsScreen()),
        ),
        MenuRow(
          icon: AppIcons.language,
          label: 'Language & currency',
          value: '${prefs.currency} · ${prefs.language}',
          accent: true,
          onTap: () => openPage(context, const LanguageCurrencyScreen()),
        ),
      ],
    );
  }
}

/// The lock on the account: the password on its own line, because it is the
/// one people come looking for, and everything else behind it.
class _SecurityGroup extends StatelessWidget {
  const _SecurityGroup();

  @override
  Widget build(BuildContext context) {
    final SecurityStore security = SecurityStore.instance;
    final int on = [
      security.biometrics,
      security.twoStep,
      security.passwordFresh,
    ].where((check) => check).length;

    return MenuGroup(
      alignDividers: true,
      children: [
        MenuRow(
          icon: AppIcons.passwordKey,
          label: 'Password',
          // "Changed 3 months ago" → "3 months ago": the row already says
          // what changed.
          value: security.passwordAge.replaceFirst('Changed ', ''),
          accent: true,
          onTap: () => openPage(context, const ChangePasswordScreen()),
        ),
        MenuRow(
          icon: AppIcons.shield,
          label: 'Security & privacy',
          value: '$on of 3 on',
          accent: true,
          onTap: () => openPage(context, const SecurityScreen()),
        ),
      ],
    );
  }
}

class _SupportGroup extends StatelessWidget {
  const _SupportGroup();

  @override
  Widget build(BuildContext context) {
    return MenuGroup(
      alignDividers: true,
      children: [
        MenuRow(
          icon: AppIcons.help,
          label: 'Help centre',
          accent: true,
          onTap: () => openPage(context, const HelpCentreScreen()),
        ),
        MenuRow(
          icon: AppIcons.support,
          label: 'Contact us',
          value: '24/7',
          accent: true,
          onTap: () => openPage(context, const ContactScreen()),
        ),
        MenuRow(
          icon: AppIcons.star,
          label: 'Rate the app',
          accent: true,
          onTap: () => showRateSheet(context),
        ),
        MenuRow(
          icon: AppIcons.termsBook,
          label: 'Terms & privacy',
          accent: true,
          onTap: () => openPage(context, const TermsScreen()),
        ),
      ],
    );
  }
}

// ── The foot ────────────────────────────────────────────────────────────────

/// Sign out as a button of its own rather than one more row: centred, in the
/// danger red, and set apart from the lists so it is never tapped on the way
/// to something else.
class _SignOutButton extends StatelessWidget {
  const _SignOutButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: onTap,
      scale: 0.98,
      child: Container(
        height: 56,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(22),
          border: AppColors.cardBorder,
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(AppIcons.logout, size: 18, color: AppColors.danger),
            SizedBox(width: 9),
            Text(
              'Sign out',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.15,
                color: AppColors.danger,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VersionLine extends StatelessWidget {
  const _VersionLine();

  @override
  Widget build(BuildContext context) {
    return const Text(
      'Skyward · Version 1.0.0 (24)',
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w500,
        color: AppColors.inkFaint,
      ),
    );
  }
}
