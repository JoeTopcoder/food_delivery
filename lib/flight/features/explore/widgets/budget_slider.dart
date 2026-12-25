import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';

/// The budget track.
///
/// Built rather than themed off [Slider], because the interesting part is the
/// row of notches: one for every destination's fare, sitting exactly where the
/// thumb has to reach to unlock it. Passing one lights it, so the track shows
/// what the next few dollars buy before the map does.
class BudgetSlider extends StatefulWidget {
  const BudgetSlider({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.marks,
    required this.onChanged,
    this.onJumpTo,
    this.onDragEnd,
  });

  final double value;
  final double min;
  final double max;

  /// Fares to notch the track at.
  final List<int> marks;

  /// Fired continuously while the thumb is dragged.
  final ValueChanged<double> onChanged;

  /// A tap somewhere along the track. Separate from [onChanged] so the screen
  /// can glide the budget across rather than teleport it.
  final ValueChanged<double>? onJumpTo;

  final VoidCallback? onDragEnd;

  /// Diameter of the thumb, and so the inset the track keeps at both ends.
  static const double thumbSize = 28;

  static const double _height = 44;

  @override
  State<BudgetSlider> createState() => _BudgetSliderState();
}

class _BudgetSliderState extends State<BudgetSlider> {
  bool _dragging = false;

  double _valueAt(double x, double width) {
    const double pad = BudgetSlider.thumbSize / 2;
    final double span = width - BudgetSlider.thumbSize;
    final double t = span <= 0 ? 0 : ((x - pad) / span).clamp(0.0, 1.0);
    return widget.min + t * (widget.max - widget.min);
  }

  @override
  Widget build(BuildContext context) {
    final double t = ((widget.value - widget.min) / (widget.max - widget.min))
        .clamp(0.0, 1.0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final double width = constraints.maxWidth;
        final double span = width - BudgetSlider.thumbSize;
        final double centre = BudgetSlider.thumbSize / 2 + t * span;

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (details) =>
              widget.onJumpTo?.call(_valueAt(details.localPosition.dx, width)),
          onHorizontalDragStart: (details) {
            setState(() => _dragging = true);
            // Grabbing the thumb picks it up where it stands; grabbing the
            // track somewhere else brings it to the finger first.
            if ((details.localPosition.dx - centre).abs() >
                BudgetSlider.thumbSize) {
              widget.onChanged(_valueAt(details.localPosition.dx, width));
            }
          },
          onHorizontalDragUpdate: (details) =>
              widget.onChanged(_valueAt(details.localPosition.dx, width)),
          onHorizontalDragEnd: (_) {
            setState(() => _dragging = false);
            widget.onDragEnd?.call();
          },
          onHorizontalDragCancel: () => setState(() => _dragging = false),
          child: SizedBox(
            height: BudgetSlider._height,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _TrackPainter(
                      progress: t,
                      marks: [
                        for (final int price in widget.marks)
                          (
                            (price - widget.min) / (widget.max - widget.min),
                            price <= widget.value,
                          ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: centre - BudgetSlider.thumbSize / 2,
                  top: (BudgetSlider._height - BudgetSlider.thumbSize) / 2,
                  child: _Thumb(active: _dragging),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: active ? 1.14 : 1,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutBack,
      child: Container(
        width: BudgetSlider.thumbSize,
        height: BudgetSlider.thumbSize,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.surface,
          shape: BoxShape.circle,
          border: Border.all(
            color: active ? AppColors.primary : AppColors.lineOnCanvas,
            width: active ? 2 : 1,
          ),
        ),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: active ? 12 : 10,
          height: active ? 12 : 10,
          decoration: const BoxDecoration(
            color: AppColors.primary,
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }
}

class _TrackPainter extends CustomPainter {
  const _TrackPainter({required this.progress, required this.marks});

  final double progress;

  /// Where each fare sits along the track, and whether the budget has passed
  /// it.
  final List<(double, bool)> marks;

  static const double _rail = 8;

  @override
  void paint(Canvas canvas, Size size) {
    const double pad = BudgetSlider.thumbSize / 2;
    final double span = size.width - BudgetSlider.thumbSize;
    final double y = size.height / 2;
    final Radius radius = const Radius.circular(_rail);

    final Rect rail = Rect.fromLTWH(pad, y - _rail / 2, span, _rail);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rail, radius),
      Paint()..color = AppColors.lineOnCanvas,
    );

    final Rect filled = Rect.fromLTWH(pad, rail.top, span * progress, _rail);
    if (filled.width > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(filled, radius),
        Paint()
          ..shader = const LinearGradient(
            colors: [AppColors.primaryLift, AppColors.primaryDeep],
          ).createShader(rail),
      );
    }

    // One notch per fare. Lit ones stand on the filled track in white; the
    // rest are cut faintly into the empty rail ahead of the thumb.
    for (final (double at, bool reached) in marks) {
      final double x = pad + span * at.clamp(0.0, 1.0);
      canvas.drawLine(
        Offset(x, y - _rail / 2 + 1.6),
        Offset(x, y + _rail / 2 - 1.6),
        Paint()
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..color = reached
              ? Colors.white.withValues(alpha: 0.85)
              : AppColors.inkFaint.withValues(alpha: 0.45),
      );
    }
  }

  @override
  // The notches are lit off the same value the fill is, so progress alone
  // decides whether anything moved.
  bool shouldRepaint(_TrackPainter old) => old.progress != progress;
}
