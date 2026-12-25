import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import 'dashed_line.dart';

/// Horizontal "A ──●── B" connector with a glyph riding in the middle.
class JourneyLine extends StatelessWidget {
  const JourneyLine({
    super.key,
    required this.icon,
    this.label,
    this.color = AppColors.ink,
    this.dotColor = AppColors.primaryDeep,
    this.compact = false,
  });

  final IconData icon;
  final String? label;
  final Color color;
  final Color dotColor;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final badge = Container(
      width: compact ? 26 : 30,
      height: compact ? 26 : 30,
      decoration: const BoxDecoration(
        color: AppColors.primary,
        shape: BoxShape.circle,
      ),
      child: Icon(icon, size: compact ? 13 : 15, color: Colors.white),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ...[
          Text(
            label!,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: AppColors.inkMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
        ],
        Row(
          children: [
            _Dot(color: dotColor),
            const Expanded(child: DashedLine()),
            badge,
            const Expanded(child: DashedLine()),
            _Dot(color: color),
          ],
        ),
      ],
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

/// Vertical origin → destination rail used in the search card.
class RouteRail extends StatelessWidget {
  const RouteRail({super.key, this.height = 86, this.onDark = false});

  final double height;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 14,
      height: height,
      child: Column(
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.primaryDeep, width: 3),
              color: onDark ? AppColors.night : AppColors.surface,
            ),
          ),
          Expanded(
            child: DashedLine(
              axis: Axis.vertical,
              color: onDark ? AppColors.nightLine : AppColors.line,
              dashLength: 3,
              gapLength: 3,
            ),
          ),
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: onDark ? Colors.white : AppColors.ink,
            ),
          ),
        ],
      ),
    );
  }
}
