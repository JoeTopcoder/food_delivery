import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_icons.dart';

/// A photo off the network that falls back to a quiet brand-tinted plate with
/// an icon on it, so a card never depends on the network to look finished —
/// the same promise [UserAvatar] makes for portraits.
///
/// The plate shows while the photo loads too, and the photo fades up over it
/// once it has a frame, rather than popping in.
class RemotePhoto extends StatelessWidget {
  const RemotePhoto({
    super.key,
    required this.url,
    this.icon = AppIcons.gallery,
    this.radius = 0,
  });

  final String? url;

  /// Shown on the fallback plate — a building for a hotel, a car for a car.
  final IconData icon;

  final double radius;

  @override
  Widget build(BuildContext context) {
    final Widget plate = _Plate(icon: icon);

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: url == null
          ? plate
          : Stack(
              fit: StackFit.expand,
              children: [
                plate,
                Image.network(
                  url!,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  frameBuilder: (context, child, frame, synchronous) {
                    if (synchronous) return child;
                    return AnimatedOpacity(
                      opacity: frame == null ? 0 : 1,
                      duration: const Duration(milliseconds: 320),
                      curve: Curves.easeOut,
                      child: child,
                    );
                  },
                ),
              ],
            ),
    );
  }
}

class _Plate extends StatelessWidget {
  const _Plate({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFDDE3F7), AppColors.primarySoft, Color(0xFFF3F5FC)],
        ),
      ),
      child: Center(
        child: Icon(
          icon,
          size: 28,
          color: AppColors.primary.withValues(alpha: 0.32),
        ),
      ),
    );
  }
}
