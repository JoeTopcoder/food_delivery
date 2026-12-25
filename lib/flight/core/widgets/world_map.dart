import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// A world map drawn as a graduated halftone.
///
/// The land mask is baked in as [land] — one character per cell, sampled off
/// `assets/flight/images/map.png` — rather than the bitmap being drawn directly. That
/// asset is only 404px across, so stretching it to fill a phone-width header
/// goes soft; dots have no resolution to lose, take a colour cleanly, and read
/// as a deliberate pattern rather than a picture someone blew up.
///
/// Dots are not uniform. They swell and brighten towards [focus] and thin away
/// to almost nothing at the far edges, so the map reads as lit from one side
/// and dissolves into its background instead of stopping dead at the edge of
/// its box — an even grid of identical dots looks like a texture swatch, and a
/// hard rectangular edge is what gives it away.
///
/// Fills whatever box it is given, so wrap it in an [AspectRatio] of
/// [aspectRatio] unless you actually want the world squashed.
class WorldMap extends StatelessWidget {
  const WorldMap({
    super.key,
    this.color = Colors.white,
    this.dotScale = 0.4,
    this.focus = const Alignment(0.34, -0.2),
    this.reach = 0.72,
  });

  /// Colour of the dots at [focus]. Its alpha is the map's peak strength;
  /// everything else is scaled down from there.
  final Color color;

  /// Dot radius at [focus], as a fraction of the cell. Much past 0.4 and
  /// neighbouring dots touch, and the map closes up into a silhouette.
  final double dotScale;

  /// Where the map is brightest, in the usual -1..1 [Alignment] space.
  final Alignment focus;

  /// How far the light carries, as a fraction of the box's long side.
  final double reach;

  /// Land, one row per line, `#` where there is any.
  static const List<String> land = <String>[
    '.................#####...#####..............................................',
    '...............#################.......................#....................',
    '.............##################.......##................##..................',
    '..........###...###..##########..........................##.................',
    '.........###..#####....########................#.....#######.....#..........',
    '.........###########....#######................#..##################........',
    '##############.###.##...######.........#####...###########################..',
    '##################..##..####...#......######################################',
    '##################.###...##....#.....#####################################..',
    '###############....##....#..........###.#############################.##....',
    '..#....##########..###............#..##.##########################...##.....',
    '........###############..........###.#############################...#......',
    '........################...........###############################..........',
    '.........#############.............###############################..........',
    '.........############.............########..##.##################.#.........',
    '.........###########.............###....######.################.............',
    '..........#########...............####....####################.###..........',
    '..........########...............#############################..............',
    '...........####.................##############################..............',
    '.............##.................################..###########...............',
    '.............####...#...........################...###..##..................',
    '................##..............##############.....##...###.................',
    '...................####.........###############.....#.......................',
    '...................######........#############...........#..#...............',
    '..................#######............########............#.##...............',
    '..................##########..........######.............#.#.#..###.........',
    '...................#########..........######.....................##.........',
    '...................########...........######...................##...........',
    '....................#######...........######.#................#####.........',
    '....................#######...........#####..#..............########........',
    '....................#####..............####.................#########.......',
    '....................#####..............###..................#########.......',
    '....................####................#...................##...###........',
    '....................###...........................................#......#..',
    '....................##..................................................#...',
    '...................##.......................................................',
    '...................##.......................................................',
    '....................#.......................................................',
  ];

  static int get columns => land.first.length;

  static double get aspectRatio => columns / land.length;

  /// Distant land is dimmed to this much of [color]'s alpha rather than to
  /// nothing — the far continents should recede, not go missing.
  static const double _floor = 0.14;

  /// And shrunk to this much of [dotScale].
  static const double _minScale = 0.34;

  /// Falloff is quantised into this many steps so the whole map costs a
  /// handful of draw calls instead of one per dot. Past about eight the
  /// banding is invisible anyway.
  static const int bands = 8;

  /// Brightness at [distance] from the focus, where distance is already
  /// divided by the reach. Smoothstepped, so the map fades out of the panel
  /// rather than running into a visible ring.
  static double falloff(double distance) {
    final double t = (1 - distance).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _WorldMapPainter(color, dotScale, focus, reach),
    );
  }
}

class _WorldMapPainter extends CustomPainter {
  const _WorldMapPainter(this.color, this.dotScale, this.focus, this.reach);

  final Color color;
  final double dotScale;
  final Alignment focus;
  final double reach;

  static const int _hash = 0x23; // '#'

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final double cellWidth = size.width / WorldMap.columns;
    final double cellHeight = size.height / WorldMap.land.length;
    final double cell = math.min(cellWidth, cellHeight);

    final Offset lit = focus.alongSize(size);
    final double carry = size.longestSide * reach;

    // Bucket every dot by how lit it is, so each band can be laid down in one
    // call at its own size and alpha.
    final List<List<Offset>> bands = List<List<Offset>>.generate(
      WorldMap.bands,
      (_) => <Offset>[],
      growable: false,
    );
    for (int y = 0; y < WorldMap.land.length; y++) {
      final String row = WorldMap.land[y];
      for (int x = 0; x < row.length; x++) {
        if (row.codeUnitAt(x) != _hash) continue;
        final Offset at = Offset((x + 0.5) * cellWidth, (y + 0.5) * cellHeight);
        final double t = WorldMap.falloff((at - lit).distance / carry);
        bands[(t * (WorldMap.bands - 1)).round()].add(at);
      }
    }

    for (int i = 0; i < bands.length; i++) {
      if (bands[i].isEmpty) continue;
      final double t = i / (WorldMap.bands - 1);
      canvas.drawPoints(
        ui.PointMode.points,
        bands[i],
        Paint()
          ..color = color.withValues(
            alpha: color.a * ui.lerpDouble(WorldMap._floor, 1, t)!,
          )
          ..strokeCap = StrokeCap.round
          ..strokeWidth =
              cell * dotScale * 2 * ui.lerpDouble(WorldMap._minScale, 1, t)!,
      );
    }
  }

  @override
  bool shouldRepaint(_WorldMapPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.dotScale != dotScale ||
      oldDelegate.focus != focus ||
      oldDelegate.reach != reach;
}
