import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/press_effect.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/segmented_toggle.dart';
import '../../../models/models.dart';
import '../../auth/widgets/auth_field.dart';

/// How a flight is looked up — by its number, or by where it flies.
enum StatusSearchMode {
  number('Flight number'),
  route('Route');

  const StatusSearchMode(this.label);

  final String label;
}

/// The white card at the head of the status tab.
///
/// The home search card's shape on purpose — a toggle across the top, the
/// fields, a row of choices, one blue button — so finding a flight's status
/// feels like the same app as finding a flight to book. A number is what a
/// traveller has when meeting someone; a route is what they have when they
/// do not, so both sit behind one toggle rather than one being buried.
class StatusSearchCard extends StatelessWidget {
  const StatusSearchCard({
    super.key,
    required this.mode,
    required this.onModeChanged,
    required this.numberController,
    required this.numberHint,
    required this.from,
    required this.to,
    required this.days,
    required this.day,
    required this.onDayChanged,
    required this.onSearch,
    this.numberError,
    this.onPickFrom,
    this.onPickTo,
    this.onSwap,
  });

  final StatusSearchMode mode;
  final ValueChanged<StatusSearchMode> onModeChanged;

  final TextEditingController numberController;

  /// "Flight number, e.g. JT 714"
  final String numberHint;

  /// Why the number was turned away, under the field.
  final String? numberError;

  final Airport from;
  final Airport to;
  final VoidCallback? onPickFrom;
  final VoidCallback? onPickTo;
  final VoidCallback? onSwap;

  /// Yesterday, today and tomorrow.
  final List<DateTime> days;
  final DateTime day;
  final ValueChanged<DateTime> onDayChanged;

  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(28),
        border: AppColors.cardBorder,
      ),
      child: Column(
        children: [
          SegmentedToggle<StatusSearchMode>(
            options: StatusSearchMode.values,
            value: mode,
            labelOf: (m) => m.label,
            onChanged: onModeChanged,
          ),
          const SizedBox(height: 14),
          AnimatedSize(
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.topCenter,
                children: [...previous, ?current],
              ),
              child: switch (mode) {
                StatusSearchMode.number => AuthField(
                  key: const ValueKey(StatusSearchMode.number),
                  icon: AppIcons.planeOutline,
                  hint: numberHint,
                  controller: numberController,
                  errorText: numberError,
                  capitalization: TextCapitalization.characters,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => onSearch(),
                ),
                StatusSearchMode.route => _RouteFields(
                  key: const ValueKey(StatusSearchMode.route),
                  from: from,
                  to: to,
                  onPickFrom: onPickFrom,
                  onPickTo: onPickTo,
                  onSwap: onSwap,
                ),
              },
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              // "Wed, 2 Sep" where all three fit; on a narrow phone at a
              // large text size every weekday gives way together, rather
              // than one date being cut off mid-word or one tile reading
              // differently from its neighbours.
              final double tile =
                  (constraints.maxWidth - _dayGap * (days.length - 1)) /
                      days.length -
                  _DayChoice.inset;
              final bool compact = days.any(
                (d) =>
                    _DayChoice.widthOf(context, _DayChoice.fullLabel(d)) > tile,
              );
              return Row(
                children: [
                  for (final (i, d) in days.indexed) ...[
                    if (i > 0) const SizedBox(width: _dayGap),
                    Expanded(
                      child: _DayChoice(
                        label: _relative(i, days.length),
                        day: d,
                        compact: compact,
                        selected: DateUtils.isSameDay(d, day),
                        onTap: () => onDayChanged(d),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          PrimaryButton(
            label: 'Check Status',
            icon: AppIcons.flightTracking,
            expand: true,
            onTap: onSearch,
          ),
        ],
      ),
    );
  }

  static const double _dayGap = 8;

  /// The three days are always yesterday, today and tomorrow, in order.
  static String _relative(int index, int count) =>
      count == 3 ? const ['Yesterday', 'Today', 'Tomorrow'][index] : '';
}

/// One of the three days. Chosen, it goes solid brand blue — the way every
/// choice in the app is marked.
class _DayChoice extends StatelessWidget {
  const _DayChoice({
    required this.label,
    required this.day,
    required this.selected,
    required this.onTap,
    this.compact = false,
  });

  final String label;
  final DateTime day;
  final bool selected;
  final VoidCallback onTap;

  /// The date without its weekday — "2 Sep".
  final bool compact;

  /// Horizontal padding and hairline, which the label cannot use.
  static const double inset = 14;

  static const TextStyle _valueStyle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.2,
  );

  /// "Wed, 2 Sep"
  static String fullLabel(DateTime day) =>
      '${Fmt.weekday(day)}, ${Fmt.dayMonth(day)}';

  /// How wide [text] sets in the date's style at the current text size.
  static double widthOf(BuildContext context, String text) {
    final TextPainter probe = TextPainter(
      text: TextSpan(
        text: text,
        style: DefaultTextStyle.of(context).style.merge(_valueStyle),
      ),
      maxLines: 1,
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final double width = probe.width;
    probe.dispose();
    return width;
  }

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      scale: 0.95,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.line,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.05,
                color: selected
                    ? Colors.white.withValues(alpha: 0.75)
                    : AppColors.inkFaint,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              compact ? Fmt.dayMonth(day) : fullLabel(day),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _valueStyle.copyWith(
                color: selected ? Colors.white : AppColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// From and To side by side, with the swap disc between them.
class _RouteFields extends StatelessWidget {
  const _RouteFields({
    super.key,
    required this.from,
    required this.to,
    this.onPickFrom,
    this.onPickTo,
    this.onSwap,
  });

  final Airport from;
  final Airport to;
  final VoidCallback? onPickFrom;
  final VoidCallback? onPickTo;
  final VoidCallback? onSwap;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Row(
          children: [
            Expanded(
              child: _AirportField(
                label: 'From',
                airport: from,
                onTap: onPickFrom,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _AirportField(
                label: 'To',
                airport: to,
                onTap: onPickTo,
                end: true,
              ),
            ),
          ],
        ),
        _SwapDisc(onTap: onSwap),
      ],
    );
  }
}

class _AirportField extends StatelessWidget {
  const _AirportField({
    required this.label,
    required this.airport,
    this.onTap,
    this.end = false,
  });

  final String label;
  final Airport airport;
  final VoidCallback? onTap;

  /// The right-hand field reads from its right edge, mirroring the left, so
  /// the two codes face each other across the swap disc.
  final bool end;

  @override
  Widget build(BuildContext context) {
    final CrossAxisAlignment align = end
        ? CrossAxisAlignment.end
        : CrossAxisAlignment.start;
    final TextAlign textAlign = end ? TextAlign.end : TextAlign.start;

    return PressEffect(
      onTap: onTap,
      scale: 0.97,
      child: Container(
        padding: EdgeInsets.fromLTRB(end ? 26 : 14, 10, end ? 14 : 26, 11),
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(18),
          border: AppColors.innerBorder,
        ),
        child: Column(
          crossAxisAlignment: align,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: Theme.of(context).textTheme.labelSmall),
            const SizedBox(height: 2),
            Text(
              airport.code,
              maxLines: 1,
              style: const TextStyle(
                fontSize: 21,
                height: 1.15,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.35,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 1),
            SizedBox(
              width: double.infinity,
              child: Text(
                airport.city,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: textAlign,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: AppColors.inkFaint,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Turns half a revolution on every press, as the home card's does.
class _SwapDisc extends StatefulWidget {
  const _SwapDisc({this.onTap});

  final VoidCallback? onTap;

  @override
  State<_SwapDisc> createState() => _SwapDiscState();
}

class _SwapDiscState extends State<_SwapDisc> {
  double _turns = 0;

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: () {
        setState(() => _turns += 0.5);
        widget.onTap?.call();
      },
      scale: 0.86,
      child: AnimatedRotation(
        turns: _turns,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutBack,
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            gradient: AppColors.actionGradient,
            shape: BoxShape.circle,
            // A collar of card white, so the disc reads as sitting on the
            // seam between the two fields rather than cut into them.
            border: Border.all(color: AppColors.surface, width: 3),
          ),
          child: const Icon(
            AppIcons.arrowSwapHorizontal,
            size: 16,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}
