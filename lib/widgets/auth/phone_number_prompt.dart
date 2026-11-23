import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/supabase_config.dart';
import '../../config/app_constants.dart';
import '../../providers/auth_user/auth_provider.dart';
import '../../utils/app_theme.dart';

/// After a Google/Apple sign-up the provider gives us no phone number, but the
/// app needs one (orders, driver contact, receipts). If the signed-in user has
/// no phone on their profile, show a REQUIRED dialog to collect it and save it
/// to `users.phone`. No-op when a phone already exists (e.g. email sign-ups,
/// which collect it in the form, or returning users).
Future<void> promptForPhoneIfMissing(BuildContext context, WidgetRef ref) async {
  final uid = ref.read(currentUserIdProvider);
  if (uid == null) return;

  String? existing;
  try {
    final row = await SupabaseConfig.client
        .from(AppConstants.tableUsers)
        .select('phone')
        .eq('id', uid)
        .maybeSingle();
    existing = (row?['phone'] as String?)?.trim();
  } catch (_) {
    // If we can't check, don't block the user from getting into the app.
    return;
  }

  if (existing != null && existing.isNotEmpty) return;
  if (!context.mounted) return;

  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PhoneNumberPromptDialog(),
  );
}

/// Required dialog that captures the user's phone number and writes it to
/// `users.phone`. Cannot be dismissed without entering a valid number.
class PhoneNumberPromptDialog extends StatefulWidget {
  const PhoneNumberPromptDialog({super.key});

  @override
  State<PhoneNumberPromptDialog> createState() =>
      _PhoneNumberPromptDialogState();
}

class _PhoneNumberPromptDialogState extends State<PhoneNumberPromptDialog> {
  final _formKey = GlobalKey<FormState>();
  final _ctrl = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  String? _validatePhone(String? v) {
    final digits = (v ?? '').replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return 'Please enter your phone number';
    if (digits.length < 7) return 'Please enter a valid phone number';
    return null;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final uid = SupabaseConfig.client.auth.currentUser?.id;
      if (uid == null) {
        if (mounted) Navigator.of(context).pop();
        return;
      }
      await SupabaseConfig.client.from(AppConstants.tableUsers).update({
        'phone': _ctrl.text.trim(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', uid);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Could not save your number. Please try again.';
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Block back-button / outside dismissal — the number is required.
    return PopScope(
      canPop: false,
      child: AlertDialog(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('One last thing 📱'),
        content: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Add your phone number so your driver can reach you and we can '
                'send order updates.',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _ctrl,
                keyboardType: TextInputType.phone,
                autofocus: true,
                enabled: !_saving,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9+\-\s()]')),
                ],
                decoration: InputDecoration(
                  labelText: 'Phone number',
                  hintText: 'e.g. 876 555 1234',
                  prefixIcon: const Icon(Icons.phone_rounded),
                  border: const OutlineInputBorder(),
                  errorText: _error,
                ),
                validator: _validatePhone,
                onFieldSubmitted: (_) => _save(),
              ),
            ],
          ),
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _saving ? null : _save,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryColor,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 13),
              ),
              child: _saving
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Save & Continue'),
            ),
          ),
        ],
      ),
    );
  }
}
