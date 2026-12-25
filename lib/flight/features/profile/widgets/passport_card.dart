import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/press_effect.dart';
import '../../../models/models.dart';
import '../data/passport_rules.dart';

/// A passport's data page, drawn on the night surface: the photo well, the
/// printed fields, a faint guilloche behind them and the two lines of the
/// machine-readable zone along the foot.
///
/// It is the traveller's most sensitive number, so it opens masked —
/// "C48•••37" — and the full number shows only while asked for. The MRZ masks
/// with it; a number hidden on one line and printed on the next is not hidden.
class PassportCard extends StatefulWidget {
  const PassportCard({super.key, required this.traveller});

  /// Must carry a passport.
  final Traveller traveller;

  @override
  State<PassportCard> createState() => _PassportCardState();
}

class _PassportCardState extends State<PassportCard> {
  bool _revealed = false;

  static String _date(DateTime? d) => d == null
      ? '—'
      : '${d.day.toString().padLeft(2, '0')} '
            '${Fmt.months[d.month - 1].toUpperCase()} ${d.year}';

  @override
  Widget build(BuildContext context) {
    final Traveller t = widget.traveller;
    final String number = t.passportNumber ?? '';
    final (String line1, String rawLine2) = PassportRules.mrz(t);
    // The number is the first nine characters of the second line.
    final String line2 = _revealed
        ? rawLine2
        : '${PassportRules.mask(number.toUpperCase()).padRight(9, '<').substring(0, 9)}'
              '${rawLine2.substring(9)}';

    return ClipRRect(
      borderRadius: BorderRadius.circular(26),
      child: Container(
        color: AppColors.night,
        child: Stack(
          children: [
            const Positioned.fill(
              child: CustomPaint(painter: _GuillochePainter()),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'PASSPORT · PASPOR',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.6,
                                color: Color(0x80FFFFFF),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              t.nationality == 'Indonesia'
                                  ? 'Republic of Indonesia'
                                  : t.nationality,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.2,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.nightAlt,
                          border: Border.all(color: AppColors.nightLine),
                        ),
                        child: const Icon(
                          AppIcons.global,
                          size: 19,
                          color: AppColors.primaryOnDark,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _PhotoWell(initials: t.initials),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _Field(
                              label: 'Surname',
                              value: t.lastName.toUpperCase(),
                            ),
                            const SizedBox(height: 11),
                            _Field(
                              label: 'Given names',
                              value: t.firstName.toUpperCase(),
                            ),
                            const SizedBox(height: 11),
                            _Field(
                              label: 'Nationality',
                              value: t.nationality.toUpperCase(),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _Field(
                          label: 'Date of birth',
                          value: _date(t.dateOfBirth),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _Field(
                          label: 'Date of expiry',
                          value: _date(t.passportExpiry),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: _Field(
                          label: 'Passport no.',
                          value: _revealed
                              ? number.toUpperCase()
                              : PassportRules.mask(number.toUpperCase()),
                          large: true,
                        ),
                      ),
                      const SizedBox(width: 12),
                      _RevealPill(
                        revealed: _revealed,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          setState(() => _revealed = !_revealed);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Divider(
                    height: 1,
                    thickness: 1,
                    color: AppColors.nightLine,
                  ),
                  const SizedBox(height: 12),
                  _MrzLine(text: line1),
                  const SizedBox(height: 4),
                  _MrzLine(text: line2),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PhotoWell extends StatelessWidget {
  const _PhotoWell({required this.initials});

  final String initials;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 78,
      height: 98,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.nightAlt,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.nightLine),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            initials,
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
              color: AppColors.primaryOnDark,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            width: 30,
            height: 3,
            decoration: BoxDecoration(
              color: AppColors.nightLine,
              borderRadius: BorderRadius.circular(100),
            ),
          ),
        ],
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({required this.label, required this.value, this.large = false});

  final String label;
  final String value;
  final bool large;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.1,
            color: Color(0x73FFFFFF),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: large ? 17 : 13.5,
            fontWeight: FontWeight.w700,
            letterSpacing: large ? 1.4 : 0.3,
            color: Colors.white,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _RevealPill extends StatelessWidget {
  const _RevealPill({required this.revealed, required this.onTap});

  final bool revealed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: onTap,
      scale: 0.92,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.nightAlt,
          borderRadius: BorderRadius.circular(100),
          border: Border.all(color: AppColors.nightLine),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              revealed ? AppIcons.eyeOff : AppIcons.eye,
              size: 14,
              color: Colors.white,
            ),
            const SizedBox(width: 6),
            Text(
              revealed ? 'Hide' : 'Show',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One line of the machine-readable zone. Always one line: it is shrunk to
/// the card rather than wrapped, as the printed zone would be.
class _MrzLine extends StatelessWidget {
  const _MrzLine({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          text,
          maxLines: 1,
          softWrap: false,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 1.5,
            color: Color(0x9EFFFFFF),
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

/// The fine interlaced waves security printing lays under a data page —
/// barely there, so the page reads as printed paper rather than as a flat
/// dark card.
class _GuillochePainter extends CustomPainter {
  const _GuillochePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = AppColors.primaryOnDark.withValues(alpha: 0.07);

    for (int band = 0; band < 14; band++) {
      final double base = size.height * 0.08 + band * size.height * 0.065;
      final double phase = band * 0.55;
      final Path wave = Path()..moveTo(0, base);
      for (double x = 0; x <= size.width; x += 4) {
        final double y =
            base +
            math.sin(x / size.width * math.pi * 3 + phase) * 9 +
            math.sin(x / size.width * math.pi * 7 + phase * 2) * 3;
        wave.lineTo(x, y);
      }
      canvas.drawPath(wave, paint);
    }

    // A rosette in the top-right, where a real page carries its emblem.
    final Offset centre = Offset(size.width - 40, 40);
    for (int ring = 0; ring < 6; ring++) {
      canvas.drawCircle(centre, 34.0 + ring * 9, paint);
    }
  }

  @override
  bool shouldRepaint(_GuillochePainter old) => false;
}
