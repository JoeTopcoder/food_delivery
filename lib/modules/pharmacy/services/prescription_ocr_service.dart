import 'package:flutter_tesseract_ocr/flutter_tesseract_ocr.dart';
import '../../../utils/app_logger.dart';

/// On-device OCR over a prescription image to suggest the patient's name.
///
/// Runs Tesseract fully on-device — the image never leaves the phone for OCR.
/// The result is only ever a *suggestion* pre-filled into an editable field;
/// the customer confirms it, and a pharmacist checks the real image, so a wrong
/// or missing guess is harmless. PDFs are not handled (Tesseract needs an image
/// path); callers should only pass photo pages.
class PrescriptionOcrService {
  /// Returns a best-guess patient name, or null when nothing confident is found.
  /// Never throws — OCR failure just yields null so the flow is never blocked.
  Future<String?> extractPatientName(String imagePath) async {
    String text;
    try {
      text = await FlutterTesseractOcr.extractText(imagePath, language: 'eng');
    } catch (e) {
      AppLogger.error('Prescription OCR failed: $e');
      return null;
    }
    final lines = text
        .split(RegExp(r'[\r\n]+'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    return _findPatientName(lines);
  }

  // Lines that are clearly NOT the patient (prescriber, clinic, drug, etc.).
  static final _reject = RegExp(
    r'\b(dr\.?|doctor|physician|m\.?d\.?|clinic|hospital|medical|centre|center|'
    r'pharmacy|rx|prescription|tab|cap|mg|ml|tablet|capsule|sig|daily|licen[cs]e|'
    r'reg\.?\s*no|signature|date|address|tel|phone|age|sex|dob)\b',
    caseSensitive: false,
  );

  // A plausible person name: 2–4 capitalised-ish alpha words.
  static final _nameShape =
      RegExp(r"^[A-Za-z][A-Za-z'.\-]+(\s+[A-Za-z][A-Za-z'.\-]+){1,3}$");

  String? _findPatientName(List<String> lines) {
    // 1) Prefer a value after a patient-name label on the same line.
    final labelRe = RegExp(
      r"(?:patient(?:'s)?\s*name|patient|pt\.?\s*name|pt\.?|name|for)\s*[:#]\s*(.+)",
      caseSensitive: false,
    );
    for (final l in lines) {
      final m = labelRe.firstMatch(l);
      if (m == null) continue;
      final v = m.group(1)!.trim();
      final cleaned = _sanitize(v);
      if (_looksLikeName(cleaned)) return cleaned;
    }
    // 2) Else the first standalone line that looks like a person's name.
    for (final l in lines) {
      final cleaned = _sanitize(l);
      if (_looksLikeName(cleaned)) return cleaned;
    }
    return null;
  }

  String _sanitize(String s) => s
      .replaceAll(RegExp(r"[^A-Za-z\s.'-]"), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  bool _looksLikeName(String s) {
    if (s.length < 3 || s.length > 48) return false;
    if (!_nameShape.hasMatch(s)) return false;
    if (_reject.hasMatch(s)) return false;
    return true;
  }
}
