import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/app_brand.dart';
import '../../core/theme/app_colors.dart';
import '../auth/login_screen.dart';
import 'widgets/flight_arc.dart';
import 'widgets/flight_arc_painter.dart';
import 'widgets/splash_layout.dart';

/// Brand splash: the name, and one flight over it.
///
/// The app opens on the night sky the whole palette is drawn from — midnight
/// at the top easing down into royal blue. The name fades up in a warm
/// script, then a small plane takes off from the foot of its first letter,
/// sweeps over the word on a glowing trail and lands just past the last,
/// where the light blooms and settles. A wish made over a name; the promise
/// of a trip before the app asks for anything.
///
/// Restraint is the point: one word, one arc, one light. Nothing loops and
/// nothing spins, so it never reads as a wait.
///
/// One controller drives everything through [SplashTimeline]: the word's fade
/// here, and the trail, plane and bloom in [SplashFlightPainter], which
/// repaints off the clock without rebuilding anything. The arc is measured
/// off the laid-out word ([SplashLayout]), so the plane starts and ends at
/// the word's two ends on every phone and at every text size.
///
/// With reduced motion the finished picture — word, full arc, resting glow —
/// is shown and simply held: the controller still measures the hold (it is a
/// wait, not an ornament), but nothing moves.
class SplashScreen extends StatefulWidget {
  const SplashScreen({
    super.key,
    this.hold = const Duration(milliseconds: 3000),
  });

  /// How long the splash stays up before handing over.
  final Duration hold;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _progress =
      AnimationController(
        vsync: this,
        duration: widget.hold,
        // Reduced motion would otherwise run the hold at a twentieth of its
        // length and flash the splash past.
        animationBehavior: AnimationBehavior.preserve,
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed) _handOver();
      });

  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    _progress.forward();
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  void _handOver() {
    if (_leaving || !mounted) return;
    _leaving = true;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 560),
        pageBuilder: (_, _, _) => const LoginScreen(),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool still = MediaQuery.disableAnimationsOf(context);
    final TextScaler textScaler = MediaQuery.textScalerOf(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.midnight,
        body: DecoratedBox(
          decoration: const BoxDecoration(gradient: AppColors.splashGradient),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final SplashLayout layout = SplashLayout.of(
                constraints.biggest,
                textScaler,
              );
              return Stack(
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: SplashFlightPainter(
                        progress: _progress,
                        arc: layout.arc,
                        em: layout.em,
                        still: still,
                      ),
                    ),
                  ),
                  Positioned.fromRect(
                    rect: layout.word,
                    child: _Reveal(
                      progress: _progress,
                      at: SplashTimeline.nameAt,
                      still: still,
                      lift: 8,
                      child: Text(
                        AppBrand.name,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.visible,
                        textScaler: textScaler,
                        style: SkywardWordmark.style(layout.fontSize),
                      ),
                    ),
                  ),
                  Positioned(
                    top: layout.taglineTop,
                    left: 32,
                    right: 32,
                    child: _Reveal(
                      progress: _progress,
                      at: SplashTimeline.taglineAt,
                      still: still,
                      child: Text(
                        AppBrand.tagline,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.2,
                          height: 1.3,
                          color: Colors.white.withValues(alpha: 0.65),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// A line of the splash fading (and settling [lift] points) into place as
/// the splash's own clock passes through its window.
///
/// Deliberately not [FadeInUp]: that runs a timer of its own, and the words
/// have to stay in step with the flight painted around them.
class _Reveal extends StatelessWidget {
  const _Reveal({
    required this.progress,
    required this.at,
    required this.child,
    this.still = false,
    this.lift = 6,
  });

  final Animation<double> progress;

  /// How far the line has arrived at a given clock value, 0..1.
  final double Function(double t) at;

  /// Reduced motion: shown, and not moving.
  final bool still;

  /// How far the line settles, in logical pixels.
  final double lift;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (still) return Opacity(opacity: 1, child: child);
    return AnimatedBuilder(
      animation: progress,
      child: child,
      builder: (context, child) {
        final double k = at(progress.value);
        return Opacity(
          opacity: k,
          child: Transform.translate(
            offset: Offset(0, (1 - k) * lift),
            child: child,
          ),
        );
      },
    );
  }
}
