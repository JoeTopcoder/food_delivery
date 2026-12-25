import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

/// Avatar that shows a remote portrait when it can and falls back to tinted
/// initials, so the UI never depends on the network to look finished.
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    super.key,
    required this.name,
    this.imageUrl,
    this.size = 46,
    this.ringColor,
  });

  final String name;
  final String? imageUrl;
  final double size;
  final Color? ringColor;

  String get _initials {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.characters.first.toUpperCase();
    return (parts.first.characters.first + parts.last.characters.first)
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primary, AppColors.primaryDeep],
        ),
      ),
      child: Text(
        _initials,
        style: TextStyle(
          fontSize: size * 0.36,
          fontWeight: FontWeight.w700,
          color: Colors.white,
          letterSpacing: -0.15,
        ),
      ),
    );

    return Container(
      padding: EdgeInsets.all(ringColor == null ? 0 : 2.5),
      decoration: BoxDecoration(shape: BoxShape.circle, color: ringColor),
      child: ClipOval(
        child: imageUrl == null
            ? fallback
            : Image.network(
                imageUrl!,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallback,
                loadingBuilder: (context, child, progress) =>
                    progress == null ? child : fallback,
              ),
      ),
    );
  }
}
