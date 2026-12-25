import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/widgets/ambient_motion.dart';
import '../../../core/widgets/dashed_line.dart';
import '../../../core/widgets/plane_mark.dart';
import '../../../core/widgets/soft_tag.dart';
import '../../../data/mock_data.dart';
import '../trip_rules.dart';

/// Small pieces every screen of a trip shares: the status tag, the
/// confirmation toast, the route line drawn for night surfaces and the
/// countdown that ticks on them.

/// Where a booking stands, as a tag. Status is the one place colour other
/// than the brand blue is allowed: green once checked in, red once cancelled,
/// and a quiet grey for a trip already flown.
class TripStatusTag extends StatelessWidget {
  const TripStatusTag({super.key, required this.phase, this.dense = false});

  final TripPhase phase;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final (Color background, Color foreground, IconData icon) = switch (phase) {
      TripPhase.confirmed => (
        AppColors.primarySoft,
        AppColors.primary,
        AppIcons.flash,
      ),
      TripPhase.checkedIn => (
        AppColors.success.withValues(alpha: 0.12),
        AppColors.success,
        AppIcons.check,
      ),
      TripPhase.completed => (
        AppColors.surfaceAlt,
        AppColors.inkMuted,
        AppIcons.check,
      ),
      TripPhase.cancelled => (
        AppColors.danger.withValues(alpha: 0.1),
        AppColors.danger,
        AppIcons.close,
      ),
    };

    return SoftTag(
      label: phase.label,
      icon: icon,
      background: background,
      foreground: foreground,
      dense: dense,
    );
  }
}

/// A floating confirmation — "Reference copied", "Added to your calendar".
/// Ink rather than white, so it reads as the app speaking rather than as one
/// more card on the page.
void showTripSnack(
  BuildContext context,
  String message, {
  IconData icon = AppIcons.check,
}) {
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.nightAlt,
        elevation: 0,
        margin: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.nightLine),
        ),
        content: Row(
          children: [
            Icon(icon, size: 18, color: AppColors.primaryOnDark),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.1,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
}

/// The flight path drawn for a night surface: the same ●━━✈┈┈● as
/// [FlightPathLine], re-inked so it carries on navy — the brand blue would
/// sink into it.
class NightRouteLine extends StatelessWidget {
  const NightRouteLine({super.key, this.planeLength = 20});

  final double planeLength;

  static const double height = 22;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _NightTrackPainter(planeLength: planeLength),
            ),
          ),
          Positioned.fill(
            child: Center(
              child: PlaneMark(length: planeLength, color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }
}

class _NightTrackPainter extends CustomPainter {
  const _NightTrackPainter({required this.planeLength});

  final double planeLength;

  static const double _stop = 6;

  @override
  void paint(Canvas canvas, Size size) {
    final double y = size.height / 2;
    final double left = _stop;
    final double right = size.width - _stop;
    if (right <= left) return;

    DashedLine.paintDashes(
      canvas,
      Offset(left, y),
      Offset(right, y),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.22)
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round,
      dashLength: 3,
      gapLength: 4,
    );

    final double trailEnd = size.width / 2 - planeLength * 0.7;
    if (trailEnd > left) {
      canvas.drawLine(
        Offset(left, y),
        Offset(trailEnd, y),
        Paint()
          ..color = AppColors.primaryOnDark.withValues(alpha: 0.7)
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round,
      );
    }

    for (final double at in <double>[left, right]) {
      canvas
        ..drawCircle(Offset(at, y), _stop, Paint()..color = AppColors.nightLine)
        ..drawCircle(
          Offset(at, y),
          3,
          Paint()..color = AppColors.primaryOnDark,
        );
    }
  }

  @override
  bool shouldRepaint(_NightTrackPainter old) => old.planeLength != planeLength;
}

/// "Departs in 10h 35m", kept current while the screen is open.
///
/// The app's clock is [MockData.now], frozen for the prototype, so the time
/// left is that clock plus however long this widget has been on screen. It
/// rides [AmbientMotion] for its frames — the dot in front breathes, and the
/// figure moves on as the minutes pass — which means a traveller who asks for
/// reduced motion, and every widget test, gets a still dot and the figure as
/// it stood when the screen opened.
class LiveCountdown extends StatefulWidget {
  const LiveCountdown({
    super.key,
    required this.target,
    this.prefix = 'Departs in',
    this.onDark = true,
  });

  /// The moment counted down to, on the app's clock — a flight's
  /// [Flight.departureOnClock], not the local time on its ticket.
  final DateTime target;

  /// "Departs in"
  final String prefix;

  final bool onDark;

  @override
  State<LiveCountdown> createState() => _LiveCountdownState();
}

class _LiveCountdownState extends State<LiveCountdown> {
  final Stopwatch _open = Stopwatch()..start();

  @override
  Widget build(BuildContext context) {
    final bool dark = widget.onDark;
    final Color dot = dark ? AppColors.primaryOnDark : AppColors.primary;

    return AmbientMotion(
      period: const Duration(milliseconds: 1800),
      restingValue: 0,
      builder: (context, t) {
        final Duration left = widget.target.difference(
          MockData.now.add(_open.elapsed),
        );
        // A slow breath: up and back once a pass, never fully out.
        final double breath = 1 - (t * 2 - 1).abs();

        return Container(
          padding: const EdgeInsets.fromLTRB(10, 7, 12, 7),
          decoration: BoxDecoration(
            color: dark ? AppColors.nightAlt : AppColors.primarySoft,
            borderRadius: BorderRadius.circular(100),
            border: Border.all(
              color: dark ? AppColors.nightLine : AppColors.primarySoft,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox.square(
                dimension: 12,
                child: Center(
                  child: Container(
                    width: 6 + 6 * breath,
                    height: 6 + 6 * breath,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: dot.withValues(alpha: 0.25 * (1 - breath)),
                    ),
                    alignment: Alignment.center,
                    child: Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: dot,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 7),
              // Never cut short: a countdown with its end missing reads as
              // a different time. Whatever sits beside the chip gives way.
              Text(
                left.isNegative
                    ? 'Departed'
                    : '${widget.prefix} ${countdownLabel(left)}',
                maxLines: 1,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.05,
                  color: dark ? Colors.white : AppColors.primary,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// A labelled figure on a night surface — "Gate · F3".
class NightFact extends StatelessWidget {
  const NightFact({
    super.key,
    required this.label,
    required this.value,
    this.alignment = CrossAxisAlignment.start,
  });

  final String label;
  final String value;
  final CrossAxisAlignment alignment;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: alignment,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: Colors.white.withValues(alpha: 0.5),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.15,
            color: Colors.white,
          ),
        ),
      ],
    );
  }
}

/// A labelled figure on a white card — "Terminal · 3".
class CardFact extends StatelessWidget {
  const CardFact({
    super.key,
    required this.label,
    required this.value,
    this.alignment = CrossAxisAlignment.start,
    this.valueColor = AppColors.ink,
  });

  final String label;
  final String value;
  final CrossAxisAlignment alignment;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    final bool end = alignment == CrossAxisAlignment.end;

    return Column(
      crossAxisAlignment: alignment,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall,
        ),
        const SizedBox(height: 3),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: end ? TextAlign.end : TextAlign.start,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.15,
            color: valueColor,
          ),
        ),
      ],
    );
  }
}
