import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';

/// Pill input used by the auth forms: leading glyph, hint, optional trailing
/// action. The hairline brightens to brand blue while the field has focus, so
/// the active row is obvious without a shadow or a fill change.
///
/// A failed check swaps that hairline to [AppColors.danger] and opens a line
/// of red under the pill. The message grows the row rather than replacing
/// something inside it, so nothing the user typed is ever covered up by the
/// reason it was rejected.
class AuthField extends StatefulWidget {
  const AuthField({
    super.key,
    required this.icon,
    required this.hint,
    this.controller,
    this.keyboardType,
    this.obscure = false,
    this.trailing,
    this.textInputAction,
    this.onSubmitted,
    this.onChanged,
    this.errorText,
    this.autofillHints,
    this.capitalization = TextCapitalization.none,
  });

  final IconData icon;
  final String hint;
  final TextEditingController? controller;
  final TextInputType? keyboardType;
  final bool obscure;

  /// Built with the current focus so the eye toggle can match the row.
  final Widget? trailing;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;

  /// Why the field was rejected. Null while it is fine — the row collapses
  /// back to the bare pill.
  final String? errorText;

  final Iterable<String>? autofillHints;
  final TextCapitalization capitalization;

  @override
  State<AuthField> createState() => _AuthFieldState();
}

class _AuthFieldState extends State<AuthField> {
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
    // Red outranks focus: the field the user is fixing is nearly always the
    // one they are also standing in, and a blue ring there would read as
    // "accepted".
    final Color accent = failed
        ? AppColors.danger
        : (_focused ? AppColors.primary : AppColors.line);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            color: _focused ? AppColors.surface : AppColors.surfaceAlt,
            borderRadius: BorderRadius.circular(100),
            border: Border.all(
              color: accent,
              width: failed || _focused ? 1.4 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                widget.icon,
                size: 19,
                color: failed
                    ? AppColors.danger
                    : (_focused ? AppColors.primary : AppColors.inkFaint),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: TextField(
                  controller: widget.controller,
                  focusNode: _node,
                  keyboardType: widget.keyboardType,
                  obscureText: widget.obscure,
                  cursorColor: AppColors.primary,
                  textInputAction: widget.textInputAction,
                  onSubmitted: widget.onSubmitted,
                  onChanged: widget.onChanged,
                  autofillHints: widget.autofillHints,
                  textCapitalization: widget.capitalization,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                    letterSpacing: -0.1,
                    color: AppColors.ink,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    hintText: widget.hint,
                    hintStyle: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w500,
                      letterSpacing: -0.1,
                      color: AppColors.inkFaint,
                    ),
                  ),
                ),
              ),
              if (widget.trailing != null) ...[
                const SizedBox(width: 8),
                widget.trailing!,
              ],
            ],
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
                    widget.errorText!,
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
