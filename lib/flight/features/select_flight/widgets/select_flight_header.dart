import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/circle_icon_button.dart';
import '../../../core/widgets/glass/app_glass.dart';
import '../../../models/models.dart';
import 'route_arc.dart';

/// The brand-blue panel at the top of the Select Flight screen.
///
/// It carries the whole journey: the two airports at its corners, the block
/// time and travel date between them, and an aircraft flying the arc from one
/// to the other on a loop.
///
/// [expansion] is how open the panel is — 1 fully out, 0 collapsed to the bar.
/// The bar itself never moves: only the journey below it fades and lifts away,
/// so the title and the back arrow stay put while the page scrolls under them.
///
/// The bar's right-hand button opens Filter & sort, and carries a count of the
/// filters narrowing the list — a list quietly missing half its flights has
/// to say so from wherever the traveller has scrolled to.
class SelectFlightHeader extends StatelessWidget {
  const SelectFlightHeader({
    super.key,
    required this.from,
    required this.to,
    required this.date,
    required this.duration,
    required this.expansion,
    this.title = 'Select Flight',
    this.onBack,
    this.onFilter,
    this.filterCount = 0,
  });

  final Airport from;
  final Airport to;
  final DateTime date;
  final Duration duration;
  final double expansion;

  /// "Select Flight", or which leg of a return is being chosen.
  final String title;
  final VoidCallback? onBack;
  final VoidCallback? onFilter;

  /// Filters narrowing the list, shown as a badge on the filter button.
  final int filterCount;

  /// The bar — back arrow, title, filter — and the padding around it.
  static const double barHeight = 60;

  /// The Filter & sort button, for anything that needs to find it.
  static const Key filterKey = ValueKey('select-flight-filter');

  /// The journey block under the bar.
  static const double bodyHeight = 208;

  /// Height of the arc's own box inside that block. The airport labels sit
  /// under it, so this is what keeps the flight path clear of the type.
  static const double _arcHeight = 132;

  @override
  Widget build(BuildContext context) {
    final double topInset = MediaQuery.viewPaddingOf(context).top;
    // Eased, so the journey is gone well before the panel reaches the bar
    // rather than lingering as a smear behind the title.
    final double open = Curves.easeOutCubic.transform(
      expansion.clamp(0.0, 1.0),
    );

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
      child: DecoratedBox(
        decoration: const BoxDecoration(gradient: AppColors.brandGradient),
        child: Stack(
          children: [
            Positioned(
              top: topInset,
              left: 0,
              right: 0,
              height: barHeight,
              // Back and filter are glass, in one layer that reads the panel
              // behind them once between them.
              child: AppGlass.layer(
                dark: true,
                child: _Bar(
                  title: title,
                  onBack: onBack,
                  onFilter: onFilter,
                  filterCount: filterCount,
                ),
              ),
            ),
            Positioned(
              top: topInset + barHeight,
              left: 0,
              right: 0,
              height: bodyHeight,
              child: Opacity(
                opacity: open,
                child: Transform.translate(
                  offset: Offset(0, -18 * (1 - open)),
                  child: _Journey(
                    from: from,
                    to: to,
                    date: date,
                    duration: duration,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({
    required this.title,
    required this.filterCount,
    this.onBack,
    this.onFilter,
  });

  final String title;
  final int filterCount;
  final VoidCallback? onBack;
  final VoidCallback? onFilter;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
      child: Row(
        children: [
          _GlassButton(
            icon: AppIcons.back,
            onTap: onBack ?? () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: Text(
              title,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                letterSpacing: -0.15,
                color: Colors.white,
              ),
            ),
          ),
          SizedBox(
            width: 42,
            height: 42,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                _GlassButton(
                  key: SelectFlightHeader.filterKey,
                  icon: AppIcons.filter,
                  onTap: onFilter,
                ),
                if (filterCount > 0)
                  Positioned(
                    top: -3,
                    right: -3,
                    child: IgnorePointer(
                      child: Container(
                        width: 18,
                        height: 18,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.primary,
                            width: 1.6,
                          ),
                        ),
                        child: Text(
                          '$filterCount',
                          style: const TextStyle(
                            fontSize: 10,
                            height: 1,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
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

class _GlassButton extends StatelessWidget {
  const _GlassButton({super.key, required this.icon, this.onTap});

  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => CircleIconButton(
    icon: icon,
    onTap: onTap,
    size: 42,
    iconSize: 18,
    dark: true,
  );
}

/// Origin ⌒ destination: the arc, the block time and date under its apex, and
/// the two airports at the corners.
class _Journey extends StatelessWidget {
  const _Journey({
    required this.from,
    required this.to,
    required this.date,
    required this.duration,
  });

  final Airport from;
  final Airport to;
  final DateTime date;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        const Positioned(
          left: 30,
          right: 30,
          top: 0,
          height: SelectFlightHeader._arcHeight,
          child: RouteArc(),
        ),
        Positioned(
          top: 64,
          left: 0,
          right: 0,
          child: Column(
            children: [
              Text(
                Fmt.duration(duration),
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.05,
                  color: Colors.white.withValues(alpha: 0.78),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                Fmt.fullDate(date),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
        Positioned(
          left: 24,
          right: 24,
          bottom: 8,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _Endpoint(airport: from, alignment: CrossAxisAlignment.start),
              const Spacer(),
              _Endpoint(airport: to, alignment: CrossAxisAlignment.end),
            ],
          ),
        ),
      ],
    );
  }
}

class _Endpoint extends StatelessWidget {
  const _Endpoint({required this.airport, required this.alignment});

  final Airport airport;
  final CrossAxisAlignment alignment;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: alignment,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          airport.city,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            letterSpacing: -0.05,
            color: Colors.white.withValues(alpha: 0.72),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          airport.code,
          style: const TextStyle(
            fontSize: 30,
            height: 1.05,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.6,
            color: Colors.white,
          ),
        ),
      ],
    );
  }
}
