import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/choice_pills.dart';
import '../../../core/widgets/icon_tile.dart';
import '../../../core/widgets/press_effect.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/summary_row.dart';
import '../../../data/mock_data.dart';
import '../../../data/trip_store.dart';
import '../../../models/models.dart';
import '../trip_rules.dart';
import 'trip_ui.dart';

/// The sheets a booking is changed through after it is paid for: more
/// baggage, different seats, or calling the whole trip off. Each one writes
/// straight back to [TripStore], so the page behind it — and the list behind
/// that — has already caught up by the time the sheet is down.

Future<T?> _showSheet<T>(BuildContext context, Widget sheet) =>
    showModalBottomSheet<T>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => sheet,
    );

// ── Baggage ─────────────────────────────────────────────────────────────────

/// Buy extra checked baggage. A bag already bought can be traded up — the
/// difference is what is charged — but never down, the way airlines sell it.
Future<void> showBaggageSheet(BuildContext context, Booking booking) async {
  final BaggageOption? bought = await _showSheet<BaggageOption>(
    context,
    _BaggageSheet(booking: booking),
  );
  if (bought == null || !context.mounted) return;
  final Booking latest = TripStore.instance.byReference(booking.reference)!;
  final double charge = latest.baggagePrice(bought);
  TripStore.instance.replace(latest.withBaggage(bought));
  HapticFeedback.lightImpact();
  showTripSnack(
    context,
    '${bought.label} added · ${Fmt.money(charge)} charged to '
    '${latest.paymentLabel}',
    icon: AppIcons.bagAdded,
  );
}

class _BaggageSheet extends StatefulWidget {
  const _BaggageSheet({required this.booking});

  final Booking booking;

  @override
  State<_BaggageSheet> createState() => _BaggageSheetState();
}

class _BaggageSheetState extends State<_BaggageSheet> {
  late BaggageOption? _pick = _firstAvailable;

  Booking get _booking => widget.booking;

  BaggageOption? get _firstAvailable {
    final int have = _booking.addedBaggage?.kg ?? 0;
    for (final BaggageOption option in BaggageOption.values) {
      if (option.kg > have) return option;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final int have = _booking.addedBaggage?.kg ?? 0;
    final int people = _booking.travellers.length;
    final int flights = _booking.flights.length;
    final BaggageOption? pick = _pick;

    return AppSheet(
      title: 'Add checked baggage',
      subtitle:
          'Each traveller has ${_booking.baggageLabel} today. Extra '
          'baggage covers every flight of the trip.',
      footer: Opacity(
        opacity: pick == null ? 0.45 : 1,
        child: PrimaryButton(
          label: pick == null
              ? 'Largest bag already added'
              : 'Add ${pick.kg} kg · '
                    '${Fmt.money(_booking.baggagePrice(pick))}',
          icon: AppIcons.luggage,
          expand: true,
          onTap: pick == null ? null : () => Navigator.of(context).pop(pick),
        ),
      ),
      children: [
        for (final BaggageOption option in BaggageOption.values)
          if (option.kg <= have)
            SheetOption(
              icon: AppIcons.bagAdded,
              label: '+${option.kg} kg',
              subtitle: option.kg == have
                  ? 'On your booking'
                  : 'Smaller than the bag you have',
              selected: false,
              onTap: () {},
            )
          else
            SheetOption(
              icon: AppIcons.luggage,
              label: '+${option.kg} kg',
              subtitle:
                  '${Fmt.money(option.price, decimals: false)} per traveller, '
                  'per flight'
                  '${people * flights > 1 ? ' · ×${people * flights}' : ''}',
              trailing: '+${Fmt.money(_booking.baggagePrice(option))}',
              selected: option == pick,
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _pick = option);
              },
            ),
        const SizedBox(height: 4),
      ],
    );
  }
}

// ── Seats ───────────────────────────────────────────────────────────────────

/// Move a traveller to another free seat. Seat changes are free on every
/// fare, so there is no price to show — just the plan, and who sits where.
Future<void> showSeatSheet(
  BuildContext context,
  Booking booking, {
  int flight = 0,
  int traveller = 0,
}) async {
  final (int, int, String)? moved = await _showSheet<(int, int, String)>(
    context,
    _SeatSheet(booking: booking, flight: flight, traveller: traveller),
  );
  if (moved == null || !context.mounted) return;
  final (int f, int t, String seat) = moved;
  final Booking latest = TripStore.instance.byReference(booking.reference)!;
  TripStore.instance.replace(latest.withSeat(f, t, seat));
  HapticFeedback.lightImpact();
  showTripSnack(
    context,
    '${latest.travellers[t].firstName} is now in $seat on '
    '${latest.flights[f].route}',
    icon: AppIcons.seat,
  );
}

class _SeatSheet extends StatefulWidget {
  const _SeatSheet({
    required this.booking,
    required this.flight,
    required this.traveller,
  });

  final Booking booking;
  final int flight;
  final int traveller;

  @override
  State<_SeatSheet> createState() => _SeatSheetState();
}

class _SeatSheetState extends State<_SeatSheet> {
  late int _flight = widget.flight;
  late int _traveller = widget.traveller;
  String? _pick;

  /// The row the traveller sits in now — scrolled to on opening, so the plan
  /// starts where they are rather than at row 1.
  final GlobalKey _seatRow = GlobalKey();

  Booking get _booking => widget.booking;

  @override
  void initState() {
    super.initState();
    _reveal();
  }

  void _reveal() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final BuildContext? row = _seatRow.currentContext;
    if (row == null || !mounted) return;
    Scrollable.ensureVisible(
      row,
      alignment: 0.4,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  });

  void _switch({int? flight, int? traveller}) {
    HapticFeedback.selectionClick();
    setState(() {
      _flight = flight ?? _flight;
      _traveller = traveller ?? _traveller;
      _pick = null;
    });
    _reveal();
  }

  @override
  Widget build(BuildContext context) {
    final Set<String> taken = _booking.takenSeats(_flight);
    final List<String> party = _booking.seats[_flight];
    final String current = party[_traveller];
    final Traveller who = _booking.travellers[_traveller];

    return AppSheet(
      title: 'Change seats',
      subtitle:
          '${_booking.flights[_flight].route} · '
          '${_booking.flights[_flight].aircraft}',
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_booking.flights.length > 1) ...[
            ChoicePills<int>(
              options: List<int>.generate(_booking.flights.length, (i) => i),
              value: _flight,
              labelOf: (i) => _booking.flights[i].route,
              padding: EdgeInsets.zero,
              onChanged: (i) => _switch(flight: i),
            ),
            const SizedBox(height: 10),
          ],
          if (_booking.travellers.length > 1) ...[
            ChoicePills<int>(
              options: List<int>.generate(_booking.travellers.length, (i) => i),
              value: _traveller,
              labelOf: (i) =>
                  '${_booking.travellers[i].firstName} · '
                  '${_booking.seats[_flight][i]}',
              padding: EdgeInsets.zero,
              onChanged: (i) => _switch(traveller: i),
            ),
            const SizedBox(height: 10),
          ],
          const _SeatLegend(),
        ],
      ),
      footer: Opacity(
        opacity: _pick == null ? 0.45 : 1,
        child: PrimaryButton(
          label: _pick == null
              ? '${who.firstName} is in $current — pick a free seat'
              : 'Move ${who.firstName} to $_pick',
          icon: AppIcons.seat,
          expand: true,
          onTap: _pick == null
              ? null
              : () => Navigator.of(context).pop((_flight, _traveller, _pick!)),
        ),
      ),
      children: [
        _SeatPlan(
          rows: _booking.seatRows,
          focusRow: int.tryParse(current.substring(0, current.length - 1)),
          focusKey: _seatRow,
          seatOf: (label) {
            if (label == _pick) return _SeatState.picked;
            if (label == current) {
              return _pick == null ? _SeatState.picked : _SeatState.current;
            }
            if (party.contains(label)) return _SeatState.party;
            if (taken.contains(label)) return _SeatState.taken;
            return _SeatState.free;
          },
          partyInitials: {
            for (final (int i, String seat) in party.indexed)
              seat: _booking.travellers[i].initials,
          },
          onPick: (label) {
            HapticFeedback.selectionClick();
            setState(() => _pick = label == current ? null : label);
          },
        ),
      ],
    );
  }
}

enum _SeatState { free, taken, party, current, picked }

/// The cabin as a plain grid — A B, the aisle with the row number in it,
/// C D. Not the booking flow's fuselage: here the traveller already knows the
/// aircraft and only wants to see what is free.
class _SeatPlan extends StatelessWidget {
  const _SeatPlan({
    required this.rows,
    required this.seatOf,
    required this.partyInitials,
    required this.onPick,
    this.focusRow,
    this.focusKey,
  });

  final int rows;

  /// The row [focusKey] is hung on.
  final int? focusRow;
  final Key? focusKey;
  final _SeatState Function(String label) seatOf;
  final Map<String, String> partyInitials;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(20),
        border: AppColors.innerBorder,
      ),
      child: Column(
        children: [
          _row(
            (letter) => Center(
              child: Text(
                letter,
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
            const SizedBox.shrink(),
            height: 18,
          ),
          const SizedBox(height: 6),
          for (int row = 1; row <= rows; row++)
            Padding(
              key: row == focusRow ? focusKey : null,
              padding: const EdgeInsets.only(bottom: 6),
              child: _row(
                (letter) => _Seat(
                  label: '$row$letter',
                  state: seatOf('$row$letter'),
                  initials: partyInitials['$row$letter'],
                  onTap: () => onPick('$row$letter'),
                ),
                Center(
                  child: Text(
                    '$row',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.inkFaint,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _row(
    Widget Function(String letter) seat,
    Widget aisle, {
    double height = 36,
  }) {
    final List<String> letters = MockData.seatLetters;
    return SizedBox(
      height: height,
      child: Row(
        children: [
          for (final String l in letters.take(2)) ...[
            Expanded(child: seat(l)),
            const SizedBox(width: 6),
          ],
          SizedBox(width: 28, child: aisle),
          for (final String l in letters.skip(2)) ...[
            const SizedBox(width: 6),
            Expanded(child: seat(l)),
          ],
        ],
      ),
    );
  }
}

class _Seat extends StatelessWidget {
  const _Seat({
    required this.label,
    required this.state,
    required this.onTap,
    this.initials,
  });

  final String label;
  final _SeatState state;
  final String? initials;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (Color fill, Color border, Color ink) = switch (state) {
      _SeatState.free => (
        AppColors.surface,
        AppColors.lineOnCanvas,
        AppColors.inkMuted,
      ),
      _SeatState.taken => (AppColors.line, AppColors.line, AppColors.inkFaint),
      _SeatState.party => (
        AppColors.primarySoft,
        AppColors.primary.withValues(alpha: 0.3),
        AppColors.primary,
      ),
      _SeatState.current => (
        AppColors.primarySoft,
        AppColors.primary,
        AppColors.primary,
      ),
      _SeatState.picked => (AppColors.primary, AppColors.primary, Colors.white),
    };
    final bool open = state == _SeatState.free || state == _SeatState.current;

    return PressEffect(
      onTap: open ? onTap : null,
      enabled: open,
      scale: 0.9,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: border),
        ),
        child: state == _SeatState.taken
            ? null
            : Text(
                state == _SeatState.party ? (initials ?? label) : label,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.1,
                  color: ink,
                ),
              ),
      ),
    );
  }
}

class _SeatLegend extends StatelessWidget {
  const _SeatLegend();

  @override
  Widget build(BuildContext context) {
    Widget key(Color fill, Color border, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: border),
          ),
        ),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );

    return Wrap(
      spacing: 14,
      runSpacing: 6,
      children: [
        key(AppColors.surface, AppColors.lineOnCanvas, 'Free'),
        key(AppColors.line, AppColors.line, 'Taken'),
        key(
          AppColors.primarySoft,
          AppColors.primary.withValues(alpha: 0.3),
          'Your party',
        ),
        key(AppColors.primary, AppColors.primary, 'Selected'),
      ],
    );
  }
}

// ── Cancelling ──────────────────────────────────────────────────────────────

/// Ask before calling the trip off, with the refund spelled out in money
/// rather than in fare rules. True once the booking is cancelled.
Future<bool> showCancelSheet(BuildContext context, Booking booking) async {
  final bool? confirmed = await _showSheet<bool>(
    context,
    _CancelSheet(booking: booking),
  );
  if (confirmed != true || !context.mounted) return false;
  TripStore.instance.cancel(booking.reference);
  HapticFeedback.mediumImpact();
  showTripSnack(
    context,
    booking.refundAmount > 0
        ? 'Booking cancelled · ${Fmt.money(booking.refundAmount)} '
              'on its way to ${booking.paymentLabel}'
        : 'Booking cancelled',
    icon: AppIcons.cancelBooking,
  );
  return true;
}

class _CancelSheet extends StatelessWidget {
  const _CancelSheet({required this.booking});

  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final FareFamily fare = booking.fare;
    final String rule = switch (fare) {
      FareFamily.flex => 'Cancel any time before departure, at no cost.',
      FareFamily.classic =>
        'Everything comes back except a '
            '${Fmt.money(FareFamily.classicFee, decimals: false)} fee per '
            'traveller.',
      FareFamily.lite =>
        'Nothing comes back on cancelling, but your seats are freed for '
            'someone else.',
    };

    return AppSheet(
      title: 'Cancel this booking?',
      subtitle:
          '${booking.routeText} · ${booking.datesLabel} · '
          '${booking.travellersLabel}',
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PrimaryButton(
            label: 'Cancel booking',
            icon: AppIcons.cancelBooking,
            expand: true,
            background: AppColors.danger,
            onTap: () => Navigator.of(context).pop(true),
          ),
          const SizedBox(height: 8),
          PrimaryButton(
            label: 'Keep my booking',
            expand: true,
            background: AppColors.surfaceAlt,
            foreground: AppColors.ink,
            onTap: () => Navigator.of(context).pop(false),
          ),
        ],
      ),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt,
            borderRadius: BorderRadius.circular(18),
            border: AppColors.innerBorder,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IconTile(
                icon: fare == FareFamily.lite ? AppIcons.info : AppIcons.refund,
                size: 38,
                background: AppColors.surface,
                foreground: AppColors.primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${fare.label} fare · ${fare.refund}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.15,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      rule,
                      style: const TextStyle(
                        fontSize: 12.5,
                        height: 1.35,
                        fontWeight: FontWeight.w500,
                        color: AppColors.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SummaryRow(label: 'Paid', value: Fmt.money(booking.total)),
        SummaryRow(
          label: fare == FareFamily.lite
              ? 'Non-refundable fare'
              : 'Cancellation fee',
          value: booking.cancellationFee == 0
              ? 'Free'
              : '−${Fmt.money(booking.cancellationFee)}',
        ),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 6),
          child: Divider(height: 1, thickness: 1, color: AppColors.line),
        ),
        SummaryRow(
          label: 'You get back',
          value: Fmt.money(booking.refundAmount),
          emphasis: true,
        ),
        const SizedBox(height: 4),
        Text(
          booking.refundAmount > 0
              ? 'Refunded to ${booking.paymentLabel} within 5–7 working days.'
              : 'Your seats are released as soon as you cancel.',
          style: Theme.of(context).textTheme.labelSmall,
        ),
        const SizedBox(height: 10),
      ],
    );
  }
}
