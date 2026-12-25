import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/fade_in_up.dart';
import '../../../core/widgets/flight_path_line.dart';
import '../../../core/widgets/press_effect.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/segmented_toggle.dart';
import '../../../models/models.dart';

/// The white booking panel that overlaps the blue header.
///
/// Read top to bottom it is the shape of the trip, in three blocks: what kind
/// of trip it is, where it runs — the two airports as a pair of tiles, big
/// codes the way a boarding pass prints them, with the swap control riding
/// the seam between them — and the details, as two split rows: the dates,
/// then who is flying and in what cabin. Each half of a row is one tap.
///
/// A multi-city trip swaps the route and dates for a stack of legs, each its
/// own small ticket of codes, path and date. The card grows and shrinks into
/// the new shape rather than jumping, so the switch reads as the same card
/// changing its mind rather than a different card.
class FlightSearchCard extends StatelessWidget {
  const FlightSearchCard({
    super.key,
    required this.query,
    required this.tripType,
    required this.onSwap,
    required this.onSearch,
    required this.onTripTypeChanged,
    this.legs = const [],
    this.onPickFrom,
    this.onPickTo,
    this.onPickDate,
    this.onPickReturnDate,
    this.onPickPassengers,
    this.onPickCabin,
    this.onPickLegAirport,
    this.onPickLegDate,
    this.onAddLeg,
    this.onRemoveLeg,
  });

  final TripQuery query;
  final TripType tripType;
  final VoidCallback onSwap;
  final VoidCallback onSearch;
  final ValueChanged<TripType> onTripTypeChanged;
  final VoidCallback? onPickFrom;
  final VoidCallback? onPickTo;
  final VoidCallback? onPickDate;
  final VoidCallback? onPickReturnDate;
  final VoidCallback? onPickPassengers;
  final VoidCallback? onPickCabin;

  /// The flights of a multi-city trip, in order.
  final List<TripLeg> legs;

  /// Which leg, and which end of it — true for where it leaves from.
  final void Function(int leg, bool origin)? onPickLegAirport;
  final ValueChanged<int>? onPickLegDate;
  final VoidCallback? onAddLeg;
  final ValueChanged<int>? onRemoveLeg;

  /// A multi-city trip is two flights at least, and five at most — past that
  /// it is a tour, and a card this size stops being able to show it.
  static const int minLegs = 2;
  static const int maxLegs = 5;

  static const Duration _reshape = Duration(milliseconds: 320);

  @override
  Widget build(BuildContext context) {
    final bool multiCity = tripType == TripType.multiCity;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(28),
        border: AppColors.cardBorder,
      ),
      child: Column(
        children: [
          SegmentedToggle<TripType>(
            options: TripType.values,
            value: tripType,
            labelOf: (type) => type.label,
            onChanged: onTripTypeChanged,
          ),
          AnimatedSize(
            duration: _reshape,
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              switchInCurve: Curves.easeOut,
              // Pinned to the top so the outgoing shape does not float to
              // the middle of the incoming one while the card resizes.
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.topCenter,
                children: [...previous, ?current],
              ),
              child: Padding(
                key: ValueKey(multiCity),
                padding: const EdgeInsets.only(top: 14),
                child: multiCity
                    ? _MultiCityLegs(
                        legs: legs,
                        onPickAirport: onPickLegAirport,
                        onPickDate: onPickLegDate,
                        onAdd: onAddLeg,
                        onRemove: onRemoveLeg,
                      )
                    : _SingleTrip(card: this),
              ),
            ),
          ),
          const SizedBox(height: 10),
          _SplitField(
            left: _SplitCell(
              label: 'Passenger',
              icon: AppIcons.passenger,
              value:
                  '${query.passengers} '
                  '${query.passengers == 1 ? 'Adult' : 'Adults'}',
              onTap: onPickPassengers,
            ),
            right: _SplitCell(
              label: 'Class',
              icon: AppIcons.seat,
              value: query.cabin.label,
              onTap: onPickCabin,
            ),
          ),
          const SizedBox(height: 16),
          PrimaryButton(
            label: multiCity ? 'Search Flights' : 'Search Flight',
            icon: AppIcons.search,
            expand: true,
            onTap: onSearch,
          ),
        ],
      ),
    );
  }

  /// "Fri, 4 Sep"
  static String _dayLabel(DateTime d) =>
      '${Fmt.weekday(d)}, ${Fmt.dayMonth(d)}';
}

/// One way or round trip: the two airports as a pair of tiles, then the
/// dates as one split row.
class _SingleTrip extends StatelessWidget {
  const _SingleTrip({required this.card});

  final FlightSearchCard card;

  @override
  Widget build(BuildContext context) {
    final TripQuery query = card.query;
    final bool roundTrip = query.isRoundTrip;

    return Column(
      children: [
        _RoutePair(
          from: query.from,
          to: query.to,
          onPickFrom: card.onPickFrom,
          onPickTo: card.onPickTo,
          onSwap: card.onSwap,
        ),
        const SizedBox(height: 10),
        _SplitField(
          left: _SplitCell(
            label: 'Departure',
            icon: AppIcons.calendar,
            value: FlightSearchCard._dayLabel(query.date),
            onTap: card.onPickDate,
          ),
          right: _SplitCell(
            label: 'Return',
            icon: roundTrip ? AppIcons.calendar : AppIcons.roundTrip,
            value: roundTrip
                ? FlightSearchCard._dayLabel(query.returnDate!)
                : 'Add date',
            muted: !roundTrip,
            trailing: roundTrip ? null : AppIcons.add,
            // Tapping an empty return is how most people turn a one-way
            // into a round trip, so let it do exactly that.
            onTap: roundTrip
                ? card.onPickReturnDate
                : () => card.onTripTypeChanged(TripType.roundTrip),
          ),
        ),
      ],
    );
  }
}

/// Two halves of one field, side by side on one soft panel with a hairline
/// between them — the dates, or who is flying and in what cabin. One panel
/// rather than two boxes, so the pair reads as one line of the trip.
class _SplitField extends StatelessWidget {
  const _SplitField({required this.left, required this.right});

  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(20),
        border: AppColors.innerBorder,
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Expanded(child: left),
            Container(
              width: 1,
              margin: const EdgeInsets.symmetric(vertical: 14),
              color: AppColors.lineOnCanvas,
            ),
            Expanded(child: right),
          ],
        ),
      ),
    );
  }
}

/// One half of a [_SplitField]: a small label with its icon over the value,
/// and a chevron — or a plus, for something not set yet — at the end.
class _SplitCell extends StatelessWidget {
  const _SplitCell({
    required this.label,
    required this.icon,
    required this.value,
    this.onTap,
    this.muted = false,
    this.trailing,
  });

  final String label;
  final IconData icon;
  final String value;
  final VoidCallback? onTap;

  /// A prompt rather than a value — "Add date".
  final bool muted;

  /// In place of the chevron.
  final IconData? trailing;

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: onTap,
      scale: 0.97,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 11, 12, 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Icon(icon, size: 13, color: AppColors.primary),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _Type.label,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: muted ? _Type.prompt : _Type.value,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            if (trailing case final IconData plus)
              Container(
                width: 22,
                height: 22,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: AppColors.primarySoft,
                  shape: BoxShape.circle,
                ),
                child: Icon(plus, size: 14, color: AppColors.primary),
              )
            else
              const Icon(
                AppIcons.chevronDown,
                size: 15,
                color: AppColors.inkFaint,
              ),
          ],
        ),
      ),
    );
  }
}

/// The legs of a multi-city trip, stacked in the order they are flown, with
/// room to add another under the last.
class _MultiCityLegs extends StatelessWidget {
  const _MultiCityLegs({
    required this.legs,
    this.onPickAirport,
    this.onPickDate,
    this.onAdd,
    this.onRemove,
  });

  final List<TripLeg> legs;
  final void Function(int leg, bool origin)? onPickAirport;
  final ValueChanged<int>? onPickDate;
  final VoidCallback? onAdd;
  final ValueChanged<int>? onRemove;

  @override
  Widget build(BuildContext context) {
    final bool removable = legs.length > FlightSearchCard.minLegs;

    return Column(
      children: [
        for (final (i, leg) in legs.indexed) ...[
          // Keyed by position, so a leg added at the foot rises in on its own
          // while the ones above it stay put.
          FadeInUp(
            key: ValueKey('leg-$i'),
            offset: 8,
            child: _LegCard(
              index: i,
              leg: leg,
              onPickFrom: () => onPickAirport?.call(i, true),
              onPickTo: () => onPickAirport?.call(i, false),
              onPickDate: () => onPickDate?.call(i),
              onRemove: removable ? () => onRemove?.call(i) : null,
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (legs.length < FlightSearchCard.maxLegs)
          _AddLegButton(onTap: onAdd)
        else
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              'Up to ${FlightSearchCard.maxLegs} flights in one trip',
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ),
      ],
    );
  }
}

/// One flight of the trip: "Flight 2", the two codes either side of the
/// flight path, and its date set off to the right.
class _LegCard extends StatelessWidget {
  const _LegCard({
    required this.index,
    required this.leg,
    required this.onPickFrom,
    required this.onPickTo,
    required this.onPickDate,
    this.onRemove,
  });

  final int index;
  final TripLeg leg;
  final VoidCallback onPickFrom;
  final VoidCallback onPickTo;
  final VoidCallback onPickDate;

  /// Null once the trip is down to the two legs it cannot go below.
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 10, 12),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(20),
        border: AppColors.innerBorder,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 24,
            child: Row(
              children: [
                Text(
                  'Flight ${index + 1}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.1,
                    color: AppColors.inkMuted,
                  ),
                ),
                const Spacer(),
                if (onRemove != null)
                  PressEffect(
                    onTap: onRemove,
                    scale: 0.86,
                    child: const SizedBox(
                      width: 28,
                      height: 24,
                      child: Icon(
                        AppIcons.close,
                        size: 18,
                        color: AppColors.inkFaint,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 2),
          Row(
            children: [
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _LegEnd(airport: leg.from, onTap: onPickFrom),
                    const Expanded(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(6, 1, 6, 0),
                        child: FlightPathLine(planeLength: 15),
                      ),
                    ),
                    _LegEnd(airport: leg.to, onTap: onPickTo, end: true),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              _LegDate(date: leg.date, onTap: onPickDate),
            ],
          ),
        ],
      ),
    );
  }
}

class _LegEnd extends StatelessWidget {
  const _LegEnd({required this.airport, required this.onTap, this.end = false});

  final Airport airport;
  final VoidCallback onTap;
  final bool end;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 66,
        child: Column(
          crossAxisAlignment: end
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              airport.code,
              style: const TextStyle(
                fontSize: 18,
                height: 1.2,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.3,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              airport.city,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: end ? TextAlign.end : TextAlign.start,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: AppColors.inkFaint,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The leg's date as a small white tab — weekday over day and month, the way
/// the date strip on the results reads.
class _LegDate extends StatelessWidget {
  const _LegDate({required this.date, required this.onTap});

  final DateTime date;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: onTap,
      scale: 0.94,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 7, 10, 8),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: AppColors.innerBorder,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  AppIcons.calendar,
                  size: 11,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 4),
                Text(
                  Fmt.weekday(date),
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              Fmt.dayMonth(date),
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.15,
                color: AppColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// An empty slot under the last leg, outlined in brand dashes — the shape of a
/// leg that is not there yet, rather than another button.
class _AddLegButton extends StatelessWidget {
  const _AddLegButton({this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: onTap,
      scale: 0.97,
      child: CustomPaint(
        painter: _DashedOutline(
          color: AppColors.primary.withValues(alpha: 0.45),
          radius: 18,
        ),
        child: const SizedBox(
          height: 48,
          width: double.infinity,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(AppIcons.add, size: 17, color: AppColors.primary),
              SizedBox(width: 7),
              Text(
                'Add another flight',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.15,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashedOutline extends CustomPainter {
  const _DashedOutline({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final Path outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(0.6),
          Radius.circular(radius),
        ),
      );
    final Paint paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    for (final ui.PathMetric metric in outline.computeMetrics()) {
      for (double at = 0; at < metric.length; at += 9) {
        canvas.drawPath(metric.extractPath(at, at + 5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedOutline old) =>
      old.color != color || old.radius != radius;
}

/// From and To as a pair of tiles, the swap control riding the seam between
/// them — big codes the way a boarding pass prints them, over the city and
/// the airport's own name.
class _RoutePair extends StatelessWidget {
  const _RoutePair({
    required this.from,
    required this.to,
    required this.onSwap,
    this.onPickFrom,
    this.onPickTo,
  });

  final Airport from;
  final Airport to;
  final VoidCallback onSwap;
  final VoidCallback? onPickFrom;
  final VoidCallback? onPickTo;

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Row(
          children: [
            Expanded(
              child: _PlaceTile(
                label: 'From',
                airport: from,
                onTap: onPickFrom,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _PlaceTile(
                label: 'To',
                airport: to,
                end: true,
                onTap: onPickTo,
              ),
            ),
          ],
        ),
        _SwapButton(onTap: onSwap),
      ],
    );
  }
}

/// One end of the route: "From" over the code, the city and the airport,
/// set to the outer edge so the middle stays clear for the swap control.
class _PlaceTile extends StatelessWidget {
  const _PlaceTile({
    required this.label,
    required this.airport,
    this.end = false,
    this.onTap,
  });

  final String label;
  final Airport airport;

  /// The right-hand tile, set flush right.
  final bool end;
  final VoidCallback? onTap;

  /// Room left on the inner side for the swap control, which overlaps the
  /// seam between the tiles.
  static const double _swapRoom = 24;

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
        width: double.infinity,
        padding: EdgeInsets.fromLTRB(
          end ? _swapRoom : 14,
          12,
          end ? 14 : _swapRoom,
          13,
        ),
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(20),
          border: AppColors.innerBorder,
        ),
        child: Column(
          crossAxisAlignment: align,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: _Type.label),
            const SizedBox(height: 3),
            Text(airport.code.isEmpty ? 'Select' : airport.code, maxLines: 1, style: _Type.code),
            const SizedBox(height: 1),
            Text(
              airport.code.isEmpty ? 'Tap to choose' : airport.city,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: textAlign,
              style: _Type.city,
            ),
            const SizedBox(height: 1),
            Text(
              airport.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: textAlign,
              style: _Type.airport,
            ),
          ],
        ),
      ),
    );
  }
}

/// Turns half a revolution every time it is pressed, so the swap is something
/// you watch happen rather than something you have to re-read the fields for.
class _SwapButton extends StatefulWidget {
  const _SwapButton({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_SwapButton> createState() => _SwapButtonState();
}

class _SwapButtonState extends State<_SwapButton> {
  double _turns = 0;

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: () {
        setState(() => _turns += 0.5);
        widget.onTap();
      },
      scale: 0.86,
      child: AnimatedRotation(
        turns: _turns,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutBack,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            gradient: AppColors.actionGradient,
            shape: BoxShape.circle,
            // A ring of the card's white cuts it out of the two tiles it
            // sits across, so it reads as riding the seam between them.
            border: Border.all(color: AppColors.surface, width: 4),
          ),
          // The arrows lie across the route, from one tile to the other.
          child: const RotatedBox(
            quarterTurns: 1,
            child: Icon(AppIcons.swap, size: 17, color: Colors.white),
          ),
        ),
      ),
    );
  }
}

/// The card's type, in one place.
abstract final class _Type {
  /// "From", "Departure" — the small label over each value.
  static const label = TextStyle(
    fontSize: 11.5,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    color: AppColors.inkFaint,
  );

  /// The airport code, printed large the way a boarding pass prints it.
  static const code = TextStyle(
    fontSize: 28,
    height: 1.12,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.7,
    color: AppColors.ink,
  );

  static const city = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.1,
    color: AppColors.inkMuted,
  );

  static const airport = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w500,
    letterSpacing: 0,
    color: AppColors.inkFaint,
  );

  /// A set value — "Fri, 4 Sep", "1 Adult".
  static const value = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.2,
    color: AppColors.ink,
  );

  /// A prompt in a value's place — "Add date".
  static const prompt = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.2,
    color: AppColors.inkFaint,
  );
}
