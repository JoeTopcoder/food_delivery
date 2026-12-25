import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/icon_tile.dart';
import '../../../core/widgets/press_effect.dart';
import '../../../core/widgets/soft_tag.dart';
import '../../../core/widgets/summary_row.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../models/models.dart';
import '../trip_rules.dart';

/// The cards under the flights on a trip's page: who is going and where each
/// of them sits, what was added on, and what it all came to.

/// A white card on the canvas, the frame every section of the page shares.
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: AppColors.cardBorder,
      ),
      child: child,
    );
  }
}

/// Everyone on the booking, and their seat on each flight. A seat is a chip
/// to tap while the trip is still ahead — that is where seats get changed.
class TravellersCard extends StatelessWidget {
  const TravellersCard({super.key, required this.booking, this.onSeat});

  final Booking booking;

  /// Flight, then traveller. Null once seats can no longer change.
  final void Function(int flight, int traveller)? onSeat;

  @override
  Widget build(BuildContext context) {
    final List<int> checkedIn = CheckInLedger.travellersFor(booking);

    return SectionCard(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Column(
        children: [
          for (final (int t, Traveller traveller)
              in booking.travellers.indexed) ...[
            if (t > 0)
              const Divider(height: 1, thickness: 1, color: AppColors.line),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  UserAvatar(name: traveller.fullName, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${traveller.title} ${traveller.fullName}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.15,
                                  color: AppColors.ink,
                                ),
                              ),
                            ),
                            if (checkedIn.contains(t)) ...[
                              const SizedBox(width: 8),
                              SoftTag(
                                label: 'Checked in',
                                dense: true,
                                background: AppColors.success.withValues(
                                  alpha: 0.12,
                                ),
                                foreground: AppColors.success,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${traveller.type.label}'
                          '${traveller.isAccountHolder ? ' · You' : ''}'
                          '${traveller.hasPassport ? ' · Passport ••${_tail(traveller.passportNumber!)}' : ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: AppColors.inkFaint,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final (int f, Flight flight)
                                in booking.flights.indexed)
                              _SeatChip(
                                route: flight.route,
                                seat: booking.seats[f][t],
                                onTap: onSeat == null
                                    ? null
                                    : () => onSeat!(f, t),
                              ),
                          ],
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
    );
  }

  static String _tail(String number) =>
      number.length <= 2 ? number : number.substring(number.length - 2);
}

class _SeatChip extends StatelessWidget {
  const _SeatChip({required this.route, required this.seat, this.onTap});

  final String route;
  final String seat;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: onTap,
      enabled: onTap != null,
      scale: 0.94,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 6, 8, 6),
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(100),
          border: AppColors.innerBorder,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              route,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AppColors.inkMuted,
              ),
            ),
            const SizedBox(width: 6),
            const Icon(AppIcons.seat, size: 12, color: AppColors.primary),
            const SizedBox(width: 3),
            Text(
              seat,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.1,
                color: AppColors.ink,
              ),
            ),
            if (onTap != null) ...[
              const SizedBox(width: 2),
              const Icon(
                AppIcons.chevronRight,
                size: 11,
                color: AppColors.inkFaint,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// What travels with the booking beyond the seat: the baggage the fare
/// includes, then everything bought on top of it.
class ExtrasCard extends StatelessWidget {
  const ExtrasCard({super.key, required this.booking, this.onAddBaggage});

  final Booking booking;
  final VoidCallback? onAddBaggage;

  @override
  Widget build(BuildContext context) {
    final FareFamily fare = booking.fare;
    final int included = booking.includedBaggageKg;

    return SectionCard(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Column(
        children: [
          _ExtraRow(
            icon: AppIcons.luggage,
            title: included == 0
                ? 'Cabin bag only'
                : '$included kg checked baggage',
            subtitle: 'Included with ${fare.label} · per traveller',
            trailing: 'Included',
          ),
          for (final String extra in booking.extras) ...[
            const Divider(height: 1, thickness: 1, color: AppColors.line),
            _ExtraRow(
              icon: _iconFor(extra),
              title: extra,
              subtitle: _subtitleFor(extra),
              trailing: 'Added',
              highlight: true,
            ),
          ],
          if (onAddBaggage != null) ...[
            const Divider(height: 1, thickness: 1, color: AppColors.line),
            PressEffect(
              onTap: onAddBaggage,
              scale: 0.98,
              child: const Padding(
                padding: EdgeInsets.symmetric(vertical: 13),
                child: Row(
                  children: [
                    IconTile(
                      icon: AppIcons.add,
                      size: 38,
                      background: AppColors.primarySoft,
                      foreground: AppColors.primary,
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Add more baggage',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.15,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    Icon(
                      AppIcons.chevronRight,
                      size: 14,
                      color: AppColors.primary,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  static IconData _iconFor(String extra) {
    final String lower = extra.toLowerCase();
    if (lower.contains('bag')) return AppIcons.bagAdded;
    if (lower.contains('flex')) return AppIcons.shield;
    if (lower.contains('insur')) return AppIcons.insurance;
    if (lower.contains('meal')) return AppIcons.meal;
    if (lower.contains('seat')) return AppIcons.seat;
    return AppIcons.check;
  }

  static String _subtitleFor(String extra) {
    if (BaggageOption.fromExtra(extra) != null) {
      return 'Every traveller, every flight';
    }
    final String lower = extra.toLowerCase();
    if (lower.contains('flexible')) return 'Free change up to 3h before';
    if (lower.contains('baggage')) {
      return '+1 checked bag, ${TripFacts.extraBagKg} kg max · per traveller';
    }
    return 'Added to this booking';
  }
}

class _ExtraRow extends StatelessWidget {
  const _ExtraRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.trailing,
    this.highlight = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String trailing;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          IconTile(
            icon: icon,
            size: 38,
            background: highlight
                ? AppColors.primarySoft
                : AppColors.surfaceAlt,
            foreground: highlight ? AppColors.primary : AppColors.ink,
          ),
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
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.15,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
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
          Text(
            trailing,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: highlight ? AppColors.primary : AppColors.inkFaint,
            ),
          ),
        ],
      ),
    );
  }
}

/// What the trip came to, and how it was paid — with the refund, once it has
/// been called off.
class PaymentCard extends StatelessWidget {
  const PaymentCard({super.key, required this.booking});

  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final int people = booking.travellers.length;
    final int flights = booking.flights.length;
    final bool cancelled = booking.phase == TripPhase.cancelled;

    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The lines review & pay showed, in its order, so the receipt adds
          // up to the total paid the way the checkout did.
          SummaryRow(
            label:
                '${booking.fare.label} fares · $people '
                '${people == 1 ? 'traveller' : 'travellers'}'
                '${flights > 1 ? ' × $flights flights' : ''}',
            value: Fmt.money(booking.fareSubtotal),
          ),
          if (booking.taxSubtotal > 0.005)
            SummaryRow(
              label: 'Taxes & airport fees',
              value: Fmt.money(booking.taxSubtotal),
            ),
          if (booking.seatSubtotal > 0.005)
            SummaryRow(label: 'Seats', value: Fmt.money(booking.seatSubtotal)),
          if (booking.extrasSubtotal > 0.005)
            SummaryRow(
              label: 'Extras & baggage',
              value: Fmt.money(booking.extrasSubtotal),
            ),
          if (booking.discount > 0.005)
            SummaryRow(
              label: 'Promo',
              value: '−${Fmt.money(booking.discount)}',
            ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 6),
            child: Divider(height: 1, thickness: 1, color: AppColors.line),
          ),
          SummaryRow(
            label: 'Total paid',
            value: Fmt.money(booking.total),
            emphasis: true,
          ),
          if (cancelled) ...[
            SummaryRow(
              label: booking.refundAmount > 0 ? 'Refunded' : 'Refund',
              value: booking.refundAmount > 0
                  ? Fmt.money(booking.refundAmount)
                  : 'Non-refundable',
              valueColor: booking.refundAmount > 0
                  ? AppColors.success
                  : AppColors.inkMuted,
            ),
          ],
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surfaceAlt,
              borderRadius: BorderRadius.circular(16),
              border: AppColors.innerBorder,
            ),
            child: Row(
              children: [
                const IconTile(
                  icon: AppIcons.card,
                  size: 36,
                  iconSize: 17,
                  background: AppColors.surface,
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        booking.paymentLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.1,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        cancelled && booking.refundAmount > 0
                            ? 'Refund issued · 5–7 working days'
                            : 'Paid ${Fmt.dayMonthTime(booking.bookedAt)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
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
      ),
    );
  }
}
