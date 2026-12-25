import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import 'primary_button.dart';

/// The bar pinned to the foot of a booking screen: what it comes to on the
/// left, the call to action on the right.
///
/// [onAction] left null greys the button back and stops it answering — the
/// caption is where the screen says what is still missing.
class CheckoutBar extends StatelessWidget {
  const CheckoutBar({
    super.key,
    required this.title,
    required this.caption,
    required this.actionLabel,
    this.onAction,
    this.actionIcon,
  });

  /// "$248.00" — the total, usually.
  final String title;

  /// "2 nights · 1 room", or "Pick a room to continue".
  final String caption;

  final String actionLabel;
  final VoidCallback? onAction;
  final IconData? actionIcon;

  @override
  Widget build(BuildContext context) {
    final double bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    return Container(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 16 + bottomInset),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: AppColors.cardBorder,
      ),
      child: Row(
        children: [
          // Flexes so a long summary line never pushes the button off-screen.
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  layoutBuilder: (current, previous) => Stack(
                    alignment: Alignment.centerLeft,
                    children: [...previous, ?current],
                  ),
                  child: Text(
                    title,
                    key: ValueKey(title),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.45,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: AppColors.inkFaint,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          AnimatedOpacity(
            duration: const Duration(milliseconds: 200),
            opacity: onAction == null ? 0.45 : 1,
            child: PrimaryButton(
              label: actionLabel,
              icon: actionIcon,
              onTap: onAction,
            ),
          ),
        ],
      ),
    );
  }
}
