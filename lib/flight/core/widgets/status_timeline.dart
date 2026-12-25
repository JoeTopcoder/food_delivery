import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_icons.dart';
import 'dashed_line.dart';

enum TimelineState { done, current, upcoming }

@immutable
class TimelineStep {
  const TimelineStep({
    required this.title,
    required this.state,
    this.subtitle,
    this.time,
  });

  /// "Documents verified"
  final String title;

  /// "Your passport scan and photo passed the checks"
  final String? subtitle;

  /// "12 Sep, 10:24 AM" — set in the corner, faint.
  final String? time;

  final TimelineState state;
}

/// Where something has got to — a visa application, a driver on the way.
///
/// Steps behind are filled brand blue with a tick and joined by a solid rail;
/// the live step is ringed; the ones ahead are hollow and joined by the same
/// dashed rule the route lines use, so the finished part of the journey reads
/// as drawn in and the rest as still to come.
class StatusTimeline extends StatelessWidget {
  const StatusTimeline({super.key, required this.steps});

  final List<TimelineStep> steps;

  static const double _node = 24;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final (i, step) in steps.indexed)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: _node,
                  child: Column(
                    children: [
                      _Node(state: step.state),
                      if (i != steps.length - 1)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: step.state == TimelineState.done
                                ? Container(
                                    width: 2,
                                    decoration: BoxDecoration(
                                      color: AppColors.primary,
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                  )
                                : const DashedLine(
                                    axis: Axis.vertical,
                                    color: AppColors.lineOnCanvas,
                                    dashLength: 3,
                                    gapLength: 3,
                                  ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      top: 2,
                      bottom: i == steps.length - 1 ? 0 : 20,
                    ),
                    child: _Copy(step: step),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Node extends StatelessWidget {
  const _Node({required this.state});

  final TimelineState state;

  @override
  Widget build(BuildContext context) {
    return switch (state) {
      TimelineState.done => Container(
        width: StatusTimeline._node,
        height: StatusTimeline._node,
        decoration: const BoxDecoration(
          color: AppColors.primary,
          shape: BoxShape.circle,
        ),
        child: const Icon(Icons.check_rounded, size: 14, color: Colors.white),
      ),
      TimelineState.current => Container(
        width: StatusTimeline._node,
        height: StatusTimeline._node,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.primarySoft,
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.primary, width: 1.6),
        ),
        child: Container(
          width: 8,
          height: 8,
          decoration: const BoxDecoration(
            color: AppColors.primary,
            shape: BoxShape.circle,
          ),
        ),
      ),
      TimelineState.upcoming => Container(
        width: StatusTimeline._node,
        height: StatusTimeline._node,
        decoration: BoxDecoration(
          color: AppColors.surface,
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.lineOnCanvas, width: 1.4),
        ),
        child: const Icon(AppIcons.clock, size: 12, color: AppColors.inkFaint),
      ),
    };
  }
}

class _Copy extends StatelessWidget {
  const _Copy({required this.step});

  final TimelineStep step;

  @override
  Widget build(BuildContext context) {
    final bool ahead = step.state == TimelineState.upcoming;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                step.title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: ahead ? FontWeight.w600 : FontWeight.w700,
                  letterSpacing: -0.15,
                  color: ahead ? AppColors.inkMuted : AppColors.ink,
                ),
              ),
            ),
            if (step.time != null) ...[
              const SizedBox(width: 10),
              Text(
                step.time!,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: AppColors.inkFaint,
                ),
              ),
            ],
          ],
        ),
        if (step.subtitle != null) ...[
          const SizedBox(height: 3),
          Text(
            step.subtitle!,
            style: TextStyle(
              fontSize: 12,
              height: 1.35,
              fontWeight: FontWeight.w500,
              color: ahead ? AppColors.inkFaint : AppColors.inkMuted,
            ),
          ),
        ],
      ],
    );
  }
}
