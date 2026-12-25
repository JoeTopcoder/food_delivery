import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../features/splash/widgets/flight_arc.dart';
import '../../features/splash/widgets/flight_arc_painter.dart';
import '../../features/splash/widgets/splash_layout.dart';
import '../app_brand.dart';

/// The app's mark, small — the splash's wordmark and flight, drawn live with
/// nothing behind them: "Skyward" in its script, the glowing arc over it and
/// the light where the arc lands, straight on the bar's own blue. The tab
/// bars lead with it where a pushed screen has its back arrow.
///
/// Drawn by the splash's own code rather than shown as a picture, so it is
/// crisp at any size and is the splash, not a copy of it.
///
/// The box is laid out so the *word* sits at its vertical centre — centred
/// in a bar, the name lines up with the bar's title and the arc rises above
/// it, the way the splash composes them.
class AppIconMark extends StatelessWidget {
  const AppIconMark({super.key, this.fontSize = 22});

  /// The wordmark's size. A logo, so it ignores text scaling.
  final double fontSize;

  /// How much heavier than the splash the trail and glow are drawn, so they
  /// survive at bar size — the app icon's own weighting.
  static const double _flightWeight = 1.35;

  /// A hairline outline round the script, in ems, giving its thin strokes
  /// enough body at this size.
  static const double _wordStroke = 0.012;

  @override
  Widget build(BuildContext context) {
    final double em = fontSize;
    final TextStyle face = SkywardWordmark.style(em);
    final TextPainter painter = TextPainter(
      text: TextSpan(text: AppBrand.name, style: face),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
      maxLines: 1,
    )..layout();
    final Size box = painter.size;
    final double baselineInBox = painter.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );
    painter.dispose();

    // Room round the word for the flight: the arc takes off a little left of
    // the first letter, climbs about 1.4 em over the baseline, and lands with
    // its light off the last letter's shoulder.
    final double left = 0.22 * em;
    final double right = 0.95 * em;
    final double arcTop = 1.32 * em + 0.14 * em * _flightWeight;

    // The word's ink centre sits about a third of an em above its baseline;
    // the box is made symmetric about it so centring the box centres the
    // word, whatever the arc above adds.
    final double above = math.max(arcTop, baselineInBox) - 0.32 * em;
    final double below = box.height - baselineInBox + 0.32 * em;
    final double half = math.max(above, below);
    final double baseline = half + 0.32 * em;

    final Rect word = Rect.fromLTWH(
      left,
      baseline - baselineInBox,
      box.width,
      box.height,
    );
    final Size size = Size(left + box.width + right, 2 * half);

    return Semantics(
      label: AppBrand.name,
      image: true,
      child: SizedBox.fromSize(
        size: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: SplashFlightPainter(
                  progress: kAlwaysCompleteAnimation,
                  arc: SplashArc.over(word: word, baseline: baseline, em: em),
                  em: em * _flightWeight,
                  still: true,
                ),
              ),
            ),
            Positioned.fromRect(
              rect: word,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  _word(
                    face.copyWith(
                      foreground: Paint()
                        ..style = PaintingStyle.stroke
                        ..strokeJoin = StrokeJoin.round
                        ..strokeWidth = 2 * _wordStroke * em
                        ..color = Colors.white,
                    ),
                  ),
                  _word(face),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _word(TextStyle style) => Text(
    AppBrand.name,
    maxLines: 1,
    softWrap: false,
    overflow: TextOverflow.visible,
    textScaler: TextScaler.noScaling,
    style: style,
  );
}
