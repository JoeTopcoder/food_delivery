import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import 'press_effect.dart';

/// A strip of filter pills — "All · SUV · MPV · Luxury".
///
/// The live pill goes solid brand blue, the same way a chosen seat or fare
/// card does, so the app only ever says "chosen" one way. The strip scrolls
/// edge to edge; [padding] is what lines its first pill up with the gutter.
class ChoicePills<T> extends StatelessWidget {
  const ChoicePills({
    super.key,
    required this.options,
    required this.value,
    required this.labelOf,
    required this.onChanged,
    this.iconOf,
    this.padding = const EdgeInsets.symmetric(horizontal: 20),
  });

  final List<T> options;
  final T value;
  final String Function(T option) labelOf;
  final IconData? Function(T option)? iconOf;
  final ValueChanged<T> onChanged;
  final EdgeInsets padding;

  static const double height = 40;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: padding,
        physics: const BouncingScrollPhysics(),
        clipBehavior: Clip.none,
        itemCount: options.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final T option = options[i];
          final bool selected = option == value;
          final IconData? icon = iconOf?.call(option);
          final Color foreground = selected ? Colors.white : AppColors.ink;

          return PressEffect(
            onTap: () => onChanged(option),
            scale: 0.94,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              padding: const EdgeInsets.symmetric(horizontal: 16),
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
                  if (icon != null) ...[
                    Icon(icon, size: 15, color: foreground),
                    const SizedBox(width: 7),
                  ],
                  Text(
                    labelOf(option),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.1,
                      color: foreground,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
