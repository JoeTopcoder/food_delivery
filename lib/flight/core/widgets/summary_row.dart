import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// "Room · 2 nights        $296.00" — one line of a breakdown, label left and
/// figure right. [emphasis] is the total at the foot of one.
class SummaryRow extends StatelessWidget {
  const SummaryRow({
    super.key,
    required this.label,
    required this.value,
    this.emphasis = false,
    this.valueColor,
  });

  final String label;
  final String value;
  final bool emphasis;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: emphasis ? 14.5 : 13,
                fontWeight: emphasis ? FontWeight.w700 : FontWeight.w500,
                letterSpacing: -0.1,
                color: emphasis ? AppColors.ink : AppColors.inkMuted,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            value,
            style: TextStyle(
              fontSize: emphasis ? 18 : 13.5,
              fontWeight: FontWeight.w700,
              letterSpacing: emphasis ? -0.35 : -0.15,
              color:
                  valueColor ?? (emphasis ? AppColors.primary : AppColors.ink),
            ),
          ),
        ],
      ),
    );
  }
}
