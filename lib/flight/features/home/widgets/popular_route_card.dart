import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/route_ticket.dart';
import '../../../models/models.dart';

/// A popular route on home: the same boarding pass the search results list,
/// quoting the route's best fare in [cabin] on its stub.
///
/// Home and the results share the one [RouteTicket], so a route looks exactly
/// the same before and after the traveller taps into it.
class PopularRouteCard extends StatelessWidget {
  const PopularRouteCard({
    super.key,
    required this.flight,
    this.cabin = CabinClass.economy,
    this.onTap,
  });

  final Flight flight;

  /// The cabin the stub quotes, and the class the facts row names.
  final CabinClass cabin;

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => RouteTicket(
    flight: flight,
    fare: flight.fareFor(cabin),
    cabin: cabin,
    fareLabel: 'BEST FARE',
    onTap: onTap,
  );
}
