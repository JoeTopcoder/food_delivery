import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/widgets/circle_icon_button.dart';
import '../../core/widgets/fade_in_up.dart';
import '../../core/widgets/feature_page.dart';
import '../../core/widgets/press_effect.dart';
import '../../core/widgets/soft_tag.dart';
import '../../core/widgets/user_avatar.dart';
import '../../data/account_store.dart';
import '../../models/models.dart';
import 'data/passport_rules.dart';
import 'traveller_form_screen.dart';
import 'widgets/profile_kit.dart';

/// Everyone the account books for, the account holder pinned first.
///
/// Each card answers the two questions checkout will ask — who is this, and
/// can they fly on the passport we have — so a lapsing passport is seen here,
/// months early, rather than at the gate.
class TravellersScreen extends StatelessWidget {
  const TravellersScreen({super.key});

  static void _open(BuildContext context, [Traveller? traveller]) =>
      openPage(context, TravellerFormScreen(traveller: traveller));

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AccountStore.instance,
      builder: (context, _) {
        final List<Traveller> people = AccountStore.instance.travellers;

        return FeaturePage(
          title: 'Saved travellers',
          trailing: CircleIconButton(
            icon: AppIcons.userAdd,
            size: 44,
            iconSize: 19,
            onTap: () => _open(context),
          ),
          children: [
            const FadeInUp(
              child: PageGutter(
                child: PageIntro(
                  title: 'Who you fly with',
                  subtitle:
                      'Saved once, offered at every checkout. Names exactly '
                      'as on each passport.',
                ),
              ),
            ),
            const SizedBox(height: 20),
            for (final (int i, Traveller person) in people.indexed) ...[
              FadeInUp(
                order: i + 1,
                child: PageGutter(
                  child: _TravellerCard(
                    traveller: person,
                    onTap: () => _open(context, person),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            FadeInUp(
              order: people.length + 1,
              child: PageGutter(
                child: AddSlot(
                  icon: AppIcons.userAdd,
                  label: 'Add a traveller',
                  caption: 'Adults, children or infants',
                  onTap: () => _open(context),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _TravellerCard extends StatelessWidget {
  const _TravellerCard({required this.traveller, required this.onTap});

  final Traveller traveller;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final DateTime? born = traveller.dateOfBirth;
    final String age = born == null
        ? traveller.type.label
        : '${traveller.type.label} · ${PassportRules.ageLabel(born)}';

    return PressEffect(
      onTap: onTap,
      scale: 0.985,
      child: ProfileCard(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            UserAvatar(name: traveller.fullName, size: 48),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          '${traveller.title} ${traveller.fullName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                      if (traveller.isAccountHolder) ...[
                        const SizedBox(width: 8),
                        const SoftTag(
                          label: 'You',
                          background: AppColors.primary,
                          foreground: Colors.white,
                          dense: true,
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '$age · ${traveller.nationality}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: AppColors.inkMuted,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(
                        AppIcons.passportCard,
                        size: 14,
                        color: traveller.hasPassport
                            ? AppColors.inkFaint
                            : AppColors.inkFaint.withValues(alpha: 0.6),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        traveller.hasPassport
                            ? PassportRules.mask(traveller.passportNumber!)
                            : 'No passport',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.3,
                          color: AppColors.inkMuted,
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (traveller.hasPassport)
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: PassportTag(
                              expiry: traveller.passportExpiry!,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Padding(
              padding: EdgeInsets.only(top: 14),
              child: Icon(
                AppIcons.chevronRight,
                size: 15,
                color: AppColors.inkFaint,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
