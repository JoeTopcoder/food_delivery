import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_icons.dart';
import 'circle_icon_button.dart';
import 'gradient_app_bar.dart';

/// Back arrow + centered title, on light ground, on the night surfaces
/// ([onDark]), or on the brand gradient (inside [OnBrand]).
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.onBack,
    this.trailing,
    this.onDark = false,
    this.showBack = true,
    this.leading,
  });

  final String title;
  final VoidCallback? onBack;
  final Widget? trailing;
  final bool onDark;

  /// Off for a tab's own header, which has nowhere to go back to. The slot is
  /// still held, so the title stays centred on the screen.
  final bool showBack;

  /// What sits in the back arrow's slot when there is no back — the app's
  /// mark on a tab's bar. Set from the slot's left edge and centred on its
  /// height, level with the title; it may run wider than the slot, which
  /// still only holds the arrow's width so the title stays centred.
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final bool light = onDark || OnBrand.of(context);
    final foreground = light ? Colors.white : AppColors.ink;

    return Row(
      children: [
        if (showBack)
          CircleIconButton(
            icon: AppIcons.back,
            onTap: onBack ?? () => Navigator.of(context).maybePop(),
            // Glass: clear with a white arrow on the brand gradient or a
            // night page, frosted with a dark one on the canvas.
            dark: light,
            size: 44,
            iconSize: 19,
          )
        else
          SizedBox(
            width: 44,
            height: 44,
            child: leading == null
                ? null
                : OverflowBox(
                    maxWidth: double.infinity,
                    maxHeight: double.infinity,
                    alignment: Alignment.centerLeft,
                    child: leading,
                  ),
          ),
        Expanded(
          // A bar that stays put while its page changes under it — the tab
          // bar — swaps its title with a short cross-fade, not a jump.
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: Text(
              title,
              key: ValueKey(title),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.15,
                color: foreground,
              ),
            ),
          ),
        ),
        SizedBox(
          width: 44,
          height: 44,
          child: trailing ?? const SizedBox.shrink(),
        ),
      ],
    );
  }
}
