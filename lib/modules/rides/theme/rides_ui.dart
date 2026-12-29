// HotBite Rides — shared design system for the passenger bidding flow.
//
// One palette + a handful of reusable building blocks so every rides screen
// reads as one product: bold rounded type, chunky pill buttons, cream cards,
// and a stylised street backdrop (we have no paid maps key — this is art, not
// a live map).

import 'package:material_ui/material_ui.dart';

/// Palette extracted from the approved mockups.
class RidesColors {
  static const orange = Color(0xFFF2541B); // primary action
  static const ink = Color(0xFF2B1812);    // near-black brown text / dark pills
  static const green = Color(0xFF0E5C44);  // accent / parish / success
  static const cream = Color(0xFFFBF0E6);  // page + card background
  static const peach = Color(0xFFFCE7D6);  // soft buttons / chips
  static const airport = Color(0xFFC7DEE6);// airport tile / sky
  static const sky = Color(0xFFBFD8E0);
  static const sos = Color(0xFFC0261C);    // emergency red
  static const mapLand = Color(0xFFF3E3D3);
  static const mapGreen = Color(0xFFBFE0C8);
  static const mapBlue = Color(0xFFBFD8E0);
  static const muted = Color(0xFF8A6F5E);  // secondary text on cream
}

/// Big bold text styles.
class RidesText {
  static const hero = TextStyle(fontSize: 44, fontWeight: FontWeight.w800, color: RidesColors.ink, height: 1.0);
  static const h1 = TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: RidesColors.ink, height: 1.05);
  static const h2 = TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: RidesColors.ink);
  static const title = TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: RidesColors.ink);
  static const body = TextStyle(fontSize: 15, color: RidesColors.ink);
  static const muted = TextStyle(fontSize: 14, color: RidesColors.muted);
}

/// Full-width primary pill button.
class RidesButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final Color color;
  final Color textColor;
  final bool loading;
  final double height;
  const RidesButton(this.label, {super.key, this.onTap, this.color = RidesColors.orange,
    this.textColor = RidesColors.ink, this.loading = false, this.height = 62});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity, height: height,
        child: Material(
          color: onTap == null ? color.withValues(alpha: 0.5) : color,
          borderRadius: BorderRadius.circular(height / 2),
          child: InkWell(
            borderRadius: BorderRadius.circular(height / 2),
            onTap: loading ? null : onTap,
            child: Center(
              child: loading
                  ? SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5, color: textColor))
                  : Text(label, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: textColor)),
            ),
          ),
        ),
      );
}

/// Soft peach secondary button (pill), e.g. "Change", "Edit", "Start".
class RidesSoftButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final Color bg;
  final Color fg;
  const RidesSoftButton(this.label, {super.key, this.onTap, this.bg = RidesColors.peach, this.fg = RidesColors.ink});

  @override
  Widget build(BuildContext context) => Material(
        color: bg,
        borderRadius: BorderRadius.circular(28),
        child: InkWell(
          borderRadius: BorderRadius.circular(28),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
            child: Text(label, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: fg)),
          ),
        ),
      );
}

/// Rounded white card.
class RidesCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;
  const RidesCard({super.key, required this.child, this.padding = const EdgeInsets.all(20), this.color = Colors.white});
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(24)),
        padding: padding,
        child: child,
      );
}

/// Small circular back button on a cream/map background.
class RidesBackButton extends StatelessWidget {
  final VoidCallback? onTap;
  const RidesBackButton({super.key, this.onTap});
  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white, shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap ?? () => Navigator.of(context).maybePop(),
          child: const SizedBox(width: 56, height: 56, child: Icon(Icons.chevron_left, size: 30, color: RidesColors.ink)),
        ),
      );
}

/// A stylised street-grid backdrop (not a real map — we have no maps key).
/// Optionally paints a route polyline and a car marker between two fractional
/// points for the trip screen.
class RidesMapBackdrop extends StatelessWidget {
  final List<Offset>? route;   // fractional (0..1) points for a polyline
  final Offset? car;           // fractional car position
  final Offset? origin;        // fractional origin dot
  final Offset? dest;          // fractional destination pin
  const RidesMapBackdrop({super.key, this.route, this.car, this.origin, this.dest});

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _MapPainter(route: route, car: car, origin: origin, dest: dest),
        size: Size.infinite,
      );
}

class _MapPainter extends CustomPainter {
  final List<Offset>? route;
  final Offset? car;
  final Offset? origin;
  final Offset? dest;
  _MapPainter({this.route, this.car, this.origin, this.dest});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.drawRect(Offset.zero & size, Paint()..color = RidesColors.mapLand);

    // A couple of green / blue blocks.
    final block = Paint()..color = RidesColors.mapGreen;
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(-0.05 * w, 0.55 * h, 0.35 * w, 0.4 * h), const Radius.circular(18)), block);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0.72 * w, 0.05 * h, 0.4 * w, 0.28 * h), const Radius.circular(18)), block);
    final water = Paint()..color = RidesColors.mapBlue;
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0.6 * w, 0.72 * h, 0.6 * w, 0.4 * h), const Radius.circular(18)), water);

    // Faint building blocks.
    final bldg = Paint()..color = const Color(0x14000000);
    for (final o in [const Offset(0.18, 0.2), const Offset(0.46, 0.34), const Offset(0.66, 0.22), const Offset(0.4, 0.62)]) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(o.dx * w, o.dy * h, 0.12 * w, 0.12 * h), const Radius.circular(10)), bldg);
    }

    // White road grid (a few diagonals for a city feel).
    final road = Paint()..color = Colors.white..strokeWidth = 16..strokeCap = StrokeCap.round;
    for (final fx in [0.18, 0.5, 0.82]) {
      canvas.drawLine(Offset(fx * w - 40, 0), Offset(fx * w + 60, h), road);
    }
    for (final fy in [0.28, 0.6, 0.88]) {
      canvas.drawLine(Offset(0, fy * h - 30), Offset(w, fy * h + 40), road);
    }

    // Route polyline.
    if (route != null && route!.length >= 2) {
      final p = Paint()..color = RidesColors.orange..strokeWidth = 8..style = PaintingStyle.stroke..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
      final path = Path()..moveTo(route!.first.dx * w, route!.first.dy * h);
      for (final pt in route!.skip(1)) {
        path.lineTo(pt.dx * w, pt.dy * h);
      }
      canvas.drawPath(path, p);
    }

    // Origin dot.
    if (origin != null) {
      final c = Offset(origin!.dx * w, origin!.dy * h);
      canvas.drawCircle(c, 22, Paint()..color = RidesColors.orange.withValues(alpha: 0.25));
      canvas.drawCircle(c, 11, Paint()..color = RidesColors.orange);
      canvas.drawCircle(c, 6, Paint()..color = Colors.white);
    }
    // Destination pin.
    if (dest != null) {
      final c = Offset(dest!.dx * w, dest!.dy * h);
      canvas.drawCircle(c, 14, Paint()..color = RidesColors.ink);
      canvas.drawCircle(c.translate(0, 0), 5, Paint()..color = Colors.white);
    }
    // Car marker.
    if (car != null) {
      final c = Offset(car!.dx * w, car!.dy * h);
      canvas.drawCircle(c, 20, Paint()..color = Colors.white);
      final body = RRect.fromRectAndRadius(Rect.fromCenter(center: c, width: 16, height: 24), const Radius.circular(5));
      canvas.drawRRect(body, Paint()..color = RidesColors.ink);
    }
  }

  @override
  bool shouldRepaint(covariant _MapPainter old) =>
      old.car != car || old.route != route || old.origin != origin || old.dest != dest;
}
