import 'package:material_ui/material_ui.dart';
import 'package:lottie/lottie.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/frosted_loader.dart';
import '../../models/models.dart';
import 'duffel_results_screen.dart';

/// The hold between tapping Search and the results opening: a boarding pass
/// being written out over a frosted copy of the page, and then the flights.
///
/// A transparent route rather than an overlay inside the home page, so the
/// glass covers the tab bar too — a blur that stops short of the bar reads as
/// a panel dropped on the page rather than as the whole app working. The route
/// replaces itself with the results, so going back from those lands on home.
class SearchingRoute extends PageRouteBuilder<void> {
  SearchingRoute({required TripQuery query})
    : super(
        opaque: false,
        barrierDismissible: false,
        transitionDuration: const Duration(milliseconds: 240),
        reverseTransitionDuration: const Duration(milliseconds: 160),
        pageBuilder: (context, animation, _) => FadeTransition(
          opacity: animation,
          child: _Searching(query: query),
        ),
      );
}

/// The results, dissolving up through the glass rather than sliding in from
/// the side.
///
/// `pushReplacement` holds the loader underneath until this has finished
/// arriving, so the two cross over: the frosted page is still there while the
/// flights fade up and lift the last of the way in.
PageRouteBuilder<void> _resultsRoute(TripQuery query) => PageRouteBuilder<void>(
  transitionDuration: const Duration(milliseconds: 460),
  reverseTransitionDuration: const Duration(milliseconds: 260),
  // One-way, round-trip and multi-city all go through live Duffel results now
  // (Duffel offer requests take one slice per leg).
  pageBuilder: (_, _, _) => DuffelResultsScreen(query: query),
  transitionsBuilder: (context, animation, _, child) {
    final Animation<double> eased = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeIn,
    );
    return FadeTransition(
      opacity: eased,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.035),
          end: Offset.zero,
        ).animate(eased),
        child: child,
      ),
    );
  },
);

class _Searching extends StatelessWidget {
  const _Searching({required this.query});

  final TripQuery query;

  static const String asset = 'assets/flight/images/flight ticket.json';

  /// The composition ships in its designer's palette: a cyan boarding pass and
  /// a red-orange aircraft. The pass takes the brand blue and the aircraft
  /// goes to ink, so the hold matches the screen it opens.
  ///
  /// Keyed by the group names After Effects exported, which is the only handle
  /// the file gives — [ValueDelegate] matches on those names.
  static final LottieDelegates delegates = LottieDelegates(
    values: [
      for (final layer in const [
        'Plane contornos',
        'Plane contornos 2 Comp. 1',
      ])
        ValueDelegate.color([layer, '**'], value: AppColors.ink),
      for (final group in const ['Grupo 4', 'Grupo 5'])
        ValueDelegate.color([
          'Ticket_1 contornos',
          group,
          '**',
        ], value: AppColors.primary),
      for (final group in const ['Grupo 1', 'Grupo 5', 'Grupo 6'])
        ValueDelegate.color([
          'Ticket_2 contornos',
          group,
          '**',
        ], value: AppColors.primary),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return FrostedLoader(
      asset: asset,
      box: const Size(340, 150),
      title: 'Searching flights',
      subtitle: query.isMultiCity
          ? '${query.itinerary} · ${query.legs.length} flights'
          : '${query.from.code} → ${query.to.code} · '
                '${Fmt.dayMonth(query.date)}',
      delegates: delegates,
      onDone: () => Navigator.of(context).pushReplacement(_resultsRoute(query)),
    );
  }
}
