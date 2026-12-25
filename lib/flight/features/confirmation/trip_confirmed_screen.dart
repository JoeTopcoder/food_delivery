import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:lottie/lottie.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/dashed_line.dart';
import '../../core/widgets/fade_in_up.dart';
import '../../core/widgets/icon_tile.dart';
import '../../core/widgets/press_effect.dart';
import '../../core/widgets/primary_button.dart';
import '../../core/widgets/ticket_card.dart';
import '../../data/account_store.dart';
import '../../models/models.dart';
import '../booking/widgets/route_title.dart';
import '../trips/trip_detail_screen.dart';
import 'booking_confirmed_screen.dart';

/// Where a paid flight booking lands: the tick playing once, where the
/// traveller is off to, and the whole booking cut as one tear-off ticket —
/// every flight with the party's seats on it, and the reference on the stub
/// under the perforation, because it is the one thing anybody will ask for.
///
/// Under the ticket, the two things people do next with a booking — put it in
/// the calendar, send it to someone. The way on is the trip itself, or home;
/// never back into a checkout that has already been paid.
class TripConfirmedScreen extends StatelessWidget {
  const TripConfirmedScreen({super.key, required this.booking, this.email});

  final Booking booking;

  /// Where the e-tickets went — the contact given on the passenger step.
  final String? email;

  /// The confirmation, dissolving up through the payment glass the way the
  /// results come up through the search's.
  static Route<void> route({required Booking booking, String? email}) =>
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 460),
        reverseTransitionDuration: const Duration(milliseconds: 260),
        pageBuilder: (_, _, _) =>
            TripConfirmedScreen(booking: booking, email: email),
        transitionsBuilder: (context, animation, _, child) {
          final Animation<double> eased = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeIn,
          );
          return FadeTransition(
            opacity: eased,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.035),
                end: Offset.zero,
              ).animate(eased),
              child: child,
            ),
          );
        },
      );

  /// Height of the stub under the perforation.
  static const double _stubHeight = 74;

  void _home(BuildContext context) =>
      Navigator.of(context).popUntil((route) => route.isFirst);

  void _viewTrip(BuildContext context) {
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => TripDetailScreen(reference: booking.reference),
      ),
      (route) => route.isFirst,
    );
  }

  void _snack(BuildContext context, String message) {
    HapticFeedback.selectionClick();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.ink,
          margin: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          content: Text(message, style: const TextStyle(color: Colors.white)),
        ),
      );
  }

  /// "You’re off to Singapore" — or, for a tour, simply that it is booked.
  String get _headline {
    if (booking.flights.length > 2 ||
        (booking.flights.length == 2 && !booking.isReturn)) {
      return 'Your trip is booked';
    }
    return 'You’re off to ${booking.firstFlight.to.city}';
  }

  @override
  Widget build(BuildContext context) {
    final double bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final TextTheme text = Theme.of(context).textTheme;
    final int flights = booking.flights.length;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _home(context);
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: Scaffold(
          backgroundColor: AppColors.canvas,
          body: AppBackground(
            child: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  Expanded(
                    child: ListView(
                      physics: const BouncingScrollPhysics(
                        parent: AlwaysScrollableScrollPhysics(),
                      ),
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                      children: [
                        Center(
                          child: SizedBox.square(
                            dimension: 112,
                            child: Lottie.asset(
                              BookingConfirmedScreen.successAsset,
                              repeat: false,
                              fit: BoxFit.contain,
                              errorBuilder: (_, _, _) =>
                                  const SizedBox.shrink(),
                            ),
                          ),
                        ),
                        FadeInUp(
                          child: Text(
                            'Booking confirmed',
                            textAlign: TextAlign.center,
                            style: text.labelSmall?.copyWith(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        FadeInUp(
                          order: 1,
                          child: Text(
                            _headline,
                            textAlign: TextAlign.center,
                            style: text.headlineMedium,
                          ),
                        ),
                        const SizedBox(height: 8),
                        FadeInUp(
                          order: 2,
                          child: Text(
                            'E-tickets for everyone are on their way to '
                            '${email == null || email!.isEmpty ? AccountStore.instance.profile.email : email}',
                            textAlign: TextAlign.center,
                            style: text.bodyMedium,
                          ),
                        ),
                        const SizedBox(height: 22),
                        FadeInUp(
                          order: 3,
                          child: _Receipt(
                            booking: booking,
                            onCopy: () {
                              Clipboard.setData(
                                ClipboardData(text: booking.reference),
                              );
                              _snack(context, 'Reference copied');
                            },
                          ),
                        ),
                        const SizedBox(height: 12),
                        FadeInUp(
                          order: 4,
                          child: Row(
                            children: [
                              Expanded(
                                child: _QuickAction(
                                  icon: AppIcons.calendarAdd,
                                  label: 'Add to calendar',
                                  onTap: () => _snack(
                                    context,
                                    '$flights ${flights == 1 ? 'flight' : 'flights'}'
                                    ' added to your calendar',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _QuickAction(
                                  icon: AppIcons.share,
                                  label: 'Share',
                                  onTap: () => _snack(
                                    context,
                                    'Trip ${booking.reference} ready to share',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(20, 4, 20, 8 + bottomInset),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        PrimaryButton(
                          label: 'View trip',
                          icon: AppIcons.ticket,
                          expand: true,
                          onTap: () => _viewTrip(context),
                        ),
                        PressEffect(
                          onTap: () => _home(context),
                          scale: 0.95,
                          child: const Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 13,
                            ),
                            child: Text(
                              'Back to Home',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.15,
                                color: AppColors.primary,
                              ),
                            ),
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
    );
  }
}

class _Receipt extends StatelessWidget {
  const _Receipt({required this.booking, required this.onCopy});

  final Booking booking;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final int n = booking.travellers.length;
    final String trip = booking.flights.length == 1
        ? 'One way'
        : booking.isReturn
        ? 'Round trip'
        : 'Multi-city';

    return TicketCard(
      notchFromBottom: TripConfirmedScreen._stubHeight,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const IconTile(
                  icon: AppIcons.plane,
                  size: 46,
                  iconSize: 21,
                  background: AppColors.primarySoft,
                  foreground: AppColors.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      RouteTitle(
                        flights: booking.flights,
                        isReturn: booking.isReturn,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.3,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$trip · ${booking.cabin.label} ${booking.fareName}'
                        ' · $n ${n == 1 ? 'traveller' : 'travellers'}',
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
            const SizedBox(height: 16),
            for (final (i, flight) in booking.flights.indexed) ...[
              _FlightLine(
                index: i,
                flight: flight,
                seats: [for (final String seat in booking.seats[i]) seat],
              ),
              const SizedBox(height: 12),
            ],
            Container(height: 1, color: AppColors.line),
            const SizedBox(height: 12),
            Text(
              n == 1 ? 'Traveller' : 'Travellers',
              style: Theme.of(context).textTheme.labelSmall,
            ),
            const SizedBox(height: 4),
            for (final Traveller t in booking.travellers)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  t.fullName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.15,
                    color: AppColors.ink,
                  ),
                ),
              ),
            const SizedBox(height: 16),
            // The stub. Its height is what the notches are punched at, so
            // the dashed rule has to be the first thing in it.
            SizedBox(
              height: TripConfirmedScreen._stubHeight,
              child: Column(
                children: [
                  const DashedLine(dashLength: 4, gapLength: 5),
                  Expanded(
                    child: Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: PressEffect(
                            onTap: onCopy,
                            scale: 0.97,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  'Booking reference',
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                                const SizedBox(height: 3),
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        booking.reference,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.6,
                                          color: AppColors.ink,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    const Icon(
                                      AppIcons.copyText,
                                      size: 15,
                                      color: AppColors.primary,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        // The reference is what gets read out over the
                        // phone, so on a narrow screen the total gives way.
                        Expanded(
                          flex: 2,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                'Total paid',
                                maxLines: 1,
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                              const SizedBox(height: 3),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: Text(
                                  Fmt.money(booking.total),
                                  maxLines: 1,
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.3,
                                    color: AppColors.primary,
                                  ),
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
          ],
        ),
      ),
    );
  }
}

/// ① GA 402 · Fri, 4 Sep — DPS 7:25 AM → CGK 8:55 AM — and the party's seats.
class _FlightLine extends StatelessWidget {
  const _FlightLine({
    required this.index,
    required this.flight,
    required this.seats,
  });

  final int index;
  final Flight flight;
  final List<String> seats;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: AppColors.primary,
            shape: BoxShape.circle,
          ),
          child: Text(
            '${index + 1}',
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${flight.code} · ${Fmt.weekday(flight.departure)}, '
                '${Fmt.dayMonth(flight.departure)}',
                maxLines: 1,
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
                '${flight.from.code} ${Fmt.time(flight.departure)} → '
                '${flight.to.code} ${Fmt.time(flight.arrival)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppColors.inkMuted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Text(
            seats.join(' · '),
            maxLines: 1,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.1,
              color: AppColors.primary,
            ),
          ),
        ),
      ],
    );
  }
}

/// A white tile with its glyph over its label — two side by side.
class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: onTap,
      scale: 0.96,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: AppColors.cardBorder,
        ),
        child: Column(
          children: [
            Icon(icon, size: 20, color: AppColors.primary),
            const SizedBox(height: 7),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.1,
                color: AppColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
