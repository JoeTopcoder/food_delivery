import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/press_effect.dart';
import '../../../models/models.dart';

/// The fare cards for this flight. The live one goes solid brand blue — the
/// same colour the chosen seat takes, so the screen only ever says "chosen"
/// one way.
class CabinSelector extends StatelessWidget {
  const CabinSelector({
    super.key,
    required this.flight,
    required this.options,
    required this.value,
    required this.onChanged,
  });

  final Flight flight;
  final List<CabinClass> options;
  final CabinClass value;
  final ValueChanged<CabinClass> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final option in options) ...[
          Expanded(
            child: _ClassCard(
              cabin: option,
              price: flight.fareFor(option),
              seats: flight.seatsFor(option),
              selected: option == value,
              onTap: () => onChanged(option),
            ),
          ),
          if (option != options.last) const SizedBox(width: 12),
        ],
      ],
    );
  }
}

class _ClassCard extends StatelessWidget {
  const _ClassCard({
    required this.cabin,
    required this.price,
    required this.seats,
    required this.selected,
    required this.onTap,
  });

  final CabinClass cabin;
  final double price;
  final int seats;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final foreground = selected ? Colors.white : AppColors.ink;

    return PressEffect(
      onTap: onTap,
      scale: 0.95,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOut,
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.surface,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.lineOnCanvas,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Flexible(
                  child: Text(
                    cabin.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.15,
                      color: foreground,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Icon(AppIcons.seat, size: 13, color: foreground),
              ],
            ),
            const SizedBox(height: 10),
            // Stacked rather than set side by side: three cabins on one row
            // leaves a card too narrow to hold a fare and a seat count
            // shoulder to shoulder.
            Text(
              Fmt.money(price, decimals: false),
              maxLines: 1,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.35,
                color: selected ? Colors.white : AppColors.ink,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '$seats Seats',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: selected
                    ? Colors.white.withValues(alpha: 0.62)
                    : AppColors.inkFaint,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
