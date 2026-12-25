import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';

/// Decorative Code-128-style barcode. Bar widths are derived from the booking
/// reference, so the same ticket always draws the same code.
class BarcodeStrip extends StatelessWidget {
  const BarcodeStrip({
    super.key,
    required this.value,
    this.height = 72,
    this.color = AppColors.ink,
  });

  final String value;
  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _BarcodePainter(value: value, color: color),
      ),
    );
  }
}

class _BarcodePainter extends CustomPainter {
  _BarcodePainter({required this.value, required this.color});

  final String value;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;

    // Deterministic pseudo-random stream seeded by the reference string.
    var seed = value.codeUnits.fold<int>(
      7,
      (acc, unit) => (acc * 31 + unit) & 0xFFFFF,
    );
    int next(int max) {
      seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
      return seed % max;
    }

    const unit = 2.4;
    var x = 0.0;
    while (x < size.width) {
      final barUnits = 1 + next(3); // 1–3 units wide
      final gapUnits = 1 + next(3);
      final width = barUnits * unit;
      if (x + width > size.width) break;
      canvas.drawRect(Rect.fromLTWH(x, 0, width, size.height), paint);
      x += width + gapUnits * unit;
    }
  }

  @override
  bool shouldRepaint(_BarcodePainter old) =>
      old.value != value || old.color != color;
}
