import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/brand_tab_page.dart';
import '../../core/widgets/fade_in_up.dart';
import '../../data/flight_bookings_service.dart';
import 'flight_ticket_screen.dart';
import 'widgets/boarding_pass_card.dart';

/// Which list of bookings the tab is showing.
enum TripList {
  upcoming('Upcoming'),
  past('Past'),
  cancelled('Cancelled');

  const TripList(this.label);
  final String label;
}

/// The Trips tab: every flight the customer has actually booked, read live from
/// the `flight_bookings` table (a row per Duffel order). No mock data.
class MyFlightsScreen extends StatefulWidget {
  const MyFlightsScreen({super.key});

  static const String barTitle = 'My Flights';

  /// The shared bar's action. Nothing to do here now (bookings refresh on open),
  /// so the bar carries no action button.
  static Widget barAction(BuildContext context) => const SizedBox.shrink();

  @override
  State<MyFlightsScreen> createState() => _MyFlightsScreenState();
}

class _MyFlightsScreenState extends State<MyFlightsScreen> {
  final FlightBookingsService _service = FlightBookingsService();
  TripList _list = TripList.upcoming;
  late Stream<List<FlightBooking>> _stream;

  @override
  void initState() {
    super.initState();
    // Live: a cancellation (or a new booking) updates the lists in real time.
    _stream = _service.myBookingsStream();
    // Catch bookings cancelled outside the app (Duffel dashboard / airline):
    // flip their saved status to cancelled; Realtime then updates the lists.
    unawaited(_service.reconcileCancellations());
  }

  void _resubscribe() =>
      setState(() => _stream = _service.myBookingsStream());

  @override
  Widget build(BuildContext context) {
    final signedIn = Supabase.instance.client.auth.currentUser != null;

    return BrandTabPage(
      title: MyFlightsScreen.barTitle,
      action: MyFlightsScreen.barAction(context),
      children: [
        if (!signedIn)
          const FadeInUp(order: 1, child: _Message(
            icon: Icons.lock_outline_rounded,
            title: 'Sign in to see your flights',
            body: 'Your booked flights appear here once you sign in.',
          ))
        else
          StreamBuilder<List<FlightBooking>>(
            stream: _stream,
            builder: (context, snap) {
              if (!snap.hasData && !snap.hasError) {
                return const Padding(
                  padding: EdgeInsets.only(top: 60),
                  child: Center(child: CircularProgressIndicator(color: AppColors.primary)),
                );
              }
              if (snap.hasError) {
                return _Message(
                  icon: Icons.error_outline_rounded,
                  title: 'Could not load your flights',
                  body: '${snap.error}',
                  onRetry: _resubscribe,
                );
              }
              final all = snap.data ?? [];
              if (all.isEmpty) {
                return const _Message(
                  icon: Icons.flight_takeoff_rounded,
                  title: 'No flights yet',
                  body: 'Search and book a flight — it will show up here.',
                );
              }
              final byList = {
                TripList.upcoming: all.where((b) => b.isUpcoming).toList()
                  ..sort(_bySoonest),
                TripList.past: all.where((b) => b.isPast).toList(),
                TripList.cancelled: all.where((b) => b.isCancelled).toList(),
              };
              final shown = byList[_list]!;
              final FlightBooking? next =
                  byList[TripList.upcoming]!.isEmpty
                      ? null
                      : byList[TripList.upcoming]!.first;
              return Column(
                children: [
                  // The next flight, printed as the boarding pass.
                  if (next != null) ...[
                    _NextTripHeader(booking: next),
                    const SizedBox(height: 10),
                    BoardingPassCard(
                      booking: next,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => FlightTicketScreen(booking: next),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                  _Tabs(
                    value: _list,
                    counts: {for (final e in byList.entries) e.key: e.value.length},
                    onChanged: (l) => setState(() => _list = l),
                  ),
                  const SizedBox(height: 16),
                  if (shown.isEmpty)
                    _Message(
                      icon: Icons.luggage_rounded,
                      title: 'Nothing ${_list.label.toLowerCase()}',
                      body: 'You have no ${_list.label.toLowerCase()} flights.',
                    )
                  else
                    for (final b in shown) ...[
                      _BookingCard(booking: b),
                      const SizedBox(height: 12),
                    ],
                ],
              );
            },
          ),
      ],
    );
  }
}

class _Tabs extends StatelessWidget {
  const _Tabs({required this.value, required this.counts, required this.onChanged});
  final TripList value;
  final Map<TripList, int> counts;
  final ValueChanged<TripList> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final t in TripList.values) ...[
          Expanded(
            child: GestureDetector(
              onTap: () => onChanged(t),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: t == value ? AppColors.primary : AppColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.lineOnCanvas),
                ),
                alignment: Alignment.center,
                child: Text(
                  '${t.label} (${counts[t] ?? 0})',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: t == value ? Colors.white : AppColors.ink,
                  ),
                ),
              ),
            ),
          ),
          if (t != TripList.values.last) const SizedBox(width: 8),
        ],
      ],
    );
  }
}

class _BookingCard extends StatelessWidget {
  const _BookingCard({required this.booking});
  final FlightBooking booking;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => FlightTicketScreen(booking: booking),
        ),
      ),
      child: Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text(booking.carrier ?? 'Flight',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.ink)),
            ),
            if (booking.displayAmount != null)
              Text('${booking.totalCurrency ?? ''} ${booking.displayAmount}',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.primary)),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Text(booking.origin ?? '—',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.ink)),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: Icon(Icons.flight_rounded, size: 18, color: AppColors.primary),
            ),
            Text(booking.destination ?? '—',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.ink)),
            const Spacer(),
            if (booking.departingAt != null)
              Text(_date(booking.departingAt!),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.inkMuted)),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            const Text('Ref ', style: TextStyle(fontSize: 12, color: AppColors.inkMuted)),
            Text(booking.bookingReference ?? booking.duffelOrderId,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.primary, letterSpacing: 1)),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: (booking.isCancelled ? Colors.red : Colors.green).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(booking.status,
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: booking.isCancelled ? Colors.red.shade700 : Colors.green.shade700)),
            ),
          ]),
          const SizedBox(height: 12),
          // Explicit, visible affordance — the whole card is tappable, but a
          // button makes it obvious there's a ticket / details view behind it.
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.confirmation_number_outlined,
                    size: 16, color: AppColors.primary),
                SizedBox(width: 6),
                Text('View details',
                    style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary)),
                SizedBox(width: 4),
                Icon(Icons.chevron_right_rounded,
                    size: 18, color: AppColors.primary),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }

  static String _date(DateTime d) {
    const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.title, required this.body, this.onRetry});
  final IconData icon;
  final String title;
  final String body;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 48),
      child: Column(
        children: [
          Icon(icon, size: 56, color: AppColors.primary.withValues(alpha: 0.6)),
          const SizedBox(height: 14),
          Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.ink)),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Text(body, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: AppColors.inkMuted)),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 16),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
              onPressed: onRetry,
              child: const Text('Try again'),
            ),
          ],
        ],
      ),
    );
  }
}

/// Orders bookings by soonest departure first (nulls last).
int _bySoonest(FlightBooking a, FlightBooking b) {
  final da = a.departingAt;
  final db = b.departingAt;
  if (da == null && db == null) return 0;
  if (da == null) return 1;
  if (db == null) return -1;
  return da.compareTo(db);
}

/// The "NEXT TRIP · Departs in …" line above the boarding pass.
class _NextTripHeader extends StatelessWidget {
  const _NextTripHeader({required this.booking});
  final FlightBooking booking;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Text('NEXT TRIP',
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 1,
                color: AppColors.inkMuted)),
        const Spacer(),
        Text(_departsIn(booking.departingAt),
            style: const TextStyle(
                fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.primary)),
      ],
    );
  }

  static String _departsIn(DateTime? d) {
    if (d == null) return '';
    final diff = d.difference(DateTime.now());
    if (diff.isNegative) return 'Departed';
    if (diff.inDays >= 1) return 'Departs in ${diff.inDays}d ${diff.inHours % 24}h';
    return 'Departs in ${diff.inHours}h ${diff.inMinutes % 60}m';
  }
}
