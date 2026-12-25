import 'package:flutter/foundation.dart';

import '../../core/utils/formatters.dart';
import '../../data/mock_data.dart';
import '../../data/trip_store.dart';
import '../../models/models.dart';

/// Where a flight has got to in its day.
enum FlightPhase {
  scheduled('Scheduled'),
  checkInOpen('Check-in open'),
  boarding('Boarding'),
  inAir('In the air'),
  landed('Landed'),
  cancelled('Cancelled');

  const FlightPhase(this.label);

  /// "Check-in open"
  final String label;
}

/// What a status is saying, and so the colour it says it in: [onTime] and a
/// safe landing in green, [disrupted] in red, [live] — boarding, airborne —
/// in brand blue.
enum StatusTone { onTime, disrupted, live }

/// One beat of a flight's day — "Gate opens 5:30 AM" — as the timeline lists
/// it.
@immutable
class StatusMilestone {
  const StatusMilestone({
    required this.title,
    required this.subtitle,
    required this.at,
    required this.onClock,
  });

  /// "Gate closes"
  final String title;

  /// "Doors shut 15 minutes before departure"
  final String subtitle;

  /// When, on the clock where it happens — the departure airport's for
  /// everything up to take-off, the arrival airport's after.
  final DateTime at;

  /// The same moment on the app's clock, to set against [FlightStatus.now].
  final DateTime onClock;
}

/// Everything the app knows about one flight at one moment: where it is, how
/// late it is running, and where to stand to meet it.
///
/// Built only by [FlightStatusEngine.statusOf], so every screen asking about
/// the same flight at the same moment is told the same thing.
@immutable
class FlightStatus {
  const FlightStatus._({
    required this.flight,
    required this.now,
    required this.phase,
    required this.delay,
    required this.arrivalShift,
    required this.gate,
    required this.previousGate,
    required this.arrivalTerminal,
    required this.belt,
    required this.cruiseSpeedKmh,
  });

  final Flight flight;

  /// The moment this status describes, on the app's clock — [MockData.now]
  /// unless a test says otherwise.
  final DateTime now;

  final FlightPhase phase;

  /// How late the flight pushes back. Zero while it is on time, and zero until
  /// the airline has announced anything at all.
  final Duration delay;

  /// How far the arrival moved: positive late, negative early. A delayed
  /// flight usually makes a few minutes up in the air; an on-time one often
  /// lands a little early.
  final Duration arrivalShift;

  /// "D4" — the gate it leaves from now.
  final String gate;

  /// "B3" — the gate it was meant to leave from, when that changed.
  final String? previousGate;

  /// "3" — where it arrives.
  final String arrivalTerminal;

  /// The baggage reclaim belt at the far end.
  final int belt;

  /// Ground speed at the top of the climb, km/h.
  final int cruiseSpeedKmh;

  // ── Times ──────────────────────────────────────────────────────────────────
  // Each on the clock where it happens, the way a departures board and a
  // ticket print them: the departure airport's up to take-off, the arrival
  // airport's after.

  DateTime get scheduledDeparture => flight.departure;
  DateTime get scheduledArrival => flight.arrival;
  DateTime get estimatedDeparture => AppClock.shift(flight.departure, delay);
  DateTime get estimatedArrival => AppClock.shift(flight.arrival, arrivalShift);

  /// Online check-in opens a day out — the same window [TripStore] holds a
  /// booking to — so it hangs off the timetable, not the estimate.
  DateTime get checkInOpens =>
      AppClock.shift(scheduledDeparture, -FlightStatusEngine.checkInWindow);

  DateTime get gateOpens =>
      AppClock.shift(estimatedDeparture, -const Duration(minutes: 60));

  /// Thirty-five minutes ahead of push-back, as [Flight.boarding] prints it.
  DateTime get boardingStarts =>
      AppClock.shift(estimatedDeparture, -const Duration(minutes: 35));

  DateTime get gateCloses =>
      AppClock.shift(estimatedDeparture, -const Duration(minutes: 15));

  /// When the first bags come round.
  DateTime get bagsOnBelt =>
      AppClock.shift(estimatedArrival, const Duration(minutes: 20));

  /// [local], a time at the departure airport, on the app's clock.
  DateTime departureClock(DateTime local) =>
      AppClock.fromLocal(local, flight.from);

  /// [local], a time at the arrival airport, on the app's clock.
  DateTime arrivalClock(DateTime local) => AppClock.fromLocal(local, flight.to);

  bool get isCancelled => phase == FlightPhase.cancelled;
  bool get isDelayed => delay > Duration.zero;
  bool get hasDeparted =>
      phase == FlightPhase.inAir || phase == FlightPhase.landed;
  bool get hasLanded => phase == FlightPhase.landed;

  /// The departure board moved off the timetable.
  bool get departureChanged => estimatedDeparture != scheduledDeparture;
  bool get arrivalChanged => estimatedArrival != scheduledArrival;

  /// How far along the route the aircraft is, 0 on the stand to 1 at the
  /// far gate.
  double get progress => progressAt(now);

  /// [progress], read a little after [now] — the live board works a status
  /// out once per refresh and lets the aircraft creep on between them.
  /// Clamped to the phase: a status that says the flight is still at the
  /// gate keeps it there until the next refresh says otherwise.
  double progressAt(DateTime at) {
    switch (phase) {
      case FlightPhase.inAir:
        final DateTime off = departureClock(estimatedDeparture);
        final DateTime on = arrivalClock(estimatedArrival);
        final int whole = AppClock.between(off, on).inSeconds;
        if (whole <= 0) return 1;
        return (AppClock.between(off, at).inSeconds / whole).clamp(0.0, 1.0);
      case FlightPhase.landed:
        return 1;
      default:
        return 0;
    }
  }

  /// Time left in the air.
  Duration get remaining => remainingAt(now);

  /// Time until the wheels leave the ground.
  Duration get untilDeparture => untilDepartureAt(now);

  /// [remaining], counted from [at] rather than [now].
  Duration remainingAt(DateTime at) =>
      AppClock.between(at, arrivalClock(estimatedArrival));

  /// [untilDeparture], counted from [at] rather than [now].
  Duration untilDepartureAt(DateTime at) =>
      AppClock.between(at, departureClock(estimatedDeparture));

  /// How long until [local] — a time at the departure airport — comes round,
  /// counted from [at].
  Duration untilAtDeparture(DateTime local, DateTime at) =>
      AppClock.between(at, departureClock(local));

  /// How long ago the wheels touched down, counted from [at].
  Duration sinceLandingAt(DateTime at) =>
      AppClock.between(arrivalClock(estimatedArrival), at);

  /// Just off the stand — taxiing out and climbing away — when a board still
  /// says Departed rather than In the air.
  static const Duration departedFor = Duration(minutes: 12);

  /// The belt is only put up once the aircraft is inbound.
  bool get beltKnown => hasDeparted;

  double get distanceKm => MockData.greatCircleKm(flight.from, flight.to);

  /// Off the stand and still rolling to the runway — the first minutes after
  /// push-back, before the wheels leave the ground.
  bool get isTaxiing =>
      phase == FlightPhase.inAir &&
      untilDeparture > -FlightStatusEngine.taxiOut;

  /// Feet, off a simple climb–cruise–descent profile: on the ground while
  /// taxiing out, up over the first eighth of the crossing, level, then down
  /// over the last eighth.
  int get altitudeFt {
    if (phase != FlightPhase.inAir || isTaxiing) return 0;
    final int cruise = distanceKm < 1500 ? 33000 : 37000;
    final double p = progress;
    final double share = p < 0.12
        ? p / 0.12
        : p > 0.88
        ? (1 - p) / 0.12
        : 1;
    return (cruise * share / 100).round() * 100;
  }

  int get groundSpeedKmh {
    if (phase != FlightPhase.inAir) return 0;
    if (isTaxiing) return FlightStatusEngine.taxiSpeedKmh;
    final double share = altitudeFt / (distanceKm < 1500 ? 33000 : 37000);
    return ((cruiseSpeedKmh * (0.55 + 0.45 * share)) / 5).round() * 5;
  }

  // ── Words ─────────────────────────────────────────────────────────────────

  /// The chip — "On time", "Delayed 25 min", "Boarding", "Departed",
  /// "In the air", "Landed", "Cancelled".
  String get headline => switch (phase) {
    FlightPhase.cancelled => 'Cancelled',
    FlightPhase.landed => 'Landed',
    FlightPhase.inAir when untilDeparture > -departedFor => 'Departed',
    FlightPhase.inAir => 'In the air',
    FlightPhase.boarding => 'Boarding',
    _ when isDelayed => 'Delayed ${delay.inMinutes} min',
    _ => 'On time',
  };

  StatusTone get tone => switch (phase) {
    FlightPhase.cancelled => StatusTone.disrupted,
    FlightPhase.landed => StatusTone.onTime,
    FlightPhase.inAir || FlightPhase.boarding => StatusTone.live,
    _ when isDelayed => StatusTone.disrupted,
    _ => StatusTone.onTime,
  };

  /// One line on what happens next — "Lands in 1h 12m", "Boarding at gate
  /// D4 · closes 7:45 PM".
  String get caption => switch (phase) {
    FlightPhase.scheduled =>
      'Check-in opens ${FlightStatusEngine.dayTime(checkInOpens, now)}',
    FlightPhase.checkInOpen when now.isBefore(departureClock(gateOpens)) =>
      'Check-in open · boards ${FlightStatusEngine.dayTime(boardingStarts, now)}',
    FlightPhase.checkInOpen =>
      'Gate $gate open · boards ${Fmt.time(boardingStarts)}',
    FlightPhase.boarding when now.isBefore(departureClock(gateCloses)) =>
      'Boarding at gate $gate · closes ${Fmt.time(gateCloses)}',
    FlightPhase.boarding => 'Gate closed · pushing back',
    FlightPhase.inAir => 'Lands in ${Fmt.duration(remaining)}$_lateness',
    FlightPhase.landed
        when now.isBefore(
          arrivalClock(AppClock.shift(bagsOnBelt, _beltLinger)),
        ) =>
      'Landed ${Fmt.time(estimatedArrival)} · bags on belt $belt',
    FlightPhase.landed =>
      'Landed ${FlightStatusEngine.dayTime(estimatedArrival, now)}',
    FlightPhase.cancelled => 'Cancelled by ${flight.airline}',
  };

  /// " · 20 min late", " · 10 min early" — or nothing, inside a few minutes
  /// of the timetable, where nobody would call it either.
  String get _lateness {
    final int minutes = arrivalShift.inMinutes;
    if (minutes >= 15) return ' · $minutes min late';
    if (minutes <= -5) return ' · ${-minutes} min early';
    return '';
  }

  /// How long after the first bags the belt is still worth mentioning.
  static const Duration _beltLinger = Duration(minutes: 40);

  /// The flight's day, in order.
  List<StatusMilestone> get milestones => [
    StatusMilestone(
      title: 'Check-in opens',
      subtitle: 'Online and in the app, a day before',
      at: checkInOpens,
      onClock: departureClock(checkInOpens),
    ),
    StatusMilestone(
      title: 'Gate opens',
      subtitle: 'Terminal ${flight.terminal} · Gate $gate',
      at: gateOpens,
      onClock: departureClock(gateOpens),
    ),
    StatusMilestone(
      title: 'Boarding',
      subtitle: 'Have your pass and passport ready',
      at: boardingStarts,
      onClock: departureClock(boardingStarts),
    ),
    StatusMilestone(
      title: 'Gate closes',
      subtitle: 'Doors shut 15 minutes before departure',
      at: gateCloses,
      onClock: departureClock(gateCloses),
    ),
    // Said as what happened once it has, and as what will before — a
    // timeline that reads "Landed" over a flight still in the air is lying.
    StatusMilestone(
      title: hasDeparted ? 'Departed' : 'Departs',
      subtitle: 'Wheels up from ${flight.from.name}',
      at: estimatedDeparture,
      onClock: departureClock(estimatedDeparture),
    ),
    StatusMilestone(
      title: hasLanded ? 'Landed' : 'Lands',
      subtitle: 'Touchdown at ${flight.to.name}',
      at: estimatedArrival,
      onClock: arrivalClock(estimatedArrival),
    ),
    StatusMilestone(
      title: 'Baggage on belt',
      subtitle: beltKnown
          ? 'Belt $belt · Terminal $arrivalTerminal'
          : 'The belt is posted once the flight is airborne',
      at: bagsOnBelt,
      onClock: arrivalClock(bagsOnBelt),
    ),
  ];

  /// The milestone happening next — everything before it has happened. Null
  /// once the bags are out, or when there is no day to follow.
  int? get currentMilestone {
    if (isCancelled) return null;
    final int at = milestones.indexWhere((m) => now.isBefore(m.onClock));
    return at < 0 ? null : at;
  }
}

/// Live status for any flight, worked out rather than fetched.
///
/// There is no feed behind the prototype, so a flight's disruption is seeded
/// off its id: the same flight is always late by the same amount, changes
/// gate the same way, and lands on the same belt. What changes is [now] — and
/// with it the phase — so the same flight reads Scheduled the evening before,
/// Boarding at the gate and Landed an hour after touchdown.
///
/// Nothing is announced early. A delay, a gate change or a cancellation only
/// shows inside [announceWindow] of the timetabled departure — a week out
/// every flight is on time, which is how an airline's own board reads too.
class FlightStatusEngine {
  FlightStatusEngine._();

  /// How far ahead of departure the airline starts saying anything.
  static const Duration announceWindow = Duration(hours: 12);

  /// Push-back to wheels-up: the roll out to the runway.
  static const Duration taxiOut = Duration(minutes: 8);

  /// A brisk taxi.
  static const int taxiSpeedKmh = 30;

  /// Online check-in opens this long before the timetabled departure — the
  /// window a booking keeps to.
  static const Duration checkInWindow = TripStore.checkInOpens;

  /// Share of flights, out of a hundred, that are called off on the day…
  static const int _cancelChance = 3;

  /// …and that run late.
  static const int _delayChance = 24;

  static FlightStatus statusOf(
    Flight flight, {
    DateTime? now,
    bool canCancel = true,
  }) {
    final DateTime at = now ?? MockData.now;
    final int seed = _hash('${flight.id}|status');
    final DateTime timetabled = flight.departureOnClock;
    final bool announced = !at.isBefore(timetabled.subtract(announceWindow));

    final int roll = seed % 100;
    final bool cancelled = announced && canCancel && roll < _cancelChance;
    final Duration delay = announced && !cancelled && roll < _delayChance
        ? delayFor(flight)
        : Duration.zero;

    // A late flight makes up to ten minutes in the air; one on time lands up
    // to ten early. Either way the arrival moves in fives.
    final int madeUp = (seed >> 16) % 3 * 5;
    final Duration arrivalShift = !announced || cancelled
        ? Duration.zero
        : delay - Duration(minutes: madeUp);

    final bool gateMoved = announced && !cancelled && (seed >> 11) % 9 == 0;
    final String gate = gateMoved ? _movedGate(flight.gate, seed) : flight.gate;

    // Set against the app's clock: the timetable is local at each end.
    final DateTime departs = timetabled.add(delay);
    final DateTime lands = flight.arrivalOnClock.add(arrivalShift);
    final FlightPhase phase = cancelled
        ? FlightPhase.cancelled
        : at.isBefore(timetabled.subtract(checkInWindow))
        ? FlightPhase.scheduled
        : at.isBefore(departs.subtract(const Duration(minutes: 35)))
        ? FlightPhase.checkInOpen
        : at.isBefore(departs)
        ? FlightPhase.boarding
        : at.isBefore(lands)
        ? FlightPhase.inAir
        : FlightPhase.landed;

    return FlightStatus._(
      flight: flight,
      now: at,
      phase: phase,
      delay: delay,
      arrivalShift: arrivalShift,
      gate: gate,
      previousGate: gateMoved ? flight.gate : null,
      arrivalTerminal: flight.arrivalTerminal,
      belt: 1 + (seed >> 24) % 8,
      cruiseSpeedKmh: 800 + (seed >> 6) % 9 * 10,
    );
  }

  /// The delay a flight is seeded with if it runs late — 15 to 70 minutes,
  /// in fives. Whether it does run late, and whether anyone has said so yet,
  /// is [statusOf]'s call.
  static Duration delayFor(Flight flight) {
    final int seed = _hash('${flight.id}|status');
    return Duration(minutes: 15 + (seed >> 7) % 12 * 5);
  }

  /// A neighbouring gate on the same pier, as most real moves are — "D4"
  /// goes to "D7", never across the terminal.
  static String _movedGate(String gate, int seed) {
    final String pier = gate.isEmpty ? 'A' : gate[0];
    final int number = int.tryParse(gate.substring(1)) ?? 1;
    final int moved = 1 + (number + 2 + (seed >> 3) % 6) % 9;
    return '$pier${moved == number ? moved % 9 + 1 : moved}';
  }

  /// "7:45 PM" today, "Fri, 6:05 AM" any other day.
  static String dayTime(DateTime at, DateTime now) =>
      _sameDay(at, now) ? Fmt.time(at) : '${Fmt.weekday(at)}, ${Fmt.time(at)}';

  /// FNV-1a. [MockData]'s own hash multiplies by 31, which leaves its low
  /// bits barely stirred between neighbouring ids — and the low bits are
  /// exactly what a percentage roll reads.
  static int _hash(String key) {
    int h = 0x811c9dc5;
    for (final int c in key.codeUnits) {
      h = ((h ^ c) * 0x01000193) & 0xFFFFFFFF;
    }
    return h;
  }

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}
