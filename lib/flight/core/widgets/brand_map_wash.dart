import 'package:material_ui/material_ui.dart';

import 'world_map.dart';

/// The world, dotted across a brand-blue panel in white.
///
/// Run wider than the panel and hung past its bottom edge so the continents
/// carry on past all three sides rather than floating as a rectangle in the
/// middle of the blue, and lit from the right — clear of left-aligned type, so
/// a headline sits on the quiet half of the map and the busy half fills the
/// corner that would otherwise be dead space.
///
/// A soft glow sits under the dots. It is what stops the halftone reading as
/// a flat sticker: the panel appears lit behind the map, and the dots pick
/// that light up.
///
/// Returns a [Positioned], so it belongs directly in the panel's [Stack].
class BrandMapWash extends StatelessWidget {
  const BrandMapWash({super.key});

  /// Peak dot strength, at the lit side. Faint enough that white type stays
  /// clean over it — this is texture, not an illustration.
  static const double _peak = 0.26;

  /// Where the light falls, shared by the glow and the dots so the two agree.
  static const Alignment _focus = Alignment(0.56, 0.06);

  /// How far the map runs past the left and right edges.
  static const double _bleed = 22;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: -_bleed,
      right: -_bleed,
      bottom: -16,
      child: IgnorePointer(
        child: AspectRatio(
          aspectRatio: WorldMap.aspectRatio,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: _focus,
                radius: 0.85,
                colors: [
                  Colors.white.withValues(alpha: 0.07),
                  Colors.white.withValues(alpha: 0),
                ],
              ),
            ),
            child: WorldMap(
              color: Colors.white.withValues(alpha: _peak),
              focus: _focus,
            ),
          ),
        ),
      ),
    );
  }
}
