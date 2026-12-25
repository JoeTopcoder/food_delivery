import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import 'app_background.dart';
import 'gradient_app_bar.dart';

/// The frame for a screen one step in — a detail, a form, a list: the
/// gradient bar across the top, the light canvas wash under it, a scrolling
/// body and, optionally, a bar pinned to the foot of the screen.
///
/// [children] run full-bleed so a horizontal strip can scroll to the edge of
/// the screen; wrap anything that wants the page gutter in a [PageGutter].
class FeaturePage extends StatelessWidget {
  const FeaturePage({
    super.key,
    required this.title,
    required this.children,
    this.trailing,
    this.bottomBar,
    this.onBack,
  });

  final String title;
  final List<Widget> children;

  /// A 44pt [CircleIconButton] on the right of the header.
  final Widget? trailing;

  /// Pinned to the foot of the screen — usually a [CheckoutBar].
  final Widget? bottomBar;

  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final double bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // The bar runs under the status bar, so the clock goes white.
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        body: AppBackground(
          child: Column(
            children: [
              GradientAppBar(title: title, onBack: onBack, trailing: trailing),
              Expanded(
                child: ListView(
                  physics: const BouncingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics(),
                  ),
                  padding: EdgeInsets.only(
                    top: 18,
                    bottom: bottomBar == null ? bottomInset + 28 : 28,
                  ),
                  children: children,
                ),
              ),
              ?bottomBar,
            ],
          ),
        ),
      ),
    );
  }
}

/// Standard 20pt page gutter.
class PageGutter extends StatelessWidget {
  const PageGutter({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: child,
  );
}

/// The block that opens a [FeaturePage]: a small line of context, the
/// headline, and an optional sentence under it — "4 Sep · GA 402", "DPS–CGK",
/// "Boeing 737-800".
class PageIntro extends StatelessWidget {
  const PageIntro({
    super.key,
    required this.title,
    this.overline,
    this.subtitle,
  });

  final String title;
  final String? overline;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (overline != null) ...[
          Text(overline!, style: text.labelSmall),
          const SizedBox(height: 4),
        ],
        Text(title, style: text.headlineMedium),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(subtitle!, style: text.bodyMedium),
        ],
      ],
    );
  }
}
