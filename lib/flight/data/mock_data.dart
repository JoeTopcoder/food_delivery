import 'dart:math';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../core/theme/app_icons.dart';
import '../models/models.dart';

/// Static content for the prototype. Swap this file for a repository when a
/// backend arrives — nothing in the UI reaches past these objects.
class MockData {
  MockData._();

  static const userName = 'Arya';
  static const userFullName = 'Arya Pratama';
  static const userLegalName = 'Arya Pratama Wijaya';
  static const userEmail = 'arya.pratama@mail.com';
  static const userAvatar = 'https://i.pravatar.cc/300?img=12';

  // ── Airports ──────────────────────────────────────────────────────────────
  static const dps = Airport(
    name: 'Ngurah Rai',
    fullName: 'Bandar Udara Internasional Ngurah Rai',
    city: 'Denpasar',
    code: 'DPS',
    country: 'Indonesia',
    region: WorldRegion.indonesia,
    lat: -8.7482,
    lng: 115.1675,
    utcOffset: Duration(hours: 8),
    terminals: 2,
    distanceKm: 4.6,
  );
  static const cgk = Airport(
    name: 'Soekarno-Hatta',
    fullName: 'Bandar Udara Internasional Soekarno-Hatta',
    city: 'Jakarta',
    code: 'CGK',
    country: 'Indonesia',
    region: WorldRegion.indonesia,
    lat: -6.1256,
    lng: 106.6559,
    utcOffset: Duration(hours: 7),
    terminals: 3,
    distanceKm: 21.8,
  );
  static const hlp = Airport(
    name: 'Halim Perdanakusuma',
    fullName: 'Bandar Udara Halim Perdanakusuma',
    city: 'Jakarta',
    code: 'HLP',
    country: 'Indonesia',
    region: WorldRegion.indonesia,
    lat: -6.2666,
    lng: 106.891,
    utcOffset: Duration(hours: 7),
    terminals: 1,
    distanceKm: 12.4,
  );
  static const bth = Airport(
    name: 'Hang Nadim',
    fullName: 'Bandar Udara Internasional Hang Nadim',
    city: 'Batam',
    code: 'BTH',
    country: 'Indonesia',
    region: WorldRegion.indonesia,
    lat: 1.121,
    lng: 104.119,
    utcOffset: Duration(hours: 7),
    terminals: 1,
    distanceKm: 18.2,
  );
  static const sub = Airport(
    name: 'Juanda',
    fullName: 'Bandar Udara Internasional Juanda',
    city: 'Surabaya',
    code: 'SUB',
    country: 'Indonesia',
    region: WorldRegion.indonesia,
    lat: -7.3798,
    lng: 112.787,
    utcOffset: Duration(hours: 7),
    terminals: 2,
    distanceKm: 14.9,
  );
  static const kno = Airport(
    name: 'Kualanamu',
    fullName: 'Bandar Udara Internasional Kualanamu',
    city: 'Medan',
    code: 'KNO',
    country: 'Indonesia',
    region: WorldRegion.indonesia,
    lat: 3.6422,
    lng: 98.8853,
    utcOffset: Duration(hours: 7),
    terminals: 1,
    distanceKm: 32.5,
  );
  static const upg = Airport(
    name: 'Sultan Hasanuddin',
    fullName: 'Bandar Udara Internasional Sultan Hasanuddin',
    city: 'Makassar',
    code: 'UPG',
    country: 'Indonesia',
    region: WorldRegion.indonesia,
    lat: -5.0617,
    lng: 119.554,
    utcOffset: Duration(hours: 8),
    terminals: 1,
    distanceKm: 16.7,
  );

  // Worldwide. Grouped by region in the picker, Indonesia first.
  static const sin = Airport(
    name: 'Changi',
    fullName: 'Singapore Changi Airport',
    city: 'Singapore',
    code: 'SIN',
    country: 'Singapore',
    region: WorldRegion.asia,
    lat: 1.3644,
    lng: 103.9915,
    utcOffset: Duration(hours: 8),
    terminals: 4,
  );
  static const kul = Airport(
    name: 'Kuala Lumpur Intl',
    fullName: 'Kuala Lumpur International Airport',
    city: 'Kuala Lumpur',
    code: 'KUL',
    country: 'Malaysia',
    region: WorldRegion.asia,
    lat: 2.7456,
    lng: 101.7099,
    utcOffset: Duration(hours: 8),
    terminals: 2,
  );
  static const bkk = Airport(
    name: 'Suvarnabhumi',
    fullName: 'Suvarnabhumi Airport',
    city: 'Bangkok',
    code: 'BKK',
    country: 'Thailand',
    region: WorldRegion.asia,
    lat: 13.69,
    lng: 100.7501,
    utcOffset: Duration(hours: 7),
    terminals: 1,
  );
  static const han = Airport(
    name: 'Noi Bai',
    fullName: 'Noi Bai International Airport',
    city: 'Hanoi',
    code: 'HAN',
    country: 'Vietnam',
    region: WorldRegion.asia,
    lat: 21.2187,
    lng: 105.8042,
    utcOffset: Duration(hours: 7),
    terminals: 2,
  );
  static const mnl = Airport(
    name: 'Ninoy Aquino',
    fullName: 'Ninoy Aquino International Airport',
    city: 'Manila',
    code: 'MNL',
    country: 'Philippines',
    region: WorldRegion.asia,
    lat: 14.5086,
    lng: 121.0198,
    utcOffset: Duration(hours: 8),
    terminals: 3,
  );
  static const hkg = Airport(
    name: 'Hong Kong Intl',
    fullName: 'Hong Kong International Airport',
    city: 'Hong Kong',
    code: 'HKG',
    country: 'China',
    region: WorldRegion.asia,
    lat: 22.308,
    lng: 113.9185,
    utcOffset: Duration(hours: 8),
    terminals: 2,
  );
  static const icn = Airport(
    name: 'Incheon',
    fullName: 'Incheon International Airport',
    city: 'Seoul',
    code: 'ICN',
    country: 'South Korea',
    region: WorldRegion.asia,
    lat: 37.4602,
    lng: 126.4407,
    utcOffset: Duration(hours: 9),
    terminals: 2,
  );
  static const nrt = Airport(
    name: 'Narita',
    fullName: 'Narita International Airport',
    city: 'Tokyo',
    code: 'NRT',
    country: 'Japan',
    region: WorldRegion.asia,
    lat: 35.772,
    lng: 140.3929,
    utcOffset: Duration(hours: 9),
    terminals: 3,
  );
  static const del = Airport(
    name: 'Indira Gandhi',
    fullName: 'Indira Gandhi International Airport',
    city: 'Delhi',
    code: 'DEL',
    country: 'India',
    region: WorldRegion.asia,
    lat: 28.5562,
    lng: 77.1,
    utcOffset: Duration(hours: 5, minutes: 30),
    terminals: 3,
  );
  static const dxb = Airport(
    name: 'Dubai Intl',
    fullName: 'Dubai International Airport',
    city: 'Dubai',
    code: 'DXB',
    country: 'UAE',
    region: WorldRegion.middleEast,
    lat: 25.2532,
    lng: 55.3657,
    utcOffset: Duration(hours: 4),
    terminals: 3,
  );
  static const doh = Airport(
    name: 'Hamad',
    fullName: 'Hamad International Airport',
    city: 'Doha',
    code: 'DOH',
    country: 'Qatar',
    region: WorldRegion.middleEast,
    lat: 25.2731,
    lng: 51.6081,
    utcOffset: Duration(hours: 3),
    terminals: 1,
  );
  static const ist = Airport(
    name: 'Istanbul',
    fullName: 'Istanbul Airport',
    city: 'Istanbul',
    code: 'IST',
    country: 'Türkiye',
    region: WorldRegion.europe,
    lat: 41.2753,
    lng: 28.7519,
    utcOffset: Duration(hours: 3),
    terminals: 1,
  );
  static const lhr = Airport(
    name: 'Heathrow',
    fullName: 'London Heathrow Airport',
    city: 'London',
    code: 'LHR',
    country: 'United Kingdom',
    region: WorldRegion.europe,
    lat: 51.47,
    lng: -0.4543,
    utcOffset: Duration.zero,
    dst: DaylightSaving.europe,
    terminals: 4,
  );
  static const cdg = Airport(
    name: 'Charles de Gaulle',
    fullName: 'Paris Charles de Gaulle Airport',
    city: 'Paris',
    code: 'CDG',
    country: 'France',
    region: WorldRegion.europe,
    lat: 49.0097,
    lng: 2.5479,
    utcOffset: Duration(hours: 1),
    dst: DaylightSaving.europe,
    terminals: 3,
  );
  static const ams = Airport(
    name: 'Schiphol',
    fullName: 'Amsterdam Airport Schiphol',
    city: 'Amsterdam',
    code: 'AMS',
    country: 'Netherlands',
    region: WorldRegion.europe,
    lat: 52.3105,
    lng: 4.7683,
    utcOffset: Duration(hours: 1),
    dst: DaylightSaving.europe,
    terminals: 1,
  );
  static const jfk = Airport(
    name: 'John F. Kennedy',
    fullName: 'John F. Kennedy International Airport',
    city: 'New York',
    code: 'JFK',
    country: 'United States',
    region: WorldRegion.americas,
    lat: 40.6413,
    lng: -73.7781,
    utcOffset: Duration(hours: -5),
    dst: DaylightSaving.northAmerica,
    terminals: 5,
  );
  static const lax = Airport(
    name: 'Los Angeles Intl',
    fullName: 'Los Angeles International Airport',
    city: 'Los Angeles',
    code: 'LAX',
    country: 'United States',
    region: WorldRegion.americas,
    lat: 33.9416,
    lng: -118.4085,
    utcOffset: Duration(hours: -8),
    dst: DaylightSaving.northAmerica,
    terminals: 9,
  );
  static const syd = Airport(
    name: 'Kingsford Smith',
    fullName: 'Sydney Kingsford Smith Airport',
    city: 'Sydney',
    code: 'SYD',
    country: 'Australia',
    region: WorldRegion.oceania,
    lat: -33.9399,
    lng: 151.1753,
    utcOffset: Duration(hours: 10),
    dst: DaylightSaving.southernAustralia,
    terminals: 3,
  );
  static const mel = Airport(
    name: 'Tullamarine',
    fullName: 'Melbourne Airport',
    city: 'Melbourne',
    code: 'MEL',
    country: 'Australia',
    region: WorldRegion.oceania,
    lat: -37.669,
    lng: 144.841,
    utcOffset: Duration(hours: 10),
    dst: DaylightSaving.southernAustralia,
    terminals: 4,
  );

  /// The home network, nearest first in the picker.
  static const List<Airport> domesticAirports = [
    dps,
    cgk,
    hlp,
    bth,
    sub,
    kno,
    upg,
  ];

  /// Every airport the app sells to, Indonesia first and then the world by
  /// region.
  static const List<Airport> airports = [
    ...domesticAirports,
    sin,
    kul,
    bkk,
    han,
    mnl,
    hkg,
    icn,
    nrt,
    del,
    dxb,
    doh,
    ist,
    lhr,
    cdg,
    ams,
    jfk,
    lax,
    syd,
    mel,
  ];

  /// The airport behind a code, if the app flies there.
  static Airport? airportFor(String code) {
    for (final Airport airport in airports) {
      if (airport.code == code) return airport;
    }
    return null;
  }

  /// The reference travel day used across the mock.
  static final DateTime travelDay = DateTime(2026, 9, 4);

  /// The moment the app believes it is: Thursday evening in Bali, on the
  /// clock of the traveller's phone ([AppClock]). The whole mock calendar
  /// hangs off it — the evening before the first trip, so that flight is
  /// already open for online check-in while the rest are days out. Business
  /// logic reads this, never `DateTime.now()`.
  static final DateTime now = DateTime(2026, 9, 3, 19, 30);

  // ── Carriers ──────────────────────────────────────────────────────────────

  /// Every airline the app sells, with where it flies from and what it puts
  /// on a route.
  ///
  /// A route is flown by the airlines based at either end — Garuda and the
  /// Indonesian carriers out of Indonesia, Singapore Airlines and Scoot out
  /// of Changi, Qantas and Jetstar out of Australia — so nobody sees Turkish
  /// Airlines selling Jakarta to Singapore. Low-cost carriers stay inside
  /// their range and sell economy only; first class is only ever on the long
  /// hauls of the airlines that fit it.
  static const List<Carrier> carriers = [
    // Indonesia.
    Carrier(
      'GA',
      'Garuda Indonesia',
      hubs: <String>{},
      homeIndonesia: true,
      regional: 'Boeing 737-800',
      longHaul: 'Airbus A330-900neo',
      range: 12500,
    ),
    Carrier(
      'ID',
      'Batik Air',
      hubs: <String>{},
      homeIndonesia: true,
      regional: 'Airbus A320',
      range: 4000,
    ),
    Carrier(
      'JT',
      'Lion Air',
      hubs: <String>{},
      homeIndonesia: true,
      regional: 'Boeing 737-900ER',
      range: 0,
    ),
    Carrier(
      'QG',
      'Citilink',
      hubs: <String>{},
      homeIndonesia: true,
      regional: 'Airbus A320neo',
      range: 0,
      lowCost: true,
    ),
    Carrier(
      'QZ',
      'Indonesia AirAsia',
      hubs: <String>{},
      homeIndonesia: true,
      regional: 'Airbus A320',
      range: 4000,
      lowCost: true,
    ),
    Carrier(
      'IU',
      'Super Air Jet',
      hubs: <String>{},
      homeIndonesia: true,
      regional: 'Airbus A320',
      range: 0,
      lowCost: true,
    ),
    // Asia.
    Carrier(
      'SQ',
      'Singapore Airlines',
      hubs: {'SIN'},
      regional: 'Boeing 787-10',
      longHaul: 'Airbus A380-800',
      first: true,
      range: 16000,
    ),
    Carrier(
      'TR',
      'Scoot',
      hubs: {'SIN'},
      regional: 'Airbus A320neo',
      longHaul: 'Boeing 787-9',
      range: 10500,
      lowCost: true,
    ),
    Carrier(
      'MH',
      'Malaysia Airlines',
      hubs: {'KUL'},
      regional: 'Boeing 737-8',
      longHaul: 'Airbus A350-900',
    ),
    Carrier(
      'AK',
      'AirAsia',
      hubs: {'KUL'},
      regional: 'Airbus A320neo',
      range: 4000,
      lowCost: true,
    ),
    Carrier(
      'TG',
      'Thai Airways',
      hubs: {'BKK'},
      regional: 'Airbus A320',
      longHaul: 'Airbus A350-900',
    ),
    Carrier(
      'VN',
      'Vietnam Airlines',
      hubs: {'HAN'},
      regional: 'Airbus A321',
      longHaul: 'Boeing 787-9',
    ),
    Carrier(
      'PR',
      'Philippine Airlines',
      hubs: {'MNL'},
      regional: 'Airbus A321neo',
      longHaul: 'Airbus A350-900',
    ),
    Carrier(
      'CX',
      'Cathay Pacific',
      hubs: {'HKG'},
      regional: 'Airbus A330-300',
      longHaul: 'Boeing 777-300ER',
      first: true,
    ),
    Carrier(
      'KE',
      'Korean Air',
      hubs: {'ICN'},
      regional: 'Airbus A330-300',
      longHaul: 'Boeing 777-300ER',
      first: true,
    ),
    Carrier(
      'NH',
      'ANA',
      hubs: {'NRT'},
      regional: 'Boeing 737-800',
      longHaul: 'Boeing 787-9',
    ),
    Carrier(
      'JL',
      'Japan Airlines',
      hubs: {'NRT'},
      regional: 'Boeing 737-800',
      longHaul: 'Boeing 787-9',
    ),
    Carrier(
      'AI',
      'Air India',
      hubs: {'DEL'},
      regional: 'Airbus A320neo',
      longHaul: 'Boeing 787-8',
    ),
    // The Gulf and Europe.
    Carrier(
      'EK',
      'Emirates',
      hubs: {'DXB'},
      regional: 'Boeing 777-300ER',
      longHaul: 'Airbus A380-800',
      first: true,
    ),
    Carrier(
      'QR',
      'Qatar Airways',
      hubs: {'DOH'},
      regional: 'Airbus A350-1000',
      longHaul: 'Airbus A350-1000',
    ),
    Carrier(
      'TK',
      'Turkish Airlines',
      hubs: {'IST'},
      regional: 'Airbus A321neo',
      longHaul: 'Airbus A350-900',
    ),
    Carrier(
      'BA',
      'British Airways',
      hubs: {'LHR'},
      regional: 'Airbus A320neo',
      longHaul: 'Boeing 777-300ER',
      first: true,
    ),
    Carrier(
      'AF',
      'Air France',
      hubs: {'CDG'},
      regional: 'Airbus A320',
      longHaul: 'Boeing 777-300ER',
      first: true,
    ),
    Carrier(
      'KL',
      'KLM',
      hubs: {'AMS'},
      regional: 'Boeing 737-800',
      longHaul: 'Boeing 787-10',
    ),
    // The Americas and Oceania.
    Carrier(
      'DL',
      'Delta Air Lines',
      hubs: {'JFK', 'LAX'},
      regional: 'Airbus A321neo',
      longHaul: 'Airbus A350-900',
      range: 17000,
    ),
    Carrier(
      'QF',
      'Qantas',
      hubs: {'SYD', 'MEL'},
      regional: 'Boeing 737-800',
      longHaul: 'Boeing 787-9',
    ),
    Carrier(
      'JQ',
      'Jetstar',
      hubs: {'SYD', 'MEL'},
      regional: 'Airbus A320',
      longHaul: 'Boeing 787-8',
      range: 9000,
      lowCost: true,
      longHaulBusiness: true,
    ),
  ];

  /// The airline behind a flight number's two letters.
  static Carrier? carrierFor(String code) {
    for (final Carrier carrier in carriers) {
      if (carrier.code == code) return carrier;
    }
    return null;
  }

  /// The airlines that fly [from] to [to], in the order they leave across
  /// the day.
  ///
  /// Two airports serving one city have nothing between them: nobody flies
  /// Soekarno-Hatta to Halim.
  static List<Carrier> carriersOn(Airport from, Airport to) {
    if (from.code == to.code || from.city == to.city) return const [];
    final double km = greatCircleKm(from, to);
    final bool domestic = from.isDomestic && to.isDomestic;

    bool touches(Carrier c) =>
        (c.homeIndonesia && (from.isDomestic || to.isDomestic)) ||
        c.hubs.contains(from.code) ||
        c.hubs.contains(to.code);

    List<Carrier> flying = domestic
        ? [
            for (final c in carriers)
              if (c.homeIndonesia) c,
          ]
        : [
            for (final c in carriers)
              if (touches(c) && km <= c.range) c,
          ];

    // A hop too long for anyone based at either end is still sold — by the
    // longest-legged airline that is.
    if (flying.isEmpty) {
      final List<Carrier> based = [
        for (final c in carriers)
          if (touches(c) && c.longHaul != null) c,
      ]..sort((a, b) => b.range.compareTo(a.range));
      flying = based.take(1).toList();
    }

    // Each its own slot in the day, stable from one day to the next and
    // different in each direction.
    final String key = '${from.code}${to.code}';
    return flying..sort(
      (a, b) => _hash('$key${a.code}').compareTo(_hash('$key${b.code}')),
    );
  }

  // ── Schedules ─────────────────────────────────────────────────────────────

  /// One number standing for a route on a day, so the same search always comes
  /// back with the same fares — a list that reshuffled every time the page
  /// was rebuilt would make the date strip meaningless.
  static int _seedFor(Airport from, Airport to, DateTime day) =>
      _hash('${from.code}${to.code}${day.year}.${day.month}.${day.day}');

  static int _hash(String key) =>
      key.codeUnits.fold<int>(17, (h, c) => (h * 31 + c) & 0x3FFFFFFF);

  /// How long the hop takes, gate to gate, whichever way round it is flown.
  ///
  /// Every flight on a route is scheduled at this exact block time, so the
  /// figure over the header and the one on each ticket are always the same
  /// number. It is timed off the great-circle distance — about 850 km/h over
  /// the ground, plus forty minutes for the taxi, the climb and the descent —
  /// so Denpasar to Jakarta is under two hours, Medan is most of three and
  /// London is most of a day.
  static Duration blockTime(Airport from, Airport to) {
    final double minutes = 40 + greatCircleKm(from, to) / 850 * 60;
    return Duration(minutes: (minutes / 5).round() * 5);
  }

  /// Distance between two airports over the surface of the earth.
  ///
  /// The trigonometry is prefixed because [sin] here is Singapore.
  static double greatCircleKm(Airport a, Airport b) {
    const double earthRadiusKm = 6371;
    double rad(double degrees) => degrees * math.pi / 180;
    final double dLat = rad(b.lat - a.lat);
    final double dLng = rad(b.lng - a.lng);
    final double h =
        math.pow(math.sin(dLat / 2), 2) +
        math.cos(rad(a.lat)) *
            math.cos(rad(b.lat)) *
            math.pow(math.sin(dLng / 2), 2);
    return 2 * earthRadiusKm * math.asin(math.sqrt(h));
  }

  /// The day's departures on a route, first off the stand first.
  ///
  /// It is a timetable, the way airlines run one: each airline on the route
  /// flies it daily, at the same time and under the same flight number every
  /// day — outbound even, the return one higher. What moves from day to day is
  /// the fare, the seats left and the gate. Times are local at each end, so a
  /// flight west into Jakarta lands an hour earlier by the clock than it
  /// would by Bali's.
  ///
  /// Fares follow the length of the hop and the kind of airline — a low-cost
  /// carrier undercuts a full-service one — and rise at the weekend; the
  /// cheapest of the day is called out. Business is on every full-service
  /// flight unless it has sold out that day; first class only on the long
  /// hauls that carry it.
  static List<Flight> flightsOn({
    required Airport from,
    required Airport to,
    required DateTime day,
  }) {
    final List<Carrier> flying = carriersOn(from, to);
    if (flying.isEmpty) return const [];

    final rng = Random(_seedFor(from, to, day));
    final Duration block = blockTime(from, to);
    final double km = greatCircleKm(from, to);
    final bool domestic = from.isDomestic && to.isDomestic;
    final List<String> pair = [from.code, to.code]..sort();
    final bool outbound = from.code == pair.first;

    // The weekend costs more, and a longer hop costs more again. Crossing a
    // border starts higher — airport taxes and a longer turn on the ground.
    final double weekend = day.weekday >= 6 ? 1.18 : 1.0;
    final double base = domestic
        ? (38 + block.inMinutes * 0.42) * weekend
        : (70 + block.inMinutes * 0.5) * weekend;
    // Business pulls further ahead of economy the longer the flight.
    final double businessLadder =
        2.3 + 1.7 * math.min(1, block.inMinutes / (12 * 60));

    final List<Flight> flights = [];
    for (final (int i, Carrier carrier) in flying.indexed) {
      final String slotKey = '${from.code}${to.code}${carrier.code}';

      // Spread over the flying day, 06:00 to about 21:30, on the five.
      final int minute =
          6 * 60 +
          (i * (15 * 60 + 30)) ~/ flying.length ~/ 5 * 5 +
          _hash(slotKey) % 9 * 5;
      final DateTime departure = DateTime(
        day.year,
        day.month,
        day.day,
      ).add(Duration(minutes: minute));
      final DateTime arrival = AppClock.toLocal(
        AppClock.shift(AppClock.fromLocal(departure, from), block),
        to,
      );

      final int number = _routeNumber(carrier, from, to) + (outbound ? 0 : 1);
      final bool wide = km >= Carrier.longHaulKm && carrier.longHaul != null;
      final String aircraft = wide ? carrier.longHaul! : carrier.regional;

      final double economy =
          (base *
                  (carrier.lowCost ? 0.75 : 1.15) *
                  (0.86 + rng.nextInt(46) / 100))
              .roundToDouble();
      final bool sellsBusiness =
          !carrier.lowCost || (wide && carrier.longHaulBusiness);
      final bool business = sellsBusiness && rng.nextInt(10) != 0;
      final bool first =
          business &&
          carrier.first &&
          wide &&
          km >= 7000 &&
          rng.nextInt(4) != 0;
      final double businessFare = (economy * businessLadder).roundToDouble();

      flights.add(
        Flight(
          id:
              '${from.code}${to.code}-'
              '${day.year}${_two(day.month)}${_two(day.day)}-${carrier.code}',
          code: '${carrier.code} $number',
          airline: carrier.name,
          aircraft: aircraft,
          from: from,
          to: to,
          departure: departure,
          arrival: arrival,
          fares: {
            CabinClass.economy: economy,
            if (business) CabinClass.business: businessFare,
            if (first) CabinClass.first: (businessFare * 1.75).roundToDouble(),
          },
          seatsLeft: {
            CabinClass.economy: 6 + rng.nextInt(74),
            if (business) CabinClass.business: 2 + rng.nextInt(11),
            if (first) CabinClass.first: 1 + rng.nextInt(4),
          },
          gate: '${'ABCDF'[rng.nextInt(5)]}${1 + rng.nextInt(9)}',
          terminal: terminalFor(from, carrier, international: !domestic),
          arrivalTerminal: terminalFor(to, carrier, international: !domestic),
          cabins: wide ? const [1, 2, 3] : const [1, 2],
        ),
      );
    }

    flights.sort((a, b) => a.departure.compareTo(b.departure));

    final Flight cheapest = flights.reduce(
      (a, b) => a.fareFor(CabinClass.economy) <= b.fareFor(CabinClass.economy)
          ? a
          : b,
    );
    return [
      for (final flight in flights)
        flight.id == cheapest.id ? flight.withHighlight('Cheapest') : flight,
    ];
  }

  static String _two(int n) => n.toString().padLeft(2, '0');

  /// Each airline's routes, numbered once: pair of airports to the even
  /// flight number its outbound flies as.
  static final Map<String, Map<String, int>> _numbering = {};

  /// The even number [carrier] flies [from]–[to] under, whichever way round
  /// — the outbound takes it and the return the odd one above.
  ///
  /// Numbered off the airline's whole network rather than hashed route by
  /// route, so no two of its routes share a number: GA 410 is one flight,
  /// the way a departures board needs it to be. Home routes come first and
  /// short before long, as airlines tend to number them.
  static int _routeNumber(Carrier carrier, Airport from, Airport to) {
    final String key = ([from.code, to.code]..sort()).join();
    final Map<String, int> table = _numbering[carrier.code] ??= () {
      final List<(String, bool, double)> served = [];
      for (int i = 0; i < airports.length; i++) {
        for (int j = i + 1; j < airports.length; j++) {
          final Airport a = airports[i];
          final Airport b = airports[j];
          if (!carriersOn(a, b).any((c) => c.code == carrier.code)) continue;
          served.add((
            ([a.code, b.code]..sort()).join(),
            a.isDomestic && b.isDomestic,
            greatCircleKm(a, b),
          ));
        }
      }
      served.sort((x, y) {
        if (x.$2 != y.$2) return x.$2 ? -1 : 1;
        return x.$3.compareTo(y.$3);
      });
      return {
        for (final (int i, (String pair, _, _)) in served.indexed)
          pair: 100 + i * 6 + _hash('$pair${carrier.code}') % 3 * 2,
      };
    }();
    // A route off the network — somewhere the explorer stood up — gets a
    // number from the top of the range, clear of the numbered ones.
    return table[key] ?? 900 + _hash('$key${carrier.code}') % 50 * 2;
  }

  /// Terminal names where they are not simply 1, 2, 3 — Heathrow has no
  /// Terminal 1 any more, Kennedy skips numbers, and in Sydney, Melbourne
  /// and Bali the international terminal is its own building.
  static const Map<String, List<String>> _terminalNames = {
    'LHR': ['2', '3', '4', '5'],
    'JFK': ['1', '4', '5', '7', '8'],
    'CDG': ['1', '2E', '2F'],
  };

  /// Where [carrier] checks in at [airport].
  ///
  /// The same airline is always in the same building — Garuda and every
  /// foreign carrier in Soekarno-Hatta's Terminal 3, the low-cost airlines
  /// in 1 and 2 — and at the airports that split by it, international
  /// flights use the international terminal.
  static String terminalFor(
    Airport airport,
    Carrier carrier, {
    required bool international,
  }) {
    if (airport.terminals == 1) return '1';
    switch (airport.code) {
      case 'CGK':
        if (international || carrier.code == 'GA') return '3';
        return carrier.code == 'QZ' || carrier.code == 'JT' ? '2' : '1';
      case 'DPS':
        return international ? '2' : '1';
      case 'SUB':
        return international || carrier.code == 'GA' ? '2' : '1';
      case 'SYD':
        return international ? '1' : '3';
      case 'MEL':
        return international ? '2' : '1';
    }
    final List<String> names =
        _terminalNames[airport.code] ??
        [for (int t = 1; t <= airport.terminals; t++) '$t'];
    return names[_hash('${airport.code}${carrier.code}') % names.length];
  }

  /// The reference schedule — DPS → CGK on the travel day — which the first
  /// saved trip is cut from.
  static final List<Flight> flights = flightsOn(
    from: dps,
    to: cgk,
    day: travelDay,
  );

  // ── Popular routes on the home screen ─────────────────────────────────────

  /// The best fare of the day on a route — a real departure, so tapping the
  /// tile lands on a list that quotes the very same flight back.
  static Flight _bestFareOn(Airport from, Airport to) => flightsOn(
    from: from,
    to: to,
    day: travelDay,
  ).firstWhere((flight) => flight.highlight == 'Cheapest');

  static final List<Flight> popularRoutes = [
    _bestFareOn(hlp, bth),
    _bestFareOn(cgk, sub),
    _bestFareOn(cgk, sin),
    _bestFareOn(dps, nrt),
  ];

  // ── Bookings ──────────────────────────────────────────────────────────────

  /// Characters a booking reference is made of — no I, O, 0 or 1, which is
  /// what keeps one readable off a screen at a gate. Exactly 32 of them, so
  /// each one is five bits of the hash below.
  static const String _referenceAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

  /// The reference for one seat on one flight: the carrier, then six
  /// characters, the way a PNR reads.
  ///
  /// Derived from the booking rather than drawn at random, so the same seat on
  /// the same flight always comes back with the same reference — the number
  /// the barcode carries cannot change between two looks at the same ticket.
  static String referenceFor({
    required Flight flight,
    required String seat,
    required CabinClass cabin,
  }) => bookingCode(
    flight.code.split(' ').first,
    '${flight.id}|$seat|${cabin.name}',
  );

  /// A booking code as [prefix] then six characters: "GA-7X4K2Q".
  ///
  /// Derived from [key], so the same booking always reads back the same
  /// code.
  static String bookingCode(String prefix, String key) {
    // Six five-bit slices of one hash, rather than six hashes of one key with
    // a counter on it: [_hash] multiplies by 31, which is -1 modulo 32, so
    // keys a character apart come out a character apart and the reference
    // reads KJHGFE.
    final int hash = _hash(key);
    final String code = [
      for (int i = 0; i < 6; i++) _referenceAlphabet[(hash >> (i * 5)) & 31],
    ].join();
    return '$prefix-$code';
  }

  // ── The traveller's people ────────────────────────────────────────────────

  /// The account holder, and the two people they fly with: Maya, their
  /// partner, and their son Raka. The account's saved travellers start as
  /// these, and the trips below were booked for them.
  static final List<Traveller> travellers = [
    Traveller(
      id: 'traveller-self',
      title: 'Mr',
      firstName: 'Arya',
      lastName: 'Pratama Wijaya',
      dateOfBirth: DateTime(1994, 3, 18),
      passportNumber: 'C4821937',
      passportExpiry: DateTime(2031, 5, 2),
      isAccountHolder: true,
    ),
    Traveller(
      id: 'traveller-maya',
      title: 'Ms',
      firstName: 'Maya',
      lastName: 'Kusuma',
      dateOfBirth: DateTime(1995, 11, 2),
      passportNumber: 'C7710342',
      passportExpiry: DateTime(2029, 8, 14),
    ),
    Traveller(
      id: 'traveller-raka',
      title: 'Mstr',
      firstName: 'Raka',
      lastName: 'Pratama',
      type: TravellerType.child,
      dateOfBirth: DateTime(2017, 6, 21),
      passportNumber: 'C9034411',
      passportExpiry: DateTime(2027, 12, 1),
    ),
  ];

  // ── The trips the account ships with ──────────────────────────────────────

  /// The departure [carrier] flies on a route that day, if it does.
  static Flight _flightOn(
    Airport from,
    Airport to,
    DateTime day,
    String carrier, {
    CabinClass cabin = CabinClass.economy,
  }) => flightsOn(from: from, to: to, day: day).firstWhere(
    (f) => f.code.startsWith('$carrier ') && f.fares.containsKey(cabin),
  );

  /// A paid booking, priced exactly the way checkout prices one — the fare
  /// family on every flight for everyone, the taxes, any seat fees and the
  /// add-ons — so a seeded trip's receipt reads like one the app took
  /// payment for, and its miles are the miles that payment banked.
  static Booking _paid({
    required List<Flight> flights,
    required List<Traveller> people,
    required CabinClass cabin,
    required FareFamily fare,
    required List<List<String>> seats,
    required DateTime bookedAt,
    List<AddOn> addOns = const [],
    Set<String> assigned = const {},
    BookingStatus status = BookingStatus.confirmed,
    String paymentLabel = 'Visa •••• 4242',
  }) {
    final int n = people.length;
    final double fares =
        flights.fold<double>(0, (sum, f) => sum + fare.priceFor(f, cabin)) * n;
    final double taxes =
        flights.fold<double>(0, (sum, f) => sum + f.taxPerTraveller) * n;
    double seatFees = 0;
    for (final List<String> row in seats) {
      for (final String seat in row) {
        if (assigned.contains(seat)) continue;
        seatFees += fare.seatFee(extraLegroom: isExtraLegroom(seat));
      }
    }
    final double extras = addOns.fold<double>(0, (sum, a) => sum + a.price) * n;
    final double total = fares + taxes + seatFees + extras;
    return Booking(
      reference: bookingCode(
        flights.first.code.split(' ').first,
        [for (final f in flights) f.id, for (final p in people) p.id].join('|'),
      ),
      flights: flights,
      travellers: people,
      cabin: cabin,
      seats: seats,
      total: total,
      bookedAt: bookedAt,
      extras: [for (final AddOn a in addOns) a.title],
      fareName: fare.label,
      paymentLabel: paymentLabel,
      status: status,
      fareTotal: fares,
      taxTotal: taxes,
      seatTotal: seatFees,
      miles: fare.milesOn(total),
    );
  }

  /// Every trip on the account, booked over the summer.
  ///
  /// One traveller's year, end to end: home from Makassar in June and from
  /// Medan in July; then tomorrow's early flight to Jakarta for a week of
  /// work, on to Surabaya in business and home to Bali; Singapore with Maya
  /// the week after; and Tokyo, booked and then called off. Every flight is a
  /// departure off the timetable, so its status, its seat map and a search of
  /// its route all agree with the trip.
  static final List<Booking> seedBookings = () {
    final Traveller arya = travellers[0];
    final Traveller maya = travellers[1];

    // Tomorrow, first thing: Denpasar to Jakarta.
    final Booking jakarta = _paid(
      flights: [flights.first],
      people: [arya],
      cabin: CabinClass.economy,
      fare: FareFamily.classic,
      seats: const [
        ['12A'],
      ],
      addOns: [addOns.first],
      bookedAt: DateTime(2026, 8, 28, 14, 5),
    );

    // On from Jakarta to Surabaya at the end of the week of work, and home
    // to Bali on the Monday.
    final Booking surabaya = _paid(
      flights: [
        _flightOn(
          cgk,
          sub,
          DateTime(2026, 9, 12),
          'GA',
          cabin: CabinClass.business,
        ),
        _flightOn(
          sub,
          dps,
          DateTime(2026, 9, 14),
          'GA',
          cabin: CabinClass.business,
        ),
      ],
      people: [arya],
      cabin: CabinClass.business,
      fare: FareFamily.classic,
      seats: const [
        ['2A'],
        ['3C'],
      ],
      bookedAt: DateTime(2026, 8, 30, 10, 22),
    );

    // Singapore for four nights, with Maya, on a fare they can walk away
    // from.
    final Booking singapore = _paid(
      flights: [
        _flightOn(dps, sin, DateTime(2026, 9, 18), 'SQ'),
        _flightOn(sin, dps, DateTime(2026, 9, 22), 'SQ'),
      ],
      people: [arya, maya],
      cabin: CabinClass.economy,
      fare: FareFamily.flex,
      seats: const [
        ['14A', '14B'],
        ['9C', '9D'],
      ],
      bookedAt: DateTime(2026, 8, 20, 21, 14),
    );

    // Tokyo, booked and then called off — on Flex, so all of it came back.
    final Booking tokyo = _paid(
      flights: [_flightOn(dps, nrt, DateTime(2026, 9, 26), 'GA')],
      people: [arya],
      cabin: CabinClass.economy,
      fare: FareFamily.flex,
      seats: const [
        ['7A'],
      ],
      bookedAt: DateTime(2026, 8, 2, 9, 40),
      status: BookingStatus.cancelled,
    );

    // Makassar and back at the end of May, on the cheapest fare going, in
    // the seats the airline gave out.
    final Booking makassar = _paid(
      flights: [
        _flightOn(dps, upg, DateTime(2026, 5, 29), 'QG'),
        _flightOn(upg, dps, DateTime(2026, 6, 2), 'QG'),
      ],
      people: [arya],
      cabin: CabinClass.economy,
      fare: FareFamily.lite,
      seats: const [
        ['10A'],
        ['11C'],
      ],
      assigned: const {'10A', '11C'},
      bookedAt: DateTime(2026, 5, 16, 20, 31),
    );

    // Medan and back in July.
    final Booking medan = _paid(
      flights: [
        _flightOn(dps, kno, DateTime(2026, 7, 10), 'ID'),
        _flightOn(kno, dps, DateTime(2026, 7, 14), 'ID'),
      ],
      people: [arya],
      cabin: CabinClass.economy,
      fare: FareFamily.classic,
      seats: const [
        ['21D'],
        ['18A'],
      ],
      bookedAt: DateTime(2026, 6, 27, 8, 50),
    );

    return [jakarta, surabaya, singapore, makassar, medan, tokyo];
  }();

  /// Skyward miles the account holds as it ships: exactly what its trips
  /// banked. A cancelled trip's miles went back when it was cancelled.
  static final int seedMiles = seedBookings
      .where((b) => b.status != BookingStatus.cancelled)
      .fold<int>(0, (sum, b) => sum + b.milesEarned);

  // ── Tickets ───────────────────────────────────────────────────────────────

  /// The pass for tomorrow's flight — the first trip's first seat.
  static final Ticket upcomingTicket = seedBookings.first.ticketFor(0, 0);

  /// The first pass of each trip still ahead, soonest first.
  static final List<Ticket> upcomingTickets = [
    for (final Booking b in seedBookings.take(3)) b.ticketFor(0, 0),
  ];

  /// The first pass of each trip already flown.
  static final List<Ticket> pastTickets = [
    for (final Booking b in seedBookings.skip(3).take(2)) b.ticketFor(0, 0),
  ];

  // ── Seat selection add-ons ────────────────────────────────────────────────
  static const List<AddOn> addOns = [
    AddOn(
      title: 'Extra Baggage',
      subtitle: '+1 checked bag (23kg max)',
      price: 18,
      icon: AppIcons.luggage,
    ),
    AddOn(
      title: 'Flexible Ticket',
      subtitle: 'Free change up to 3h before',
      price: 12,
      icon: AppIcons.shield,
    ),
  ];

  /// Rows in the cabin diagram, and the seats already sold in cabin 1.
  static const int cabinRows = 16;
  static const List<String> seatLetters = ['A', 'B', 'C', 'D'];

  static const Set<String> takenSeats = {
    '1A',
    '1B',
    '2C',
    '3A',
    '3D',
    '4B',
    '5A',
    '5C',
    '6D',
    '7B',
    '8A',
    '8C',
    '9D',
    '10B',
    '11A',
    '11C',
    '12D',
    '13B',
    '14A',
    '14D',
    '15C',
    '16A',
    '16B',
  };

  /// Rows sold as extra legroom.
  static const Set<int> extraLegroomRows = {1, 8, 9};

  /// The exit rows sit at the same place in every section of the cabin, so a
  /// seat's row within its section is what decides it.
  static bool isExtraLegroom(String seat) {
    final int row = int.tryParse(seat.substring(0, seat.length - 1)) ?? 1;
    return extraLegroomRows.contains((row - 1) % cabinRows + 1);
  }
}

/// An airline, where it is based, and what it flies.
@immutable
class Carrier {
  const Carrier(
    this.code,
    this.name, {
    required this.hubs,
    required this.regional,
    this.longHaul,
    this.homeIndonesia = false,
    this.range = 15000,
    this.lowCost = false,
    this.longHaulBusiness = false,
    this.first = false,
  });

  /// "GA" — the two letters in front of its flight numbers.
  final String code;

  /// "Garuda Indonesia"
  final String name;

  /// Where it flies from — every route it sells touches one of these.
  final Set<String> hubs;

  /// Based in Indonesia: it flies the domestic network, and abroad from any
  /// Indonesian airport within its [range].
  final bool homeIndonesia;

  /// The type it puts on a hop under [longHaulKm].
  final String regional;

  /// The type it puts on anything longer. Null for an airline that flies
  /// short hops only.
  final String? longHaul;

  /// The longest route it flies, in kilometres. Zero keeps an Indonesian
  /// airline at home.
  final double range;

  /// Economy only, and the fare to match.
  final bool lowCost;

  /// A low-cost airline whose wide-bodies carry a business cabin all the
  /// same — Jetstar's 787s.
  final bool longHaulBusiness;

  /// Sells first class on its long hauls.
  final bool first;

  /// Where an airline swaps its narrow-body for a wide one.
  static const double longHaulKm = 4000;
}
