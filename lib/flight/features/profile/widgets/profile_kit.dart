import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/icon_tile.dart';
import '../../../core/widgets/press_effect.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/soft_tag.dart';
import '../../auth/widgets/auth_field.dart';
import '../data/passport_rules.dart';

/// The small parts every account page is built from: white cards, menu
/// rows, switches, labelled fields, the save bar and the confirmations.
///
/// Gathered in one place so eleven pages say "row", "save" and "are you
/// sure?" the same way.

/// Pushes a profile page. A toast still showing from the last one is
/// cleared first — left up, it would float over the new page's own bar.
Future<T?> openPage<T>(BuildContext context, Widget page) {
  ScaffoldMessenger.of(context).hideCurrentSnackBar();
  return Navigator.of(
    context,
  ).push<T>(MaterialPageRoute<T>(builder: (_) => page));
}

// ── Surfaces ────────────────────────────────────────────────────────────────

/// A white card on the canvas, set off by the canvas hairline.
class ProfileCard extends StatelessWidget {
  const ProfileCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.radius = 24,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(radius),
        border: AppColors.cardBorder,
      ),
      child: child,
    );
  }
}

/// A heading over a block of a page — "Passport", "Signed-in devices" — with
/// an optional line under it saying what the block is for.
class BlockHeading extends StatelessWidget {
  const BlockHeading({super.key, required this.title, this.caption});

  final String title;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        if (caption != null) ...[
          const SizedBox(height: 3),
          Text(
            caption!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      ],
    );
  }
}

/// The title at the top of a white card — "Your name", "Passport" — set at
/// card-heading size, with an optional line of help under it.
class CardHeading extends StatelessWidget {
  const CardHeading({super.key, required this.title, this.caption});

  final String title;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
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
              letterSpacing: -0.2,
              color: AppColors.ink,
            ),
          ),
          if (caption != null) ...[
            const SizedBox(height: 3),
            Text(
              caption!,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.4,
                fontWeight: FontWeight.w500,
                color: AppColors.inkMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Menu rows ───────────────────────────────────────────────────────────────

/// Rows stacked in one white card, split by inset hairlines.
class MenuGroup extends StatelessWidget {
  const MenuGroup({
    super.key,
    required this.children,
    this.alignDividers = false,
  });

  final List<Widget> children;

  /// Starts each hairline under the labels rather than under the icons, the
  /// way a grouped iOS list does — for lists of [MenuRow]s that all carry an
  /// icon, where the wells then read as one column down the card.
  final bool alignDividers;

  /// Where a [MenuRow]'s label starts, inside the card's own padding.
  static const double _labelInset = 12 + 38 + 13;

  @override
  Widget build(BuildContext context) {
    final Widget divider = alignDividers
        ? const Padding(
            padding: EdgeInsets.only(left: _labelInset, right: 14),
            child: Divider(height: 1, thickness: 1, color: AppColors.line),
          )
        : const InsetDivider();

    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(26),
        border: AppColors.cardBorder,
      ),
      child: Column(
        children: [
          for (int i = 0; i < children.length; i++) ...[
            children[i],
            if (i != children.length - 1) divider,
          ],
        ],
      ),
    );
  }
}

/// The hairline between two rows of a card, held off its edges.
class InsetDivider extends StatelessWidget {
  const InsetDivider({super.key, this.indent = 14});

  final double indent;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: indent),
      child: const Divider(height: 1, thickness: 1, color: AppColors.line),
    );
  }
}

/// One line of a [MenuGroup]: an icon well, the label (and a line under it),
/// then either a value and a chevron or a control of its own.
///
/// The whole row is the target — a row carrying a switch flips it from
/// anywhere along its length, not only from the 51pt thumb.
class MenuRow extends StatelessWidget {
  const MenuRow({
    super.key,
    required this.icon,
    required this.label,
    this.onTap,
    this.subtitle,
    this.value,
    this.trailing,
    this.danger = false,
    this.accent = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  /// Sets the icon in a brand-tinted well — for the profile tab's lists,
  /// where every row is a way into a page rather than a setting in place.
  final bool accent;

  /// "Delays, gate changes and cancellations"
  final String? subtitle;

  /// "2 cards" — set before the chevron.
  final String? value;

  /// Replaces the value and the chevron — a switch, a tag.
  final Widget? trailing;
  final bool danger;

  /// How wide [text] sets on one line at the current text size.
  static double _measure(BuildContext context, String text, TextStyle style) {
    final TextPainter painter = TextPainter(
      text: TextSpan(
        text: text,
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      maxLines: 1,
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final double width = painter.width;
    painter.dispose();
    return width;
  }

  @override
  Widget build(BuildContext context) {
    final Color color = danger ? AppColors.danger : AppColors.ink;

    return PressEffect(
      onTap: onTap,
      scale: 0.985,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Row(
          children: [
            IconTile(
              icon: icon,
              background: danger
                  ? AppColors.danger.withValues(alpha: 0.1)
                  : (accent ? AppColors.primarySoft : AppColors.surfaceAlt),
              foreground: accent && !danger ? AppColors.primary : color,
            ),
            const SizedBox(width: 13),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  final TextStyle labelStyle = TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.15,
                    color: color,
                  );
                  // The label is what the row is; the value is a hint about
                  // it. So the value only gets what the label leaves, and
                  // gives way altogether before the label would truncate.
                  final double room = trailing != null || value == null
                      ? 0
                      : box.maxWidth -
                            10 -
                            _measure(context, label, labelStyle);
                  // Shown whole, or cut no shorter than a word's worth — a
                  // stub like "US…" says nothing and is left off instead.
                  const TextStyle valueStyle = TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: AppColors.inkFaint,
                  );
                  final bool showValue =
                      value != null &&
                      room >=
                          _measure(context, value!, valueStyle).clamp(0, 64);

                  return Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              label,
                              // A switch leaves no room for a value, so a
                              // long label may take a second line instead.
                              maxLines: trailing == null ? 1 : 2,
                              overflow: TextOverflow.ellipsis,
                              style: labelStyle,
                            ),
                            if (subtitle != null) ...[
                              const SizedBox(height: 2),
                              Text(
                                subtitle!,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  height: 1.35,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.inkFaint,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (showValue) ...[
                        const SizedBox(width: 10),
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: room.clamp(0, 112).toDouble(),
                          ),
                          child: Text(
                            value!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.right,
                            style: valueStyle,
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 10),
              trailing!,
            ] else ...[
              const SizedBox(width: 8),
              Icon(
                AppIcons.chevronRight,
                size: 15,
                color: danger ? AppColors.danger : AppColors.inkFaint,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The app's on/off switch: the platform's own, in brand blue, with a tick of
/// haptics on every flip.
class BrandSwitch extends StatelessWidget {
  const BrandSwitch({super.key, required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return CupertinoSwitch(
      value: value,
      activeTrackColor: AppColors.primary,
      inactiveTrackColor: AppColors.lineOnCanvas,
      onChanged: (on) {
        HapticFeedback.selectionClick();
        onChanged(on);
      },
    );
  }
}

/// A row that slots into an [AppSheet] — an action rather than a choice, so it
/// carries no tick. [danger] is for the one that cannot be taken back.
class SheetAction extends StatelessWidget {
  const SheetAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.subtitle,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final String? subtitle;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final Color color = danger ? AppColors.danger : AppColors.ink;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: PressEffect(
        onTap: onTap,
        scale: 0.98,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt,
            borderRadius: BorderRadius.circular(20),
            border: AppColors.innerBorder,
          ),
          child: Row(
            children: [
              IconTile(
                icon: icon,
                size: 40,
                background: danger
                    ? AppColors.danger.withValues(alpha: 0.1)
                    : AppColors.surface,
                foreground: danger ? AppColors.danger : AppColors.primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: color,
                      ),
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
            ],
          ),
        ),
      ),
    );
  }
}

// ── Form parts ──────────────────────────────────────────────────────────────

/// The label a form field carries above it, lined up with the text inside
/// the pill rather than with the pill's rounded end.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 7),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelSmall,
      ),
    );
  }
}

/// The auth pill with a label over it. A filled form has lost its hints, so
/// it is the label that still says which line is the first name and which
/// the last.
class LabeledField extends StatelessWidget {
  const LabeledField({
    super.key,
    required this.label,
    required this.icon,
    required this.hint,
    required this.controller,
    this.errorText,
    this.keyboardType,
    this.onChanged,
    this.capitalization = TextCapitalization.none,
    this.obscure = false,
    this.trailing,
    this.textInputAction = TextInputAction.next,
    this.autofillHints,
  });

  final String label;
  final IconData icon;
  final String hint;
  final TextEditingController controller;
  final String? errorText;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;
  final TextCapitalization capitalization;
  final bool obscure;
  final Widget? trailing;
  final TextInputAction textInputAction;
  final Iterable<String>? autofillHints;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        FieldLabel(label),
        AuthField(
          icon: icon,
          hint: hint,
          controller: controller,
          errorText: errorText,
          keyboardType: keyboardType,
          onChanged: onChanged,
          capitalization: capitalization,
          obscure: obscure,
          trailing: trailing,
          textInputAction: textInputAction,
          autofillHints: autofillHints,
        ),
      ],
    );
  }
}

/// A field you choose rather than type — a date, a country, an airport.
///
/// Drawn as the same pill as the typed fields beside it, so a form reads as
/// one column of answers; the chevron is what says this one opens something.
class PickerField extends StatelessWidget {
  const PickerField({
    super.key,
    required this.label,
    required this.icon,
    required this.value,
    required this.onTap,
    this.placeholder = false,
    this.errorText,
    this.note,
  });

  final String label;
  final IconData icon;

  /// What is chosen, or the prompt while nothing is.
  final String value;
  final VoidCallback onTap;

  /// [value] is a prompt — drawn faint.
  final bool placeholder;
  final String? errorText;

  /// A tag at the end of the pill — "Child · 9 yrs".
  final Widget? note;

  @override
  Widget build(BuildContext context) {
    final bool failed = errorText != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        FieldLabel(label),
        PressEffect(
          onTap: onTap,
          scale: 0.98,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            decoration: BoxDecoration(
              color: AppColors.surfaceAlt,
              borderRadius: BorderRadius.circular(100),
              border: Border.all(
                color: failed ? AppColors.danger : AppColors.line,
                width: failed ? 1.4 : 1,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 19,
                  color: failed
                      ? AppColors.danger
                      : (placeholder ? AppColors.inkFaint : AppColors.primary),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w500,
                      letterSpacing: -0.1,
                      color: placeholder ? AppColors.inkFaint : AppColors.ink,
                    ),
                  ),
                ),
                if (note != null) ...[const SizedBox(width: 8), note!],
                const SizedBox(width: 8),
                const Icon(
                  AppIcons.chevronDown,
                  size: 12,
                  color: AppColors.inkFaint,
                ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: failed
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(20, 7, 20, 0),
                  child: Text(
                    errorText!,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      letterSpacing: -0.05,
                      color: AppColors.danger,
                    ),
                  ),
                )
              : const SizedBox(width: double.infinity, height: 0),
        ),
      ],
    );
  }
}

/// The eye at the end of a password pill.
class ObscureToggle extends StatelessWidget {
  const ObscureToggle({super.key, required this.obscured, required this.onTap});

  final bool obscured;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Icon(
          obscured ? AppIcons.eyeOff : AppIcons.eye,
          size: 18,
          color: AppColors.inkFaint,
        ),
      ),
    );
  }
}

/// The foot of a form: one full-width button on the same white bar the
/// booking screens end in. Faded back and deaf while there is nothing to
/// save.
class FormActionBar extends StatelessWidget {
  const FormActionBar({super.key, required this.label, this.onTap, this.icon});

  final String label;
  final VoidCallback? onTap;
  final IconData? icon;

  /// How tall the bar stands above the home indicator.
  static const double height = 14 + 54 + 14;

  @override
  Widget build(BuildContext context) {
    final double bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    return Container(
      padding: EdgeInsets.fromLTRB(20, 14, 20, 14 + bottomInset),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: AppColors.cardBorder,
      ),
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: onTap == null ? 0.45 : 1,
        child: PrimaryButton(
          label: label,
          icon: icon,
          expand: true,
          onTap: onTap,
        ),
      ),
    );
  }
}

/// The quieter of two buttons side by side — "Cancel" next to the real one.
class SecondaryButton extends StatelessWidget {
  const SecondaryButton({super.key, required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: onTap,
      scale: 0.96,
      child: Container(
        height: 54,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(100),
          border: AppColors.innerBorder,
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.15,
            color: AppColors.ink,
          ),
        ),
      ),
    );
  }
}

/// A slot waiting to be filled — "Add a traveller", "Add a card". A dashed
/// outline rather than a solid card, so it reads as room for one more rather
/// than as one more of the things above it.
class AddSlot extends StatelessWidget {
  const AddSlot({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.caption,
  });

  final IconData icon;
  final String label;
  final String? caption;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: onTap,
      scale: 0.98,
      child: CustomPaint(
        painter: const _DashedOutline(radius: 24),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              IconTile(
                icon: icon,
                size: 42,
                background: AppColors.primarySoft,
                foreground: AppColors.primary,
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.15,
                        color: AppColors.primary,
                      ),
                    ),
                    if (caption != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        caption!,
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
              const Icon(AppIcons.add, size: 18, color: AppColors.primary),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashedOutline extends CustomPainter {
  const _DashedOutline({required this.radius});

  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = AppColors.primary.withValues(alpha: 0.32)
      ..strokeWidth = 1.3
      ..style = PaintingStyle.stroke;
    final Path outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(0.65),
          Radius.circular(radius),
        ),
      );
    for (final ui.PathMetric metric in outline.computeMetrics()) {
      double at = 0;
      while (at < metric.length) {
        canvas.drawPath(metric.extractPath(at, at + 6), paint);
        at += 11;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedOutline old) => old.radius != radius;
}

/// A quiet line of reassurance with an icon — "Card details are encrypted".
class InfoNote extends StatelessWidget {
  const InfoNote({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, size: 16, color: AppColors.inkFaint),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 12,
              height: 1.45,
              fontWeight: FontWeight.w500,
              color: AppColors.inkFaint,
            ),
          ),
        ),
      ],
    );
  }
}

/// How a passport stands, said as a tag: red at six months or less — where
/// many borders start refusing entry — neutral inside the year, green after.
class PassportTag extends StatelessWidget {
  const PassportTag({super.key, required this.expiry, this.dense = true});

  final DateTime expiry;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final PassportHealth health = PassportRules.healthOf(expiry);
    final (Color bg, Color fg, IconData icon) = switch (health) {
      PassportHealth.expired || PassportHealth.atRisk => (
        AppColors.danger.withValues(alpha: 0.1),
        AppColors.danger,
        AppIcons.warning,
      ),
      PassportHealth.renewSoon => (
        AppColors.surfaceAlt,
        AppColors.inkMuted,
        AppIcons.timer,
      ),
      PassportHealth.valid => (
        AppColors.success.withValues(alpha: 0.1),
        AppColors.success,
        AppIcons.shield,
      ),
    };
    return SoftTag(
      label: PassportRules.describe(expiry),
      icon: icon,
      background: bg,
      foreground: fg,
      dense: dense,
    );
  }
}

// ── Feedback ────────────────────────────────────────────────────────────────

/// The app's confirmation toast: a night pill floated over the foot of the
/// screen, a tick and one line.
///
/// [aboveBar] lifts it clear of a [FormActionBar] when the page stays up
/// after the toast — otherwise it would sit over the Save button.
void showProfileToast(
  BuildContext context,
  String message, {
  IconData icon = AppIcons.check,
  bool aboveBar = false,
}) {
  final double lift = aboveBar
      ? FormActionBar.height + MediaQuery.viewPaddingOf(context).bottom + 10
      : 16;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.night,
        elevation: 0,
        margin: EdgeInsets.fromLTRB(20, 0, 20, lift),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        duration: const Duration(milliseconds: 2600),
        content: Row(
          children: [
            Icon(icon, size: 18, color: AppColors.primaryOnDark),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.1,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
}

/// "Remove Maya?" — a sheet with the consequence spelled out, a way back,
/// and the button that does it. Resolves to true only on that button.
Future<bool> showConfirmSheet(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  required IconData icon,
  bool danger = true,
}) async {
  final bool? confirmed = await showAppSheet<bool>(
    context,
    title: title,
    subtitle: message,
    children: const [],
    footer: Builder(
      builder: (sheet) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          children: [
            Expanded(
              child: SecondaryButton(
                label: 'Cancel',
                onTap: () => Navigator.of(sheet).pop(false),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: PrimaryButton(
                label: confirmLabel,
                icon: icon,
                expand: true,
                background: danger ? AppColors.danger : AppColors.primary,
                onTap: () => Navigator.of(sheet).pop(true),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  return confirmed ?? false;
}
