import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_background.dart';
import '../../core/widgets/fade_in_up.dart';
import '../../core/widgets/page_header.dart';
import '../../data/explore_data.dart';
import '../../data/mock_data.dart';
import '../../models/models.dart';
import '../select_flight/searching_route.dart';
import 'widgets/budget_coin.dart';
import 'widgets/budget_slider.dart';
import 'widgets/destination_strip.dart';
import 'widgets/flight_card.dart';
import 'widgets/reach_map.dart';

/// "Where can \$1,500 take you?" — a budget on a slider, and the map filling in
/// underneath it.
///
/// One number drives the whole screen. The headline reads it, the coin beside
/// it is thrown every time it moves, the wash on the map grows with it, and the
/// destinations it covers light up and are listed under it. Everything except
/// the pins is continuous, so a drag feels like one movement rather than a
/// series of states.
class ExploreScreen extends StatefulWidget {
  const ExploreScreen({super.key});

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen>
    with TickerProviderStateMixin {
  /// How far the budget travels between coin tosses, so a slow drag keeps the
  /// coin ticking over rather than sitting still.
  static const double _tossEvery = 50;

  /// And how close together two of those can land. Fifty dollars is seven
  /// pixels of track, which a quick sweep crosses dozens of times a second —
  /// far more taps than a wrist wants to feel or a coin can answer. Somewhere
  /// coming into reach is always worth a throw and is not held back by this.
  static const Duration _tossGap = Duration(milliseconds: 70);

  final Stopwatch _sinceToss = Stopwatch();

  double _budget = ExploreData.openingBudget;

  /// Bumped to throw the coin, with the weight of the throw beside it.
  int _toss = 0;
  double _tossPower = 0.55;

  /// The destination whose card is up, and the one the card is animating out
  /// with — they differ for the few hundred milliseconds a card takes to leave.
  Destination? _selected;
  Destination? _showing;

  /// The place the last step brought into reach, announced over the map.
  Destination? _announcing;

  late final List<AnimationController> _pops = <AnimationController>[
    for (final Destination place in ExploreData.destinations)
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 520),
        reverseDuration: const Duration(milliseconds: 280),
        value: place.affordableOn(_budget) ? 1 : 0,
      ),
  ];

  /// Pins overshoot on the way in and simply fold away on the way out — a place
  /// arriving is worth a flourish, one leaving is not.
  late final List<Animation<double>> _unlock = <Animation<double>>[
    for (final AnimationController pop in _pops)
      CurvedAnimation(
        parent: pop,
        curve: Curves.easeOutBack,
        reverseCurve: Curves.easeInCubic,
      ),
  ];

  /// In, hold, out — one pass per announcement, so nothing has to be timed off
  /// the clock.
  late final AnimationController _announce = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  late final AnimationController _card =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 380),
        reverseDuration: const Duration(milliseconds: 260),
      )..addStatusListener((status) {
        // Only drop the card's content once it is fully off the screen.
        if (status == AnimationStatus.dismissed && mounted) {
          setState(() => _showing = null);
        }
      });

  /// Runs the budget across to a tapped point rather than jumping it, so the
  /// map and the coin get the same steps they would from a drag.
  late final AnimationController _glide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  )..addListener(_onGlide);

  double _glideFrom = 0;
  double _glideTo = 0;

  @override
  void dispose() {
    for (final AnimationController pop in _pops) {
      pop.dispose();
    }
    _announce.dispose();
    _card.dispose();
    _glide.dispose();
    super.dispose();
  }

  double _snap(double value) {
    final double clamped = value.clamp(
      ExploreData.minBudget,
      ExploreData.maxBudget,
    );
    return (clamped / ExploreData.step).round() * ExploreData.step;
  }

  void _onGlide() {
    final double t = Curves.easeOutCubic.transform(_glide.value);
    _setBudget(_glideFrom + (_glideTo - _glideFrom) * t);
  }

  void _glideToBudget(double target) {
    _glideFrom = _budget;
    _glideTo = _snap(target);
    if (_glideTo == _glideFrom) return;
    _glide.forward(from: 0);
  }

  /// The slider, dragged. Takes the budget off any glide still running rather
  /// than letting the two fight over it.
  void _dragBudget(double value) {
    if (_glide.isAnimating) _glide.stop();
    _setBudget(value);
  }

  void _setBudget(double raw) {
    final double next = _snap(raw);
    if (next == _budget) return;

    final int reachedBefore = ExploreData.reachedBy(_budget);
    final int reachedNow = ExploreData.reachedBy(next);
    final bool crossedAStep =
        (_budget / _tossEvery).floor() != (next / _tossEvery).floor() &&
        (!_sinceToss.isRunning || _sinceToss.elapsed >= _tossGap);
    if (crossedAStep || reachedNow != reachedBefore) {
      _sinceToss
        ..reset()
        ..start();
    }

    setState(() {
      _budget = next;
      if (reachedNow != reachedBefore) {
        _toss++;
        _tossPower = 1;
      } else if (crossedAStep) {
        _toss++;
        _tossPower = 0.5;
      }
      // A destination sliding out of reach takes its card with it.
      if (_selected != null && !_selected!.affordableOn(next)) {
        _selected = null;
        _card.reverse();
      }
    });

    for (final (int i, Destination place) in ExploreData.destinations.indexed) {
      if (place.affordableOn(next)) {
        _pops[i].forward();
      } else {
        _pops[i].reverse();
      }
    }

    if (reachedNow > reachedBefore) {
      _announcing = ExploreData.destinations[reachedNow - 1];
      _announce.forward(from: 0);
      HapticFeedback.mediumImpact();
    } else if (reachedNow < reachedBefore) {
      HapticFeedback.mediumImpact();
    } else if (crossedAStep) {
      HapticFeedback.selectionClick();
    }
  }

  void _select(Destination place) {
    setState(() {
      _selected = place;
      _showing = place;
    });
    _card.forward();
  }

  void _closeCard() {
    setState(() => _selected = null);
    _card.reverse();
  }

  /// Hand the route over to the app's own search, on the day the fare was
  /// quoted for — where the same flight is the day's cheapest at the same
  /// price.
  void _book(Destination place) {
    Navigator.of(context).push(
      SearchingRoute(
        query: TripQuery(
          from: ExploreData.home,
          to: MockData.airportFor(place.code)!,
          date: ExploreData.day,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final double bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final int reached = ExploreData.reachedBy(_budget);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // The page runs on the light canvas, so the clock, wifi and battery have
      // to come back to dark — home, which this opens over, paints its blue
      // panel to the top edge and inverts them.
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        body: AppBackground(
          child: Stack(
            children: [
              SafeArea(
                bottom: false,
                child: Column(
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(20, 6, 20, 0),
                      child: PageHeader(title: 'Explore'),
                    ),
                    const SizedBox(height: 20),
                    FadeInUp(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: _Headline(
                          budget: _budget,
                          toss: _toss,
                          tossPower: _tossPower,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Expanded(
                      child: FadeInUp(
                        order: 1,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          // Below centre, so the space the headline needs to
                          // breathe collects under it rather than being split
                          // evenly into two gaps that read as a mistake.
                          child: Align(
                            alignment: const Alignment(0, 0.45),
                            child: AspectRatio(
                              aspectRatio: ReachMap.aspectRatio,
                              child: Stack(
                                children: [
                                  Positioned.fill(
                                    child: ReachMap(
                                      budget: _budget,
                                      unlock: _unlock,
                                      selected: _selected,
                                      onSelect: _select,
                                    ),
                                  ),
                                  Positioned(
                                    left: 14,
                                    top: 14,
                                    child: _Announcement(
                                      place: _announcing,
                                      animation: _announce,
                                    ),
                                  ),
                                  Positioned(
                                    left: 14,
                                    bottom: 14,
                                    child: _ReachCount(reached: reached),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    FadeInUp(
                      order: 2,
                      child: DestinationStrip(
                        unlock: _unlock,
                        selected: _selected,
                        onSelect: _select,
                      ),
                    ),
                    const SizedBox(height: 6),
                    FadeInUp(
                      order: 3,
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          20,
                          0,
                          20,
                          bottomInset + 14,
                        ),
                        child: _BudgetControl(
                          budget: _budget,
                          onChanged: _dragBudget,
                          onJumpTo: _glideToBudget,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              _CardLayer(
                place: _showing,
                animation: _card,
                bottomInset: bottomInset,
                onClose: _closeCard,
                onBook: _book,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Where can \$1,500 take you?", with the coin.
class _Headline extends StatelessWidget {
  const _Headline({
    required this.budget,
    required this.toss,
    required this.tossPower,
  });

  final double budget;
  final int toss;
  final double tossPower;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'Where can',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.3,
            color: AppColors.inkMuted,
          ),
        ),
        const SizedBox(height: 2),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            // The figure and the rest of the sentence are one block that gives
            // way rather than two that fight: a long amount at a large text
            // scale shrinks the line instead of pushing the coin off the page.
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.bottomLeft,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      Fmt.money(budget, decimals: false),
                      style: const TextStyle(
                        fontSize: 38,
                        height: 1.08,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.9,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 9),
                    const Padding(
                      padding: EdgeInsets.only(bottom: 4),
                      child: Text(
                        'take you?',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.3,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: BudgetCoin(toss: toss, power: tossPower, size: 38),
            ),
          ],
        ),
        const SizedBox(height: 7),
        Text(
          'One-way fares from ${ExploreData.origin.city} · '
          '${Fmt.weekday(ExploreData.day)}, ${Fmt.dayMonth(ExploreData.day)}',
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
            letterSpacing: -0.05,
            color: AppColors.inkFaint,
          ),
        ),
      ],
    );
  }
}

/// The chip that drops in over the map when a new place comes into reach.
class _Announcement extends StatelessWidget {
  const _Announcement({required this.place, required this.animation});

  final Destination? place;
  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    final Destination? place = this.place;
    if (place == null) return const SizedBox.shrink();

    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        final double t = animation.value;
        // In quickly, hold, then out — one pass of the controller.
        final double opacity = t < 0.08
            ? t / 0.08
            : (t > 0.82 ? (1 - t) / 0.18 : 1);
        final double drop = Curves.easeOutBack.transform(
          (t / 0.16).clamp(0.0, 1.0),
        );
        return Opacity(
          opacity: opacity.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, (1 - drop) * -14),
            child: child,
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: AppColors.gold,
          borderRadius: BorderRadius.circular(100),
        ),
        child: Text(
          '${place.city} unlocked · ${Fmt.money(place.price, decimals: false)}',
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.1,
            color: AppColors.night,
          ),
        ),
      ),
    );
  }
}

/// How many places are in, sitting on the map's bottom corner.
class _ReachCount extends StatelessWidget {
  const _ReachCount({required this.reached});

  final int reached;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: AppColors.gold,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 7),
          Text(
            reached == 1 ? '1 destination' : '$reached destinations',
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.1,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _BudgetControl extends StatelessWidget {
  const _BudgetControl({
    required this.budget,
    required this.onChanged,
    required this.onJumpTo,
  });

  final double budget;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onJumpTo;

  @override
  Widget build(BuildContext context) {
    final TextStyle? label = Theme.of(context).textTheme.labelSmall;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Your budget', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        BudgetSlider(
          value: budget,
          min: ExploreData.minBudget,
          max: ExploreData.maxBudget,
          marks: [
            for (final Destination place in ExploreData.destinations)
              place.price,
          ],
          onChanged: onChanged,
          onJumpTo: onJumpTo,
        ),
        Row(
          children: [
            Text(
              Fmt.money(ExploreData.minBudget, decimals: false),
              style: label,
            ),
            const Spacer(),
            Text(
              Fmt.money(ExploreData.maxBudget, decimals: false),
              style: label,
            ),
          ],
        ),
      ],
    );
  }
}

/// The flight card and the wash behind it, both driven off one controller.
class _CardLayer extends StatelessWidget {
  const _CardLayer({
    required this.place,
    required this.animation,
    required this.bottomInset,
    required this.onClose,
    required this.onBook,
  });

  final Destination? place;
  final Animation<double> animation;
  final double bottomInset;
  final VoidCallback onClose;
  final ValueChanged<Destination> onBook;

  @override
  Widget build(BuildContext context) {
    final Destination? place = this.place;
    if (place == null) return const SizedBox.shrink();

    final Animation<double> eased = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );

    return Positioned.fill(
      child: Stack(
        children: [
          Positioned.fill(
            child: FadeTransition(
              opacity: eased,
              child: GestureDetector(
                onTap: onClose,
                behavior: HitTestBehavior.opaque,
                child: ColoredBox(color: AppColors.ink.withValues(alpha: 0.16)),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 1),
                end: Offset.zero,
              ).animate(eased),
              // Tapping a second pin swaps the card's face rather than
              // throwing the card away and bringing another one up.
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                switchInCurve: Curves.easeOutCubic,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, 0.06),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                layoutBuilder: (current, previous) => Stack(
                  alignment: Alignment.bottomCenter,
                  children: [...previous, ?current],
                ),
                child: FlightCard(
                  key: ValueKey(place.code),
                  place: place,
                  bottomInset: bottomInset,
                  onClose: onClose,
                  onBook: () => onBook(place),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
