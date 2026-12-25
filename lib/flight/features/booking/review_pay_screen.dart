import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/checkout_bar.dart';
import '../../core/widgets/fade_in_up.dart';
import '../../core/widgets/feature_page.dart';
import '../../core/widgets/flight_path_line.dart';
import '../../core/widgets/payment_logo.dart';
import '../../core/widgets/press_effect.dart';
import '../../core/widgets/summary_row.dart';
import '../../data/account_store.dart';
import '../../models/models.dart';
import '../profile/add_card_screen.dart';
import 'booking_draft.dart';
import 'payment_processing_route.dart';
import 'widgets/booking_card.dart';
import 'widgets/booking_step_page.dart';
import 'widgets/route_title.dart';

/// The last step, kept to four calm blocks: the trip in one card, how it is
/// being paid (the method's real logo, with a promo code folded away under
/// it), what it all comes to, and the one box that has to be ticked.
///
/// The total is broken down line by line above the button, so the figure on
/// "Pay" is never a number the traveller has not already seen added up.
class ReviewPayScreen extends StatefulWidget {
  const ReviewPayScreen({super.key, required this.draft});

  final BookingDraft draft;

  @override
  State<ReviewPayScreen> createState() => _ReviewPayScreenState();
}

class _ReviewPayScreenState extends State<ReviewPayScreen> {
  late PayOption _payment = widget.draft.payment ?? _defaultPayment();
  late PromoCode? _promo = widget.draft.promo;
  final TextEditingController _code = TextEditingController();
  String? _codeError;

  /// The promo row opened into its field. A code already on the draft counts
  /// as open, so taking it off leaves the field there to type another.
  late bool _promoOpen = widget.draft.promo != null;
  bool _agreed = false;

  static PayOption _defaultPayment() {
    final PaymentMethod? card = AccountStore.instance.defaultPaymentMethod;
    return card == null ? PayOption.applePay : PayOption.card(card);
  }

  BookingDraft get _draft => widget.draft.copyWith(
    promo: _promo,
    clearPromo: _promo == null,
    payment: _payment,
  );

  @override
  void initState() {
    super.initState();
    // The sheet lists every logo; have them decoded before it opens.
    PaymentLogo.precache();
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _applyCode() {
    FocusScope.of(context).unfocus();
    final String typed = _code.text.trim();
    if (typed.isEmpty) {
      setState(() => _codeError = 'Enter a code to apply it');
      return;
    }
    final PromoCode? promo = PromoCode.lookup(typed);
    if (promo != null) HapticFeedback.lightImpact();
    setState(() {
      _promo = promo;
      _codeError = promo == null
          ? '“${typed.toUpperCase()}” isn’t a valid code'
          : null;
    });
  }

  void _removeCode() => setState(() {
    _promo = null;
    _codeError = null;
    _code.clear();
  });

  void _choosePayment() {
    final AccountStore account = AccountStore.instance;
    final String? defaultId = account.defaultPaymentMethod?.id;

    void pick(PayOption option) {
      HapticFeedback.selectionClick();
      setState(() => _payment = option);
      Navigator.of(context).pop();
    }

    showAppSheet<void>(
      context,
      title: 'Payment method',
      children: [
        const _GroupLabel('Cards'),
        _Group(
          children: [
            for (final PaymentMethod card in account.paymentMethods)
              _MethodTile(
                option: PayOption.card(card),
                caption: card.id == defaultId
                    ? 'Expires ${card.expiry} · Default'
                    : 'Expires ${card.expiry}',
                selected: _payment.id == card.id,
                onTap: () => pick(PayOption.card(card)),
              ),
            _AddCardTile(
              onTap: () {
                Navigator.of(context).pop();
                _addCard();
              },
            ),
          ],
        ),
        const SizedBox(height: 20),
        const _GroupLabel('Express checkout'),
        _Group(
          children: [
            for (final PayOption wallet in PayOption.wallets)
              _MethodTile(
                option: wallet,
                caption: wallet.caption,
                selected: _payment == wallet,
                onTap: () => pick(wallet),
              ),
          ],
        ),
      ],
    );
  }

  /// Out to the card form, and back with the new card chosen.
  Future<void> _addCard() async {
    final AccountStore account = AccountStore.instance;
    final Set<String> before = {
      for (final PaymentMethod card in account.paymentMethods) card.id,
    };
    await Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const AddCardScreen()));
    if (!mounted) return;
    final List<PaymentMethod> added = [
      for (final PaymentMethod card in account.paymentMethods)
        if (!before.contains(card.id)) card,
    ];
    if (added.isEmpty) return;
    setState(() => _payment = PayOption.card(added.last));
    // The form's own toast sits on the Pay button; say it above the bar.
    showBookingSnack(
      context,
      '${added.last.label} added and selected',
      aboveBar: true,
    );
  }

  void _pay() {
    FocusScope.of(context).unfocus();
    Navigator.of(context).push(PaymentProcessingRoute(draft: _draft));
  }

  @override
  Widget build(BuildContext context) {
    final BookingDraft draft = _draft;

    return BookingStepPage(
      title: 'Review & Pay',
      step: BookingStep.pay,
      bottomBar: CheckoutBar(
        title: Fmt.money(draft.total),
        caption: _agreed
            ? '${draft.travellersLabel} · incl. taxes & fees'
            : 'Accept the terms below',
        actionLabel: 'Pay ${Fmt.money(draft.total)}',
        onAction: _agreed ? _pay : null,
      ),
      children: [
        FadeInUp(
          child: PageGutter(child: _TripCard(draft: draft)),
        ),
        const SizedBox(height: 12),
        FadeInUp(
          order: 1,
          child: PageGutter(
            child: _Panel(
              children: [
                _PaymentMethodRow(option: _payment, onChange: _choosePayment),
                const _Rule(),
                AnimatedSize(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: _promo != null
                      ? _PromoApplied(
                          promo: _promo!,
                          saving: draft.discount,
                          onRemove: _removeCode,
                        )
                      : _promoOpen
                      ? _PromoField(
                          controller: _code,
                          error: _codeError,
                          onApply: _applyCode,
                          onChanged: () {
                            if (_codeError != null) {
                              setState(() => _codeError = null);
                            }
                          },
                        )
                      : _PromoPrompt(
                          onTap: () => setState(() => _promoOpen = true),
                        ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        FadeInUp(
          order: 2,
          child: PageGutter(child: _PriceCard(draft: draft)),
        ),
        const SizedBox(height: 18),
        FadeInUp(
          order: 3,
          child: PageGutter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TickRow(
                  checked: _agreed,
                  label:
                      'I accept the ${draft.fare.label} fare rules, the '
                      'conditions of carriage and the dangerous goods '
                      'policy.',
                  onChanged: (on) => setState(() => _agreed = on),
                ),
                const SizedBox(height: 14),
                const Row(
                  children: [
                    Icon(AppIcons.lock, size: 13, color: AppColors.inkFaint),
                    SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Secure, encrypted payment · charged in USD',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: AppColors.inkFaint,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ── Surfaces ────────────────────────────────────────────────────────────────

/// A white card on the canvas, its rows split by hairlines that run the full
/// inner width.
class _Panel extends StatelessWidget {
  const _Panel({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: AppColors.cardBorder,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule({this.indent = 16});

  final double indent;

  @override
  Widget build(BuildContext context) => Container(
    height: 1,
    margin: EdgeInsets.only(left: indent, right: 16),
    color: AppColors.line,
  );
}

// ── The trip ────────────────────────────────────────────────────────────────

/// The whole trip in one card: the route as its heading, each flight as a
/// line with its times and seats, and who is flying.
class _TripCard extends StatelessWidget {
  const _TripCard({required this.draft});

  final BookingDraft draft;

  @override
  Widget build(BuildContext context) {
    return _Panel(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RouteTitle(
                flights: draft.flights,
                isReturn: draft.isRoundTrip,
                style: const TextStyle(
                  fontSize: 22,
                  height: 1.15,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.4,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${draft.tripLabel} · ${draft.dateLabel} · '
                '${draft.cabin.label} ${draft.fare.label}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: AppColors.inkMuted,
                ),
              ),
            ],
          ),
        ),
        for (final (i, flight) in draft.flights.indexed) ...[
          const _Rule(),
          _FlightLine(
            flight: flight,
            label:
                '${draft.legLabel(i)} · ${Fmt.weekday(flight.departure)}, '
                '${Fmt.dayMonth(flight.departure)}',
            seats: [
              for (int t = 0; t < draft.travellerCount; t++)
                draft.seatAt(i, t) ?? '—',
            ],
          ),
        ],
        if (draft.travellers.isNotEmpty) ...[
          const _Rule(),
          _TravellersLine(draft: draft),
        ],
      ],
    );
  }
}

/// One flight of the trip: which it is and when, the two airports with their
/// times either side of the path, then the carrier and where the party sits.
class _FlightLine extends StatelessWidget {
  const _FlightLine({
    required this.flight,
    required this.label,
    required this.seats,
  });

  final Flight flight;

  /// "Outbound · Fri, 4 Sep"
  final String label;
  final List<String> seats;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.05,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _End(
                code: flight.from.code,
                time: Fmt.time(flight.departure),
                alignment: CrossAxisAlignment.start,
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Column(
                    children: [
                      Text(
                        Fmt.duration(flight.duration),
                        maxLines: 1,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.inkMuted,
                        ),
                      ),
                      const SizedBox(height: 2),
                      const FlightPathLine(planeLength: 15),
                    ],
                  ),
                ),
              ),
              _End(
                code: flight.to.code,
                time: Fmt.time(flight.arrival),
                alignment: CrossAxisAlignment.end,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${flight.airline} · ${flight.code}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppColors.inkFaint,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              const Icon(AppIcons.seat, size: 13, color: AppColors.primary),
              const SizedBox(width: 5),
              Text(
                seats.join(' · '),
                maxLines: 1,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.1,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A code over its clock time.
class _End extends StatelessWidget {
  const _End({required this.code, required this.time, required this.alignment});

  final String code;
  final String time;
  final CrossAxisAlignment alignment;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: alignment,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          code,
          style: const TextStyle(
            fontSize: 18,
            height: 1.15,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 1),
        Text(
          time,
          maxLines: 1,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.05,
            color: AppColors.inkMuted,
          ),
        ),
      ],
    );
  }
}

/// Everyone on the booking, and where their e-tickets go.
class _TravellersLine extends StatelessWidget {
  const _TravellersLine({required this.draft});

  final BookingDraft draft;

  static const double _disc = 32;

  /// Each disc tucks under the next by a third, clear of its initials.
  static const double _step = _disc * 0.7;

  String get _names {
    final List<Traveller> people = draft.travellers;
    if (people.length == 1) return people.single.fullName;
    final List<String> first = [for (final t in people) t.firstName];
    return '${first.sublist(0, first.length - 1).join(', ')} & ${first.last}';
  }

  @override
  Widget build(BuildContext context) {
    final List<Traveller> people = draft.travellers;
    final int shown = people.length.clamp(1, 3);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 14),
      child: Row(
        children: [
          // The party as overlapping initials, each ringed in white.
          SizedBox(
            width: _disc + (shown - 1) * _step,
            height: _disc,
            child: Stack(
              children: [
                for (int i = 0; i < shown; i++)
                  Positioned(
                    left: i * _step,
                    child: Container(
                      padding: const EdgeInsets.all(2),
                      decoration: const BoxDecoration(
                        color: AppColors.surface,
                        shape: BoxShape.circle,
                      ),
                      child: InitialsDisc(
                        initials: people[i].initials,
                        size: _disc - 4,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _names,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.15,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  draft.contactEmail.isEmpty
                      ? draft.travellersLabel
                      : 'E-tickets to ${draft.contactEmail}',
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
        ],
      ),
    );
  }
}

// ── Payment ─────────────────────────────────────────────────────────────────

/// How it is being paid: the method's own logo, its name, and the way to
/// change it. The whole row opens the sheet, not just the word.
class _PaymentMethodRow extends StatelessWidget {
  const _PaymentMethodRow({required this.option, required this.onChange});

  final PayOption option;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: onChange,
      scale: 0.985,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 10, 16),
        child: Row(
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: PaymentLogo(
                option.logo,
                key: ValueKey(option.id),
                height: 34,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    option.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    option.caption,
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
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              child: Text(
                'Change',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.1,
                  color: AppColors.primary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The well a promo row leads with, the same size as a logo tile so the
/// payment card's rows line up.
class _PromoWell extends StatelessWidget {
  const _PromoWell({this.solid = false});

  final bool solid;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 34 * PaymentLogo.aspectRatio,
      height: 34,
      decoration: BoxDecoration(
        color: solid ? AppColors.primary : AppColors.primarySoft,
        borderRadius: BorderRadius.circular(34 * 0.2),
      ),
      child: Icon(
        AppIcons.promoCode,
        size: 18,
        color: solid ? Colors.white : AppColors.primary,
      ),
    );
  }
}

/// "Add promo code" — the field stays folded away until it is asked for.
class _PromoPrompt extends StatelessWidget {
  const _PromoPrompt({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: onTap,
      scale: 0.985,
      child: const Padding(
        padding: EdgeInsets.fromLTRB(16, 13, 16, 13),
        child: Row(
          children: [
            _PromoWell(),
            SizedBox(width: 14),
            Expanded(
              child: Text(
                'Add promo code',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.1,
                  color: AppColors.ink,
                ),
              ),
            ),
            SizedBox(width: 8),
            Icon(AppIcons.add, size: 20, color: AppColors.primary),
          ],
        ),
      ),
    );
  }
}

/// The code field, opened: a single input with Apply inside it, and the
/// reason under it when a code does not take.
class _PromoField extends StatefulWidget {
  const _PromoField({
    required this.controller,
    required this.error,
    required this.onApply,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String? error;
  final VoidCallback onApply;
  final VoidCallback onChanged;

  @override
  State<_PromoField> createState() => _PromoFieldState();
}

class _PromoFieldState extends State<_PromoField> {
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool failed = widget.error != null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            height: 48,
            padding: const EdgeInsets.only(left: 14, right: 5),
            decoration: BoxDecoration(
              color: AppColors.surfaceAlt,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: failed
                    ? AppColors.danger
                    : _focus.hasFocus
                    ? AppColors.primary
                    : AppColors.line,
                width: _focus.hasFocus || failed ? 1.4 : 1,
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  AppIcons.promoCode,
                  size: 18,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: widget.controller,
                    focusNode: _focus,
                    autofocus: true,
                    textCapitalization: TextCapitalization.characters,
                    inputFormatters: const [_UpperCase()],
                    textInputAction: TextInputAction.done,
                    onChanged: (_) => widget.onChanged(),
                    onSubmitted: (_) => widget.onApply(),
                    cursorColor: AppColors.primary,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                      color: AppColors.ink,
                    ),
                    decoration: const InputDecoration(
                      isCollapsed: true,
                      border: InputBorder.none,
                      hintText: 'Promo code',
                      hintStyle: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        letterSpacing: -0.05,
                        color: AppColors.inkFaint,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                PressEffect(
                  onTap: widget.onApply,
                  scale: 0.92,
                  child: Container(
                    height: 38,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      gradient: AppColors.actionGradient,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      'Apply',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.1,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (failed) ...[
            const SizedBox(height: 7),
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Text(
                widget.error!,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.danger,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Codes are shown the way they are printed, whatever the keyboard sends.
class _UpperCase extends TextInputFormatter {
  const _UpperCase();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => newValue.copyWith(text: newValue.text.toUpperCase());
}

/// A code that took: what it is worth, and a way to take it off again.
class _PromoApplied extends StatelessWidget {
  const _PromoApplied({
    required this.promo,
    required this.saving,
    required this.onRemove,
  });

  final PromoCode promo;
  final double saving;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 13, 10, 13),
      child: Row(
        children: [
          const _PromoWell(solid: true),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${promo.code} applied',
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.15,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'You save ${Fmt.money(saving)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.success,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          PressEffect(
            onTap: onRemove,
            scale: 0.9,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              child: Text(
                'Remove',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.1,
                  color: AppColors.primary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Price ───────────────────────────────────────────────────────────────────

/// What it all comes to, line by line, then the total in bold.
class _PriceCard extends StatelessWidget {
  const _PriceCard({required this.draft});

  final BookingDraft draft;

  @override
  Widget build(BuildContext context) {
    final int n = draft.travellerCount;
    String each(double price) =>
        n > 1 ? ' · $n × ${Fmt.money(price, decimals: false)}' : '';

    return BookingCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Price details',
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.25,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 8),
          SummaryRow(
            label:
                '${draft.fare.label} fare'
                '${n > 1 ? ' · $n × ${Fmt.money(draft.farePerTraveller)}' : ''}',
            value: Fmt.money(draft.fares),
          ),
          SummaryRow(
            label: 'Taxes & airport fees',
            value: Fmt.money(draft.taxes),
          ),
          SummaryRow(
            label: 'Seats',
            value: draft.seatFees == 0 ? 'Included' : Fmt.money(draft.seatFees),
          ),
          for (final AddOn addOn in draft.addOns)
            SummaryRow(
              label: '${addOn.title}${each(addOn.price)}',
              value: Fmt.money(addOn.price * n),
            ),
          if (draft.promo != null)
            SummaryRow(
              label: 'Promo ${draft.promo!.code}',
              value: '−${Fmt.money(draft.discount)}',
              valueColor: AppColors.success,
            ),
          const SizedBox(height: 8),
          Container(height: 1, color: AppColors.line),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              const Expanded(
                child: Text(
                  'Total',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    color: AppColors.ink,
                  ),
                ),
              ),
              Text(
                Fmt.money(draft.total),
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.45,
                  color: AppColors.ink,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── The payment sheet ───────────────────────────────────────────────────────

/// "Cards", "Express checkout" — a small heading over a group of rows.
class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.05,
          color: AppColors.inkMuted,
        ),
      ),
    );
  }
}

/// Rows grouped on one soft panel, a hairline between each pair that starts
/// where the text does.
class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0) const _Rule(indent: 16 + _MethodTile.logoWidth + 14),
            child,
          ],
        ],
      ),
    );
  }
}

/// One way to pay in the sheet: logo, name and a line under it. The chosen
/// one carries the tick, and nothing else marks it out.
class _MethodTile extends StatelessWidget {
  const _MethodTile({
    required this.option,
    required this.caption,
    required this.selected,
    required this.onTap,
  });

  final PayOption option;
  final String caption;
  final bool selected;
  final VoidCallback onTap;

  static const double logoHeight = 32;
  static const double logoWidth = logoHeight * PaymentLogo.aspectRatio;

  @override
  Widget build(BuildContext context) {
    return _TileFrame(
      onTap: onTap,
      leading: PaymentLogo(option.logo, height: logoHeight),
      title: option.label,
      caption: caption,
      trailing: selected ? const SheetTick() : null,
    );
  }
}

/// "Add a new card" — out to the card form, at the foot of the cards.
class _AddCardTile extends StatelessWidget {
  const _AddCardTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return _TileFrame(
      onTap: onTap,
      leading: Container(
        width: _MethodTile.logoWidth,
        height: _MethodTile.logoHeight,
        decoration: BoxDecoration(
          color: AppColors.primarySoft,
          borderRadius: BorderRadius.circular(_MethodTile.logoHeight * 0.2),
        ),
        child: const Icon(AppIcons.add, size: 18, color: AppColors.primary),
      ),
      title: 'Add a new card',
      titleColor: AppColors.primary,
      caption: 'Visa, Mastercard, Amex or JCB',
      trailing: const Icon(
        AppIcons.chevronRight,
        size: 16,
        color: AppColors.inkFaint,
      ),
    );
  }
}

class _TileFrame extends StatelessWidget {
  const _TileFrame({
    required this.onTap,
    required this.leading,
    required this.title,
    required this.caption,
    this.trailing,
    this.titleColor = AppColors.ink,
  });

  final VoidCallback onTap;
  final Widget leading;
  final String title;
  final String caption;
  final Widget? trailing;
  final Color titleColor;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                      color: titleColor,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    caption,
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
            if (trailing != null) ...[const SizedBox(width: 10), trailing!],
          ],
        ),
      ),
    );
  }
}
