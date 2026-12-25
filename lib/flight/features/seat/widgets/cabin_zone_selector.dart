import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';

/// Row of cabin-zone chips: 1 · 2 · 3.
class CabinZoneSelector extends StatelessWidget {
  const CabinZoneSelector({
    super.key,
    required this.zones,
    required this.selected,
    required this.onChanged,
  });

  final List<int> zones;
  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < zones.length; i++)
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: GestureDetector(
              onTap: () => onChanged(zones[i]),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: zones[i] == selected
                      ? AppColors.primary
                      : AppColors.surface,
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(
                    color: zones[i] == selected
                        ? AppColors.primary
                        : AppColors.lineOnCanvas,
                  ),
                ),
                child: Text(
                  '${i + 1}',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: zones[i] == selected ? Colors.white : AppColors.ink,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
