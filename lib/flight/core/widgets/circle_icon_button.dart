import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import 'glass/app_glass.dart';
import 'gradient_app_bar.dart';
import 'press_effect.dart';

/// Round icon button used for the back arrow, the bell, a bar's action…
///
/// It is liquid glass: clear glass with a white icon on the brand gradient
/// (inside [OnBrand]) or wherever [dark] says the backdrop is night, and
/// frosted light glass with a dark icon over the canvas.
///
/// Passing a [background] opts out of the glass for a plain solid disc — for
/// the odd button that sits inside a card rather than on a bar.
class CircleIconButton extends StatelessWidget {
  const CircleIconButton({
    super.key,
    required this.icon,
    this.onTap,
    this.size = defaultSize,
    this.iconSize = 20,
    this.dark,
    this.background,
    this.foreground,
    this.border,
    this.showDot = false,
  });

  /// Diameter unless a caller says otherwise. Public so a layout measured
  /// around one of these buttons can be measured off the button itself.
  static const double defaultSize = 46;

  final IconData icon;
  final VoidCallback? onTap;
  final double size;
  final double iconSize;

  /// Glass for a dark backdrop. Defaults to whether the button sits on the
  /// brand gradient.
  final bool? dark;

  /// A solid disc instead of glass, in these colours.
  final Color? background;
  final Color? foreground;
  final Color? border;

  final bool showDot;

  @override
  Widget build(BuildContext context) {
    final Color? solid = background;
    if (solid == null) {
      return GlassCircleButton(
        icon: icon,
        onTap: onTap,
        size: size,
        iconSize: iconSize,
        dark: dark ?? OnBrand.of(context),
        showDot: showDot,
        dotColor: AppColors.secondary,
      );
    }

    final Color foreground = this.foreground ?? AppColors.ink;
    final Color border = this.border ?? AppColors.lineOnCanvas;
    return PressEffect(
      onTap: onTap,
      scale: 0.9,
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: solid,
                shape: BoxShape.circle,
                border: Border.all(color: border),
              ),
              child: Icon(icon, size: iconSize, color: foreground),
            ),
            if (showDot)
              Positioned(
                right: 12,
                top: 12,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: AppColors.primaryDeep,
                    shape: BoxShape.circle,
                    border: Border.all(color: solid, width: 1.6),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
