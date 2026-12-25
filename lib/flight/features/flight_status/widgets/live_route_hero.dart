import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/ambient_motion.dart';
import '../../../core/widgets/plane_mark.dart';
import '../../../core/widgets/world_map.dart';
import '../../trips/widgets/next_trip_hero.dart';
import '../flight_status_engine.dart';
import '../live_clock.dart';
import '../live_countdown.dart';
import 'flight_status_card.dart';
import 'live_indicator.dart';
import 'live_text.dart';
import 'status_chip.dart';

/// The detail screen's hero: the flight as one live card on the brand's
/// night — the same navy as the boarding pass My Flights leads with.
///
/// Read top to bottom: that it is live and where it stands (the status chip),
/// the route as an arc with the aircraft standing exactly where the flight
/// is, the two airports with the count between them, and along the foot a
/// white strip with the departure and arrival times as the board has them
/// now — the timetabled time struck through beside any that moved.
///
/// The aircraft holds its real position — on the stand before departure,
/// part-way over the arc in the air, at the far stand once landed — and the
/// only movement is a slow ring breathing round it while the flight is live,
/// and the aircraft itself creeping on as the live clock runs.
///
/// [status] is the board's last refresh; the count and the aircraft's place
/// on the arc follow [LiveClock]'s every second.
class LiveRouteHero extends StatelessWidget {
  const LiveRouteHero({super.key, required this.status});

  final FlightStatus status;

  /// Height of the arc's own box. Nothing sits inside it: the aircraft
  /// crosses the whole of it, so any words there would be flown over halfway
  /// through the trip.
  static const double _arcHeight = 104;

  @override
  Widget build(BuildContext context) {
    final flight = status.flight;
    final bool live =
        status.phase == FlightPhase.inAir ||
        status.phase == FlightPhase.boarding;

    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: DecoratedBox(
        decoration: const BoxDecoration(gradient: HeroBoardingPass.night),
        child: Stack(
          children: [
            // The world, barely there — enough that the arc reads as a route
            // over somewhere rather than a curve on a dark card.
            Positioned(
              left: -40,
              right: -40,
              top: 10,
              child: IgnorePointer(
                child: AspectRatio(
                  aspectRatio: WorldMap.aspectRatio,
                  child: WorldMap(
                    color: Colors.white.withValues(alpha: 0.13),
                    dotScale: 0.4,
                    focus: const Alignment(0.2, -0.1),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      const Expanded(child: _LiveLine()),
                      const SizedBox(width: 10),
                      StatusChip.of(status, large: true, onDark: true),
                    ],
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: _arcHeight,
                    child: ValueListenableBuilder<DateTime>(
                      valueListenable: LiveClock.instance,
                      builder: (context, now, _) =>
                          TweenAnimationBuilder<double>(
                            tween: Tween<double>(end: status.progressAt(now)),
                            duration: const Duration(seconds: 1),
                            builder: (context, progress, _) => live
                                ? AmbientMotion(
                                    period: const Duration(milliseconds: 2600),
                                    restingValue: 0.35,
                                    builder: (context, t) => RepaintBoundary(
                                      child: CustomPaint(
                                        painter: _ArcPainter(
                                          status: status,
                                          progress: progress,
                                          pulse: t,
                                        ),
                                      ),
                                    ),
                                  )
                                : CustomPaint(
                                    painter: _ArcPainter(
                                      status: status,
                                      progress: progress,
                                    ),
                                  ),
                          ),
                    ),
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _End(
                          code: flight.from.code,
                          city: flight.from.city,
                        ),
                      ),
                      const SizedBox(width: 8),
                      _Count(status: status),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _End(
                          code: flight.to.code,
                          city: flight.to.city,
                          end: true,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _TimesStrip(status: status),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "● Live status / Updated just now" — said once, at the head of the card.
///
/// The seconds count up from the board's last refresh and roll over to
/// "just now" each time it refreshes, which is when anything that moved
/// flashes — so the two are seen to go together.
class _LiveLine extends StatelessWidget {
  const _LiveLine();

  @override
  Widget build(BuildContext context) {
    final TextStyle quiet = TextStyle(
      fontSize: 11.5,
      fontWeight: FontWeight.w500,
      color: Colors.white.withValues(alpha: 0.55),
    );

    return Row(
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 4),
          child: LivePulse(),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Live status',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.1,
                  color: Colors.white,
                ),
              ),
              ValueListenableBuilder<DateTime>(
                valueListenable: LiveClock.instance,
                builder: (context, _, _) => MergeSemantics(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Updated ', maxLines: 1, style: quiet),
                      Flexible(
                        child: RollingText(
                          LiveBoardStrip.updated(
                            LiveClock.instance.sinceRefresh,
                          ),
                          style: quiet,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The count between the two airports — time to departure, time left in
/// the air, or when it came down — rolling as the live clock runs.
class _Count extends StatelessWidget {
  const _Count({required this.status});

  final FlightStatus status;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 124),
      child: ValueListenableBuilder<DateTime>(
        valueListenable: LiveClock.instance,
        builder: (context, now, _) {
          final (String value, String caption, bool rolls) = _countdown(now);
          const TextStyle figure = TextStyle(
            fontSize: 20,
            height: 1.15,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.4,
            color: Colors.white,
          );
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: rolls
                    ? RollingText(value, style: figure)
                    : Text(value, maxLines: 1, style: figure),
              ),
              const SizedBox(height: 2),
              Text(
                caption,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  height: 1.25,
                  fontWeight: FontWeight.w500,
                  color: Colors.white.withValues(alpha: 0.6),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// The figure, what it counts — time left in the air, time until
  /// departure, or when it came down — and whether it is a running count to
  /// roll.
  (String, String, bool) _countdown(DateTime now) {
    final Duration left = status.remainingAt(now);
    final Duration toGo = status.untilDepartureAt(now);
    return switch (status.phase) {
      FlightPhase.cancelled => (
        Fmt.time(status.scheduledDeparture),
        'was due to depart',
        false,
      ),
      FlightPhase.landed => (
        Fmt.time(status.estimatedArrival),
        'landed in ${status.flight.to.city}',
        false,
      ),
      FlightPhase.inAir when left <= Duration.zero => (
        'Landing',
        'in ${status.flight.to.city} now',
        false,
      ),
      FlightPhase.inAir => (
        LiveCountdown.span(left),
        'left to ${status.flight.to.city}',
        true,
      ),
      _ when toGo <= Duration.zero => ('Departing', 'pushing back now', false),
      _ => (LiveCountdown.span(toGo), 'until departure', true),
    };
  }
}

class _End extends StatelessWidget {
  const _End({required this.code, required this.city, this.end = false});

  final String code;
  final String city;
  final bool end;

  @override
  Widget build(BuildContext context) {
    final TextAlign align = end ? TextAlign.end : TextAlign.start;

    return Column(
      crossAxisAlignment: end
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          code,
          maxLines: 1,
          textAlign: align,
          style: const TextStyle(
            fontSize: 30,
            height: 1.05,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.6,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          city,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: align,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            letterSpacing: -0.05,
            color: Colors.white.withValues(alpha: 0.65),
          ),
        ),
      ],
    );
  }
}

/// The white strip along the foot of the card — departure and arrival as
/// the board has them now, ruled down the middle the way a pass's boxes are.
class _TimesStrip extends StatelessWidget {
  const _TimesStrip({required this.status});

  final FlightStatus status;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _Time(
                label: 'DEPARTURE',
                icon: AppIcons.takeoff,
                estimated: status.estimatedDeparture,
                scheduled: status.scheduledDeparture,
                verb: switch (status.phase) {
                  FlightPhase.cancelled => 'Cancelled',
                  FlightPhase.inAir || FlightPhase.landed => 'Departed',
                  _ when status.departureChanged => 'Estimated',
                  _ => 'Scheduled',
                },
                cancelled: status.isCancelled,
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: VerticalDivider(
                width: 1,
                thickness: 1,
                color: AppColors.line,
              ),
            ),
            Expanded(
              child: _Time(
                label: 'ARRIVAL',
                icon: AppIcons.landing,
                estimated: status.estimatedArrival,
                scheduled: status.scheduledArrival,
                verb: switch (status.phase) {
                  FlightPhase.cancelled => 'Cancelled',
                  FlightPhase.landed => 'Landed',
                  _ when status.arrivalChanged => 'Estimated',
                  _ => 'Scheduled',
                },
                cancelled: status.isCancelled,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One side of the strip: what it is, the time as it stands — green early,
/// red late — with the timetabled time struck beside it if it moved, and
/// what kind of time it is under it.
class _Time extends StatelessWidget {
  const _Time({
    required this.label,
    required this.icon,
    required this.estimated,
    required this.scheduled,
    required this.verb,
    required this.cancelled,
  });

  final String label;
  final IconData icon;
  final DateTime estimated;
  final DateTime scheduled;

  /// "Departed", "Estimated", "Scheduled" — what kind of time it is.
  final String verb;
  final bool cancelled;

  @override
  Widget build(BuildContext context) {
    final bool moved = estimated != scheduled;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Icon(icon, size: 12, color: AppColors.primary),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.1,
                  color: AppColors.inkFaint,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        // Shrunk rather than cut when the struck time rides beside it at
        // the largest text.
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              FlashOnChange(
                value: estimated,
                child: Text(
                  Fmt.time(estimated),
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 20,
                    height: 1.15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                    color: cancelled
                        ? AppColors.inkFaint
                        : FlightStatusCard.timeInk(estimated, scheduled),
                    decoration: cancelled ? TextDecoration.lineThrough : null,
                    decorationColor: AppColors.inkFaint,
                  ),
                ),
              ),
              if (moved && !cancelled) ...[
                const SizedBox(width: 6),
                Text(
                  Fmt.time(scheduled),
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.1,
                    color: AppColors.inkFaint,
                    decoration: TextDecoration.lineThrough,
                    decorationColor: AppColors.inkFaint,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '$verb · ${Fmt.dayMonth(estimated)}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
            color: AppColors.inkMuted,
          ),
        ),
      ],
    );
  }
}

class _ArcPainter extends CustomPainter {
  const _ArcPainter({required this.status, required this.progress, this.pulse});

  final FlightStatus status;

  /// Where the aircraft is along the arc, 0..1 — the live reading, gliding.
  final double progress;

  /// Where the live ring is in its breath, 0..1 — null when nothing is live.
  final double? pulse;

  /// The arc's ends sit over the middle of the airport codes below.
  static const double _inset = 26;

  /// Where the ends sit, as a fraction of the box's height — high enough that
  /// an aircraft parked on a stand clears the code beneath it.
  static const double _anchorY = 0.84;

  /// How high the control point is thrown, as a fraction of the height.
  static const double _lift = 1.05;

  static const double _planeLength = 26;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= _inset * 2) return;

    final double y = size.height * _anchorY;
    final ui.PathMetric metric =
        (Path()
              ..moveTo(_inset, y)
              ..quadraticBezierTo(
                size.width / 2,
                y - size.height * _lift,
                size.width - _inset,
                y,
              ))
            .computeMetrics()
            .first;
    final double length = metric.length;
    final bool cancelled = status.isCancelled;

    // The whole route dashed, so both ends always read.
    final Paint dashes = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..color = Colors.white.withValues(alpha: cancelled ? 0.16 : 0.28);
    for (double at = 0; at < length; at += 12) {
      canvas.drawPath(
        metric.extractPath(at, math.min(at + 5.5, length)),
        dashes,
      );
    }

    // What has been flown, drawn in.
    if (!cancelled && progress > 0) {
      canvas.drawPath(
        metric.extractPath(0, length * progress),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round
          ..color = AppColors.primaryOnDark,
      );
    }

    final Offset origin = metric.getTangentForOffset(0)!.position;
    final Offset destination = metric.getTangentForOffset(length)!.position;
    for (final (Offset at, bool reached) in [
      (origin, !cancelled),
      (destination, status.hasLanded),
    ]) {
      canvas.drawCircle(
        at,
        8,
        Paint()..color = Colors.white.withValues(alpha: 0.14),
      );
      if (reached) {
        canvas.drawCircle(at, 4, Paint()..color = Colors.white);
      } else {
        canvas.drawCircle(
          at,
          3.6,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = Colors.white.withValues(alpha: cancelled ? 0.4 : 0.8),
        );
      }
    }

    final ui.Tangent tangent = metric.getTangentForOffset(length * progress)!;
    final double heading = math.atan2(tangent.vector.dy, tangent.vector.dx);

    if (pulse case final double t when !cancelled) {
      canvas.drawCircle(
        tangent.position,
        ui.lerpDouble(_planeLength * 0.55, _planeLength * 1.15, t)!,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = AppColors.primaryOnDark.withValues(alpha: 0.55 * (1 - t)),
      );
    }

    canvas
      ..save()
      ..translate(tangent.position.dx, tangent.position.dy)
      // Screen space, so the heading is the tangent's own atan2 — the same
      // correction RouteArc makes.
      ..rotate(heading)
      ..drawCircle(
        Offset.zero,
        _planeLength * 0.6,
        Paint()
          ..color = Colors.white.withValues(alpha: cancelled ? 0.05 : 0.12),
      )
      ..drawPath(
        PlaneMark.pathForLength(_planeLength),
        Paint()
          ..color = cancelled
              ? Colors.white.withValues(alpha: 0.35)
              : Colors.white,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_ArcPainter old) =>
      old.pulse != pulse ||
      old.progress != progress ||
      old.status.phase != status.phase;
}
