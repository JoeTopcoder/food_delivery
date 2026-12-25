import 'package:material_ui/material_ui.dart';
import 'package:lottie/lottie.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/frosted_loader.dart';
import '../../data/trip_store.dart';
import '../../models/models.dart';
import '../confirmation/trip_confirmed_screen.dart';
import 'booking_draft.dart';

/// The hold between tapping Pay and the booking being confirmed: the aircraft
/// loader over a frosted copy of the review, the same glass the search runs
/// behind.
///
/// It is a transparent route rather than an overlay inside the page, so the
/// glass covers the pay bar too and nothing under it can be tapped twice.
/// Back does nothing while it holds — a payment half-sent is the one thing a
/// back gesture must never be able to cause.
///
/// When it lands it files the booking and replaces the whole flow with the
/// confirmation, so back from there goes home rather than into a checkout
/// that has already been paid.
class PaymentProcessingRoute extends PageRouteBuilder<void> {
  PaymentProcessingRoute({required BookingDraft draft})
    : super(
        opaque: false,
        barrierDismissible: false,
        transitionDuration: const Duration(milliseconds: 240),
        reverseTransitionDuration: const Duration(milliseconds: 160),
        pageBuilder: (context, animation, _) => FadeTransition(
          opacity: animation,
          child: _Processing(draft: draft),
        ),
      );
}

class _Processing extends StatelessWidget {
  const _Processing({required this.draft});

  final BookingDraft draft;

  static const String asset =
      'assets/flight/images/Flight loader Lottie JSON animation.json';

  /// Every fill in the composition ships flat black; one wildcard brings the
  /// lot to the brand blue, as on the sign-in hold.
  static final LottieDelegates delegates = LottieDelegates(
    values: [
      ValueDelegate.color(const ['**'], value: AppColors.primary),
    ],
  );

  void _complete(BuildContext context) {
    final TripStore trips = TripStore.instance;
    final Booking booking = draft.toBooking(
      reference: draft.referenceFor(salt: trips.bookings.length),
    );
    // Filed before the confirmation shows, so My Flights already holds it.
    trips.add(booking);

    Navigator.of(context).pushAndRemoveUntil(
      TripConfirmedScreen.route(booking: booking, email: draft.contactEmail),
      (route) => route.isFirst,
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: FrostedLoader(
        asset: asset,
        title: 'Confirming your booking',
        subtitle:
            '${draft.payment?.label ?? 'Card'} · ${Fmt.money(draft.total)}',
        delegates: delegates,
        onDone: () => _complete(context),
      ),
    );
  }
}
