import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// A row of options with one white thumb sliding between them — one way,
/// round trip or multi-city on the search card; self-drive or with a driver on
/// the car hire.
///
/// The thumb slides rather than the segments swapping fills: the movement is
/// what tells you the control is one thing with several states.
///
/// It is drawn as a white chip lifted off the grey track, the way iOS draws
/// its segmented control, rather than as a solid brand pill — every screen it
/// sits on already ends in a brand-blue call to action, and a second blue
/// pill reads as a second button rather than as a setting for the one below.
/// A soft shadow under the chip, rather than an outline round it, is what
/// lifts it: the one raised thing on a flat card, so it reads as the switch.
///
/// The words carry it on their own. An icon in front of each pushes the label
/// off the middle of its segment — the eye centres on the words, not on the
/// icon-and-words block — and the row reads crooked because of it.
class SegmentedToggle<T> extends StatelessWidget {
  const SegmentedToggle({
    super.key,
    required this.options,
    required this.value,
    required this.labelOf,
    required this.onChanged,
    this.height = 44,
  });

  final List<T> options;
  final T value;
  final String Function(T option) labelOf;
  final ValueChanged<T> onChanged;
  final double height;

  static const Duration slide = Duration(milliseconds: 280);

  @override
  Widget build(BuildContext context) {
    final int count = options.length;
    final int index = options.indexOf(value).clamp(0, count - 1);

    return Container(
      height: height,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(100),
        border: AppColors.innerBorder,
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: slide,
            curve: Curves.easeOutCubic,
            // -1 parks the thumb on the first segment and 1 on the last; the
            // ones between are spaced evenly across that run.
            alignment: Alignment(
              count == 1 ? 0 : -1 + 2 * index / (count - 1),
              0,
            ),
            child: FractionallySizedBox(
              widthFactor: 1 / count,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(100),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x1A0B0F2E),
                      blurRadius: 10,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final option in options)
                Expanded(
                  child: _SegmentLabel(
                    label: labelOf(option),
                    active: option == value,
                    onTap: () => onChanged(option),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SegmentLabel extends StatelessWidget {
  const _SegmentLabel({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      // Colour comes up with the thumb rather than snapping ahead of it.
      child: TweenAnimationBuilder<Color?>(
        duration: SegmentedToggle.slide,
        curve: Curves.easeOut,
        tween: ColorTween(end: active ? AppColors.primary : AppColors.inkMuted),
        builder: (context, color, _) => Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                letterSpacing: -0.1,
                color: color,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
