import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/circle_icon_button.dart';
import '../../core/widgets/fade_in_up.dart';
import '../../core/widgets/pass_ticket.dart';
import '../../core/widgets/feature_page.dart';
import '../../core/widgets/icon_tile.dart';
import '../../core/widgets/press_effect.dart';
import '../../core/widgets/primary_button.dart';
import '../../data/trip_store.dart';
import '../../models/models.dart';
import '../flight_status/flight_status_detail_screen.dart';
import '../home/widgets/section_header.dart';
import '../tickets/boarding_passes_screen.dart';
import 'check_in_screen.dart';
import 'trip_rules.dart';
import 'widgets/flight_segment_card.dart';
import 'widgets/next_trip_hero.dart';
import 'widgets/trip_sections.dart';
import 'widgets/trip_sheets.dart';
import 'widgets/trip_ui.dart';

/// One booking, and everything that can be done with it.
///
/// The boarding pass at the top is the trip at a glance — the same pass My
/// Flights leads with, the reference to read out under it, and how long
/// until it goes over it. Under it, every move the
/// booking allows sits in one grid, each tile saying when it is not yet
/// available rather than vanishing, so a traveller learns where check-in will
/// be before it opens. Then the trip itself: each flight as a full ticket,
/// who is on it and where they sit, what was added, and what it came to.
///
/// The booking is read live from [TripStore], so baggage bought, a seat moved
/// or the trip cancelled from a sheet shows here the moment the sheet closes.
class TripDetailScreen extends StatelessWidget {
  const TripDetailScreen({super.key, required this.reference});

  /// The booking's PNR — read live from [TripStore].
  final String reference;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: TripStore.instance,
      builder: (context, _) {
        final Booking? booking = TripStore.instance.byReference(reference);
        if (booking == null) return _Missing(reference: reference);
        return _TripPage(booking: booking);
      },
    );
  }
}

class _TripPage extends StatelessWidget {
  const _TripPage({required this.booking});

  final Booking booking;

  void _push(BuildContext context, Widget screen) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => screen));

  void _checkIn(BuildContext context) =>
      _push(context, CheckInScreen(reference: booking.reference));

  void _passes(BuildContext context) =>
      _push(context, BoardingPassesScreen(reference: booking.reference));

  void _track(BuildContext context, int flight) =>
      _push(context, FlightStatusDetailScreen(flight: booking.flights[flight]));

  void _copyReference(BuildContext context) {
    Clipboard.setData(ClipboardData(text: booking.reference));
    HapticFeedback.lightImpact();
    showTripSnack(
      context,
      'Booking reference ${booking.reference} copied',
      icon: AppIcons.copyText,
    );
  }

  void _share(BuildContext context) => showTripSnack(
    context,
    'Itinerary for ${booking.routeText} ready to share',
    icon: AppIcons.share,
  );

  List<_Action> _actions(BuildContext context) {
    final TripPhase phase = booking.phase;
    final _Action share = _Action(
      icon: AppIcons.share,
      label: 'Share trip',
      caption: 'Itinerary',
      onTap: () => _share(context),
    );
    final _Action bookAgain = _Action(
      icon: AppIcons.bookAgain,
      label: 'Book again',
      caption: booking.firstFlight.route,
      onTap: () => Navigator.of(context).maybePop(),
    );
    final _Action receipt = _Action(
      icon: AppIcons.receiptText,
      label: 'Receipt',
      caption: 'PDF',
      onTap: () => showTripSnack(
        context,
        'Receipt for ${booking.reference} saved to Files',
        icon: AppIcons.download,
      ),
    );

    if (phase == TripPhase.completed) return [bookAgain, receipt, share];
    if (phase == TripPhase.cancelled) {
      return [
        bookAgain,
        receipt,
        _Action(
          icon: AppIcons.support,
          label: 'Get help',
          caption: '24/7 chat',
          onTap: () => showTripSnack(
            context,
            'Connecting you to Skyward support…',
            icon: AppIcons.support,
          ),
        ),
      ];
    }

    final bool canCheckIn = TripStore.canCheckIn(booking);
    final bool checkedIn = booking.status == BookingStatus.checkedIn;
    final int passes = CheckInLedger.passesFor(booking).length;
    final String opens = Fmt.dayMonthTime(booking.checkInOpensAt);

    return [
      _Action(
        icon: AppIcons.checkIn,
        label: 'Check in',
        caption: canCheckIn
            ? 'Open now'
            : checkedIn
            ? 'Done'
            : booking.checkInMissed
            ? 'At the airport'
            // Day over time, so the caption breaks where it reads.
            : 'Opens ${Fmt.dayMonth(booking.checkInOpensAt)}\n'
                  '${Fmt.time(booking.checkInOpensAt)}',
        lit: canCheckIn,
        enabled: canCheckIn,
        onTap: canCheckIn
            ? () => _checkIn(context)
            : () => showTripSnack(
                context,
                checkedIn
                    ? 'You are already checked in for this trip'
                    : booking.checkInMissed
                    ? 'Online check-in has closed — the airport desk can help'
                    : 'Online check-in opens $opens',
                icon: AppIcons.info,
              ),
      ),
      _Action(
        icon: AppIcons.scanFrame,
        label: (checkedIn ? passes : booking.passCount) == 1
            ? 'Boarding pass'
            : 'Boarding passes',
        caption: checkedIn
            ? '$passes ${passes == 1 ? 'pass' : 'passes'}'
            : 'After check-in',
        lit: checkedIn,
        enabled: checkedIn,
        onTap: checkedIn
            ? () => _passes(context)
            : () => showTripSnack(
                context,
                'Your boarding passes appear here once you check in',
                icon: AppIcons.info,
              ),
      ),
      _Action(
        icon: AppIcons.flightTracking,
        label: 'Flight status',
        caption: booking.flights[booking.nextFlightIndex ?? 0].code,
        onTap: () => _track(context, booking.nextFlightIndex ?? 0),
      ),
      _Action(
        icon: AppIcons.luggage,
        label: 'Add baggage',
        caption: booking.addedBaggage == BaggageOption.values.last
            ? 'Maxed out'
            : 'From ${Fmt.money(BaggageOption.values.first.price, decimals: false)}',
        onTap: () => showBaggageSheet(context, booking),
      ),
      _Action(
        icon: AppIcons.seat,
        label: 'Change seats',
        caption: 'Free',
        onTap: () => showSeatSheet(context, booking),
      ),
      _Action(
        icon: AppIcons.ticketDownload,
        label: 'E-ticket',
        caption: 'PDF',
        onTap: () => showTripSnack(
          context,
          'E-ticket for ${booking.reference} saved to Files',
          icon: AppIcons.download,
        ),
      ),
      _Action(
        icon: AppIcons.calendarAdd,
        label: 'Add to calendar',
        caption: booking.flights.length == 1
            ? '1 flight'
            : '${booking.flights.length} flights',
        onTap: () => showTripSnack(
          context,
          booking.flights.length == 1
              ? 'Your flight is in your calendar'
              : '${booking.flights.length} flights added to your calendar',
          icon: AppIcons.calendarAdd,
        ),
      ),
      share,
      _Action(
        icon: AppIcons.cancelBooking,
        label: 'Cancel',
        caption: switch (booking.fare) {
          FareFamily.flex => 'Full refund',
          FareFamily.classic => 'Small fee',
          FareFamily.lite => 'No refund',
        },
        danger: true,
        onTap: () => showCancelSheet(context, booking),
      ),
    ];
  }

  Widget? _bottomBar(BuildContext context) {
    if (!booking.isUpcoming) return null;
    final Flight next = booking.flights[booking.nextFlightIndex ?? 0];
    if (TripStore.canCheckIn(booking)) {
      return _ActionBar(
        title: 'Check-in is open',
        caption: 'Closes ${Fmt.dayMonthTime(booking.checkInClosesAt)}',
        actionLabel: 'Check in',
        actionIcon: AppIcons.checkIn,
        onAction: () => _checkIn(context),
      );
    }
    if (booking.status == BookingStatus.checkedIn) {
      final int passes = CheckInLedger.passesFor(booking).length;
      return _ActionBar(
        title: "You're checked in",
        caption:
            'Boarding ${Fmt.time(next.liveBoarding)} · Gate ${next.liveGate}',
        actionLabel: passes == 1 ? 'Boarding pass' : 'Passes',
        actionIcon: AppIcons.scanFrame,
        onAction: () => _passes(context),
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final bool upcoming = booking.isUpcoming;
    final int flights = booking.flights.length;

    return FeaturePage(
      title: 'Trip Details',
      trailing: CircleIconButton(
        icon: AppIcons.share,
        size: 44,
        iconSize: 18,
        onTap: () => _share(context),
      ),
      bottomBar: _bottomBar(context),
      children: [
        FadeInUp(
          child: PageGutter(
            child: _TripHeader(
              booking: booking,
              onCopy: () => _copyReference(context),
            ),
          ),
        ),
        const SizedBox(height: 14),
        FadeInUp(
          order: 1,
          child: PageGutter(child: _ActionGrid(actions: _actions(context))),
        ),
        const SizedBox(height: 28),
        FadeInUp(
          order: 2,
          child: PageGutter(
            child: SectionHeader(
              title: flights == 1 ? 'Your flight' : 'Your flights',
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (final (int i, Flight flight) in booking.flights.indexed) ...[
          FadeInUp(
            order: 3 + i,
            child: PageGutter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (flights > 1) ...[
                    SegmentHeader(
                      index: i,
                      flight: flight,
                      flown: hasLanded(flight),
                      label: booking.isReturn
                          ? (i == 0 ? 'Outbound' : 'Return')
                          : null,
                    ),
                    const SizedBox(height: 10),
                  ],
                  FlightSegmentCard(
                    booking: booking,
                    index: i,
                    onTrack: upcoming && !hasLanded(flight)
                        ? () => _track(context, i)
                        : null,
                  ),
                ],
              ),
            ),
          ),
          if (i != flights - 1)
            PageGutter(
              child: StayGap(landed: flight, next: booking.flights[i + 1]),
            ),
        ],
        const SizedBox(height: 28),
        FadeInUp(
          order: 3 + flights,
          child: PageGutter(
            child: SectionHeader(
              title: 'Travellers',
              actionLabel: upcoming ? 'Change seats' : null,
              plainAction: true,
              onAction: () => showSeatSheet(context, booking),
            ),
          ),
        ),
        const SizedBox(height: 12),
        FadeInUp(
          order: 4 + flights,
          child: PageGutter(
            child: TravellersCard(
              booking: booking,
              onSeat: upcoming
                  ? (f, t) =>
                        showSeatSheet(context, booking, flight: f, traveller: t)
                  : null,
            ),
          ),
        ),
        const SizedBox(height: 28),
        FadeInUp(
          order: 5 + flights,
          child: const PageGutter(
            child: SectionHeader(title: 'Extras & baggage'),
          ),
        ),
        const SizedBox(height: 12),
        FadeInUp(
          order: 6 + flights,
          child: PageGutter(
            child: ExtrasCard(
              booking: booking,
              onAddBaggage:
                  upcoming && booking.addedBaggage != BaggageOption.values.last
                  ? () => showBaggageSheet(context, booking)
                  : null,
            ),
          ),
        ),
        const SizedBox(height: 28),
        FadeInUp(
          order: 7 + flights,
          child: const PageGutter(child: SectionHeader(title: 'Payment')),
        ),
        const SizedBox(height: 12),
        FadeInUp(
          order: 8 + flights,
          child: PageGutter(child: PaymentCard(booking: booking)),
        ),
        const SizedBox(height: 18),
        PageGutter(
          child: Text(
            'Booked ${Fmt.fullDate(booking.bookedAt)} · ${booking.fare.label} '
            'fare · ${booking.fare.refund}',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ),
      ],
    );
  }
}

/// The trip at a glance, printed as the same boarding pass My Flights leads
/// with: where the booking stands and how long until it goes over it, the
/// pass for the flight that matters now, and the reference to read out under
/// it.
///
/// A trip that is history keeps its pass, faded, the way a used one sits in
/// a wallet.
class _TripHeader extends StatelessWidget {
  const _TripHeader({required this.booking, required this.onCopy});

  final Booking booking;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final int? next = booking.nextFlightIndex;
    final bool live = booking.isUpcoming && next != null;
    final TripPhase phase = booking.phase;
    final bool history =
        phase == TripPhase.completed || phase == TripPhase.cancelled;

    // The flight still to come, or — once flown or called off — the first.
    final int shown = live ? next : 0;

    final Widget pass = HeroBoardingPass(booking: booking, flightIndex: shown);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // A wrap rather than a row: at the largest text the countdown drops
        // under the tag instead of being cut short beside it.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 10,
          children: [
            TripStatusTag(phase: phase),
            if (live)
              LiveCountdown(
                target: booking.flights[next].departureOnClock,
                onDark: false,
              ),
          ],
        ),
        const SizedBox(height: 12),
        // The tag above says which; the pass just reads as used.
        if (history) ColorFiltered(colorFilter: _faded, child: pass) else pass,
        if (booking.isMultiCity) ...[
          const SizedBox(height: 14),
          _TripProgress(booking: booking),
        ],
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: PressEffect(
                onTap: onCopy,
                scale: 0.97,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'BOOKING REFERENCE',
                      maxLines: 1,
                      style: PassType.overline,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            booking.reference,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          width: 28,
                          height: 28,
                          decoration: const BoxDecoration(
                            color: AppColors.primarySoft,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            AppIcons.copyText,
                            size: 13,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  booking.travellersLabel.toUpperCase(),
                  maxLines: 1,
                  style: PassType.overline,
                ),
                const SizedBox(height: 4),
                // Level with the reference beside it, copy button and all.
                SizedBox(
                  height: 28,
                  child: Center(
                    child: Text(
                      booking.cabin.label,
                      maxLines: 1,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  /// Most of the colour out, so a pass that is history reads as one.
  static const ColorFilter _faded = ColorFilter.matrix([
    0.45, 0.45, 0.10, 0, 30, //
    0.40, 0.50, 0.10, 0, 30, //
    0.40, 0.45, 0.15, 0, 34, //
    0, 0, 0, 1, 0,
  ]);
}

/// How far round a multi-city trip has got: a bar per flight, filled once it
/// has landed, and the next hop named under them.
class _TripProgress extends StatelessWidget {
  const _TripProgress({required this.booking});

  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final int flown = booking.flightsFlown;
    final int total = booking.flights.length;
    final int? next = booking.nextFlightIndex;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (int i = 0; i < total; i++) ...[
              if (i > 0) const SizedBox(width: 5),
              Expanded(
                child: Container(
                  height: 5,
                  decoration: BoxDecoration(
                    color: i < flown
                        ? AppColors.primary
                        : i == next && booking.isUpcoming
                        ? AppColors.primary.withValues(alpha: 0.3)
                        : AppColors.lineOnCanvas,
                    borderRadius: BorderRadius.circular(100),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        Text(
          next == null || !booking.isUpcoming
              ? '$total flights'
              : '$flown of $total flights flown · next '
                    '${booking.flights[next].route}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: AppColors.inkMuted,
          ),
        ),
      ],
    );
  }
}

@immutable
class _Action {
  const _Action({
    required this.icon,
    required this.label,
    required this.caption,
    required this.onTap,
    this.enabled = true,
    this.lit = false,
    this.danger = false,
  });

  final IconData icon;
  final String label;

  /// "Opens 11 Sep, 3:20 PM" — when it is not available, says when it will
  /// be; otherwise a short note on what it does.
  final String caption;
  final VoidCallback onTap;

  /// Not available yet. The tile stays — muted — and a tap says why.
  final bool enabled;

  /// The move to make now: its well goes solid brand blue.
  final bool lit;

  final bool danger;
}

/// Every move the booking allows, three to a row.
class _ActionGrid extends StatelessWidget {
  const _ActionGrid({required this.actions});

  final List<_Action> actions;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      padding: const EdgeInsets.fromLTRB(6, 8, 6, 8),
      child: Column(
        children: [
          for (int row = 0; row < actions.length; row += 3)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (int i = row; i < row + 3; i++)
                    Expanded(
                      child: i < actions.length
                          ? _ActionTile(action: actions[i])
                          : const SizedBox.shrink(),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({required this.action});

  final _Action action;

  @override
  Widget build(BuildContext context) {
    final (Color well, Color glyph) = action.lit
        ? (AppColors.primary, Colors.white)
        : action.danger
        ? (AppColors.danger.withValues(alpha: 0.1), AppColors.danger)
        : (AppColors.primarySoft, AppColors.primary);

    return PressEffect(
      onTap: action.onTap,
      scale: 0.94,
      child: Opacity(
        opacity: action.enabled ? 1 : 0.5,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconTile(
                icon: action.icon,
                size: 44,
                iconSize: 19,
                background: action.enabled ? well : AppColors.surfaceAlt,
                foreground: action.enabled ? glyph : AppColors.inkMuted,
              ),
              const SizedBox(height: 8),
              // Two lines rather than an ellipsis: "Boarding passes" has to
              // read whole at the largest text on the narrowest phone.
              Text(
                action.label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.15,
                  color: action.danger ? AppColors.danger : AppColors.ink,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                action.caption,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  height: 1.3,
                  fontWeight: FontWeight.w600,
                  color: action.lit ? AppColors.primary : AppColors.inkFaint,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The bar pinned to the foot while there is something to do right now —
/// check in, or show the pass. The checkout bar's frame, with a status line
/// where the checkout bar puts a price.
class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.title,
    required this.caption,
    required this.actionLabel,
    required this.actionIcon,
    required this.onAction,
  });

  final String title;
  final String caption;
  final String actionLabel;
  final IconData actionIcon;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final double bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    return Container(
      padding: EdgeInsets.fromLTRB(20, 14, 20, 14 + bottomInset),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: AppColors.cardBorder,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  caption,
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
          const SizedBox(width: 12),
          PrimaryButton(label: actionLabel, icon: actionIcon, onTap: onAction),
        ],
      ),
    );
  }
}

/// A reference that is not on the account — opened from a stale link.
class _Missing extends StatelessWidget {
  const _Missing({required this.reference});

  final String reference;

  @override
  Widget build(BuildContext context) {
    return FeaturePage(
      title: 'Trip Details',
      children: [
        PageGutter(
          child: SectionCard(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
            child: Column(
              children: [
                const IconTile(
                  icon: AppIcons.ticketCancelled,
                  size: 64,
                  iconSize: 28,
                  background: AppColors.primarySoft,
                  foreground: AppColors.primary,
                ),
                const SizedBox(height: 14),
                Text(
                  'Booking not found',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  'We could not find $reference on your account.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
