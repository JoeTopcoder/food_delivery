import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/supabase_config.dart';
import '../../config/app_constants.dart';
import '../../providers/auth_user/auth_provider.dart';
import '../../utils/app_theme.dart';

/// After an Apple/Google sign-up we often get no name (Apple returns a name only
/// on the very first authorization) and never a phone. Capture whatever is
/// missing — first/last name and/or phone — in one required dialog and save it
/// to `users`. No-op when both are already present.
Future<void> promptForMissingProfileInfo(
    BuildContext context, WidgetRef ref) async {
  final uid = ref.read(currentUserIdProvider);
  if (uid == null) return;

  String? name, phone;
  try {
    final row = await SupabaseConfig.client
        .from(AppConstants.tableUsers)
        .select('name, phone')
        .eq('id', uid)
        .maybeSingle();
    name = (row?['name'] as String?)?.trim();
    phone = (row?['phone'] as String?)?.trim();
  } catch (_) {
    return; // don't block entry if we can't check
  }

  final needName = name == null || name.isEmpty;
  final needPhone = phone == null || phone.isEmpty;
  if (!needName && !needPhone) return;
  if (!context.mounted) return;

  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ProfilePromptDialog(needName: needName, needPhone: needPhone),
  );
}

/// Phone-only variant (e.g. at checkout) — captures a phone number if missing.
Future<void> promptForPhoneIfMissing(BuildContext context, WidgetRef ref) async {
  final uid = ref.read(currentUserIdProvider);
  if (uid == null) return;
  String? phone;
  try {
    final row = await SupabaseConfig.client
        .from(AppConstants.tableUsers)
        .select('phone')
        .eq('id', uid)
        .maybeSingle();
    phone = (row?['phone'] as String?)?.trim();
  } catch (_) {
    return;
  }
  if (phone != null && phone.isNotEmpty) return;
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _ProfilePromptDialog(needName: false, needPhone: true),
  );
}

/// Required dialog capturing the missing profile fields. Cannot be dismissed
/// without completing them.
class _ProfilePromptDialog extends StatefulWidget {
  final bool needName;
  final bool needPhone;
  const _ProfilePromptDialog({required this.needName, required this.needPhone});

  @override
  State<_ProfilePromptDialog> createState() => _ProfilePromptDialogState();
}

class _ProfilePromptDialogState extends State<_ProfilePromptDialog> {
  final _formKey = GlobalKey<FormState>();
  final _first = TextEditingController();
  final _last = TextEditingController();
  final _phone = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    _phone.dispose();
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
      final updates = <String, dynamic>{
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };
      if (widget.needName) {
        final full = '${_first.text.trim()} ${_last.text.trim()}'.trim();
        updates['name'] = full;
      }
      if (widget.needPhone) updates['phone'] = _phone.text.trim();

      await SupabaseConfig.client
          .from(AppConstants.tableUsers)
          .update(updates)
          .eq('id', uid);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'Could not save. Please try again.';
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.needName ? 'Complete your profile' : 'One last thing 📱';
    final blurb = widget.needName
        ? 'Add your name and phone number so your driver and our team can reach you.'
        : 'Add your phone number so your driver can reach you and we can send order updates.';

    return PopScope(
      canPop: false,
      child: AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(title),
        content: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(blurb, style: const TextStyle(fontSize: 13)),
                const SizedBox(height: 14),
                if (widget.needName) ...[
                  TextFormField(
                    controller: _first,
                    textCapitalization: TextCapitalization.words,
                    enabled: !_saving,
                    decoration: const InputDecoration(
                      labelText: 'First name',
                      prefixIcon: Icon(Icons.person_outline),
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) =>
                        (v ?? '').trim().isEmpty ? 'Please enter your first name' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _last,
                    textCapitalization: TextCapitalization.words,
                    enabled: !_saving,
                    decoration: const InputDecoration(
                      labelText: 'Last name',
                      prefixIcon: Icon(Icons.person_outline),
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) =>
                        (v ?? '').trim().isEmpty ? 'Please enter your last name' : null,
                  ),
                  if (widget.needPhone) const SizedBox(height: 12),
                ],
                if (widget.needPhone)
                  TextFormField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    autofocus: !widget.needName,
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
                if (!widget.needPhone && _error != null) ...[
                  const SizedBox(height: 8),
                  Text(_error!, style: const TextStyle(color: Color(0xFFDC2626), fontSize: 12)),
                ],
              ],
            ),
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
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Save & Continue'),
            ),
          ),
        ],
      ),
    );
  }
}
