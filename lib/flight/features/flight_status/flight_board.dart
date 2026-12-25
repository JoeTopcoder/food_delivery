import '../../data/account_store.dart';
import '../../data/mock_data.dart';
import '../../data/trip_store.dart';
import '../../models/models.dart';
import 'flight_status_engine.dart';

/// Where the status tab finds its flights: by number, by route, the
/// traveller's own, and whatever is airborne around their home airport.
///
/// Every flight here comes off [MockData.flightsOn] — the same timetable the
/// booking flow sells — so a flight found by its number is the very flight a
/// route search lists, and one the traveller booked carries its live status
/// into My Flights unchanged.
class FlightBoard {
  FlightBoard._();

  /// "ga 402", "GA402", "Ga-0402" → "GA402". Travellers type a flight number
  /// however the last screen showed it; the board reads them all as one.
  static String normalize(String number) {
    final String bare = number.toUpperCase().replaceAll(
      RegExp('[^A-Z0-9]'),
      '',
    );
    final RegExpMatch? parts = RegExp(r'^([A-Z]{2})0*(\d+)$').firstMatch(bare);
    return parts == null ? bare : '${parts[1]}${parts[2]}';
  }

  /// Two letters and a number — enough to be worth searching for.
  static bool isFlightNumber(String text) =>
      RegExp(r'^[A-Z]{2}\d{1,4}$').hasMatch(normalize(text));

  /// The day's whole timetable, every route the app sells. Built once per
  /// day asked about: a few thousand flights is quick to make but not
  /// something to remake on every keystroke.
  static final Map<DateTime, List<Flight>> _timetables = {};

  static List<Flight> _timetableOn(DateTime day) =>
      _timetables[_dateOnly(day)] ??= [
        for (final Airport from in MockData.airports)
          for (final Airport to in MockData.airports)
            if (from.code != to.code)
              ...MockData.flightsOn(from: from, to: to, day: _dateOnly(day)),
      ];

  /// Every flight on [day] flying as [number] — the traveller's own first.
  /// Usually one; a number can come up on two carriers' routes on the same
  /// day, and both are offered rather than one guessed at.
  static List<Flight> byNumber(String number, DateTime day) {
    final String wanted = normalize(number);
    if (wanted.isEmpty) return const [];
    final Set<String> mine = {for (final f in _bookedFlights) f.id};
    final Map<String, Flight> found = {
      for (final Flight flight in [..._bookedFlights, ..._timetableOn(day)])
        if (_sameDay(flight.departure, day) && normalize(flight.code) == wanted)
          flight.id: flight,
    };
    return found.values.toList()..sort((a, b) {
      final int first = (mine.contains(a.id) ? 0 : 1).compareTo(
        mine.contains(b.id) ? 0 : 1,
      );
      return first != 0
          ? first
          : a.departureOnClock.compareTo(b.departureOnClock);
    });
  }

  /// The day's departures on a route, with any the traveller holds that the
  /// timetable does not list folded in.
  static List<Flight> byRoute(Airport from, Airport to, DateTime day) {
    final List<Flight> listed = MockData.flightsOn(
      from: from,
      to: to,
      day: _dateOnly(day),
    );
    final Set<String> ids = {for (final f in listed) f.id};
    return [
      ...listed,
      for (final Flight flight in _bookedFlights)
        if (!ids.contains(flight.id) &&
            flight.from.code == from.code &&
            flight.to.code == to.code &&
            _sameDay(flight.departure, day))
          flight,
    ]..sort((a, b) => a.departure.compareTo(b.departure));
  }

  /// The traveller's booking that carries [flight], if any.
  static Booking? bookingFor(Flight flight) {
    for (final Booking booking in TripStore.instance.bookings) {
      if (booking.status == BookingStatus.cancelled) continue;
      if (booking.flights.any((f) => f.id == flight.id)) return booking;
    }
    return null;
  }

  /// [flight]'s status right now. A flight the traveller holds is never
  /// called off here — a cancelled booking is TripStore's to announce, and a
  /// board that cancelled it behind the booking's back would contradict
  /// My Flights.
  static FlightStatus statusOf(Flight flight, {DateTime? now}) =>
      FlightStatusEngine.statusOf(
        flight,
        now: now,
        canCancel: bookingFor(flight) == null,
      );

  /// Every flight of every upcoming booking still to land, soonest first —
  /// each flight once, even when two bookings hold seats on it: it is one
  /// aircraft with one status.
  static List<Flight> get yourFlights {
    final Map<String, Flight> byId = {
      for (final Booking booking in TripStore.instance.upcoming)
        for (final Flight flight in booking.flights)
          if (!statusOf(flight).hasLanded) flight.id: flight,
    };
    return byId.values.toList()
      ..sort((a, b) => a.departureOnClock.compareTo(b.departureOnClock));
  }

  static Iterable<Flight> get _bookedFlights => [
    for (final Booking booking in TripStore.instance.bookings)
      if (booking.status != BookingStatus.cancelled) ...booking.flights,
  ];

  static final Map<String, List<Flight>> _airborne = {};

  /// A handful of flights in the air right now, to and from the traveller's
  /// home airport — picked across the spread of the crossing, so the list
  /// shows one just off the ground, one most of the way there and the
  /// stages between rather than four at the same point.
  static List<Flight> airborne({Airport? around, int limit = 3}) {
    final Airport home = around ?? AccountStore.instance.profile.homeAirport;
    final DateTime now = MockData.now;
    return _airborne['${home.code}|$now|$limit'] ??= () {
      final List<(Flight, double)> flying = [
        for (final DateTime day in [
          _dateOnly(now).subtract(const Duration(days: 1)),
          _dateOnly(now),
        ])
          for (final Airport other in MockData.airports)
            if (other.code != home.code)
              for (final Flight flight in [
                ...MockData.flightsOn(from: home, to: other, day: day),
                ...MockData.flightsOn(from: other, to: home, day: day),
              ])
                if (statusOf(flight) case final FlightStatus status
                    when status.phase == FlightPhase.inAir)
                  (flight, status.progress),
      ]..sort((a, b) => b.$2.compareTo(a.$2));

      if (flying.length <= limit) return [for (final f in flying) f.$1];
      if (limit == 1) return [flying[flying.length ~/ 2].$1];
      return [
        for (int i = 0; i < limit; i++)
          flying[(i * (flying.length - 1) / (limit - 1)).round()].$1,
      ];
    }();
  }

  /// Yesterday, today and tomorrow — the days a status board covers.
  static List<DateTime> get days {
    final DateTime today = _dateOnly(MockData.now);
    return [
      today.subtract(const Duration(days: 1)),
      today,
      today.add(const Duration(days: 1)),
    ];
  }

  /// Finds a timetabled flight by its id, for seeding.
  static Flight? flightById(String id, Airport from, Airport to, DateTime day) {
    for (final Flight flight in byRoute(from, to, day)) {
      if (flight.id == id) return flight;
    }
    return null;
  }

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}
