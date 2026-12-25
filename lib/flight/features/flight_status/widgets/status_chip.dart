import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../flight_status_engine.dart';
import 'live_indicator.dart';

/// "● On time" — a flight's status as a small rounded label.
///
/// Status is the one place the app speaks in green and red, so the tone
/// carries the meaning before the words are read: green for on time and
/// landed, red for delayed and cancelled, brand blue while the flight is
/// live — boarding, or in the air.
class StatusChip extends StatelessWidget {
  const StatusChip({
    super.key,
    required this.label,
    required this.tone,
    this.large = false,
    this.onDark = false,
  });

  /// The chip a [FlightStatus] wears.
  StatusChip.of(
    FlightStatus status, {
    super.key,
    this.large = false,
    this.onDark = false,
  }) : label = status.headline,
       tone = status.tone;

  /// "Delayed 25 min"
  final String label;
  final StatusTone tone;

  /// The detail screen's headline chip, a size up.
  final bool large;

  /// Sitting on a night surface, where brand blue is too dense to read.
  final bool onDark;

  /// The ink a tone is written in.
  static Color colorOf(StatusTone tone, {bool onDark = false}) =>
      switch (tone) {
        StatusTone.onTime => AppColors.success,
        StatusTone.disrupted => AppColors.danger,
        StatusTone.live => onDark ? AppColors.primaryOnDark : AppColors.primary,
      };

  @override
  Widget build(BuildContext context) {
    final Color ink = colorOf(tone, onDark: onDark);
    final Color fill = tone == StatusTone.live && !onDark
        ? AppColors.primarySoft
        : ink.withValues(alpha: onDark ? 0.16 : 0.11);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: large ? 13 : 9,
        vertical: large ? 7 : 5,
      ),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(100),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // While the flight is live its dot breathes, the board's one
          // sign on the card itself that this is happening now.
          if (tone == StatusTone.live)
            LivePulse(dot: large ? 7 : 6, reach: large ? 7 : 6, color: ink)
          else
            Container(
              width: large ? 7 : 6,
              height: large ? 7 : 6,
              decoration: BoxDecoration(color: ink, shape: BoxShape.circle),
            ),
          SizedBox(width: large ? 7 : 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: large ? 13 : 11,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.05,
                color: ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
