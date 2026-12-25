import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/dashed_line.dart';
import '../../../core/widgets/route_ticket.dart';

/// A white pass with a tear-off stub along its foot: [body] over [stub],
/// a perforation between them, and a notch bitten into each side exactly on
/// that seam.
///
/// The notches are the home passes' own — the V that swells in from the
/// edge as two rounded lobes meeting in a softened point — turned on their
/// side, with [RouteTicket]'s measurements, so the status board and the
/// listings read as one stationery.
///
/// A render object rather than a clipped column, because the seam is
/// wherever the body ends, and the body grows with the text size: the
/// notches are cut after the children are laid out, never guessed at
/// before. As on the home pass, fill, clip and hairline are all one path,
/// and the hairline leaves off across the top [bandHeight], where the dark
/// band is its own edge.
class StatusPassFrame extends MultiChildRenderObjectWidget {
  StatusPassFrame({
    super.key,
    required Widget body,
    required Widget stub,
    this.bandHeight = 0,
  }) : super(children: [body, stub]);

  /// The dark band across the top that the hairline does not ring.
  final double bandHeight;

  @override
  RenderStatusPassFrame createRenderObject(BuildContext context) =>
      RenderStatusPassFrame(bandHeight);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderStatusPassFrame renderObject,
  ) {
    renderObject.bandHeight = bandHeight;
  }
}

class _FrameParentData extends ContainerBoxParentData<RenderBox> {}

class RenderStatusPassFrame extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _FrameParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _FrameParentData> {
  RenderStatusPassFrame(this._bandHeight);

  double _bandHeight;
  double get bandHeight => _bandHeight;
  set bandHeight(double value) {
    if (value == _bandHeight) return;
    _bandHeight = value;
    markNeedsPaint();
  }

  /// Where the body ends and the stub begins, from the top.
  double _seam = 0;

  final LayerHandle<ClipPathLayer> _clip = LayerHandle<ClipPathLayer>();

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _FrameParentData) {
      child.parentData = _FrameParentData();
    }
  }

  RenderBox get _body => firstChild!;
  RenderBox get _stub => lastChild!;

  BoxConstraints _inner(BoxConstraints c) =>
      BoxConstraints.tightFor(width: c.maxWidth);

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) {
    final BoxConstraints inner = _inner(constraints);
    return constraints.constrain(
      Size(
        constraints.maxWidth,
        _body.getDryLayout(inner).height + _stub.getDryLayout(inner).height,
      ),
    );
  }

  @override
  void performLayout() {
    final BoxConstraints inner = _inner(constraints);
    _body.layout(inner, parentUsesSize: true);
    _stub.layout(inner, parentUsesSize: true);
    _seam = _body.size.height;
    (_body.parentData! as _FrameParentData).offset = Offset.zero;
    (_stub.parentData! as _FrameParentData).offset = Offset(0, _seam);
    size = constraints.constrain(
      Size(constraints.maxWidth, _seam + _stub.size.height),
    );
  }

  @override
  double computeMinIntrinsicHeight(double width) =>
      _body.getMinIntrinsicHeight(width) + _stub.getMinIntrinsicHeight(width);

  @override
  double computeMaxIntrinsicHeight(double width) =>
      _body.getMaxIntrinsicHeight(width) + _stub.getMaxIntrinsicHeight(width);

  @override
  double computeMinIntrinsicWidth(double height) => math.max(
    _body.getMinIntrinsicWidth(double.infinity),
    _stub.getMinIntrinsicWidth(double.infinity),
  );

  @override
  double computeMaxIntrinsicWidth(double height) => math.max(
    _body.getMaxIntrinsicWidth(double.infinity),
    _stub.getMaxIntrinsicWidth(double.infinity),
  );

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) {
    final Path shape = passPath(size, _seam);

    context.canvas.drawPath(
      shape.shift(offset),
      Paint()..color = AppColors.surface,
    );
    _clip.layer = context.pushClipPath(
      needsCompositing,
      offset,
      Offset.zero & size,
      shape,
      defaultPaint,
      oldLayer: _clip.layer,
    );

    final Canvas canvas = context.canvas;
    canvas
      ..save()
      ..translate(offset.dx, offset.dy)
      ..clipRect(
        Rect.fromLTRB(-1, _bandHeight, size.width + 1, size.height + 1),
      )
      ..drawPath(
        shape,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = AppColors.lineOnCanvas,
      )
      ..restore();

    // The perforation, notch tip to notch tip.
    const double reach = RouteTicket.notchDepth + 5;
    if (size.width > reach * 2) {
      DashedLine.paintDashes(
        canvas,
        offset + Offset(reach, _seam),
        offset + Offset(size.width - reach, _seam),
        Paint()
          ..color = AppColors.lineOnCanvas
          ..strokeWidth = 1.2
          ..strokeCap = StrokeCap.round,
        dashLength: 4,
        gapLength: 4,
      );
    }
  }

  @override
  void dispose() {
    _clip.layer = null;
    super.dispose();
  }

  /// How far along each lobe its control points sit — [RouteTicket]'s ease.
  static const double _ease = 0.5;

  /// The card's outline: rounded corners, and a V notch in each side at
  /// [seam] from the top.
  static Path passPath(Size size, double seam) {
    final double w = size.width;
    final double h = size.height;
    final double corner = math.min(
      RouteTicket.cornerRadius,
      math.min(w, h) / 2,
    );
    const double depth = RouteTicket.notchDepth;
    const double half = RouteTicket.notchHalfWidth;
    const double tip = RouteTicket.notchTipRadius;
    final double y = seam;

    // Too small to cut — a card mid-layout, not one anyone reads.
    if (y - half < corner || y + half > h - corner || w < 2 * depth + 2) {
      return Path()..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(corner)),
      );
    }

    const double across = half - tip;
    const double down = depth - tip;
    const double ax = across * _ease;
    const double ay = down * (1 - _ease);

    // Clockwise from the top-left corner. Each notch runs from the edge,
    // [half] either side of the seam, in to the round of its tip — level
    // with the edge where it leaves it, square to it where it meets the tip.
    return Path()
      ..moveTo(corner, 0)
      ..lineTo(w - corner, 0)
      ..arcToPoint(Offset(w, corner), radius: Radius.circular(corner))
      // The right-hand notch, top to bottom.
      ..lineTo(w, y - half)
      ..cubicTo(w, y - half + ax, w - ay, y - tip, w - down, y - tip)
      ..arcToPoint(
        Offset(w - down, y + tip),
        radius: const Radius.circular(tip),
        clockwise: false,
      )
      ..cubicTo(w - ay, y + tip, w, y + half - ax, w, y + half)
      ..lineTo(w, h - corner)
      ..arcToPoint(Offset(w - corner, h), radius: Radius.circular(corner))
      ..lineTo(corner, h)
      ..arcToPoint(Offset(0, h - corner), radius: Radius.circular(corner))
      // The left-hand notch, its mirror image, bottom to top.
      ..lineTo(0, y + half)
      ..cubicTo(0, y + half - ax, ay, y + tip, down, y + tip)
      ..arcToPoint(
        Offset(down, y - tip),
        radius: const Radius.circular(tip),
        clockwise: false,
      )
      ..cubicTo(ay, y - tip, 0, y - half + ax, 0, y - half)
      ..lineTo(0, corner)
      ..arcToPoint(Offset(corner, 0), radius: Radius.circular(corner))
      ..close();
  }
}
