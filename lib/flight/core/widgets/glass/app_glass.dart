import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';

import '../../theme/app_colors.dart';

/// The app's liquid glass, in the two places it sits.
///
/// **Light** glass floats over the canvas and photos — the tab bar, a back
/// button over a picture: iOS "regular" glass, a frosted white with dark
/// icons. **Dark** glass sits on the brand gradient and the night pages —
/// the back arrow and the actions on every blue bar: iOS "clear" glass, so
/// the royal blue shows through a bright rim, with white icons.
///
/// Adapted from the glass_nav project's glass widgets.
abstract final class AppGlass {
  /// The soft drop shadow floating glass casts, in the brand's midnight
  /// rather than black.
  static const List<BoxShadow> shadows = [
    BoxShadow(color: Color(0x1F0B0F2E), blurRadius: 24, offset: Offset(0, 8)),
  ];

  /// Where the light glass sits on iOS's Liquid Glass slider, Clear (0) to
  /// Tinted (1). At Clear, as iOS ships it: the page shows through the bar,
  /// lightly blurred and bent at the rim, with no milky wash over it.
  static const double lightTint = 0;

  static LiquidGlassSettings get lightSettings =>
      LiquidGlassSettings.ios27Regular(
        brightness: Brightness.light,
        tintAmount: lightTint,
      );

  static LiquidGlassAppearance get lightAppearance =>
      LiquidGlassAppearance.ios27Regular(brightness: Brightness.light);

  static LiquidGlassSettings get darkSettings =>
      LiquidGlassSettings.ios27Clear(tintAmount: 0.25);

  static const LiquidGlassAppearance darkAppearance =
      LiquidGlassAppearance.ios27Clear();

  /// The tab bar's glass: the home page's own white, as frosted glass — iOS
  /// "regular" light glass with enough tint that it reads as a surface over
  /// the white pages, the way the search card does, while the page still
  /// shows through it, blurred and bent at the rim.
  static LiquidGlassSettings get navSettings =>
      LiquidGlassSettings.ios27Regular(
        brightness: Brightness.light,
        tintAmount: 0.85,
      );

  static LiquidGlassAppearance get navAppearance =>
      LiquidGlassAppearance.ios27Regular(brightness: Brightness.light);

  /// Icons and labels on glass.
  static Color labelOn({required bool dark}) =>
      dark ? Colors.white : AppColors.ink;

  /// A layer of light or [dark] glass for [child]'s glass shapes.
  ///
  /// It shares its sample of the screen behind it with every other layer
  /// under the same [BackdropGroup] — a bar's back button and its action,
  /// the tab bar and the header bell — so the screen is read back once per
  /// frame rather than once per button. With no group above it, it makes
  /// its own.
  static Widget layer({required bool dark, required Widget child}) =>
      LiquidGlassLayer(
        settings: dark ? darkSettings : lightSettings,
        defaultAppearance: dark ? darkAppearance : lightAppearance,
        useBackdropGroup: true,
        child: child,
      );
}

/// A round liquid glass button with one icon — the back arrow, the bell, a
/// bar's action. It swells and stretches under the finger, the way iOS
/// glass controls do.
///
/// Under a glass layer — a blue bar's — it joins that layer, so swapping
/// one button for another never sets up new glass mid-animation. Anywhere
/// else it brings a layer of its own. [dark] picks the glass for a blue or
/// night background; leave it off over the canvas.
class GlassCircleButton extends StatelessWidget {
  const GlassCircleButton({
    super.key,
    required this.icon,
    this.onTap,
    this.size = 44,
    this.iconSize = 20,
    this.dark = false,
    this.showDot = false,
    this.dotColor = const Color(0xFFFFC24B),
    this.semanticLabel,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final double size;
  final double iconSize;

  /// Glass for the brand gradient or a night page, with a white icon.
  final bool dark;

  /// A small dot — something new behind the button.
  final bool showDot;
  final Color dotColor;

  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final Color color = AppGlass.labelOn(dark: dark);

    return Semantics(
      button: true,
      enabled: onTap != null,
      label: semanticLabel,
      child: GestureDetector(
        onTap: onTap == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                onTap!();
              },
        child: LiquidStretch(
          child: LiquidGlass.auto(
            settings: dark ? AppGlass.darkSettings : AppGlass.lightSettings,
            appearance: dark
                ? AppGlass.darkAppearance
                : AppGlass.lightAppearance,
            useBackdropGroup: true,
            shape: const LiquidOval(),
            shadows: dark ? const [] : AppGlass.shadows,
            child: GlassGlowLayer(
              child: GlassGlow(
                glowColor: const Color(0x29FFFFFF),
                child: SizedBox.square(
                  dimension: size,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Icon(icon, size: iconSize, color: color),
                      if (showDot)
                        Positioned(
                          top: size * 0.25,
                          right: size * 0.27,
                          child: Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: dotColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
