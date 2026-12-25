import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/widgets/press_effect.dart';

/// The auth forms' pill input, with its label kept inside it.
///
/// A sign-in form is two fields anyone can tell apart by their glyphs. A
/// passenger card is seven — two names, two dates, a number — and a hint
/// that vanishes the moment something is typed leaves "Pratama" and
/// "C4821937" with nothing to say which box they are in. So the label rides
/// above the value, the way a chip on the search card reads.
///
/// Everything else is [AuthField]'s: the fill brightens to white with a brand
/// hairline while the field has focus, and a failed check turns the hairline
/// red and opens a line under the pill rather than covering what was typed.
class BookingField extends StatefulWidget {
  const BookingField({
    super.key,
    required this.label,
    required this.icon,
    required this.controller,
    this.hint,
    this.keyboardType,
    this.inputFormatters,
    this.errorText,
    this.capitalization = TextCapitalization.none,
    this.textInputAction = TextInputAction.next,
    this.onChanged,
    this.trailing,
  });

  /// "First name"
  final String label;
  final IconData icon;
  final TextEditingController controller;

  /// Shown while empty — "As on your passport".
  final String? hint;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;

  /// Why the value was rejected; null while it is fine.
  final String? errorText;
  final TextCapitalization capitalization;
  final TextInputAction textInputAction;
  final ValueChanged<String>? onChanged;

  /// After the input — an "Apply" button on the promo field.
  final Widget? trailing;

  @override
  State<BookingField> createState() => _BookingFieldState();
}

class _BookingFieldState extends State<BookingField> {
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

    return _FieldFrame(
      focused: _focused,
      errorText: widget.errorText,
      onTap: _node.requestFocus,
      child: Row(
        children: [
          Icon(
            widget.icon,
            size: 18,
            color: failed
                ? AppColors.danger
                : (_focused ? AppColors.primary : AppColors.inkFaint),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
                const SizedBox(height: 1),
                TextField(
                  controller: widget.controller,
                  focusNode: _node,
                  keyboardType: widget.keyboardType,
                  inputFormatters: widget.inputFormatters,
                  textCapitalization: widget.capitalization,
                  textInputAction: widget.textInputAction,
                  onChanged: widget.onChanged,
                  cursorColor: AppColors.primary,
                  style: _value,
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 2),
                    border: InputBorder.none,
                    hintText: widget.hint,
                    hintStyle: _value.copyWith(color: AppColors.inkFaint),
                  ),
                ),
              ],
            ),
          ),
          if (widget.trailing != null) ...[
            const SizedBox(width: 8),
            widget.trailing!,
          ],
        ],
      ),
    );
  }

  static const TextStyle _value = TextStyle(
    fontSize: 14.5,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.1,
    color: AppColors.ink,
  );
}

/// The same pill, for a value chosen from a list rather than typed —
/// nationality. The chevron is what says it opens something.
class BookingPickerField extends StatelessWidget {
  const BookingPickerField({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: onTap,
      scale: 0.98,
      child: _FieldFrame(
        focused: false,
        child: Row(
          children: [
            Icon(icon, size: 18, color: AppColors.inkFaint),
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
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _BookingFieldState._value,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(
              AppIcons.chevronDown,
              size: 13,
              color: AppColors.inkFaint,
            ),
          ],
        ),
      ),
    );
  }
}

/// The pill itself, and the reason under it when the value was turned down.
class _FieldFrame extends StatelessWidget {
  const _FieldFrame({
    required this.focused,
    required this.child,
    this.errorText,
    this.onTap,
  });

  final bool focused;
  final Widget child;
  final String? errorText;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bool failed = errorText != null;
    // Red outranks focus: the field being fixed is nearly always the one the
    // traveller is standing in, and a blue ring there would read as accepted.
    final Color accent = failed
        ? AppColors.danger
        : (focused ? AppColors.primary : AppColors.line);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            constraints: const BoxConstraints(minHeight: 58),
            padding: const EdgeInsets.fromLTRB(18, 8, 16, 8),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color: focused ? AppColors.surface : AppColors.surfaceAlt,
              borderRadius: BorderRadius.circular(100),
              border: Border.all(
                color: accent,
                width: failed || focused ? 1.4 : 1,
              ),
            ),
            child: child,
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: failed
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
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
              : const SizedBox(height: 0, width: double.infinity),
        ),
      ],
    );
  }
}

/// Types a date as DD/MM/YYYY, putting the slashes in as the digits arrive —
/// a birthday is quicker typed than spun out of a calendar wheel decades
/// back.
class DateMaskFormatter extends TextInputFormatter {
  const DateMaskFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final String digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    final String capped = digits.length > 8 ? digits.substring(0, 8) : digits;
    final StringBuffer out = StringBuffer();
    for (int i = 0; i < capped.length; i++) {
      if (i == 2 || i == 4) out.write('/');
      out.write(capped[i]);
    }
    final String text = out.toString();
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  /// "18/03/1994" → 18 March 1994; null for anything that is not a real day.
  static DateTime? parse(String text) {
    final Match? m = RegExp(r'^(\d{2})/(\d{2})/(\d{4})$').firstMatch(text);
    if (m == null) return null;
    final int day = int.parse(m.group(1)!);
    final int month = int.parse(m.group(2)!);
    final int year = int.parse(m.group(3)!);
    final DateTime date = DateTime(year, month, day);
    // DateTime rolls 31/02 over into March; a date that moved was not real.
    if (date.day != day || date.month != month || date.year != year) {
      return null;
    }
    return date;
  }

  /// 18 March 1994 → "18/03/1994".
  static String format(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/'
      '${date.month.toString().padLeft(2, '0')}/${date.year}';
}
