import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/press_effect.dart';
import '../../../core/widgets/primary_button.dart';
import 'profile_kit.dart';

/// Asks for a star rating and thanks the traveller for it.
Future<void> showRateSheet(BuildContext context) async {
  final int? stars = await showModalBottomSheet<int>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => const _RateSheet(),
  );
  if (stars == null || !context.mounted) return;
  showProfileToast(
    context,
    stars >= 4
        ? 'Thank you — $stars stars means a lot to the team'
        : 'Thanks for telling us — we read every rating',
    icon: AppIcons.ratingStarFilled,
  );
}

/// Five stars and a line that answers each one, so the choice feels heard
/// before it is sent. Brand blue, like every other chosen state in the app.
class _RateSheet extends StatefulWidget {
  const _RateSheet();

  @override
  State<_RateSheet> createState() => _RateSheetState();
}

class _RateSheetState extends State<_RateSheet> {
  int _stars = 0;

  static const List<String> _verdicts = [
    'Tap a star to rate',
    'Not for me',
    'Needs work',
    'It does the job',
    'Really good',
    'Love it',
  ];

  @override
  Widget build(BuildContext context) {
    return AppSheet(
      title: 'Enjoying Skyward?',
      subtitle: 'Your rating helps other travellers find us.',
      footer: AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: _stars == 0 ? 0.45 : 1,
        child: PrimaryButton(
          label: 'Submit rating',
          expand: true,
          onTap: _stars == 0 ? null : () => Navigator.of(context).pop(_stars),
        ),
      ),
      children: [
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (int i = 1; i <= 5; i++)
              PressEffect(
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => _stars = i);
                },
                scale: 0.85,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    transitionBuilder: (child, animation) =>
                        ScaleTransition(scale: animation, child: child),
                    child: Icon(
                      i <= _stars
                          ? AppIcons.ratingStarFilled
                          : AppIcons.ratingStar,
                      key: ValueKey(i <= _stars),
                      size: 38,
                      color: i <= _stars
                          ? AppColors.primary
                          : AppColors.inkFaint.withValues(alpha: 0.55),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 14),
        Center(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: Text(
              _verdicts[_stars],
              key: ValueKey(_stars),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.1,
                color: _stars == 0 ? AppColors.inkFaint : AppColors.ink,
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
      ],
    );
  }
}
