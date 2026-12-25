import '../../core/utils/formatters.dart';
import '../../data/mock_data.dart';
import '../../data/trip_store.dart';
import '../../models/models.dart';
import '../flight_status/flight_board.dart';
import '../seat/seat_plan.dart';

export '../../models/fare_family.dart';

/// What a booking lets the traveller do once it is paid for — the rules the
/// cancel sheet quotes, the segment cards print and the check-in flow checks.
///
/// Kept apart from the widgets so every screen of the trip answers "how much
/// back if I cancel?" or "how much can I check in?" with the same number.

/// Where a booking stands, as the traveller would say it. Upcoming splits on
/// check-in; past and cancelled are decided against [MockData.now].
enum TripPhase {
  confirmed('Confirmed'),
  checkedIn('Checked in'),
  completed('Completed'),
  cancelled('Cancelled');

  const TripPhase(this.label);

  final String label;
}

/// Extra checked baggage bought after booking, per traveller and per flight —
/// the way airlines price it, so a return for two is four bags of it.
enum BaggageOption {
  kg15(15, 16),
  kg20(20, 22),
  kg30(30, 34);

  const BaggageOption(this.kg, this.price);

  final int kg;

  /// Per traveller, per flight.
  final double price;

  /// "+20 kg checked bag" — how it reads in the booking's extras.
  String get label => '+$kg kg checked bag';

  static BaggageOption? fromExtra(String extra) {
    for (final BaggageOption option in values) {
      if (option.label == extra) return option;
    }
    return null;
  }
}

/// Why a traveller's passport would stop them at the check-in desk.
enum DocumentIssue {
  none('Valid'),
  missing('Passport missing'),
  expiresTooSoon('Expires too soon');

  const DocumentIssue(this.label);

  final String label;
}

extension TripFacts on Booking {
  FareFamily get fare => FareFamily.of(fareName);

  TripPhase get phase {
    if (status == BookingStatus.cancelled) return TripPhase.cancelled;
    if (!arrivalOnClock.isAfter(MockData.now)) return TripPhase.completed;
    return status == BookingStatus.checkedIn
        ? TripPhase.checkedIn
        : TripPhase.confirmed;
  }

  bool get isUpcoming =>
      phase == TripPhase.confirmed || phase == TripPhase.checkedIn;

  /// Three flights or more, or two that do not come straight back.
  bool get isMultiCity => flights.length > 1 && !isReturn;

  /// Every airport once, in the order it is flown.
  List<Airport> get stops {
    final List<Airport> stops = [flights.first.from];
    for (final Flight flight in flights) {
      if (flight.from.code != stops.last.code) stops.add(flight.from);
      stops.add(flight.to);
    }
    return stops;
  }

  /// The first flight not yet landed — the one worth tracking. Null once the
  /// whole trip is flown.
  int? get nextFlightIndex {
    for (final (int i, Flight flight) in flights.indexed) {
      if (flight.arrivalOnClock.isAfter(MockData.now)) return i;
    }
    return null;
  }

  /// How many of the trip's flights have landed — what the progress rail on a
  /// multi-city card fills in.
  int get flightsFlown =>
      flights.where((f) => !f.arrivalOnClock.isAfter(MockData.now)).length;

  /// When online check-in opens, on the clock at the first airport — the
  /// time the trip page and the hero quote.
  DateTime get checkInOpensAt =>
      AppClock.shift(departure, -TripStore.checkInOpens);

  /// When it closes, on the same clock.
  DateTime get checkInClosesAt =>
      AppClock.shift(departure, -TripStore.checkInCloses);

  /// Online check-in has come and gone without the traveller using it.
  bool get checkInMissed =>
      status == BookingStatus.confirmed &&
      !MockData.now.isBefore(
        AppClock.shift(departureOnClock, -TripStore.checkInCloses),
      );

  /// One pass per traveller per flight.
  int get passCount => flights.length * travellers.length;

  /// "1 traveller" · "2 travellers"
  String get travellersLabel =>
      '${travellers.length} ${travellers.length == 1 ? 'traveller' : 'travellers'}';

  /// "Fri, 4 Sep" for one flight, "18 Sep – 22 Sep" for more.
  String get datesLabel => flights.length == 1
      ? dayLabel(departure)
      : '${Fmt.dayMonth(departure)} – ${Fmt.dayMonth(lastFlight.departure)}';

  /// "Denpasar to Jakarta", or every city of a longer trip.
  String get citiesLabel => isReturn
      ? '${firstFlight.from.city} to ${firstFlight.to.city} and back'
      : flights.length == 1
      ? firstFlight.cityRoute
      : stops.map((a) => a.city).join(' · ');

  /// The route for a line of running text — "DPS → CGK", "CGK → SIN,
  /// return". [Booking.routeLabel] marks a return with ⇄, which the brand
  /// face does not carry; headings draw that mark as an icon instead.
  String get routeText => isReturn
      ? '${firstFlight.from.code} → ${firstFlight.to.code}, return'
      : routeLabel;

  // ── What it cost ────────────────────────────────────────────────────────
  // The lines review & pay showed, read back off the booking, so the receipt
  // on the trip page adds up to the total paid line by line.

  /// Every flight's fare at the family bought, for everyone on it.
  double get fareSubtotal {
    final double? kept = fareTotal;
    if (kept != null) return kept;
    final double fares =
        flights.fold<double>(0, (sum, f) => sum + fare.priceFor(f, cabin)) *
        travellers.length;
    return fares > total ? total : fares;
  }

  /// Airport charges and tax.
  double get taxSubtotal => taxTotal;

  /// Seats chosen for a fee.
  double get seatSubtotal => seatTotal;

  /// Add-ons at checkout and baggage bought since — whatever the total holds
  /// beyond the fares, taxes and seats.
  double get extrasSubtotal =>
      total + discount - fareSubtotal - taxSubtotal - seatSubtotal;

  /// What cancelling now costs.
  double get cancellationFee =>
      fare.cancellationFee(travellers: travellers.length, paid: total);

  /// What comes back to the card on cancelling.
  double get refundAmount => total - cancellationFee;

  /// Checked baggage the fare itself carries, per traveller — what its card
  /// promised at checkout.
  int get includedBaggageKg => fare.checkedBagKg(cabin);

  /// The extra bag bought at checkout — "+1 checked bag (23kg max)".
  static const int extraBagKg = 23;

  /// Checked baggage bought on top of the fare, per traveller: the checkout
  /// extra, then anything added from the trip since.
  int get boughtBaggageKg =>
      (extras.contains(extraBaggageAddOn) ? extraBagKg : 0) +
      (addedBaggage?.kg ?? 0);

  /// The checkout add-on that buys a bag, by the name it is filed under.
  static const String extraBaggageAddOn = 'Extra Baggage';

  /// Checked baggage each traveller has, fare and add-ons together.
  int get checkedBaggageKg => includedBaggageKg + boughtBaggageKg;

  /// "20 kg" · "Cabin bag only"
  String get baggageLabel =>
      checkedBaggageKg == 0 ? 'Cabin bag only' : '$checkedBaggageKg kg';

  /// Baggage bought after booking, if any.
  BaggageOption? get addedBaggage {
    for (final String extra in extras) {
      final BaggageOption? option = BaggageOption.fromExtra(extra);
      if (option != null) return option;
    }
    return null;
  }

  /// What [option] costs on this booking — every traveller on every flight,
  /// less whatever was already paid for a smaller bag.
  double baggagePrice(BaggageOption option) {
    final double already = addedBaggage?.price ?? 0;
    return (option.price - already) * travellers.length * flights.length;
  }

  /// The booking with [option] bought: the old bag swapped out of the extras,
  /// and the difference added to the total.
  Booking withBaggage(BaggageOption option) => copyWith(
    extras: [
      for (final String extra in extras)
        if (BaggageOption.fromExtra(extra) == null) extra,
      option.label,
    ],
    total: total + baggagePrice(option),
  );

  /// The booking with one traveller moved to [seat] on one flight.
  Booking withSeat(int flight, int traveller, String seat) => copyWith(
    seats: [
      for (final (int f, List<String> row) in seats.indexed)
        f == flight
            ? [
                for (final (int t, String current) in row.indexed)
                  t == traveller ? seat : current,
              ]
            : row,
    ],
  );

  /// Any flight touches an airport outside Indonesia.
  bool get isInternational =>
      flights.any((f) => !f.from.isDomestic || !f.to.isDomestic);

  /// How long a passport has to last: six months past the trip abroad, or
  /// just the trip itself at home.
  DateTime get passportNeededUntil =>
      isInternational ? arrival.add(const Duration(days: 183)) : arrival;

  DocumentIssue documentIssue(Traveller traveller) {
    if (!traveller.hasPassport) return DocumentIssue.missing;
    return traveller.passportExpiry!.isBefore(passportNeededUntil)
        ? DocumentIssue.expiresTooSoon
        : DocumentIssue.none;
  }

  /// Seats already sold on one flight, not counting this booking's own —
  /// the same cabin [SeatPlan] drew when the seats were chosen, so a seat
  /// shown free at checkout is not shown sold on the trip, or the other way
  /// round.
  Set<String> takenSeats(int flight) =>
      SeatPlan(flights[flight]).taken.difference(seats[flight].toSet());

  /// Rows on the seat plan — the standard cabin, or deeper if a seat on the
  /// booking sits further back.
  int get seatRows {
    int rows = MockData.cabinRows;
    for (final List<String> row in seats) {
      for (final String seat in row) {
        final int? n = int.tryParse(seat.substring(0, seat.length - 1));
        if (n != null && n > rows) rows = n;
      }
    }
    return rows;
  }
}

/// A booked flight as it stands today: the gate it leaves from and when
/// boarding starts, read off the same status board the Status tab and the
/// inbox use — so a gate change or a late running reaches the boarding pass,
/// the trip page and the alert at once, instead of the pass still printing
/// what the timetable said.
extension FlightOnTheDay on Flight {
  /// "A9" — or the gate it moved to.
  String get liveGate => FlightBoard.statusOf(this).gate;

  /// Boarding, on the clock at the departure airport — later than
  /// [Flight.boarding] when the flight is running late.
  DateTime get liveBoarding => FlightBoard.statusOf(this).boardingStarts;
}

/// "Fri, 4 Sep"
String dayLabel(DateTime d) => '${Fmt.weekday(d)}, ${Fmt.dayMonth(d)}';

/// A wait read the way a departures board would: "35m", "10h 35m", "2d 4h",
/// "9 days". Rounded up to the minute, so a flight is never "0m" away while
/// it is still on the stand.
String countdownLabel(Duration remaining) {
  final int minutes = (remaining.inSeconds + 59) ~/ 60;
  if (minutes <= 0) return 'now';
  if (minutes < 60) return '${minutes}m';
  final int hours = minutes ~/ 60;
  if (hours < 24) return '${hours}h ${minutes % 60}m';
  final int days = hours ~/ 24;
  if (days < 3) return '${days}d ${hours % 24}h';
  return '$days days';
}

/// Which travellers on a booking actually checked in, for a booking whose
/// status says it is. [TripStore] keeps one status per booking; the check-in
/// flow lets a traveller leave someone out, and this is where that choice is
/// remembered — so their pass is not handed out.
///
/// A checked-in booking with nothing recorded checked in everyone.
class CheckInLedger {
  CheckInLedger._();

  static final Map<String, List<int>> _checkedIn = {};

  static void record(String reference, Iterable<int> travellers) =>
      _checkedIn[reference] = [...travellers]..sort();

  /// Indices into [Booking.travellers], in order. Empty until check-in.
  static List<int> travellersFor(Booking booking) {
    if (booking.status != BookingStatus.checkedIn) return const [];
    return _checkedIn[booking.reference] ??
        List<int>.generate(booking.travellers.length, (i) => i);
  }

  /// One pass per checked-in traveller per flight, flight by flight.
  static List<(int, int)> passesFor(Booking booking) => [
    for (int f = 0; f < booking.flights.length; f++)
      for (final int t in travellersFor(booking)) (f, t),
  ];

  /// Forget everything. For tests.
  static void clear() => _checkedIn.clear();
}
