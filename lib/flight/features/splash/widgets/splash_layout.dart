import 'package:material_ui/material_ui.dart';

import '../../../core/app_brand.dart';
import 'flight_arc.dart';

/// The splash wordmark's face: the brand name in Playball.
///
/// A calligraphic script with the warmth of a storybook title and the poise
/// of the names once painted along airliner fuselages — legible at a glance,
/// characterful enough to be remembered. It is used here and nowhere else;
/// the rest of the app speaks in the theme's sans.
abstract final class SkywardWordmark {
  static const String fontFamily = 'Playball';

  /// The wordmark's size before text scaling, for a screen [width] — about
  /// 63 on a 393pt phone, 60 on a 375pt one.
  static double fontSizeFor(double width) => (width * 0.16).clamp(52.0, 66.0);

  /// Self-contained (`inherit: false`) so nothing in the theme can nudge the
  /// laid-out word away from the one [SplashLayout] measured.
  static TextStyle style(double fontSize) => TextStyle(
    inherit: false,
    fontFamily: fontFamily,
    fontSize: fontSize,
    color: Colors.white,
  );
}

/// Where everything on the splash sits on a given screen: the wordmark's box
/// and baseline, measured from the real laid-out text, and the [arc] flown
/// over it.
///
/// Measured rather than assumed so the plane takes off at the first letter
/// and lands at the last on every phone and at every text size.
@immutable
class SplashLayout {
  const SplashLayout({
    required this.fontSize,
    required this.em,
    required this.word,
    required this.baseline,
    required this.arc,
  });

  /// Lays the wordmark out for a screen of [size] at [textScaler].
  factory SplashLayout.of(Size size, TextScaler textScaler) {
    final double fontSize = SkywardWordmark.fontSizeFor(size.width);
    final double em = textScaler.scale(fontSize);
    final TextPainter painter = TextPainter(
      text: TextSpan(
        text: AppBrand.name,
        style: SkywardWordmark.style(fontSize),
      ),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
      maxLines: 1,
    )..layout();
    final Size box = painter.size;
    final double baselineInBox = painter.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );
    painter.dispose();

    // The word's ink centre sits about a third of an em above its baseline.
    // Put that a little above the middle of the screen — the arc above it
    // carries weight of its own, and a word dead centre reads as low.
    final double baseline = size.height * _wordCentre + 0.32 * em;

    // Centred on the composition rather than the text box: the last letter
    // overhangs its box and the light blooms off it to the right, so the
    // word steps a little left to balance them.
    final double left = (size.width - box.width) / 2 - 0.09 * em;

    final Rect word = Rect.fromLTWH(
      left,
      baseline - baselineInBox,
      box.width,
      box.height,
    );
    return SplashLayout(
      fontSize: fontSize,
      em: em,
      word: word,
      baseline: baseline,
      arc: SplashArc.over(word: word, baseline: baseline, em: em),
    );
  }

  /// The share of the screen's height the word's ink centre sits at.
  static const double _wordCentre = 0.47;

  /// The wordmark's size before text scaling, e.g. 62.9.
  final double fontSize;

  /// The wordmark's size after text scaling — the unit the arc is placed in.
  final double em;

  /// The wordmark's laid-out box, in screen coordinates.
  final Rect word;

  /// The wordmark's baseline, in screen coordinates.
  final double baseline;

  /// The flight over the word.
  final SplashArc arc;

  /// Where the tagline's top sits: clear of the wordmark's descender.
  double get taglineTop => baseline + 0.2 * em + 22;
}
