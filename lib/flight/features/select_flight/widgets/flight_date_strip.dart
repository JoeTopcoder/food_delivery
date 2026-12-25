import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';

/// A week of travel dates, one small card a day: the weekday over the date.
///
/// Kept compact — it is a quick switch above the results, not the page's
/// subject. The chosen day is solid brand blue, the way every chosen state
/// in the app is; a sold-out day fades and stops taking taps.
class FlightDateStrip extends StatelessWidget {
  const FlightDateStrip({
    super.key,
    required this.days,
    required this.selected,
    required this.onChanged,
    this.soldOut = const <DateTime>{},
    this.padding = const EdgeInsets.symmetric(horizontal: 20),
  });

  final List<DateTime> days;
  final DateTime selected;
  final ValueChanged<DateTime> onChanged;

  final Set<DateTime> soldOut;

  final EdgeInsets padding;

  static const double _cardWidth = 52;
  static const double height = 60;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: padding,
        itemCount: days.length,
        clipBehavior: Clip.none,
        physics: const BouncingScrollPhysics(),
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final DateTime day = days[index];
          return _DateCard(
            day: day,
            width: _cardWidth,
            selected: DateUtils.isSameDay(day, selected),
            available: !soldOut.contains(day),
            onTap: () => onChanged(day),
          );
        },
      ),
    );
  }
}

class _DateCard extends StatelessWidget {
  const _DateCard({
    required this.day,
    required this.width,
    required this.selected,
    required this.available,
    required this.onTap,
  });

  final DateTime day;
  final double width;
  final bool selected;
  final bool available;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color accent = selected
        ? Colors.white
        : available
        ? AppColors.ink
        : AppColors.inkFaint;
    final Color label = selected
        ? Colors.white.withValues(alpha: 0.78)
        : available
        ? AppColors.inkMuted
        : AppColors.inkFaint;

    return GestureDetector(
      onTap: available ? onTap : null,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOut,
        width: width,
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.lineOnCanvas,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              Fmt.weekday(day),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.05,
                color: label,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              day.day.toString(),
              style: TextStyle(
                fontSize: 17,
                height: 1.1,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
                color: accent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
