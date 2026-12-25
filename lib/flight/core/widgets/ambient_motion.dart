import 'package:material_ui/material_ui.dart';

/// Drives the app's ambient motion — currently the aircraft tracking the arc
/// across the Select Flight header.
///
/// [builder] is handed the loop position, 0 at the start of a pass and
/// approaching 1 at the end of it, and is rebuilt every frame while the loop
/// runs. Give neighbouring instances different [phase]s and they stop marching
/// in lockstep.
///
/// The motion is decorative, so it is switched off when the platform asks for
/// reduced animation: the ticker never starts and [builder] is called once with
/// [restingValue]. That is also what keeps widget tests finite — a ticker that
/// never stops is a `pumpAndSettle` that never returns.
class AmbientMotion extends StatefulWidget {
  const AmbientMotion({
    super.key,
    required this.period,
    required this.builder,
    this.phase = 0,
    this.restingValue = 0.5,
  });

  /// How long one full pass of the loop takes.
  final Duration period;

  /// Where in the loop this instance starts, 0..1.
  final double phase;

  /// The position [builder] is given while the motion is off.
  final double restingValue;

  final Widget Function(BuildContext context, double t) builder;

  @override
  State<AmbientMotion> createState() => _AmbientMotionState();
}

class _AmbientMotionState extends State<AmbientMotion>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.period,
  );

  bool? _running;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final bool run = !MediaQuery.disableAnimationsOf(context);
    if (run == _running) return;
    _running = run;

    if (run) {
      _controller.repeat();
    } else {
      _controller
        ..stop()
        ..value = (widget.restingValue - widget.phase) % 1.0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) =>
          widget.builder(context, (_controller.value + widget.phase) % 1.0),
    );
  }
}
