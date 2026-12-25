import 'package:flutter/foundation.dart';

import '../../core/utils/formatters.dart';
import '../../data/account_store.dart';
import '../../data/mock_data.dart';
import '../../data/trip_store.dart';
import '../../models/models.dart';
import '../flight_status/flight_board.dart';
import '../flight_status/flight_status_engine.dart';
import '../flight_status/tracked_flights.dart';

/// What a notification is about — and so the mark it wears and where a tap
/// on it goes.
enum NotificationKind {
  checkIn,
  gate,
  delay,
  boarding,
  landed,
  priceDrop,
  booking,
  offer,
}

/// One message in the inbox.
@immutable
class AppNotification {
  const AppNotification({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.at,
    this.topic,
    this.flight,
    this.bookingReference,
    this.route,
  });

  /// Stable across rebuilds — "gate-DPSCGK-94-JT0" — so read and dismissed
  /// state survives the feed being worked out again.
  final String id;
  final NotificationKind kind;

  /// "Gate assigned"
  final String title;

  /// "JT 714 leaves from Terminal 1, Gate F3…" — any time in it read on the
  /// clock where it happens, the way the airline's own message would put it.
  final String body;

  /// When it arrived, on the app's clock — what "18m ago" counts from.
  final DateTime at;

  /// The setting that governs it. Null for account messages — a booking
  /// confirmation — which are always delivered.
  final NotificationTopic? topic;

  /// The flight it is about; a tap opens its live status.
  final Flight? flight;

  /// The booking it is about; a tap opens the trip.
  final String? bookingReference;

  /// The watched route of a price alert; a tap searches it.
  final TripQuery? route;
}

/// The traveller's inbox, and the one place its read and dismissed state is
/// kept.
///
/// The messages themselves are worked out from the app's own state each time
/// they are read — the next trip in [TripStore], the flights in
/// [TrackedFlights], live status off the [FlightStatusEngine] — so a gate in
/// an alert is always the gate on the status screen it opens, and a trip
/// cancelled in My Flights stops sending alerts at once. Only what the
/// traveller did to them is stored here.
class NotificationFeed extends ChangeNotifier {
  NotificationFeed._();

  static final NotificationFeed instance = NotificationFeed._();

  Set<String> _read = {};
  Set<String> _dismissed = {};
  bool _seeded = false;

  // ── Reading ───────────────────────────────────────────────────────────────

  /// Everything not dismissed, newest first — whatever the settings say.
  List<AppNotification> get all {
    _seedReadState();
    return [
      for (final AppNotification n in _messages())
        if (!_dismissed.contains(n.id)) n,
    ]..sort((a, b) => b.at.compareTo(a.at));
  }

  /// What the inbox shows: [all], less the topics switched off in Profile.
  List<AppNotification> get visible => [
    for (final AppNotification n in all)
      if (_delivered(n)) n,
  ];

  /// Messages held back by a switched-off topic.
  List<AppNotification> get hidden => [
    for (final AppNotification n in all)
      if (!_delivered(n)) n,
  ];

  int get unreadCount => visible.where((n) => !isRead(n)).length;

  bool isRead(AppNotification n) {
    _seedReadState();
    return _read.contains(n.id);
  }

  bool _delivered(AppNotification n) =>
      n.topic == null || AccountStore.instance.notificationOn(n.topic!);

  // ── Writing ───────────────────────────────────────────────────────────────

  void markRead(AppNotification n) {
    if (isRead(n)) return;
    _read = {..._read, n.id};
    notifyListeners();
  }

  void markAllRead() {
    _read = {..._read, for (final n in visible) n.id};
    notifyListeners();
  }

  void dismiss(AppNotification n) {
    _dismissed = {..._dismissed, n.id};
    notifyListeners();
  }

  /// Puts a dismissed message back, as it was — the undo.
  void restore(AppNotification n) {
    _dismissed = {..._dismissed}..remove(n.id);
    notifyListeners();
  }

  /// Back to the inbox the app ships with. For tests.
  void reset() {
    _read = {};
    _dismissed = {};
    _seeded = false;
    notifyListeners();
  }

  /// The morning's messages and everything older arrive already read; what
  /// came in this evening is still waiting.
  void _seedReadState() {
    if (_seeded) return;
    _seeded = true;
    final DateTime evening = MockData.now.subtract(const Duration(hours: 1));
    _read = {
      ..._read,
      for (final AppNotification n in _messages())
        if (n.at.isBefore(evening) && n.kind != NotificationKind.priceDrop)
          n.id,
    };
  }

  // ── The messages ──────────────────────────────────────────────────────────

  List<AppNotification> _messages() {
    final DateTime now = MockData.now;
    return [
      ..._nextTrip(now),
      ..._tracked(now),
      _priceDrop(now),
      ..._account(),
      _offer(),
    ].where((n) => !n.at.isAfter(now)).toList();
  }

  /// Check-in, the gate and any delay on the traveller's next flight — the
  /// alerts that matter most, so they lead the inbox.
  Iterable<AppNotification> _nextTrip(DateTime now) sync* {
    final Booking? next = TripStore.instance.next;
    if (next == null) return;
    final Flight flight = next.firstFlight;
    final FlightStatus status = FlightBoard.statusOf(flight);
    final String to = flight.to.city;
    final String when = _when(status.estimatedDeparture, now);

    if (!now.isBefore(status.checkInOpens)) {
      yield AppNotification(
        id: 'checkin-${flight.id}',
        kind: NotificationKind.checkIn,
        topic: NotificationTopic.checkIn,
        flight: flight,
        at: status.departureClock(status.checkInOpens),
        title: 'Check-in is open',
        body:
            '${flight.code} to $to leaves $when. Check in now and pick '
            'your seat.',
      );
      yield AppNotification(
        id: 'gate-${flight.id}',
        kind: NotificationKind.gate,
        topic: NotificationTopic.flightUpdates,
        flight: flight,
        at: now.subtract(const Duration(minutes: 52)),
        title: status.previousGate == null ? 'Gate assigned' : 'Gate changed',
        body: status.previousGate == null
            ? '${flight.code} leaves from Terminal ${flight.terminal}, '
                  'Gate ${status.gate}. Boarding starts '
                  '${Fmt.time(status.boardingStarts)}.'
            : '${flight.code} now leaves from Gate ${status.gate}, not '
                  '${status.previousGate}. Boarding starts '
                  '${Fmt.time(status.boardingStarts)}.',
      );
    }
    if (status.isDelayed) {
      yield AppNotification(
        id: 'delay-${flight.id}',
        kind: NotificationKind.delay,
        topic: NotificationTopic.flightUpdates,
        flight: flight,
        at: now.subtract(const Duration(minutes: 18)),
        title: 'Delayed ${status.delay.inMinutes} min',
        body:
            '${flight.code} now departs '
            '${Fmt.time(status.estimatedDeparture)} instead of '
            '${Fmt.time(status.scheduledDeparture)}. Boarding moves to '
            '${Fmt.time(status.boardingStarts)}.',
      );
    }
  }

  /// Boarding and landing alerts for the flights the traveller follows. Read
  /// off the flights the app ships tracking, so dismissing a flight from the
  /// tracked list does not rewrite history in the inbox.
  Iterable<AppNotification> _tracked(DateTime now) sync* {
    for (final Flight flight in TrackedFlights.seed()) {
      final FlightStatus status = FlightBoard.statusOf(flight);
      if (status.hasLanded) {
        yield AppNotification(
          id: 'landed-${flight.id}',
          kind: NotificationKind.landed,
          topic: NotificationTopic.flightUpdates,
          flight: flight,
          at: status.arrivalClock(status.estimatedArrival),
          title: 'Landed in ${flight.to.city}',
          body:
              '${flight.code} from ${flight.from.city} touched down at '
              '${Fmt.time(status.estimatedArrival)}. Bags are due on belt '
              '${status.belt}, Terminal ${status.arrivalTerminal}.',
        );
      } else if (status.hasDeparted) {
        yield AppNotification(
          id: 'boarding-${flight.id}',
          kind: NotificationKind.boarding,
          topic: NotificationTopic.boarding,
          flight: flight,
          at: status.departureClock(status.boardingStarts),
          title: 'Now boarding at ${status.gate}',
          body:
              '${flight.code} from ${flight.from.city} to ${flight.to.city} '
              'is boarding. The gate closes at '
              '${Fmt.time(status.gateCloses)}.',
        );
      }
    }
  }

  /// A fare alert on a route the traveller watches — quoted off the same
  /// timetable the search shows, so tapping through lands on that fare.
  AppNotification _priceDrop(DateTime now) {
    final DateTime day = DateTime(2026, 10, 9);
    final Flight cheapest = MockData.flightsOn(
      from: MockData.cgk,
      to: MockData.sin,
      day: day,
    ).firstWhere((f) => f.highlight == 'Cheapest');
    final double fare = cheapest.fareFor(CabinClass.economy);
    return AppNotification(
      id: 'price-CGKSIN-${day.month}${day.day}',
      kind: NotificationKind.priceDrop,
      topic: NotificationTopic.priceAlerts,
      at: DateTime(now.year, now.month, now.day, 8, 12),
      route: TripQuery(from: MockData.cgk, to: MockData.sin, date: day),
      title: 'CGK → SIN from ${Fmt.money(fare, decimals: false)}',
      body:
          'Fares on ${Fmt.weekday(day)}, ${Fmt.dayMonth(day)} are down '
          '${Fmt.money((fare * 0.22).roundToDouble(), decimals: false)} since '
          'you started watching. ${cheapest.airline} has the lowest.',
    );
  }

  /// The confirmation for the latest booking made.
  Iterable<AppNotification> _account() sync* {
    final List<Booking> made = [
      for (final Booking b in TripStore.instance.upcoming)
        if (!b.bookedAt.isAfter(MockData.now)) b,
    ]..sort((a, b) => b.bookedAt.compareTo(a.bookedAt));
    if (made.isEmpty) return;
    final Booking latest = made.first;
    final int travellers = latest.travellers.length;

    yield AppNotification(
      id: 'booking-${latest.reference}',
      kind: NotificationKind.booking,
      bookingReference: latest.reference,
      at: latest.bookedAt,
      title: 'Booking confirmed',
      body:
          '${latest.routeLabel} on ${Fmt.weekday(latest.departure)}, '
          '${Fmt.dayMonth(latest.departure)} · $travellers '
          '${travellers == 1 ? 'traveller' : 'travellers'}, '
          '${latest.cabin.label}. Your e-tickets are in My Flights.',
    );
  }

  AppNotification _offer() {
    final Flight tokyo = MockData.flightsOn(
      from: MockData.dps,
      to: MockData.nrt,
      day: DateTime(2026, 10, 14),
    ).firstWhere((f) => f.highlight == 'Cheapest');
    return AppNotification(
      id: 'offer-tokyo-autumn',
      kind: NotificationKind.offer,
      topic: NotificationTopic.offers,
      at: DateTime(2026, 8, 28, 9, 30),
      title: 'Autumn in Tokyo',
      body:
          'DPS → NRT from '
          '${Fmt.money(tokyo.fareFor(CabinClass.economy), decimals: false)} '
          'through October — maple season, and the quietest weeks to fly.',
    );
  }

  /// "tomorrow at 6:25 AM", "at 9:10 PM", "on Sat, 12 Sep".
  static String _when(DateTime at, DateTime now) {
    final DateTime today = DateTime(now.year, now.month, now.day);
    final int days = DateTime(
      at.year,
      at.month,
      at.day,
    ).difference(today).inDays;
    return switch (days) {
      0 => 'at ${Fmt.time(at)}',
      1 => 'tomorrow at ${Fmt.time(at)}',
      _ => 'on ${Fmt.weekday(at)}, ${Fmt.dayMonth(at)}',
    };
  }
}
