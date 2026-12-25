import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:lottie/lottie.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/dashed_line.dart';
import '../../core/widgets/fade_in_up.dart';
import '../../core/widgets/icon_tile.dart';
import '../../core/widgets/primary_button.dart';
import '../../core/widgets/ticket_card.dart';
import '../../data/mock_data.dart';

/// Where every booking that is not a flight seat lands — a stay, a car, a
/// transfer, a visa appointment, a multi-city trip.
///
/// The receipt is cut as a tear-off ticket, the same shape the flights are
/// listed in, so a hotel confirmation reads as belonging to the same trip as
/// the boarding pass. The reference sits on the stub, under the perforation,
/// because it is the one thing anybody will ask for.
///
/// It is the end of a flow, so the way out is home rather than back into the
/// checkout that has already been paid.
class BookingConfirmedScreen extends StatelessWidget {
  const BookingConfirmedScreen({
    super.key,
    required this.title,
    required this.icon,
    required this.headline,
    required this.subline,
    required this.details,
    required this.reference,
    required this.total,
    this.message,
    this.totalLabel = 'Total paid',
  });

  /// "Stay confirmed"
  final String title;

  /// Under the title. Defaults to where the confirmation was emailed.
  final String? message;

  final IconData icon;

  /// "The Langham, Jakarta"
  final String headline;

  /// "Deluxe King · 2 nights"
  final String subline;

  /// Label and value pairs, laid two to a row.
  final List<(String, String)> details;

  /// "HT-7X4K2Q"
  final String reference;

  /// Already formatted — "$296.00", or "Billed to company".
  final String total;
  final String totalLabel;

  static const String successAsset = 'assets/flight/images/success.json';

  /// Height of the stub under the perforation, and so where the notches are
  /// punched.
  static const double _stubHeight = 74;

  void _done(BuildContext context) =>
      Navigator.of(context).popUntil((route) => route.isFirst);

  @override
  Widget build(BuildContext context) {
    final double bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _done(context);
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
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                      children: [
                        Center(
                          child: SizedBox.square(
                            dimension: 128,
                            child: Lottie.asset(
                              successAsset,
                              repeat: false,
                              fit: BoxFit.contain,
                              errorBuilder: (_, _, _) =>
                                  const SizedBox.shrink(),
                            ),
                          ),
                        ),
                        FadeInUp(
                          child: Text(
                            title,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                        ),
                        const SizedBox(height: 8),
                        FadeInUp(
                          order: 1,
                          child: Text(
                            message ??
                                'We have emailed the details to '
                                    '${MockData.userEmail}',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ),
                        const SizedBox(height: 26),
                        FadeInUp(order: 2, child: _Receipt(screen: this)),
                      ],
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(20, 4, 20, 18 + bottomInset),
                    child: PrimaryButton(
                      label: 'Back to Home',
                      expand: true,
                      onTap: () => _done(context),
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
  const _Receipt({required this.screen});

  final BookingConfirmedScreen screen;

  @override
  Widget build(BuildContext context) {
    final List<(String, String)> details = screen.details;

    return TicketCard(
      notchFromBottom: BookingConfirmedScreen._stubHeight,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconTile(
                  icon: screen.icon,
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
                      Text(
                        screen.headline,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.25,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        screen.subline,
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
            const SizedBox(height: 18),
            for (int i = 0; i < details.length; i += 2) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _Detail(entry: details[i])),
                  const SizedBox(width: 12),
                  Expanded(
                    child: i + 1 < details.length
                        ? _Detail(entry: details[i + 1])
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
              const SizedBox(height: 14),
            ],
            const SizedBox(height: 4),
            // The stub. Its height is what the notches are punched at, so the
            // dashed rule has to be the first thing in it.
            SizedBox(
              height: BookingConfirmedScreen._stubHeight,
              child: Column(
                children: [
                  const DashedLine(dashLength: 4, gapLength: 5),
                  Expanded(
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                'Booking reference',
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                              const SizedBox(height: 3),
                              Text(
                                screen.reference,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.6,
                                  color: AppColors.ink,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        // The reference is what gets read out over the phone,
                        // so on a narrow screen it is the total that gives
                        // way — scaled down rather than cut off.
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                screen.totalLabel,
                                maxLines: 1,
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                              const SizedBox(height: 3),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerRight,
                                child: Text(
                                  screen.total,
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

class _Detail extends StatelessWidget {
  const _Detail({required this.entry});

  final (String, String) entry;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(entry.$1, style: Theme.of(context).textTheme.labelSmall),
        const SizedBox(height: 3),
        Text(
          entry.$2,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.15,
            color: AppColors.ink,
          ),
        ),
      ],
    );
  }
}
