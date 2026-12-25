import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_icons.dart';
import 'press_effect.dart';

/// A labelled, tappable field — "Departure · Fri, 4 Sep", "Guests · 2 Adults".
///
/// The grey fill and the chevron are what mark a line as something to tap
/// rather than something to read.
class FieldChip extends StatelessWidget {
  const FieldChip({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.muted = false,
    this.showChevron = true,
    this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;

  /// An empty field — the value is a prompt rather than a choice.
  final bool muted;

  final bool showChevron;

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final Color foreground = muted ? AppColors.inkFaint : AppColors.ink;

    return PressEffect(
      onTap: onTap,
      scale: 0.97,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 11),
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(16),
          border: AppColors.innerBorder,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: Theme.of(context).textTheme.labelSmall),
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(
                  icon,
                  size: 15,
                  color: muted ? AppColors.inkFaint : AppColors.primary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.15,
                      color: foreground,
                    ),
                  ),
                ),
                if (showChevron)
                  const Icon(
                    AppIcons.chevronDown,
                    size: 12,
                    color: AppColors.inkFaint,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
