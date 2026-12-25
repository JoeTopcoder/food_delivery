import 'package:material_ui/material_ui.dart';

import '../../models/models.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'pass_ticket.dart';

/// One flight, cut as a landscape boarding pass — the listing card for every
/// flight on sale: the popular routes on home, the airlines flying a searched
/// route, and each leg of a multi-city trip.
///
/// The pass is read left to right the way a printed one is. Across the top,
/// a band in the brand's night-to-royal sky carries the operating airline
/// over the main panel and the travel date over the stub. The main panel is
/// the journey: FROM and TO over big airport codes, the plane at the top of a
/// flight arc between them with the block time centred over it — its
/// contrail one crisp line coloured the way the splash's trail is, faint at
/// the tail and brightening into cyan at the plane — the cities in brand
/// blue, the clock at each end, and a row of small label/value facts at the
/// foot. The stub, torn off along a vertical perforation punched top and
/// bottom, is the offer: the fare, large, over a barcode — the one part of a
/// real pass that says "ticket" at a glance.
///
/// The pass itself — band, panel, arc, barcode and the notched outline — is
/// [PassTicket], shared with the bookings on My Flights so a route looks the
/// same before and after it is bought. This is the fare's filling of it.
///
/// Nothing on it moves: a page of passes all flying at once is a page nothing
/// can be read on. The one flight that keeps flying is the Select Flight
/// header's.
class RouteTicket extends StatelessWidget {
  const RouteTicket({
    super.key,
    required this.flight,
    required this.fare,
    this.cabin = CabinClass.economy,
    this.fareLabel = 'FARE',
    this.onTap,
  });

  final Flight flight;

  /// The fare the stub quotes — which cabin that is belongs to the screen
  /// listing the ticket, which passes it as [cabin] too.
  final double fare;

  /// The cabin the fare is for, and the class the facts row names.
  final CabinClass cabin;

  /// The stub's caption over the fare: "BEST FARE" on the day's cheapest.
  final String fareLabel;

  final VoidCallback? onTap;

  /// Height of the colour band across the top. Tall enough for the airline
  /// at the largest text scale the app allows; the top notches bite into it.
  static const double bandHeight = PassTicket.bandHeight;

  /// How far the notch at either end of the perforation bites into the card,
  /// edge to tip.
  static const double notchDepth = PassTicket.notchDepth;

  /// Half the notch's opening at the card's edge.
  static const double notchHalfWidth = PassTicket.notchHalfWidth;

  /// How wide the notch opens at the card's edge.
  static const double notchWidth = 2 * notchHalfWidth;

  /// Radius the V's point is softened to, so it reads as a point without
  /// being a needle.
  static const double notchTipRadius = PassTicket.notchTipRadius;

  static const double cornerRadius = PassTicket.cornerRadius;

  /// How wide the stub is on a card [width] across: about three tenths, the
  /// proportion of a real pass's tear-off — held between bounds so the price
  /// keeps its room on a small phone and the stub does not swell on a large
  /// one.
  static double stubWidthFor(double width) => PassTicket.stubWidthFor(width);

  @override
  Widget build(BuildContext context) {
    return PassTicket(
      onTap: onTap,
      title: flight.airline,
      stamp: PassTicket.stampFor(flight.departure),
      main: PassPanel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PassRoute(
              from: flight.from,
              to: flight.to,
              label: Text(
                Fmt.duration(flight.duration),
                maxLines: 1,
                style: PassType.duration,
              ),
              departs: PassClock(Fmt.time(flight.departure)),
              arrives: PassArrivalClock(flight: flight),
            ),
            const SizedBox(height: 10),
            // Solid, so the only dashed rule on the pass is the one it
            // tears along.
            const Divider(height: 1, thickness: 1, color: AppColors.line),
            const SizedBox(height: 10),
            PassFacts(
              first: PassFact(label: 'FLIGHT', value: flight.code),
              middle: PassFact(
                label: 'CLASS',
                value: cabin.label,
                alignment: CrossAxisAlignment.center,
              ),
              last: PassFact(
                label: 'SEATS',
                value: '${flight.seatsFor(cabin)} left',
                alignment: CrossAxisAlignment.end,
              ),
            ),
          ],
        ),
      ),
      stub: _FareStub(flight: flight, fare: fare, label: fareLabel),
    );
  }
}

/// The tear-off: the fare, large, over a barcode cut from the flight itself
/// so every route prints its own.
class _FareStub extends StatelessWidget {
  const _FareStub({
    required this.flight,
    required this.fare,
    required this.label,
  });

  final Flight flight;
  final double fare;

  /// "FARE", or "BEST FARE" on the cheapest.
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 13, 12, 13),
      child: Column(
        children: [
          Text(label, maxLines: 1, style: PassType.overline),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              Fmt.money(fare, decimals: false),
              maxLines: 1,
              style: PassType.price,
            ),
          ),
          const Text('per person', maxLines: 1, style: PassType.stubCaption),
          const Spacer(),
          SizedBox(
            height: 34,
            width: double.infinity,
            child: PassBarcode(value: flight.id),
          ),
        ],
      ),
    );
  }
}
