import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/app_icon_mark.dart';
import '../../core/widgets/brand_tab_page.dart';
import '../../core/widgets/gradient_app_bar.dart';
import '../flight_status/flight_status_screen.dart';
import '../home/home_screen.dart';
import '../profile/profile_screen.dart';
import '../scan/scan_screen.dart';
import '../trips/my_flights_screen.dart';
import 'widgets/premium_bottom_nav.dart';

class RootScaffold extends StatefulWidget {
  const RootScaffold({super.key});

  @override
  State<RootScaffold> createState() => _RootScaffoldState();
}

class _RootScaffoldState extends State<RootScaffold>
    with SingleTickerProviderStateMixin {
  int _index = 0;

  /// The inner tab the shared bar last showed, so it fades out to Home still
  /// reading what it said rather than going blank first.
  int _lastTab = 1;

  /// One tab switch: the page's fade, and Home's band easing between its
  /// panel and the shared bar.
  static const Duration _switch = Duration(milliseconds: 320);

  /// How far Home is on screen: 1 Home, 0 one of the inner tabs.
  ///
  /// Home is the one tab with a header of its own, so it is not swapped in
  /// and out with the others. It stays built — its scroll and its search are
  /// where they were left, and its entrance plays once — and this hands the
  /// top of the screen between its panel and the shared bar: the panel eases
  /// to the bar's height as the bar fades in over it, and back. Both are
  /// opaque brand blue in the same place, so the top of the screen never
  /// moves and never shows through.
  late final AnimationController _home = AnimationController(
    vsync: this,
    duration: _switch,
    value: 1,
  )..addStatusListener(_homeSettled);

  late final Animation<double> _homeShown = CurvedAnimation(
    parent: _home,
    curve: Curves.easeOutCubic,
    reverseCurve: Curves.easeInCubic,
  );

  /// The shared bar takes the other half of the hand-over from Home's
  /// lettering: it fades in once Home's has gone, out before Home's returns,
  /// and is fully there by the time Home is fully gone.
  late final Animation<double> _barShown = ReverseAnimation(
    _homeShown,
  ).drive(CurveTween(curve: const Interval(0.5, 1)));

  /// Home goes offstage once it has handed over completely.
  void _homeSettled(AnimationStatus status) {
    if (status.isDismissed && mounted) setState(() {});
  }

  /// The inner tabs built so far. A tab is built once and then kept — its
  /// scroll and its state where they were left — so switching only fades
  /// between pages that already exist instead of building one mid-switch.
  final Set<int> _built = {};

  /// After Home has settled in, the inner tabs are built quietly offstage,
  /// one at a time, so even the first visit to each is a plain cross-fade.
  void _prebuildTabs() {
    for (final (int i, int tab) in [1, 2, 3].indexed) {
      _prebuild.add(
        Timer(Duration(milliseconds: 1600 + i * 450), () {
          if (mounted && !_built.contains(tab)) {
            setState(() => _built.add(tab));
          }
        }),
      );
    }
  }

  final List<Timer> _prebuild = [];

  @override
  void initState() {
    super.initState();
    _prebuildTabs();
  }

  @override
  void dispose() {
    for (final Timer timer in _prebuild) {
      timer.cancel();
    }
    _home.dispose();
    super.dispose();
  }

  void _select(int index) {
    if (index == _index) return;
    setState(() {
      _index = index;
      if (index != 0) {
        _lastTab = index;
        _built.add(index);
      }
    });
    if (index == 0) {
      _home.forward();
    } else {
      _home.reverse();
    }
  }

  /// The scan button opens the camera: a booking QR opens the trip, a
  /// flight number its live status — and the next boarding pass is one tap
  /// from there.
  void _openScanner() {
    HapticFeedback.selectionClick();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => const ScanScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // On screen, or still handing over to the shared bar.
    final bool homeOn = _index == 0 || !_home.isDismissed;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Every tab runs a brand-gradient header to the very top edge, so the
      // clock, wifi and battery are white throughout.
      value: SystemUiOverlayStyle.light,
      // The tabs' glass — the header bell, the shared bar's action and the
      // tab bar — all sits over the same page, so it shares one sample of it.
      child: BackdropGroup(
        child: Scaffold(
          backgroundColor: AppColors.canvas,
          extendBody: true,
          body: Stack(
            children: [
              // The inner tabs: only the page changes as they change — it
              // fades and lifts in under a bar that stays exactly where it is.
              // Each is built once and kept, offstage while it is not shown.
              for (final int tab in const [1, 2, 3])
                if (_built.contains(tab))
                  Positioned.fill(
                    // Every layer is keyed, so a tab joining the stack later
                    // never shuffles Home or the bar into another layer's
                    // element — which would rebuild Home from scratch.
                    key: ValueKey('tab-$tab'),
                    child: _InnerTab(
                      shown: _index == tab,
                      duration: _switch,
                      child: TabBarHost(
                        child: AppBackground(
                          child: switch (tab) {
                            1 => const MyFlightsScreen(),
                            2 => const FlightStatusScreen(),
                            _ => const ProfileScreen(),
                          },
                        ),
                      ),
                    ),
                  ),
              // Home, over them: its page fades with [_homeShown] and its
              // panel eases into the shared bar's place, never leaving the top
              // of the screen bare. Out of sight it is kept, not rebuilt.
              Positioned.fill(
                key: const ValueKey('home'),
                child: TickerMode(
                  enabled: homeOn,
                  child: Offstage(
                    offstage: !homeOn,
                    child: IgnorePointer(
                      ignoring: _index != 0,
                      child: TabPresence(
                        animation: _homeShown,
                        child: const HomeScreen(),
                      ),
                    ),
                  ),
                ),
              ),
              // The one bar the three inner tabs share. Between them it never
              // moves, just its title and action change; to and from Home it
              // cross-fades with Home's panel, which sits under it at the same
              // height by the time it is fully there.
              Positioned(
                key: const ValueKey('bar'),
                top: 0,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  ignoring: _index == 0,
                  child: FadeTransition(
                    opacity: _barShown,
                    child: _TabBar(tab: _index == 0 ? _lastTab : _index),
                  ),
                ),
              ),
            ],
          ),
          bottomNavigationBar: PremiumBottomNav(
            index: _index,
            onChanged: _select,
            onCenterTap: _openScanner,
          ),
        ),
      ),
    );
  }
}

/// One inner tab, kept alive: it fades and lifts in when [shown] and out
/// when not, and once fully out it goes offstage with its tickers paused —
/// still built, so coming back to it builds nothing.
class _InnerTab extends StatefulWidget {
  const _InnerTab({
    required this.shown,
    required this.duration,
    required this.child,
  });

  final bool shown;
  final Duration duration;
  final Widget child;

  @override
  State<_InnerTab> createState() => _InnerTabState();
}

class _InnerTabState extends State<_InnerTab>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shown = AnimationController(
    vsync: this,
    duration: widget.duration,
    value: widget.shown ? 1 : 0,
  )..addStatusListener((_) => setState(() {}));

  late final Animation<double> _opacity = CurvedAnimation(
    parent: _shown,
    curve: Curves.easeOutCubic,
  );

  late final Animation<Offset> _lift = Tween<Offset>(
    begin: const Offset(0, 0.02),
    end: Offset.zero,
  ).animate(_opacity);

  @override
  void didUpdateWidget(_InnerTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.shown == oldWidget.shown) return;
    if (widget.shown) {
      _shown.forward();
    } else {
      _shown.reverse();
    }
  }

  @override
  void dispose() {
    _shown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool away = _shown.isDismissed && !widget.shown;
    return Offstage(
      offstage: away,
      child: TickerMode(
        enabled: !away,
        child: IgnorePointer(
          ignoring: !widget.shown,
          child: FadeTransition(
            opacity: _opacity,
            child: SlideTransition(position: _lift, child: widget.child),
          ),
        ),
      ),
    );
  }
}

/// The shared bar for the inner tabs: each tab names its own title and
/// action, and the action cross-fades as the tab changes.
class _TabBar extends StatelessWidget {
  const _TabBar({required this.tab});

  final int tab;

  @override
  Widget build(BuildContext context) {
    final (String title, Widget action) = switch (tab) {
      1 => (MyFlightsScreen.barTitle, MyFlightsScreen.barAction(context)),
      2 => (FlightStatusScreen.barTitle, FlightStatusScreen.barAction(context)),
      _ => (ProfileScreen.barTitle, ProfileScreen.barAction(context)),
    };

    return GradientAppBar(
      title: title,
      showBack: false,
      // The app's own mark where a pushed screen has its back arrow.
      leading: const AppIconMark(),
      trailing: AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        child: KeyedSubtree(key: ValueKey(tab), child: action),
      ),
    );
  }
}
