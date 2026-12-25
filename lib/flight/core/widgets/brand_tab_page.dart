import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'app_icon_mark.dart';
import 'glass/app_glass.dart';
import 'gradient_app_bar.dart';

/// The frame for a main tab — My Flights, Status, Profile: the same compact
/// gradient bar the pushed screens wear, with the title centred and the tab's
/// one action on the right, and the page scrolling underneath.
///
/// Home keeps its own taller panel with the search card riding over it; the
/// other tabs are plain on purpose, so the content starts high and the bar
/// reads as part of the chrome rather than as a headline.
///
/// [children] run down the page inside a [gutter]; pass 0 for anything that
/// wants to run edge to edge, and pad the rest with `PageGutter`.
class BrandTabPage extends StatelessWidget {
  const BrandTabPage({
    super.key,
    required this.title,
    required this.children,
    this.action,
    this.gutter = 20,
  });

  /// "My Flights"
  final String title;

  /// A [BrandTabAction] on the right of the bar, level with the title.
  final Widget? action;

  final List<Widget> children;
  final double gutter;

  @override
  Widget build(BuildContext context) {
    final double bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final double topInset = MediaQuery.viewPaddingOf(context).top;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // The bar runs under the status bar, so the clock goes white.
      value: SystemUiOverlayStyle.light,
      child: Column(
        children: [
          // Under the root's tab bar only the room for it is left — the bar
          // itself stays put while the tabs change beneath it.
          if (TabBarHost.of(context))
            SizedBox(height: topInset + GradientAppBar.rowExtent)
          else
            GradientAppBar(
              title: title,
              trailing: action,
              showBack: false,
              leading: const AppIconMark(),
            ),
          Expanded(
            child: ListView(
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              // A page with a search field on it puts the keyboard away as
              // soon as the traveller scrolls to read what came back.
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              // Clear of the floating tab bar at the foot.
              padding: EdgeInsets.fromLTRB(
                gutter,
                18,
                gutter,
                bottomInset + 110,
              ),
              children: children,
            ),
          ),
        ],
      ),
    );
  }
}

/// Placed by the root over the tabs it draws one shared bar for. A
/// [BrandTabPage] inside it leaves out its own bar and keeps only the room
/// for it, so switching tabs changes the page and not the chrome.
class TabBarHost extends InheritedWidget {
  const TabBarHost({super.key, required super.child});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TabBarHost>() != null;

  @override
  bool updateShouldNotify(TabBarHost oldWidget) => false;
}

/// Placed by the root around Home, the one tab that draws its own header:
/// how far Home is on screen while the tabs switch — 1 showing, 0 handed over
/// to the shared bar.
///
/// Home runs its page's fade on it and eases its blue band between its own
/// panel and the shared bar's height with it, so the top of the screen is
/// never taken away and never moves; only what is written on it changes.
///
/// Anywhere else — a screen pumped on its own — it reads as fully shown.
class TabPresence extends InheritedWidget {
  const TabPresence({super.key, required this.animation, required super.child});

  final Animation<double> animation;

  static Animation<double> of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TabPresence>()?.animation ??
      kAlwaysCompleteAnimation;

  @override
  bool updateShouldNotify(TabPresence oldWidget) =>
      animation != oldWidget.animation;
}

/// A frosted circle for the tab bar — the same glass as the back arrow on
/// the pushed screens, with an optional dot for something new behind it.
class BrandTabAction extends StatelessWidget {
  const BrandTabAction({
    super.key,
    required this.icon,
    this.onTap,
    this.tooltip,
    this.showDot = false,
  });

  final IconData icon;
  final VoidCallback? onTap;

  /// Read out by screen readers.
  final String? tooltip;

  /// A small gold dot — something new behind the button.
  final bool showDot;

  static const double size = 44;

  @override
  Widget build(BuildContext context) {
    // Clear glass on the brand gradient, with a white icon.
    return GlassCircleButton(
      icon: icon,
      onTap: onTap,
      size: size,
      iconSize: 19,
      dark: true,
      showDot: showDot,
      semanticLabel: tooltip,
    );
  }
}
