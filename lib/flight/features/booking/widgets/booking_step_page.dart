import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/gradient_app_bar.dart';

/// The four steps between a chosen flight and a paid booking.
enum BookingStep {
  fare('Fare'),
  passengers('Passengers'),
  seats('Seats'),
  pay('Pay');

  const BookingStep(this.label);

  final String label;

  /// What the step's route is registered as, so a finished step can be
  /// jumped back to from the strip.
  String get routeName => 'booking/$name';

  /// The step's screen, pushed as a named route.
  Route<void> route(WidgetBuilder builder) => MaterialPageRoute<void>(
    settings: RouteSettings(name: routeName),
    builder: builder,
  );
}

/// The frame every step of the booking runs in: the back-arrow header, the
/// step strip pinned under it, a scrolling body and the running total at the
/// foot.
///
/// [FeaturePage] with one addition — the strip does not scroll away. It is
/// what tells the traveller how much is left between them and a booked trip,
/// and that is worth the height it costs on every step.
class BookingStepPage extends StatelessWidget {
  const BookingStepPage({
    super.key,
    required this.title,
    required this.step,
    required this.children,
    this.trailing,
    this.bottomBar,
    this.controller,
  });

  final String title;
  final BookingStep step;
  final List<Widget> children;

  /// A 44pt slot on the right of the header.
  final Widget? trailing;

  /// Pinned to the foot of the screen — the [CheckoutBar].
  final Widget? bottomBar;

  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final double bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // The bar runs under the status bar, so the clock goes white.
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        body: AppBackground(
          child: Column(
            children: [
              GradientAppBar(title: title, trailing: trailing),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 2),
                child: BookingSteps(current: step),
              ),
              Expanded(
                child: ListView(
                  controller: controller,
                  physics: const BouncingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics(),
                  ),
                  padding: EdgeInsets.only(
                    top: 8,
                    bottom: bottomBar == null ? bottomInset + 28 : 28,
                  ),
                  children: children,
                ),
              ),
              ?bottomBar,
            ],
          ),
        ),
      ),
    );
  }
}

/// ━━━━━━  ━━━━━━  ┅┅┅┅┅┅  ┅┅┅┅┅┅
/// ✓ Fare  Passengers  Seats    Pay
///
/// The booking's progress, edge to edge: one segment per step across the
/// whole width, filled in brand blue for the steps behind and the one in
/// hand, soft for the ones still to come. The live step's segment fills in
/// as its screen opens, so moving on reads as the bar moving on.
///
/// A finished step is also a way back to it: tapping "Fare" from the seat
/// map returns to the fares, with everything chosen since still standing
/// on the screens in between.
class BookingSteps extends StatelessWidget {
  const BookingSteps({super.key, required this.current});

  final BookingStep current;

  /// Between two segments.
  static const double _gap = 8;

  @override
  Widget build(BuildContext context) {
    const List<BookingStep> steps = BookingStep.values;
    final bool still = MediaQuery.disableAnimationsOf(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, step) in steps.indexed) ...[
          if (i > 0) const SizedBox(width: _gap),
          Expanded(
            child: _StepCell(
              step: step,
              number: i + 1,
              of: steps.length,
              state: step.index < current.index
                  ? _StepState.done
                  : step == current
                  ? _StepState.current
                  : _StepState.ahead,
              still: still,
            ),
          ),
        ],
      ],
    );
  }
}

enum _StepState { done, current, ahead }

/// One step: its segment of the bar, and its name under it.
class _StepCell extends StatelessWidget {
  const _StepCell({
    required this.step,
    required this.number,
    required this.of,
    required this.state,
    required this.still,
  });

  final BookingStep step;
  final int number;
  final int of;
  final _StepState state;
  final bool still;

  @override
  Widget build(BuildContext context) {
    final bool done = state == _StepState.done;

    return Semantics(
      button: done,
      label:
          'Step $number of $of, ${step.label}'
          '${switch (state) {
            _StepState.done => ', done',
            _StepState.current => ', current',
            _StepState.ahead => '',
          }}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: done
            ? () => Navigator.of(context).popUntil(
                (route) =>
                    route.settings.name == step.routeName || route.isFirst,
              )
            : null,
        child: Padding(
          // A taller target than the bar and its label alone.
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Segment(state: state, still: still),
              const SizedBox(height: 8),
              _Label(step: step, state: state),
            ],
          ),
        ),
      ),
    );
  }
}

/// A step's run of the bar. The live one fills from the left as its screen
/// opens; the ones behind are already full.
class _Segment extends StatelessWidget {
  const _Segment({required this.state, required this.still});

  final _StepState state;
  final bool still;

  static const double _height = 4;

  @override
  Widget build(BuildContext context) {
    final Widget fill = Container(
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(_height),
      ),
    );

    return Container(
      height: _height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.lineOnCanvas,
        borderRadius: BorderRadius.circular(_height),
      ),
      child: switch (state) {
        _StepState.done => fill,
        _StepState.ahead => null,
        _StepState.current => TweenAnimationBuilder<double>(
          tween: Tween(begin: still ? 1 : 0, end: 1),
          duration: const Duration(milliseconds: 650),
          curve: Curves.easeOutCubic,
          builder: (context, t, child) => FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: t,
            child: child,
          ),
          child: fill,
        ),
      },
    );
  }
}

/// "✓ Fare" behind, "Passengers" in hand, "Seats" ahead.
class _Label extends StatelessWidget {
  const _Label({required this.step, required this.state});

  final BookingStep step;
  final _StepState state;

  @override
  Widget build(BuildContext context) {
    final Color color = switch (state) {
      _StepState.done => AppColors.ink,
      _StepState.current => AppColors.primary,
      _StepState.ahead => AppColors.inkFaint,
    };

    // A long name on a narrow phone shrinks rather than clips.
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (state == _StepState.done) ...[
            Container(
              width: 14,
              height: 14,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: AppColors.primary,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_rounded,
                size: 10,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 5),
          ],
          Text(
            step.label,
            maxLines: 1,
            style: TextStyle(
              fontSize: 12,
              height: 1.2,
              fontWeight: state == _StepState.ahead
                  ? FontWeight.w600
                  : FontWeight.w700,
              letterSpacing: -0.1,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
