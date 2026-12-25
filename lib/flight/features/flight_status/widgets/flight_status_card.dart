import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/press_effect.dart';
import '../../../models/models.dart';
import '../flight_board.dart';
import '../flight_status_engine.dart';
import '../live_clock.dart';
import '../live_countdown.dart';
import 'flight_progress_track.dart';
import 'live_text.dart';
import 'status_chip.dart';
import 'status_pass_frame.dart';

/// One flight's live status, cut as a pass with a tear-off stub.
///
/// Read top to bottom: the band says which flight and which day, the way a
/// boarding pass's header does; the body is the journey — the two airports,
/// how far along it the aircraft is, and both clocks as the board has them
/// now; a row of facts says where to stand. The stub is the live part: what
/// happens next and how long until it, counting down by the second, beside
/// the status itself.
///
/// A time that moved off the timetable is shown the way a departures board
/// shows it — the new time in red (or green, if early) beside the old one
/// struck through — so a delay reads without a word of explanation.
///
/// It keeps itself live. Everything the status says is read at the board's
/// last refresh, so changes land together and flash as they do; the count
/// and the plane's place on the route follow the clock's every second.
class FlightStatusCard extends StatelessWidget {
  const FlightStatusCard({
    super.key,
    required this.flight,
    this.onTap,
    this.mine = false,
  });

  final Flight flight;
  final VoidCallback? onTap;

  /// One of the traveller's own flights — said in the band, so a search
  /// that turns up their flight among others shows which is theirs.
  final bool mine;

  /// Height of the band across the top. Fixed, like the home pass's, and
  /// tall enough for its line at the largest text size the app allows.
  static const double bandHeight = 32;

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: onTap,
      scale: 0.985,
      child: ValueListenableBuilder<DateTime>(
        valueListenable: LiveClock.instance.refreshed,
        builder: (context, at, _) {
          final FlightStatus status = FlightBoard.statusOf(flight, now: at);
          return StatusPassFrame(
            bandHeight: bandHeight,
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Band(status: status, mine: mine),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                  child: _Journey(status: status),
                ),
              ],
            ),
            stub: _Stub(status: status),
          );
        },
      ),
    );
  }

  /// Red when a time slipped, green when it came forward, ink when it held.
  static Color timeInk(DateTime estimated, DateTime scheduled) {
    final int moved = estimated.difference(scheduled).inMinutes;
    if (moved > 0) return AppColors.danger;
    if (moved < 0) return AppColors.success;
    return AppColors.ink;
  }
}

// ── The band ────────────────────────────────────────────────────────────────

/// The night-to-royal strip across the top: the flight and who flies it over
/// the body, the day it flies at the far end — the home pass's band, saying
/// what a status pass is about.
class _Band extends StatelessWidget {
  const _Band({required this.status, required this.mine});

  final FlightStatus status;
  final bool mine;

  static final LinearGradient _sky = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: AppColors.brandGradient.colors,
    stops: AppColors.brandGradient.stops,
  );

  /// "FRI 4 SEP"
  static String _stamp(DateTime d) =>
      '${Fmt.weekday(d)} ${d.day} ${Fmt.months[d.month - 1]}'.toUpperCase();

  @override
  Widget build(BuildContext context) {
    final Flight flight = status.flight;
    return Container(
      height: FlightStatusCard.bandHeight,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(gradient: _sky),
      child: Row(
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(
                text: flight.code,
                children: [
                  TextSpan(
                    text: '  ·  ',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.45),
                    ),
                  ),
                  mine
                      ? const TextSpan(
                          text: 'Your flight',
                          style: TextStyle(color: AppColors.secondary),
                        )
                      : TextSpan(
                          text: flight.airline,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: Colors.white.withValues(alpha: 0.75),
                          ),
                        ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.1,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            _stamp(flight.departure),
            maxLines: 1,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.4,
              color: Colors.white.withValues(alpha: 0.8),
            ),
          ),
        ],
      ),
    );
  }
}

// ── The body ────────────────────────────────────────────────────────────────

/// The two airports with the route between them, the cities, both clocks
/// and — unless nothing is flying — where to stand.
class _Journey extends StatelessWidget {
  const _Journey({required this.status});

  final FlightStatus status;

  @override
  Widget build(BuildContext context) {
    final Flight flight = status.flight;
    final bool off = status.isCancelled;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // One table, so the route's column is exactly the gap between the
        // two codes, whatever each measures — "KUL" is wider than "SIN".
        Table(
          columnWidths: const {
            0: IntrinsicColumnWidth(),
            1: FlexColumnWidth(),
            2: IntrinsicColumnWidth(),
          },
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: [
            TableRow(
              children: [
                Text(flight.from.code, maxLines: 1, style: _Type.code),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          Fmt.duration(flight.duration),
                          maxLines: 1,
                          style: _Type.duration,
                        ),
                      ),
                      ValueListenableBuilder<DateTime>(
                        valueListenable: LiveClock.instance,
                        builder: (context, now, _) => FlightProgressTrack(
                          progress: status.progressAt(now),
                          cancelled: off,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  flight.to.code,
                  maxLines: 1,
                  textAlign: TextAlign.end,
                  style: _Type.code,
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 1),
        Row(
          children: [
            Expanded(
              child: Text(
                flight.from.city,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _Type.city,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                flight.to.city,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: _Type.city,
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        Row(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: StatusClock(
                  estimated: status.estimatedDeparture,
                  scheduled: status.scheduledDeparture,
                  cancelled: off,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: StatusClock(
                  estimated: status.estimatedArrival,
                  scheduled: status.scheduledArrival,
                  cancelled: off,
                  end: true,
                  daysLater: _daysBetween(
                    status.estimatedDeparture,
                    status.estimatedArrival,
                  ),
                ),
              ),
            ),
          ],
        ),
        if (!off) ...[
          const SizedBox(height: 12),
          const Divider(height: 1, thickness: 1, color: AppColors.line),
          const SizedBox(height: 11),
          _Facts(status: status),
        ],
      ],
    );
  }

  static int _daysBetween(DateTime from, DateTime to) => DateTime(
    to.year,
    to.month,
    to.day,
  ).difference(DateTime(from.year, from.month, from.day)).inDays;
}

/// A clock as the board has it now: the time, and — when it moved off the
/// timetable — the timetabled one beside it, struck through. On the right
/// of the pass the struck time leads, so the live time always sits on the
/// outside edge where the eye looks for it.
class StatusClock extends StatelessWidget {
  const StatusClock({
    super.key,
    required this.estimated,
    required this.scheduled,
    this.cancelled = false,
    this.end = false,
    this.daysLater = 0,
    this.size = 14,
  });

  final DateTime estimated;
  final DateTime scheduled;
  final bool cancelled;

  /// Set on the right of the pass.
  final bool end;

  /// A "+1" hung off the time when the flight lands on a later day than it
  /// left — on a long haul the clock alone reads as landing before take-off.
  final int daysLater;

  final double size;

  @override
  Widget build(BuildContext context) {
    final bool moved = estimated != scheduled && !cancelled;
    final TextSpan live = TextSpan(
      text: Fmt.time(estimated),
      style: TextStyle(
        color: cancelled
            ? AppColors.inkFaint
            : FlightStatusCard.timeInk(estimated, scheduled),
        decoration: cancelled ? TextDecoration.lineThrough : null,
        decorationColor: AppColors.inkFaint,
      ),
      children: [
        if (daysLater > 0)
          TextSpan(
            text: ' +$daysLater',
            style: TextStyle(
              fontSize: size * 0.7,
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
            ),
          ),
      ],
    );
    final TextSpan struck = TextSpan(
      text: Fmt.time(scheduled),
      style: TextStyle(
        fontSize: size * 0.82,
        fontWeight: FontWeight.w600,
        color: AppColors.inkFaint,
        decoration: TextDecoration.lineThrough,
        decorationColor: AppColors.inkFaint,
      ),
    );
    const TextSpan gap = TextSpan(text: '  ');

    return FlashOnChange(
      value: estimated,
      child: Text.rich(
        TextSpan(
          children: [
            if (moved && end) ...[struck, gap],
            live,
            if (moved && !end) ...[gap, struck],
          ],
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: end ? TextAlign.end : TextAlign.start,
        style: TextStyle(
          fontSize: size,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.15,
          color: AppColors.ink,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// Where to stand, as three small label-over-value facts: the terminal,
/// gate and boarding time before departure; altitude, speed and belt in the
/// air; terminal, belt and bags once down.
class _Facts extends StatelessWidget {
  const _Facts({required this.status});

  final FlightStatus status;

  @override
  Widget build(BuildContext context) {
    final Flight flight = status.flight;
    final List<(String, String, bool)> facts = switch (status.phase) {
      FlightPhase.inAir => [
        ('ALTITUDE', altitudeOf(status), false),
        ('SPEED', '${Fmt.grouped(status.groundSpeedKmh)} km/h', false),
        ('BELT', '${status.belt}', false),
      ],
      FlightPhase.landed => [
        ('TERMINAL', status.arrivalTerminal, false),
        ('BELT', '${status.belt}', false),
        ('BAGS', Fmt.time(status.bagsOnBelt), false),
      ],
      _ => [
        ('TERMINAL', flight.terminal, false),
        ('GATE', status.gate, status.previousGate != null),
        ('BOARDING', Fmt.time(status.boardingStarts), status.isDelayed),
      ],
    };

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (int i, (String label, String value, bool alert))
            in facts.indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: _Fact(
              label: label,
              value: value,
              alert: alert,
              alignment: switch (i) {
                0 => CrossAxisAlignment.start,
                1 => CrossAxisAlignment.center,
                _ => CrossAxisAlignment.end,
              },
            ),
          ),
        ],
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({
    required this.label,
    required this.value,
    required this.alert,
    required this.alignment,
  });

  final String label;
  final String value;

  /// The value is news — a gate that moved, a boarding time pushed back.
  final bool alert;
  final CrossAxisAlignment alignment;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: alignment,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, maxLines: 1, style: _Type.factLabel),
        const SizedBox(height: 3),
        FlashOnChange(
          value: value,
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _Type.factValue.copyWith(
              color: alert ? AppColors.danger : AppColors.ink,
            ),
          ),
        ),
      ],
    );
  }
}

// ── The stub ────────────────────────────────────────────────────────────────

/// The tear-off: what comes next and the count to it, beside the status.
class _Stub extends StatelessWidget {
  const _Stub({required this.status});

  final FlightStatus status;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 14, 13),
      child: Row(
        children: [
          Expanded(
            child: ValueListenableBuilder<DateTime>(
              valueListenable: LiveClock.instance,
              builder: (context, now, _) =>
                  LiveCountdownText(countdown: LiveCountdown.of(status, now)),
            ),
          ),
          const SizedBox(width: 10),
          FlashOnChange(
            value: status.headline,
            radius: 100,
            bleed: const EdgeInsets.all(3),
            child: StatusChip.of(status),
          ),
        ],
      ),
    );
  }
}

/// "Departs in" over a rolling "10h 34m" — the live figure, set wherever a
/// flight counts down.
class LiveCountdownText extends StatelessWidget {
  const LiveCountdownText({
    super.key,
    required this.countdown,
    this.valueSize = 18,
    this.onDark = false,
  });

  final LiveCountdown countdown;
  final double valueSize;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final TextStyle value = TextStyle(
      fontSize: valueSize,
      height: 1.2,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.35,
      color: onDark ? Colors.white : AppColors.ink,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Icon(
              _iconFor(countdown),
              size: 12,
              color: onDark ? AppColors.primaryOnDark : AppColors.primary,
            ),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                countdown.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.05,
                  color: onDark
                      ? Colors.white.withValues(alpha: 0.6)
                      : AppColors.inkMuted,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 1),
        // Shrunk rather than cut on a narrow phone at a large text size: a
        // count that loses its last digit is a count that is wrong.
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: countdown.counting
              ? RollingText(countdown.value, style: value)
              : Text(countdown.value, maxLines: 1, style: value),
        ),
      ],
    );
  }

  static IconData _iconFor(LiveCountdown c) => switch (c.kind) {
    CountdownKind.departure => AppIcons.timer,
    CountdownKind.boarding => AppIcons.gate,
    CountdownKind.landing || CountdownKind.landed => AppIcons.landing,
    CountdownKind.cancelled => AppIcons.warning,
  };
}

/// "37,000 ft" — or "Taxiing" while it is still rolling out to the runway,
/// where a height of nought would read as a fault.
String altitudeOf(FlightStatus status) =>
    status.isTaxiing ? 'Taxiing' : '${Fmt.grouped(status.altitudeFt)} ft';

abstract final class _Type {
  static const code = TextStyle(
    fontSize: 26,
    height: 1.1,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.6,
    color: AppColors.ink,
  );

  static const duration = TextStyle(
    fontSize: 10.5,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.05,
    color: AppColors.primary,
  );

  static const city = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.1,
    color: AppColors.primary,
  );

  static const factLabel = TextStyle(
    fontSize: 9,
    fontWeight: FontWeight.w700,
    letterSpacing: 1.1,
    color: AppColors.inkFaint,
  );

  static const factValue = TextStyle(
    fontSize: 12.5,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.15,
    color: AppColors.ink,
  );
}
