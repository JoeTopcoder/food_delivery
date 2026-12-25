import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/fade_in_up.dart';
import '../../core/widgets/feature_page.dart';
import '../../core/widgets/press_effect.dart';
import '../../core/widgets/segmented_toggle.dart';
import '../../core/widgets/soft_tag.dart';
import '../../core/utils/formatters.dart';
import '../../data/account_store.dart';
import '../../data/mock_data.dart';
import '../../models/models.dart';
import 'data/passport_rules.dart';
import 'data/profile_content.dart';
import 'widgets/date_sheet.dart';
import 'widgets/profile_kit.dart';

/// Adds a traveller, or edits one already saved — the account holder
/// included, which is how Travel documents edits your own passport.
///
/// The traveller's type is never asked for. It is read off the date of birth
/// on the app's clock — under two is an infant, under twelve a child — because
/// that is the rule the airline will apply anyway, and a form that asks lets
/// the two disagree.
class TravellerFormScreen extends StatefulWidget {
  const TravellerFormScreen({super.key, this.traveller});

  /// Null to add someone new.
  final Traveller? traveller;

  @override
  State<TravellerFormScreen> createState() => _TravellerFormScreenState();
}

class _TravellerFormScreenState extends State<TravellerFormScreen> {
  Traveller? get _original => widget.traveller;
  bool get _editing => _original != null;

  late String _title = _original?.title ?? 'Mr';
  late final TextEditingController _first = TextEditingController(
    text: _original?.firstName ?? '',
  );
  late final TextEditingController _last = TextEditingController(
    text: _original?.lastName ?? '',
  );
  late final TextEditingController _passport = TextEditingController(
    text: _original?.passportNumber ?? '',
  );
  late DateTime? _born = _original?.dateOfBirth;
  late String _nationality = _original?.nationality ?? 'Indonesia';
  late DateTime? _expiry = _original?.passportExpiry;

  bool _checked = false;

  /// New travellers need an id the store has not seen; the app clock is
  /// fixed, so a counter does the job a timestamp usually would.
  static int _sequence = 0;

  static const List<String> _titles = ['Mr', 'Ms', 'Mrs', 'Mstr', 'Miss'];

  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    _passport.dispose();
    super.dispose();
  }

  // ── Checks ────────────────────────────────────────────────────────────────

  String? get _firstError => _checked && _first.text.trim().isEmpty
      ? 'Enter given names as on the passport'
      : null;

  String? get _lastError => _checked && _last.text.trim().isEmpty
      ? 'Enter the surname as on the passport'
      : null;

  String? get _bornError =>
      _checked && _born == null ? 'Add a date of birth' : null;

  String? get _passportError {
    if (!_checked) return null;
    final String number = _passport.text.trim();
    if (number.isEmpty) {
      return _expiry == null ? null : 'Add the passport number';
    }
    if (!RegExp(r'^[A-Za-z0-9]{6,9}$').hasMatch(number)) {
      return 'Passport numbers are 6–9 letters and digits';
    }
    return null;
  }

  String? get _expiryError {
    if (!_checked) return null;
    if (_expiry == null) {
      return _passport.text.trim().isEmpty ? null : 'Add the expiry date';
    }
    if (PassportRules.healthOf(_expiry!) == PassportHealth.expired) {
      return 'This passport has expired — add the new one';
    }
    return null;
  }

  bool get _valid =>
      _firstError == null &&
      _lastError == null &&
      _bornError == null &&
      _passportError == null &&
      _expiryError == null;

  // ── Actions ───────────────────────────────────────────────────────────────

  Future<void> _pickBorn() async {
    final DateTime? picked = await showDateSheet(
      context,
      title: 'Date of birth',
      subtitle: 'Decides adult, child or infant fares',
      initial: _born ?? DateTime(1990, 1, 1),
      first: DateTime(1920),
      last: MockData.now,
    );
    if (picked != null) setState(() => _born = picked);
  }

  Future<void> _pickExpiry() async {
    final DateTime? picked = await showDateSheet(
      context,
      title: 'Passport expiry',
      subtitle: 'Printed beside "Date of expiry"',
      initial:
          _expiry ??
          DateTime(MockData.now.year + 5, MockData.now.month, MockData.now.day),
      first: DateTime(MockData.now.year - 1),
      last: DateTime(MockData.now.year + 15),
    );
    if (picked != null) setState(() => _expiry = picked);
  }

  Future<void> _pickNationality() async {
    final String? picked = await showAppSheet<String>(
      context,
      title: 'Nationality',
      subtitle: 'The country that issued the passport',
      children: [
        Builder(
          builder: (sheet) => Column(
            children: [
              for (final Nationality n in ProfileContent.nationalities)
                SheetOption(
                  label: n.name,
                  trailing: n.code,
                  selected: n.name == _nationality,
                  onTap: () => Navigator.of(sheet).pop(n.name),
                ),
            ],
          ),
        ),
      ],
    );
    if (picked != null) setState(() => _nationality = picked);
  }

  void _save() {
    FocusScope.of(context).unfocus();
    setState(() => _checked = true);
    if (!_valid) {
      HapticFeedback.mediumImpact();
      return;
    }
    HapticFeedback.lightImpact();

    final String first = _first.text.trim();
    final String number = _passport.text.trim().toUpperCase();
    AccountStore.instance.saveTraveller(
      Traveller(
        id: _original?.id ?? 'traveller-${first.toLowerCase()}-${_sequence++}',
        title: _title,
        firstName: first,
        lastName: _last.text.trim(),
        type: PassportRules.typeFor(_born!),
        dateOfBirth: _born,
        nationality: _nationality,
        passportNumber: number.isEmpty ? null : number,
        passportExpiry: number.isEmpty ? null : _expiry,
        isAccountHolder: _original?.isAccountHolder ?? false,
      ),
    );
    showProfileToast(
      context,
      _editing ? '$first’s details saved' : '$first added to your travellers',
      icon: AppIcons.travellerTick,
    );
    Navigator.of(context).pop();
  }

  Future<void> _remove() async {
    final Traveller person = _original!;
    final bool confirmed = await showConfirmSheet(
      context,
      title: 'Remove ${person.firstName}?',
      message:
          'They’ll no longer be offered at checkout. Trips already booked '
          'for them aren’t affected.',
      confirmLabel: 'Remove',
      icon: AppIcons.trashBin,
    );
    if (!confirmed || !mounted) return;
    AccountStore.instance.removeTraveller(person.id);
    showProfileToast(
      context,
      '${person.firstName} removed',
      icon: AppIcons.trashBin,
    );
    Navigator.of(context).pop();
  }

  // ── Layout ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final bool self = _original?.isAccountHolder ?? false;

    return FeaturePage(
      title: _editing
          ? (self ? 'Your details' : 'Edit traveller')
          : 'Add traveller',
      bottomBar: FormActionBar(
        label: _editing ? 'Save changes' : 'Save traveller',
        onTap: _save,
      ),
      children: [
        FadeInUp(
          child: PageGutter(
            child: ProfileCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const CardHeading(
                    title: 'Name as on passport',
                    caption:
                        'Spell it exactly as printed — airlines turn away '
                        'tickets that don’t match.',
                  ),
                  const FieldLabel('Title'),
                  SegmentedToggle<String>(
                    options: _titles,
                    value: _title,
                    labelOf: (t) => t,
                    height: 46,
                    onChanged: (t) {
                      HapticFeedback.selectionClick();
                      setState(() => _title = t);
                    },
                  ),
                  const SizedBox(height: 14),
                  LabeledField(
                    label: 'Given names',
                    icon: AppIcons.user,
                    hint: 'Maya',
                    controller: _first,
                    errorText: _firstError,
                    capitalization: TextCapitalization.words,
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 14),
                  LabeledField(
                    label: 'Surname',
                    icon: AppIcons.user,
                    hint: 'Kusuma',
                    controller: _last,
                    errorText: _lastError,
                    capitalization: TextCapitalization.words,
                    onChanged: (_) => setState(() {}),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        FadeInUp(
          order: 1,
          child: PageGutter(
            child: ProfileCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const CardHeading(title: 'About them'),
                  PickerField(
                    label: 'Date of birth',
                    icon: AppIcons.birthday,
                    value: _born == null
                        ? 'Choose a date'
                        : Fmt.fullDate(_born!),
                    placeholder: _born == null,
                    errorText: _bornError,
                    note: _born == null ? null : _AgeNote(born: _born!),
                    onTap: _pickBorn,
                  ),
                  const SizedBox(height: 14),
                  PickerField(
                    label: 'Nationality',
                    icon: AppIcons.flag,
                    value: _nationality,
                    onTap: _pickNationality,
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        FadeInUp(
          order: 2,
          child: PageGutter(
            child: ProfileCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const CardHeading(
                    title: 'Passport',
                    caption:
                        'Needed for international flights. Leave it blank '
                        'for someone who only flies at home.',
                  ),
                  LabeledField(
                    label: 'Passport number',
                    icon: AppIcons.passportCard,
                    hint: 'C1234567',
                    controller: _passport,
                    errorText: _passportError,
                    capitalization: TextCapitalization.characters,
                    textInputAction: TextInputAction.done,
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 14),
                  PickerField(
                    label: 'Date of expiry',
                    icon: AppIcons.calendar,
                    value: _expiry == null
                        ? 'Choose a date'
                        : Fmt.fullDate(_expiry!),
                    placeholder: _expiry == null,
                    errorText: _expiryError,
                    onTap: _pickExpiry,
                  ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: _expiry == null || _expiryError != null
                        ? const SizedBox(width: double.infinity)
                        : Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: _ExpiryAdvice(expiry: _expiry!),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_editing && !self) ...[
          const SizedBox(height: 22),
          FadeInUp(
            order: 3,
            child: Center(
              child: PressEffect(
                onTap: _remove,
                scale: 0.95,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        AppIcons.trashBin,
                        size: 17,
                        color: AppColors.danger,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Remove traveller',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.1,
                          color: AppColors.danger,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// "Child · 9 yrs" at the end of the birthday pill — the fare type the date
/// has just decided.
class _AgeNote extends StatelessWidget {
  const _AgeNote({required this.born});

  final DateTime born;

  @override
  Widget build(BuildContext context) {
    final TravellerType type = PassportRules.typeFor(born);
    final String age = PassportRules.ageLabel(born);
    return SoftTag(
      label: '${type.label} · $age',
      background: AppColors.surface,
      foreground: AppColors.primary,
      dense: true,
    );
  }
}

/// What the expiry date means for travel, said under the field the moment it
/// is chosen: the six-month rule is the one that catches people out.
class _ExpiryAdvice extends StatelessWidget {
  const _ExpiryAdvice({required this.expiry});

  final DateTime expiry;

  @override
  Widget build(BuildContext context) {
    final PassportHealth health = PassportRules.healthOf(expiry);
    final String advice = switch (health) {
      PassportHealth.atRisk =>
        'Many countries refuse entry with six months or less left. Renew '
            'before flying abroad.',
      PassportHealth.renewSoon =>
        'Fine for now — worth renewing within the year.',
      PassportHealth.valid => 'Good for international travel.',
      PassportHealth.expired => 'This passport can’t be used to fly.',
    };

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
        border: AppColors.innerBorder,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PassportTag(expiry: expiry),
          const SizedBox(height: 8),
          Text(
            advice,
            style: const TextStyle(
              fontSize: 12.5,
              height: 1.4,
              fontWeight: FontWeight.w500,
              color: AppColors.inkMuted,
            ),
          ),
        ],
      ),
    );
  }
}
