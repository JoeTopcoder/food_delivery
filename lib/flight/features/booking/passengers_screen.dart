import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/checkout_bar.dart';
import '../../core/widgets/date_picker_sheet.dart';
import '../../core/widgets/fade_in_up.dart';
import '../../core/widgets/feature_page.dart';
import '../../core/widgets/segmented_toggle.dart';
import '../../data/account_store.dart';
import '../../data/mock_data.dart';
import '../../models/models.dart';
import '../profile/data/profile_content.dart';
import '../seat/choose_seat_screen.dart';
import 'booking_draft.dart';
import 'widgets/booking_card.dart';
import 'widgets/booking_field.dart';
import 'widgets/booking_step_page.dart';
import 'widgets/passenger_card.dart';
import 'widgets/passenger_fields.dart';

/// Step two: who is flying — one card per seat bought, and where to send the
/// tickets.
///
/// The first card is the account holder, filled in from the account, because
/// that is who books nine trips in ten. Anyone else is one tap off the saved
/// travellers, or typed in once and saved for next time. A complete card
/// folds to a summary with a green tick; one still being filled stays open
/// as the form and says how much is left.
///
/// Nothing is checked until Continue — a form that turns red while you are
/// still on the first letter is nagging — and from then on each card checks
/// itself as it is corrected.
class PassengersScreen extends StatefulWidget {
  const PassengersScreen({super.key, required this.draft});

  final BookingDraft draft;

  @override
  State<PassengersScreen> createState() => _PassengersScreenState();
}

class _PassengersScreenState extends State<PassengersScreen> {
  late final List<_Slot> _slots = _seed();
  late final List<GlobalKey> _cardKeys = [for (final _ in _slots) GlobalKey()];
  final GlobalKey _contactKey = GlobalKey();

  late final TextEditingController _email = TextEditingController(
    text: widget.draft.contactEmail.isNotEmpty
        ? widget.draft.contactEmail
        : AccountStore.instance.profile.email,
  );
  late final TextEditingController _phone = TextEditingController(
    text: widget.draft.contactPhone.isNotEmpty
        ? widget.draft.contactPhone
        : AccountStore.instance.profile.phone,
  );

  String? _emailError;
  String? _phoneError;

  /// Continue has been pressed once, so cards now check themselves live.
  bool _tried = false;

  BookingDraft get _draft => widget.draft;

  List<_Slot> _seed() {
    final int count = _draft.query.passengers;
    if (_draft.travellers.length == count) {
      return [for (final Traveller t in _draft.travellers) _Slot.of(t)];
    }
    return [
      _Slot.of(AccountStore.instance.self),
      for (int i = 1; i < count; i++) _Slot.blank(),
    ];
  }

  @override
  void dispose() {
    for (final _Slot slot in _slots) {
      slot.dispose();
    }
    _email.dispose();
    _phone.dispose();
    super.dispose();
  }

  // ── Checks ────────────────────────────────────────────────────────────────

  static final RegExp _nameShape = RegExp(r"^[A-Za-zÀ-ÖØ-öø-ÿ' .\-]+$");
  static final RegExp _passportShape = RegExp(r'^[A-Z0-9]{6,9}$');

  /// Field → what is wrong with it, for one card.
  Map<String, String> _check(int index) {
    final _Slot slot = _slots[index];
    final Map<String, String> errors = {};

    String? name(String value, String which) {
      final String v = value.trim();
      if (v.isEmpty) return 'Enter the $which name as on the passport';
      if (!_nameShape.hasMatch(v)) return 'Use letters only, as printed';
      return null;
    }

    final String? first = name(slot.first.text, 'first');
    if (first != null) errors['first'] = first;
    final String? last = name(slot.last.text, 'last');
    if (last != null) errors['last'] = last;

    // The same person twice on one booking is always a slip.
    if (first == null && last == null) {
      for (int j = 0; j < index; j++) {
        if (_slots[j].fullName.toLowerCase() == slot.fullName.toLowerCase()) {
          errors['first'] = 'Already on this booking as Traveller ${j + 1}';
        }
      }
    }

    final DateTime departure = _draft.flights.first.departure;
    final DateTime? born = DateMaskFormatter.parse(slot.dob.text);
    if (born == null) {
      errors['dob'] = slot.dob.text.isEmpty
          ? 'Enter a date of birth'
          : 'Use DD/MM/YYYY';
    } else if (!born.isBefore(MockData.now)) {
      errors['dob'] = 'A date of birth cannot be in the future';
    } else if (_ageOn(departure, born) < 12) {
      errors['dob'] = 'Adults are 12 or over on the day they fly';
    }

    final String passport = slot.passport.text.trim().toUpperCase();
    if (passport.isEmpty) {
      errors['passport'] = 'Enter the passport number';
    } else if (!_passportShape.hasMatch(passport)) {
      errors['passport'] = 'Passport numbers are 6–9 letters and digits';
    }

    final DateTime? expires = DateMaskFormatter.parse(slot.expiry.text);
    if (expires == null) {
      errors['expiry'] = slot.expiry.text.isEmpty
          ? 'Enter the expiry date'
          : 'Use DD/MM/YYYY';
    } else if (!expires.isAfter(_draft.lastDeparture)) {
      errors['expiry'] = 'Expires before your trip — use a valid passport';
    }
    return errors;
  }

  static int _ageOn(DateTime day, DateTime born) {
    int age = day.year - born.year;
    if (day.month < born.month ||
        (day.month == born.month && day.day < born.day)) {
      age--;
    }
    return age;
  }

  String? _checkEmail() {
    final String v = _email.text.trim();
    if (v.isEmpty) return 'Enter an email for your e-tickets';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v)) {
      return 'That email does not look right';
    }
    return null;
  }

  String? _checkPhone() {
    final int digits = _phone.text.replaceAll(RegExp(r'\D'), '').length;
    if (digits == 0) return 'Enter a number for flight updates';
    if (digits < 8) return 'That number looks too short';
    return null;
  }

  /// Every keystroke redraws the card's count of what is left; after
  /// Continue, the card's red lines correct themselves too.
  void _changed(int index) {
    setState(() {
      if (_tried) _slots[index].errors = _check(index);
    });
  }

  // ── Actions ───────────────────────────────────────────────────────────────

  void _continue() {
    FocusScope.of(context).unfocus();
    int? firstBad;
    setState(() {
      _tried = true;
      for (int i = 0; i < _slots.length; i++) {
        final Map<String, String> errors = _check(i);
        _slots[i].errors = errors;
        if (errors.isNotEmpty) {
          _slots[i].editing = true;
          firstBad ??= i;
        }
      }
      _emailError = _checkEmail();
      _phoneError = _checkPhone();
    });

    final bool contactBad = _emailError != null || _phoneError != null;
    if (firstBad != null || contactBad) {
      HapticFeedback.mediumImpact();
      showBookingSnack(
        context,
        firstBad != null
            ? 'Check the details for Traveller ${firstBad! + 1}'
            : 'Check your contact details',
        aboveBar: true,
      );
      // Bring the first card that needs fixing into view, once the form has
      // opened out.
      final GlobalKey key = firstBad != null
          ? _cardKeys[firstBad!]
          : _contactKey;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final BuildContext? card = key.currentContext;
        if (card != null && card.mounted) {
          Scrollable.ensureVisible(
            card,
            duration: const Duration(milliseconds: 360),
            curve: Curves.easeOutCubic,
          );
        }
      });
      return;
    }

    final List<Traveller> travellers = [
      for (final _Slot slot in _slots) slot.build(),
    ];
    for (final (i, slot) in _slots.indexed) {
      // Always remember the account holder's own passport details (date of
      // birth, nationality, passport) so they prefill on the next booking and
      // the traveller never has to retype them. Anyone else is saved only when
      // the "save for next time" tick is on.
      if (slot.save || slot.isAccountHolder) {
        AccountStore.instance.saveTraveller(travellers[i]);
      }
    }

    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    Navigator.of(context).push(
      BookingStep.seats.route(
        (_) => ChooseSeatScreen(
          draft: _draft.copyWith(
            travellers: travellers,
            contactEmail: _email.text.trim(),
            contactPhone: _phone.text.trim(),
          ),
        ),
      ),
    );
  }

  /// Saved adults not already on another card — the one on this card
  /// included, so its chip can show as chosen.
  List<Traveller> _available(int index) {
    final Set<String> used = {
      for (final (j, slot) in _slots.indexed)
        if (j != index && slot.sourceId != null) slot.sourceId!,
    };
    return AccountStore.instance.travellers
        .where((t) => t.type == TravellerType.adult && !used.contains(t.id))
        .toList();
  }

  void _fillFrom(int index, Traveller traveller) {
    HapticFeedback.selectionClick();
    FocusScope.of(context).unfocus();
    final _Slot slot = _slots[index];
    setState(() {
      slot.fill(traveller);
      // A saved passport that runs out before the trip opens the card
      // straight away, rather than at Continue.
      final Map<String, String> errors = _check(index);
      if (errors.isNotEmpty) {
        slot
          ..errors = errors
          ..editing = true;
      }
    });
  }

  void _someoneNew(int index) {
    HapticFeedback.selectionClick();
    setState(_slots[index].clear);
  }

  /// Folds a complete card back to its summary.
  void _fold(int index) {
    FocusScope.of(context).unfocus();
    setState(() {
      final _Slot slot = _slots[index];
      slot.errors = _check(index);
      if (slot.errors.isEmpty) slot.editing = false;
    });
  }

  Future<void> _pickDate(int index, {required bool birthday}) async {
    FocusScope.of(context).unfocus();
    final _Slot slot = _slots[index];
    final TextEditingController field = birthday ? slot.dob : slot.expiry;
    final DateTime today = DateUtils.dateOnly(MockData.now);
    final DateTime? picked = await showDatePickerSheet(
      context,
      title: birthday ? 'Date of birth' : 'Passport expiry',
      subtitle: birthday
          ? 'As printed on the passport'
          : 'Printed beside “Date of expiry”',
      firstDate: birthday ? DateTime(1920) : today,
      lastDate: birthday
          ? today
          : DateTime(today.year + 20, today.month, today.day),
      initialDate:
          DateMaskFormatter.parse(field.text) ??
          (birthday ? DateTime(1990, 1, 1) : null),
    );
    if (picked == null || !mounted) return;
    field.text = DateMaskFormatter.format(picked);
    _changed(index);
  }

  void _pickNationality(int index) {
    final _Slot slot = _slots[index];
    showAppSheet<void>(
      context,
      title: 'Nationality',
      subtitle: 'As printed on the passport',
      children: [
        for (final String country in _countries)
          NationalityOption(
            country: country,
            selected: slot.nationality == country,
            onTap: () {
              setState(() => slot.nationality = country);
              Navigator.of(context).pop();
            },
          ),
      ],
    );
  }

  /// Every country — the full nationality list (Jamaica first), same source as
  /// the traveller form.
  static final List<String> _countries =
      ProfileContent.nationalities.map((n) => n.name).toList();

  // ── Layout ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final int count = _slots.length;
    final List<int> missing = [
      for (int i = 0; i < count; i++) _check(i).length,
    ];
    final int ready = missing.where((m) => m == 0).length;

    return BookingStepPage(
      title: 'Passengers',
      step: BookingStep.passengers,
      bottomBar: CheckoutBar(
        title: Fmt.money(_draft.fares + _draft.taxes),
        caption: ready == count
            ? '$count ${count == 1 ? 'traveller' : 'travellers'} · '
                  '${_draft.fare.label} fare'
            : '$ready of $count travellers ready',
        actionLabel: 'Continue',
        onAction: _continue,
      ),
      children: [
        FadeInUp(
          child: PageGutter(
            child: PageIntro(
              overline: '${_draft.routeLabel} · ${_draft.dateLabel}',
              title: 'Who’s flying?',
              subtitle: count == 1
                  ? 'Enter your details exactly as on your passport'
                  : '$count adults · names exactly as on each passport',
            ),
          ),
        ),
        const SizedBox(height: 18),
        for (final (i, slot) in _slots.indexed) ...[
          FadeInUp(
            order: 1 + i,
            child: PageGutter(
              key: _cardKeys[i],
              child: PassengerCard(
                label:
                    'Traveller ${i + 1} · Adult'
                    '${slot.isAccountHolder ? ' · You' : ''}',
                name: slot.fullName,
                initials: slot.initials,
                missing: missing[i],
                flagged: _tried || slot.errors.isNotEmpty,
                open: slot.editing,
                onEdit: () => setState(() => slot.editing = true),
                onDone: () => _fold(i),
                child: slot.editing
                    ? _form(i, slot)
                    : PassengerSummary(facts: slot.facts),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        const SizedBox(height: 4),
        FadeInUp(
          order: 1 + count,
          child: PageGutter(
            key: _contactKey,
            child: BookingCard(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const CardHeading(
                    icon: AppIcons.mail,
                    title: 'Contact details',
                    subtitle: 'E-tickets and flight updates go here',
                  ),
                  const SizedBox(height: 16),
                  PassengerFieldGroup(
                    children: [
                      PassengerTextRow(
                        label: 'Email',
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        errorText: _emailError,
                        onChanged: (_) {
                          if (_tried) {
                            setState(() => _emailError = _checkEmail());
                          }
                        },
                      ),
                      PassengerTextRow(
                        label: 'Mobile number',
                        controller: _phone,
                        keyboardType: TextInputType.phone,
                        autofillHints: const [AutofillHints.telephoneNumber],
                        textInputAction: TextInputAction.done,
                        errorText: _phoneError,
                        onChanged: (_) {
                          if (_tried) {
                            setState(() => _phoneError = _checkPhone());
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        FadeInUp(
          order: 2 + count,
          child: PageGutter(
            child: Row(
              children: [
                const Icon(AppIcons.lock, size: 14, color: AppColors.inkFaint),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Passport details go to the airline and border control, '
                    'and nowhere else.',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// A card open as the form: saved travellers to pick from, then the name
  /// and the passport as two groups, then whether to keep them.
  Widget _form(int i, _Slot slot) {
    final Map<String, String> errors = slot.errors;
    final List<Traveller> saved = _available(i);

    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (saved.isNotEmpty) ...[
            SavedTravellerChips(
              travellers: saved,
              selectedId: slot.sourceId,
              onPick: (t) => _fillFrom(i, t),
              onSomeoneNew: slot.sourceId == null ? null : () => _someoneNew(i),
            ),
            const SizedBox(height: 18),
          ],
          PassengerFieldGroup(
            label: 'Name as on passport',
            children: [
              PassengerControlRow(
                label: 'Title',
                control: SizedBox(
                  width: 168,
                  child: SegmentedToggle<String>(
                    options: _Slot.titles,
                    value: slot.title,
                    labelOf: (t) => t,
                    height: 38,
                    onChanged: (t) {
                      HapticFeedback.selectionClick();
                      setState(() => slot.title = t);
                    },
                  ),
                ),
              ),
              PassengerTextRow(
                label: 'First and middle names',
                hint: 'e.g. Maya Putri',
                controller: slot.first,
                capitalization: TextCapitalization.words,
                autofillHints: const [AutofillHints.givenName],
                errorText: errors['first'],
                onChanged: (_) => _changed(i),
              ),
              PassengerTextRow(
                label: 'Last name',
                hint: 'e.g. Kusuma',
                controller: slot.last,
                capitalization: TextCapitalization.words,
                autofillHints: const [AutofillHints.familyName],
                errorText: errors['last'],
                onChanged: (_) => _changed(i),
              ),
            ],
          ),
          const SizedBox(height: 18),
          PassengerFieldGroup(
            label: 'Passport',
            children: [
              PassengerTextRow(
                label: 'Date of birth',
                hint: 'DD/MM/YYYY',
                controller: slot.dob,
                keyboardType: TextInputType.number,
                inputFormatters: const [DateMaskFormatter()],
                errorText: errors['dob'],
                onChanged: (_) => _changed(i),
                trailing: PassengerCalendarButton(
                  onTap: () => _pickDate(i, birthday: true),
                ),
              ),
              PassengerPickerRow(
                label: 'Nationality',
                value: slot.nationality,
                leading: PassengerFlag(country: slot.nationality),
                onTap: () => _pickNationality(i),
              ),
              PassengerTextRow(
                label: 'Passport number',
                hint: 'e.g. C4821937',
                controller: slot.passport,
                capitalization: TextCapitalization.characters,
                errorText: errors['passport'],
                onChanged: (_) => _changed(i),
              ),
              PassengerTextRow(
                label: 'Passport expiry',
                hint: 'DD/MM/YYYY',
                controller: slot.expiry,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                inputFormatters: const [DateMaskFormatter()],
                errorText: errors['expiry'],
                onChanged: (_) => _changed(i),
                trailing: PassengerCalendarButton(
                  onTap: () => _pickDate(i, birthday: false),
                ),
              ),
            ],
          ),
          if (!slot.isAccountHolder) ...[
            const SizedBox(height: 14),
            TickRow(
              checked: slot.save,
              label: slot.sourceId == null
                  ? 'Save to my travellers for next time'
                  : 'Update their saved details too',
              onChanged: (on) => setState(() => slot.save = on),
            ),
          ],
        ],
      ),
    );
  }
}

/// One traveller's card, as typed so far.
class _Slot {
  _Slot.blank() : editing = true;

  _Slot.of(Traveller traveller) : editing = false {
    fill(traveller);
  }

  /// The saved traveller this card was filled from, if any.
  String? sourceId;
  bool isAccountHolder = false;

  /// Open as the form rather than folded to its summary.
  bool editing;

  /// "Mr" · "Ms" · "Mrs"
  String title = 'Mr';
  String nationality = 'Indonesia';

  /// Save the person to the account on Continue.
  bool save = false;

  Map<String, String> errors = const {};

  final TextEditingController first = TextEditingController();
  final TextEditingController last = TextEditingController();
  final TextEditingController dob = TextEditingController();
  final TextEditingController passport = TextEditingController();
  final TextEditingController expiry = TextEditingController();

  static const List<String> titles = ['Mr', 'Ms', 'Mrs'];

  void fill(Traveller t) {
    sourceId = t.id;
    isAccountHolder = t.isAccountHolder;
    title = titles.contains(t.title) ? t.title : 'Mr';
    first.text = t.firstName;
    last.text = t.lastName;
    dob.text = t.dateOfBirth == null
        ? ''
        : DateMaskFormatter.format(t.dateOfBirth!);
    nationality = t.nationality;
    passport.text = t.passportNumber ?? '';
    expiry.text = t.passportExpiry == null
        ? ''
        : DateMaskFormatter.format(t.passportExpiry!);
    editing = false;
    save = false;
    errors = const {};
  }

  void clear() {
    sourceId = null;
    isAccountHolder = false;
    title = 'Mr';
    nationality = 'Indonesia';
    for (final TextEditingController c in [
      first,
      last,
      dob,
      passport,
      expiry,
    ]) {
      c.clear();
    }
    editing = true;
    save = false;
    errors = const {};
  }

  /// "Maya Kusuma"
  String get fullName => '${first.text.trim()} ${last.text.trim()}'.trim();

  String get initials {
    final String f = first.text.trim();
    final String l = last.text.trim();
    return '${f.isEmpty ? '' : f[0]}${l.isEmpty ? '' : l[0]}'.toUpperCase();
  }

  /// What the folded card shows — what a gate agent would check.
  List<(String, String)> get facts {
    final DateTime? born = DateMaskFormatter.parse(dob.text);
    final DateTime? expires = DateMaskFormatter.parse(expiry.text);
    final String number = passport.text.trim().toUpperCase();
    return [
      ('Date of birth', born == null ? '—' : Fmt.fullDate(born)),
      ('Nationality', nationality),
      (
        'Passport',
        number.length < 4 ? '—' : '•• ${number.substring(number.length - 4)}',
      ),
      ('Expires', expires == null ? '—' : Fmt.fullDate(expires)),
    ];
  }

  /// The traveller as typed. New people get an id off their name, so the same
  /// person saved twice lands on one entry rather than two.
  Traveller build() {
    final String slug = fullName.toLowerCase().replaceAll(RegExp(r'\W+'), '-');
    return Traveller(
      id: sourceId ?? 'traveller-$slug',
      title: title,
      firstName: first.text.trim(),
      lastName: last.text.trim(),
      dateOfBirth: DateMaskFormatter.parse(dob.text),
      nationality: nationality,
      passportNumber: passport.text.trim().toUpperCase(),
      passportExpiry: DateMaskFormatter.parse(expiry.text),
      isAccountHolder: isAccountHolder,
    );
  }

  void dispose() {
    for (final TextEditingController c in [
      first,
      last,
      dob,
      passport,
      expiry,
    ]) {
      c.dispose();
    }
  }
}
