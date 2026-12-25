import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../../models/models.dart';

/// How big one cabin class's seats are, and how far apart.
///
/// Economy is the dense cabin: a narrow seat, a short pitch. Business and
/// first sit in the same two-by-two layout but on a wider, deeper seat with
/// more room in front of it — the difference a traveller sees first.
@immutable
class CabinGeometry {
  const CabinGeometry({
    required this.seatWidth,
    required this.seatHeight,
    required this.pairGap,
    required this.aisle,
    required this.wall,
    required this.legroom,
    required this.extraLegroom,
    this.premium = false,
  });

  /// One seat, wall to aisle.
  final double seatWidth;

  /// One seat, cushion front to the back of the backrest.
  final double seatHeight;

  /// Between the two seats of a pair — one shared armrest's width.
  final double pairGap;

  /// The walkway down the middle, which the row numbers sit in.
  final double aisle;

  /// From the skin to the window seat: the wall, with the windows in it.
  final double wall;

  /// Between one row's cushions and the backs in front of them.
  final double legroom;

  /// What an extra-legroom row has on top of [legroom].
  final double extraLegroom;

  /// Recliners with a leg rest, rather than economy's upright seat.
  final bool premium;

  static const CabinGeometry economy = CabinGeometry(
    seatWidth: 40,
    seatHeight: 42,
    pairGap: 4,
    aisle: 38,
    wall: 22,
    legroom: 10,
    extraLegroom: 18,
  );

  static const CabinGeometry business = CabinGeometry(
    seatWidth: 50,
    seatHeight: 62,
    pairGap: 8,
    aisle: 32,
    wall: 20,
    legroom: 18,
    extraLegroom: 14,
    premium: true,
  );

  static CabinGeometry of(CabinClass cabin) =>
      cabin == CabinClass.economy ? economy : business;

  double get pairWidth => seatWidth * 2 + pairGap;

  /// The fuselage, skin to skin.
  double get hullWidth => wall * 2 + pairWidth * 2 + aisle;
}

/// Where everything in one section of the cabin sits, top to bottom.
///
/// The painter that draws the aircraft and the widgets laid over it both
/// read the one layout, so a window is always level with its row and a wing
/// always beside the rows over it.
///
/// A section opens at the nose when it is the first, and closes at the tail
/// when it is the last; in between, the fuselage runs on off the top or the
/// bottom and fades out, the way a cut-away drawing shows there is more.
@immutable
class CabinLayout {
  factory CabinLayout({
    required CabinGeometry geometry,
    required List<bool> extraRows,
    required double width,
    bool nose = true,
    bool tail = false,
    bool wings = false,
  }) {
    final CabinGeometry g = geometry;
    final double hullWidth = g.hullWidth;
    final double hullLeft = (width - hullWidth) / 2;

    double y = 0;
    final double noseLength = nose ? (hullWidth * 0.52).roundToDouble() : 0;
    y = nose ? noseLength - 6 : openEnd;

    // The galley and lavatories the section starts behind, with a door
    // either side of them.
    final double blockTop = y;
    y += blockHeight;
    final double bulkhead = y + 5;
    y += 12;
    final double headerTop = y;
    y += headerHeight;

    final List<double> rowTops = [];
    final List<double> exits = [];
    for (int i = 0; i < extraRows.length; i++) {
      if (extraRows[i]) {
        // The extra room is in front of the seat, where the legs go — and at
        // an exit row it is the way out, so the door is drawn there.
        if (i > 0) exits.add(y - g.legroom / 2 + g.extraLegroom / 2);
        y += g.extraLegroom;
      }
      rowTops.add(y);
      y += g.seatHeight + g.legroom;
    }
    final double rowsBottom = y - g.legroom;

    double? rearTop;
    double tailTop;
    final double tailLength;
    if (tail) {
      rearTop = rowsBottom + 16;
      y = rearTop + rearHeight;
      tailTop = y - 4;
      tailLength = (hullWidth * 1.15).roundToDouble();
      y = tailTop + tailLength;
    } else {
      tailTop = rowsBottom + openEnd;
      tailLength = 0;
      y = tailTop;
    }

    // The wing root runs from a couple of rows ahead of the over-wing exits
    // to a few behind them, as it does on a narrow-body.
    double? wingLeading;
    double? wingTrailing;
    if (wings && rowTops.isNotEmpty) {
      final List<int> exitRows = [
        for (int i = 1; i < extraRows.length; i++)
          if (extraRows[i]) i,
      ];
      final int mid = exitRows.isEmpty
          ? rowTops.length ~/ 2
          : exitRows[exitRows.length ~/ 2];
      final int first = math.max(0, mid - 3);
      final int last = math.min(rowTops.length - 1, mid + 3);
      wingLeading = rowTops[first] - g.legroom;
      wingTrailing = rowTops[last] + g.seatHeight;
    }

    return CabinLayout._(
      geometry: g,
      extraRows: List.unmodifiable(extraRows),
      width: width,
      height: y,
      hullLeft: hullLeft,
      hullWidth: hullWidth,
      noseLength: noseLength,
      tailTop: tailTop,
      tailLength: tailLength,
      blockTop: blockTop,
      bulkhead: bulkhead,
      headerTop: headerTop,
      rowTops: List.unmodifiable(rowTops),
      rowsBottom: rowsBottom,
      exits: List.unmodifiable(exits),
      rearTop: rearTop,
      wingLeading: wingLeading,
      wingTrailing: wingTrailing,
    );
  }

  const CabinLayout._({
    required this.geometry,
    required this.extraRows,
    required this.width,
    required this.height,
    required this.hullLeft,
    required this.hullWidth,
    required this.noseLength,
    required this.tailTop,
    required this.tailLength,
    required this.blockTop,
    required this.bulkhead,
    required this.headerTop,
    required this.rowTops,
    required this.rowsBottom,
    required this.exits,
    required this.rearTop,
    required this.wingLeading,
    required this.wingTrailing,
  });

  /// Galley and lavatory tiles, one row of them.
  static const double blockHeight = 46;

  /// The rear galley: lavatories, then the galley across the cabin.
  static const double rearHeight = blockHeight * 2 + 6;

  /// Column letters over the seats.
  static const double headerHeight = 20;

  /// Fuselage left running off a cut end of a section, fading out.
  static const double openEnd = 64;

  final CabinGeometry geometry;

  /// Which rows, front to back, have the extra legroom.
  final List<bool> extraRows;

  final double width;
  final double height;
  final double hullLeft;
  final double hullWidth;

  /// Zero when the section does not start at the nose.
  final double noseLength;

  /// Where the fuselage starts closing in for the tail — or, on a section
  /// that runs on, where the drawing stops.
  final double tailTop;

  /// Zero when the section does not end at the tail.
  final double tailLength;

  final double blockTop;

  /// The wall the first row sits behind.
  final double bulkhead;

  final double headerTop;
  final List<double> rowTops;
  final double rowsBottom;

  /// Middle of each exit's doorway, front to back — the over-wing exits.
  final List<double> exits;

  /// Top of the rear galley, on the section that ends at the tail.
  final double? rearTop;

  final double? wingLeading;
  final double? wingTrailing;

  bool get hasNose => noseLength > 0;
  bool get hasTail => tailLength > 0;
  bool get hasWings => wingLeading != null;

  double get hullRight => hullLeft + hullWidth;
  double get centre => hullLeft + hullWidth / 2;

  /// Left edge of each of the four seat columns.
  List<double> get columns {
    final CabinGeometry g = geometry;
    final double a = hullLeft + g.wall;
    final double b = a + g.seatWidth + g.pairGap;
    final double c = b + g.seatWidth + g.aisle;
    final double d = c + g.seatWidth + g.pairGap;
    return [a, b, c, d];
  }

  /// The walkway's left edge.
  double get aisleLeft => columns[1] + geometry.seatWidth;

  /// The same section at the same size lays out the same, so the painter
  /// can tell a rebuild from a change.
  @override
  bool operator ==(Object other) =>
      other is CabinLayout &&
      other.geometry == geometry &&
      other.width == width &&
      other.hasNose == hasNose &&
      other.hasTail == hasTail &&
      other.hasWings == hasWings &&
      listEquals(other.extraRows, extraRows);

  @override
  int get hashCode => Object.hash(
    geometry,
    width,
    hasNose,
    hasTail,
    hasWings,
    Object.hashAll(extraRows),
  );

  /// Each door: the one by the galley at the front of the section and the
  /// one by the rear galley. The over-wing exits are [exits].
  List<double> get doors => [
    blockTop + blockHeight / 2,
    if (rearTop != null) rearTop! + blockHeight + 6 + blockHeight / 2,
  ];
}
