import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/explore_data.dart';
import '../../../models/models.dart';

/// The answer in words: every destination the budget covers, cheapest first.
///
/// Each chip is driven by the same unlock animation its pin is, so a place
/// arrives here and on the map as one movement — the chip widens the row out
/// from nothing rather than appearing in it.
class DestinationStrip extends StatelessWidget {
  const DestinationStrip({
    super.key,
    required this.unlock,
    required this.selected,
    required this.onSelect,
  });

  final List<Animation<double>> unlock;
  final Destination? selected;
  final ValueChanged<Destination> onSelect;

  static const double height = 56;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: ListView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        children: [
          for (final (int i, Destination place)
              in ExploreData.destinations.indexed)
            _Chip(
              place: place,
              unlock: unlock[i],
              selected: selected?.code == place.code,
              onTap: () => onSelect(place),
            ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.place,
    required this.unlock,
    required this.selected,
    required this.onTap,
  });

  final Destination place;
  final Animation<double> unlock;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: unlock,
      builder: (context, child) {
        final double t = unlock.value.clamp(0.0, 1.0);
        if (t == 0) return const SizedBox.shrink();
        return Align(
          alignment: Alignment.centerLeft,
          widthFactor: t,
          child: Opacity(opacity: t, child: child),
        );
      },
      child: Padding(
        padding: const EdgeInsets.only(right: 8, top: 6, bottom: 6),
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? AppColors.primary : AppColors.surface,
              borderRadius: BorderRadius.circular(100),
              border: Border.all(
                color: selected ? AppColors.primary : AppColors.lineOnCanvas,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  place.city,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.15,
                    color: selected ? Colors.white : AppColors.ink,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  Fmt.money(place.price, decimals: false),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.1,
                    color: selected
                        ? Colors.white.withValues(alpha: 0.82)
                        : AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
