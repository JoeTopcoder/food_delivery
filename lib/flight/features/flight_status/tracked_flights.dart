import 'package:flutter/foundation.dart';

import '../../data/mock_data.dart';
import '../../models/models.dart';
import 'flight_board.dart';
import 'flight_status_engine.dart';

/// Flights the traveller follows without holding a seat on them — someone
/// being met at arrivals, a colleague's connection.
///
/// One instance for the app. The detail screen's Track toggle writes to it;
/// the status tab and the notifications read it.
class TrackedFlights extends ChangeNotifier {
  TrackedFlights._();

  static final TrackedFlights instance = TrackedFlights._();

  List<Flight> _flights = seed();

  /// Most recently tracked first.
  List<Flight> get flights => List.unmodifiable(_flights);

  bool isTracking(Flight flight) => _flights.any((f) => f.id == flight.id);

  void track(Flight flight) {
    if (isTracking(flight)) return;
    _flights = [flight, ..._flights];
    notifyListeners();
  }

  void untrack(Flight flight) {
    _flights = _flights.where((f) => f.id != flight.id).toList();
    notifyListeners();
  }

  /// Flips tracking, and says which way it went — true if now tracking.
  bool toggle(Flight flight) {
    final bool tracking = !isTracking(flight);
    tracking ? track(flight) : untrack(flight);
    return tracking;
  }

  /// Back to the flights the app ships following. For tests.
  void reset() {
    _flights = seed();
    notifyListeners();
  }

  /// Two arrivals into Bali this evening: a friend in from Singapore, still
  /// in the air, and one in from Melbourne who has just landed.
  ///
  /// Picked off the day's timetable by where each flight is at
  /// [MockData.now] rather than named by id, so the inbox's "Now boarding"
  /// and "Landed" alerts are about flights that really are boarding and
  /// landed on the status screen they open.
  static List<Flight> seed() {
    final DateTime today = DateTime(
      MockData.now.year,
      MockData.now.month,
      MockData.now.day,
    );
    final List<Flight> fromSingapore = [
      ...FlightBoard.byRoute(
        MockData.sin,
        MockData.dps,
        today.subtract(const Duration(days: 1)),
      ),
      ...FlightBoard.byRoute(MockData.sin, MockData.dps, today),
    ];
    final List<Flight> fromMelbourne = [
      ...FlightBoard.byRoute(
        MockData.mel,
        MockData.dps,
        today.subtract(const Duration(days: 1)),
      ),
      ...FlightBoard.byRoute(MockData.mel, MockData.dps, today),
    ];

    // The one still in the air, furthest along.
    Flight? flying;
    for (final Flight flight in fromSingapore) {
      if (FlightBoard.statusOf(flight).phase == FlightPhase.inAir) {
        flying = flight;
      }
    }
    // The one down most recently.
    Flight? landed;
    for (final Flight flight in fromMelbourne) {
      if (FlightBoard.statusOf(flight).hasLanded) landed = flight;
    }
    return [?flying, ?landed];
  }
}
