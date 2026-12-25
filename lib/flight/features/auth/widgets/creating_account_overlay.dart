import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:lottie/lottie.dart';

import '../../../core/theme/app_colors.dart';

/// The hold between tapping Create Account and the app opening.
///
/// It is a short story rather than a spinner, and it runs in two acts. First
/// the form frosts over into deep space and the astronaut drifts there while
/// the caption walks the user through what is being done — three lines, one
/// per third of the wait, ending on the reason they signed up at all. Then the
/// work lands: the astronaut clears, the tick bursts in, and the account is
/// named back to its new owner before [onDone] hands over to the app.
///
/// Two controllers rather than one. The wait and the payoff are different
/// lengths of time and different feelings, and splitting them means the
/// celebration can be tuned without stretching the wait in front of it.
///
/// Meant to be dropped into a [Stack] under a [Positioned.fill]: the blur
/// works on whatever has been painted beneath it.
class CreatingAccountOverlay extends StatefulWidget {
  const CreatingAccountOverlay({
    super.key,
    required this.name,
    required this.onDone,
    this.work = const Duration(milliseconds: 3600),
    this.celebrate = const Duration(milliseconds: 1600),
  });

  /// Who the account was made for. Greeted by name once it lands, so the hold
  /// pays off with something only this run could have said.
  final String name;

  /// Fired once the celebration has played out.
  final VoidCallback onDone;

  /// The wait itself — the astronaut's whole composition is fitted to it.
  final Duration work;

  /// The tick, the greeting, and the beat of stillness after them.
  final Duration celebrate;

  static const String asset = 'assets/flight/images/Space Man.json';
  static const String successAsset = 'assets/flight/images/success.json';

  /// What the user is told, in order. One line per third of [work], each a
  /// plain statement of what is happening rather than a percentage.
  static const List<(String, String)> captions = <(String, String)>[
    ('Creating your account', 'Setting up your traveller profile'),
    ('Packing your boarding pass', 'Almost ready for take-off'),
    ('Travel around the world', 'Your next adventure starts here'),
  ];

  /// Which of the three lines belongs to a given point in the wait.
  static int captionAt(double progress) =>
      (progress * captions.length).floor().clamp(0, captions.length - 1);

  /// Where the astronaut's composition is let go.
  ///
  /// It is built to loop, so it ends on a colour sweep drawing the window
  /// shut — a full disc of saturated bands, which is exactly where the success
  /// badge is about to grow, and two filled discs crossing at half opacity
  /// read as one muddy shape. Stopping short leaves the wait resting on the
  /// starfield and the badge lands on something quiet. The sweep that opens
  /// the composition is kept: it has the window opening as the glass forms.
  static const double astronautTo = 0.74;

  /// Where the success composition is picked up, on the play head the file
  /// itself defines.
  ///
  /// It opens on a grey ring drawing itself — a second wait, laid on after the
  /// wait is over, and half a second of very nearly empty screen. The burst
  /// that ring resolves into starts at frame 50 of the 25-to-69 the file
  /// plays, and that is where this comes in.
  static const double markFrom = (50 - 25) / (69 - 25);

  /// Slice of [celebrate] the burst is fitted to.
  ///
  /// The rest is stillness — the beat that lets the greeting be read before
  /// the app takes the screen.
  static const double markSlice = 0.4;

  /// Slice of [work] the glass forms over.
  static const double _frostIn = 0.13;

  static const double _blur = 18;

  /// The box the composition is fitted into. Fixed, so the column does not
  /// jump when the composition finishes decoding.
  static const double _box = 240;

  @override
  State<CreatingAccountOverlay> createState() => _CreatingAccountOverlayState();
}

class _CreatingAccountOverlayState extends State<CreatingAccountOverlay>
    with TickerProviderStateMixin {
  // A hold is a wait, not an ornament: reduced-motion settings shorten
  // decorative animations to a twentieth, which here would flash the whole
  // story up and tear it away again inside a frame.
  late final AnimationController _work =
      AnimationController(
        vsync: this,
        duration: widget.work,
        animationBehavior: AnimationBehavior.preserve,
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          HapticFeedback.mediumImpact();
          _celebrate.forward();
        }
      });

  late final AnimationController _celebrate =
      AnimationController(
        vsync: this,
        duration: widget.celebrate,
        animationBehavior: AnimationBehavior.preserve,
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed) widget.onDone();
      });

  late final Animation<double> _astronaut = Tween<double>(
    begin: 0,
    end: CreatingAccountOverlay.astronautTo,
  ).animate(_work);

  /// The success composition's own clock: the burst, near enough its designed
  /// speed, run off the front of the celebration and then held.
  late final CurvedAnimation _markCurve = CurvedAnimation(
    parent: _celebrate,
    curve: const Interval(0, CreatingAccountOverlay.markSlice),
  );

  late final Animation<double> _mark = Tween<double>(
    begin: CreatingAccountOverlay.markFrom,
    end: 1,
  ).animate(_markCurve);

  @override
  void initState() {
    super.initState();
    _work.forward();
  }

  @override
  void dispose() {
    _markCurve.dispose();
    _work.dispose();
    _celebrate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge(<Listenable>[_work, _celebrate]),
      builder: (context, _) {
        final double frost = Curves.easeOut.transform(
          (_work.value / CreatingAccountOverlay._frostIn).clamp(0.0, 1.0),
        );
        final double landed = _celebrate.value;

        // The two acts overlap by a hair: the astronaut is on its way out
        // before the tick is in, so the swap reads as one move rather than as
        // one panel waiting for another to finish.
        final double working = 1 - (landed / 0.16).clamp(0.0, 1.0);
        final double arrived = ((landed - 0.05) / 0.21).clamp(0.0, 1.0);

        return AbsorbPointer(
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(
              sigmaX: CreatingAccountOverlay._blur * frost,
              sigmaY: CreatingAccountOverlay._blur * frost,
            ),
            child: ColoredBox(
              // Deep space rather than a dimming scrim: the form stays
              // legible behind the glass, so the hold reads as the app
              // working on the thing that was just filled in.
              color: AppColors.space.withValues(alpha: 0.88 * frost),
              // Handed to a bare route as often as it is dropped into a page,
              // and text outside a [Material] falls back to the framework's
              // debug style — wrong font, yellow underline. This is what keeps
              // it in the app's own type.
              child: Material(
                type: MaterialType.transparency,
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    if (working > 0)
                      Opacity(
                        opacity: frost * working,
                        child: _WorkingAct(
                          work: _astronaut,
                          progress: _work.value,
                          // Only the panel leaving shrinks away, so the badge
                          // that replaces it can grow into the same spot.
                          scale: 0.9 + 0.1 * working,
                        ),
                      ),
                    if (arrived > 0)
                      Opacity(
                        opacity: arrived,
                        child: _ArrivedAct(
                          name: widget.name,
                          mark: _mark,
                          progress: landed,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Act one: the astronaut, and the caption that walks the wait.
class _WorkingAct extends StatelessWidget {
  const _WorkingAct({
    required this.work,
    required this.progress,
    required this.scale,
  });

  /// The wait, handed straight to the composition to seek by.
  final Animation<double> work;

  /// [work]'s current value, read once so the whole act is laid out off one
  /// frame's worth of it.
  final double progress;

  final double scale;

  @override
  Widget build(BuildContext context) {
    final (String title, String subtitle) = CreatingAccountOverlay
        .captions[CreatingAccountOverlay.captionAt(progress)];

    return Center(
      child: Transform.scale(
        scale: scale,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SizedBox.square(
              dimension: CreatingAccountOverlay._box,
              child: Lottie.asset(
                CreatingAccountOverlay.asset,
                // Driven by the wait itself, so the composition is a clock the
                // user can read rather than a loop with a seam in it — and its
                // own colour sweeps land where they are wanted: one opening
                // the window as the glass forms, one drawing it shut again as
                // the tick takes the frame.
                controller: work,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
            const SizedBox(height: 26),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: _Caption(title: title, subtitle: subtitle),
            ),
          ],
        ),
      ),
    );
  }
}

/// The line under the astronaut, swapped a third of the way and two thirds of
/// the way through the wait.
///
/// Floored rather than fixed: the three captions are different lengths and a
/// free-standing block would walk about as they change, but a hard height
/// clips the moment a line wraps — which it will do on a narrow phone at the
/// largest text scale the app allows.
class _Caption extends StatelessWidget {
  const _Caption({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  static const double minHeight = 54;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: minHeight),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 460),
        switchInCurve: const Interval(0.42, 1, curve: Curves.easeOutCubic),
        switchOutCurve: const Interval(0.5, 1, curve: Curves.easeIn),
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position:
                Tween<Offset>(
                  begin: const Offset(0, 0.4),
                  end: Offset.zero,
                ).animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: const Interval(0.42, 1, curve: Curves.easeOutCubic),
                  ),
                ),
            child: child,
          ),
        ),
        // Both lines change together, so they cross-fade as one block.
        child: Column(
          key: ValueKey<String>(title),
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                letterSpacing: -0.05,
                color: Colors.white.withValues(alpha: 0.62),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Act two: the tick, and the account named back to whoever just made it.
///
/// The mark is the success composition rather than anything drawn here — it
/// arrives with its own overshoot, so nothing is scaled on top of it. Doing
/// both would land the pop twice.
class _ArrivedAct extends StatelessWidget {
  const _ArrivedAct({
    required this.name,
    required this.mark,
    required this.progress,
  });

  final String name;

  /// The success composition's clock.
  final Animation<double> mark;

  /// How far through the celebration, 0 to 1.
  final double progress;

  /// Sized off the astronaut's box rather than the tick's own artwork: the
  /// composition throws its sparks well outside the badge, and matching the
  /// badge would land the swap on a mark half again too big.
  static const double _box = 176;

  @override
  Widget build(BuildContext context) {
    final double text = Curves.easeOutCubic.transform(
      ((progress - 0.34) / 0.28).clamp(0.0, 1.0),
    );

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox.square(
            dimension: _box,
            child: Lottie.asset(
              CreatingAccountOverlay.successAsset,
              controller: mark,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
          const SizedBox(height: 22),
          Opacity(
            opacity: text,
            child: Transform.translate(
              offset: Offset(0, 12 * (1 - text)),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const Text(
                    'Account created',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.4,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    name.isEmpty ? 'Welcome aboard' : 'Welcome aboard, $name',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                      letterSpacing: -0.05,
                      color: Colors.white.withValues(alpha: 0.66),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
