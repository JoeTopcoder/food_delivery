import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/utils/formatters.dart';
import '../../core/widgets/checkout_bar.dart';
import '../../core/widgets/fade_in_up.dart';
import '../../core/widgets/feature_page.dart';
import '../../models/models.dart';
import 'booking_draft.dart';
import 'passengers_screen.dart';
import 'widgets/booking_step_page.dart';
import 'widgets/fare_picker.dart';

/// Step one: how much of the trip the traveller wants to buy back.
///
/// Three compact tiles pick the fare — name, price per traveller, and the
/// one thing each step up adds — and a single card under them spells out
/// the chosen one: a tick for what it includes, a cross for what it leaves
/// out. The card keeps its lines in place, so changing fare changes only
/// the specifics that differ, which is the comparison people are making.
///
/// The tiles are per traveller and before taxes; the bar at the foot is the
/// whole trip with taxes in, and its caption says how much of it is tax, so
/// the gap between the two numbers is never a mystery.
///
/// It opens on Classic, the fare most people land on, so the happy path is a
/// single tap on Continue.
class FareScreen extends StatefulWidget {
  const FareScreen({super.key, required this.draft});

  final BookingDraft draft;

  @override
  State<FareScreen> createState() => _FareScreenState();
}

class _FareScreenState extends State<FareScreen> {
  late FareFamily _fare = widget.draft.fare;

  BookingDraft get _draft => widget.draft.copyWith(fare: _fare);

  void _choose(FareFamily fare) {
    if (fare == _fare) return;
    HapticFeedback.selectionClick();
    setState(() => _fare = fare);
  }

  void _continue() {
    Navigator.of(context).push(
      BookingStep.passengers.route((_) => PassengersScreen(draft: _draft)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final BookingDraft draft = _draft;

    return BookingStepPage(
      title: 'Choose Fare',
      step: BookingStep.fare,
      bottomBar: CheckoutBar(
        title: Fmt.money(draft.fares + draft.taxes),
        caption:
            '${draft.travellersLabel} · '
            'incl. ${Fmt.money(draft.taxes, decimals: false)} taxes',
        actionLabel: 'Continue',
        onAction: _continue,
      ),
      children: [
        FadeInUp(
          child: PageGutter(
            child: PageIntro(
              overline: '${draft.routeLabel} · ${draft.dateLabel}',
              title: 'Choose your fare',
              subtitle:
                  '${draft.cabin.label} · per traveller, '
                  '${draft.tripLabel.toLowerCase()}',
            ),
          ),
        ),
        const SizedBox(height: 18),
        FadeInUp(
          order: 1,
          child: PageGutter(
            child: FareTiles(
              cabin: draft.cabin,
              selected: _fare,
              priceOf: draft.farePerTravellerFor,
              onChanged: _choose,
            ),
          ),
        ),
        const SizedBox(height: 12),
        FadeInUp(
          order: 2,
          child: PageGutter(
            child: FareDetailCard(family: _fare, cabin: draft.cabin),
          ),
        ),
        const SizedBox(height: 14),
        FadeInUp(
          order: 3,
          child: PageGutter(
            child: Text(
              'Fares are per traveller, before taxes and airport fees. '
              'Seats we assign for you are always free.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ),
        ),
      ],
    );
  }
}
