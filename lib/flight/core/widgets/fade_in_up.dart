import 'package:material_ui/material_ui.dart';

/// Entrance animation: the child fades in while rising a few pixels, and
/// optionally grows the last of the way in.
///
/// Pass an increasing [order] down a page and the blocks arrive one after
/// another. The delay is baked into the controller as an [Interval] rather
/// than a timer, so the animation always drives a frame — widget tests settle
/// on it normally.
class FadeInUp extends StatefulWidget {
  const FadeInUp({
    super.key,
    required this.child,
    this.order = 0,
    this.offset = 16,
    this.scale = 1,
    this.duration = const Duration(milliseconds: 420),
    this.stagger = defaultStagger,
    this.curve = Curves.easeOutCubic,
  });

  final Widget child;

  /// Position in the sequence. Each step adds [stagger] to the delay.
  final int order;

  /// How far the child rises, in logical pixels.
  final double offset;

  /// The size the child grows from. Left at 1 there is no scaling at all and
  /// the entrance is a plain fade-and-rise.
  final double scale;

  final Duration duration;

  /// Gap between one [order] and the next.
  final Duration stagger;

  final Curve curve;

  static const Duration defaultStagger = Duration(milliseconds: 65);

  @override
  State<FadeInUp> createState() => _FadeInUpState();
}

class _FadeInUpState extends State<FadeInUp>
    with SingleTickerProviderStateMixin {
  late final Duration _delay = widget.stagger * widget.order;
  late final Duration _total = _delay + widget.duration;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _total,
  )..forward();

  late final Animation<double> _animation = CurvedAnimation(
    parent: _controller,
    curve: Interval(
      _total.inMicroseconds == 0
          ? 0
          : _delay.inMicroseconds / _total.inMicroseconds,
      1,
      curve: widget.curve,
    ),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _animation,
      child: widget.child,
      builder: (context, child) {
        final t = _animation.value;
        final risen = Transform.translate(
          offset: Offset(0, (1 - t) * widget.offset),
          child: child,
        );
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: widget.scale == 1
              ? risen
              : Transform.scale(
                  scale: widget.scale + (1 - widget.scale) * t,
                  child: risen,
                ),
        );
      },
    );
  }
}
