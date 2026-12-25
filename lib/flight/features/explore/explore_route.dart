import 'package:material_ui/material_ui.dart';

import 'explore_screen.dart';

/// The way into the explorer: the page swells up out of the banner rather than
/// sliding in from the side, so opening it reads as zooming into the map
/// instead of stepping sideways through the app.
class ExploreRoute extends PageRouteBuilder<void> {
  ExploreRoute()
    : super(
        transitionDuration: const Duration(milliseconds: 440),
        reverseTransitionDuration: const Duration(milliseconds: 280),
        pageBuilder: (_, _, _) => const ExploreScreen(),
        transitionsBuilder: (context, animation, _, child) {
          final Animation<double> eased = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return FadeTransition(
            opacity: eased,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.93, end: 1).animate(eased),
              child: child,
            ),
          );
        },
      );
}
