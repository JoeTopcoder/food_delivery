import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/widgets/choice_pills.dart';
import '../../core/widgets/fade_in_up.dart';
import '../../core/widgets/feature_page.dart';
import '../../core/widgets/press_effect.dart';
import '../../data/account_store.dart';
import '../../models/models.dart';
import '../home/widgets/airport_sheet.dart';
import 'widgets/profile_kit.dart';

/// How the traveller likes to fly, set once: seat, cabin, meal, and the
/// airport every search starts from.
///
/// Every choice is saved the moment it is made — there is no Save to forget,
/// because a preference is not a form, it is a setting.
class TravelPreferencesScreen extends StatelessWidget {
  const TravelPreferencesScreen({super.key});

  /// Applied to the store's preferences as they are at the tap, not as they
  /// were at the last build — two quick taps must not undo each other.
  static void _update(
    TravelPreferences Function(TravelPreferences current) change,
  ) {
    HapticFeedback.selectionClick();
    final AccountStore account = AccountStore.instance;
    account.updatePreferences(change(account.preferences));
  }

  static Future<void> _pickHome(BuildContext context) async {
    final UserProfile profile = AccountStore.instance.profile;
    final Airport? picked = await showAirportSheet(
      context,
      title: 'Home airport',
      selected: profile.homeAirport,
    );
    if (picked == null) return;
    AccountStore.instance.updateProfile(profile.copyWith(homeAirport: picked));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AccountStore.instance,
      builder: (context, _) {
        final TravelPreferences prefs = AccountStore.instance.preferences;
        final Airport home = AccountStore.instance.profile.homeAirport;

        return FeaturePage(
          title: 'Travel preferences',
          children: [
            const FadeInUp(
              child: PageGutter(
                child: PageIntro(
                  title: 'How you like to fly',
                  subtitle:
                      'Every booking starts from these — you can still '
                      'change them at checkout.',
                ),
              ),
            ),
            const SizedBox(height: 24),
            FadeInUp(
              order: 1,
              child: PageGutter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _SectionLabel(
                      title: 'Seat',
                      caption: 'We pick it for you when seats open',
                    ),
                    const SizedBox(height: 12),
                    // Equal heights, so a label that needs two lines at a
                    // large text size does not leave its tile taller than
                    // the other two.
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final (int i, SeatPreference seat)
                              in SeatPreference.values.indexed) ...[
                            if (i > 0) const SizedBox(width: 10),
                            Expanded(
                              child: _SeatTile(
                                seat: seat,
                                selected: prefs.seat == seat,
                                onTap: () =>
                                    _update((p) => p.copyWith(seat: seat)),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 26),
            const FadeInUp(
              order: 2,
              child: PageGutter(
                child: _SectionLabel(
                  title: 'Cabin',
                  caption: 'Searches open on this class',
                ),
              ),
            ),
            const SizedBox(height: 12),
            FadeInUp(
              order: 2,
              child: ChoicePills<CabinClass>(
                options: CabinClass.values,
                value: prefs.cabin,
                labelOf: (c) => c.label,
                onChanged: (c) => _update((p) => p.copyWith(cabin: c)),
              ),
            ),
            const SizedBox(height: 26),
            const FadeInUp(
              order: 3,
              child: PageGutter(
                child: _SectionLabel(
                  title: 'Meal',
                  caption: 'Ordered for you on flights that serve one',
                ),
              ),
            ),
            const SizedBox(height: 12),
            FadeInUp(
              order: 3,
              child: ChoicePills<MealPreference>(
                options: MealPreference.values,
                value: prefs.meal,
                labelOf: (m) => m.label,
                onChanged: (m) => _update((p) => p.copyWith(meal: m)),
              ),
            ),
            const SizedBox(height: 26),
            FadeInUp(
              order: 4,
              child: PageGutter(
                child: ProfileCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const CardHeading(
                        title: 'Home airport',
                        caption: 'Every new search starts from here.',
                      ),
                      PickerField(
                        label: 'Flying from',
                        icon: AppIcons.location,
                        value: '${home.city} · ${home.name}',
                        note: _Code(code: home.code),
                        onTap: () => _pickHome(context),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.title, required this.caption});

  final String title;
  final String caption;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.2,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          caption,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
            color: AppColors.inkMuted,
          ),
        ),
      ],
    );
  }
}

/// One seat choice, illustrated with the row it means: A B ‖ C D with the
/// seats it favours lit. The tile goes solid brand blue when chosen, as a
/// chosen seat does on the seat map.
class _SeatTile extends StatelessWidget {
  const _SeatTile({
    required this.seat,
    required this.selected,
    required this.onTap,
  });

  final SeatPreference seat;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: onTap,
      scale: 0.95,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        padding: const EdgeInsets.fromLTRB(8, 16, 8, 14),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.lineOnCanvas,
          ),
        ),
        child: Column(
          children: [
            _SeatRow(seat: seat, onBrand: selected),
            const SizedBox(height: 12),
            Text(
              seat.label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.15,
                color: selected ? Colors.white : AppColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SeatRow extends StatelessWidget {
  const _SeatRow({required this.seat, required this.onBrand});

  final SeatPreference seat;
  final bool onBrand;

  bool _lit(int i) => switch (seat) {
    SeatPreference.window => i == 0 || i == 3,
    SeatPreference.aisle => i == 1 || i == 2,
    SeatPreference.any => true,
  };

  @override
  Widget build(BuildContext context) {
    Widget seatAt(int i) {
      final bool lit = _lit(i);
      final Color color = onBrand
          ? Colors.white.withValues(alpha: lit ? 1 : 0.28)
          : (lit ? AppColors.primary : AppColors.line);
      return AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        width: 11,
        height: 14,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(3.5),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        seatAt(0),
        const SizedBox(width: 3),
        seatAt(1),
        const SizedBox(width: 9),
        seatAt(2),
        const SizedBox(width: 3),
        seatAt(3),
      ],
    );
  }
}

class _Code extends StatelessWidget {
  const _Code({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: AppColors.innerBorder,
      ),
      child: Text(
        code,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
          color: AppColors.ink,
        ),
      ),
    );
  }
}
