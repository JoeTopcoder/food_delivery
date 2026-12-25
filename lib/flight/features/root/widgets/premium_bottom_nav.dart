import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/widgets/glass/app_glass.dart';
import '../../../core/widgets/glass/glass_tab_bar.dart';
import '../../../core/widgets/nav_icons.dart';

class NavDestination {
  const NavDestination({
    required this.label,
    required this.glyph,
    required this.id,
  });

  /// What the tab says under its icon.
  final String label;

  /// Drawn filled on the live tab and as an outline everywhere else.
  final NavGlyph glyph;

  /// The tab's stable name — its key is `nav-<id>`, whatever it is labelled.
  final String id;
}

const kNavDestinations = <NavDestination>[
  NavDestination(label: 'Home', glyph: NavGlyph.home, id: 'Home'),
  NavDestination(label: 'Flights', glyph: NavGlyph.flights, id: 'My Flights'),
  NavDestination(label: 'Status', glyph: NavGlyph.status, id: 'Status'),
  NavDestination(label: 'Profile', glyph: NavGlyph.profile, id: 'Profile'),
];

/// The app's tab bar, in liquid glass, in the home page's own style.
///
/// The bar is the search card as glass: frosted white with the same hairline
/// the cards carry, so it holds its edge over the white pages while they
/// scroll on, blurred, underneath. The live tab sits in a glass pill filled
/// with the Search Flight button's gradient, white icon and label; the rest
/// are in the page's muted ink. The boarding-pass scanner stands to the side
/// as a gradient glass disc — the swap control's twin — the way iOS sets
/// search apart from its tabs.
///
/// Dragging across the bar swells the pill into a clear glass lens that
/// follows the finger, its gradient falling away and each tab it reaches
/// turning brand blue under it; a tap only glides the pill over.
class PremiumBottomNav extends StatelessWidget {
  const PremiumBottomNav({
    super.key,
    required this.index,
    required this.onChanged,
    required this.onCenterTap,
  });

  final int index;
  final ValueChanged<int> onChanged;

  /// The scanner: opens the next boarding pass.
  final VoidCallback onCenterTap;

  /// The capsule's height, and the scanner's diameter.
  static const double barHeight = 64;

  /// Space between the capsule and the scanner.
  static const double gap = 10;

  /// The tab icons.
  static const double iconSize = 25;

  /// Found by this rather than by its icon.
  static const Key scanKey = ValueKey('nav-scan');

  /// How far the bar floats above the bottom of the screen: just clear of
  /// the home indicator on a phone that has one, clear of the edge on one
  /// that does not.
  static double bottomGapFor(BuildContext context) =>
      math.max(MediaQuery.viewPaddingOf(context).bottom, 24);

  /// The live tab's glass under its gradient: a white wash, so the lens it
  /// swells into on a drag is bright glass.
  static final Color indicatorColor = Colors.white.withValues(alpha: 0.35);

  /// The live tab's icon and label: white on the gradient pill.
  static const Color selectedColor = Colors.white;

  /// Every other tab's: the home page's muted ink.
  static const Color unselectedColor = AppColors.inkMuted;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, bottomGapFor(context)),
      child: SizedBox(
        height: barHeight,
        // One layer for the capsule and the scanner, so the two share a
        // single sample of the page behind them — in a group of its own, so
        // that sample is taken here, over the finished page. Shared with the
        // header's glass, it would be taken when the header paints, before
        // the page under the bar is drawn, and the bar would show blank
        // canvas instead of the page through the glass.
        //
        child: BackdropGroup(
          child: LiquidGlassLayer(
            settings: AppGlass.navSettings,
            defaultAppearance: AppGlass.navAppearance,
            useBackdropGroup: true,
            child: Row(
              children: [
                Expanded(
                  child: GlassTabBar(
                    height: barHeight,
                    selectedIndex: index,
                    onSelected: onChanged,
                    accentColor: selectedColor,
                    plainColor: unselectedColor,
                    indicatorTint: indicatorColor,
                    indicatorGradient: AppColors.actionGradient,
                    // Dragged, the pill clears into the glass lens, and the
                    // tab it reaches shows in brand blue.
                    lensAccentColor: AppColors.primary,
                    outlineColor: AppColors.lineOnCanvas,
                    tabs: [
                      for (final NavDestination d in kNavDestinations)
                        GlassTab(
                          key: ValueKey('nav-${d.id}'),
                          label: d.label,
                          icon: (selected, color) => NavIcon(
                            d.glyph,
                            filled: selected,
                            size: iconSize,
                            color: color,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: gap),
                _ScanButton(onTap: onCenterTap),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The scanner, as a round gradient glass button the height of the bar —
/// the swap control's twin: the one action that is not a tab, so it stands
/// apart from them.
class _ScanButton extends StatelessWidget {
  const _ScanButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      key: PremiumBottomNav.scanKey,
      button: true,
      label: 'Scan boarding pass',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.mediumImpact();
          onTap();
        },
        child: LiquidStretch(
          child: LiquidGlass(
            shape: const LiquidOval(),
            shadows: AppGlass.shadows,
            child: GlassGlowLayer(
              child: GlassGlow(
                glowColor: const Color(0x29FFFFFF),
                // The swap control's gradient, inset a hair so the glass
                // rim still catches the light round it.
                child: Container(
                  width: PremiumBottomNav.barHeight,
                  height: PremiumBottomNav.barHeight,
                  padding: const EdgeInsets.all(3),
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: AppColors.actionGradient,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      AppIcons.scanFrame,
                      size: 26,
                      color: Colors.white,
                    ),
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
