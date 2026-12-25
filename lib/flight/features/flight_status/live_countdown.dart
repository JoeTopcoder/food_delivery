import 'package:flutter/foundation.dart';

import 'flight_status_engine.dart';

/// What a [LiveCountdown] is counting towards — and so the glyph it wears.
enum CountdownKind { departure, boarding, landing, landed, cancelled }

/// What a flight's live line counts, at one moment: "Lands in 1h 49m",
/// "Gate closes in 12m 08s", "Touched down 6 min ago".
///
/// Worked out from a [FlightStatus] — read at the board's last refresh — and
/// the live clock's second, so the figure ticks between refreshes while
/// everything the status says holds still until the next one. It always
/// counts towards the next thing the traveller would act on: the departure
/// while that is hours off, boarding once the gate is open, the gate
/// closing while boarding, the landing once airborne.
@immutable
class LiveCountdown {
  const LiveCountdown({
    required this.kind,
    required this.label,
    required this.value,
    this.counting = true,
  });

  final CountdownKind kind;

  /// "Departs in"
  final String label;

  /// "10h 34m"
  final String value;

  /// Whether [value] is a running count — false for words like "now" or
  /// "Not operating", which are set plainly rather than rolled.
  final bool counting;

  factory LiveCountdown.of(FlightStatus status, DateTime now) {
    switch (status.phase) {
      case FlightPhase.cancelled:
        return LiveCountdown(
          kind: CountdownKind.cancelled,
          label: 'Called off by ${status.flight.airline}',
          value: 'Not operating',
          counting: false,
        );
      case FlightPhase.scheduled:
        return LiveCountdown(
          kind: CountdownKind.departure,
          label: 'Departs in',
          value: span(status.untilDepartureAt(now)),
        );
      case FlightPhase.checkInOpen:
        final Duration toGate = status.untilAtDeparture(status.gateOpens, now);
        if (toGate > Duration.zero) {
          return LiveCountdown(
            kind: CountdownKind.departure,
            label: 'Departs in',
            value: span(status.untilDepartureAt(now)),
          );
        }
        return _towards(
          CountdownKind.boarding,
          'Boarding in',
          'Boarding',
          status.untilAtDeparture(status.boardingStarts, now),
        );
      case FlightPhase.boarding:
        final Duration toClose = status.untilAtDeparture(
          status.gateCloses,
          now,
        );
        if (toClose > Duration.zero) {
          return LiveCountdown(
            kind: CountdownKind.boarding,
            label: 'Gate closes in',
            value: span(toClose),
          );
        }
        return _towards(
          CountdownKind.departure,
          'Departs in',
          'Departing',
          status.untilDepartureAt(now),
        );
      case FlightPhase.inAir:
        return _towards(
          CountdownKind.landing,
          'Lands in',
          'Landing',
          status.remainingAt(now),
        );
      case FlightPhase.landed:
        return LiveCountdown(
          kind: CountdownKind.landed,
          label: 'Touched down',
          value: ago(status.sinceLandingAt(now)),
        );
    }
  }

  /// A count towards a moment — or, once it has come round and the board
  /// has not yet refreshed to say so, the moment itself: "Landing · now".
  static LiveCountdown _towards(
    CountdownKind kind,
    String counting,
    String due,
    Duration left,
  ) => left > Duration.zero
      ? LiveCountdown(kind: kind, label: counting, value: span(left))
      : LiveCountdown(kind: kind, label: due, value: 'now', counting: false);

  /// "9 days", "1d 04h", "10h 34m", "24m 08s", "45s".
  ///
  /// Seconds only inside the last hour, where they are what someone is
  /// watching for — a board where every figure ticks every second is one
  /// nobody can read. Minutes and seconds keep two digits, so a count does
  /// not jump in width as it runs down.
  static String span(Duration d) {
    if (d <= Duration.zero) return '0s';
    final int days = d.inDays;
    final int hours = d.inHours;
    final int minutes = d.inMinutes;
    if (days >= 2) return '$days days';
    if (hours >= 24) return '${days}d ${_two(hours - days * 24)}h';
    if (hours >= 1) return '${hours}h ${_two(minutes - hours * 60)}m';
    if (minutes >= 1) return '${minutes}m ${_two(d.inSeconds - minutes * 60)}s';
    return '${d.inSeconds}s';
  }

  /// "just now", "6 min ago", "4h 05m ago", "2d ago".
  static String ago(Duration d) {
    if (d.inMinutes < 1) return 'just now';
    if (d.inMinutes < 60) return '${d.inMinutes} min ago';
    if (d.inHours < 24) {
      return '${d.inHours}h ${_two(d.inMinutes - d.inHours * 60)}m ago';
    }
    return '${d.inDays}d ago';
  }

  static String _two(int n) => n.toString().padLeft(2, '0');

  @override
  String toString() => '$label $value';
}
