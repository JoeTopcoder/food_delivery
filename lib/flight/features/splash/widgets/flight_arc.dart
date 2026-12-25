import 'dart:math' as math;

import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';

/// When each part of the splash happens, as slices of its one clock (0..1).
///
/// One gesture, told in order: the name fades up out of the night, a small
/// plane takes off from the foot of its first letter and sweeps over the word
/// to its last, and where it lands the light blooms and settles. The slices
/// overlap so it reads as one movement rather than three cues — the plane
/// takes off while the name is still settling, so the flight follows the
/// name straight away instead of after a pause, and the bloom opens as the
/// plane slows into it.
///
/// At the default 3 s hold the windows land at roughly: name 0–0.9 s, flight
/// 0.36–1.76 s, bloom 1.64–2.54 s, tagline 1.76–2.36 s. The flight itself
/// keeps its unhurried 1.4 s; only its start comes sooner.
abstract final class SplashTimeline {
  /// The flat launch-screen midnight lifts off the gradient beneath it, so
  /// the hand-over from the native launch screen has no hard edge.
  static const (double, double) wake = (0.0, 0.14);

  /// The wordmark fades (and settles a few points) into place.
  static const (double, double) name = (0.0, 0.3);

  /// Take-off to touchdown along [SplashArc]: a 1.4 s flight at the default
  /// hold, taking off about a third of a second after the name starts up.
  static const (double, double) flight = (0.12, 0.587);

  /// The light at the end of the arc: it opens as the plane slows into it,
  /// peaks, and eases down to a resting glow that stays through the hold.
  static const (double, double) bloom = (0.547, 0.847);

  /// The quiet line under the name, once the flight has landed.
  static const (double, double) tagline = (0.587, 0.787);

  /// Where in [bloom] the light peaks before settling.
  static const double _bloomPeak = 0.3;

  /// How strong the resting glow is, relative to its peak. Reduced motion
  /// shows this straight away.
  static const SplashBloom restingBloom = (glow: 0.72, reach: 0.82);

  /// The flight's pace: a gentle take-off, an unhurried climb over the word
  /// and a long, slowing glide into the light — never a dash.
  static const Curve flightCurve = Cubic(0.42, 0, 0.28, 1);

  /// How far through [window] the clock is at [t], 0..1.
  static double phase((double, double) window, double t) {
    final (double begin, double end) = window;
    return ((t - begin) / (end - begin)).clamp(0.0, 1.0);
  }

  /// How far the launch midnight has lifted at [t]: 0 still covering, 1 gone.
  static double wakeAt(double t) =>
      Curves.easeOutCubic.transform(phase(wake, t));

  /// How far the wordmark has arrived at [t], 0..1.
  static double nameAt(double t) =>
      Curves.easeOutCubic.transform(phase(name, t));

  /// How much of the arc has been flown at [t], 0..1 of its length.
  static double flownAt(double t) => flightCurve.transform(phase(flight, t));

  /// The plane's opacity at [t]: it fades in on take-off and dissolves into
  /// the bloom as it lands, leaving only the trail and the light.
  static double planeAt(double t) {
    final double arriving = phase((flight.$1, flight.$1 + 0.035), t);
    final double landing = 1 - phase((0.557, 0.632), t);
    return math.min(arriving, landing);
  }

  /// The bloom at [t]: a quick swell to its peak, then a slow settle.
  static SplashBloom bloomAt(double t) {
    final double p = phase(bloom, t);
    if (p == 0) return (glow: 0, reach: 0);
    if (p < _bloomPeak) {
      final double k = Curves.easeOutCubic.transform(p / _bloomPeak);
      return (glow: k, reach: 0.45 + 0.65 * k);
    }
    final double k = Curves.easeInOutSine.transform(
      (p - _bloomPeak) / (1 - _bloomPeak),
    );
    return (
      glow: 1 - (1 - restingBloom.glow) * k,
      reach: 1.1 - (1.1 - restingBloom.reach) * k,
    );
  }

  /// How far the tagline has faded up at [t], 0..1.
  static double taglineAt(double t) =>
      Curves.easeOutCubic.transform(phase(tagline, t));
}

/// The light at the end of the arc: [glow] its brightness, [reach] its size,
/// both 0..1-ish (the peak overshoots 1 a little before settling).
typedef SplashBloom = ({double glow, double reach});

/// The flight the splash plane makes over the wordmark: a circular arc from
/// just below and left of the first letter, over the word, down to just right
/// of the last.
///
/// A true circle rather than a free curve because it is the shape of the
/// reference — a rainbow drawn over a name — and because it makes the plane
/// honest: equal steps of `t` are equal distances flown, the heading is
/// simply the radius turned a quarter, and the trail's colour can be laid
/// along it exactly with one sweep gradient.
///
/// Travel is clockwise on screen: left, up over the top, down to the right.
@immutable
class SplashArc {
  const SplashArc({
    required this.center,
    required this.radius,
    required this.startAngle,
    required this.sweep,
  }) : assert(sweep > 0 && sweep < 2 * math.pi);

  /// The circle through [start], [over] and [end].
  ///
  /// [over] is a point the arc must pass through on its way across — in
  /// practice, a little above the middle of the word.
  factory SplashArc.through({
    required Offset start,
    required Offset over,
    required Offset end,
  }) {
    final Offset center = _circumcentre(start, over, end);
    final double radius = (start - center).distance;
    final double a0 = (start - center).direction;
    final double a1 = (end - center).direction;
    // Clockwise from start to end — left, over the top, down to the right.
    final double sweep = (a1 - a0) % (2 * math.pi);
    return SplashArc(
      center: center,
      radius: radius,
      startAngle: a0,
      sweep: sweep,
    );
  }

  /// The arc over a laid-out wordmark.
  ///
  /// [word] is the text's layout box, [baseline] its baseline and [em] its
  /// font size after text scaling; everything is placed in [em]s from those,
  /// so the arc fits the word on any phone and at any text size.
  ///
  /// The offsets are tuned to the wordmark face: its first letter's foot
  /// sits on the baseline at the left of the box, and its last letter's
  /// ascender overhangs the right of the box by about an eighth of an em.
  factory SplashArc.over({
    required Rect word,
    required double baseline,
    required double em,
  }) {
    return SplashArc.through(
      // Take-off: tucked under the left of the first letter's foot.
      start: Offset(word.left - 0.16 * em, baseline + 0.05 * em),
      // Clear of the tallest ascender (~0.75 em) with air to spare.
      over: Offset(word.center.dx + 0.1 * em, baseline - 1.32 * em),
      // Touchdown: off the shoulder of the last letter, about ascender high.
      end: Offset(word.right + 0.34 * em, baseline - 0.74 * em),
    );
  }

  final Offset center;
  final double radius;

  /// Where the arc starts, in radians clockwise from +x (screen coordinates).
  final double startAngle;

  /// How far round the circle the arc runs, in radians, clockwise.
  final double sweep;

  /// Take-off.
  Offset get start => pointAt(0);

  /// Touchdown — where the light blooms.
  Offset get end => pointAt(1);

  /// The arc's angle at [t], 0..1 of its length.
  double angleAt(double t) => startAngle + sweep * t;

  /// The point [t] of the way along the arc, by length.
  Offset pointAt(double t) => center + Offset.fromDirection(angleAt(t), radius);

  /// The direction of travel at [t], in radians clockwise from +x — the
  /// radius turned a quarter turn forward.
  double headingAt(double t) => angleAt(t) + math.pi / 2;

  /// The highest point of the arc (smallest y on screen).
  double get top {
    // The circle's own top, if the arc passes it; otherwise the higher end.
    const double up = 3 * math.pi / 2;
    final double toTop = (up - startAngle) % (2 * math.pi);
    if (toTop <= sweep) return center.dy - radius;
    return math.min(start.dy, end.dy);
  }

  @override
  bool operator ==(Object other) =>
      other is SplashArc &&
      other.center == center &&
      other.radius == radius &&
      other.startAngle == startAngle &&
      other.sweep == sweep;

  @override
  int get hashCode => Object.hash(center, radius, startAngle, sweep);

  static Offset _circumcentre(Offset a, Offset b, Offset c) {
    final double d =
        2 *
        (a.dx * (b.dy - c.dy) + b.dx * (c.dy - a.dy) + c.dx * (a.dy - b.dy));
    final double a2 = a.dx * a.dx + a.dy * a.dy;
    final double b2 = b.dx * b.dx + b.dy * b.dy;
    final double c2 = c.dx * c.dx + c.dy * c.dy;
    return Offset(
      (a2 * (b.dy - c.dy) + b2 * (c.dy - a.dy) + c2 * (a.dy - b.dy)) / d,
      (a2 * (c.dx - b.dx) + b2 * (a.dx - c.dx) + c2 * (b.dx - a.dx)) / d,
    );
  }
}
