import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/checkout_bar.dart';
import '../../core/widgets/fade_in_up.dart';
import '../../core/widgets/press_effect.dart';
import '../../data/account_store.dart';
import '../../models/models.dart';
import '../booking/booking_draft.dart';
import '../booking/review_pay_screen.dart';
import '../booking/widgets/booking_step_page.dart';
import 'seat_plan.dart';
import 'widgets/add_on_tile.dart';
import 'widgets/cabin_zone_selector.dart';
import 'widgets/seat_map.dart';

/// Step three: a seat for every traveller on every flight of the trip, and
/// the extras that go with them.
///
/// Two switchers sit over the cabin — the flight along the top, when there is
/// more than one, and the party under it — so the map is only ever answering
/// one question: where does this person sit on this flight. Picking a seat
/// hands the map on to the next person still standing, and the party's seats
/// stay on the map with their initials so nobody is put in a seat already
/// given to someone they are travelling with.
///
/// Skip seats everyone left over for free, together where the cabin allows,
/// which is what most people want and the fastest way through.
class ChooseSeatScreen extends StatefulWidget {
  const ChooseSeatScreen({super.key, required this.draft});

  final BookingDraft draft;

  @override
  State<ChooseSeatScreen> createState() => _ChooseSeatScreenState();
}

class _ChooseSeatScreenState extends State<ChooseSeatScreen> {
  BookingDraft get _base => widget.draft;

  late final List<SeatPlan> _plans = [
    for (final Flight flight in _base.flights) SeatPlan(flight),
  ];

  late final List<List<String?>> _seats = [
    for (int f = 0; f < _base.flights.length; f++)
      [for (int t = 0; t < _travellers.length; t++) _base.seatAt(f, t)],
  ];

  late final Set<String> _assigned = {..._base.assignedSeats};
  late final Set<AddOn> _addOns = {..._base.addOns};

  /// Brought back to the top when the flight changes, so the new flight's
  /// name is the first thing seen rather than a cabin that silently swapped.
  final ScrollController _scroll = ScrollController();

  /// The cabin's heading — where a jump between sections brings the page.
  final GlobalKey _cabinKey = GlobalKey();

  int _flight = 0;
  int _traveller = 0;
  late int _zone = _plans.first.flight.cabins.first;

  List<Traveller> get _travellers => _base.travellers;

  BookingDraft get _draft => _base.copyWith(
    seats: [
      for (final List<String?> row in _seats) [...row],
    ],
    assignedSeats: {..._assigned},
    addOns: [
      for (final AddOn addOn in _base.addOnOptions)
        if (_addOns.contains(addOn)) addOn,
    ],
  );

  SeatPlan get _plan => _plans[_flight];

  // ── Choosing ──────────────────────────────────────────────────────────────

  void _pick(CabinSeat seat) {
    HapticFeedback.selectionClick();
    setState(() {
      final bool firstPick = _seats[_flight][_traveller] == null;
      _seats[_flight][_traveller] = seat.label;
      _assigned.remove(BookingDraft.seatKey(_flight, _traveller));
      // On to whoever on this flight is still without a seat — but only on a
      // first pick. Someone moving their own seat is not done with the map.
      if (firstPick) {
        final int? next = _nextUnseated(_flight, after: _traveller);
        if (next != null) _showTraveller(next);
      }
    });
  }

  int? _nextUnseated(int flight, {int after = -1}) {
    final int n = _travellers.length;
    for (int step = 1; step <= n; step++) {
      final int t = (after + step) % n;
      if (_seats[flight][t] == null) return t;
    }
    return null;
  }

  int? get _nextFlightToSeat {
    for (int step = 1; step <= _seats.length; step++) {
      final int f = (_flight + step) % _seats.length;
      if (_seats[f].contains(null)) return f;
    }
    return null;
  }

  /// Opens the map on the traveller's own seat, wherever in the cabin it is.
  void _showTraveller(int traveller) {
    _traveller = traveller;
    final String? seat = _seats[_flight][traveller];
    if (seat != null) _zone = _plan.zoneOf(seat);
  }

  void _selectTraveller(int traveller) {
    if (traveller == _traveller) return;
    HapticFeedback.selectionClick();
    setState(() => _showTraveller(traveller));
  }

  void _selectFlight(int flight) {
    if (flight == _flight) return;
    HapticFeedback.selectionClick();
    setState(() {
      _flight = flight;
      _zone = _plan.flight.cabins.first;
      _showTraveller(_nextUnseated(flight) ?? 0);
    });
    if (_scroll.hasClients && _scroll.offset > 0) {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
      );
    }
  }

  /// Another section of the cabin. From the links at the map's cut ends the
  /// page also comes back up to the section's top, so the new rows are read
  /// from the front rather than landed in the middle of.
  void _selectZone(int zone, {bool reveal = false}) {
    if (zone == _zone) return;
    HapticFeedback.selectionClick();
    setState(() => _zone = zone);
    final BuildContext? cabin = _cabinKey.currentContext;
    if (reveal && cabin != null) {
      final bool still = MediaQuery.disableAnimationsOf(context);
      Scrollable.ensureVisible(
        cabin,
        alignment: 0.02,
        duration: still ? Duration.zero : const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
      );
    }
  }

  /// "17–32"
  String _rowsOf(int zone) {
    final int base = _plan.baseRow(zone);
    return '${base + 1}–${base + SeatPlan.rows}';
  }

  /// Front, middle or rear of the aircraft.
  String _sectionName(int zone) {
    final List<int> cabins = _plan.flight.cabins;
    final int i = cabins.indexOf(zone);
    if (cabins.length == 1) return 'Main cabin';
    if (i == 0) return 'Front cabin';
    if (i == cabins.length - 1) return 'Rear cabin';
    return 'Middle cabin';
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Seats everyone still standing, free, together where the cabin allows.
  void _assignRemaining() {
    final SeatPreference preference = AccountStore.instance.preferences.seat;
    for (int f = 0; f < _seats.length; f++) {
      final List<int> standing = [
        for (int t = 0; t < _seats[f].length; t++)
          if (_seats[f][t] == null) t,
      ];
      if (standing.isEmpty) continue;
      final List<String> picks = _plans[f].autoAssign(
        count: standing.length,
        excluding: {..._seats[f].whereType<String>()},
        preference: standing.length == 1 ? preference : SeatPreference.any,
      );
      for (final (i, t) in standing.indexed) {
        if (i >= picks.length) break;
        _seats[f][t] = picks[i];
        _assigned.add(BookingDraft.seatKey(f, t));
      }
    }
  }

  void _skip() {
    HapticFeedback.selectionClick();
    setState(() {
      _assignRemaining();
      _showTraveller(_traveller);
    });
    _continue();
  }

  void _continue() {
    Navigator.of(
      context,
    ).push(BookingStep.pay.route((_) => ReviewPayScreen(draft: _draft)));
  }

  // ── Building ──────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    final BookingDraft draft = _draft;
    final Flight flight = _plan.flight;
    final bool party = _travellers.length > 1;
    final String? mine = _seats[_flight][_traveller];
    final int available = SeatPlan.seatsPerZone - _plan.takenIn(_zone);
    final int section = flight.cabins.indexOf(_zone);

    return BookingStepPage(
      title: 'Choose Seats',
      step: BookingStep.seats,
      controller: _scroll,
      trailing: _SkipButton(onTap: _skip),
      bottomBar: _bar(draft),
      children: [
        if (_seats.length > 1) ...[
          FadeInUp(
            child: _FlightTabs(
              flights: _base.flights,
              selected: _flight,
              done: [for (final row in _seats) !row.contains(null)],
              onChanged: _selectFlight,
            ),
          ),
          const SizedBox(height: 18),
        ],
        FadeInUp(
          order: 1,
          child: _Inset(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${draft.legLabel(_flight)} · '
                  '${Fmt.dayMonthTime(flight.departure)} · ${flight.code}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.labelSmall,
                ),
                const SizedBox(height: 4),
                Text(flight.route, style: text.headlineMedium),
                const SizedBox(height: 3),
                Text(
                  '${flight.aircraft} · ${draft.cabin.label}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodyMedium,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        FadeInUp(
          order: 2,
          child: _TravellerChips(
            travellers: _travellers,
            seats: _seats[_flight],
            selected: _traveller,
            onChanged: _selectTraveller,
          ),
        ),
        const SizedBox(height: 14),
        FadeInUp(
          order: 3,
          child: _Inset(child: _FareNote(fare: draft.fare)),
        ),
        const SizedBox(height: 22),
        // The heading, the key and the cabin are one block of the page, so
        // the heading is always built to jump back to from either end of a
        // long section.
        FadeInUp(
          order: 4,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Inset(
                key: _cabinKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Rows ${_rowsOf(_zone)}',
                                maxLines: 1,
                                style: text.titleLarge,
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${_sectionName(_zone)} · '
                                '$available of ${SeatPlan.seatsPerZone} free',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.labelSmall,
                              ),
                            ],
                          ),
                        ),
                        if (flight.cabins.length > 1)
                          CabinZoneSelector(
                            zones: flight.cabins,
                            selected: _zone,
                            onChanged: _selectZone,
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    SeatLegend(companions: party),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              SeatMap(
                // A fresh map per flight, so the cabin opens back at the nose.
                key: ValueKey('map-$_flight'),
                seats: _plan.seatsIn(_zone),
                cabin: draft.cabin,
                nose: section == 0,
                tail: section == flight.cabins.length - 1,
                // One pair of wings, at the middle of the aircraft.
                wings: section == (flight.cabins.length - 1) ~/ 2,
                previous: section == 0
                    ? null
                    : SectionLink(
                        label: 'Rows ${_rowsOf(flight.cabins[section - 1])}',
                        onTap: () => _selectZone(
                          flight.cabins[section - 1],
                          reveal: true,
                        ),
                      ),
                next: section == flight.cabins.length - 1
                    ? null
                    : SectionLink(
                        label: 'Rows ${_rowsOf(flight.cabins[section + 1])}',
                        onTap: () => _selectZone(
                          flight.cabins[section + 1],
                          reveal: true,
                        ),
                      ),
                selected: mine,
                selectedInitials: _travellers[_traveller].initials,
                companions: {
                  for (final (t, seat) in _seats[_flight].indexed)
                    if (t != _traveller && seat != null)
                      seat: _travellers[t].initials,
                },
                onSelect: _pick,
              ),
            ],
          ),
        ),
        const SizedBox(height: 28),
        FadeInUp(
          order: 7,
          child: _Inset(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Extras for the trip', style: text.titleLarge),
                const SizedBox(height: 3),
                Text(
                  party
                      ? 'Added for all ${_travellers.length} travellers, '
                            'every flight'
                      : 'Added for every flight of the trip',
                  style: text.labelSmall,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        for (final (i, addOn) in draft.addOnOptions.indexed) ...[
          FadeInUp(
            order: 8 + i,
            child: _Inset(
              child: AddOnTile(
                addOn: addOn,
                quantity: _travellers.length,
                selected: _addOns.contains(addOn),
                onToggle: () => setState(() {
                  if (!_addOns.remove(addOn)) _addOns.add(addOn);
                }),
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _bar(BookingDraft draft) {
    final int total = _seats.length * _travellers.length;
    final int seated = _seats.fold<int>(
      0,
      (sum, row) => sum + row.whereType<String>().length,
    );
    final bool flightDone = !_seats[_flight].contains(null);
    final int? nextFlight = _nextFlightToSeat;
    final double fees = draft.seatFees;

    final String caption;
    final String action;
    final VoidCallback? onAction;
    if (seated == total) {
      caption = fees > 0
          ? '$total ${total == 1 ? 'seat' : 'seats'} · '
                '${Fmt.money(fees, decimals: false)} in seat fees'
          : '$total ${total == 1 ? 'seat' : 'seats'} · no seat fees';
      action = 'Continue';
      onAction = _continue;
    } else if (flightDone && nextFlight != null) {
      caption =
          'Now ${_base.legLabel(nextFlight).toLowerCase()}'
          ' · $seated of $total seats';
      action = 'Next flight';
      onAction = () => _selectFlight(nextFlight);
    } else {
      final int? waiting = _nextUnseated(_flight, after: _traveller - 1);
      caption = waiting == null
          ? '$seated of $total seats chosen'
          : 'Pick a seat for ${_travellers[waiting].firstName} · or skip';
      action = 'Continue';
      onAction = null;
    }

    return CheckoutBar(
      title: Fmt.money(draft.total),
      caption: caption,
      actionLabel: action,
      onAction: onAction,
    );
  }
}

/// "Skip" — seats the rest for free and moves on. White, because it sits
/// on the gradient bar.
class _SkipButton extends StatelessWidget {
  const _SkipButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: onTap,
      scale: 0.9,
      child: const Center(
        child: Text(
          'Skip',
          maxLines: 1,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.15,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}

/// The flights of the trip, in order — a tick on each one fully seated.
class _FlightTabs extends StatelessWidget {
  const _FlightTabs({
    required this.flights,
    required this.selected,
    required this.done,
    required this.onChanged,
  });

  final List<Flight> flights;
  final int selected;
  final List<bool> done;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 42,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        physics: const BouncingScrollPhysics(),
        clipBehavior: Clip.none,
        itemCount: flights.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final bool on = i == selected;
          final Color fg = on ? Colors.white : AppColors.ink;
          return PressEffect(
            onTap: () => onChanged(i),
            scale: 0.94,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              padding: const EdgeInsets.fromLTRB(6, 0, 16, 0),
              decoration: BoxDecoration(
                color: on ? AppColors.primary : AppColors.surface,
                borderRadius: BorderRadius.circular(100),
                border: Border.all(
                  color: on ? AppColors.primary : AppColors.lineOnCanvas,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: on
                          ? Colors.white.withValues(alpha: 0.18)
                          : AppColors.primarySoft,
                    ),
                    child: done[i]
                        ? Icon(
                            Icons.check_rounded,
                            size: 15,
                            color: on ? Colors.white : AppColors.primary,
                          )
                        : Text(
                            '${i + 1}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: on ? Colors.white : AppColors.primary,
                            ),
                          ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${flights[i].from.code} → ${flights[i].to.code}',
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.1,
                      color: fg,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The party, one chip each: initials, first name, and the seat they hold
/// on this flight. The traveller being seated is the solid one.
class _TravellerChips extends StatelessWidget {
  const _TravellerChips({
    required this.travellers,
    required this.seats,
    required this.selected,
    required this.onChanged,
  });

  final List<Traveller> travellers;
  final List<String?> seats;
  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 54,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        physics: const BouncingScrollPhysics(),
        clipBehavior: Clip.none,
        itemCount: travellers.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final bool on = i == selected;
          final String? seat = seats[i];
          return PressEffect(
            onTap: () => onChanged(i),
            scale: 0.95,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              padding: const EdgeInsets.fromLTRB(7, 0, 16, 0),
              decoration: BoxDecoration(
                color: on ? AppColors.primary : AppColors.surface,
                borderRadius: BorderRadius.circular(100),
                border: Border.all(
                  color: on ? AppColors.primary : AppColors.lineOnCanvas,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: on ? Colors.white : AppColors.primarySoft,
                    ),
                    child: Text(
                      travellers[i].initials,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.1,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        travellers[i].firstName,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.15,
                          color: on ? Colors.white : AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        seat == null ? 'No seat yet' : 'Seat $seat',
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: on
                              ? Colors.white.withValues(alpha: 0.72)
                              : seat == null
                              ? AppColors.inkFaint
                              : AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// What seats cost on the fare that was chosen, said before anyone taps one.
class _FareNote extends StatelessWidget {
  const _FareNote({required this.fare});

  final FareFamily fare;

  @override
  Widget build(BuildContext context) {
    final String extra = Fmt.money(FareFamily.extraLegroomFee, decimals: false);
    final String note = switch (fare) {
      FareFamily.lite =>
        'On Lite a seat is '
            '${Fmt.money(FareFamily.liteSeatFee, decimals: false)}, extra '
            'legroom $extra — or skip, and we’ll seat you free.',
      FareFamily.classic =>
        'Standard seats are included with Classic. Extra legroom is $extra.',
      FareFamily.flex => 'Every seat is included with Flex, extra legroom too.',
    };

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Icon(AppIcons.info, size: 16, color: AppColors.primary),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              note,
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.35,
                fontWeight: FontWeight.w500,
                letterSpacing: -0.05,
                color: AppColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Inset extends StatelessWidget {
  const _Inset({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: child,
  );
}
