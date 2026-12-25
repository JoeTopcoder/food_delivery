import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// An icon set in a rounded square well — the mark at the head of a menu row,
/// an amenity, a document slot.
class IconTile extends StatelessWidget {
  const IconTile({
    super.key,
    required this.icon,
    this.size = 38,
    this.iconSize = 18,
    this.background = AppColors.surfaceAlt,
    this.foreground = AppColors.ink,
  });

  final IconData icon;
  final double size;
  final double iconSize;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background,
        // The same proportion the 38pt menu wells use, at any size.
        borderRadius: BorderRadius.circular(size * 0.34),
      ),
      child: Icon(icon, size: iconSize, color: foreground),
    );
  }
}
