import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_icons.dart';
import 'press_effect.dart';

/// − 2 + : a count the traveller nudges rather than types — guests, rooms,
/// bags, staff.
///
/// The plus takes the soft brand fill because it is the move people make most;
/// either end fades back once it has hit its limit.
class CounterStepper extends StatelessWidget {
  const CounterStepper({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 9,
  });

  final int value;
  final ValueChanged<int> onChanged;
  final int min;
  final int max;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _StepButton(
          icon: AppIcons.minus,
          enabled: value > min,
          onTap: () => onChanged(value - 1),
        ),
        SizedBox(
          width: 34,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: ScaleTransition(scale: animation, child: child),
            ),
            child: Text(
              '$value',
              key: ValueKey(value),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
                color: AppColors.ink,
              ),
            ),
          ),
        ),
        _StepButton(
          icon: AppIcons.add,
          enabled: value < max,
          emphasis: true,
          onTap: () => onChanged(value + 1),
        ),
      ],
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.enabled,
    required this.onTap,
    this.emphasis = false,
  });

  final IconData icon;
  final bool enabled;
  final bool emphasis;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: enabled ? onTap : null,
      enabled: enabled,
      scale: 0.88,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 160),
        opacity: enabled ? 1 : 0.38,
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: emphasis ? AppColors.primarySoft : AppColors.surface,
            shape: BoxShape.circle,
            border: Border.all(
              color: emphasis ? AppColors.primarySoft : AppColors.lineOnCanvas,
            ),
          ),
          child: Icon(
            icon,
            size: 16,
            color: emphasis ? AppColors.primary : AppColors.ink,
          ),
        ),
      ),
    );
  }
}
