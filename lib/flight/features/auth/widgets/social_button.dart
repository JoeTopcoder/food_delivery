import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/press_effect.dart';

/// Brand marks bundled under `assets/flight/icons/`.
///
/// Sourced from the vendors' published SVGs (devicon for the four-colour
/// Google G, simple-icons for the Apple mark) and committed rather than
/// fetched at runtime — a login screen should not depend on the network to
/// draw its own buttons.
class BrandMark {
  BrandMark._();

  static const String google = 'assets/flight/icons/google.svg';
  static const String apple = 'assets/flight/icons/apple.svg';
}

/// One of the paired "continue with" buttons under the divider.
class SocialButton extends StatelessWidget {
  const SocialButton({
    super.key,
    required this.asset,
    required this.label,
    this.onTap,
    this.tint,
    this.iconSize = 19,
  });

  final String asset;
  final String label;
  final VoidCallback? onTap;

  /// Recolours a single-colour mark (Apple). Left null the artwork keeps its
  /// own palette, which is what the Google G needs.
  final Color? tint;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: onTap,
      scale: 0.97,
      child: Container(
        height: 54,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.lineOnCanvas),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SvgPicture.asset(
              asset,
              width: iconSize,
              height: iconSize,
              colorFilter: tint == null
                  ? null
                  : ColorFilter.mode(tint!, BlendMode.srcIn),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.1,
                  color: AppColors.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
