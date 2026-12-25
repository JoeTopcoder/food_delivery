import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/circle_icon_button.dart';
import '../../../core/widgets/flight_path_line.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../data/explore_data.dart';
import '../../../models/models.dart';

/// The card a destination opens: what it costs, who flies it and how long it
/// takes, over a Book Now.
///
/// It sits at the foot of the explorer rather than in a modal sheet, so the map
/// stays up behind it and tapping a second pin swaps the card in place instead
/// of stacking another sheet on the first.
class FlightCard extends StatelessWidget {
  const FlightCard({
    super.key,
    required this.place,
    required this.onClose,
    required this.onBook,
    this.bottomInset = 0,
  });

  final Destination place;
  final VoidCallback onClose;
  final VoidCallback onBook;
  final double bottomInset;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomInset),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        border: Border(
          top: BorderSide(color: AppColors.lineOnCanvas),
          left: BorderSide(color: AppColors.lineOnCanvas),
          right: BorderSide(color: AppColors.lineOnCanvas),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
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
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      place.city,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${place.country} · ${place.code}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.inkFaint,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              CircleIconButton(
                icon: AppIcons.chevronDown,
                onTap: onClose,
                size: 40,
                iconSize: 18,
                background: AppColors.surfaceAlt,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _Code(ExploreData.origin.code),
              const Expanded(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: FlightPathLine(),
                ),
              ),
              _Code(place.code),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 13),
            decoration: BoxDecoration(
              color: AppColors.surfaceAlt,
              borderRadius: BorderRadius.circular(20),
              border: AppColors.innerBorder,
            ),
            child: Row(
              children: [
                _Stat(label: 'Airline', value: place.airline),
                const _Divider(),
                _Stat(label: 'Duration', value: Fmt.duration(place.duration)),
                const _Divider(),
                _Stat(label: 'Stops', value: place.stopLabel),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'One way from',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    Fmt.money(place.price, decimals: false),
                    style: const TextStyle(
                      fontSize: 26,
                      height: 1.05,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.6,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
              const Spacer(),
              PrimaryButton(
                label: 'Book Now',
                icon: AppIcons.plane,
                onTap: onBook,
                height: 52,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Code extends StatelessWidget {
  const _Code(this.code);

  final String code;

  @override
  Widget build(BuildContext context) => Text(
    code,
    style: const TextStyle(
      fontSize: 19,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.3,
      color: AppColors.ink,
    ),
  );
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelSmall),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.15,
                color: AppColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) =>
      Container(width: 1, height: 26, color: AppColors.line);
}
