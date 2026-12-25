import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/ambient_motion.dart';
import '../live_clock.dart';
import 'live_text.dart';

/// A small dot with a ring breathing out of it — the app's mark for "this
/// is live". Sky cyan by default, because that is what the brand keeps for
/// live marks and glows; green would read as a status, and status colours
/// mean something here.
///
/// It takes only the dot's room: the ring is painted out past it, so a
/// pulse can sit in a chip in place of a still dot without moving a word.
/// The ring is [AmbientMotion], so it rests with reduced motion and pauses
/// with the page's tickers when the tab is hidden.
class LivePulse extends StatelessWidget {
  const LivePulse({
    super.key,
    this.dot = 7,
    this.reach = 9,
    this.color = AppColors.secondary,
  });

  /// The dot's diameter, and the room the mark takes.
  final double dot;

  /// How far out from the centre the ring breathes.
  final double reach;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: dot,
      child: AmbientMotion(
        period: const Duration(milliseconds: 1900),
        restingValue: 0.6,
        builder: (context, t) => CustomPaint(
          painter: _PulsePainter(t: t, dot: dot, reach: reach, color: color),
        ),
      ),
    );
  }
}

class _PulsePainter extends CustomPainter {
  const _PulsePainter({
    required this.t,
    required this.dot,
    required this.reach,
    required this.color,
  });

  final double t;
  final double dot;
  final double reach;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset centre = size.center(Offset.zero);
    final double eased = Curves.easeOutCubic.transform(t);
    canvas
      ..drawCircle(
        centre,
        ui.lerpDouble(dot / 2, reach, eased)!,
        Paint()..color = color.withValues(alpha: 0.3 * (1 - eased)),
      )
      ..drawCircle(centre, dot / 2, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_PulsePainter old) =>
      old.t != t || old.dot != dot || old.reach != reach || old.color != color;
}

/// "● Live · Updated 12s ago" — the line that says the whole board under it
/// is live, said once at the head of the page rather than on every card.
///
/// The seconds count up from the board's last refresh and roll over to
/// "just now" each time it refreshes, which is when anything that moved on
/// the cards below flashes — so the two are seen to go together.
class LiveBoardStrip extends StatelessWidget {
  const LiveBoardStrip({super.key, this.label = 'Live board'});

  /// "Live board"
  final String label;

  /// "just now", "12s ago".
  static String updated(Duration since) =>
      since.inSeconds < 5 ? 'just now' : '${since.inSeconds}s ago';

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 4),
          child: LivePulse(),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.1,
              color: AppColors.secondaryDeep,
            ),
          ),
        ),
        const SizedBox(width: 12),
        ValueListenableBuilder<DateTime>(
          valueListenable: LiveClock.instance,
          builder: (context, _, _) => MergeSemantics(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Updated ', maxLines: 1, style: _quiet),
                RollingText(
                  updated(LiveClock.instance.sinceRefresh),
                  style: _quiet,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  static const TextStyle _quiet = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    color: AppColors.inkFaint,
  );
}
