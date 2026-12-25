import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/widgets/fade_in_up.dart';
import '../../core/widgets/feature_page.dart';
import 'data/security_store.dart';
import 'widgets/profile_kit.dart';
import 'widgets/strength_meter.dart';

/// A new password, with the current one to prove it is you.
///
/// The meter under the new password does the teaching; the checks only
/// insist on what a password has to be — long enough, new, typed the same
/// twice — and, as on sign-up, stay quiet until the first attempt.
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final TextEditingController _current = TextEditingController();
  final TextEditingController _next = TextEditingController();
  final TextEditingController _confirm = TextEditingController();

  bool _hideCurrent = true;
  bool _hideNext = true;
  bool _hideConfirm = true;
  bool _checked = false;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _confirm.dispose();
    super.dispose();
  }

  String? get _currentError =>
      _checked && _current.text.isEmpty ? 'Enter your current password' : null;

  String? get _nextError {
    if (!_checked) return null;
    if (_next.text.length < 8) return 'Use at least 8 characters';
    if (_next.text == _current.text) {
      return 'Choose something different from the current one';
    }
    return null;
  }

  String? get _confirmError {
    if (!_checked) return null;
    if (_confirm.text.isEmpty) return 'Repeat the new password';
    if (_confirm.text != _next.text) return "Passwords don't match";
    return null;
  }

  void _recheck() {
    if (_checked) setState(() {});
  }

  void _save() {
    FocusScope.of(context).unfocus();
    setState(() => _checked = true);
    if (_currentError != null || _nextError != null || _confirmError != null) {
      HapticFeedback.mediumImpact();
      return;
    }
    HapticFeedback.lightImpact();
    SecurityStore.instance.passwordUpdated();
    showProfileToast(
      context,
      'Password updated — other devices will be asked for it',
      icon: AppIcons.lock,
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return FeaturePage(
      title: 'Change password',
      bottomBar: FormActionBar(label: 'Update password', onTap: _save),
      children: [
        const FadeInUp(
          child: PageGutter(
            child: PageIntro(
              title: 'A new password',
              subtitle:
                  'Long beats clever — a short sentence is easier to remember '
                  'and harder to guess.',
            ),
          ),
        ),
        const SizedBox(height: 20),
        FadeInUp(
          order: 1,
          child: PageGutter(
            child: ProfileCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LabeledField(
                    label: 'Current password',
                    icon: AppIcons.lock,
                    hint: 'Current password',
                    controller: _current,
                    errorText: _currentError,
                    obscure: _hideCurrent,
                    autofillHints: const [AutofillHints.password],
                    onChanged: (_) => _recheck(),
                    trailing: ObscureToggle(
                      obscured: _hideCurrent,
                      onTap: () => setState(() => _hideCurrent = !_hideCurrent),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Divider(height: 1, thickness: 1, color: AppColors.line),
                  const SizedBox(height: 16),
                  LabeledField(
                    label: 'New password',
                    icon: AppIcons.passwordKey,
                    hint: 'At least 8 characters',
                    controller: _next,
                    errorText: _nextError,
                    obscure: _hideNext,
                    autofillHints: const [AutofillHints.newPassword],
                    onChanged: (_) => _recheck(),
                    trailing: ObscureToggle(
                      obscured: _hideNext,
                      onTap: () => setState(() => _hideNext = !_hideNext),
                    ),
                  ),
                  // Rebuilt off the field, so the meter keeps up with typing
                  // without the page rebuilding on every key.
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _next,
                    builder: (context, value, _) =>
                        StrengthMeter(password: value.text),
                  ),
                  const SizedBox(height: 14),
                  LabeledField(
                    label: 'Confirm new password',
                    icon: AppIcons.passwordKey,
                    hint: 'Type it again',
                    controller: _confirm,
                    errorText: _confirmError,
                    obscure: _hideConfirm,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.newPassword],
                    onChanged: (_) => _recheck(),
                    trailing: ObscureToggle(
                      obscured: _hideConfirm,
                      onTap: () => setState(() => _hideConfirm = !_hideConfirm),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        FadeInUp(
          order: 2,
          child: PageGutter(
            child: ValueListenableBuilder<TextEditingValue>(
              valueListenable: _next,
              builder: (context, value, _) =>
                  PasswordChecklist(password: value.text),
            ),
          ),
        ),
      ],
    );
  }
}
