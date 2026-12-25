import 'package:flutter/widgets.dart';

import 'fare_family.dart';

export 'fare_family.dart';

// ── Time ────────────────────────────────────────────────────────────────────

/// The clock the app reads: the traveller's phone, at home in Bali.
///
/// A flight's [Flight.departure] and [Flight.arrival] are wall-clock times at
/// each end — what a ticket prints, so Denpasar 6:05 AM to Jakarta 7:00 AM is
/// a 1h 55m flight, Jakarta being an hour behind. Anything that compares a
/// flight with `MockData.now` — upcoming or flown, a countdown, a check-in
/// window, where an aircraft is — compares the same moment read on this one
/// clock instead: [Flight.departureOnClock], [Flight.arrivalOnClock].
abstract final class AppClock {
  /// Central Indonesian time, WITA.
  static const Duration utcOffset = Duration(hours: 8);

  /// [local], a wall-clock time at [airport], read on the app's clock.
  static DateTime fromLocal(DateTime local, Airport airport) =>
      shift(local, utcOffset - airport.utcOffsetAt(local));

  /// [clock], a moment on the app's clock, as the wall clock at [airport]
  /// reads it.
  static DateTime toLocal(DateTime clock, Airport airport) =>
      shift(clock, airport.utcOffsetAt(clock) - utcOffset);

  /// [wall] moved on by [by], counted on the wall clock itself.
  ///
  /// Every time in the mock is a wall-clock reading with no zone of its own,
  /// so the sum is done in UTC, where no daylight-saving change on the
  /// machine running the app can slip an hour into it.
  static DateTime shift(DateTime wall, Duration by) {
    final DateTime moved = DateTime.utc(
      wall.year,
      wall.month,
      wall.day,
      wall.hour,
      wall.minute,
      wall.second,
    ).add(by);
    return DateTime(
      moved.year,
      moved.month,
      moved.day,
      moved.hour,
      moved.minute,
      moved.second,
    );
  }

  /// The time from [from] to [to], two readings of the same wall clock.
  static Duration between(DateTime from, DateTime to) =>
      DateTime.utc(
        to.year,
        to.month,
        to.day,
        to.hour,
        to.minute,
        to.second,
      ).difference(
        DateTime.utc(
          from.year,
          from.month,
          from.day,
          from.hour,
          from.minute,
          from.second,
        ),
      );
}

/// When an airport's clocks go forward an hour, by the rule its country
/// keeps. Worked to the day — the 2 AM changeover is finer than a schedule
/// needs.
enum DaylightSaving {
  none,

  /// The last Sunday of March to the last Sunday of October.
  europe,

  /// The second Sunday of March to the first Sunday of November.
  northAmerica,

  /// The first Sunday of October to the first Sunday of April — the southern
  /// summer, across the turn of the year.
  southernAustralia;

  bool inForceOn(DateTime day) {
    final DateTime date = DateTime(day.year, day.month, day.day);
    final int y = day.year;
    return switch (this) {
      DaylightSaving.none => false,
      DaylightSaving.europe =>
        !date.isBefore(_lastSunday(y, 3)) && date.isBefore(_lastSunday(y, 10)),
      DaylightSaving.northAmerica =>
        !date.isBefore(_sunday(y, 3, 2)) && date.isBefore(_sunday(y, 11, 1)),
      DaylightSaving.southernAustralia =>
        !date.isBefore(_sunday(y, 10, 1)) || date.isBefore(_sunday(y, 4, 1)),
    };
  }

  /// The [nth] Sunday of [month].
  static DateTime _sunday(int year, int month, int nth) {
    final DateTime first = DateTime(year, month);
    return DateTime(year, month, 1 + (7 - first.weekday) % 7 + 7 * (nth - 1));
  }

  static DateTime _lastSunday(int year, int month) {
    final DateTime last = DateTime(year, month + 1, 0);
    return DateTime(year, month, last.day - last.weekday % 7);
  }
}

/// Where an airport sits, for grouping the worldwide picker. Indonesia is the
/// home market, so it leads the list as a region of its own.
enum WorldRegion {
  indonesia('Indonesia'),
  asia('Asia'),
  middleEast('Middle East'),
  europe('Europe'),
  americas('Americas'),
  oceania('Oceania');

  const WorldRegion(this.label);

  final String label;
}

@immutable
class Airport {
  const Airport({
    required this.name,
    required this.fullName,
    required this.city,
    required this.code,
    required this.country,
    required this.region,
    required this.lat,
    required this.lng,
    required this.utcOffset,
    this.dst = DaylightSaving.none,
    this.terminals = 2,
    this.distanceKm = 0,
  });

  /// "Ngurah Rai"
  final String name;

  /// "Bandar Udara Internasional Ngurah Rai"
  final String fullName;

  /// "Denpasar"
  final String city;

  /// "DPS"
  final String code;

  /// "Indonesia"
  final String country;

  final WorldRegion region;

  /// Degrees north and east — what an international hop's block time is
  /// measured off.
  final double lat;
  final double lng;

  /// The local clock's offset from UTC outside daylight saving — Denpasar is
  /// eight hours ahead, Jakarta seven.
  final Duration utcOffset;

  /// Whether, and by which rule, the clocks go forward in summer.
  final DaylightSaving dst;

  final int terminals;

  /// How far the airport is from the city it serves, for the ones near
  /// enough to drive to. Zero for the rest.
  final double distanceKm;

  bool get isDomestic => region == WorldRegion.indonesia;

  /// The offset in force at [local], a wall-clock time here — London is an
  /// hour ahead of its winter self in September.
  Duration utcOffsetAt(DateTime local) =>
      dst.inForceOn(local) ? utcOffset + const Duration(hours: 1) : utcOffset;

  /// "UTC+8", "UTC+5:30", "UTC−4" on [day].
  String utcLabelOn(DateTime day) {
    final int minutes = utcOffsetAt(day).inMinutes;
    final String sign = minutes < 0 ? '−' : '+';
    final int h = minutes.abs() ~/ 60;
    final int m = minutes.abs() % 60;
    return 'UTC$sign$h${m == 0 ? '' : ':${m.toString().padLeft(2, '0')}'}';
  }
}

enum CabinClass { economy, business, first }

extension CabinClassX on CabinClass {
  String get label => switch (this) {
    CabinClass.economy => 'Economy',
    CabinClass.business => 'Business',
    CabinClass.first => 'First Class',
  };

  String get short => switch (this) {
    CabinClass.economy => 'ECO',
    CabinClass.business => 'BUS',
    CabinClass.first => 'FST',
  };
}

@immutable
class Flight {
  const Flight({
    required this.id,
    required this.code,
    required this.airline,
    required this.aircraft,
    required this.from,
    required this.to,
    required this.departure,
    required this.arrival,
    required this.fares,
    required this.seatsLeft,
    this.gate = 'D4',
    this.terminal = '3',
    this.arrivalTerminal = '1',
    this.cabins = const [1, 2, 3],
    this.highlight,
  });

  final String id;

  /// "GA 402"
  final String code;

  /// "Garuda Indonesia"
  final String airline;

  /// "Boeing 737-800"
  final String aircraft;
  final Airport from;
  final Airport to;

  /// Push-back, on the clock at [from] — what the ticket prints.
  final DateTime departure;

  /// On-blocks, on the clock at [to]. Earlier than [departure] by the clock
  /// on a short hop west across a time-zone line, and still a later moment.
  final DateTime arrival;
  final Map<CabinClass, double> fares;
  final Map<CabinClass, int> seatsLeft;
  final String gate;

  /// Where it leaves from at [from].
  final String terminal;

  /// Where it comes in at [to].
  final String arrivalTerminal;
  final List<int> cabins;

  /// "Cheapest", "Fastest", "Direct" …
  final String? highlight;

  /// [departure] read on the app's clock — for comparing with `MockData.now`.
  DateTime get departureOnClock => AppClock.fromLocal(departure, from);

  /// [arrival] read on the app's clock.
  DateTime get arrivalOnClock => AppClock.fromLocal(arrival, to);

  /// Time in the air, gate to gate — the two ends' clocks put on one.
  Duration get duration => AppClock.between(departureOnClock, arrivalOnClock);

  /// Calendar days between leaving and landing, each by its own clock: the
  /// "+1" on an overnight flight.
  int get dayChange => AppClock.between(
    DateTime(departure.year, departure.month, departure.day),
    DateTime(arrival.year, arrival.month, arrival.day),
  ).inDays;

  /// When boarding starts, on the clock at [from]. Thirty-five minutes ahead
  /// of push-back, which is what a boarding pass prints and what the
  /// traveller actually plans around.
  DateTime get boarding =>
      AppClock.shift(departure, -const Duration(minutes: 35));

  /// The fee per traveller for the airport and the government — more across
  /// a border than within one.
  double get taxPerTraveller => from.isDomestic && to.isDomestic ? 9 : 26;

  /// "DPS–CGK"
  String get route => '${from.code}–${to.code}';

  /// "Denpasar to Jakarta"
  String get cityRoute => '${from.city} to ${to.city}';

  double fareFor(CabinClass cabin) => fares[cabin] ?? fares.values.first;

  int seatsFor(CabinClass cabin) => seatsLeft[cabin] ?? 0;

  /// Cabins this flight actually sells.
  List<CabinClass> get availableCabins => fares.keys.toList();

  /// The same flight, called out in a listing.
  Flight withHighlight(String label) => Flight(
    id: id,
    code: code,
    airline: airline,
    aircraft: aircraft,
    from: from,
    to: to,
    departure: departure,
    arrival: arrival,
    fares: fares,
    seatsLeft: seatsLeft,
    gate: gate,
    terminal: terminal,
    arrivalTerminal: arrivalTerminal,
    cabins: cabins,
    highlight: label,
  );
}

enum SeatStatus { available, taken }

@immutable
class CabinSeat {
  const CabinSeat({
    required this.row,
    required this.letter,
    required this.status,
    this.extraLegroom = false,
  });

  final int row;

  /// A · B · C · D
  final String letter;
  final SeatStatus status;
  final bool extraLegroom;

  /// "12A"
  String get label => '$row$letter';

  bool get isWindow => letter == 'A' || letter == 'D';
  bool get isAisle => letter == 'B' || letter == 'C';
}

@immutable
class Ticket {
  const Ticket({
    required this.flight,
    required this.passenger,
    required this.reference,
    required this.seat,
    required this.cabin,
    required this.total,
    this.extras = const [],
  });

  final Flight flight;
  final String passenger;

  /// "GA-7X4K2Q"
  final String reference;

  /// "12A"
  final String seat;
  final CabinClass cabin;
  final double total;
  final List<String> extras;
}

@immutable
class AddOn {
  const AddOn({
    required this.title,
    required this.subtitle,
    required this.price,
    required this.icon,
  });

  final String title;
  final String subtitle;
  final double price;
  final IconData icon;
}

enum TripType {
  oneWay('One way'),
  roundTrip('Round trip'),
  multiCity('Multi-city');

  const TripType(this.label);

  final String label;
}

/// One flight of a multi-city trip.
@immutable
class TripLeg {
  const TripLeg({required this.from, required this.to, required this.date});

  final Airport from;
  final Airport to;
  final DateTime date;

  /// "DPS–SIN"
  String get route => '${from.code}–${to.code}';

  TripLeg copyWith({Airport? from, Airport? to, DateTime? date}) => TripLeg(
    from: from ?? this.from,
    to: to ?? this.to,
    date: date ?? this.date,
  );
}

/// One saved search on the home screen.
@immutable
class TripQuery {
  const TripQuery({
    required this.from,
    required this.to,
    required this.date,
    this.returnDate,
    this.passengers = 1,
    this.cabin = CabinClass.economy,
    this.legs = const [],
  });

  final Airport from;
  final Airport to;
  final DateTime date;
  final DateTime? returnDate;
  final int passengers;
  final CabinClass cabin;

  /// Every flight of a multi-city trip, in order. Empty for one way and round
  /// trip, which [from], [to] and [returnDate] describe on their own.
  final List<TripLeg> legs;

  bool get isRoundTrip => returnDate != null;

  bool get isMultiCity => legs.length > 1;

  /// "DPS → SIN → NRT" — every stop once, in the order they are flown.
  String get itinerary {
    if (!isMultiCity) return '${from.code} → ${to.code}';
    final List<String> stops = [legs.first.from.code];
    for (final TripLeg leg in legs) {
      // A leg that does not start where the last one landed is an open jaw;
      // both ends are shown so the gap is not silently skipped.
      if (leg.from.code != stops.last) stops.add(leg.from.code);
      stops.add(leg.to.code);
    }
    return stops.join(' → ');
  }

  TripQuery copyWith({
    Airport? from,
    Airport? to,
    DateTime? date,
    DateTime? returnDate,
    bool clearReturn = false,
    int? passengers,
    CabinClass? cabin,
    List<TripLeg>? legs,
  }) => TripQuery(
    from: from ?? this.from,
    to: to ?? this.to,
    date: date ?? this.date,
    returnDate: clearReturn ? null : (returnDate ?? this.returnDate),
    passengers: passengers ?? this.passengers,
    cabin: cabin ?? this.cabin,
    legs: legs ?? this.legs,
  );
}

/// A place on the explore map — the origin, or somewhere the budget reaches.
@immutable
class GeoPlace {
  const GeoPlace({
    required this.city,
    required this.country,
    required this.code,
    required this.lat,
    required this.lng,
  });

  /// "Bangkok"
  final String city;

  /// "Thailand"
  final String country;

  /// "BKK"
  final String code;

  /// Degrees north, so the equator is 0 and Sydney is negative.
  final double lat;

  /// Degrees east.
  final double lng;
}

/// Somewhere the budget explorer can send you, with the cheapest fare on the
/// route and who flies it.
@immutable
class Destination extends GeoPlace {
  const Destination({
    required super.city,
    required super.country,
    required super.code,
    required super.lat,
    required super.lng,
    required this.price,
    required this.airline,
    required this.duration,
    this.stops = 0,
  });

  /// The day's cheapest one-way economy fare on the route, in whole
  /// dollars — the fare the search quotes for the same flight.
  final int price;

  /// "Malaysia Airlines"
  final String airline;

  /// Block time out.
  final Duration duration;

  final int stops;

  /// "Direct" · "1 stop"
  String get stopLabel => switch (stops) {
    0 => 'Direct',
    1 => '1 stop',
    _ => '$stops stops',
  };

  bool affordableOn(double budget) => price <= budget;
}

// ── Travellers, cards and bookings ──────────────────────────────────────────

enum TravellerType {
  adult('Adult'),
  child('Child'),
  infant('Infant');

  const TravellerType(this.label);

  final String label;
}

/// Someone who flies — the account holder, or anyone they book for.
@immutable
class Traveller {
  const Traveller({
    required this.id,
    required this.firstName,
    required this.lastName,
    this.title = 'Mr',
    this.type = TravellerType.adult,
    this.dateOfBirth,
    this.nationality = 'Indonesia',
    this.passportNumber,
    this.passportExpiry,
    this.isAccountHolder = false,
  });

  final String id;

  /// "Mr" · "Ms" · "Mrs"
  final String title;

  /// "Arya"
  final String firstName;

  /// "Pratama Wijaya" — as printed on the passport.
  final String lastName;
  final TravellerType type;
  final DateTime? dateOfBirth;

  /// "Indonesia"
  final String nationality;

  /// "C4821937"
  final String? passportNumber;
  final DateTime? passportExpiry;

  /// The traveller is the person signed in.
  final bool isAccountHolder;

  /// "Arya Pratama Wijaya"
  String get fullName => '$firstName $lastName';

  /// "AP"
  String get initials =>
      '${firstName.isEmpty ? '' : firstName[0]}'
              '${lastName.isEmpty ? '' : lastName[0]}'
          .toUpperCase();

  bool get hasPassport => passportNumber != null && passportExpiry != null;

  Traveller copyWith({
    String? title,
    String? firstName,
    String? lastName,
    TravellerType? type,
    DateTime? dateOfBirth,
    String? nationality,
    String? passportNumber,
    DateTime? passportExpiry,
  }) => Traveller(
    id: id,
    title: title ?? this.title,
    firstName: firstName ?? this.firstName,
    lastName: lastName ?? this.lastName,
    type: type ?? this.type,
    dateOfBirth: dateOfBirth ?? this.dateOfBirth,
    nationality: nationality ?? this.nationality,
    passportNumber: passportNumber ?? this.passportNumber,
    passportExpiry: passportExpiry ?? this.passportExpiry,
    isAccountHolder: isAccountHolder,
  );
}

enum CardBrand {
  visa('Visa'),
  mastercard('Mastercard'),
  amex('Amex'),
  jcb('JCB');

  const CardBrand(this.label);

  final String label;
}

/// A saved card.
@immutable
class PaymentMethod {
  const PaymentMethod({
    required this.id,
    required this.brand,
    required this.last4,
    required this.holder,
    required this.expiry,
  });

  final String id;

  /// The card network, or null when it isn't one of the four the app draws a
  /// logo for (e.g. a Discover card synced from the user's saved cards). A
  /// null brand simply shows no network mark.
  final CardBrand? brand;

  /// "4242"
  final String last4;

  /// "Arya Pratama Wijaya"
  final String holder;

  /// "08/29"
  final String expiry;

  /// "Visa •••• 4242"
  String get label => '${brand?.label ?? 'Card'} •••• $last4';
}

enum SeatPreference {
  window('Window'),
  aisle('Aisle'),
  any('No preference');

  const SeatPreference(this.label);

  final String label;
}

enum MealPreference {
  standard('Standard'),
  vegetarian('Vegetarian'),
  halal('Halal'),
  glutenFree('Gluten free'),
  none('No meal');

  const MealPreference(this.label);

  final String label;
}

enum BookingStatus {
  confirmed('Confirmed'),
  checkedIn('Checked in'),
  cancelled('Cancelled');

  const BookingStatus(this.label);

  final String label;
}

/// One paid booking: every flight of the trip, everyone on it, and where each
/// of them sits on each flight.
@immutable
class Booking {
  const Booking({
    required this.reference,
    required this.flights,
    required this.travellers,
    required this.cabin,
    required this.seats,
    required this.total,
    required this.bookedAt,
    this.extras = const [],
    this.fareName = 'Classic',
    this.paymentLabel = 'Visa •••• 4242',
    this.status = BookingStatus.confirmed,
    this.fareTotal,
    this.taxTotal = 0,
    this.seatTotal = 0,
    this.discount = 0,
    this.miles,
  });

  /// "GA-7X4K2Q" — the PNR, one for the whole trip.
  final String reference;

  /// In the order they are flown: one for one way, two for a return, more
  /// for multi-city.
  final List<Flight> flights;

  final List<Traveller> travellers;
  final CabinClass cabin;

  /// `seats[flight][traveller]` — "12A".
  final List<List<String>> seats;

  /// "Extra Baggage", "Flexible Ticket" …
  final List<String> extras;

  /// Everything paid, every traveller and flight together.
  final double total;

  /// "Lite" · "Classic" · "Flex"
  final String fareName;

  /// "Visa •••• 4242"
  final String paymentLabel;

  /// When it was paid for, on the app's clock.
  final DateTime bookedAt;
  final BookingStatus status;

  // What [total] was made of when it was paid — the lines review & pay
  // showed, kept so the trip's receipt adds up to the same figure.

  /// The fares at the fare family chosen, every traveller on every flight.
  /// Null on a booking that kept no breakdown, which reads its fares off the
  /// timetable instead.
  final double? fareTotal;

  /// Airport charges and government tax, every traveller on every flight.
  final double taxTotal;

  /// What choosing seats cost.
  final double seatTotal;

  /// Taken off by a promo code.
  final double discount;

  /// Skyward miles banked when it was paid. Bags bought afterwards earn
  /// nothing more. Null works it out from the fare and the total.
  final int? miles;

  Flight get firstFlight => flights.first;
  Flight get lastFlight => flights.last;

  /// Leaving, on the clock at the first airport.
  DateTime get departure => flights.first.departure;

  /// Landing, on the clock at the last.
  DateTime get arrival => flights.last.arrival;

  /// [departure] on the app's clock, for comparing with `MockData.now`.
  DateTime get departureOnClock => flights.first.departureOnClock;

  /// [arrival] on the app's clock.
  DateTime get arrivalOnClock => flights.last.arrivalOnClock;

  /// The miles this booking banked.
  int get milesEarned => miles ?? FareFamily.of(fareName).milesOn(total);

  /// Out and straight back again.
  bool get isReturn =>
      flights.length == 2 && flights.first.from.code == flights.last.to.code;

  /// "DPS → CGK", "CGK → SIN → CGK", "DPS → SIN → NRT" — every stop in the
  /// order it is flown. Arrows only: the brand typeface has → but no ⇄.
  String get routeLabel {
    final List<String> stops = [flights.first.from.code];
    for (final Flight flight in flights) {
      if (flight.from.code != stops.last) stops.add(flight.from.code);
      stops.add(flight.to.code);
    }
    return stops.join(' → ');
  }

  /// One traveller's pass for one flight of the trip.
  Ticket ticketFor(int flight, int traveller) => Ticket(
    flight: flights[flight],
    passenger: travellers[traveller].fullName,
    reference: reference,
    seat: seats[flight][traveller],
    cabin: cabin,
    total: _shareOf(flights[flight]),
    extras: extras,
  );

  /// What one pass on [flight] cost: that flight's own fare and taxes, and
  /// an even share of everything bought for the whole trip — so the passes
  /// of a booking add back up to [total], and a long leg is never priced
  /// below its own fare because a short one rode with it.
  double _shareOf(Flight flight) {
    final int passes = flights.length * travellers.length;
    final double? fares = fareTotal;
    if (fares == null) return total / passes;
    final double rest = total - fares - taxTotal;
    return FareFamily.of(fareName).priceFor(flight, cabin) +
        flight.taxPerTraveller +
        rest / passes;
  }

  Booking copyWith({
    BookingStatus? status,
    List<String>? extras,
    List<List<String>>? seats,
    double? total,
  }) => Booking(
    reference: reference,
    flights: flights,
    travellers: travellers,
    cabin: cabin,
    seats: seats ?? this.seats,
    total: total ?? this.total,
    bookedAt: bookedAt,
    extras: extras ?? this.extras,
    fareName: fareName,
    paymentLabel: paymentLabel,
    status: status ?? this.status,
    fareTotal: fareTotal,
    taxTotal: taxTotal,
    seatTotal: seatTotal,
    discount: discount,
    // Banked once, at payment: a bag bought later moves the total, not the
    // miles.
    miles: milesEarned,
  );
}

/// The signed-in traveller's own details.
@immutable
class UserProfile {
  const UserProfile({
    required this.firstName,
    required this.lastName,
    required this.email,
    required this.phone,
    required this.homeAirport,
    this.avatarUrl,
  });

  /// "Arya"
  final String firstName;

  /// "Pratama"
  final String lastName;
  final String email;

  /// "+62 812 3456 7890"
  final String phone;
  final Airport homeAirport;
  final String? avatarUrl;

  String get fullName => '$firstName $lastName';

  UserProfile copyWith({
    String? firstName,
    String? lastName,
    String? email,
    String? phone,
    Airport? homeAirport,
  }) => UserProfile(
    firstName: firstName ?? this.firstName,
    lastName: lastName ?? this.lastName,
    email: email ?? this.email,
    phone: phone ?? this.phone,
    homeAirport: homeAirport ?? this.homeAirport,
    avatarUrl: avatarUrl,
  );
}

/// What the traveller would like by default on every booking.
@immutable
class TravelPreferences {
  const TravelPreferences({
    this.seat = SeatPreference.window,
    this.meal = MealPreference.standard,
    this.cabin = CabinClass.economy,
    this.currency = 'USD',
    this.language = 'English',
  });

  final SeatPreference seat;
  final MealPreference meal;
  final CabinClass cabin;

  /// "USD"
  final String currency;

  /// "English"
  final String language;

  TravelPreferences copyWith({
    SeatPreference? seat,
    MealPreference? meal,
    CabinClass? cabin,
    String? currency,
    String? language,
  }) => TravelPreferences(
    seat: seat ?? this.seat,
    meal: meal ?? this.meal,
    cabin: cabin ?? this.cabin,
    currency: currency ?? this.currency,
    language: language ?? this.language,
  );
}

/// The kinds of message the app can send.
enum NotificationTopic {
  flightUpdates('Flight updates', 'Delays, gate changes and cancellations'),
  checkIn('Check-in reminders', 'When online check-in opens for a flight'),
  boarding('Boarding alerts', 'When your gate opens and boarding starts'),
  priceAlerts('Price alerts', 'When a route you watch drops in price'),
  offers('Offers & news', 'Sales, new routes and member deals');

  const NotificationTopic(this.label, this.description);

  final String label;
  final String description;
}
