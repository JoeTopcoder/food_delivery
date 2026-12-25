import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Opens [AppSheet] as a modal: the picker every screen uses, from airports
/// to guests to vehicle classes.
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required String title,
  String? subtitle,
  Widget? header,
  required List<Widget> children,
  Widget? footer,
}) => showModalBottomSheet<T>(
  context: context,
  backgroundColor: Colors.transparent,
  // Long lists grow and scroll instead of clipping the last few.
  isScrollControlled: true,
  builder: (_) => AppSheet(
    title: title,
    subtitle: subtitle,
    header: header,
    footer: footer,
    children: children,
  ),
);

/// The app's bottom sheet: full width and flush on the bottom of the screen,
/// its top corners rounded, with a grabber, a title, and a list that scrolls
/// once it outgrows the sheet. The bottom padding takes in the home-indicator
/// inset, so the last row is never sat under it.
///
/// Built as a widget as well as behind [showAppSheet] so a sheet with state of
/// its own — a search field filtering the list under it — can wrap the frame
/// in its own [StatefulWidget].
class AppSheet extends StatelessWidget {
  const AppSheet({
    super.key,
    required this.title,
    required this.children,
    this.subtitle,
    this.header,
    this.footer,
  });

  final String title;
  final String? subtitle;

  /// Pinned between the title and the list — a search field, a toggle.
  final Widget? header;

  final List<Widget> children;

  /// Pinned under the list — an "Apply" button.
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final double keyboard = MediaQuery.viewInsetsOf(context).bottom;
    // Zero while the keyboard is up — it already covers the home indicator.
    final double safeBottom = MediaQuery.paddingOf(context).bottom;

    return Padding(
      // Rides up over the keyboard rather than hiding its list behind it.
      padding: EdgeInsets.only(bottom: keyboard),
      child: Container(
        width: double.infinity,
        // With a footer the sheet ends in it, clear of the home indicator.
        // Without one the list runs right to the bottom edge, and its own
        // last padding lifts the final row above the indicator instead.
        padding: EdgeInsets.fromLTRB(
          20,
          14,
          20,
          footer == null ? 0 : 20 + safeBottom,
        ),
        constraints: BoxConstraints(
          maxHeight: (MediaQuery.sizeOf(context).height - keyboard) * 0.82,
        ),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.line,
                  borderRadius: BorderRadius.circular(100),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(subtitle!, style: Theme.of(context).textTheme.bodyMedium),
            ],
            const SizedBox(height: 14),
            if (header != null) ...[header!, const SizedBox(height: 14)],
            Flexible(
              child: ListView(
                shrinkWrap: true,
                physics: const BouncingScrollPhysics(),
                padding: EdgeInsets.only(
                  bottom: footer == null ? safeBottom + 12 : 0,
                ),
                children: children,
              ),
            ),
            if (footer != null) ...[const SizedBox(height: 8), footer!],
          ],
        ),
      ),
    );
  }
}

/// One choice in an [AppSheet]. Every row looks the same; the live one is
/// marked by a tick alone — no fill or outline of its own.
class SheetOption extends StatelessWidget {
  const SheetOption({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.subtitle,
    this.trailing,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final String? subtitle;

  /// Shown before the tick — a price, a count.
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: 16,
            vertical: subtitle == null ? 16 : 13,
          ),
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.line),
          ),
          child: Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: AppColors.ink),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: AppColors.inkFaint,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 10),
                Text(
                  trailing!,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.15,
                    color: AppColors.ink,
                  ),
                ),
              ],
              if (selected) ...[const SizedBox(width: 10), const SheetTick()],
            ],
          ),
        ),
      ),
    );
  }
}

/// The tick that marks the live row in a sheet: a solid brand disc with a
/// white check, the one thing that tells it from its neighbours.
class SheetTick extends StatelessWidget {
  const SheetTick({super.key, this.size = 22});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppColors.primary,
        shape: BoxShape.circle,
      ),
      child: Icon(Icons.check_rounded, size: size * 0.68, color: Colors.white),
    );
  }
}
