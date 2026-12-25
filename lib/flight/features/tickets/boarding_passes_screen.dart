import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/widgets/circle_icon_button.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/primary_button.dart';
import '../../data/trip_store.dart';
import '../../models/models.dart';
import '../trips/trip_rules.dart';
import '../trips/widgets/trip_ui.dart';
import 'widgets/boarding_pass.dart';

/// Every boarding pass on a checked-in booking — one per traveller per
/// flight — swiped through on the night surface the single pass uses.
///
/// The next pass peeks in at the edge, so it is plain there is more than one
/// without anybody having to read the dots; the dots and the line under them
/// say whose pass is up and how far through the stack it is. A family at a
/// gate hands one phone along the queue, so that line names the traveller in
/// full.
///
/// [TicketDetailScreen] stays the frame for a single pass on its own.
class BoardingPassesScreen extends StatefulWidget {
  const BoardingPassesScreen({
    super.key,
    required this.reference,
    this.initialPage = 0,
  });

  /// The booking's PNR — read live from [TripStore].
  final String reference;

  final int initialPage;

  @override
  State<BoardingPassesScreen> createState() => _BoardingPassesScreenState();
}

class _BoardingPassesScreenState extends State<BoardingPassesScreen> {
  late final PageController _pages = PageController(
    initialPage: widget.initialPage,
    viewportFraction: 0.9,
  );
  late int _page = widget.initialPage;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  /// The passes to show: everyone checked in, flight by flight. A booking not
  /// checked in at all shows everyone's, so the screen is never empty.
  List<(int, int)> _passesFor(Booking booking) {
    final List<(int, int)> checked = CheckInLedger.passesFor(booking);
    if (checked.isNotEmpty) return checked;
    return [
      for (int f = 0; f < booking.flights.length; f++)
        for (int t = 0; t < booking.travellers.length; t++) (f, t),
    ];
  }

  void _goTo(int page) => _pages.animateToPage(
    page,
    duration: const Duration(milliseconds: 320),
    curve: Curves.easeOutCubic,
  );

  @override
  Widget build(BuildContext context) {
    final double bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: AppColors.night,
        body: ListenableBuilder(
          listenable: TripStore.instance,
          builder: (context, _) {
            final Booking? booking = TripStore.instance.byReference(
              widget.reference,
            );
            final List<(int, int)> passes = booking == null
                ? const []
                : _passesFor(booking);
            final int page = _page.clamp(
              0,
              passes.isEmpty ? 0 : passes.length - 1,
            );

            return SafeArea(
              bottom: false,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 6),
                    child: PageHeader(
                      title: passes.length == 1
                          ? 'Boarding Pass'
                          : 'Boarding Passes',
                      onDark: true,
                      trailing: CircleIconButton(
                        icon: AppIcons.share,
                        size: 44,
                        iconSize: 18,
                        dark: true,
                        onTap: () => showTripSnack(
                          context,
                          'Share link for ${widget.reference} copied',
                          icon: AppIcons.share,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: booking == null
                        ? const SizedBox.shrink()
                        : PageView.builder(
                            controller: _pages,
                            itemCount: passes.length,
                            onPageChanged: (i) {
                              HapticFeedback.selectionClick();
                              setState(() => _page = i);
                            },
                            itemBuilder: (context, i) {
                              final (int f, int t) = passes[i];
                              return _PassPage(
                                booking: booking,
                                flight: f,
                                ticket: booking.ticketFor(f, t),
                              );
                            },
                          ),
                  ),
                  if (booking != null && passes.length > 1)
                    _Pager(
                      count: passes.length,
                      page: page,
                      caption:
                          '${booking.travellers[passes[page].$2].fullName}'
                          ' · ${booking.flights[passes[page].$1].route}',
                      onDot: _goTo,
                    ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(20, 12, 20, 16 + bottomInset),
                    child: Row(
                      children: [
                        Expanded(
                          child: PrimaryButton(
                            label: 'Add to Wallet',
                            icon: AppIcons.walletAdd,
                            expand: true,
                            onTap: () => showTripSnack(
                              context,
                              passes.length == 1
                                  ? 'Boarding pass added to your wallet'
                                  : '${passes.length} boarding passes added '
                                        'to your wallet',
                              icon: AppIcons.walletAdd,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        CircleIconButton(
                          icon: AppIcons.download,
                          size: 54,
                          dark: true,
                          onTap: () => showTripSnack(
                            context,
                            'Boarding pass saved as PDF',
                            icon: AppIcons.download,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// One pass, with the flight it is for set over it — the date small, the
/// cities large — so a swipe changes the heading along with the card.
class _PassPage extends StatelessWidget {
  const _PassPage({
    required this.booking,
    required this.flight,
    required this.ticket,
  });

  final Booking booking;
  final int flight;
  final Ticket ticket;

  @override
  Widget build(BuildContext context) {
    final Flight f = ticket.flight;

    return ListView(
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      padding: const EdgeInsets.fromLTRB(6, 14, 6, 16),
      children: [
        Text(
          booking.flights.length == 1
              ? dayLabel(f.departure)
              : 'Flight ${flight + 1} of ${booking.flights.length} · '
                    '${dayLabel(f.departure)}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: Colors.white.withValues(alpha: 0.45),
          ),
        ),
        const SizedBox(height: 5),
        Text(
          f.cityRoute,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 25,
            height: 1.15,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.45,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 18),
        BoardingPass(
          ticket: ticket,
          boardingGroup: BoardingPass.groupFor(ticket),
          sequence: BoardingPass.sequenceFor(ticket),
        ),
      ],
    );
  }
}

/// The dots, and whose pass is showing.
class _Pager extends StatelessWidget {
  const _Pager({
    required this.count,
    required this.page,
    required this.caption,
    required this.onDot,
  });

  final int count;
  final int page;
  final String caption;
  final ValueChanged<int> onDot;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (int i = 0; i < count; i++)
                GestureDetector(
                  onTap: () => onDot(i),
                  behavior: HitTestBehavior.opaque,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 3,
                      vertical: 6,
                    ),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOut,
                      width: i == page ? 20 : 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: i == page
                            ? AppColors.primaryOnDark
                            : AppColors.nightLine,
                        borderRadius: BorderRadius.circular(100),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '$caption · ${page + 1} of $count',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.white.withValues(alpha: 0.6),
            ),
          ),
        ],
      ),
    );
  }
}
