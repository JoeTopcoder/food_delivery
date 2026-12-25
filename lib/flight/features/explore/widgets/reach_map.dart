import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/ambient_motion.dart';
import '../../../data/explore_data.dart';
import '../../../models/models.dart';
import 'region_atlas.dart';

/// The map the budget is spent across: a night panel with the region dotted
/// onto it, Kuala Lumpur at the centre of a wash that grows with the budget,
/// and a pin for every destination inside it.
///
/// The painted layer carries the things that have no business being widgets —
/// the halftone, the wash and the flight paths. The pins are widgets on top of
/// it, so each one animates and takes a tap on its own.
class ReachMap extends StatelessWidget {
  const ReachMap({
    super.key,
    required this.budget,
    required this.unlock,
    required this.selected,
    required this.onSelect,
  });

  /// The budget, only used for the wash — which destinations are lit is
  /// [unlock]'s business.
  final double budget;

  /// How far each destination has come in, one entry per
  /// [ExploreData.destinations], in the same order.
  final List<Animation<double>> unlock;

  final Destination? selected;
  final ValueChanged<Destination> onSelect;

  /// A shade taller than the region really is. The box the atlas covers runs
  /// wider than a phone panel wants to be, and pulling it up towards square
  /// wins back a great deal of height for a stretch no coastline shows.
  static const double aspectRatio = 1.1;

  static const double _radius = 30;

  @override
  Widget build(BuildContext context) {
    final Listenable pops = Listenable.merge(unlock);

    return ClipRRect(
      borderRadius: BorderRadius.circular(_radius),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(_radius),
          border: Border.all(color: AppColors.nightLine),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.nightAlt, AppColors.night],
          ),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final Size size = constraints.biggest;
            final Offset origin = _at(ExploreData.origin, size);

            return Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _MapPainter(
                        budget: budget,
                        unlock: unlock,
                        repaint: pops,
                      ),
                    ),
                  ),
                ),
                _OriginPin(at: origin),
                // The one being read is drawn last, so its label sits over the
                // map rather than under the next pin along.
                for (final int i in _drawOrder)
                  _DestinationPin(
                    key: ValueKey<String>(ExploreData.destinations[i].code),
                    at: _at(ExploreData.destinations[i], size),
                    place: ExploreData.destinations[i],
                    unlock: unlock[i],
                    selected:
                        selected?.code == ExploreData.destinations[i].code,
                    dimmed:
                        selected != null &&
                        selected!.code != ExploreData.destinations[i].code,
                    onTap: () => onSelect(ExploreData.destinations[i]),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Every destination, with the selected one moved to the back of the queue.
  List<int> get _drawOrder {
    final int chosen = ExploreData.destinations.indexWhere(
      (place) => place.code == selected?.code,
    );
    return <int>[
      for (int i = 0; i < ExploreData.destinations.length; i++)
        if (i != chosen) i,
      if (chosen >= 0) chosen,
    ];
  }

  static Offset _at(GeoPlace place, Size size) {
    final Offset unit = RegionAtlas.unitOf(place);
    return Offset(unit.dx * size.width, unit.dy * size.height);
  }
}

/// The halftone, the reach wash and the flight paths.
class _MapPainter extends CustomPainter {
  _MapPainter({
    required this.budget,
    required this.unlock,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final double budget;
  final List<Animation<double>> unlock;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final _MapGeometry geometry = _MapGeometry.of(size);
    _paintWash(canvas, size, geometry.origin);
    _paintLand(canvas, geometry);
    _paintRoutes(canvas, geometry);
  }

  /// How far the money carries, as a fraction of the panel's long side. The one
  /// thing on the screen that answers the question continuously — it swells
  /// under the thumb rather than in steps.
  double get _reach {
    final double t =
        ((budget - ExploreData.minBudget) /
                (ExploreData.maxBudget - ExploreData.minBudget))
            .clamp(0.0, 1.0);
    return ui.lerpDouble(0.2, 0.95, t)!;
  }

  void _paintWash(Canvas canvas, Size size, Offset origin) {
    final double radius = size.longestSide * _reach;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.radial(
          origin,
          radius,
          <Color>[
            AppColors.primaryOnDark.withValues(alpha: 0.20),
            AppColors.primaryOnDark.withValues(alpha: 0.07),
            AppColors.primaryOnDark.withValues(alpha: 0),
          ],
          <double>[0, 0.62, 1],
        ),
    );
  }

  void _paintLand(Canvas canvas, _MapGeometry geometry) {
    for (final _LandBand band in geometry.land) {
      canvas.drawPoints(
        ui.PointMode.points,
        band.dots,
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = band.size
          ..color = Colors.white.withValues(alpha: band.alpha),
      );
    }
  }

  /// A dashed path out to every destination that is in, drawn on as it arrives
  /// and left standing once it is there.
  void _paintRoutes(Canvas canvas, _MapGeometry geometry) {
    for (int i = 0; i < geometry.routes.length; i++) {
      final double t = unlock[i].value.clamp(0.0, 1.0);
      if (t <= 0.01) continue;

      final _Route route = geometry.routes[i];
      final double drawn = Curves.easeOutCubic.transform(t);

      // Dashes come in pairs, so the cut has to land on one.
      final int shown = ((route.dashes.length ~/ 2) * drawn).floor() * 2;
      if (shown >= 2) {
        canvas.drawPoints(
          ui.PointMode.lines,
          route.dashes.sublist(0, shown),
          Paint()
            ..strokeWidth = 1.4
            ..strokeCap = StrokeCap.round
            ..color = AppColors.primaryOnDark.withValues(alpha: 0.42 * t),
        );
      }

      // While the path is still being laid, a bright head runs along the front
      // of it — the money arriving somewhere.
      if (t < 1) {
        final Offset head = route.pointAt(drawn);
        canvas
          ..drawCircle(
            head,
            5.5,
            Paint()..color = AppColors.goldLift.withValues(alpha: 0.22),
          )
          ..drawCircle(head, 2.2, Paint()..color = AppColors.goldLift);
      }
    }
  }

  @override
  bool shouldRepaint(_MapPainter old) => old.budget != budget;
}

/// Everything on the map that depends only on the size of the panel: where the
/// halftone falls, and the dashes along every route.
///
/// Worked out once per size and kept. None of it moves while the budget does —
/// only which dots are lit and how much of each route is showing — and
/// re-walking fifteen paths dash by dash on every frame of a drag is the one
/// thing here that would not hold sixty.
class _MapGeometry {
  _MapGeometry._(this.origin, this.land, this.routes);

  final Offset origin;
  final List<_LandBand> land;
  final List<_Route> routes;

  static Size? _for;
  static _MapGeometry? _cached;

  static _MapGeometry of(Size size) {
    final _MapGeometry? cached = _cached;
    if (cached != null && _for == size) return cached;
    final _MapGeometry built = _build(size);
    _for = size;
    _cached = built;
    return built;
  }

  /// Falloff bands for the halftone, as the home header's world map uses — a
  /// handful of draw calls instead of one per dot.
  static const int _bands = 6;

  /// Roughly how long a dash and its gap run, in logical pixels.
  static const double _dashPitch = 9;

  static _MapGeometry _build(Size size) {
    final Offset origin = _at(ExploreData.origin, size);

    final List<List<Offset>> buckets = List<List<Offset>>.generate(
      _bands,
      (_) => <Offset>[],
      growable: false,
    );
    final double carry = size.longestSide * 0.95;
    for (final Offset dot in RegionAtlas.landDots) {
      final Offset at = Offset(dot.dx * size.width, dot.dy * size.height);
      final double lit = _falloff((at - origin).distance / carry);
      buckets[(lit * (_bands - 1)).round()].add(at);
    }

    final double cell = size.width / RegionAtlas.columns;
    final List<_LandBand> land = <_LandBand>[
      for (int i = 0; i < _bands; i++)
        if (buckets[i].isNotEmpty)
          _LandBand(
            buckets[i],
            cell * ui.lerpDouble(0.62, 0.92, i / (_bands - 1))!,
            ui.lerpDouble(0.10, 0.34, i / (_bands - 1))!,
          ),
    ];

    return _MapGeometry._(origin, land, <_Route>[
      for (final Destination place in ExploreData.destinations)
        _Route.between(origin, _at(place, size)),
    ]);
  }

  /// Brightness at a distance from Kuala Lumpur, smoothstepped so the land
  /// dissolves towards the corners instead of stopping at a ring.
  static double _falloff(double distance) {
    final double t = (1 - distance).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  static Offset _at(GeoPlace place, Size size) {
    final Offset unit = RegionAtlas.unitOf(place);
    return Offset(unit.dx * size.width, unit.dy * size.height);
  }
}

/// One step of the halftone's falloff: the dots at that brightness, the size
/// they are drawn at and how strongly.
class _LandBand {
  const _LandBand(this.dots, this.size, this.alpha);

  final List<Offset> dots;
  final double size;
  final double alpha;
}

/// A route out of Kuala Lumpur, already cut into dashes.
class _Route {
  const _Route(this.dashes, this._spine);

  /// Dash ends in pairs, ready for [ui.PointMode.lines] — the whole route in
  /// one draw call, and a partial one by taking a prefix.
  final List<Offset> dashes;

  /// The curve itself, evenly enough sampled to run a head along.
  final List<Offset> _spine;

  /// Sampled off a quadratic bowed away from the straight line, so routes
  /// fanning out to the same quarter of the map stay apart.
  factory _Route.between(Offset from, Offset to) {
    final Offset chord = to - from;
    final double length = chord.distance;

    // Perpendicular to the chord, always chosen so the bow lifts up the page.
    Offset normal = length == 0
        ? Offset.zero
        : Offset(-chord.dy, chord.dx) / length;
    if (normal.dy > 0) normal = -normal;
    final Offset control = from + chord / 2 + normal * (length * 0.15);

    final int steps = (length / _MapGeometry._dashPitch).round().clamp(8, 120);
    final List<Offset> spine = <Offset>[
      for (int i = 0; i <= steps; i++) _quadratic(from, control, to, i / steps),
    ];

    // Two thirds on, one third off — near enough to a 6-on-3-off dash without
    // having to measure the curve.
    final List<Offset> dashes = <Offset>[];
    for (int i = 0; i + 1 < spine.length; i++) {
      if (i % 3 == 2) continue;
      dashes
        ..add(spine[i])
        ..add(spine[i + 1]);
    }
    return _Route(dashes, spine);
  }

  /// Where the head has got to, [0..1] along the route.
  Offset pointAt(double t) =>
      _spine[(t.clamp(0.0, 1.0) * (_spine.length - 1)).round()];

  static Offset _quadratic(Offset a, Offset b, Offset c, double t) {
    final double u = 1 - t;
    return a * (u * u) + b * (2 * u * t) + c * (t * t);
  }
}

/// Kuala Lumpur, with a slow ping going out from it.
class _OriginPin extends StatelessWidget {
  const _OriginPin({required this.at});

  final Offset at;

  static const double _box = 64;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: at.dx - _box / 2,
      top: at.dy - _box / 2,
      width: _box,
      height: _box,
      child: IgnorePointer(
        child: Stack(
          alignment: Alignment.center,
          children: [
            AmbientMotion(
              period: const Duration(milliseconds: 3200),
              restingValue: 0,
              builder: (context, t) => Container(
                width: 16 + t * 44,
                height: 16 + t * 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.4 * (1 - t)),
                  ),
                ),
              ),
            ),
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.night, width: 3),
              ),
            ),
            Positioned(
              top: _box / 2 + 12,
              child: Text(
                ExploreData.origin.code,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                  color: Colors.white.withValues(alpha: 0.72),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One destination: a faint mark while it is out of reach, a lit pin once the
/// budget covers it, and its name alongside while it is the one being read.
class _DestinationPin extends StatelessWidget {
  const _DestinationPin({
    super.key,
    required this.at,
    required this.place,
    required this.unlock,
    required this.selected,
    required this.dimmed,
    required this.onTap,
  });

  final Offset at;
  final Destination place;
  final Animation<double> unlock;
  final bool selected;

  /// Another pin has the floor. This one steps back rather than disappearing —
  /// the shape of the network is half of what the map is saying.
  final bool dimmed;

  final VoidCallback onTap;

  static const double _box = 44;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: at.dx - _box / 2,
      top: at.dy - _box / 2,
      width: _box,
      height: _box,
      child: AnimatedBuilder(
        animation: unlock,
        builder: (context, _) {
          final double raw = unlock.value;
          final double t = raw.clamp(0.0, 1.0);

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: t > 0.6 ? onTap : null,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                // Out of reach: a dim mark, so the map keeps its shape and the
                // next place to light up is somewhere you can already see.
                Opacity(
                  opacity: (1 - t * 2).clamp(0.0, 1.0),
                  child: Container(
                    width: 4,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.3),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                if (t > 0) ...[
                  AnimatedOpacity(
                    opacity: dimmed ? t * 0.4 : t,
                    duration: const Duration(milliseconds: 220),
                    child: Transform.scale(
                      scale: raw.clamp(0.0, 1.4),
                      child: _Pin(selected: selected),
                    ),
                  ),
                  if (selected && t > 0.9)
                    Positioned(
                      bottom: _box / 2 + 15,
                      child: _PinLabel(place: place),
                    ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Pin extends StatelessWidget {
  const _Pin({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    final Color core = selected ? AppColors.gold : Colors.white;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      width: selected ? 26 : 20,
      height: selected ? 26 : 20,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: core.withValues(alpha: selected ? 0.24 : 0.14),
        border: Border.all(color: core.withValues(alpha: selected ? 0.9 : 0.5)),
      ),
      child: Container(
        width: selected ? 10 : 7,
        height: selected ? 10 : 7,
        decoration: BoxDecoration(color: core, shape: BoxShape.circle),
      ),
    );
  }
}

class _PinLabel extends StatelessWidget {
  const _PinLabel({required this.place});

  final Destination place;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.gold,
        borderRadius: BorderRadius.circular(100),
      ),
      child: Text(
        place.city,
        maxLines: 1,
        style: const TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.1,
          color: AppColors.night,
        ),
      ),
    );
  }
}
