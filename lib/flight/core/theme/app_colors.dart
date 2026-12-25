import 'package:material_ui/material_ui.dart';

/// Central palette for the flight module.
///
/// Aligned to the HotBite brand theme (see `lib/utils/theme_service.dart`): a
/// HotBite blue [primary] (#155EEF) carries headers and every call to action,
/// a coral [secondary] (#FF6B5A) is the accent/price mark, on a light canvas
/// with crisp white cards and near-black ink. Kept as the same field names the
/// flight screens already use, so the whole module re-colours from here.
class AppColors {
  AppColors._();

  // Brand — HotBite blue
  static const primary = Color(0xFF155EEF);
  static const primaryDeep = Color(0xFF0B3DBF);
  static const primaryLift = Color(0xFF4B82F5);
  static const primarySoft = Color(0xFFE8F0FE);

  /// Brand blue is too dense to read on the night surfaces — use this instead.
  static const primaryOnDark = Color(0xFF9BBBFF);

  // Accent — HotBite coral (the price / highlight colour)
  static const secondary = Color(0xFFFF6B5A);
  static const secondarySoft = Color(0xFFFFE9E5);

  /// The coral dense enough to carry text on white.
  static const secondaryDeep = Color(0xFFE04A39);

  /// The darkest the brand goes (HotBite's secondary near-black navy).
  static const midnight = Color(0xFF0B1220);

  /// The deep backdrop the sign-up hold sits on.
  static const space = Color(0xFF0B1220);

  // Surfaces
  static const canvas = Color(0xFFF8FAFC);
  static const canvasTop = Color(0xFFF1F5FB);
  static const canvasBottom = Color(0xFFFFFFFF);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceAlt = Color(0xFFF2F4F7);

  // Text / ink
  static const ink = Color(0xFF101828);
  static const inkMuted = Color(0xFF475467);
  static const inkFaint = Color(0xFF667085);

  // Dark surfaces (boarding pass screen, chips, primary cards) — HotBite's
  // dark theme surfaces so a dark card reads as the brand turned down.
  static const night = Color(0xFF0B1220);
  static const nightAlt = Color(0xFF131C2E);
  static const nightLine = Color(0xFF26304A);

  // Lines & shadows
  static const line = Color(0xFFEAECF0);

  /// Hairline for controls sitting directly on the canvas.
  static const lineOnCanvas = Color(0xFFE4E7EC);

  static const danger = Color(0xFFD92D20);
  static const success = Color(0xFF12B76A);

  // The budget explorer's coin, and the pin it lights on the map.
  static const gold = Color(0xFFF0AE33);
  static const goldLift = Color(0xFFFFE6AC);
  static const goldDeep = Color(0xFF9C6510);

  /// Hairline around a white card that sits on the canvas.
  static Border get cardBorder => Border.all(color: lineOnCanvas);

  /// Hairline around a block nested inside a white card.
  static Border get innerBorder => Border.all(color: line);

  /// The headers — HotBite blue deepening under the status bar and lifting into
  /// the brand blue at the foot.
  static const LinearGradient brandGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF0B1220), Color(0xFF0E3FB8), primary],
    stops: [0.0, 0.55, 1.0],
  );

  /// Every call to action: the brand blue laid across the button.
  static const LinearGradient actionGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0xFF0B3DBF), primary, Color(0xFF4B82F5)],
    stops: [0.0, 0.55, 1.0],
  );

  /// The splash, full screen: dark navy easing down into brand blue.
  static const LinearGradient splashGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [midnight, Color(0xFF0E2A86), Color(0xFF134FCF), primary],
    stops: [0.0, 0.42, 0.82, 1.0],
  );

  /// Barely-there page wash behind the secondary tabs.
  static const LinearGradient canvasGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [canvasTop, canvas, canvasBottom],
    stops: [0.0, 0.45, 1.0],
  );
}
