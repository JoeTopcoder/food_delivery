import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/widgets/fade_in_up.dart';
import '../../core/widgets/feature_page.dart';
import '../../core/widgets/icon_tile.dart';
import '../../core/widgets/press_effect.dart';
import '../../core/widgets/soft_tag.dart';
import '../../data/account_store.dart';
import 'change_password_screen.dart';
import 'data/security_store.dart';
import 'widgets/profile_kit.dart';

/// How the account is locked, and where it is open: the password, Face ID,
/// two-step codes, the devices signed in — and, at the foot, the two privacy
/// rights that matter most, taking your data and leaving with it.
class SecurityScreen extends StatelessWidget {
  const SecurityScreen({super.key});

  static Future<void> _deleteAccount(BuildContext context) async {
    final bool confirmed = await showConfirmSheet(
      context,
      title: 'Delete your account?',
      message:
          'Your trips, travellers and cards go with it, and can’t be brought '
          'back. Flights already booked still fly.',
      confirmLabel: 'Delete',
      icon: AppIcons.deleteAccount,
    );
    if (!confirmed || !context.mounted) return;
    showProfileToast(
      context,
      'We’ve emailed a link to confirm the deletion',
      icon: AppIcons.mail,
    );
  }

  static Future<void> _signOutDevice(
    BuildContext context,
    SignedInDevice device,
  ) async {
    final bool confirmed = await showConfirmSheet(
      context,
      title: 'Sign out ${device.name}?',
      message:
          'It will need your password to get back in. Do this for any device '
          'you don’t recognise.',
      confirmLabel: 'Sign out',
      icon: AppIcons.logout,
    );
    if (!confirmed || !context.mounted) return;
    SecurityStore.instance.signOut(device.id);
    showProfileToast(
      context,
      '${device.name} signed out',
      icon: AppIcons.logout,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: SecurityStore.instance,
      builder: (context, _) {
        final SecurityStore security = SecurityStore.instance;
        final String phone = AccountStore.instance.profile.phone;
        final String phoneTail = phone.length > 4
            ? phone.substring(phone.length - 4)
            : phone;

        return FeaturePage(
          title: 'Security & privacy',
          children: [
            FadeInUp(
              child: PageGutter(
                child: _ShieldSummary(
                  checks: [
                    security.biometrics,
                    security.twoStep,
                    security.passwordFresh,
                  ],
                ),
              ),
            ),
            const SizedBox(height: 26),
            const FadeInUp(
              order: 1,
              child: PageGutter(child: BlockHeading(title: 'Signing in')),
            ),
            const SizedBox(height: 12),
            FadeInUp(
              order: 2,
              child: PageGutter(
                child: MenuGroup(
                  children: [
                    MenuRow(
                      icon: AppIcons.passwordKey,
                      label: 'Change password',
                      subtitle: security.passwordAge,
                      onTap: () =>
                          openPage(context, const ChangePasswordScreen()),
                    ),
                    MenuRow(
                      icon: AppIcons.biometrics,
                      label: 'Face ID sign-in',
                      subtitle: 'Open the app with a glance',
                      onTap: () => security.setBiometrics(!security.biometrics),
                      trailing: BrandSwitch(
                        value: security.biometrics,
                        onChanged: security.setBiometrics,
                      ),
                    ),
                    MenuRow(
                      icon: AppIcons.passwordCheck,
                      label: 'Two-step verification',
                      subtitle: security.twoStep
                          ? 'Codes go to •••• $phoneTail'
                          : 'A code by SMS on every new device',
                      onTap: () => security.setTwoStep(!security.twoStep),
                      trailing: BrandSwitch(
                        value: security.twoStep,
                        onChanged: security.setTwoStep,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 26),
            FadeInUp(
              order: 3,
              child: PageGutter(
                child: BlockHeading(
                  title: 'Signed-in devices',
                  caption:
                      '${security.devices.length} '
                      '${security.devices.length == 1 ? 'device' : 'devices'}'
                      ' — sign out any you don’t recognise',
                ),
              ),
            ),
            const SizedBox(height: 12),
            FadeInUp(
              order: 4,
              child: PageGutter(
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(26),
                    border: AppColors.cardBorder,
                  ),
                  child: AnimatedSize(
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: Column(
                      children: [
                        for (final (int i, SignedInDevice d)
                            in security.devices.indexed) ...[
                          if (i > 0) const InsetDivider(),
                          _DeviceRow(
                            device: d,
                            onSignOut: () => _signOutDevice(context, d),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 26),
            const FadeInUp(
              order: 5,
              child: PageGutter(child: BlockHeading(title: 'Your data')),
            ),
            const SizedBox(height: 12),
            FadeInUp(
              order: 6,
              child: PageGutter(
                child: MenuGroup(
                  children: [
                    MenuRow(
                      icon: AppIcons.dataExport,
                      label: 'Download my data',
                      subtitle: 'Everything we hold, as one file',
                      onTap: () => showProfileToast(
                        context,
                        'We’ll email your file to '
                        '${AccountStore.instance.profile.email} within a day',
                        icon: AppIcons.mail,
                      ),
                    ),
                    MenuRow(
                      icon: AppIcons.deleteAccount,
                      label: 'Delete account',
                      subtitle: 'Permanently, with everything in it',
                      danger: true,
                      onTap: () => _deleteAccount(context),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// A plain-words verdict at the top: how many of the account's protections
/// are on, drawn as three segments that fill as they are switched on.
class _ShieldSummary extends StatelessWidget {
  const _ShieldSummary({required this.checks});

  /// Face ID, two-step, and a password changed inside six months.
  final List<bool> checks;

  @override
  Widget build(BuildContext context) {
    final int on = checks.where((c) => c).length;
    final bool strong = on == checks.length;
    final String headline = switch (on) {
      3 => 'Your account is well protected',
      2 => 'Nearly there',
      _ => 'Your account could be safer',
    };
    final String body = strong
        ? 'Face ID, two-step codes and a recent password — nothing left '
              'to switch on.'
        : !checks[1]
        ? 'Turn on two-step verification — it stops almost every account '
              'takeover.'
        : !checks[0]
        ? 'Turn on Face ID so the app locks itself when your phone does.'
        : 'Your password is over six months old — time for a new one.';

    return ProfileCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconTile(
                icon: strong ? AppIcons.shield : AppIcons.securityUser,
                size: 44,
                iconSize: 20,
                background: strong
                    ? AppColors.success.withValues(alpha: 0.1)
                    : AppColors.primarySoft,
                foreground: strong ? AppColors.success : AppColors.primary,
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      headline,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$on of ${checks.length} protections on',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              for (int i = 0; i < checks.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 260),
                    height: 5,
                    decoration: BoxDecoration(
                      color: i < on
                          ? (strong ? AppColors.success : AppColors.primary)
                          : AppColors.line,
                      borderRadius: BorderRadius.circular(100),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Text(
            body,
            style: const TextStyle(
              fontSize: 12.5,
              height: 1.45,
              fontWeight: FontWeight.w500,
              color: AppColors.inkMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class _DeviceRow extends StatelessWidget {
  const _DeviceRow({required this.device, required this.onSignOut});

  final SignedInDevice device;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          IconTile(
            icon: device.desktop
                ? AppIcons.deviceDesktop
                : AppIcons.devicePhone,
            background: device.current
                ? AppColors.primarySoft
                : AppColors.surfaceAlt,
            foreground: device.current ? AppColors.primary : AppColors.ink,
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  device.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.15,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${device.client} · ${device.place}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppColors.inkFaint,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  device.lastActive,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: device.current
                        ? AppColors.success
                        : AppColors.inkMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (device.current)
            const SoftTag(label: 'This device', dense: true)
          else
            PressEffect(
              onTap: onSignOut,
              scale: 0.92,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(100),
                  border: AppColors.innerBorder,
                ),
                child: const Text(
                  'Sign out',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
