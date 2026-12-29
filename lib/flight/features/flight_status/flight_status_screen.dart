import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:food_driver/utils/friendly_error.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/brand_tab_page.dart';
import '../../core/widgets/fade_in_up.dart';
import '../../data/flight_bookings_service.dart';

/// The Status tab: the live status of the customer's own booked flights.
///
/// This reads the real `flight_bookings` and derives a status from each
/// flight's scheduled departure versus the current time. It does NOT fetch
/// live gate/delay data — that needs a dedicated flight-tracking API (a key the
/// app doesn't hold yet). What it shows is real: your flights and where each
/// one is in its schedule right now.
class FlightStatusScreen extends StatefulWidget {
  const FlightStatusScreen({super.key});

  static const String barTitle = 'Flight Status';

  /// No action on this bar now (the mock notifications inbox was removed).
  static Widget barAction(BuildContext context) => const SizedBox.shrink();

  @override
  State<FlightStatusScreen> createState() => _FlightStatusScreenState();
}

class _FlightStatusScreenState extends State<FlightStatusScreen> {
  final FlightBookingsService _service = FlightBookingsService();
  late Stream<List<FlightBooking>> _stream;

  @override
  void initState() {
    super.initState();
    // Live stream (Supabase Realtime) so a flight that gets cancelled — in the
    // app, the Duffel dashboard or by the airline — drops off this screen the
    // instant its row changes, with no manual refresh.
    _stream = _service.myBookingsStream();
  }

  void _refresh() {
    setState(() => _stream = _service.myBookingsStream());
  }

  @override
  Widget build(BuildContext context) {
    final signedIn = Supabase.instance.client.auth.currentUser != null;
    return BrandTabPage(
      title: FlightStatusScreen.barTitle,
      action: FlightStatusScreen.barAction(context),
      children: [
        if (!signedIn)
          const _Empty(
            icon: Icons.lock_outline_rounded,
            title: 'Sign in to track flights',
            body: 'The status of your booked flights shows here once you sign in.',
          )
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
                return _Empty(
                  icon: Icons.error_outline_rounded,
                  title: 'Could not load flights',
                  body: friendlyError(snap.error),
                  onRetry: _refresh,
                );
              }
              // Only flights that have a real scheduled time can show a status.
              final flights = (snap.data ?? [])
                  .where((b) => !b.isCancelled && b.departingAt != null)
                  .toList()
                ..sort((a, b) => a.departingAt!.compareTo(b.departingAt!));
              if (flights.isEmpty) {
                return const _Empty(
                  icon: Icons.radar_rounded,
                  title: 'No flights to track',
                  body: 'Book a flight and its live status appears here.',
                );
              }
              return Column(
                children: [
                  for (var i = 0; i < flights.length; i++) ...[
                    FadeInUp(order: 1 + i, child: _StatusCard(booking: flights[i])),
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

// ── Status derivation ─────────────────────────────────────────────────────────

enum _Phase { scheduled, departingSoon, departed, landed }

class _StatusInfo {
  const _StatusInfo(this.label, this.color, this.detail);
  final String label;
  final Color color;
  final String detail;
}

_StatusInfo _statusFor(DateTime departure) {
  final now = DateTime.now();
  final diff = departure.difference(now);
  // No real arrival time is stored, so assume a flight is "landed" ~4h after
  // departure — enough to clear a typical short/medium haul.
  const assumedFlight = Duration(hours: 4);

  _Phase phase;
  if (diff.inMinutes > 120) {
    phase = _Phase.scheduled;
  } else if (diff.inMinutes > 0) {
    phase = _Phase.departingSoon;
  } else if (now.difference(departure) < assumedFlight) {
    phase = _Phase.departed;
  } else {
    phase = _Phase.landed;
  }

  switch (phase) {
    case _Phase.scheduled:
      return _StatusInfo('Scheduled', AppColors.primary, _countdown(diff));
    case _Phase.departingSoon:
      return _StatusInfo('Departing soon', Colors.orange, 'in ${_countdown(diff)}');
    case _Phase.departed:
      return const _StatusInfo('Departed', Color(0xFF6366F1), 'In the air');
    case _Phase.landed:
      return _StatusInfo('Landed', Colors.green, _ago(now.difference(departure)));
  }
}

String _countdown(Duration d) {
  if (d.inDays >= 1) return '${d.inDays}d ${d.inHours % 24}h';
  if (d.inHours >= 1) return '${d.inHours}h ${d.inMinutes % 60}m';
  return '${d.inMinutes}m';
}

String _ago(Duration d) {
  if (d.inDays >= 1) return '${d.inDays}d ago';
  if (d.inHours >= 1) return '${d.inHours}h ago';
  return '${d.inMinutes}m ago';
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.booking});
  final FlightBooking booking;

  @override
  Widget build(BuildContext context) {
    final s = _statusFor(booking.departingAt!);
    return Container(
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
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: s.color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
              child: Text(s.label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: s.color)),
            ),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Text(booking.origin ?? '—', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.ink)),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12),
              child: Icon(Icons.flight_rounded, size: 20, color: AppColors.primary),
            ),
            Text(booking.destination ?? '—', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.ink)),
            const Spacer(),
            Text(s.detail, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: s.color)),
          ]),
          const SizedBox(height: 8),
          Text(
            'Departs ${_dateTime(booking.departingAt!)}',
            style: const TextStyle(fontSize: 12, color: AppColors.inkMuted),
          ),
        ],
      ),
    );
  }

  static String _dateTime(DateTime d) {
    const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    final hh = d.hour.toString().padLeft(2, '0');
    final mm = d.minute.toString().padLeft(2, '0');
    return '${d.day} ${months[d.month - 1]}, $hh:$mm';
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.icon, required this.title, required this.body, this.onRetry});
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
