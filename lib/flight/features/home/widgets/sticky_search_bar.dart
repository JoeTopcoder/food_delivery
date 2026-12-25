import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/widgets/press_effect.dart';

/// The search, folded into one white pill on the pinned home bar once the
/// search card has scrolled away.
///
/// It reads back the trip already set up — route, dates, who is flying — so
/// the search is never more than a tap away however far down the page goes.
/// The round button runs it as it stands; anywhere else on the pill brings
/// the full card back to change it.
class StickySearchBar extends StatelessWidget {
  const StickySearchBar({
    super.key,
    required this.route,
    required this.details,
    required this.onEdit,
    required this.onSearch,
  });

  /// "DPS → CGK"
  final String route;

  /// "Fri, 4 Sep · 1 Adult · Economy"
  final String details;

  final VoidCallback onEdit;
  final VoidCallback onSearch;

  static const double height = 48;

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: onEdit,
      scale: 0.98,
      child: Container(
        height: height,
        padding: const EdgeInsets.fromLTRB(16, 0, 5, 0),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(100),
        ),
        child: Row(
          children: [
            const Icon(
              AppIcons.planeOutline,
              size: 17,
              color: AppColors.primary,
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    route,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13.5,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.15,
                      color: AppColors.ink,
                    ),
                  ),
                  Text(
                    details,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      height: 1.25,
                      fontWeight: FontWeight.w500,
                      color: AppColors.inkFaint,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Semantics(
              button: true,
              label: 'Search flights',
              child: PressEffect(
                onTap: onSearch,
                scale: 0.88,
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: const BoxDecoration(
                    gradient: AppColors.actionGradient,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    AppIcons.search,
                    size: 17,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
