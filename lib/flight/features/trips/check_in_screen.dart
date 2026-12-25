import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/dashed_line.dart';
import '../../core/widgets/date_picker_sheet.dart';
import '../../core/widgets/fade_in_up.dart';
import '../../core/widgets/feature_page.dart';
import '../../core/widgets/field_chip.dart';
import '../../core/widgets/icon_tile.dart';
import '../../core/widgets/press_effect.dart';
import '../../core/widgets/primary_button.dart';
import '../../core/widgets/soft_tag.dart';
import '../../core/widgets/ticket_card.dart';
import '../../core/widgets/user_avatar.dart';
import '../../data/account_store.dart';
import '../../data/mock_data.dart';
import '../../data/trip_store.dart';
import '../../models/models.dart';
import '../auth/widgets/auth_field.dart';
import '../tickets/boarding_passes_screen.dart';
import 'trip_rules.dart';
import 'widgets/trip_sections.dart';
import 'widgets/trip_sheets.dart';

/// The four things online check-in asks, in the order a desk agent would.
enum _Step {
  travellers("Who's checking in?"),
  documents('Travel documents'),
  safety('Safety declaration'),
  seats('Your seats'),
  done("You're checked in");

  const _Step(this.title);

  final String title;
}

/// Online check-in for one booking: who is going, their passports, the
/// dangerous-goods declaration and their seats — then the passes.
///
/// It is one page that moves through its steps rather than four pushed
/// screens, so back steps back through the questions instead of out of the
/// flow, and the bar at the foot always says what is still missing before it
/// lets the traveller on. A passport that is missing or runs out too soon is
/// fixed right there on the step, written back to the account so the next
/// booking already has it.
class CheckInScreen extends StatefulWidget {
  const CheckInScreen({super.key, required this.reference});

  /// The booking's PNR — read live from [TripStore].
  final String reference;

  @override
  State<CheckInScreen> createState() => _CheckInScreenState();
}

class _CheckInScreenState extends State<CheckInScreen> {
  _Step _step = _Step.travellers;
  Set<int>? _selected;
  bool _declared = false;

  static const List<_Step> _questions = [
    _Step.travellers,
    _Step.documents,
    _Step.safety,
    _Step.seats,
  ];

  /// The traveller as the account knows them now — with any passport fixed
  /// since the booking was made — falling back to the booking's own copy.
  Traveller _current(Traveller booked) {
    for (final Traveller t in AccountStore.instance.travellers) {
      if (t.id == booked.id) return t;
    }
    return booked;
  }

  List<int> _chosen(Booking booking) {
    final Set<int> selected =
        _selected ??
        List<int>.generate(booking.travellers.length, (i) => i).toSet();
    return selected.toList()..sort();
  }

  void _toggle(Booking booking, int traveller) {
    HapticFeedback.selectionClick();
    final Set<int> selected = _chosen(booking).toSet();
    if (!selected.remove(traveller)) selected.add(traveller);
    setState(() => _selected = selected);
  }

  void _back() {
    final int at = _questions.indexOf(_step);
    if (at <= 0 || _step == _Step.done) {
      Navigator.of(context).maybePop();
      return;
    }
    setState(() => _step = _questions[at - 1]);
  }

  /// What still stands between this step and the next — null when nothing
  /// does.
  String? _blocker(Booking booking) {
    final List<int> chosen = _chosen(booking);
    return switch (_step) {
      _Step.travellers when chosen.isEmpty =>
        'Choose at least one traveller to check in',
      _Step.documents
          when chosen.any(
            (t) =>
                booking.documentIssue(_current(booking.travellers[t])) !=
                DocumentIssue.none,
          ) =>
        'Fix the passport details above to continue',
      _Step.safety when !_declared => 'Tick the declaration to continue',
      _ => null,
    };
  }

  void _next(Booking booking) {
    if (_blocker(booking) != null) return;
    if (_step == _Step.seats) {
      _finish(booking);
      return;
    }
    HapticFeedback.selectionClick();
    setState(() => _step = _questions[_questions.indexOf(_step) + 1]);
  }

  void _finish(Booking booking) {
    CheckInLedger.record(booking.reference, _chosen(booking));
    TripStore.instance.checkIn(booking.reference);
    HapticFeedback.heavyImpact();
    setState(() => _step = _Step.done);
  }

  void _openPasses() => Navigator.of(context).pushReplacement(
    MaterialPageRoute<void>(
      builder: (_) => BoardingPassesScreen(reference: widget.reference),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([TripStore.instance, AccountStore.instance]),
      builder: (context, _) {
        final Booking? booking = TripStore.instance.byReference(
          widget.reference,
        );
        if (booking == null) {
          return const FeaturePage(title: 'Online Check-in', children: []);
        }

        return PopScope(
          canPop: _step == _Step.travellers || _step == _Step.done,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _back();
          },
          child: _step == _Step.done
              ? _DonePage(
                  booking: booking,
                  travellers: _chosen(booking),
                  onPasses: _openPasses,
                )
              : _questionPage(booking),
        );
      },
    );
  }

  Widget _questionPage(Booking booking) {
    final int at = _questions.indexOf(_step);
    final String? blocker = _blocker(booking);
    final List<int> chosen = _chosen(booking);

    final Widget body = switch (_step) {
      _Step.travellers => _TravellersStep(
        booking: booking,
        selected: chosen,
        onToggle: (t) => _toggle(booking, t),
      ),
      _Step.documents => _DocumentsStep(
        booking: booking,
        travellers: [for (final t in chosen) _current(booking.travellers[t])],
      ),
      _Step.safety => _SafetyStep(
        declared: _declared,
        onDeclare: () {
          HapticFeedback.selectionClick();
          setState(() => _declared = !_declared);
        },
      ),
      _Step.seats => _SeatsStep(booking: booking, travellers: chosen),
      _Step.done => const SizedBox.shrink(),
    };

    return FeaturePage(
      title: 'Online Check-in',
      onBack: _back,
      bottomBar: _StepBar(
        hint: blocker,
        label: _step == _Step.seats
            ? 'Check in ${chosen.length} '
                  '${chosen.length == 1 ? 'traveller' : 'travellers'}'
            : 'Continue',
        icon: _step == _Step.seats ? AppIcons.checkIn : AppIcons.arrowRight,
        onTap: blocker == null ? () => _next(booking) : null,
      ),
      children: [
        PageGutter(
          child: _Progress(step: at, of: _questions.length),
        ),
        const SizedBox(height: 18),
        // Keyed on the step so each one arrives with its own entrance.
        KeyedSubtree(
          key: ValueKey(_step),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FadeInUp(
                child: PageGutter(
                  child: PageIntro(
                    overline:
                        'Step ${at + 1} of ${_questions.length} · '
                        '${booking.firstFlight.code} ${booking.routeText}',
                    title: _step.title,
                    subtitle: switch (_step) {
                      _Step.travellers =>
                        'Everyone on the booking is selected. Anyone you '
                            'leave out can check in at the airport.',
                      _Step.documents =>
                        booking.isInternational
                            ? 'Passports must be valid until '
                                  '${Fmt.fullDate(booking.passportNeededUntil)} '
                                  '— six months after the trip ends.'
                            : 'Bring the passport or ID you booked with. It '
                                  'must be valid on the day you fly.',
                      _Step.safety =>
                        'None of these may fly in any bag — except power '
                            'banks, which travel in the cabin only.',
                      _Step.seats =>
                        'Happy with these? Tap a seat to move — it is '
                            'free on your fare.',
                      _Step.done => null,
                    },
                  ),
                ),
              ),
              const SizedBox(height: 18),
              FadeInUp(order: 1, child: PageGutter(child: body)),
            ],
          ),
        ),
      ],
    );
  }
}

/// Four bars, one per question, filled up to the one being asked.
class _Progress extends StatelessWidget {
  const _Progress({required this.step, required this.of});

  final int step;
  final int of;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (int i = 0; i < of; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              height: 5,
              decoration: BoxDecoration(
                color: i <= step ? AppColors.primary : AppColors.lineOnCanvas,
                borderRadius: BorderRadius.circular(100),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// The foot of each step: what is missing, if anything, over the button that
/// moves on.
class _StepBar extends StatelessWidget {
  const _StepBar({
    required this.hint,
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String? hint;
  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final double bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    return Container(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 14 + bottomInset),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: AppColors.cardBorder,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
            child: hint == null
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          AppIcons.info,
                          size: 14,
                          color: AppColors.inkFaint,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            hint!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: AppColors.inkMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
          AnimatedOpacity(
            duration: const Duration(milliseconds: 200),
            opacity: onTap == null ? 0.45 : 1,
            child: PrimaryButton(
              label: label,
              icon: icon,
              expand: true,
              onTap: onTap,
            ),
          ),
        ],
      ),
    );
  }
}

/// A square tick box — solid brand blue with a white tick once chosen.
class _TickBox extends StatelessWidget {
  const _TickBox({required this.on});

  final bool on;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: on ? AppColors.primary : AppColors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: on ? AppColors.primary : AppColors.lineOnCanvas,
          width: 1.6,
        ),
      ),
      child: on
          ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
          : null,
    );
  }
}

// ── Step 1 · Travellers ─────────────────────────────────────────────────────

class _TravellersStep extends StatelessWidget {
  const _TravellersStep({
    required this.booking,
    required this.selected,
    required this.onToggle,
  });

  final Booking booking;
  final List<int> selected;
  final ValueChanged<int> onToggle;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final (int t, Traveller traveller) in booking.travellers.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: PressEffect(
              onTap: () => onToggle(t),
              scale: 0.98,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: selected.contains(t)
                        ? AppColors.primary
                        : AppColors.lineOnCanvas,
                    width: selected.contains(t) ? 1.4 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    UserAvatar(name: traveller.fullName, size: 42),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${traveller.title} ${traveller.fullName}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.15,
                              color: AppColors.ink,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${traveller.type.label} · '
                            '${booking.flights.length == 1 ? 'Seat' : 'Seats'} '
                            '${[for (final row in booking.seats) row[t]].join(' · ')}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: AppColors.inkFaint,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    _TickBox(on: selected.contains(t)),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

// ── Step 2 · Documents ──────────────────────────────────────────────────────

class _DocumentsStep extends StatelessWidget {
  const _DocumentsStep({required this.booking, required this.travellers});

  final Booking booking;
  final List<Traveller> travellers;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final Traveller traveller in travellers)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _PassportCard(
              key: ValueKey(traveller.id),
              booking: booking,
              traveller: traveller,
            ),
          ),
      ],
    );
  }
}

/// One traveller's passport: read back when it will do, opened up for
/// editing right on the card when it will not.
class _PassportCard extends StatefulWidget {
  const _PassportCard({
    super.key,
    required this.booking,
    required this.traveller,
  });

  final Booking booking;
  final Traveller traveller;

  @override
  State<_PassportCard> createState() => _PassportCardState();
}

class _PassportCardState extends State<_PassportCard> {
  late final TextEditingController _number = TextEditingController(
    text: widget.traveller.passportNumber ?? '',
  );
  late DateTime? _expiry = widget.traveller.passportExpiry;
  String? _numberError;
  String? _expiryError;

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  Future<void> _pickExpiry() async {
    final DateTime needed = widget.booking.passportNeededUntil;
    final DateTime suggested = DateTime(needed.year + 5, needed.month);
    final DateTime? picked = await showDatePickerSheet(
      context,
      title: 'Passport expiry date',
      subtitle: 'Must be valid until at least ${Fmt.fullDate(needed)}',
      initialDate: _expiry != null && _expiry!.isAfter(MockData.now)
          ? _expiry!
          : suggested,
      firstDate: MockData.now,
      lastDate: DateTime(MockData.now.year + 20),
    );
    if (picked != null) {
      setState(() {
        _expiry = picked;
        _expiryError = null;
      });
    }
  }

  void _save() {
    final String number = _number.text.trim().toUpperCase();
    final DateTime needed = widget.booking.passportNeededUntil;
    setState(() {
      _numberError = RegExp(r'^[A-Z0-9]{6,9}$').hasMatch(number)
          ? null
          : 'Six to nine letters and numbers, as printed';
      _expiryError = _expiry == null
          ? 'Choose the expiry date'
          : _expiry!.isBefore(needed)
          ? 'Must be valid until ${Fmt.fullDate(needed)}'
          : null;
    });
    if (_numberError != null || _expiryError != null) return;
    AccountStore.instance.saveTraveller(
      widget.traveller.copyWith(
        passportNumber: number,
        passportExpiry: _expiry,
      ),
    );
    HapticFeedback.lightImpact();
  }

  @override
  Widget build(BuildContext context) {
    final Traveller traveller = widget.traveller;
    final DocumentIssue issue = widget.booking.documentIssue(traveller);
    final bool ok = issue == DocumentIssue.none;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: ok ? AppColors.lineOnCanvas : AppColors.danger,
          width: ok ? 1 : 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconTile(
                icon: AppIcons.passport,
                size: 40,
                background: ok
                    ? AppColors.primarySoft
                    : AppColors.danger.withValues(alpha: 0.1),
                foreground: ok ? AppColors.primary : AppColors.danger,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      traveller.fullName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.15,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Passport · ${traveller.nationality}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppColors.inkFaint,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SoftTag(
                label: issue.label,
                icon: ok ? AppIcons.check : AppIcons.warning,
                dense: true,
                background: ok
                    ? AppColors.success.withValues(alpha: 0.12)
                    : AppColors.danger.withValues(alpha: 0.1),
                foreground: ok ? AppColors.success : AppColors.danger,
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (ok)
            Container(
              padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
              decoration: BoxDecoration(
                color: AppColors.surfaceAlt,
                borderRadius: BorderRadius.circular(16),
                border: AppColors.innerBorder,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _Fact(
                      label: 'Number',
                      value: traveller.passportNumber!,
                    ),
                  ),
                  Expanded(
                    child: _Fact(
                      label: 'Expires',
                      value: Fmt.fullDate(traveller.passportExpiry!),
                      end: true,
                    ),
                  ),
                ],
              ),
            )
          else ...[
            Text(
              issue == DocumentIssue.missing
                  ? 'We need a passport for ${traveller.firstName} before '
                        'the airline will issue a pass.'
                  : 'This passport expires '
                        '${Fmt.fullDate(traveller.passportExpiry!)} — too soon '
                        'for this trip. Add the new one.',
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.35,
                fontWeight: FontWeight.w500,
                color: AppColors.inkMuted,
              ),
            ),
            const SizedBox(height: 12),
            AuthField(
              icon: AppIcons.passport,
              hint: 'Passport number',
              controller: _number,
              capitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.done,
              errorText: _numberError,
              onChanged: (_) {
                if (_numberError != null) setState(() => _numberError = null);
              },
            ),
            const SizedBox(height: 10),
            FieldChip(
              label: 'Expiry date',
              value: _expiry == null ? 'Choose date' : Fmt.fullDate(_expiry!),
              icon: AppIcons.calendar,
              muted: _expiry == null,
              onTap: _pickExpiry,
            ),
            if (_expiryError != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 7, 12, 0),
                child: Text(
                  _expiryError!,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppColors.danger,
                  ),
                ),
              ),
            const SizedBox(height: 14),
            PrimaryButton(
              label: 'Save passport',
              icon: AppIcons.check,
              expand: true,
              height: 48,
              onTap: _save,
            ),
          ],
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value, this.end = false});

  final String label;
  final String value;
  final bool end;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: end
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelSmall),
        const SizedBox(height: 3),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.2,
            color: AppColors.ink,
          ),
        ),
      ],
    );
  }
}

// ── Step 3 · Safety ─────────────────────────────────────────────────────────

class _SafetyStep extends StatelessWidget {
  const _SafetyStep({required this.declared, required this.onDeclare});

  final bool declared;
  final VoidCallback onDeclare;

  /// The standard list every airline reads back at the desk.
  static const List<(IconData, String, String)> _items = [
    (
      AppIcons.powerBank,
      'Power banks & spare lithium batteries',
      'Cabin bag only — never in the hold',
    ),
    (
      AppIcons.flammable,
      'Flammable liquids, gases & lighters',
      'Fuel, paint thinner, camping gas, matches',
    ),
    (
      AppIcons.explosive,
      'Explosives & fireworks',
      'Flares, sparklers, party poppers, ammunition',
    ),
    (
      AppIcons.wind,
      'Compressed gases & aerosols',
      'Self-defence sprays, oxygen, large aerosols',
    ),
    (
      AppIcons.toxic,
      'Toxic, corrosive or radioactive items',
      'Acids, bleach, pesticides, mercury',
    ),
    (
      AppIcons.sharp,
      'Weapons & sharp objects',
      'Knives, tools and replicas in cabin bags',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SectionCard(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: Column(
            children: [
              for (final (int i, (IconData icon, String title, String note))
                  in _items.indexed) ...[
                if (i > 0)
                  const Divider(height: 1, thickness: 1, color: AppColors.line),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  child: Row(
                    children: [
                      IconTile(icon: icon, size: 38),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.15,
                                color: AppColors.ink,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              note,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: AppColors.inkFaint,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        PressEffect(
          onTap: onDeclare,
          scale: 0.98,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: declared ? AppColors.primarySoft : AppColors.surface,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: declared ? AppColors.primary : AppColors.lineOnCanvas,
                width: declared ? 1.4 : 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _TickBox(on: declared),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'I confirm no one I am checking in is carrying any of '
                    'these, and that we packed our own bags.',
                    style: TextStyle(
                      fontSize: 13.5,
                      height: 1.4,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.1,
                      color: AppColors.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ── Step 4 · Seats ──────────────────────────────────────────────────────────

class _SeatsStep extends StatelessWidget {
  const _SeatsStep({required this.booking, required this.travellers});

  final Booking booking;
  final List<int> travellers;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final (int f, Flight flight) in booking.flights.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: SectionCard(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const IconTile(
                        icon: AppIcons.plane,
                        size: 36,
                        iconSize: 16,
                        background: AppColors.primarySoft,
                        foreground: AppColors.primary,
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${flight.route} · ${flight.code}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.15,
                                color: AppColors.ink,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${dayLabel(flight.departure)} · '
                              '${Fmt.time(flight.departure)} · '
                              '${flight.aircraft}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (final int t in travellers) ...[
                    const Divider(
                      height: 1,
                      thickness: 1,
                      color: AppColors.line,
                    ),
                    PressEffect(
                      onTap: () => showSeatSheet(
                        context,
                        booking,
                        flight: f,
                        traveller: t,
                      ),
                      scale: 0.98,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        child: Row(
                          children: [
                            UserAvatar(
                              name: booking.travellers[t].fullName,
                              size: 32,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                booking.travellers[t].fullName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: -0.1,
                                  color: AppColors.ink,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.fromLTRB(11, 6, 8, 6),
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                borderRadius: BorderRadius.circular(100),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    AppIcons.seat,
                                    size: 13,
                                    color: Colors.white,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    booking.seats[f][t],
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(width: 3),
                                  const Icon(
                                    AppIcons.chevronRight,
                                    size: 11,
                                    color: Colors.white,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }
}

// ── Done ────────────────────────────────────────────────────────────────────

/// The end of check-in: the tick, who is on, and the way to their passes.
class _DonePage extends StatelessWidget {
  const _DonePage({
    required this.booking,
    required this.travellers,
    required this.onPasses,
  });

  final Booking booking;
  final List<int> travellers;
  final VoidCallback onPasses;

  static const double _stubHeight = 64;

  @override
  Widget build(BuildContext context) {
    final Flight flight = booking.flights[booking.nextFlightIndex ?? 0];
    final int passes = travellers.length * booking.flights.length;
    final List<String> names = [
      for (final t in travellers) booking.travellers[t].firstName,
    ];
    final String who = names.length == 1
        ? names.first
        : '${names.take(names.length - 1).join(', ')} and ${names.last}';

    return FeaturePage(
      title: 'Online Check-in',
      onBack: () => Navigator.of(context).maybePop(),
      bottomBar: _StepBar(
        hint: null,
        label: passes == 1
            ? 'View boarding pass'
            : 'View $passes boarding passes',
        icon: AppIcons.scanFrame,
        onTap: onPasses,
      ),
      children: [
        const SizedBox(height: 8),
        const Center(
          child: FadeInUp(
            scale: 0.6,
            duration: Duration(milliseconds: 520),
            child: _DoneBadge(),
          ),
        ),
        const SizedBox(height: 18),
        FadeInUp(
          order: 1,
          child: PageGutter(
            child: Text(
              _Step.done.title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ),
        ),
        const SizedBox(height: 8),
        FadeInUp(
          order: 2,
          child: PageGutter(
            child: Text(
              '$who ${names.length == 1 ? 'is' : 'are'} all set for '
              '${flight.cityRoute}. Bag drop closes 45 minutes before '
              'departure.',
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(height: 1.4),
            ),
          ),
        ),
        const SizedBox(height: 24),
        FadeInUp(
          order: 3,
          child: PageGutter(
            child: TicketCard(
              notchFromBottom: _stubHeight,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _Fact(label: 'Flight', value: flight.code),
                        ),
                        Expanded(
                          child: _Fact(label: 'Gate', value: flight.liveGate),
                        ),
                        Expanded(
                          child: _Fact(
                            label: 'Boarding',
                            value: Fmt.time(flight.liveBoarding),
                            end: true,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: _Fact(label: 'Route', value: flight.route),
                        ),
                        Expanded(
                          child: _Fact(
                            label: 'Terminal',
                            value: flight.terminal,
                          ),
                        ),
                        Expanded(
                          child: _Fact(
                            label: travellers.length == 1 ? 'Seat' : 'Seats',
                            value: [
                              for (final t in travellers)
                                booking.seats[booking.flights.indexOf(
                                  flight,
                                )][t],
                            ].join(' · '),
                            end: true,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: _stubHeight,
                      child: Column(
                        children: [
                          const DashedLine(dashLength: 4, gapLength: 5),
                          Expanded(
                            child: Row(
                              children: [
                                const Icon(
                                  AppIcons.ticket,
                                  size: 16,
                                  color: AppColors.primary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '$passes boarding '
                                    '${passes == 1 ? 'pass' : 'passes'} ready',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.1,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                ),
                                Text(
                                  booking.reference,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.5,
                                    color: AppColors.inkFaint,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        FadeInUp(
          order: 4,
          child: Center(
            child: PressEffect(
              onTap: () => Navigator.of(context).maybePop(),
              scale: 0.94,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Text(
                  'Back to trip',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.1,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A brand disc with a tick, in a soft ring — drawn rather than played, so
/// it lands the same every time and never holds a test open.
class _DoneBadge extends StatelessWidget {
  const _DoneBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 112,
      height: 112,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppColors.primarySoft,
        shape: BoxShape.circle,
      ),
      child: Container(
        width: 76,
        height: 76,
        decoration: const BoxDecoration(
          color: AppColors.primary,
          shape: BoxShape.circle,
        ),
        child: const Icon(Icons.check_rounded, size: 40, color: Colors.white),
      ),
    );
  }
}
