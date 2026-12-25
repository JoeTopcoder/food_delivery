import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/circle_icon_button.dart';
import '../../core/widgets/fade_in_up.dart';
import '../../core/widgets/feature_page.dart';
import '../../core/widgets/icon_tile.dart';
import '../../core/widgets/press_effect.dart';
import '../../data/account_store.dart';
import '../../data/mock_data.dart';
import '../../models/models.dart';
import 'data/passport_rules.dart';
import 'traveller_form_screen.dart';
import 'widgets/passport_card.dart';
import 'widgets/profile_kit.dart';

/// The account holder's passport, set out as the data page itself, with what
/// its expiry means for travel — and the passports of everyone else saved,
/// so one lapsing in the family is caught here rather than at a counter.
class TravelDocumentsScreen extends StatelessWidget {
  const TravelDocumentsScreen({super.key});

  static void _edit(BuildContext context, Traveller traveller) =>
      openPage(context, TravellerFormScreen(traveller: traveller));

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AccountStore.instance,
      builder: (context, _) {
        final Traveller self = AccountStore.instance.self;
        final List<Traveller> others = AccountStore.instance.travellers
            .where((t) => !t.isAccountHolder)
            .toList();

        return FeaturePage(
          title: 'Travel documents',
          trailing: CircleIconButton(
            icon: AppIcons.edit,
            size: 44,
            iconSize: 18,
            onTap: () => _edit(context, self),
          ),
          children: [
            const FadeInUp(
              child: PageGutter(
                child: PageIntro(
                  title: 'Your passport',
                  subtitle:
                      'Shared only with the airline you fly, when you check '
                      'in.',
                ),
              ),
            ),
            const SizedBox(height: 18),
            FadeInUp(
              order: 1,
              child: PageGutter(
                child: self.hasPassport
                    ? PassportCard(traveller: self)
                    : AddSlot(
                        icon: AppIcons.passportCard,
                        label: 'Add your passport',
                        caption: 'Needed to check in for international flights',
                        onTap: () => _edit(context, self),
                      ),
              ),
            ),
            if (self.hasPassport) ...[
              const SizedBox(height: 14),
              FadeInUp(
                order: 2,
                child: PageGutter(
                  child: _ValidityCard(
                    expiry: self.passportExpiry!,
                    onEdit: () => _edit(context, self),
                  ),
                ),
              ),
            ],
            if (others.isNotEmpty) ...[
              const SizedBox(height: 28),
              const FadeInUp(
                order: 3,
                child: PageGutter(
                  child: BlockHeading(
                    title: 'Travellers’ passports',
                    caption: 'Everyone you book for',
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
                    child: Column(
                      children: [
                        for (final (int i, Traveller t) in others.indexed) ...[
                          if (i > 0) const InsetDivider(),
                          _PassportRow(
                            traveller: t,
                            onTap: () => _edit(context, t),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// What the expiry means, in words: how long is left, and the date a trip
/// abroad has to be back by under the six-month rule.
class _ValidityCard extends StatelessWidget {
  const _ValidityCard({required this.expiry, required this.onEdit});

  final DateTime expiry;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final PassportHealth health = PassportRules.healthOf(expiry);
    final bool trouble =
        health == PassportHealth.atRisk || health == PassportHealth.expired;
    final DateTime cutoff = DateTime(expiry.year, expiry.month - 6, expiry.day);

    final String headline = switch (health) {
      PassportHealth.valid => 'Good to fly',
      PassportHealth.renewSoon => 'Renew within the year',
      PassportHealth.atRisk => 'Renew before flying abroad',
      PassportHealth.expired => 'This passport has expired',
    };
    final String body = switch (health) {
      PassportHealth.valid || PassportHealth.renewSoon =>
        '${_left(expiry)} left. Most countries ask for six months on '
            'arrival, so trips abroad are covered until '
            '${Fmt.fullDate(cutoff)}.',
      PassportHealth.atRisk =>
        'Only ${_left(expiry).toLowerCase()} left — many countries refuse '
            'entry with under six months. Home flights are still fine.',
      PassportHealth.expired =>
        'It can’t be used to check in. Add your new passport to keep '
            'booking international flights.',
    };

    return ProfileCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconTile(
                icon: trouble ? AppIcons.warning : AppIcons.shield,
                size: 42,
                background: (trouble ? AppColors.danger : AppColors.success)
                    .withValues(alpha: 0.1),
                foreground: trouble ? AppColors.danger : AppColors.success,
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      headline,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      body,
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.45,
                        fontWeight: FontWeight.w500,
                        color: AppColors.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _ValidityRail(expiry: expiry),
          const SizedBox(height: 14),
          const Divider(height: 1, thickness: 1, color: AppColors.line),
          PressEffect(
            onTap: onEdit,
            scale: 0.98,
            child: const Padding(
              padding: EdgeInsets.only(top: 14),
              child: Row(
                children: [
                  Icon(AppIcons.edit, size: 16, color: AppColors.primary),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Update passport details',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.1,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  Icon(
                    AppIcons.chevronRight,
                    size: 14,
                    color: AppColors.primary,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// "4 years 8 months" · "5 months"
  static String _left(DateTime expiry) {
    final int months = PassportRules.monthsUntil(expiry).clamp(0, 1200);
    final int years = months ~/ 12;
    final int rest = months % 12;
    final String y = years == 0
        ? ''
        : '$years ${years == 1 ? 'year' : 'years'}';
    final String m = rest == 0 ? '' : '$rest ${rest == 1 ? 'month' : 'months'}';
    final String both = [y, m].where((s) => s.isNotEmpty).join(' ');
    return both.isEmpty
        ? 'Under a month'
        : both[0].toUpperCase() + both.substring(1);
  }
}

/// Today to expiry on one line, cut at the six-month mark: the solid run is
/// when a trip abroad can safely land, the faint red tail the months most
/// borders will refuse.
class _ValidityRail extends StatelessWidget {
  const _ValidityRail({required this.expiry});

  final DateTime expiry;

  @override
  Widget build(BuildContext context) {
    final DateTime now = MockData.now;
    final int total = expiry.difference(now).inDays;
    final double safe = total <= 0
        ? 0
        : ((total - 182) / total).clamp(0.0, 1.0);
    final PassportHealth health = PassportRules.healthOf(expiry);
    final Color tone = switch (health) {
      PassportHealth.valid || PassportHealth.renewSoon => AppColors.primary,
      _ => AppColors.danger,
    };

    return Column(
      children: [
        SizedBox(
          height: 8,
          child: Row(
            children: [
              if (safe > 0)
                Expanded(
                  flex: (safe * 1000).round(),
                  child: Container(
                    decoration: BoxDecoration(
                      color: tone,
                      borderRadius: BorderRadius.circular(100),
                    ),
                  ),
                ),
              if (safe > 0 && safe < 1) const SizedBox(width: 3),
              // The last six months: still a passport, but not one most
              // borders will take.
              if (safe < 1)
                Expanded(
                  flex: ((1 - safe) * 1000).round(),
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppColors.danger.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(100),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            const Text(
              'Today',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: AppColors.inkFaint,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                total <= 0
                    ? 'Expired ${Fmt.fullDate(expiry)}'
                    : 'Expires ${Fmt.fullDate(expiry)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.inkMuted,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _PassportRow extends StatelessWidget {
  const _PassportRow({required this.traveller, required this.onTap});

  final Traveller traveller;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: onTap,
      scale: 0.985,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            const IconTile(icon: AppIcons.passportCard),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    traveller.fullName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.15,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 6),
                  traveller.hasPassport
                      ? Row(
                          children: [
                            Text(
                              PassportRules.mask(traveller.passportNumber!),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.3,
                                color: AppColors.inkMuted,
                              ),
                            ),
                            const SizedBox(width: 8),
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
                        )
                      : const Text(
                          'No passport saved — add one',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: AppColors.inkFaint,
                          ),
                        ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(
              AppIcons.chevronRight,
              size: 15,
              color: AppColors.inkFaint,
            ),
          ],
        ),
      ),
    );
  }
}
