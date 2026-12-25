import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart' show Theme;

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/primary_button.dart';

/// Opens a day · month · year wheel in the app's sheet and resolves to the
/// date chosen, or null if the sheet was dismissed.
///
/// A wheel rather than a month grid: a birthday is decades back and a
/// passport expiry years ahead, and a grid makes you page there a month at a
/// time. Done takes whatever the wheel shows, so the date it opens on is a
/// one-tap answer.
Future<DateTime?> showDateSheet(
  BuildContext context, {
  required String title,
  String? subtitle,
  required DateTime initial,
  required DateTime first,
  required DateTime last,
}) {
  final DateTime start = initial.isBefore(first)
      ? first
      : (initial.isAfter(last) ? last : initial);
  DateTime picked = start;

  return showAppSheet<DateTime>(
    context,
    title: title,
    subtitle: subtitle,
    children: [
      SizedBox(
        height: 196,
        child: CupertinoTheme(
          data: CupertinoThemeData(
            primaryColor: AppColors.primary,
            textTheme: CupertinoTextThemeData(
              // The wheel swaps in the platform's own typeface and ignores
              // the one around it, so the app's is handed over explicitly —
              // taken off the theme, never named here.
              dateTimePickerTextStyle: _wheelStyle(context),
              pickerTextStyle: _wheelStyle(context),
            ),
          ),
          child: CupertinoDatePicker(
            mode: CupertinoDatePickerMode.date,
            dateOrder: DatePickerDateOrder.dmy,
            initialDateTime: start,
            minimumDate: first,
            maximumDate: last,
            itemExtent: 38,
            onDateTimeChanged: (date) => picked = date,
            // The band is painted over the wheel, not under it, so it is a
            // faint brand tint — enough to mark the row, never enough to
            // grey out the date it marks.
            selectionOverlayBuilder:
                (context, {required columnCount, required selectedIndex}) =>
                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.horizontal(
                          left: Radius.circular(selectedIndex == 0 ? 14 : 0),
                          right: Radius.circular(
                            selectedIndex == columnCount - 1 ? 14 : 0,
                          ),
                        ),
                      ),
                    ),
          ),
        ),
      ),
    ],
    footer: Builder(
      builder: (sheet) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: PrimaryButton(
          label: 'Done',
          expand: true,
          onTap: () => Navigator.of(sheet).pop(picked),
        ),
      ),
    ),
  );
}

TextStyle _wheelStyle(BuildContext context) =>
    (Theme.of(context).textTheme.bodyLarge ?? const TextStyle()).copyWith(
      inherit: false,
      fontSize: 19,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.2,
      color: AppColors.ink,
    );
