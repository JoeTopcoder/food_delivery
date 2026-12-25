import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../models/models.dart';
import '../booking_draft.dart';

/// A trip's route as a heading — "DPS → SIN → NRT", or for a return the two
/// codes either side of the round-trip mark drawn as an icon in a soft disc.
///
/// The brand face carries no ⇄, and a fallback glyph at heading size reads
/// as a typo; My Flights draws its headings the same way.
class RouteTitle extends StatelessWidget {
  const RouteTitle({
    super.key,
    required this.flights,
    required this.isReturn,
    required this.style,
  });

  final List<Flight> flights;
  final bool isReturn;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    if (!isReturn) {
      return Text(
        BookingDraft.routeOf(flights),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }
    final double size = (style.fontSize ?? 18) * 1.15;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(flights.first.from.code, style: style),
        Container(
          width: size,
          height: size,
          margin: EdgeInsets.symmetric(horizontal: size * 0.3),
          decoration: const BoxDecoration(
            color: AppColors.primarySoft,
            shape: BoxShape.circle,
          ),
          child: Icon(
            AppIcons.roundTrip,
            size: size * 0.52,
            color: AppColors.primary,
          ),
        ),
        Text(flights.first.to.code, style: style),
      ],
    );
  }
}
