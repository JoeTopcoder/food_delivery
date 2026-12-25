import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/widgets/payment_logo.dart';
import '../../../core/widgets/press_effect.dart';
import '../../../core/widgets/soft_tag.dart';
import '../../../models/models.dart';

/// A saved card, drawn as the card: chip, network mark, the number as it is
/// embossed, the holder and the expiry.
///
/// The default card is the chosen one, and the app says "chosen" one way —
/// solid brand blue with white type. The rest sit on white with the canvas
/// hairline, so a glance down the list finds the card checkout will use.
/// The network is its real logo on a small white tile ([PaymentLogo]), the
/// same one checkout shows, so a card reads the same in both places.
class PaymentCardVisual extends StatelessWidget {
  const PaymentCardVisual({
    super.key,
    required this.brand,
    required this.number,
    required this.holder,
    required this.expiry,
    this.highlighted = false,
    this.badge,
    this.onTap,
  });

  /// Null while the network is not yet known from the digits typed.
  final CardBrand? brand;

  /// "•••• •••• •••• 4242"
  final String number;

  /// "ARYA PRATAMA WIJAYA"
  final String holder;

  /// "08/29"
  final String expiry;
  final bool highlighted;

  /// "Default" — set in the top row.
  final String? badge;
  final VoidCallback? onTap;

  /// The ISO card's own proportions.
  static const double aspectRatio = 1.586;

  /// "Visa •••• 4242" → "•••• •••• •••• 4242", Amex as 4·6·5.
  static String maskedNumber(PaymentMethod card) => card.brand == CardBrand.amex
      ? '•••• •••••• •${card.last4}'
      : '•••• •••• •••• ${card.last4}';

  @override
  Widget build(BuildContext context) {
    final Color ink = highlighted ? Colors.white : AppColors.ink;
    final Color faint = highlighted
        ? Colors.white.withValues(alpha: 0.6)
        : AppColors.inkFaint;

    return PressEffect(
      onTap: onTap,
      scale: 0.98,
      child: AspectRatio(
        aspectRatio: aspectRatio,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: highlighted ? AppColors.primary : AppColors.surface,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: highlighted ? AppColors.primary : AppColors.lineOnCanvas,
            ),
          ),
          child: Stack(
            children: [
              // Two great arcs across the right-hand side — the card's art,
              // kept to a whisper so the number stays the loudest thing.
              Positioned(
                right: -70,
                top: -90,
                child: _Disc(
                  size: 230,
                  color: highlighted
                      ? Colors.white.withValues(alpha: 0.07)
                      : AppColors.primary.withValues(alpha: 0.035),
                ),
              ),
              Positioned(
                right: 20,
                bottom: -150,
                child: _Disc(
                  size: 260,
                  color: highlighted
                      ? Colors.white.withValues(alpha: 0.05)
                      : AppColors.primary.withValues(alpha: 0.03),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _Chip(onBrand: highlighted),
                        const Spacer(),
                        if (badge != null) ...[
                          SoftTag(
                            label: badge!,
                            icon: AppIcons.check,
                            background: Colors.white.withValues(alpha: 0.16),
                            foreground: Colors.white,
                            dense: true,
                          ),
                          const SizedBox(width: 10),
                        ],
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          child: brand == null
                              ? const SizedBox(key: ValueKey('none'))
                              : KeyedSubtree(
                                  key: ValueKey(brand),
                                  child: PaymentLogo.card(brand!, height: 30),
                                ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    SizedBox(
                      width: double.infinity,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          number,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.6,
                            color: ink,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: _Caption(
                            label: 'Card holder',
                            value: holder,
                            ink: ink,
                            faint: faint,
                          ),
                        ),
                        const SizedBox(width: 12),
                        _Caption(
                          label: 'Expires',
                          value: expiry,
                          ink: ink,
                          faint: faint,
                          end: true,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Disc extends StatelessWidget {
  const _Disc({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
  );
}

class _Caption extends StatelessWidget {
  const _Caption({
    required this.label,
    required this.value,
    required this.ink,
    required this.faint,
    this.end = false,
  });

  final String label;
  final String value;
  final Color ink;
  final Color faint;
  final bool end;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: end
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w500,
            color: faint,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value.toUpperCase(),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
            color: ink,
          ),
        ),
      ],
    );
  }
}

/// The card's contact chip: a rounded plate with its contact lines.
class _Chip extends StatelessWidget {
  const _Chip({required this.onBrand});

  final bool onBrand;

  @override
  Widget build(BuildContext context) {
    final Color line = onBrand
        ? Colors.white.withValues(alpha: 0.35)
        : AppColors.lineOnCanvas;
    return Container(
      width: 38,
      height: 28,
      decoration: BoxDecoration(
        color: onBrand
            ? Colors.white.withValues(alpha: 0.2)
            : AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: line),
      ),
      child: CustomPaint(painter: _ChipLines(color: line)),
    );
  }
}

class _ChipLines extends CustomPainter {
  const _ChipLines({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    final double third = size.width / 3;
    canvas
      ..drawLine(
        Offset(0, size.height / 2),
        Offset(third, size.height / 2),
        paint,
      )
      ..drawLine(
        Offset(third * 2, size.height / 2),
        Offset(size.width, size.height / 2),
        paint,
      )
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(third, size.height * 0.2, third, size.height * 0.6),
          const Radius.circular(3),
        ),
        paint..style = PaintingStyle.stroke,
      );
  }

  @override
  bool shouldRepaint(_ChipLines old) => old.color != color;
}
