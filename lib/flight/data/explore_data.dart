import '../models/models.dart';
import 'mock_data.dart';

/// Content for the budget explorer: everywhere abroad a one-way fare from the
/// traveller's home airport reaches, cheapest first.
///
/// Every figure is read off the same timetable the search sells — the fare
/// is the day's "Cheapest" departure, the airline the one flying it, the
/// time its block time — so tapping a destination opens a search that quotes
/// that very flight back at that very price.
///
/// The list is ordered by fare and the explorer relies on that — the map lights
/// destinations up in this order as the slider climbs, and the notches under
/// the track are laid out from it.
class ExploreData {
  ExploreData._();

  /// The airport every route starts from — home, as the account ships.
  static const Airport home = MockData.dps;

  /// The day the fares are quoted for, and the day the search opens on.
  static DateTime get day => MockData.travelDay;

  /// Where every route starts, as the map draws it.
  static final GeoPlace origin = GeoPlace(
    city: home.city,
    country: home.country,
    code: home.code,
    lat: home.lat,
    lng: home.lng,
  );

  /// The stretch of the world the map draws: the Gulf to the Pacific, Japan
  /// to Tasmania. Anywhere the app flies inside it is on the explorer.
  static bool _onMap(Airport a) =>
      a.lng >= 44 && a.lng <= 162 && a.lat >= -42 && a.lat <= 48;

  static final List<Destination> destinations = () {
    final List<Destination> places = [];
    for (final Airport airport in MockData.airports) {
      if (airport.isDomestic || !_onMap(airport)) continue;
      final List<Flight> flights = MockData.flightsOn(
        from: home,
        to: airport,
        day: day,
      );
      if (flights.isEmpty) continue;
      final Flight cheapest = flights.firstWhere(
        (f) => f.highlight == 'Cheapest',
      );
      places.add(
        Destination(
          city: airport.city,
          country: airport.country,
          code: airport.code,
          lat: airport.lat,
          lng: airport.lng,
          price: cheapest.fareFor(CabinClass.economy).round(),
          airline: cheapest.airline,
          duration: cheapest.duration,
        ),
      );
    }
    return places..sort((a, b) => a.price.compareTo(b.price));
  }();

  /// The step the slider snaps to, in dollars.
  static const double step = 10;

  /// The slider's low end: the first step that reaches the cheapest place,
  /// so it always opens on somewhere.
  static final double minBudget =
      (destinations.first.price / step).ceil() * step;

  /// The high end: the first step that reaches everywhere.
  static final double maxBudget =
      (destinations.last.price / step).ceil() * step;

  /// Where the explorer opens — the headline figure. About two thirds of the
  /// way up the list, so it opens on most of the map lit and some still to
  /// reach for.
  static final double openingBudget =
      (destinations[(destinations.length * 2) ~/ 3].price / 50).ceil() * 50.0;

  /// How many destinations a budget covers.
  static int reachedBy(double budget) =>
      destinations.where((d) => d.affordableOn(budget)).length;
}
