import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/press_effect.dart';
import '../../../models/models.dart';
import 'booking_card.dart';

// ── What a fare carries, as the picker says it ──────────────────────────────

/// One line of the fare's detail card: what it is on the left, what this
/// fare gives on the right — "Checked bag · 20 kg".
@immutable
class FareBenefit {
  const FareBenefit({
    required this.title,
    required this.value,
    this.included = true,
  });

  /// "Checked bag" — the same five, in the same order, on every fare.
  final String title;

  /// "20 kg", "Not included", "From $6".
  final String value;

  /// False for what the fare leaves out — a cross rather than a tick.
  final bool included;
}

extension FareFamilyBenefits on FareFamily {
  /// The fare's five lines. The titles never change between fares, so
  /// switching fares only changes the right-hand column — the differences
  /// are the only thing that moves.
  List<FareBenefit> benefitsFor(CabinClass cabin) {
    final int checked = checkedBagKg(cabin);
    final bool up = cabin != CabinClass.economy;
    String money(double value) => Fmt.money(value, decimals: false);

    return [
      FareBenefit(title: 'Cabin bag', value: up ? '2 × 7 kg' : '7 kg'),
      FareBenefit(
        title: 'Checked bag',
        value: checked == 0 ? 'Not included' : '$checked kg',
        included: checked > 0,
      ),
      FareBenefit(
        title: 'Seat choice',
        value: switch (this) {
          FareFamily.lite => 'From ${money(FareFamily.liteSeatFee)}',
          FareFamily.classic => 'Standard seats',
          FareFamily.flex => 'Any seat, legroom too',
        },
        included: this != FareFamily.lite,
      ),
      FareBenefit(
        title: 'Changes',
        value: switch (this) {
          FareFamily.lite => 'Not allowed',
          FareFamily.classic =>
            '${money(FareFamily.classicChangeFee)} per change',
          FareFamily.flex => 'Free',
        },
        included: this != FareFamily.lite,
      ),
      FareBenefit(
        title: 'Cancellation',
        value: switch (this) {
          FareFamily.lite => 'No refund',
          FareFamily.classic => 'Refund less ${money(FareFamily.classicFee)}',
          FareFamily.flex => 'Full refund',
        },
        included: this != FareFamily.lite,
      ),
    ];
  }

  /// The one thing that sets the fare apart, small under its price on the
  /// tile — each step up names what it adds to the one before.
  String hintFor(CabinClass cabin) {
    final int checked = checkedBagKg(cabin);
    return switch (this) {
      FareFamily.lite => checked == 0 ? 'Cabin bag only' : '$checked kg bag',
      FareFamily.classic =>
        cabin == CabinClass.economy ? '+ $checked kg bag' : '+ Seat choice',
      FareFamily.flex => '+ Free changes',
    };
  }
}

// ── The three tiles ─────────────────────────────────────────────────────────

/// Lite · Classic · Flex side by side: name, price per traveller, and the
/// one thing each adds. A radio in the corner of each says "pick one"; the
/// chosen tile takes the brand border and a filled tick.
class FareTiles extends StatelessWidget {
  const FareTiles({
    super.key,
    required this.cabin,
    required this.selected,
    required this.priceOf,
    required this.onChanged,
  });

  final CabinClass cabin;
  final FareFamily selected;

  /// Per traveller, every flight.
  final double Function(FareFamily family) priceOf;
  final ValueChanged<FareFamily> onChanged;

  /// Room above the row for the "Most popular" tab to sit on the border.
  static const double _badgeRise = 10;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: _badgeRise),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, family) in FareFamily.values.indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: _FareTile(
                  family: family,
                  price: priceOf(family),
                  hint: family.hintFor(cabin),
                  selected: family == selected,
                  onTap: () => onChanged(family),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FareTile extends StatelessWidget {
  const _FareTile({
    required this.family,
    required this.price,
    required this.hint,
    required this.selected,
    required this.onTap,
  });

  final FareFamily family;
  final double price;
  final String hint;
  final bool selected;
  final VoidCallback onTap;

  static const Duration _ease = Duration(milliseconds: 220);

  @override
  Widget build(BuildContext context) {
    final bool popular = family == FareFamily.recommended;
    final String amount = Fmt.money(price, decimals: false);

    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: '${family.label}, $amount per traveller, $hint',
      excludeSemantics: true,
      onTap: onTap,
      child: PressEffect(
        onTap: onTap,
        scale: 0.97,
        child: Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            AnimatedContainer(
              duration: _ease,
              curve: Curves.easeOut,
              padding: const EdgeInsets.fromLTRB(12, 16, 10, 13),
              decoration: BoxDecoration(
                color: selected ? _chosenFill : AppColors.surface,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: selected ? AppColors.primary : AppColors.lineOnCanvas,
                  width: selected ? 1.6 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      // Shrinks a hair rather than clip "Classic" on the
                      // smallest phone at the largest text.
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            family.label,
                            maxLines: 1,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      _Radio(selected: selected),
                    ],
                  ),
                  const SizedBox(height: 10),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: AnimatedDefaultTextStyle(
                      duration: _ease,
                      style: TextStyle(
                        fontFamily: DefaultTextStyle.of(
                          context,
                        ).style.fontFamily,
                        fontSize: 21,
                        height: 1.1,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.5,
                        color: selected ? AppColors.primary : AppColors.ink,
                      ),
                      child: Text(amount, maxLines: 1),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    hint,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      height: 1.25,
                      fontWeight: FontWeight.w500,
                      letterSpacing: -0.05,
                      color: AppColors.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
            if (popular)
              const Positioned(
                top: -FareTiles._badgeRise,
                left: 0,
                right: 0,
                child: Center(child: _PopularTab()),
              ),
          ],
        ),
      ),
    );
  }

  /// The faintest wash of brand on the chosen tile.
  static final Color _chosenFill = Color.lerp(
    AppColors.surface,
    AppColors.primarySoft,
    0.45,
  )!;
}

/// Hollow ring, or the solid brand disc with a tick — "chosen", said the one
/// way the app says it.
class _Radio extends StatelessWidget {
  const _Radio({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      width: 20,
      height: 20,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? AppColors.primary : AppColors.surface,
        border: Border.all(
          color: selected ? AppColors.primary : AppColors.lineOnCanvas,
          width: 1.5,
        ),
      ),
      child: AnimatedScale(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutBack,
        scale: selected ? 1 : 0,
        child: const Icon(Icons.check_rounded, size: 13, color: Colors.white),
      ),
    );
  }
}

/// "Most popular", riding the top edge of the Classic tile.
class _PopularTab extends StatelessWidget {
  const _PopularTab();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
      decoration: BoxDecoration(
        gradient: AppColors.actionGradient,
        borderRadius: BorderRadius.circular(100),
      ),
      child: const Text(
        'Most popular',
        maxLines: 1,
        style: TextStyle(
          fontSize: 10,
          height: 1.2,
          fontWeight: FontWeight.w700,
          letterSpacing: 0,
          color: Colors.white,
        ),
      ),
    );
  }
}

// ── The chosen fare, line by line ───────────────────────────────────────────

/// What the chosen fare includes — a tick for what comes with it, a cross
/// for what doesn't, and the specifics on the right. One card for whichever
/// tile is chosen; changing the tile changes only the lines that differ.
class FareDetailCard extends StatelessWidget {
  const FareDetailCard({super.key, required this.family, required this.cabin});

  final FareFamily family;
  final CabinClass cabin;

  static const Duration _swap = Duration(milliseconds: 240);

  @override
  Widget build(BuildContext context) {
    final List<FareBenefit> lines = family.benefitsFor(cabin);

    return BookingCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AnimatedSwitcher(
            duration: _swap,
            layoutBuilder: _topLeft,
            child: CardHeading(
              key: ValueKey(family),
              icon: AppIcons.ticket,
              title: '${family.label} includes',
              subtitle: family.tagline,
            ),
          ),
          const SizedBox(height: 10),
          for (final (i, line) in lines.indexed) ...[
            if (i > 0)
              const Padding(
                padding: EdgeInsets.only(left: 34),
                child: Divider(height: 1, thickness: 1, color: AppColors.line),
              ),
            _BenefitRow(line: line),
          ],
        ],
      ),
    );
  }

  static Widget _topLeft(Widget? current, List<Widget> previous) =>
      Stack(alignment: Alignment.topLeft, children: [...previous, ?current]);
}

class _BenefitRow extends StatelessWidget {
  const _BenefitRow({required this.line});

  final FareBenefit line;

  @override
  Widget build(BuildContext context) {
    final bool on = line.included;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        children: [
          AnimatedSwitcher(
            duration: FareDetailCard._swap,
            switchInCurve: Curves.easeOutBack,
            transitionBuilder: (child, animation) => ScaleTransition(
              scale: animation,
              child: FadeTransition(opacity: animation, child: child),
            ),
            child: _Mark(key: ValueKey(on), included: on),
          ),
          const SizedBox(width: 12),
          AnimatedDefaultTextStyle(
            duration: FareDetailCard._swap,
            style: TextStyle(
              fontFamily: DefaultTextStyle.of(context).style.fontFamily,
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              letterSpacing: -0.1,
              color: on ? AppColors.ink : AppColors.inkMuted,
            ),
            child: Text(line.title, maxLines: 1),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: AnimatedSwitcher(
              duration: FareDetailCard._swap,
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.centerRight,
                children: [...previous, ?current],
              ),
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.35),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              ),
              child: Text(
                line.value,
                key: ValueKey(line.value),
                maxLines: 2,
                textAlign: TextAlign.end,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.25,
                  fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                  letterSpacing: -0.1,
                  color: on ? AppColors.ink : AppColors.inkFaint,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// ✓ in a soft brand disc, or ✕ in a grey one.
class _Mark extends StatelessWidget {
  const _Mark({super.key, required this.included});

  final bool included;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: included ? AppColors.primarySoft : AppColors.surfaceAlt,
      ),
      child: Icon(
        included ? Icons.check_rounded : Icons.close_rounded,
        size: 14,
        color: included ? AppColors.primary : AppColors.inkFaint,
      ),
    );
  }
}
