import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/widgets/brand_map_wash.dart';
import '../../../core/widgets/glass/app_glass.dart';
import '../../../core/widgets/gradient_app_bar.dart';
import 'sticky_search_bar.dart';

/// The brand-blue panel pinned to the top of the home screen, with a dotted
/// world map washed across it.
///
/// It never scrolls away. Open, it is [contentHeight] tall below the status
/// bar and the search card rides up over its foot; as the page scrolls it
/// folds, [collapse] running 0 to 1, down to a [barHeight] bar. The greeting
/// and headline fade out on the way, and [stickySearch] fades in to take
/// their place — so the top of the screen always holds the brand and, once
/// the card is gone, the search.
///
/// The bell stays put through the fold: it sits on the same line open and
/// folded, so nothing has to be hunted for after a scroll.
///
/// Switching tabs, [shown] hands the top of the screen to the shared tab bar
/// and back without anything moving: the band's foot eases between the panel
/// and the bar's height while its top stays at the edge of the screen, the
/// blue is painted in every frame, and only what is written on it fades.
class HomeHeroHeader extends StatelessWidget {
  const HomeHeroHeader({
    super.key,
    required this.name,
    this.onBellTap,
    this.collapse = 0,
    this.shown = 1,
    this.stickySearch,
  });

  final String name;
  final VoidCallback? onBellTap;

  /// How far the panel has folded into its bar: 0 open, 1 folded.
  final double collapse;

  /// How far Home is on screen while the tabs switch: 1 Home, 0 handed over
  /// to the shared bar — the band down to that bar's height and shape, its
  /// greeting, search and bell faded out.
  final double shown;

  /// What the folded bar carries. Only built once the panel starts folding.
  final Widget? stickySearch;

  /// Panel height below the status bar, open.
  static const double contentHeight = 180;

  /// Bar height below the status bar, folded.
  static const double barHeight = 70;

  /// How far the page scrolls while the panel folds.
  static const double foldDistance = contentHeight - barHeight;

  /// The panel's bottom corners, eased tighter as it folds into a bar.
  static double cornerRadius(double collapse) =>
      lerpDouble(34, 26, collapse.clamp(0.0, 1.0))!;

  /// How much of what is written on the band shows at [shown]: none until
  /// Home is halfway back, all of it once Home is fully there.
  static double handOverInk(double shown) =>
      ((shown - 0.5) / 0.5).clamp(0.0, 1.0);

  static String greetingFor(DateTime now) {
    if (now.hour < 12) return 'Good Morning';
    if (now.hour < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  /// The top row, open or folded: where the bell sits and what lines up
  /// with it.
  static const double _rowTop = 14;
  static const double _rowHeight = _GlassButton.size;

  @override
  Widget build(BuildContext context) {
    final double topInset = MediaQuery.viewPaddingOf(context).top;
    final double t = collapse.clamp(0.0, 1.0);
    final double s = shown.clamp(0.0, 1.0);

    // Handing over, what is written on the band is gone over the first half
    // and comes back over the second — the shared bar's title and action
    // take the other half, so the two never sit on top of each other.
    final double ink = handOverInk(s);

    // The open copy is gone a little past halfway, and the search arrives
    // over the second half — they never sit on top of each other.
    final double open = (1 - t / 0.55).clamp(0.0, 1.0) * ink;
    final double folded = ((t - 0.5) / 0.5).clamp(0.0, 1.0);

    // Handing over to the shared bar, the corners ease to the bar's.
    final double radius = lerpDouble(
      GradientAppBar.cornerRadius,
      cornerRadius(t),
      s,
    )!;

    return LayoutBuilder(
      builder: (context, box) {
        // Everything is laid out at the panel's own height and stays where
        // it is; the band over it is what eases — down to the bar the other
        // tabs share, top edge fixed.
        final double full = box.maxHeight;
        final double bar = math.min(full, topInset + GradientAppBar.rowExtent);
        final double band = lerpDouble(bar, full, s)!;

        return ClipRRect(
          clipper: _BandClip(height: band, radius: radius),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // The gradient spans the band, so once it is down to the bar's
              // height it is the bar's gradient exactly.
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: band,
                child: const DecoratedBox(
                  decoration: BoxDecoration(gradient: AppColors.brandGradient),
                ),
              ),
              const BrandMapWash(),
              if (open > 0)
                Positioned(
                  top: topInset + _rowTop,
                  left: 20,
                  right: 20 + _GlassButton.size + 12,
                  child: Opacity(
                    opacity: open,
                    child: Transform.translate(
                      offset: Offset(0, -10 * t),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            height: _rowHeight,
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                '${greetingFor(DateTime.now())}, $name',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w500,
                                  letterSpacing: -0.05,
                                  color: Colors.white.withValues(alpha: 0.86),
                                ),
                              ),
                            ),
                          ),
                          const Text(
                            'Where Are You Going?',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 26,
                              height: 1.15,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.45,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              if (stickySearch != null && folded > 0 && ink > 0)
                Positioned(
                  top:
                      topInset +
                      _rowTop +
                      (_rowHeight - StickySearchBar.height) / 2,
                  left: 20,
                  right: 20 + _GlassButton.size + 10,
                  child: Opacity(
                    opacity: folded * ink,
                    child: Transform.translate(
                      offset: Offset(0, 8 * (1 - folded)),
                      child: stickySearch,
                    ),
                  ),
                ),
              Positioned(
                top: topInset + _rowTop,
                right: 20,
                child: Opacity(
                  opacity: ink,
                  child: _GlassButton(icon: AppIcons.bell, onTap: onBellTap),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// The band's shape: full width, [height] down from the top edge, the two
/// bottom corners rounded by [radius].
class _BandClip extends CustomClipper<RRect> {
  const _BandClip({required this.height, required this.radius});

  final double height;
  final double radius;

  @override
  RRect getClip(Size size) => RRect.fromLTRBAndCorners(
    0,
    0,
    size.width,
    math.min(height, size.height),
    bottomLeft: Radius.circular(radius),
    bottomRight: Radius.circular(radius),
  );

  @override
  bool shouldReclip(_BandClip oldClipper) =>
      oldClipper.height != height || oldClipper.radius != radius;
}

class _GlassButton extends StatelessWidget {
  const _GlassButton({required this.icon, this.onTap});

  final IconData icon;
  final VoidCallback? onTap;

  static const double size = 42;

  @override
  Widget build(BuildContext context) {
    // Clear glass on the brand panel, with a dot for what is new.
    return GlassCircleButton(
      icon: icon,
      onTap: onTap,
      size: size,
      iconSize: 19,
      dark: true,
      showDot: true,
    );
  }
}
