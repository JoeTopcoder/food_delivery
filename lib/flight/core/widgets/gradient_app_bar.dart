import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import 'glass/app_glass.dart';
import 'page_header.dart';

/// Marks a stretch of the tree as sitting on the brand gradient, so the
/// controls inside it — a [CircleIconButton] left at its default colours, the
/// [PageHeader] title — turn to white glass on their own rather than every
/// screen restyling its header buttons by hand.
class OnBrand extends InheritedWidget {
  const OnBrand({super.key, required super.child});

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<OnBrand>() != null;

  @override
  bool updateShouldNotify(OnBrand oldWidget) => false;
}

/// The bar across the top of a pushed screen: the splash's sky in a strip —
/// midnight under the status bar lifting into royal blue — with the back
/// arrow, the title and any action in white glass.
///
/// It is the folded form of the tab headers, so going one screen deeper
/// keeps the same band across the top rather than dropping to a grey page.
/// [bottom] rides inside the band under the title row, for a step strip or a
/// search field that belongs to the bar.
class GradientAppBar extends StatelessWidget {
  const GradientAppBar({
    super.key,
    required this.title,
    this.onBack,
    this.trailing,
    this.bottom,
    this.showBack = true,
    this.leading,
  });

  final String title;
  final VoidCallback? onBack;

  /// Off for a tab's own bar — see [PageHeader.showBack].
  final bool showBack;

  /// In the back arrow's place when [showBack] is off — the app icon on a
  /// tab's bar.
  final Widget? leading;

  /// A 44pt [CircleIconButton] on the right — it turns to glass by itself.
  final Widget? trailing;

  final Widget? bottom;

  /// The bar's height under the status bar, without a [bottom]: the 44pt
  /// row and the padding round it. For a page that leaves room for a bar
  /// drawn somewhere else.
  static const double rowExtent = 8 + 44 + 14;

  /// The rounding on the bar's two bottom corners.
  static const double cornerRadius = 26;

  @override
  Widget build(BuildContext context) {
    final double topInset = MediaQuery.viewPaddingOf(context).top;

    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: AppColors.brandGradient,
        borderRadius: BorderRadius.vertical(
          bottom: Radius.circular(cornerRadius),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, topInset + 8, 20, 14),
        // One layer of glass for the bar's buttons — back and action — that
        // lives as long as the bar does, so a tab swapping its action button
        // never sets up new glass mid-switch.
        child: AppGlass.layer(
          dark: true,
          child: OnBrand(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                PageHeader(
                  title: title,
                  onBack: onBack,
                  trailing: trailing,
                  showBack: showBack,
                  leading: leading,
                ),
                if (bottom != null) ...[const SizedBox(height: 12), bottom!],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
