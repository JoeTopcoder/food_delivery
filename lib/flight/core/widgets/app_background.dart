import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// The page wash behind the secondary tabs: a flat top-to-bottom gradient,
/// no ornament.
class AppBackground extends StatelessWidget {
  const AppBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(gradient: AppColors.canvasGradient),
      child: child,
    );
  }
}
