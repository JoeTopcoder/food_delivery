import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';

import 'core/theme/app_theme.dart';
import 'data/account_store.dart';
import 'features/root/root_scaffold.dart';

/// Embedded entry point for the bundled flight-booking UI (`lib/flight`).
///
/// The flight app was authored as a standalone application with its own
/// `MaterialApp`, theme and fonts. Here it is embedded as a single tab inside
/// the customer app, so this widget supplies the two things the standalone
/// `MaterialApp` used to provide:
///
///  * its own [Theme] (Plus Jakarta Sans + the flight colour scheme), so the
///    flight screens render exactly as designed rather than inheriting the
///    HotBite theme; and
///  * its own [Navigator], so every `Navigator.push` the flight screens make
///    (fare, seat, checkout, tickets…) stays *inside* this tab and the flight
///    world keeps its own back stack.
///
/// It enters directly at [RootScaffold], skipping the standalone splash and
/// login screens.
class FlightModule extends StatefulWidget {
  const FlightModule({super.key});

  @override
  State<FlightModule> createState() => _FlightModuleState();
}

class _FlightModuleState extends State<FlightModule> {
  @override
  void initState() {
    super.initState();
    // The glass shaders power the flight nav bar and its round buttons; warm
    // them so they are real glass the first time the tab is shown.
    unawaited(LiquidGlass.precache());
    // Load the signed-in traveller's saved profile + preferences from Supabase
    // so the Profile tab shows them (and, with none saved, the real account's
    // name and email rather than the demo identity).
    unawaited(AccountStore.instance.hydrate());
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AppTheme.light,
      child: Navigator(
        onGenerateRoute: (settings) => MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const RootScaffold(),
        ),
      ),
    );
  }
}
