import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/circle_icon_button.dart';
import '../../core/widgets/fade_in_up.dart';
import '../../core/widgets/feature_page.dart';
import '../../core/widgets/icon_tile.dart';
import '../../core/widgets/press_effect.dart';
import '../../core/widgets/status_timeline.dart';
import '../../data/trip_store.dart';
import '../../models/models.dart';
import '../trips/trip_detail_screen.dart';
import 'flight_board.dart';
import 'flight_status_engine.dart';
import 'live_clock.dart';
import 'tracked_flights.dart';
import 'widgets/flight_status_card.dart';
import 'widgets/live_route_hero.dart';
import 'widgets/live_text.dart';
import 'widgets/status_snack.dart';

/// Where one flight is right now, and everything worth knowing to meet it,
/// catch it or wait for it.
///
/// Read top to bottom it answers the questions in the order they are asked:
/// is it on time, when does it really leave and land, where do I stand —
/// terminal, gate, belt — and what is it. The day's timeline closes the page
/// for anyone who wants the whole story. If the flight is one of the
/// traveller's own, the booking is a tap away; any other flight can be
/// tracked from the bar at the foot.
///
/// Live on the same [LiveClock] as the tab it is opened from, carrying on
/// from the very second the tab had reached: the hero counts down and its
/// aircraft creeps along the arc, and every refresh re-reads the times, the
/// gate and the timeline, flashing whatever moved.
class FlightStatusDetailScreen extends StatelessWidget {
  const FlightStatusDetailScreen({super.key, required this.flight});

  final Flight flight;

  /// Height of the tracking bar, so a confirmation floats clear of it.
  static const double _barClearance = 86;

  void _share(BuildContext context) => showStatusSnack(
    context,
    'Live status link for ${flight.code} copied — anyone can follow along',
    icon: AppIcons.share,
    lift: _barClearance,
  );

  void _toggleTracking(BuildContext context) {
    HapticFeedback.selectionClick();
    final bool tracking = TrackedFlights.instance.toggle(flight);
    showStatusSnack(
      context,
      tracking
          ? 'We\'ll notify you of gate changes, delays and landing for '
                '${flight.code}'
          : 'Stopped tracking ${flight.code}',
      icon: tracking ? AppIcons.bellRing : AppIcons.flightTracking,
      actionLabel: tracking ? null : 'Undo',
      onAction: tracking ? null : () => TrackedFlights.instance.track(flight),
      lift: _barClearance,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        TrackedFlights.instance,
        TripStore.instance,
        LiveClock.instance.refreshed,
      ]),
      builder: (context, _) {
        final FlightStatus status = FlightBoard.statusOf(
          flight,
          now: LiveClock.instance.refreshed.value,
        );
        final Booking? booking = FlightBoard.bookingFor(flight);

        return LiveClockDriver(
          child: FeaturePage(
            title: flight.code,
            trailing: CircleIconButton(
              icon: AppIcons.share,
              size: 44,
              iconSize: 18,
              onTap: () => _share(context),
            ),
            bottomBar: _TrackBar(
              code: flight.code,
              tracking: TrackedFlights.instance.isTracking(flight),
              onToggle: () => _toggleTracking(context),
            ),
            children: [
              PageGutter(
                child: FadeInUp(
                  child: PageIntro(
                    overline:
                        '${Fmt.weekday(flight.departure)}, '
                        '${Fmt.dayMonth(flight.departure)} · ${flight.airline}',
                    title: flight.cityRoute,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              PageGutter(
                child: FadeInUp(order: 1, child: LiveRouteHero(status: status)),
              ),
              const SizedBox(height: 12),
              PageGutter(
                child: FadeInUp(order: 3, child: _WhereGrid(status: status)),
              ),
              if (booking != null) ...[
                const SizedBox(height: 12),
                PageGutter(
                  child: FadeInUp(
                    order: 4,
                    child: _BookingLink(booking: booking, flight: flight),
                  ),
                ),
              ],
              const SizedBox(height: 26),
              PageGutter(
                child: FadeInUp(
                  order: 5,
                  child: Text(
                    'The aircraft',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              PageGutter(
                child: FadeInUp(order: 6, child: _AircraftCard(status: status)),
              ),
              const SizedBox(height: 26),
              PageGutter(
                child: FadeInUp(
                  order: 7,
                  child: Text(
                    'Day of travel',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              PageGutter(
                child: FadeInUp(order: 8, child: _DayTimeline(status: status)),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Terminal, gate, boarding and belt — where to stand, and when — as four
/// tiles, two by two.
class _WhereGrid extends StatelessWidget {
  const _WhereGrid({required this.status});

  final FlightStatus status;

  @override
  Widget build(BuildContext context) {
    final Flight flight = status.flight;
    final String? movedFrom = status.previousGate;
    final bool off = status.isCancelled;

    final List<Widget> tiles = [
      _WhereTile(
        icon: AppIcons.terminal,
        label: 'Terminal',
        value: flight.terminal,
        caption: '${flight.from.code} departures',
      ),
      _WhereTile(
        icon: AppIcons.gate,
        label: 'Gate',
        value: status.gate,
        caption: off
            ? 'Not opening'
            : movedFrom == null
            ? 'Opens ${Fmt.time(status.gateOpens)}'
            : 'Changed from $movedFrom',
        alert: movedFrom != null,
      ),
      _WhereTile(
        icon: AppIcons.boardingAlarm,
        label: 'Boarding',
        value: off ? '—' : Fmt.time(status.boardingStarts),
        caption: off ? 'No boarding' : 'Closes ${Fmt.time(status.gateCloses)}',
      ),
      _WhereTile(
        icon: AppIcons.luggage,
        label: 'Baggage belt',
        value: status.beltKnown ? '${status.belt}' : '—',
        caption: off
            ? 'No arrival'
            : status.beltKnown
            ? '${flight.to.code} · Terminal ${status.arrivalTerminal}'
            : 'Posted in flight',
      ),
    ];

    return Column(
      children: [
        for (int row = 0; row < 2; row++) ...[
          if (row > 0) const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: tiles[row * 2]),
                const SizedBox(width: 10),
                Expanded(child: tiles[row * 2 + 1]),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _WhereTile extends StatelessWidget {
  const _WhereTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.caption,
    this.alert = false,
  });

  final IconData icon;
  final String label;

  /// "F3", "5:50 AM"
  final String value;

  /// "Changed from F8"
  final String caption;

  /// The caption is news — a gate that moved.
  final bool alert;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(22),
        border: AppColors.cardBorder,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconTile(
                icon: icon,
                size: 30,
                iconSize: 15,
                background: AppColors.primarySoft,
                foreground: AppColors.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.05,
                    color: AppColors.inkMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FlashOnChange(
            value: value,
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 22,
                height: 1.15,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.45,
                color: AppColors.ink,
              ),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: alert ? FontWeight.w600 : FontWeight.w500,
              color: alert ? AppColors.danger : AppColors.inkFaint,
            ),
          ),
        ],
      ),
    );
  }
}

/// "Your booking JT-YKHGMK" — the way back from a flight's status to the
/// trip it belongs to.
class _BookingLink extends StatelessWidget {
  const _BookingLink({required this.booking, required this.flight});

  final Booking booking;
  final Flight flight;

  @override
  Widget build(BuildContext context) {
    final int leg = booking.flights.indexWhere((f) => f.id == flight.id);
    final List<String> seats = leg < 0 ? const [] : booking.seats[leg];
    final int travellers = booking.travellers.length;

    return PressEffect(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => TripDetailScreen(reference: booking.reference),
        ),
      ),
      scale: 0.985,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(22),
          border: AppColors.cardBorder,
        ),
        child: Row(
          children: [
            const IconTile(
              icon: AppIcons.ticketsIdle,
              size: 42,
              iconSize: 19,
              background: AppColors.primarySoft,
              foreground: AppColors.primary,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Your booking',
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.05,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    booking.reference,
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
                    [
                      '$travellers ${travellers == 1 ? 'traveller' : 'travellers'}',
                      booking.cabin.label,
                      if (seats.isNotEmpty)
                        '${seats.length == 1 ? 'Seat' : 'Seats'} '
                            '${seats.join(', ')}',
                    ].join(' · '),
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
            const SizedBox(width: 8),
            Container(
              width: 30,
              height: 30,
              decoration: const BoxDecoration(
                color: AppColors.primary,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                AppIcons.chevronRight,
                size: 14,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// What is flying it, and — while airborne — how high and how fast.
class _AircraftCard extends StatelessWidget {
  const _AircraftCard({required this.status});

  final FlightStatus status;

  @override
  Widget build(BuildContext context) {
    final Flight flight = status.flight;
    final bool flying = status.phase == FlightPhase.inAir;

    final List<(IconData, String, String)> rows = [
      (AppIcons.planeOutline, 'Aircraft', flight.aircraft),
      (AppIcons.flag, 'Operated by', flight.airline),
      (AppIcons.clock, 'Flight time', Fmt.duration(flight.duration)),
      (AppIcons.route, 'Distance', '${Fmt.grouped(status.distanceKm)} km'),
      if (flying) ...[
        (AppIcons.takeoff, 'Altitude', altitudeOf(status)),
        (
          AppIcons.speedometer,
          'Ground speed',
          '${Fmt.grouped(status.groundSpeedKmh)} km/h',
        ),
      ],
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: AppColors.cardBorder,
      ),
      child: Column(
        children: [
          for (final (i, (IconData icon, String label, String value))
              in rows.indexed) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              child: Row(
                children: [
                  IconTile(icon: icon, size: 34, iconSize: 16),
                  const SizedBox(width: 12),
                  Text(
                    label,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      letterSpacing: -0.1,
                      color: AppColors.inkMuted,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: FlashOnChange(
                        value: value,
                        child: Text(
                          value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.end,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.15,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (i != rows.length - 1)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 14),
                child: Divider(height: 1, thickness: 1, color: AppColors.line),
              ),
          ],
        ],
      ),
    );
  }
}

/// Check-in to bags on the belt, with what has happened filled in.
class _DayTimeline extends StatelessWidget {
  const _DayTimeline({required this.status});

  final FlightStatus status;

  @override
  Widget build(BuildContext context) {
    final Widget body;
    if (status.isCancelled) {
      body = Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconTile(
            icon: AppIcons.warning,
            size: 40,
            iconSize: 18,
            background: AppColors.danger.withValues(alpha: 0.1),
            foreground: AppColors.danger,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'This flight is cancelled',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${status.flight.airline} called off '
                  '${status.flight.code}. Anyone booked is being moved to '
                  'the next departure or offered a full refund.',
                  style: const TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    fontWeight: FontWeight.w500,
                    color: AppColors.inkMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    } else {
      final int? current = status.currentMilestone;
      final DateTime departs = status.estimatedDeparture;
      body = StatusTimeline(
        steps: [
          for (final (i, m) in status.milestones.indexed)
            TimelineStep(
              title: m.title,
              subtitle: m.subtitle,
              time: _sameDay(m.at, departs)
                  ? Fmt.time(m.at)
                  : '${Fmt.weekday(m.at)}, ${Fmt.time(m.at)}',
              state: current == null || i < current
                  ? TimelineState.done
                  : i == current
                  ? TimelineState.current
                  : TimelineState.upcoming,
            ),
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: AppColors.cardBorder,
      ),
      child: body,
    );
  }

  static bool _sameDay(DateTime a, DateTime b) => DateUtils.isSameDay(a, b);
}

/// The foot of the page: follow this flight, or stop.
///
/// A switch rather than a button — tracking is a state the flight is in, not
/// something done once — and on, it goes solid brand blue the way every
/// chosen thing in the app does.
class _TrackBar extends StatelessWidget {
  const _TrackBar({
    required this.code,
    required this.tracking,
    required this.onToggle,
  });

  final String code;
  final bool tracking;
  final VoidCallback onToggle;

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
      child: Semantics(
        toggled: tracking,
        button: true,
        label: 'Track this flight',
        child: PressEffect(
          onTap: onToggle,
          scale: 0.985,
          child: Row(
            children: [
              IconTile(
                icon: tracking ? AppIcons.bellRing : AppIcons.flightTracking,
                size: 42,
                iconSize: 19,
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
                      tracking ? 'Tracking $code' : 'Track this flight',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tracking
                          ? 'Alerts on for every change'
                          : 'Get alerts on every change',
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
              const SizedBox(width: 12),
              _Switch(on: tracking),
            ],
          ),
        ),
      ),
    );
  }
}

class _Switch extends StatelessWidget {
  const _Switch({required this.on});

  final bool on;

  static const Duration _slide = Duration(milliseconds: 220);

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: _slide,
      curve: Curves.easeOut,
      width: 52,
      height: 32,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: on ? AppColors.primary : AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(100),
        border: Border.all(
          color: on ? AppColors.primary : AppColors.lineOnCanvas,
        ),
      ),
      child: AnimatedAlign(
        duration: _slide,
        curve: Curves.easeOutCubic,
        alignment: on ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            color: AppColors.surface,
            shape: BoxShape.circle,
            border: on ? null : Border.all(color: AppColors.lineOnCanvas),
          ),
        ),
      ),
    );
  }
}
