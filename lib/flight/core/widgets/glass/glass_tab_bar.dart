import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';

import 'app_glass.dart';

/// One tab of a [GlassTabBar]: its label, and its icon drawn for a state and
/// a colour — filled when selected, outlined otherwise.
@immutable
class GlassTab {
  const GlassTab({required this.label, required this.icon, this.key});

  final String label;
  final Widget Function(bool selected, Color color) icon;

  /// Put on the tab's slot, so tests and tools can find it without its text.
  final Key? key;
}

/// A liquid glass tab bar, the iOS 26 way, after the glass_nav project's: a
/// clear glass capsule of tabs with the selected one sitting in a glass pill
/// of its own — a bright rim and a soft bevel that bends the bar's glass at
/// its edge, washed with the brand blue.
///
/// * Tap a tab and the pill glides over to it.
/// * Drag across the bar and the pill swells into a lens that follows the
///   finger, magnifying the tabs under it, then snaps to the nearest tab on
///   release. The whole bar swells a little while it is held.
///
/// The pill keeps its blue wash even as a lens, so it never goes grey, and a
/// plain tap never raises the lens — only a drag does.
///
/// Must be placed under a [LiquidGlassLayer].
class GlassTabBar extends StatefulWidget {
  const GlassTabBar({
    super.key,
    required this.tabs,
    required this.selectedIndex,
    required this.onSelected,
    required this.accentColor,
    required this.plainColor,
    required this.indicatorTint,
    this.indicatorGradient,
    this.lensAccentColor,
    this.outlineColor,
    this.height = 64,
  });

  final List<GlassTab> tabs;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  /// The selected tab's icon and label.
  final Color accentColor;

  /// Every other tab's.
  final Color plainColor;

  /// The wash over the selected tab's glass pill.
  final Color indicatorTint;

  /// A fill laid over the pill's glass at rest — a call-to-action gradient,
  /// say. It fades away as the pill swells into a lens, so the lens is clear
  /// glass under the finger.
  final Gradient? indicatorGradient;

  /// The selected icon and label under the lens while the bar is dragged —
  /// where the pill's own fill has faded and the lens is clear glass. As
  /// the lens's edge reaches a tab, that tab takes this colour.
  final Color? lensAccentColor;

  /// A hairline round the bar, so it holds its edge over a white page the
  /// way a card does.
  final Color? outlineColor;

  final double height;

  /// On the selected tab's glass pill, for anything that needs to find it.
  static const Key indicatorKey = ValueKey('glass-tab-indicator');

  @override
  State<GlassTabBar> createState() => _GlassTabBarState();
}

class _GlassTabBarState extends State<GlassTabBar>
    with TickerProviderStateMixin {
  /// Inset of the row of tabs from the edge of the bar.
  static const double _rowInsetX = 8;
  static const double _rowInsetY = 7;
  static const EdgeInsets _padding = EdgeInsets.symmetric(
    horizontal: _rowInsetX,
    vertical: _rowInsetY,
  );

  /// Gap between the selected tab's pill and the edge of the bar, the same
  /// at the top, the bottom and the round ends.
  static const double _pillInset = 4;

  /// How much the whole bar grows while held (iOS 26: about 4%).
  static const double _pressScale = 1.04;

  /// The selected tab's glass pill at rest: a bright rim, a soft bevel that
  /// bends the bar's glass at its edge, and a touch of frost. The glass_nav
  /// project's settings.
  static const LiquidGlassSettings _pillSettings = LiquidGlassSettings(
    refractionHeight: 12,
    refractionAmount: 18,
    frost: 1.5,
    highlight: 1,
    contourStrength: .35,
  );

  /// The lens the pill turns into while dragged: unfrosted, bending and
  /// splitting colours only in a thin band along its rim, and showing what
  /// is under it slightly smaller.
  static const LiquidGlassSettings _lensSettings = LiquidGlassSettings(
    refractionHeight: 15,
    refractionAmount: 10,
    refractionFitsShape: false,
    dispersion: -.3,
    frost: 0,
    contourStrength: .3,
    backdropShrink: _Indicator.backdropShrink,
  );

  /// Where the selection is, in tabs.
  late final _Spring _position = _Spring(
    vsync: this,
    value: widget.selectedIndex.toDouble(),
  );

  /// `0` for the resting pill, `1` for the lens.
  late final _Spring _press = _Spring(vsync: this, value: 0);

  /// Rubber-band stretch, in pixels, when pulling past either end.
  late final _Spring _stretch = _Spring(vsync: this, value: 0);

  late _Indicator _indicator = _Indicator(
    _position,
    _press,
    widget.tabs.length,
  );
  late final Listenable _barMotion = Listenable.merge([_press, _stretch]);

  Size _size = Size.zero;
  bool _held = false;
  double _pressTarget = 0;

  /// Whether the pill is still finishing a drag: the lens stays up until it
  /// has nearly reached its tab. A tap only ever glides the pill.
  bool _settlingDrag = false;

  /// The finger's position, in tabs.
  double _finger = 0;
  late int _target = widget.selectedIndex;

  int get _count => widget.tabs.length;
  double get _slotWidth => (_size.width - _padding.horizontal) / _count;
  double get _swell => 1 + (_pressScale - 1) * _press.value.clamp(0.0, 1.0);

  @override
  void initState() {
    super.initState();
    _position.addListener(_updatePress);
  }

  @override
  void didUpdateWidget(GlassTabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.tabs.length != oldWidget.tabs.length) {
      _indicator = _Indicator(_position, _press, _count);
    }
    if (widget.selectedIndex != oldWidget.selectedIndex && !_held) {
      _settlingDrag = false;
      _moveTo(widget.selectedIndex);
    }
  }

  @override
  void dispose() {
    _position
      ..removeListener(_updatePress)
      ..dispose();
    _press.dispose();
    _stretch.dispose();
    super.dispose();
  }

  /// Raises the lens while a drag holds the bar, and keeps it up until the
  /// pill has nearly reached its tab afterwards.
  void _updatePress() {
    final bool show =
        _held || (_settlingDrag && (_position.value - _target).abs() > .3);
    final double target = show ? 1 : 0;
    if (target == _pressTarget) return;
    _pressTarget = target;
    _press.animateTo(target, _Spring.smooth);
  }

  /// The tab position under [local], undoing the bar's swell.
  double _slotAt(Offset local) {
    final double center = _size.width / 2;
    final double x = center + (local.dx - center) / _swell;
    return (x - _padding.left) / _slotWidth - .5;
  }

  int _nearest(double position) => position.round().clamp(0, _count - 1);

  void _track(Offset local, SpringDescription spring) {
    _finger = _slotAt(local);
    _position.animateTo(_finger.clamp(0.0, _count - 1.0), spring);
    // Pulling past either end stretches the bar a little that way.
    final double dx = local.dx;
    final double past = dx < 0 ? dx : math.max(dx - _size.width, 0.0);
    _stretch.animateTo(past / (1 + past.abs() * .08), _Spring.follow);
  }

  void _onDragStart(DragStartDetails details) {
    if (_size.isEmpty) return;
    _held = true;
    _track(details.localPosition, _Spring.settle);
    _updatePress();
  }

  void _onDragUpdate(DragUpdateDetails details) {
    if (!_held) return;
    _track(details.localPosition, _Spring.follow);
  }

  void _onDragEnd(DragEndDetails details) {
    if (!_held) return;
    // A quick flick carries the selection a little further than the finger.
    final double perSecond = details.velocity.pixelsPerSecond.dx / _slotWidth;
    _release(_nearest(_finger + perSecond * .08), dragged: true);
  }

  void _onCancel() {
    if (!_held) return;
    _release(_nearest(_finger), dragged: true);
  }

  void _onTapUp(TapUpDetails details) {
    if (_size.isEmpty) return;
    _release(_nearest(_slotAt(details.localPosition)), dragged: false);
  }

  void _release(int tab, {required bool dragged}) {
    _held = false;
    _settlingDrag = dragged;
    _stretch.animateTo(0, _Spring.settle);
    _moveTo(tab);
    if (tab != widget.selectedIndex) {
      HapticFeedback.selectionClick();
      widget.onSelected(tab);
    }
  }

  void _moveTo(int tab) {
    _target = tab;
    _position.animateTo(tab.toDouble(), _Spring.settle);
    _updatePress();
  }

  /// The bar's swell and rubber-band stretch.
  Matrix4 _barTransform() {
    final double stretch = _stretch.value;
    final double scaleX = 1 + stretch.abs() / _size.width;
    final double scaleY = 1 / math.sqrt(scaleX);
    final double swell = _swell;
    return Matrix4.translationValues(
        _size.width / 2 + stretch / 2,
        _size.height / 2,
        0,
      )
      ..scaleByDouble(scaleX * swell, scaleY * swell, 1, 1)
      ..translateByDouble(-_size.width / 2, -_size.height / 2, 0, 1);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _size = Size(constraints.maxWidth, widget.height);
        // The tabs are painted twice: in the plain colour outside the
        // selection and in the accent inside it, on top of the glass pill.
        // The accent follows the pill's edge as it slides instead of jumping
        // from tab to tab.
        final Widget plainTabs = Padding(
          padding: _padding,
          child: RepaintBoundary(
            child: ClipPath(
              clipper: _IndicatorClipper(_indicator, inverse: true),
              child: _row(widget.plainColor, semantics: true),
            ),
          ),
        );
        // Under the clear lens the accent shifts to [lensAccentColor]: the
        // pill's fill is gone, and the tab the lens is touching shows in it.
        final Color lensAccent = widget.lensAccentColor ?? widget.accentColor;
        final Widget selectedTab = Padding(
          padding: _padding,
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: RepaintBoundary(
                child: ClipPath(
                  clipper: _IndicatorClipper(_indicator),
                  child: lensAccent == widget.accentColor
                      ? _row(widget.accentColor, selected: true)
                      : AnimatedBuilder(
                          animation: _press,
                          builder: (context, _) => _row(
                            Color.lerp(
                              widget.accentColor,
                              lensAccent,
                              _press.value.clamp(0.0, 1.0),
                            )!,
                            selected: true,
                          ),
                        ),
                ),
              ),
            ),
          ),
        );
        return SizedBox(
          height: widget.height,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: _onTapUp,
            onHorizontalDragStart: _onDragStart,
            onHorizontalDragUpdate: _onDragUpdate,
            onHorizontalDragEnd: _onDragEnd,
            onHorizontalDragCancel: _onCancel,
            child: AnimatedBuilder(
              animation: _barMotion,
              builder: (context, child) =>
                  Transform(transform: _barTransform(), child: child),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Positioned.fill(
                    child: CustomPaint(painter: _BarShadowPainter()),
                  ),
                  Positioned.fill(
                    child: LiquidGlass(
                      shape: LiquidRoundedSuperellipse(
                        borderRadius: widget.height / 2,
                      ),
                      child: const SizedBox.expand(),
                    ),
                  ),
                  if (widget.outlineColor case final Color outline)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(painter: _OutlinePainter(outline)),
                      ),
                    ),
                  Positioned.fill(child: plainTabs),
                  // Painted after the bar so it can refract the bar's glass.
                  _indicatorGlass(),
                  Positioned.fill(child: selectedTab),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _row(Color color, {bool semantics = false, bool selected = false}) {
    return Row(
      children: [
        for (int i = 0; i < _count; i++)
          Expanded(child: _slot(i, color, semantics, selected)),
      ],
    );
  }

  Widget _slot(int index, Color color, bool semantics, bool selected) {
    final GlassTab tab = widget.tabs[index];
    Widget child = _TabContent(
      icon: tab.icon(selected, color),
      label: tab.label,
      color: color,
    );
    if (selected) {
      // The selected icon grows a little while the lens is up, as on iOS.
      child = AnimatedBuilder(
        animation: _press,
        builder: (context, child) =>
            Transform.scale(scale: _indicator.iconGrowth, child: child),
        child: child,
      );
    }
    if (!semantics) return child;
    return KeyedSubtree(
      key: tab.key,
      child: Semantics(
        container: true,
        button: true,
        selected: index == widget.selectedIndex,
        label: tab.label,
        onTap: () => _release(index, dragged: false),
        excludeSemantics: true,
        child: child,
      ),
    );
  }

  /// The selection's glass: a blue-washed pill at rest that grows into the
  /// lens while the bar is dragged.
  Widget _indicatorGlass() {
    final Color tint = widget.indicatorTint;
    // As a lens a plain wash thins but never clears, so the glass keeps its
    // colour.
    final Color lensTint = widget.indicatorGradient == null
        ? tint.withValues(alpha: tint.a * 0.6)
        // Under a gradient fill the lens clears completely: the original
        // glass lens, the page bent through it.
        : tint.withValues(alpha: 0);
    return Positioned.fill(
      child: IgnorePointer(
        child: CustomSingleChildLayout(
          delegate: _IndicatorLayout(_indicator, _padding),
          child: LayoutBuilder(
            builder: (context, constraints) {
              // Exactly half the pill's height, so its round ends run
              // parallel to the bar's.
              final double radius = constraints.biggest.shortestSide / 2;
              return AnimatedBuilder(
                animation: _press,
                builder: (context, _) {
                  final double t = _press.value.clamp(0.0, 1.0);
                  return CustomPaint(
                    painter: _LensShadowPainter(t),
                    child: LiquidGlass.withOwnLayer(
                      key: GlassTabBar.indicatorKey,
                      settings: _lerpSettings(_pillSettings, _lensSettings, t),
                      appearance: LiquidGlassAppearance(
                        tint: Color.lerp(tint, lensTint, t)!,
                      ),
                      shape: LiquidRoundedSuperellipse(borderRadius: radius),
                      child: switch (widget.indicatorGradient) {
                        final Gradient fill when t < 1 => Opacity(
                          opacity: 1 - t,
                          child: DecoratedBox(
                            decoration: ShapeDecoration(
                              gradient: fill,
                              shape: RoundedSuperellipseBorder(
                                borderRadius: BorderRadius.circular(radius),
                              ),
                            ),
                            child: const SizedBox.expand(),
                          ),
                        ),
                        _ => const SizedBox.expand(),
                      },
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }

  /// Exposed for [_Indicator]'s geometry.
  static const Size pillOutset = Size(
    _rowInsetX - _pillInset,
    _rowInsetY - _pillInset,
  );
}

LiquidGlassSettings _lerpSettings(
  LiquidGlassSettings a,
  LiquidGlassSettings b,
  double t,
) {
  if (t == 0) return a;
  if (t == 1) return b;
  double lerp(double a, double b) => a + (b - a) * t;
  return LiquidGlassSettings(
    refractionHeight: lerp(a.refractionHeight, b.refractionHeight),
    refractionAmount: lerp(a.refractionAmount, b.refractionAmount),
    refractionFitsShape: t < .5 ? a.refractionFitsShape : b.refractionFitsShape,
    backdropShrink: lerp(a.backdropShrink, b.backdropShrink),
    frost: lerp(a.frost, b.frost),
    dispersion: lerp(a.dispersion, b.dispersion),
    highlight: lerp(a.highlight, b.highlight),
    contourStrength: lerp(a.contourStrength, b.contourStrength),
    contourDirectionality: lerp(
      a.contourDirectionality,
      b.contourDirectionality,
    ),
    bevelShadowStrength: lerp(a.bevelShadowStrength, b.bevelShadowStrength),
  );
}

/// The bar's hairline, traced on the same squircle as its glass.
class _OutlinePainter extends CustomPainter {
  const _OutlinePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      Path()..addRSuperellipse(
        RSuperellipse.fromRectAndRadius(
          (Offset.zero & size).deflate(0.5),
          Radius.circular(size.height / 2),
        ),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_OutlinePainter oldDelegate) => oldDelegate.color != color;
}

/// The bar's soft drop shadow, painted only outside the bar so it doesn't
/// darken the glass.
class _BarShadowPainter extends CustomPainter {
  const _BarShadowPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final RRect bar = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.height / 2),
    );
    for (final BoxShadow shadow in AppGlass.shadows) {
      final double reach = shadow.blurRadius * 2 + shadow.offset.distance;
      canvas
        ..save()
        ..clipPath(
          Path()
            ..addRect(bar.outerRect.inflate(reach))
            ..addRRect(bar)
            ..fillType = PathFillType.evenOdd,
        )
        ..drawRRect(bar.shift(shadow.offset), shadow.toPaint())
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_BarShadowPainter oldDelegate) => false;
}

/// Icon over label, one tab's worth.
class _TabContent extends StatelessWidget {
  const _TabContent({
    required this.icon,
    required this.label,
    required this.color,
  });

  final Widget icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        icon,
        const SizedBox(height: 3),
        Text(
          label,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.visible,
          style: TextStyle(
            color: color,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: -.1,
            height: 1.1,
          ),
        ),
      ],
    );
  }
}

/// Where the selection is, for a row of tabs of a given size: a pill at rest
/// that grows into the lens while dragged.
class _Indicator {
  _Indicator(this.position, this.press, this.count);

  final _Spring position;
  final _Spring press;
  final int count;

  late final Listenable listenable = Listenable.merge([position, press]);

  /// How far the resting pill reaches past its tab on each side: as far as
  /// it can while keeping the same gap to every edge of the bar.
  static const Size pillOutset = _GlassTabBarState.pillOutset;

  /// How far the lens reaches past the pill on each side. It is taller than
  /// the bar, so it pokes out above and below like on iOS.
  static const Size lensOutset = Size(8, 9);

  /// How much smaller the bar looks through the lens.
  static const double backdropShrink = .14;

  /// How much larger the icons under the lens are drawn.
  static const double iconScale = 1.1;

  double get _visibility => press.value.clamp(0.0, 1.0);

  /// The selection rect. While moving it stretches along the motion and
  /// flattens a little, like a drop of liquid.
  Rect rect(Size size) {
    final double slot = size.width / count;
    final double index = position.value.clamp(-.08, count - 1 + .08);
    final double growX =
        2 * (pillOutset.width + lensOutset.width * _visibility);
    final double growY =
        2 * (pillOutset.height + lensOutset.height * _visibility);
    final double speed = (position.velocity * slot).abs();
    final double widen = math.min(speed * .02, slot * .3);
    final double flatten = math.min(speed / 9000, .12);
    final Offset center = Offset((index + .5) * slot, size.height / 2);
    final double width = slot + growX + widen;
    final double height = (size.height + growY) * (1 - flatten);
    // Bouncing past the first or last tab squashes the pill against the end
    // of the bar instead of crossing the gap. The lens may poke out.
    final double limit = pillOutset.width + lensOutset.width * _visibility;
    return Rect.fromLTRB(
      math.max(center.dx - width / 2, -limit),
      center.dy - height / 2,
      math.min(center.dx + width / 2, size.width + limit),
      center.dy + height / 2,
    );
  }

  double get iconGrowth => 1 + (iconScale - 1) * _visibility;
}

/// Clips to the selection, or with [inverse] to everything outside it.
class _IndicatorClipper extends CustomClipper<Path> {
  _IndicatorClipper(this.indicator, {this.inverse = false})
    : super(reclip: indicator.listenable);

  final _Indicator indicator;
  final bool inverse;

  /// Room for content that the bar's swell pushes past the row.
  static const double _overflow = 24;

  @override
  Path getClip(Size size) {
    final Rect rect = indicator.rect(size).inflate(2);
    final Path path = Path()
      ..addRSuperellipse(
        RSuperellipse.fromRectAndRadius(
          rect,
          Radius.circular(rect.shortestSide / 2),
        ),
      );
    if (!inverse) return path;
    return path
      ..addRect((Offset.zero & size).inflate(_overflow))
      ..fillType = PathFillType.evenOdd;
  }

  @override
  bool shouldReclip(_IndicatorClipper oldClipper) =>
      oldClipper.indicator != indicator || oldClipper.inverse != inverse;
}

/// Places the selection's glass over a row of tabs inset by [padding].
class _IndicatorLayout extends SingleChildLayoutDelegate {
  _IndicatorLayout(this.indicator, this.padding)
    : super(relayout: indicator.listenable);

  final _Indicator indicator;
  final EdgeInsets padding;

  Rect _rect(Size size) =>
      indicator.rect(padding.deflateSize(size)).shift(padding.topLeft);

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.tight(_rect(constraints.biggest).size);

  @override
  Offset getPositionForChild(Size size, Size childSize) => _rect(size).topLeft;

  @override
  bool shouldRelayout(_IndicatorLayout oldDelegate) =>
      oldDelegate.indicator != indicator || oldDelegate.padding != padding;
}

/// The lens's soft shadow, painted only outside it so the lens stays as
/// bright as the bar.
class _LensShadowPainter extends CustomPainter {
  const _LensShadowPainter(this.visibility);

  final double visibility;

  static const BoxShadow _shadow = BoxShadow(
    color: Color(0x1A0B0F2E),
    blurRadius: 30,
  );

  @override
  void paint(Canvas canvas, Size size) {
    if (visibility == 0) return;
    final RRect rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.shortestSide / 2),
    );
    final Paint paint = _shadow.toPaint()
      ..color = _shadow.color.withValues(alpha: _shadow.color.a * visibility);
    canvas
      ..save()
      ..clipPath(
        Path()
          ..addRect(rrect.outerRect.inflate(_shadow.blurRadius * 2))
          ..addRRect(rrect)
          ..fillType = PathFillType.evenOdd,
      )
      ..drawRRect(rrect, paint)
      ..restore();
  }

  @override
  bool shouldRepaint(_LensShadowPainter oldDelegate) =>
      oldDelegate.visibility != visibility;
}

/// A value that springs toward a target, stepped once per frame.
///
/// Moving the target keeps the current velocity, so the selection follows a
/// dragging finger smoothly instead of restarting an animation on every
/// pointer event.
class _Spring extends ChangeNotifier {
  _Spring({required TickerProvider vsync, required double value})
    : _value = value,
      _target = value {
    _ticker = vsync.createTicker(_tick);
  }

  /// Slightly bouncy: the selection settling on a tab.
  static const SpringDescription settle = SpringDescription(
    mass: 1,
    stiffness: 320,
    damping: 24,
  );

  /// Stiff and not bouncy: following a finger.
  static const SpringDescription follow = SpringDescription(
    mass: 1,
    stiffness: 900,
    damping: 60,
  );

  /// No overshoot, about 0.3 s: the lens growing and shrinking.
  static const SpringDescription smooth = SpringDescription(
    mass: 1,
    stiffness: 220,
    damping: 32,
  );

  late final Ticker _ticker;
  SpringDescription _spring = settle;
  Duration _lastTick = Duration.zero;
  double _value;
  double _target;
  double _velocity = 0;

  double get value => _value;

  /// Units per second.
  double get velocity => _velocity;

  void animateTo(double target, SpringDescription spring) {
    _target = target;
    _spring = spring;
    if (!_ticker.isActive) {
      _lastTick = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    // Cap the step so a dropped frame doesn't make the spring jump.
    double dt = math.min((elapsed - _lastTick).inMicroseconds / 1e6, 1 / 30);
    _lastTick = elapsed;
    const double maxStep = 1 / 240;
    while (dt > 0) {
      final double step = math.min(dt, maxStep);
      final double force =
          -_spring.stiffness * (_value - _target) - _spring.damping * _velocity;
      _velocity += force / _spring.mass * step;
      _value += _velocity * step;
      dt -= step;
    }
    if ((_value - _target).abs() < 1e-3 && _velocity.abs() < 1e-2) {
      _value = _target;
      _velocity = 0;
      _ticker.stop();
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}
