import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';

/// A short confirmation floated over the foot of the screen — "We'll notify
/// you…", "Notification removed · Undo".
///
/// Ink rather than a colour: it is the app talking, not a status, and a
/// floating pill in brand blue would read as one more button. [lift] raises it
/// clear of a bar pinned to the foot of a pushed screen, which (unlike the tab
/// bar) the scaffold does not know to avoid.
void showStatusSnack(
  BuildContext context,
  String message, {
  IconData? icon,
  String? actionLabel,
  VoidCallback? onAction,
  double lift = 0,
}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.ink,
        elevation: 0,
        margin: EdgeInsets.fromLTRB(20, 0, 20, 16 + lift),
        padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
        duration: const Duration(milliseconds: 3200),
        // An Undo is offered for the moment, not kept on screen until it is
        // answered — the default for a snack bar with an action.
        persist: false,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        content: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 17, color: AppColors.primaryOnDark),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Text(
                message,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  height: 1.3,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.1,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
        action: actionLabel == null
            ? null
            : SnackBarAction(
                label: actionLabel,
                textColor: AppColors.primaryOnDark,
                onPressed: onAction ?? () {},
              ),
      ),
    );
}
