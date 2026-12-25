import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme/app_colors.dart';

/// A tappable prompt offering the customer a taxi to their departure airport,
/// shown after booking a flight and on an upcoming ticket.
///
/// Tapping it opens the existing rides/taxi booking flow (`/rides/booking`)
/// pre-filled with the airport as the drop-off and the pickup pre-scheduled
/// [leadHours] before departure, which the customer can adjust. It reuses the
/// real taxi flow (fares, drivers, payment) rather than any parallel logic, and
/// launches by named route so the flight module stays decoupled from the rides
/// module. Renders nothing when there's no airport or departure time to use.
///
/// It also hides itself once the customer already has a ride booked for this
/// flight: an active (not cancelled/completed) airport-drop-off ride scheduled
/// in the hours before departure. Rides carry no flight link, so this time-
/// window match is the reliable signal that the airport trip is already set.
class AirportRideCard extends StatefulWidget {
  const AirportRideCard({
    super.key,
    required this.airportCode,
    this.airportCity,
    required this.departure,
  });

  /// The departure airport's IATA code (the ride's drop-off), e.g. KIN / MBJ.
  final String? airportCode;

  /// The city, for the label ("… to Kingston (KIN)"). Optional.
  final String? airportCity;

  /// The flight's departure time; the pickup is pre-set this far before it.
  final DateTime? departure;

  /// How early the pickup is scheduled before departure.
  static const int leadHours = 3;

  @override
  State<AirportRideCard> createState() => _AirportRideCardState();
}

class _AirportRideCardState extends State<AirportRideCard> {
  /// null = still checking, true/false = whether a ride is already booked.
  bool? _rideBooked;

  @override
  void initState() {
    super.initState();
    _checkExistingRide();
  }

  /// Looks for an active airport-drop-off ride for the signed-in customer whose
  /// pickup is scheduled in the window before this departure. Any error (or no
  /// session) leaves the card shown — failing open never hides a useful prompt.
  Future<void> _checkExistingRide() async {
    final dep = widget.departure;
    if (dep == null) return;
    try {
      final client = Supabase.instance.client;
      final uid = client.auth.currentUser?.id;
      if (uid == null) {
        if (mounted) setState(() => _rideBooked = false);
        return;
      }
      // A ride for this flight would be scheduled shortly before departure.
      // Look from 24h before departure up to departure itself.
      final from = dep.subtract(const Duration(hours: 24));
      final rows = await client
          .from('ride_requests')
          .select('id')
          .eq('customer_id', uid)
          .eq('is_airport_dropoff', true)
          .not('ride_status', 'in', '(cancelled,failed,ride_completed)')
          .gte('scheduled_for', from.toIso8601String())
          .lte('scheduled_for', dep.toIso8601String())
          .limit(1);
      if (mounted) {
        setState(() => _rideBooked = (rows as List).isNotEmpty);
      }
    } catch (_) {
      if (mounted) setState(() => _rideBooked = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final code = widget.airportCode;
    final dep = widget.departure;
    if (code == null || code.isEmpty || dep == null) {
      return const SizedBox.shrink();
    }
    // Hide while checking, and once we know a ride is already booked.
    if (_rideBooked != false) {
      return const SizedBox.shrink();
    }
    final airportCity = widget.airportCity;
    final leadHours = AirportRideCard.leadHours;
    final where = (airportCity != null && airportCity.isNotEmpty)
        ? '$airportCity ($code)'
        : code;

    void go() {
      final pickup =
          dep.subtract(const Duration(hours: AirportRideCard.leadHours));
      // rootNavigator so the app-level route (onGenerateRoute) resolves even
      // though this lives inside the Flight tab's navigator.
      Navigator.of(context, rootNavigator: true).pushNamed(
        '/rides/booking',
        arguments: {
          'dropoffAirportCode': code,
          'scheduledFor': pickup,
        },
      );
    }

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: go,
        borderRadius: BorderRadius.circular(20),
        child: Ink(
          decoration: BoxDecoration(
            gradient: AppColors.actionGradient,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.35),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Stack(
            children: [
              // Soft decorative plane mark bleeding off the top-right corner.
              Positioned(
                right: -10,
                top: -8,
                child: Icon(
                  Icons.flight_takeoff_rounded,
                  size: 96,
                  color: Colors.white.withValues(alpha: 0.08),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(Icons.local_taxi_rounded,
                              color: Colors.white, size: 26),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Need a ride to the airport?',
                                  style: TextStyle(
                                      fontSize: 16.5,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white)),
                              const SizedBox(height: 3),
                              Text('Cab to $where',
                                  style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white
                                          .withValues(alpha: 0.85))),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Icon(Icons.schedule_rounded,
                            size: 15,
                            color: Colors.white.withValues(alpha: 0.85)),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'We\u2019ll time your pickup ~$leadHours h before departure',
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Colors.white.withValues(alpha: 0.85)),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    // High-contrast CTA pill so the action reads at a glance.
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text('Book my ride',
                              style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                  color: AppColors.primary)),
                          SizedBox(width: 6),
                          Icon(Icons.arrow_forward_rounded,
                              size: 18, color: AppColors.primary),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
