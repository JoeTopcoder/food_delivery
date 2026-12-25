import 'package:material_ui/material_ui.dart';

/// Rounded card with a punched notch on each side — the classic tear-off.
class TicketClipper extends CustomClipper<Path> {
  TicketClipper({
    required this.notchOffsetFromBottom,
    this.radius = 30,
    this.notchRadius = 15,
  });

  /// Distance from the bottom edge to the centre of the notches.
  final double notchOffsetFromBottom;
  final double radius;
  final double notchRadius;

  @override
  Path getClip(Size size) {
    final body = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
      );

    final y = size.height - notchOffsetFromBottom;
    final left = Path()
      ..addOval(Rect.fromCircle(center: Offset(0, y), radius: notchRadius));
    final right = Path()
      ..addOval(
        Rect.fromCircle(center: Offset(size.width, y), radius: notchRadius),
      );

    return Path.combine(
      PathOperation.difference,
      Path.combine(PathOperation.difference, body, left),
      right,
    );
  }

  @override
  bool shouldReclip(TicketClipper old) =>
      old.notchOffsetFromBottom != notchOffsetFromBottom ||
      old.radius != radius ||
      old.notchRadius != notchRadius;
}
