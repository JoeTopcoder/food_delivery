import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import 'ticket_clipper.dart';

/// A card punched with a notch on each side, so it reads as a tear-off ticket
/// — the same shape the boarding pass uses, sized for a list tile.
///
/// A `Container` with a border inside a [ClipPath] would not do: the clip
/// shaves the border off at the notches and leaves the notch arcs themselves
/// unstroked, so the outline breaks exactly where the shape is most distinctive.
/// The fill and the hairline are painted from the very same path the clip is
/// cut from instead — one shape, drawn three times.
class TicketCard extends StatelessWidget {
  const TicketCard({
    super.key,
    required this.child,
    required this.notchFromBottom,
    this.radius = 24,
    this.notchRadius = 11,
    this.color = AppColors.surface,
    this.borderColor = AppColors.lineOnCanvas,
  });

  final Widget child;

  /// Distance from the bottom edge to the centre of the notches. Line the
  /// card's own tear-off rule up with this and the two read as one perforation.
  final double notchFromBottom;

  final double radius;
  final double notchRadius;
  final Color color;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    final clipper = TicketClipper(
      notchOffsetFromBottom: notchFromBottom,
      radius: radius,
      notchRadius: notchRadius,
    );

    return CustomPaint(
      painter: _TicketShape(clipper: clipper, fill: color),
      foregroundPainter: _TicketShape(clipper: clipper, stroke: borderColor),
      child: ClipPath(clipper: clipper, child: child),
    );
  }
}

class _TicketShape extends CustomPainter {
  const _TicketShape({required this.clipper, this.fill, this.stroke});

  final TicketClipper clipper;
  final Color? fill;
  final Color? stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final Path path = clipper.getClip(size);
    if (fill != null) {
      canvas.drawPath(path, Paint()..color = fill!);
    }
    if (stroke != null) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = stroke!,
      );
    }
  }

  @override
  bool shouldRepaint(_TicketShape oldDelegate) =>
      oldDelegate.fill != fill ||
      oldDelegate.stroke != stroke ||
      oldDelegate.clipper.shouldReclip(clipper);
}
