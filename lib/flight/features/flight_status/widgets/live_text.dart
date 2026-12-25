import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';

/// A figure that rolls as it changes — "24m 08s" turning to "24m 07s" moves
/// only the last digit, up and out, the way a departures board flips.
///
/// Each digit is its own cell, keyed from the right, so as a count runs down
/// the units stay in place while the tens tick over above them, and a
/// figure losing a digit ("10m" to "9m") does not shuffle the rest along.
/// The words between the digits — "h", "min ago" — are set whole, so their
/// letters keep their kerning. Figures are tabular: a 1 is as wide as an 8,
/// and nothing beside the count jitters as it runs.
///
/// With reduced motion it is plain text, set in one piece.
class RollingText extends StatelessWidget {
  const RollingText(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  static const Duration duration = Duration(milliseconds: 380);

  static final RegExp _tokens = RegExp(r'\d|\D+');

  @override
  Widget build(BuildContext context) {
    final TextStyle figures = style.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    if (MediaQuery.disableAnimationsOf(context)) {
      return Text(text, maxLines: 1, softWrap: false, style: figures);
    }

    final List<String> tokens = [
      for (final Match m in _tokens.allMatches(text)) m[0]!,
    ];
    return Semantics(
      label: text,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (int i, String token) in tokens.indexed)
            _Cell(
              key: ValueKey(tokens.length - i),
              token: token,
              style: figures,
            ),
        ],
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell({super.key, required this.token, required this.style});

  final String token;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: AnimatedSwitcher(
        duration: RollingText.duration,
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.center,
          children: [...previous, ?current],
        ),
        // In from below, out over the top. The switcher runs a leaving
        // child's animation backwards, which is how the two are told apart.
        transitionBuilder: (child, animation) => AnimatedBuilder(
          animation: animation,
          child: child,
          builder: (context, child) {
            final double t = animation.value;
            final bool leaving = animation.status == AnimationStatus.reverse;
            return FractionalTranslation(
              translation: Offset(0, (1 - t) * (leaving ? -0.7 : 0.7)),
              child: Opacity(opacity: t.clamp(0.0, 1.0), child: child),
            );
          },
        ),
        child: Text(
          token,
          key: ValueKey(token),
          maxLines: 1,
          softWrap: false,
          style: style,
        ),
      ),
    );
  }
}

/// A soft sky-cyan wash that blooms behind [child] whenever [value] changes,
/// then fades — how the board says "this just moved" without a word: a new
/// estimate, a gate change, a flight turning from Boarding to Departed.
///
/// It is laid behind the child rather than round it, so it never moves
/// anything, and it reaches [bleed] past the child's edges so a short word
/// is not hemmed in. Never on first build — only a change is news — and not
/// at all with reduced motion.
class FlashOnChange extends StatefulWidget {
  const FlashOnChange({
    super.key,
    required this.value,
    required this.child,
    this.radius = 8,
    this.bleed = const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
  });

  /// Whatever the child shows, as something comparable.
  final Object? value;
  final Widget child;
  final double radius;
  final EdgeInsets bleed;

  static const Duration duration = Duration(milliseconds: 1800);

  @override
  State<FlashOnChange> createState() => _FlashOnChangeState();
}

class _FlashOnChangeState extends State<FlashOnChange>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flash = AnimationController(
    vsync: this,
    duration: FlashOnChange.duration,
    value: 1,
  );

  @override
  void didUpdateWidget(FlashOnChange oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value &&
        !MediaQuery.disableAnimationsOf(context)) {
      _flash.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _flash.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _Wash(
        animation: _flash,
        radius: widget.radius,
        bleed: widget.bleed,
      ),
      child: widget.child,
    );
  }
}

class _Wash extends CustomPainter {
  _Wash({required this.animation, required this.radius, required this.bleed})
    : super(repaint: animation);

  final Animation<double> animation;
  final double radius;
  final EdgeInsets bleed;

  @override
  void paint(Canvas canvas, Size size) {
    final double t = animation.value;
    if (t >= 1) return;
    // Up quickly, away slowly — noticed, then gone.
    final double strength = t < 0.12 ? t / 0.12 : 1 - (t - 0.12) / 0.88;
    final Rect box = bleed.inflateRect(Offset.zero & size);
    canvas.drawRRect(
      RRect.fromRectAndRadius(box, Radius.circular(radius)),
      Paint()
        ..color = AppColors.secondary.withValues(
          alpha: 0.24 * Curves.easeOut.transform(strength.clamp(0.0, 1.0)),
        ),
    );
  }

  @override
  bool shouldRepaint(_Wash old) =>
      old.animation != animation || old.radius != radius || old.bleed != bleed;
}
