import 'package:country_flags/country_flags.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/utils/country_flag.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/press_effect.dart';

/// The passenger form's fields, laid out the way an iOS grouped form is: a
/// few answers stacked in one soft panel, split by hairlines, under a short
/// heading that says what they belong to.
///
/// One panel per group, not one outline per field — seven pills each with
/// an icon and a border read as seven separate things to fill, where three
/// quiet groups read as a name, a passport and a way to reach you.

/// "NAME AS ON PASSPORT" over a [PassengerFieldGroup].
class PassengerGroupLabel extends StatelessWidget {
  const PassengerGroupLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Text(
        text.toUpperCase(),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.7,
          color: AppColors.inkFaint,
        ),
      ),
    );
  }
}

/// Rows stacked in one rounded panel, a hairline between each.
class PassengerFieldGroup extends StatelessWidget {
  const PassengerFieldGroup({super.key, required this.children, this.label});

  /// The heading over the panel, if it has one.
  final String? label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) PassengerGroupLabel(label!),
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt,
            borderRadius: BorderRadius.circular(18),
          ),
          // Drawn over the rows, so the one lifted to white while it is
          // typed in keeps the panel's edge.
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: AppColors.innerBorder,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (int i = 0; i < children.length; i++) ...[
                children[i],
                if (i != children.length - 1)
                  const Divider(
                    height: 1,
                    thickness: 1,
                    indent: 16,
                    color: AppColors.line,
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// The small label every row opens with — red once the row has been turned
/// down, brand blue while it is being typed in.
TextStyle _labelStyle({bool failed = false, bool focused = false}) => TextStyle(
  fontSize: 11.5,
  fontWeight: FontWeight.w600,
  letterSpacing: -0.05,
  color: failed
      ? AppColors.danger
      : (focused ? AppColors.primary : AppColors.inkMuted),
);

const TextStyle _valueStyle = TextStyle(
  fontSize: 15,
  fontWeight: FontWeight.w600,
  letterSpacing: -0.15,
  color: AppColors.ink,
);

/// Why a row was turned down, opened under its value.
class _RowError extends StatelessWidget {
  const _RowError(this.text);

  final String? text;

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: text == null
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                text!,
                style: const TextStyle(
                  fontSize: 12,
                  height: 1.3,
                  fontWeight: FontWeight.w500,
                  letterSpacing: -0.05,
                  color: AppColors.danger,
                ),
              ),
            ),
    );
  }
}

/// A typed row: its label over the value, the reason under it when the value
/// was turned down. The row lifts to white while it has the cursor.
class PassengerTextRow extends StatefulWidget {
  const PassengerTextRow({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.keyboardType,
    this.inputFormatters,
    this.errorText,
    this.capitalization = TextCapitalization.none,
    this.textInputAction = TextInputAction.next,
    this.autofillHints,
    this.onChanged,
    this.trailing,
  });

  /// "Last name"
  final String label;
  final TextEditingController controller;

  /// Shown while empty — "As on the passport".
  final String? hint;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;

  /// Why the value was turned down; null while it is fine.
  final String? errorText;
  final TextCapitalization capitalization;
  final TextInputAction textInputAction;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onChanged;

  /// At the end of the row — the calendar on a date.
  final Widget? trailing;

  @override
  State<PassengerTextRow> createState() => _PassengerTextRowState();
}

class _PassengerTextRowState extends State<PassengerTextRow> {
  final FocusNode _node = FocusNode();
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _node.addListener(() {
      if (_node.hasFocus != _focused) {
        setState(() => _focused = _node.hasFocus);
      }
    });
  }

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool failed = widget.errorText != null;

    return GestureDetector(
      onTap: _node.requestFocus,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        color: _focused ? AppColors.surface : AppColors.surfaceAlt,
        padding: EdgeInsets.fromLTRB(
          16,
          11,
          widget.trailing == null ? 16 : 8,
          11,
        ),
        // The label and the input share this row, so a finder that walks up
        // from the label meets the input before anything else.
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _labelStyle(failed: failed, focused: _focused),
                  ),
                  const SizedBox(height: 3),
                  TextField(
                    controller: widget.controller,
                    focusNode: _node,
                    keyboardType: widget.keyboardType,
                    inputFormatters: widget.inputFormatters,
                    textCapitalization: widget.capitalization,
                    textInputAction: widget.textInputAction,
                    autofillHints: widget.autofillHints,
                    onChanged: widget.onChanged,
                    cursorColor: AppColors.primary,
                    style: _valueStyle,
                    decoration: InputDecoration(
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                      border: InputBorder.none,
                      hintText: widget.hint,
                      hintStyle: _valueStyle.copyWith(
                        fontWeight: FontWeight.w500,
                        color: AppColors.inkFaint,
                      ),
                    ),
                  ),
                  _RowError(widget.errorText),
                ],
              ),
            ),
            if (widget.trailing != null) ...[
              const SizedBox(width: 6),
              widget.trailing!,
            ],
          ],
        ),
      ),
    );
  }
}

/// A row chosen from a list rather than typed — nationality. The chevron is
/// what says it opens something; [leading] sits before the value (a flag).
class PassengerPickerRow extends StatelessWidget {
  const PassengerPickerRow({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
    this.leading,
  });

  final String label;
  final String value;
  final VoidCallback onTap;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: onTap,
      scale: 0.99,
      child: Container(
        color: AppColors.surfaceAlt,
        padding: const EdgeInsets.fromLTRB(16, 11, 16, 11),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _labelStyle(),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      if (leading != null) ...[
                        leading!,
                        const SizedBox(width: 8),
                      ],
                      Flexible(
                        child: Text(
                          value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _valueStyle,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            const Icon(
              AppIcons.chevronDown,
              size: 14,
              color: AppColors.inkFaint,
            ),
          ],
        ),
      ),
    );
  }
}

/// A short row with its control at the end — "Title  [Mr | Ms | Mrs]".
class PassengerControlRow extends StatelessWidget {
  const PassengerControlRow({
    super.key,
    required this.label,
    required this.control,
  });

  final String label;
  final Widget control;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.surfaceAlt,
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _labelStyle(),
            ),
          ),
          const SizedBox(width: 10),
          control,
        ],
      ),
    );
  }
}

/// The calendar at the end of a typed date: typing stays quickest for a
/// birthday decades back, but a date can always be picked instead.
class PassengerCalendarButton extends StatelessWidget {
  const PassengerCalendarButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Pick from calendar',
      child: PressEffect(
        onTap: onTap,
        scale: 0.9,
        child: Container(
          width: 38,
          height: 38,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: AppColors.surface,
            shape: BoxShape.circle,
          ),
          child: const Icon(
            AppIcons.calendar,
            size: 17,
            color: AppColors.primary,
          ),
        ),
      ),
    );
  }
}

/// A country's flag in a round frame, or a globe for one without a code.
class PassengerFlag extends StatelessWidget {
  const PassengerFlag({super.key, required this.country, this.size = 20});

  final String country;
  final double size;

  @override
  Widget build(BuildContext context) {
    final String? iso = CountryIso.of(country);
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(1),
      decoration: const BoxDecoration(
        color: AppColors.lineOnCanvas,
        shape: BoxShape.circle,
      ),
      child: iso == null
          ? Container(
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: AppColors.surface,
                shape: BoxShape.circle,
              ),
              child: Icon(
                AppIcons.global,
                size: size * 0.6,
                color: AppColors.inkMuted,
              ),
            )
          : CountryFlag.fromCountryCode(
              iso,
              theme: ImageTheme(
                width: size - 2,
                height: size - 2,
                shape: const Circle(),
              ),
            ),
    );
  }
}

/// One country in the nationality sheet: [SheetOption]'s row with the flag
/// leading it, and the tick alone marking the one chosen.
class NationalityOption extends StatelessWidget {
  const NationalityOption({
    super.key,
    required this.country,
    required this.selected,
    required this.onTap,
  });

  final String country;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.line),
          ),
          child: Row(
            children: [
              PassengerFlag(country: country, size: 26),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  country,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (selected) ...[const SizedBox(width: 10), const SheetTick()],
            ],
          ),
        ),
      ),
    );
  }
}
