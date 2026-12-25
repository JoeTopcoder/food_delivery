import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:lottie/lottie.dart';

import '../theme/app_colors.dart';

/// A hold over a frosted copy of whatever is already on screen: one play of a
/// Lottie composition with a line of text under it.
///
/// It owns the timing. One controller drives the composition end to end and
/// [onDone] fires when it lands, so the wait is exactly one play with no loop
/// seam — and the frosting is derived from the same controller, so the glass
/// forms as the loader starts rather than snapping on.
///
/// Meant to be dropped into a [Stack] under a [Positioned.fill], or handed to
/// a transparent route: the blur works on whatever has been painted beneath it.
class FrostedLoader extends StatefulWidget {
  const FrostedLoader({
    super.key,
    required this.asset,
    required this.title,
    required this.subtitle,
    required this.onDone,
    this.delegates,
    this.hold = const Duration(milliseconds: 2600),
    this.box = const Size.square(230),
  });

  /// The composition to play, once, over the hold.
  final String asset;

  final String title;
  final String subtitle;

  /// Fired once the loader has played out.
  final VoidCallback onDone;

  /// Recolouring for the composition, which ships in its designer's palette.
  final LottieDelegates? delegates;

  final Duration hold;

  /// The box the composition is fitted into. Fixed, so the column does not
  /// jump when the composition finishes decoding.
  final Size box;

  /// Slice of [hold] the glass forms over.
  static const double _frostIn = 0.14;

  static const double _blur = 14;

  @override
  State<FrostedLoader> createState() => _FrostedLoaderState();
}

class _FrostedLoaderState extends State<FrostedLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _hold =
      AnimationController(
        vsync: this,
        duration: widget.hold,
        // A hold is a wait, not an ornament: reduced-motion settings shorten
        // decorative animations to a twentieth, which here would flash the
        // loader up and tear it away again.
        animationBehavior: AnimationBehavior.preserve,
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed) widget.onDone();
      });

  @override
  void initState() {
    super.initState();
    _hold.forward();
  }

  @override
  void dispose() {
    _hold.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _hold,
      builder: (context, _) {
        final double t = Curves.easeOut.transform(
          (_hold.value / FrostedLoader._frostIn).clamp(0.0, 1.0),
        );
        return AbsorbPointer(
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(
              sigmaX: FrostedLoader._blur * t,
              sigmaY: FrostedLoader._blur * t,
            ),
            child: ColoredBox(
              // Frosted rather than dimmed: the page stays visible behind the
              // glass, so the hold reads as the app working, not as a curtain
              // dropped over it.
              color: AppColors.surface.withValues(alpha: 0.68 * t),
              child: Opacity(
                opacity: t,
                // The loader is handed to a bare route as often as it is
                // dropped into a page, and text outside a [Material] falls
                // back to the framework's debug style — wrong font, yellow
                // underline. This is what keeps it in the app's own type.
                child: Material(
                  type: MaterialType.transparency,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: widget.box.width,
                          height: widget.box.height,
                          child: Lottie.asset(
                            widget.asset,
                            controller: _hold,
                            fit: BoxFit.contain,
                            delegates: widget.delegates,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          widget.title,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                            color: AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          widget.subtitle,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            letterSpacing: -0.05,
                            color: AppColors.inkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
