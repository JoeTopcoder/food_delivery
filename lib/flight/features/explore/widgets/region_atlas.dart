import 'dart:ui';

import '../../../models/models.dart';

/// The slab of the world the explorer flies over — the Gulf across to Japan,
/// Siberia down to Tasmania — and the coastlines drawn on it.
///
/// Land is held as simplified outlines in degrees rather than as a bitmap or a
/// baked mask, so the same data prints at any size and any grid: [landDots]
/// samples the outlines into a halftone the first time it is asked for, and
/// every panel after that reuses it. Coordinates are (longitude, latitude), the
/// order an [Offset] already reads in on screen.
///
/// The outlines are deliberately coarse. At the scale a phone shows a third of
/// the planet, a shoreline is three or four dots wide, so anything finer than
/// about a degree is thrown away by the sampling anyway.
class RegionAtlas {
  RegionAtlas._();

  // The window on the world, in degrees. Wide enough to hold Dubai and Sydney
  // in opposite corners with room for a pin and its label at each edge.
  static const double west = 44;
  static const double east = 162;
  static const double north = 48;
  static const double south = -42;

  static const double _lngSpan = east - west;
  static const double _latSpan = north - south;

  /// The aspect the box would have if a degree of longitude and a degree of
  /// latitude drew the same length. Panels are laid out near this, so the
  /// continents keep their shape.
  static double get aspectRatio => _lngSpan / _latSpan;

  /// A place in unit coordinates: 0,0 is the box's north-west corner, 1,1 its
  /// south-east. Multiply by a panel's size for pixels.
  static Offset unitOf(GeoPlace place) => unit(place.lat, place.lng);

  static Offset unit(double lat, double lng) =>
      Offset((lng - west) / _lngSpan, (north - lat) / _latSpan);

  /// Halftone cells across the box. A little over a degree each, which is as
  /// fine as a phone-width panel can resolve.
  static const int columns = 108;
  static const int rows = 82;

  static List<Offset>? _dots;

  /// Every land cell's centre, in the same unit coordinates as [unit].
  ///
  /// Sampled once and kept — the outlines never move, and point-in-polygon over
  /// nine thousand cells is not something to repeat on a drag.
  static List<Offset> get landDots => _dots ??= _sample();

  static List<Offset> _sample() {
    final List<_Shape> land = [
      for (final List<Offset> outline in _land) _Shape(outline),
    ];
    final List<_Shape> water = [
      for (final List<Offset> outline in _water) _Shape(outline),
    ];

    final List<Offset> dots = <Offset>[];
    for (int row = 0; row < rows; row++) {
      final double lat = north - (row + 0.5) / rows * _latSpan;
      for (int column = 0; column < columns; column++) {
        final double lng = west + (column + 0.5) / columns * _lngSpan;
        final bool onLand = land.any((shape) => shape.contains(lng, lat));
        if (!onLand) continue;
        if (water.any((shape) => shape.contains(lng, lat))) continue;
        dots.add(Offset((column + 0.5) / columns, (row + 0.5) / rows));
      }
    }
    return List<Offset>.unmodifiable(dots);
  }

  /// Coastlines. Anything running off the top or the west of the box is carried
  /// well past the edge so the fill has somewhere to close, rather than being
  /// cut on the boundary and leaking back over the sea.
  static const List<List<Offset>> _land = <List<Offset>>[
    _eurasia,
    _hornOfAfrica,
    _madagascar,
    _sriLanka,
    _sumatra,
    _java,
    _lesserSunda,
    _borneo,
    _sulawesi,
    _newGuinea,
    _luzon,
    _mindanao,
    _palawan,
    _taiwan,
    _hainan,
    _japan,
    _hokkaido,
    _australia,
    _tasmania,
  ];

  /// Inland seas the outlines above enclose, and which are not land.
  static const List<List<Offset>> _water = <List<Offset>>[_caspian];

  /// Arabia, India, the far east and everything behind them — one
  /// landmass, traced along its coast and closed off the top of the box.
  static const List<Offset> _eurasia = <Offset>[
    Offset(40, 14.5),
    Offset(44, 12.6),
    Offset(47, 13.6),
    Offset(50, 15),
    Offset(52.2, 16),
    Offset(55, 17.2),
    Offset(57.8, 19),
    Offset(59.8, 22.4),
    Offset(58.6, 23.5),
    Offset(56.6, 24.4),
    Offset(56.4, 26.1),
    Offset(55.9, 25.8),
    Offset(55.35, 25.4),
    Offset(54.6, 25),
    Offset(54, 24.4),
    Offset(52, 24.2),
    Offset(51.4, 24.5),
    Offset(51.2, 25.7),
    Offset(51.7, 26.1),
    Offset(50.9, 25.5),
    Offset(50.1, 26.6),
    Offset(49, 28.5),
    Offset(48.4, 30.1),
    Offset(50, 30),
    Offset(52.5, 28),
    Offset(56, 26.6),
    Offset(58, 25.4),
    Offset(61.6, 25.2),
    Offset(64.5, 25.4),
    Offset(67, 24.8),
    Offset(68.7, 23.7),
    Offset(70, 22),
    Offset(72.7, 20.8),
    Offset(72.8, 18.9),
    Offset(74, 15),
    Offset(75.8, 11.8),
    Offset(77.4, 8.1),
    Offset(79.5, 10.3),
    Offset(80.3, 13.1),
    Offset(81.2, 16.3),
    Offset(84.8, 19.1),
    Offset(87, 21.5),
    Offset(89.1, 21.7),
    Offset(90.6, 22.4),
    Offset(91.8, 22.3),
    Offset(92.5, 20.7),
    Offset(94.2, 18),
    Offset(94.4, 16),
    Offset(96.5, 16.2),
    Offset(97.6, 16.6),
    Offset(98.6, 12.2),
    Offset(99, 9.6),
    Offset(100.2, 6.4),
    Offset(100.6, 3.6),
    Offset(102.5, 1.8),
    Offset(103.6, 1.3),
    Offset(104.3, 2.9),
    Offset(103.5, 5.5),
    Offset(102.1, 6.3),
    Offset(101, 6.9),
    Offset(100.3, 9.5),
    Offset(100, 13.5),
    Offset(101.6, 12.6),
    Offset(103.5, 10.6),
    Offset(104.8, 8.6),
    Offset(106.7, 10.4),
    Offset(109.3, 11.9),
    Offset(109.5, 15.3),
    Offset(107.2, 17.4),
    Offset(106.6, 19),
    Offset(107, 20.8),
    Offset(108.5, 21.6),
    Offset(110.2, 21.1),
    Offset(112, 21.6),
    Offset(113.6, 22.2),
    Offset(116.7, 23.2),
    Offset(119.4, 25.4),
    Offset(120.6, 28),
    Offset(121.6, 29.5),
    Offset(121.9, 30.9),
    Offset(122.2, 31.6),
    Offset(121.2, 32),
    Offset(120.5, 34.2),
    Offset(119.1, 34.9),
    Offset(119.4, 37.1),
    Offset(122.6, 37.4),
    Offset(120.9, 38.7),
    Offset(118.3, 39.1),
    Offset(121.9, 39.7),
    Offset(124.2, 39.9),
    Offset(125.4, 39.6),
    Offset(126.1, 37.3),
    Offset(126.4, 34.6),
    Offset(129.1, 35.1),
    Offset(129.5, 37.6),
    Offset(128.4, 38.6),
    Offset(130.6, 42.3),
    Offset(131.9, 43.4),
    Offset(135.1, 43.4),
    Offset(137.5, 45.8),
    Offset(140.5, 48.8),
    Offset(141.5, 53),
    Offset(141, 60),
    Offset(120, 62),
    Offset(90, 62),
    Offset(60, 62),
    Offset(40, 62),
    Offset(40, 30),
  ];

  /// The Horn, at the box's western shoulder.
  static const List<Offset> _hornOfAfrica = <Offset>[
    Offset(40, 8),
    Offset(43, 11.5),
    Offset(45.5, 10.8),
    Offset(48.5, 11.5),
    Offset(51.4, 11.9),
    Offset(50.5, 10),
    Offset(47.5, 7),
    Offset(44, 4.5),
    Offset(41.5, 2),
    Offset(40, -1),
  ];

  /// Madagascar.
  static const List<Offset> _madagascar = <Offset>[
    Offset(49.5, -12.3),
    Offset(50.5, -15.5),
    Offset(49.5, -17),
    Offset(48.5, -20.5),
    Offset(47, -24.5),
    Offset(45.2, -25.6),
    Offset(43.5, -23.5),
    Offset(43.2, -21),
    Offset(44.5, -16.5),
    Offset(46.3, -15.7),
    Offset(48.5, -13.5),
  ];

  /// Sri Lanka.
  static const List<Offset> _sriLanka = <Offset>[
    Offset(79.8, 9.4),
    Offset(81.2, 8.5),
    Offset(81.9, 7),
    Offset(81.3, 6.1),
    Offset(80, 5.95),
    Offset(79.7, 7.8),
  ];

  /// Sumatra.
  static const List<Offset> _sumatra = <Offset>[
    Offset(95.3, 5.6),
    Offset(97.5, 5.2),
    Offset(98.9, 3.7),
    Offset(100.4, 2.2),
    Offset(102.3, 0.9),
    Offset(103.5, -0.7),
    Offset(104.6, -2.2),
    Offset(105.9, -5.9),
    Offset(104.6, -5.8),
    Offset(102.5, -4.6),
    Offset(100.4, -2.4),
    Offset(98.6, -0.5),
    Offset(97, 1.8),
    Offset(95.2, 4.6),
  ];

  /// Java.
  static const List<Offset> _java = <Offset>[
    Offset(105.2, -5.9),
    Offset(107, -5.9),
    Offset(110.5, -6.5),
    Offset(112.7, -7.2),
    Offset(114.4, -8.2),
    Offset(114.6, -8.75),
    Offset(112.5, -8.4),
    Offset(109.5, -7.8),
    Offset(106.5, -7.4),
    Offset(105.2, -6.9),
  ];

  /// Bali and the chain running east off it.
  static const List<Offset> _lesserSunda = <Offset>[
    Offset(114.9, -8.1),
    Offset(116.6, -8.2),
    Offset(119.3, -8.3),
    Offset(121, -8.4),
    Offset(123, -8.4),
    Offset(125.2, -8.2),
    Offset(127.3, -8.4),
    Offset(125.5, -9.5),
    Offset(123.5, -10.2),
    Offset(121.5, -9),
    Offset(119, -9.4),
    Offset(116.5, -9),
    Offset(115, -8.8),
  ];

  /// Borneo.
  static const List<Offset> _borneo = <Offset>[
    Offset(108.9, 1),
    Offset(109.6, 1.9),
    Offset(112.5, 3.2),
    Offset(114.6, 4.4),
    Offset(117.3, 4.3),
    Offset(118, 5.9),
    Offset(119.3, 5.4),
    Offset(118.9, 4.2),
    Offset(117.6, 3.2),
    Offset(117.6, 1),
    Offset(116.5, -1.2),
    Offset(116.3, -3.6),
    Offset(114.6, -4.2),
    Offset(112, -3.4),
    Offset(110.2, -2.9),
    Offset(109, -1),
  ];

  /// Sulawesi.
  static const List<Offset> _sulawesi = <Offset>[
    Offset(119.8, -5.6),
    Offset(119.3, -3.4),
    Offset(120, -2.6),
    Offset(120.8, -1),
    Offset(120.2, 0.5),
    Offset(121.5, 0.9),
    Offset(124.5, 1.5),
    Offset(125.2, 1.5),
    Offset(124, 0.4),
    Offset(121.8, -0.6),
    Offset(123.2, -1),
    Offset(124.5, -1.8),
    Offset(122.5, -3.4),
    Offset(121.3, -2.6),
    Offset(120.8, -4),
    Offset(120.6, -5.6),
  ];

  /// New Guinea.
  static const List<Offset> _newGuinea = <Offset>[
    Offset(130.9, -1.2),
    Offset(133, -0.9),
    Offset(135.5, -2),
    Offset(138, -2.3),
    Offset(141, -2.7),
    Offset(144.5, -3.9),
    Offset(146.5, -5.5),
    Offset(148.5, -6),
    Offset(150.8, -6.3),
    Offset(150.5, -9.6),
    Offset(148, -9.5),
    Offset(146, -8.1),
    Offset(143.5, -8.5),
    Offset(141, -8.3),
    Offset(138.5, -8.4),
    Offset(137.5, -5.5),
    Offset(135, -4.5),
    Offset(133.5, -3.5),
    Offset(132, -4.1),
    Offset(131, -2.9),
  ];

  /// Luzon.
  static const List<Offset> _luzon = <Offset>[
    Offset(120.5, 18.6),
    Offset(122.2, 18.4),
    Offset(122.3, 17),
    Offset(121.6, 15.3),
    Offset(122.2, 14.2),
    Offset(124.2, 13),
    Offset(123.5, 12.6),
    Offset(121.2, 13.8),
    Offset(120.2, 14.6),
    Offset(119.9, 16.4),
  ];

  /// The Visayas and Mindanao.
  static const List<Offset> _mindanao = <Offset>[
    Offset(122, 11.2),
    Offset(125.5, 11.5),
    Offset(126.5, 9),
    Offset(126.3, 6.4),
    Offset(124, 6),
    Offset(122, 6.9),
    Offset(121.9, 8.6),
    Offset(123.3, 9.7),
  ];

  /// Palawan.
  static const List<Offset> _palawan = <Offset>[
    Offset(117.2, 8.4),
    Offset(119.4, 10.8),
    Offset(119.9, 11.6),
    Offset(119, 10.5),
    Offset(117, 8.2),
  ];

  /// Taiwan.
  static const List<Offset> _taiwan = <Offset>[
    Offset(121, 25.3),
    Offset(122, 25),
    Offset(121, 22.6),
    Offset(120.1, 23),
    Offset(120.2, 24.6),
  ];

  /// Hainan.
  static const List<Offset> _hainan = <Offset>[
    Offset(109.1, 20.1),
    Offset(110.7, 20.1),
    Offset(111.1, 19.6),
    Offset(110.3, 18.2),
    Offset(108.7, 18.6),
    Offset(108.6, 19.6),
  ];

  /// Japan, south of the Tsugaru strait.
  static const List<Offset> _japan = <Offset>[
    Offset(140.4, 41.4),
    Offset(141.5, 41),
    Offset(141.9, 39.2),
    Offset(141, 38.3),
    Offset(140.9, 37),
    Offset(140.9, 35.7),
    Offset(139.8, 34.9),
    Offset(138.8, 34.6),
    Offset(137, 34.6),
    Offset(136.9, 34.2),
    Offset(135.4, 33.5),
    Offset(134.6, 33.5),
    Offset(134.2, 33.2),
    Offset(132.9, 32.8),
    Offset(131.9, 32.6),
    Offset(131.5, 31.4),
    Offset(130.6, 31),
    Offset(130.2, 31.5),
    Offset(129.6, 32.6),
    Offset(130.9, 33.9),
    Offset(131, 34.4),
    Offset(133, 34.4),
    Offset(135, 34.7),
    Offset(136.9, 36.2),
    Offset(138.5, 37.2),
    Offset(139.5, 38.5),
    Offset(140, 39.9),
    Offset(139.9, 41.2),
  ];

  /// Hokkaido.
  static const List<Offset> _hokkaido = <Offset>[
    Offset(140, 42),
    Offset(140.5, 43.3),
    Offset(141.6, 45.4),
    Offset(143, 44.3),
    Offset(145.3, 43.4),
    Offset(144.3, 42.9),
    Offset(141.6, 42.3),
  ];

  /// Australia.
  static const List<Offset> _australia = <Offset>[
    Offset(113.2, -22),
    Offset(114.1, -26.5),
    Offset(115, -31.5),
    Offset(115.7, -34.4),
    Offset(117.5, -35.1),
    Offset(120, -33.9),
    Offset(123.5, -33.9),
    Offset(126, -32.3),
    Offset(129, -31.6),
    Offset(132, -32),
    Offset(134, -32.7),
    Offset(135.5, -34.8),
    Offset(136.9, -35.3),
    Offset(138, -34),
    Offset(139.5, -35.6),
    Offset(141, -38.3),
    Offset(144.5, -38.4),
    Offset(146.5, -38.9),
    Offset(148.5, -37.8),
    Offset(150, -35.8),
    Offset(151.2, -34.6),
    Offset(151.35, -33.6),
    Offset(153.5, -28.5),
    Offset(153.2, -25.5),
    Offset(151, -23.5),
    Offset(149, -21),
    Offset(146.5, -19),
    Offset(145.5, -15),
    Offset(142.5, -10.7),
    Offset(141.6, -12.5),
    Offset(140, -17),
    Offset(137, -16),
    Offset(136.5, -12.5),
    Offset(132.6, -11.2),
    Offset(130.5, -12.5),
    Offset(129, -14.9),
    Offset(127, -13.9),
    Offset(124.5, -16.4),
    Offset(122, -16.5),
    Offset(121, -19.5),
    Offset(117.5, -20.5),
    Offset(114.9, -21.4),
  ];

  /// Tasmania, cut short by the bottom of the box.
  static const List<Offset> _tasmania = <Offset>[
    Offset(144.6, -40.7),
    Offset(148.3, -40.9),
    Offset(148, -43),
    Offset(145.5, -43.5),
    Offset(144.7, -42),
  ];

  /// The Caspian, which the coastline above would otherwise pave over.
  static const List<Offset> _caspian = <Offset>[
    Offset(47, 44.5),
    Offset(48.5, 46.7),
    Offset(51.5, 46.5),
    Offset(53.5, 45),
    Offset(53.8, 42),
    Offset(52.5, 39.5),
    Offset(53.5, 38),
    Offset(51, 36.7),
    Offset(49.5, 37.5),
    Offset(49, 40),
    Offset(50.5, 42),
  ];
}

/// A closed outline with its bounding box cached, so a cell far from a shape
/// costs four comparisons instead of a full crossing count.
class _Shape {
  _Shape(this.points)
    : minLng = points.map((p) => p.dx).reduce((a, b) => a < b ? a : b),
      maxLng = points.map((p) => p.dx).reduce((a, b) => a > b ? a : b),
      minLat = points.map((p) => p.dy).reduce((a, b) => a < b ? a : b),
      maxLat = points.map((p) => p.dy).reduce((a, b) => a > b ? a : b);

  final List<Offset> points;
  final double minLng;
  final double maxLng;
  final double minLat;
  final double maxLat;

  /// Ray casting: count the edges a ray east of the point crosses.
  bool contains(double lng, double lat) {
    if (lng < minLng || lng > maxLng || lat < minLat || lat > maxLat) {
      return false;
    }
    bool inside = false;
    for (int i = 0, j = points.length - 1; i < points.length; j = i++) {
      final Offset a = points[i];
      final Offset b = points[j];
      if ((a.dy > lat) == (b.dy > lat)) continue;
      if (lng < (b.dx - a.dx) * (lat - a.dy) / (b.dy - a.dy) + a.dx) {
        inside = !inside;
      }
    }
    return inside;
  }
}
