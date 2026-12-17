import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';

/// Controller for [SignaturePad]. Use [isEmpty] to check if anything was drawn,
/// [clear] to reset, and [toPngBytes] to export the drawing as a PNG.
class SignaturePadController extends ChangeNotifier {
  final List<List<Offset>> _strokes = [];
  List<Offset> _current = [];
  final GlobalKey _boundaryKey = GlobalKey();

  GlobalKey get boundaryKey => _boundaryKey;
  List<List<Offset>> get strokes => _strokes;
  List<Offset> get current => _current;

  bool get isEmpty => _strokes.isEmpty && _current.isEmpty;

  void startStroke(Offset p) {
    _current = [p];
    notifyListeners();
  }

  void appendPoint(Offset p) {
    _current.add(p);
    notifyListeners();
  }

  void endStroke() {
    if (_current.isNotEmpty) {
      _strokes.add(List<Offset>.from(_current));
      _current = [];
      notifyListeners();
    }
  }

  void clear() {
    _strokes.clear();
    _current = [];
    notifyListeners();
  }

  /// Renders the signature area to a white-background PNG.
  Future<Uint8List?> toPngBytes({double pixelRatio = 2.0}) async {
    final ctx = _boundaryKey.currentContext;
    if (ctx == null) return null;
    final boundary = ctx.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final image = await boundary.toImage(pixelRatio: pixelRatio);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data?.buffer.asUint8List();
  }
}

class SignaturePad extends StatelessWidget {
  final SignaturePadController controller;
  final double height;
  final Color strokeColor;
  final Color backgroundColor;

  const SignaturePad({
    super.key,
    required this.controller,
    this.height = 180,
    this.strokeColor = const Color(0xFF111111),
    this.backgroundColor = Colors.white,
  });

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      key: controller.boundaryKey,
      child: Container(
        height: height,
        width: double.infinity,
        color: backgroundColor,
        child: GestureDetector(
          onPanStart: (d) => controller.startStroke(d.localPosition),
          onPanUpdate: (d) => controller.appendPoint(d.localPosition),
          onPanEnd: (_) => controller.endStroke(),
          child: AnimatedBuilder(
            animation: controller,
            builder: (context, _) => CustomPaint(
              painter: _SignaturePainter(controller, strokeColor),
              size: Size.infinite,
            ),
          ),
        ),
      ),
    );
  }
}

class _SignaturePainter extends CustomPainter {
  final SignaturePadController controller;
  final Color strokeColor;
  _SignaturePainter(this.controller, this.strokeColor)
      : super(repaint: controller);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = strokeColor
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    void drawStroke(List<Offset> pts) {
      if (pts.isEmpty) return;
      if (pts.length == 1) {
        canvas.drawPoints(ui.PointMode.points, pts, paint);
        return;
      }
      final path = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (var i = 1; i < pts.length; i++) {
        path.lineTo(pts[i].dx, pts[i].dy);
      }
      canvas.drawPath(path, paint);
    }

    for (final s in controller.strokes) {
      drawStroke(s);
    }
    drawStroke(controller.current);
  }

  @override
  bool shouldRepaint(covariant _SignaturePainter oldDelegate) => true;
}
