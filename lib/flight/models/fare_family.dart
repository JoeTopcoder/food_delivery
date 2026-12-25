import 'dart:math' as math;

import 'models.dart';

/// The fare families every cabin is sold in, and the one place their rules
/// live.
///
/// The booking flow prices a trip with them, the trip pages quote back what
/// was bought, the cancel sheet refunds by them and the help centre explains
/// them — so a fare card that promised a 20 kg bag is never answered by a
/// trip page that says 30, and the refund quoted at checkout is the refund
/// paid. A booking carries its family by name ([Booking.fareName]); [of]
/// turns the name back into the rules.
///
/// The listed fare on a result is Lite — the price to get on board and no
/// more — and each step up buys back what Lite leaves out: a checked bag, a
/// say in the seat, the right to change your mind. The prices step up off the
/// listed fare rather than by a flat amount, so the gap reads in proportion on
/// a short domestic hop and on a long haul alike.
enum FareFamily {
  lite('Lite', 'The lowest price, no extras', refund: 'Non-refundable'),
  classic(
    'Classic',
    'A checked bag and your pick of seat',
    refund: 'Refundable for a fee',
  ),
  flex('Flex', 'Change or cancel without a fee', refund: 'Fully refundable');

  const FareFamily(this.label, this.tagline, {required this.refund});

  /// "Classic"
  final String label;

  /// "A checked bag and your pick of seat"
  final String tagline;

  /// "Fully refundable" — the one-line rule the cancel sheet leads with.
  final String refund;

  /// The family most travellers land on, and so the one the page opens on.
  static const FareFamily recommended = FareFamily.classic;

  /// The fee for a seat in the extra-legroom rows, on fares that charge.
  static const double extraLegroomFee = 18;

  /// The fee to choose a standard seat on Lite.
  static const double liteSeatFee = 6;

  /// What a change costs on Classic, per traveller, on top of any difference
  /// in fare.
  static const double classicChangeFee = 45;

  /// What cancelling a Classic fare costs, per traveller. The rest goes back
  /// to the card.
  static const double classicFee = 35;

  /// The family behind a booking's [Booking.fareName].
  static FareFamily of(String name) => values.firstWhere(
    (fare) => fare.label.toLowerCase() == name.toLowerCase(),
    orElse: () => FareFamily.classic,
  );

  // ── Price ─────────────────────────────────────────────────────────────────

  /// What the family adds to the cabin's listed fare, per traveller per
  /// flight. Lite is the listed fare itself.
  double surchargeOn(double fare) => switch (this) {
    FareFamily.lite => 0,
    FareFamily.classic => math.max(12, (fare * 0.16).roundToDouble()),
    FareFamily.flex => math.max(29, (fare * 0.38).roundToDouble()),
  };

  /// One traveller, one flight.
  double priceFor(Flight flight, CabinClass cabin) {
    final double fare = flight.fareFor(cabin);
    return fare + surchargeOn(fare);
  }

  /// What choosing a seat costs. Seats the app assigns are always free.
  double seatFee({required bool extraLegroom}) => switch (this) {
    FareFamily.lite => extraLegroom ? extraLegroomFee : liteSeatFee,
    FareFamily.classic => extraLegroom ? extraLegroomFee : 0,
    FareFamily.flex => 0,
  };

  // ── What it carries ───────────────────────────────────────────────────────

  /// The checked bag the fare carries, per traveller — none on Lite in
  /// economy, and ten kilos more at every step in the cabins up front.
  int checkedBagKg(CabinClass cabin) {
    final int premium = cabin == CabinClass.economy ? 0 : 10;
    return switch (this) {
      FareFamily.lite => cabin == CabinClass.economy ? 0 : 20,
      FareFamily.classic => 20 + premium,
      FareFamily.flex => 30 + premium,
    };
  }

  /// Already folded in, so the Flexible Ticket add-on would be paying twice.
  bool get includesFlexibility => this == FareFamily.flex;

  // ── Cancelling ────────────────────────────────────────────────────────────

  /// What cancelling costs for [travellers] people on a booking that cost
  /// [paid] — everything on Lite, nothing on Flex.
  double cancellationFee({required int travellers, required double paid}) =>
      switch (this) {
        FareFamily.flex => 0,
        FareFamily.classic =>
          (classicFee * travellers).clamp(0, paid).toDouble(),
        FareFamily.lite => paid,
      };

  // ── Miles ─────────────────────────────────────────────────────────────────

  /// Miles banked per dollar paid.
  double get milesRate => switch (this) {
    FareFamily.lite => 1,
    FareFamily.classic => 1.25,
    FareFamily.flex => 1.5,
  };

  /// The miles [paid] dollars bank on this fare: a mile a dollar, and the
  /// family's bonus on top, each rounded down.
  int milesOn(double paid) => paid.floor() + (paid * (milesRate - 1)).floor();
}
