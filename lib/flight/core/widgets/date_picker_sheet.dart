import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../data/mock_data.dart';
import '../theme/app_colors.dart';
import '../theme/app_icons.dart';
import '../utils/formatters.dart';
import 'primary_button.dart';
import 'press_effect.dart';

/// Opens the app's calendar as a bottom sheet and resolves to the day chosen
/// (date only), or null if the sheet was dismissed.
///
/// Days outside [firstDate]…[lastDate] are shown but cannot be picked.
/// [initialDate] opens preselected — clamped into range — so an existing
/// choice is one tap to keep; leave it null and the confirm button waits for
/// a pick.
///
/// Give [rangeStart] when the date being chosen closes a span that opens on
/// it — a return after a departure. The sheet then marks that day and lays a
/// soft band from it to the pick, so the choice reads as a trip, and its
/// subtitle counts the nights.
///
/// [today] is the app's clock ([MockData.now]) unless a caller says
/// otherwise — never the device's, so the calendar agrees with the rest of
/// the app about what day it is.
Future<DateTime?> showDatePickerSheet(
  BuildContext context, {
  required String title,
  required DateTime firstDate,
  required DateTime lastDate,
  DateTime? initialDate,
  DateTime? rangeStart,
  String? subtitle,
  DateTime? today,
}) => showModalBottomSheet<DateTime>(
  context: context,
  backgroundColor: Colors.transparent,
  // The calendar is taller than the default half-screen cap.
  isScrollControlled: true,
  builder: (_) => DatePickerSheet(
    title: title,
    subtitle: subtitle,
    firstDate: firstDate,
    lastDate: lastDate,
    initialDate: initialDate,
    rangeStart: rangeStart,
    today: today,
  ),
);

/// The sheet behind [showDatePickerSheet]: one month at a time, paged with
/// a swipe or the chevrons, with a jump to any month and year from the title
/// — a passport expiry can be twenty years out, and nobody should page
/// there a month at a time.
///
/// Every month is laid on six week rows, whatever it needs, so the sheet
/// holds still while it pages instead of twitching with each month's shape.
class DatePickerSheet extends StatefulWidget {
  const DatePickerSheet({
    super.key,
    required this.title,
    required this.firstDate,
    required this.lastDate,
    this.subtitle,
    this.initialDate,
    this.rangeStart,
    this.today,
  });

  final String title;

  /// A line under the title. In range mode the sheet writes its own — the
  /// departure and the nights — and this is ignored.
  final String? subtitle;

  final DateTime firstDate;
  final DateTime lastDate;
  final DateTime? initialDate;
  final DateTime? rangeStart;
  final DateTime? today;

  @override
  State<DatePickerSheet> createState() => _DatePickerSheetState();
}

const List<String> _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// A week row, and the round day mark inside it. The gap between them is
/// what keeps two picked days in neighbouring rows from touching.
const double _rowHeight = 46;
const double _dayDiameter = 40;
const double _weekdayHeight = 26;

/// The calendar's body — weekday row and six week rows — which the month
/// and year jump is laid over at exactly the same size.
const double _bodyHeight = _weekdayHeight + 6 * _rowHeight;

const Duration _fade = Duration(milliseconds: 200);

class _DatePickerSheetState extends State<DatePickerSheet> {
  late final DateTime _first = DateUtils.dateOnly(widget.firstDate);
  late final DateTime _last = _laterOf(
    DateUtils.dateOnly(widget.lastDate),
    _first,
  );
  late final DateTime _today = DateUtils.dateOnly(widget.today ?? MockData.now);
  late final DateTime? _rangeStart = widget.rangeStart == null
      ? null
      : DateUtils.dateOnly(widget.rangeStart!);

  late DateTime? _selected = widget.initialDate == null
      ? null
      : _clamp(DateUtils.dateOnly(widget.initialDate!));

  /// The month on screen, as an index from [_first]'s month.
  late int _page = _indexOf(_selected ?? _opening);
  late final PageController _pages = PageController(initialPage: _page);

  /// The month-and-year jump laid over the days, and the year it is showing.
  bool _jumping = false;
  late int _jumpYear = _shown.year;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  static DateTime _laterOf(DateTime a, DateTime b) => a.isBefore(b) ? b : a;

  DateTime _clamp(DateTime day) =>
      day.isBefore(_first) ? _first : (day.isAfter(_last) ? _last : day);

  /// Where the calendar opens with nothing picked: the span's opening day if
  /// there is one, else today, as long as either is in range.
  DateTime get _opening => _clamp(_rangeStart ?? _today);

  int _indexOf(DateTime day) =>
      (day.year - _first.year) * 12 + day.month - _first.month;

  DateTime _monthAt(int index) => DateTime(_first.year, _first.month + index);

  int get _monthCount => _indexOf(_last) + 1;

  DateTime get _shown => _monthAt(_page);

  void _select(DateTime day) {
    if (_selected != null && DateUtils.isSameDay(day, _selected)) return;
    HapticFeedback.selectionClick();
    setState(() => _selected = day);
  }

  void _step(int by) {
    final int target = _page + by;
    if (target < 0 || target >= _monthCount) return;
    _pages.animateToPage(
      target,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  void _toggleJump() {
    HapticFeedback.selectionClick();
    setState(() {
      _jumping = !_jumping;
      _jumpYear = _shown.year;
    });
  }

  void _jumpTo(DateTime month) {
    HapticFeedback.selectionClick();
    final int index = _indexOf(month).clamp(0, _monthCount - 1);
    // The days stay mounted under the jump, so the pager can be moved
    // straight to the month before the jump fades off it.
    _pages.jumpToPage(index);
    setState(() {
      _page = index;
      _jumping = false;
    });
  }

  /// The line under the title. A return counts its nights from the
  /// departure, which is what a traveller is really choosing.
  String? get _summary {
    final DateTime? start = _rangeStart;
    if (start == null) return widget.subtitle;
    final String departing = 'Departing ${_dayLabel(start)}';
    final DateTime? end = _selected;
    if (end == null) return departing;
    // Counted on UTC calendar days: two local midnights either side of a
    // clock change are 23 or 25 hours apart, and 23 hours is "0 days".
    final int nights = DateTime.utc(
      end.year,
      end.month,
      end.day,
    ).difference(DateTime.utc(start.year, start.month, start.day)).inDays;
    if (nights < 0) return departing;
    if (nights == 0) return '$departing · Same-day return';
    return '$departing · $nights ${nights == 1 ? 'night' : 'nights'}';
  }

  /// "Fri, 4 Sep" — with the year once it is not this one.
  String _dayLabel(DateTime day) {
    final String label = '${Fmt.weekday(day)}, ${Fmt.dayMonth(day)}';
    return day.year == _today.year ? label : '$label ${day.year}';
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    final DateTime? selected = _selected;
    final String? summary = _summary;

    return Container(
      width: double.infinity,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.92,
      ),
      // Flush on the screen's foot like the app's other sheets, the home
      // indicator's inset taken in under the button.
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        20 + MediaQuery.paddingOf(context).bottom,
      ),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.line,
                borderRadius: BorderRadius.circular(100),
              ),
            ),
          ),
          const SizedBox(height: 20),
          // Only scrolls on a short screen at a large text size; anywhere
          // else it fits, and a vertical drag is left to close the sheet.
          Flexible(
            child: SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(widget.title, style: text.titleLarge),
                  if (summary != null) ...[
                    const SizedBox(height: 4),
                    Text(summary, style: text.bodyMedium),
                  ],
                  const SizedBox(height: 18),
                  _MonthBar(
                    label: '${_monthNames[_shown.month - 1]} ${_shown.year}',
                    open: _jumping,
                    canBack: _page > 0,
                    canForward: _page < _monthCount - 1,
                    onToggle: _toggleJump,
                    onBack: () => _step(-1),
                    onForward: () => _step(1),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: _bodyHeight,
                    child: Stack(
                      children: [
                        Column(
                          children: [
                            const _WeekdayRow(),
                            Expanded(
                              child: PageView.builder(
                                controller: _pages,
                                itemCount: _monthCount,
                                onPageChanged: (page) =>
                                    setState(() => _page = page),
                                itemBuilder: (context, index) => _MonthGrid(
                                  month: _monthAt(index),
                                  first: _first,
                                  last: _last,
                                  today: _today,
                                  selected: selected,
                                  rangeStart: _rangeStart,
                                  onSelect: _select,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Positioned.fill(
                          child: AnimatedSwitcher(
                            duration: _fade,
                            child: _jumping
                                ? _JumpPanel(
                                    key: const ValueKey('jump'),
                                    first: _first,
                                    last: _last,
                                    today: _today,
                                    shown: _shown,
                                    year: _jumpYear,
                                    onYear: (year) {
                                      HapticFeedback.selectionClick();
                                      setState(() => _jumpYear = year);
                                    },
                                    onMonth: _jumpTo,
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          AnimatedOpacity(
            opacity: selected == null ? 0.4 : 1,
            duration: _fade,
            child: IgnorePointer(
              ignoring: selected == null,
              child: PrimaryButton(
                label: selected == null
                    ? 'Select a date'
                    : 'Select ${_dayLabel(selected)}',
                expand: true,
                onTap: () =>
                    Navigator.of(context).pop(DateUtils.dateOnly(selected!)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "September 2026 ⌄" — the way into the month and year jump — with the
/// month chevrons level with it on the right.
class _MonthBar extends StatelessWidget {
  const _MonthBar({
    required this.label,
    required this.open,
    required this.canBack,
    required this.canForward,
    required this.onToggle,
    required this.onBack,
    required this.onForward,
  });

  final String label;
  final bool open;
  final bool canBack;
  final bool canForward;
  final VoidCallback onToggle;
  final VoidCallback onBack;
  final VoidCallback onForward;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 38,
      child: Row(
        children: [
          // The title takes the row's slack, so only a genuinely long month
          // at a large text size is ever clipped.
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: PressEffect(
                onTap: onToggle,
                child: Semantics(
                  button: true,
                  label: open ? 'Close month picker' : 'Choose month and year',
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                            color: AppColors.ink,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      AnimatedRotation(
                        turns: open ? 0.5 : 0,
                        duration: _fade,
                        curve: Curves.easeOutCubic,
                        child: const Icon(
                          AppIcons.chevronDown,
                          size: 16,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          // The chevrons step months, which means nothing over the jump —
          // they bow out while it is open.
          AnimatedOpacity(
            opacity: open ? 0 : 1,
            duration: _fade,
            child: IgnorePointer(
              ignoring: open,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _StepButton(
                    icon: AppIcons.back,
                    label: 'Previous month',
                    onTap: canBack ? onBack : null,
                  ),
                  const SizedBox(width: 8),
                  _StepButton(
                    icon: AppIcons.chevronRight,
                    label: 'Next month',
                    onTap: canForward ? onForward : null,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A month chevron: a hairline circle that fades back at either end of the
/// range rather than disappearing, so the row never shifts.
class _StepButton extends StatelessWidget {
  const _StepButton({required this.icon, required this.label, this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bool enabled = onTap != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: PressEffect(
        onTap: onTap,
        enabled: enabled,
        scale: 0.9,
        child: AnimatedOpacity(
          opacity: enabled ? 1 : 0.35,
          duration: _fade,
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.line),
            ),
            child: Icon(icon, size: 16, color: AppColors.ink),
          ),
        ),
      ),
    );
  }
}

/// Monday first, as the weeks are laid in [Fmt.weekdays].
class _WeekdayRow extends StatelessWidget {
  const _WeekdayRow();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _weekdayHeight,
      child: Row(
        children: [
          for (final String day in Fmt.weekdays)
            Expanded(
              child: Center(
                child: Text(
                  day,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.1,
                    color: AppColors.inkFaint,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One month's days on six week rows. Days of the months either side are
/// left blank rather than greyed in, so each page reads as one month.
class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.month,
    required this.first,
    required this.last,
    required this.today,
    required this.selected,
    required this.rangeStart,
    required this.onSelect,
  });

  final DateTime month;
  final DateTime first;
  final DateTime last;
  final DateTime today;
  final DateTime? selected;
  final DateTime? rangeStart;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final int lead = DateTime(month.year, month.month).weekday - 1;
    final int days = DateUtils.getDaysInMonth(month.year, month.month);

    DateTime? dateAt(int row, int column) {
      final int day = row * 7 + column - lead + 1;
      return day < 1 || day > days
          ? null
          : DateTime(month.year, month.month, day);
    }

    return LayoutBuilder(
      builder: (context, box) {
        final double cell = box.maxWidth / 7;
        return Column(
          children: [
            for (int row = 0; row < 6; row++)
              SizedBox(
                height: _rowHeight,
                child: Stack(
                  children: [
                    _rowBand(cell, [
                      for (int column = 0; column < 7; column++)
                        dateAt(row, column),
                    ]),
                    Row(
                      children: [
                        for (int column = 0; column < 7; column++)
                          Expanded(child: _cell(dateAt(row, column))),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _cell(DateTime? date) {
    if (date == null) return const SizedBox();
    final DateTime? start = rangeStart;
    final DateTime? end = selected;
    return _DayCell(
      date: date,
      enabled: !date.isBefore(first) && !date.isAfter(last),
      selected: end != null && DateUtils.isSameDay(date, end),
      spanStart: start != null && DateUtils.isSameDay(date, start),
      today: DateUtils.isSameDay(date, today),
      onTap: () => onSelect(date),
    );
  }

  /// The span's band across one week row, painted as a single pill rather
  /// than a strip per day, so no seams show between the days it joins.
  ///
  /// Where the span opens or closes in the row, the pill runs to that day's
  /// centre and its disc covers the rest; where it carries on past the row
  /// or the month, it stops on the outer edge of the last disc, so every
  /// row of a trip lines up with the days in it. A row the span leaves
  /// shrinks back to its left edge as it fades, the way the trip reads.
  Widget _rowBand(double cell, List<DateTime?> dates) {
    final DateTime? start = rangeStart;
    final DateTime? end = selected;
    int? from;
    int? to;
    if (start != null && end != null && end.isAfter(start)) {
      for (int column = 0; column < 7; column++) {
        final DateTime? date = dates[column];
        if (date == null || date.isBefore(start) || date.isAfter(end)) {
          continue;
        }
        from ??= column;
        to = column;
      }
    }

    const double radius = _dayDiameter / 2;
    double left = 0;
    double width = 0;
    if (from != null && to != null) {
      left =
          cell * (from + 0.5) -
          (DateUtils.isSameDay(dates[from], start) ? 0 : radius);
      final double right =
          cell * (to + 0.5) +
          (DateUtils.isSameDay(dates[to], end) ? 0 : radius);
      width = right - left;
      // A row holding nothing but one end of the span — a return on a
      // Monday — would be half a pill, whose corners poke out from behind
      // the disc. It sits exactly under the disc instead, out of sight.
      if (width < _dayDiameter) {
        left = cell * (from + 0.5) - radius;
        width = _dayDiameter;
      }
    }

    return AnimatedPositioned(
      duration: _fade,
      curve: Curves.easeOutCubic,
      left: left,
      width: width,
      top: (_rowHeight - _dayDiameter) / 2,
      height: _dayDiameter,
      child: AnimatedOpacity(
        opacity: from == null ? 0 : 1,
        duration: _fade,
        child: const DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.primarySoft,
            borderRadius: BorderRadius.all(Radius.circular(radius)),
          ),
        ),
      ),
    );
  }
}

/// A single day. Picked is a solid brand disc with a white number; the day a
/// span opens on keeps a brand ring; today carries a cyan dot under its
/// number; days out of range fade and ignore taps. Nothing else is boxed.
class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.date,
    required this.enabled,
    required this.selected,
    required this.spanStart,
    required this.today,
    required this.onTap,
  });

  final DateTime date;
  final bool enabled;
  final bool selected;
  final bool spanStart;
  final bool today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool ringed = spanStart && !selected;
    final Color number = selected
        ? Colors.white
        : !enabled
        ? AppColors.inkFaint.withValues(alpha: 0.55)
        : ringed
        ? AppColors.primary
        : AppColors.ink;

    return Semantics(
      button: enabled,
      enabled: enabled,
      selected: selected,
      label:
          '${Fmt.weekday(date)}, ${date.day} ${_monthNames[date.month - 1]} '
          '${date.year}${today ? ', today' : ''}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? onTap : null,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (ringed)
              Container(
                width: _dayDiameter,
                height: _dayDiameter,
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.primary, width: 1.5),
                ),
              ),
            // The pick grows into place rather than blinking on.
            AnimatedScale(
              scale: selected ? 1 : 0.6,
              duration: _fade,
              curve: Curves.easeOutBack,
              child: AnimatedOpacity(
                opacity: selected ? 1 : 0,
                duration: _fade,
                child: Container(
                  width: _dayDiameter,
                  height: _dayDiameter,
                  decoration: const BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
            AnimatedDefaultTextStyle(
              duration: _fade,
              style: DefaultTextStyle.of(context).style.copyWith(
                fontSize: 15,
                fontWeight: selected || ringed || today
                    ? FontWeight.w700
                    : FontWeight.w600,
                letterSpacing: -0.2,
                color: number,
              ),
              child: Text('${date.day}', maxLines: 1),
            ),
            // Low in the disc, clear of the number even at large text.
            if (today)
              Positioned(
                bottom: (_rowHeight - _dayDiameter) / 2 + 4,
                child: AnimatedContainer(
                  duration: _fade,
                  width: 4,
                  height: 4,
                  decoration: BoxDecoration(
                    color: selected ? Colors.white : AppColors.secondary,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The jump laid over the days: the range's years along the top, the
/// chosen year's twelve months under them. Picking a month lands the
/// calendar on it.
class _JumpPanel extends StatelessWidget {
  const _JumpPanel({
    super.key,
    required this.first,
    required this.last,
    required this.today,
    required this.shown,
    required this.year,
    required this.onYear,
    required this.onMonth,
  });

  final DateTime first;
  final DateTime last;
  final DateTime today;

  /// The month the calendar is on, which the grid marks as chosen.
  final DateTime shown;

  final int year;
  final ValueChanged<int> onYear;
  final ValueChanged<DateTime> onMonth;

  bool _inRange(int month) {
    final int key = year * 12 + month;
    return key >= first.year * 12 + first.month &&
        key <= last.year * 12 + last.month;
  }

  @override
  Widget build(BuildContext context) {
    final bool manyYears = first.year != last.year;
    return ColoredBox(
      color: AppColors.surface,
      child: Column(
        children: [
          if (manyYears) ...[
            SizedBox(
              height: 40,
              // Years running off either end fade out rather than being cut,
              // which says the strip scrolls without a word.
              child: ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (bounds) => const LinearGradient(
                  colors: [
                    Color(0x00FFFFFF),
                    Color(0xFFFFFFFF),
                    Color(0xFFFFFFFF),
                    Color(0x00FFFFFF),
                  ],
                  stops: [0, 0.06, 0.94, 1],
                ).createShader(bounds),
                child: _YearStrip(
                  first: first.year,
                  last: last.year,
                  selected: year,
                  onTap: onYear,
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],
          Expanded(
            child: Column(
              children: [
                for (int row = 0; row < 4; row++)
                  Expanded(
                    child: Row(
                      children: [
                        for (int column = 0; column < 3; column++)
                          Expanded(
                            child: _MonthCell(
                              label: Fmt.months[row * 3 + column],
                              enabled: _inRange(row * 3 + column + 1),
                              selected:
                                  shown.year == year &&
                                  shown.month == row * 3 + column + 1,
                              current:
                                  today.year == year &&
                                  today.month == row * 3 + column + 1,
                              onTap: () =>
                                  onMonth(DateTime(year, row * 3 + column + 1)),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MonthCell extends StatelessWidget {
  const _MonthCell({
    required this.label,
    required this.enabled,
    required this.selected,
    required this.current,
    required this.onTap,
  });

  final String label;
  final bool enabled;
  final bool selected;

  /// This month on the app's clock — set in brand blue.
  final bool current;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: enabled,
      enabled: enabled,
      selected: selected,
      child: PressEffect(
        onTap: enabled ? onTap : null,
        enabled: enabled,
        child: Center(
          child: AnimatedContainer(
            duration: _fade,
            height: 44,
            margin: const EdgeInsets.symmetric(horizontal: 6),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? AppColors.primary : Colors.transparent,
              borderRadius: BorderRadius.circular(100),
            ),
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(
                fontSize: 15,
                fontWeight: selected || current
                    ? FontWeight.w700
                    : FontWeight.w600,
                letterSpacing: -0.15,
                color: selected
                    ? Colors.white
                    : !enabled
                    ? AppColors.inkFaint.withValues(alpha: 0.55)
                    : current
                    ? AppColors.primary
                    : AppColors.ink,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The range's years as a row of pills, scrolled on open so the chosen one
/// sits in view — twenty years out is a flick, not a hunt.
class _YearStrip extends StatefulWidget {
  const _YearStrip({
    required this.first,
    required this.last,
    required this.selected,
    required this.onTap,
  });

  final int first;
  final int last;
  final int selected;
  final ValueChanged<int> onTap;

  @override
  State<_YearStrip> createState() => _YearStripState();
}

/// Each year's slot along the strip: a pill and the gap after it.
const double _yearExtent = 76;

class _YearStripState extends State<_YearStrip> {
  ScrollController? _scroll;

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final int count = widget.last - widget.first + 1;
    return LayoutBuilder(
      builder: (context, box) {
        // Centred on the chosen year, then held inside the strip's ends.
        _scroll ??= ScrollController(
          initialScrollOffset:
              ((widget.selected - widget.first) * _yearExtent -
                      (box.maxWidth - _yearExtent) / 2)
                  .clamp(
                    0.0,
                    (count * _yearExtent - box.maxWidth).clamp(
                      0.0,
                      double.infinity,
                    ),
                  ),
        );
        return ListView.builder(
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          itemExtent: _yearExtent,
          itemCount: count,
          itemBuilder: (context, index) {
            final int year = widget.first + index;
            final bool selected = year == widget.selected;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: PressEffect(
                onTap: () => widget.onTap(year),
                child: Semantics(
                  button: true,
                  selected: selected,
                  child: AnimatedContainer(
                    duration: _fade,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected
                          ? AppColors.primary
                          : AppColors.surfaceAlt,
                      borderRadius: BorderRadius.circular(100),
                    ),
                    child: Text(
                      '$year',
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.1,
                        color: selected ? Colors.white : AppColors.ink,
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
