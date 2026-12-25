import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';

/// How hard a password is to guess, 0 (unusable) to 4 (strong): a point for
/// reaching twelve characters past the eight required, and one each for
/// mixing case, adding a digit and adding a symbol.
int passwordScore(String password) {
  if (password.length < 8) return 0;
  int score = 0;
  if (password.length >= 12) score++;
  if (RegExp('[a-z]').hasMatch(password) &&
      RegExp('[A-Z]').hasMatch(password)) {
    score++;
  }
  if (RegExp(r'\d').hasMatch(password)) score++;
  if (RegExp(r'[^A-Za-z0-9]').hasMatch(password)) score++;
  return score.clamp(1, 4);
}

/// Four segments under the new password, filling — and warming from red
/// through brand blue to green — as it gets harder to guess. It names the
/// score as well as drawing it, so the colour is never the only signal.
class StrengthMeter extends StatelessWidget {
  const StrengthMeter({super.key, required this.password});

  final String password;

  static const List<String> _labels = [
    'Too short',
    'Weak',
    'Fair',
    'Good',
    'Strong',
  ];

  static const List<Color> _tints = [
    AppColors.danger,
    AppColors.danger,
    AppColors.primaryLift,
    AppColors.primary,
    AppColors.success,
  ];

  @override
  Widget build(BuildContext context) {
    final int score = passwordScore(password);
    final Color tint = _tints[score];

    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: password.isEmpty
          ? const SizedBox(width: double.infinity, height: 0)
          : Padding(
              padding: const EdgeInsets.fromLTRB(20, 11, 20, 1),
              child: Row(
                children: [
                  for (int i = 0; i < 4; i++) ...[
                    if (i > 0) const SizedBox(width: 5),
                    Expanded(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        curve: Curves.easeOut,
                        height: 4,
                        decoration: BoxDecoration(
                          color: i < score ? tint : AppColors.line,
                          borderRadius: BorderRadius.circular(100),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 64,
                    child: Text(
                      _labels[score],
                      textAlign: TextAlign.right,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.05,
                        color: tint,
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// What makes a password strong, ticked off as it is typed.
class PasswordChecklist extends StatelessWidget {
  const PasswordChecklist({super.key, required this.password});

  final String password;

  @override
  Widget build(BuildContext context) {
    final List<(String, bool)> rules = [
      ('At least 8 characters', password.length >= 8),
      ('12 or more for extra strength', password.length >= 12),
      (
        'Upper and lower case',
        RegExp('[a-z]').hasMatch(password) &&
            RegExp('[A-Z]').hasMatch(password),
      ),
      ('A number', RegExp(r'\d').hasMatch(password)),
      ('A symbol, like ! or #', RegExp(r'[^A-Za-z0-9]').hasMatch(password)),
    ];

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: AppColors.cardBorder,
      ),
      child: Column(
        children: [
          for (final (String rule, bool met) in rules)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  // A filled tick once met, an open ring until then.
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    child: met
                        ? const Icon(
                            AppIcons.check,
                            key: ValueKey(true),
                            size: 20,
                            color: AppColors.primary,
                          )
                        : Container(
                            key: const ValueKey(false),
                            width: 20,
                            height: 20,
                            padding: const EdgeInsets.all(1.5),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: AppColors.lineOnCanvas,
                                  width: 1.5,
                                ),
                              ),
                            ),
                          ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      rule,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: met ? AppColors.ink : AppColors.inkMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (password.isEmpty)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Icon(AppIcons.info, size: 14, color: AppColors.inkFaint),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Only the first is required',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.inkFaint,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
