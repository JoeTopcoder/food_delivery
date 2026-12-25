import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/icon_tile.dart';
import '../../../core/widgets/press_effect.dart';

/// A white page card on the canvas, held off it by the canvas hairline.
class BookingCard extends StatelessWidget {
  const BookingCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: AppColors.cardBorder,
      ),
      child: child,
    );
  }
}

/// The line that opens a card: an icon well, a heading and what it is for,
/// and an optional action on the right.
class CardHeading extends StatelessWidget {
  const CardHeading({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final IconData icon;

  /// "Contact details"
  final String title;

  /// "We send your e-tickets here"
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconTile(
          icon: icon,
          size: 40,
          iconSize: 18,
          background: AppColors.primarySoft,
          foreground: AppColors.primary,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.25,
                  color: AppColors.ink,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppColors.inkFaint,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 10), trailing!],
      ],
    );
  }
}

/// A small white pill action — "Edit", "Saved", "Change".
class PillAction extends StatelessWidget {
  const PillAction({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
  });

  final String label;
  final IconData? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: onTap,
      scale: 0.92,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(100),
          border: Border.all(color: AppColors.line),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: AppColors.primary),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              maxLines: 1,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.1,
                color: AppColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A tick box and the sentence it agrees to. The box goes solid brand blue
/// when ticked — "chosen", said the one way the app says it.
class TickRow extends StatelessWidget {
  const TickRow({
    super.key,
    required this.checked,
    required this.label,
    required this.onChanged,
    this.error = false,
  });

  final bool checked;
  final String label;
  final ValueChanged<bool> onChanged;

  /// Outlined red when the box has to be ticked to go on and is not.
  final bool error;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onChanged(!checked);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: checked ? AppColors.primary : AppColors.surface,
                borderRadius: BorderRadius.circular(7),
                border: Border.all(
                  color: checked
                      ? AppColors.primary
                      : error
                      ? AppColors.danger
                      : AppColors.lineOnCanvas,
                  width: 1.4,
                ),
              ),
              child: checked
                  ? const Icon(
                      Icons.check_rounded,
                      size: 15,
                      color: Colors.white,
                    )
                  : null,
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.35,
                    fontWeight: FontWeight.w500,
                    letterSpacing: -0.05,
                    color: error ? AppColors.danger : AppColors.inkMuted,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Initials in a brand disc — a traveller with no photo, which is every
/// traveller but the one signed in.
class InitialsDisc extends StatelessWidget {
  const InitialsDisc({
    super.key,
    required this.initials,
    this.size = 40,
    this.solid = false,
  });

  /// "MK"
  final String initials;
  final double size;

  /// Solid brand blue with white letters; otherwise the soft brand well.
  final bool solid;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: solid ? AppColors.primary : AppColors.primarySoft,
      ),
      child: Text(
        initials.isEmpty ? '?' : initials,
        maxLines: 1,
        style: TextStyle(
          fontSize: size * 0.34,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.1,
          color: solid ? Colors.white : AppColors.primary,
        ),
      ),
    );
  }
}

/// A short note at the foot of the screen, in ink. [aboveBar] lifts it clear
/// of a pinned checkout bar, so it never covers the button it is about.
void showBookingSnack(
  BuildContext context,
  String message, {
  bool aboveBar = false,
}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.ink,
        // Flat, like every other surface: the default lift drew a dark ring
        // round the pill.
        elevation: 0,
        margin: EdgeInsets.fromLTRB(20, 0, 20, aboveBar ? 104 : 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        content: Text(message, style: const TextStyle(color: Colors.white)),
      ),
    );
}
