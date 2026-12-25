import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_icons.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/payment_logo.dart';
import '../../data/mock_data.dart';
import '../../models/models.dart';
import '../seat/seat_plan.dart';

export '../../models/fare_family.dart';

/// How a fare family reads on its card in the booking flow. The rules
/// themselves — prices, bags, refunds — are [FareFamily]'s, shared
/// with the trip pages so both say the same thing.
extension FareFamilyInclusions on FareFamily {
  /// What the fare carries, line by line, in the same order on every card so
  /// the three can be read across.
  List<FareInclusion> inclusionsFor(CabinClass cabin) {
    final int checked = checkedBagKg(cabin);
    final bool up = cabin != CabinClass.economy;
    return [
      FareInclusion(
        icon: AppIcons.cabinBag,
        label: up ? '2 × 7kg cabin bags' : '7kg cabin bag',
      ),
      FareInclusion(
        icon: AppIcons.luggage,
        label: checked == 0 ? 'No checked bag' : '${checked}kg checked bag',
        included: checked > 0,
      ),
      FareInclusion(
        icon: AppIcons.seat,
        label: switch (this) {
          FareFamily.lite =>
            'Seat choice from '
                '${Fmt.money(FareFamily.liteSeatFee, decimals: false)}',
          FareFamily.classic => 'Standard seat choice',
          FareFamily.flex => 'Any seat, extra legroom too',
        },
        included: this != FareFamily.lite,
      ),
      FareInclusion(
        icon: AppIcons.fareChanges,
        label: switch (this) {
          FareFamily.lite => 'No changes',
          FareFamily.classic =>
            'Changes for '
                '${Fmt.money(FareFamily.classicChangeFee, decimals: false)}',
          FareFamily.flex => 'Free changes',
        },
        included: this != FareFamily.lite,
      ),
      FareInclusion(
        icon: AppIcons.refund,
        label: switch (this) {
          FareFamily.lite => 'Non-refundable',
          FareFamily.classic =>
            'Refund less a '
                '${Fmt.money(FareFamily.classicFee, decimals: false)} fee',
          FareFamily.flex => 'Full refund',
        },
        included: this != FareFamily.lite,
      ),
    ];
  }
}

/// One line on a fare card — "20kg checked bag".
@immutable
class FareInclusion {
  const FareInclusion({
    required this.icon,
    required this.label,
    this.included = true,
  });

  final IconData icon;

  /// "20kg checked bag"
  final String label;

  /// False for what the fare leaves out — drawn faint, with a dash.
  final bool included;
}

/// A discount code.
@immutable
class PromoCode {
  const PromoCode({
    required this.code,
    required this.rate,
    required this.label,
  });

  /// "SKY10"
  final String code;

  /// Off the whole trip, 0..1.
  final double rate;

  /// "10% off your trip"
  final String label;

  static const List<PromoCode> _live = [
    PromoCode(code: 'SKY10', rate: 0.10, label: '10% off your trip'),
  ];

  /// The code behind what was typed — case and stray spaces forgiven.
  static PromoCode? lookup(String input) {
    final String key = input.trim().toUpperCase();
    for (final PromoCode promo in _live) {
      if (promo.code == key) return promo;
    }
    return null;
  }
}

/// A way to pay: a saved card, or one of the wallets.
@immutable
class PayOption {
  const PayOption({
    required this.id,
    required this.label,
    required this.logo,
    required this.caption,
    this.isWallet = false,
  });

  /// A saved card from the account.
  PayOption.card(PaymentMethod card)
    : id = card.id,
      label = card.label,
      logo = card.brand == null
          ? PaymentLogoKind.visa
          : PaymentLogoKind.forBrand(card.brand!),
      caption = 'Expires ${card.expiry}',
      isWallet = false;

  final String id;

  /// "Visa •••• 4242" — what the booking records as paid with.
  final String label;

  /// The network's or wallet's own mark, drawn by [PaymentLogo].
  final PaymentLogoKind logo;

  /// "Expires 08/29"
  final String caption;

  /// Apple Pay and Google Pay, as against a card on file.
  final bool isWallet;

  static const PayOption applePay = PayOption(
    id: 'apple-pay',
    label: 'Apple Pay',
    logo: PaymentLogoKind.applePay,
    caption: 'Confirm with Face ID',
    isWallet: true,
  );

  static const PayOption googlePay = PayOption(
    id: 'google-pay',
    label: 'Google Pay',
    logo: PaymentLogoKind.googlePay,
    caption: 'Pay with your Google account',
    isWallet: true,
  );

  /// The express options, offered under the cards.
  static const List<PayOption> wallets = [applePay, googlePay];

  @override
  bool operator ==(Object other) => other is PayOption && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// Everything chosen so far on the way to a booking, handed from one step to
/// the next — the flights, the fare, who is flying, where they sit, and what
/// it all comes to.
///
/// Immutable, so going back a step finds that step exactly as it was left:
/// each screen holds the draft it was given and passes a changed copy on.
@immutable
class BookingDraft {
  const BookingDraft({
    required this.query,
    required this.flights,
    required this.cabin,
    this.fare = FareFamily.recommended,
    this.travellers = const [],
    this.contactEmail = '',
    this.contactPhone = '',
    this.seats = const [],
    this.assignedSeats = const {},
    this.addOns = const [],
    this.promo,
    this.payment,
  });

  final TripQuery query;

  /// In the order they are flown.
  final List<Flight> flights;
  final CabinClass cabin;
  final FareFamily fare;

  /// One per seat bought, in the order the passenger cards list them.
  final List<Traveller> travellers;

  /// Where the e-tickets go.
  final String contactEmail;
  final String contactPhone;

  /// `seats[flight][traveller]` — null until picked or assigned.
  final List<List<String?>> seats;

  /// The seats the app assigned rather than the traveller chose — "$f/$t".
  /// These are free on every fare.
  final Set<String> assignedSeats;

  /// Bags, flexibility and cover, each bought for every traveller.
  final List<AddOn> addOns;
  final PromoCode? promo;
  final PayOption? payment;

  /// Medical, delays and lost bags — offered alongside the airline extras.
  static const AddOn insurance = AddOn(
    title: 'Travel Insurance',
    subtitle: 'Medical, delays and lost bags',
    price: 9,
    icon: AppIcons.insurance,
  );

  /// The extras on offer with this fare. Flex already carries the free
  /// changes the Flexible Ticket sells, so it is not offered twice.
  List<AddOn> get addOnOptions => [
    for (final AddOn addOn in MockData.addOns)
      if (!(fare.includesFlexibility && addOn.title == 'Flexible Ticket'))
        addOn,
    insurance,
  ];

  // ── Shape of the trip ─────────────────────────────────────────────────────

  /// Before the passenger step the search's count stands in for the people.
  int get travellerCount =>
      travellers.isEmpty ? query.passengers : travellers.length;

  bool get isRoundTrip =>
      !query.isMultiCity && query.isRoundTrip && flights.length == 2;

  /// "Outbound" · "Return" · "Flight 2"
  String legLabel(int index) {
    if (flights.length == 1) return 'Your flight';
    if (isRoundTrip) return index == 0 ? 'Outbound' : 'Return';
    return 'Flight ${index + 1}';
  }

  /// "One way" · "Round trip" · "Multi-city"
  String get tripLabel => flights.length == 1
      ? TripType.oneWay.label
      : isRoundTrip
      ? TripType.roundTrip.label
      : TripType.multiCity.label;

  /// "DPS → CGK", "CGK → SIN → CGK", "DPS → SIN → NRT"
  String get routeLabel => routeOf(flights);

  /// Every stop in the order it is flown, the way [Booking.routeLabel] reads
  /// — arrows only, since the brand face has → but no ⇄. Headings draw a
  /// return's mark as an icon instead ([RouteTitle]).
  static String routeOf(List<Flight> flights) {
    final List<String> stops = [flights.first.from.code];
    for (final Flight flight in flights) {
      if (flight.from.code != stops.last) stops.add(flight.from.code);
      stops.add(flight.to.code);
    }
    return stops.join(' → ');
  }

  /// "4 Sep" or "4 – 8 Sep"
  String get dateLabel {
    final DateTime first = flights.first.departure;
    final DateTime last = flights.last.departure;
    if (DateUtils.isSameDay(first, last)) return Fmt.dayMonth(first);
    if (first.month == last.month) {
      return '${first.day} – ${Fmt.dayMonth(last)}';
    }
    return '${Fmt.dayMonth(first)} – ${Fmt.dayMonth(last)}';
  }

  /// "2 travellers"
  String get travellersLabel =>
      '$travellerCount ${travellerCount == 1 ? 'traveller' : 'travellers'}';

  /// Where the trip ends up — the city a confirmation celebrates.
  Airport get destination => isRoundTrip ? flights.first.to : flights.last.to;

  /// The last day anyone is in the air, which a passport has to outlive.
  DateTime get lastDeparture => flights.last.departure;

  // ── Seats ─────────────────────────────────────────────────────────────────

  String? seatAt(int flight, int traveller) =>
      flight < seats.length && traveller < seats[flight].length
      ? seats[flight][traveller]
      : null;

  static String seatKey(int flight, int traveller) => '$flight/$traveller';

  bool get allSeated {
    for (int f = 0; f < flights.length; f++) {
      for (int t = 0; t < travellerCount; t++) {
        if (seatAt(f, t) == null) return false;
      }
    }
    return true;
  }

  double seatFeeAt(int flight, int traveller) {
    final String? label = seatAt(flight, traveller);
    if (label == null || assignedSeats.contains(seatKey(flight, traveller))) {
      return 0;
    }
    return fare.seatFee(extraLegroom: SeatPlan.isExtraLegroom(label));
  }

  // ── Price ─────────────────────────────────────────────────────────────────

  /// One traveller, every flight, at this fare.
  double farePerTravellerFor(FareFamily family) =>
      flights.fold<double>(0, (sum, f) => sum + family.priceFor(f, cabin));

  double get farePerTraveller => farePerTravellerFor(fare);

  double get fares => farePerTraveller * travellerCount;

  /// Airport charges and government tax, per traveller per flight — more
  /// across a border than within one.
  static double taxFor(Flight flight) => flight.taxPerTraveller;

  double get taxes =>
      flights.fold<double>(0, (sum, f) => sum + taxFor(f)) * travellerCount;

  double get seatFees {
    double sum = 0;
    for (int f = 0; f < flights.length; f++) {
      for (int t = 0; t < travellerCount; t++) {
        sum += seatFeeAt(f, t);
      }
    }
    return sum;
  }

  double get extras =>
      addOns.fold<double>(0, (sum, a) => sum + a.price) * travellerCount;

  double get subtotal => fares + taxes + seatFees + extras;

  /// To the cent, off everything.
  double get discount =>
      promo == null ? 0 : (subtotal * promo!.rate * 100).roundToDouble() / 100;

  double get total => subtotal - discount;

  // ── Into a booking ────────────────────────────────────────────────────────

  /// The PNR — the first carrier's code, then six characters off everything
  /// that makes this booking this booking. [salt] keeps a second booking of
  /// the very same trip from reading back the first one's reference.
  String referenceFor({int salt = 0}) => MockData.bookingCode(
    flights.first.code.split(' ').first,
    [
      for (final Flight f in flights) f.id,
      for (final Traveller t in travellers) t.id,
      for (final List<String?> row in seats) row.join(','),
      fare.name,
      '$salt',
    ].join('|'),
  );

  Booking toBooking({required String reference}) => Booking(
    reference: reference,
    flights: flights,
    travellers: travellers,
    cabin: cabin,
    seats: [
      for (int f = 0; f < flights.length; f++)
        [for (int t = 0; t < travellers.length; t++) seatAt(f, t) ?? '—'],
    ],
    total: total,
    bookedAt: MockData.now,
    extras: [for (final AddOn addOn in addOns) addOn.title],
    fareName: fare.label,
    paymentLabel: payment?.label ?? 'Card',
    fareTotal: fares,
    taxTotal: taxes,
    seatTotal: seatFees,
    discount: discount,
    // Frozen at payment, so the store's books don't move when a bag is
    // added to the trip later.
    miles: fare.milesOn(total),
  );

  BookingDraft copyWith({
    List<Flight>? flights,
    CabinClass? cabin,
    FareFamily? fare,
    List<Traveller>? travellers,
    String? contactEmail,
    String? contactPhone,
    List<List<String?>>? seats,
    Set<String>? assignedSeats,
    List<AddOn>? addOns,
    PromoCode? promo,
    bool clearPromo = false,
    PayOption? payment,
  }) => BookingDraft(
    query: query,
    flights: flights ?? this.flights,
    cabin: cabin ?? this.cabin,
    fare: fare ?? this.fare,
    travellers: travellers ?? this.travellers,
    contactEmail: contactEmail ?? this.contactEmail,
    contactPhone: contactPhone ?? this.contactPhone,
    seats: seats ?? this.seats,
    assignedSeats: assignedSeats ?? this.assignedSeats,
    addOns: addOns ?? this.addOns,
    promo: clearPromo ? null : (promo ?? this.promo),
    payment: payment ?? this.payment,
  );
}
