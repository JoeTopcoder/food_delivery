import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_fonts.dart';

/// The coin beside the headline figure. It hops, spins and lands every
/// time the budget moves.
///
/// Driven by a small physics loop rather than a curve played from the top: a
/// drag fires a step every few dozen milliseconds, and a curve restarted that
/// often never gets off the ground — it reads as a twitch, and the reset frame
/// snaps the coin back to face-on mid-flip. An impulse added to a falling body
/// does not care how often it arrives. Nudge the slider and the coin ticks
/// over; sweep it and the coin bounces along in front of the number.
///
/// The loop stops itself the moment the coin is down, still and facing front,
/// so nothing is left ticking behind the screen.
class BudgetCoin extends StatefulWidget {
  const BudgetCoin({
    super.key,
    required this.toss,
    this.power = 0.55,
    this.size = 34,
  });

  /// Bump this to throw the coin. Its value carries no meaning — only that it
  /// changed.
  final int toss;

  /// How hard, 0..1. A step along the slider is a light tap; a destination
  /// coming into reach is the full throw.
  final double power;

  final double size;

  /// Headroom the coin needs above its resting place at full power, so a
  /// parent can leave space rather than have the hop overlap the line above.
  static double clearanceFor(double size) => size * 1.15;

  @override
  State<BudgetCoin> createState() => _BudgetCoinState();
}

class _BudgetCoinState extends State<BudgetCoin>
    with SingleTickerProviderStateMixin {
  /// Downward pull, in logical pixels per second squared.
  static const double _gravity = 2900;

  /// Take-off speed at full power.
  static const double _launch = 470;

  /// How much of the landing speed a bounce gives back.
  static const double _restitution = 0.4;

  /// Below this the coin has stopped bouncing and is simply rattling.
  static const double _settleSpeed = 45;

  /// Turn rate in the air at full power, radians per second.
  static const double _spin = 21;

  /// Built up front rather than on the first throw: a `late final` created
  /// lazily would be created *by* [dispose] on a coin nobody ever tossed, and
  /// [createTicker] cannot run against a widget already on its way out.
  late final Ticker _ticker;

  /// Height above the resting line, and the speed it is climbing at.
  double _height = 0;
  double _speed = 0;

  /// Rotation about the coin's vertical axis. Not wrapped: the ease back to
  /// face-on at rest needs to know which way it was turning.
  double _angle = 0;
  double _spinRate = 0;

  /// Landing squash, 1 on impact and decaying from there.
  double _squash = 0;

  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_frame);
  }

  @override
  void didUpdateWidget(BudgetCoin old) {
    super.didUpdateWidget(old);
    if (widget.toss != old.toss) _throw(widget.power.clamp(0.0, 1.0));
  }

  void _throw(double power) {
    // Only a coin on or near the ground can push off; one already flying just
    // keeps the spin it has, so a fast drag reads as one long bounce rather
    // than a coin being yanked upwards over and over.
    final double speed = _launch * power;
    if (_height <= widget.size * 0.22 || _speed < speed * 0.5) {
      _speed = math.max(_speed, speed);
      _spinRate = math.max(_spinRate, _spin * power);
    }
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _frame(Duration elapsed) {
    // Clamped, so a dropped frame does not fire the coin through the headline.
    final double dt = math
        .min((elapsed - _last).inMicroseconds / 1e6, 1 / 30)
        .toDouble();
    _last = elapsed;
    if (dt <= 0) return;

    // Gravity only pulls on a coin that is off the ground or still moving. Let
    // it pull on a resting one and every frame lands at the speed one frame of
    // falling builds up, which is enough to bounce it again — for ever.
    if (_height > 0 || _speed != 0) {
      _speed -= _gravity * dt;
      _height += _speed * dt;

      if (_height <= 0) {
        _height = 0;
        _squash = math.min(1, _speed.abs() / 340);
        _speed = _speed.abs() < _settleSpeed ? 0 : -_speed * _restitution;
        if (_speed == 0) _spinRate = 0;
      }

      _angle += _spinRate * dt;
    }
    _squash *= math.exp(-9 * dt);

    if (_height == 0 && _speed == 0) {
      // Down and still: turn the last of the way onto a face rather than
      // resting edge-on or backwards.
      final double face =
          (_angle / (2 * math.pi)).roundToDouble() * 2 * math.pi;
      _angle += (face - _angle) * (1 - math.exp(-14 * dt));
      if ((face - _angle).abs() < 0.004 && _squash < 0.004) {
        _angle = face;
        _squash = 0;
        _ticker.stop();
      }
    }

    setState(() {});
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Stretched going up, squashed on impact — the two together are what sell
    // a coin as something with weight.
    final double stretch = (_speed.abs() / 900).clamp(0.0, 0.16);
    final double scaleY = 1 + stretch - _squash * 0.26;
    final double scaleX = 1 - stretch * 0.7 + _squash * 0.2;

    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Transform.translate(
        offset: Offset(0, -_height),
        child: Transform(
          alignment: Alignment.bottomCenter,
          transform: Matrix4.diagonal3Values(scaleX, scaleY, 1),
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              // A touch of perspective, so the coin turns rather than simply
              // narrowing.
              ..setEntry(3, 2, 0.0016)
              ..rotateY(_angle),
            child: CustomPaint(
              painter: _CoinPainter(showingBack: math.cos(_angle) < 0),
            ),
          ),
        ),
      ),
    );
  }
}

/// The coin standing still — the same mark, for anywhere that wants it without
/// the physics behind it.
class CoinMark extends StatelessWidget {
  const CoinMark({super.key, this.size = 34});

  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: const CustomPaint(painter: _CoinPainter(showingBack: false)),
  );
}

/// Heads carries the currency, tails an aircraft.
class _CoinPainter extends CustomPainter {
  const _CoinPainter({required this.showingBack});

  final bool showingBack;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset centre = size.center(Offset.zero);
    final double radius = size.shortestSide / 2;
    final Rect disc = Rect.fromCircle(center: centre, radius: radius);

    canvas
      ..drawCircle(
        centre,
        radius,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(-0.35, -0.4),
            radius: 1.05,
            colors: [AppColors.goldLift, AppColors.gold, AppColors.goldDeep],
            stops: [0, 0.55, 1],
          ).createShader(disc),
      )
      ..drawCircle(
        centre,
        radius - 0.7,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = AppColors.goldDeep.withValues(alpha: 0.5),
      )
      ..drawCircle(
        centre,
        radius * 0.74,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = AppColors.goldLift.withValues(alpha: 0.55),
      );

    canvas.save();
    // The face is behind the disc on the back half of a turn, so flip it back
    // the right way round before it is drawn.
    if (showingBack) {
      canvas
        ..translate(centre.dx, centre.dy)
        ..scale(-1, 1)
        ..translate(-centre.dx, -centre.dy);
    }
    if (showingBack) {
      _paintPlane(canvas, centre, radius);
    } else {
      _paintMark(canvas, centre, radius);
    }
    canvas.restore();
  }

  void _paintMark(Canvas canvas, Offset centre, double radius) {
    final TextPainter mark = TextPainter(
      text: TextSpan(
        text: '\$',
        style: TextStyle(
          // Painted straight onto the canvas, with no theme overhead to
          // inherit the app's face from.
          fontFamily: AppFonts.sans,
          fontSize: radius,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
          color: AppColors.goldDeep,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    mark.paint(canvas, centre - mark.size.center(Offset.zero));
  }

  void _paintPlane(Canvas canvas, Offset centre, double radius) {
    final Paint ink = Paint()..color = AppColors.goldDeep;
    final double s = radius * 0.62;
    // A paper-plane silhouette, nose up.
    final Path plane = Path()
      ..moveTo(centre.dx, centre.dy - s)
      ..lineTo(centre.dx + s * 0.78, centre.dy + s * 0.72)
      ..lineTo(centre.dx, centre.dy + s * 0.34)
      ..lineTo(centre.dx - s * 0.78, centre.dy + s * 0.72)
      ..close();
    canvas.drawPath(plane, ink);
  }

  @override
  bool shouldRepaint(_CoinPainter old) => old.showingBack != showingBack;
}
