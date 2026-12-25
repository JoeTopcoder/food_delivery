import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import 'press_effect.dart';

/// The brand call-to-action used for "Search Flight", "Book Flight"… — the
/// splash's midnight-to-royal gradient, unless given another [background].
class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    this.onTap,
    this.icon,
    this.expand = false,
    this.background = AppColors.primary,
    this.foreground = Colors.white,
    this.height = 54,
  });

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool expand;
  final Color background;
  final Color foreground;
  final double height;

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: onTap,
      scale: 0.96,
      child: Container(
        height: height,
        width: expand ? double.infinity : null,
        padding: const EdgeInsets.symmetric(horizontal: 26),
        // The brand blue is laid as the splash's gradient; any other colour a
        // caller asks for is painted flat.
        decoration: BoxDecoration(
          color: background == AppColors.primary ? null : background,
          gradient: background == AppColors.primary
              ? AppColors.actionGradient
              : null,
          borderRadius: BorderRadius.circular(100),
        ),
        child: Row(
          mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18, color: foreground),
              const SizedBox(width: 9),
            ],
            // Gives way with an ellipsis rather than overflowing when a long
            // label meets a narrow slot at a large text size.
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.15,
                  color: foreground,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
