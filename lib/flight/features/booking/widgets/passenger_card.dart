import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/widgets/press_effect.dart';
import '../../../models/models.dart';
import 'booking_card.dart';
import 'passenger_fields.dart';

/// One traveller's card on the passengers step.
///
/// The head says three things at a glance: which seat this is, who is in it,
/// and whether it is done — a green tick on the disc when it is, a count of
/// what is left when it is not (grey until Continue, red after). Under the
/// head is either the form or, once complete, a four-fact summary.
class PassengerCard extends StatelessWidget {
  const PassengerCard({
    super.key,
    required this.label,
    required this.name,
    required this.initials,
    required this.missing,
    required this.flagged,
    required this.open,
    required this.onEdit,
    required this.onDone,
    required this.child,
  });

  /// "Traveller 2 · Adult"
  final String label;

  /// "Maya Kusuma", or empty while nothing is typed.
  final String name;
  final String initials;

  /// Details still to fill or fix; 0 when the card is complete.
  final int missing;

  /// Continue has been tried, so what is missing is now a problem.
  final bool flagged;

  /// Open as the form rather than folded to its summary.
  final bool open;
  final VoidCallback onEdit;
  final VoidCallback onDone;

  /// The form, or the summary.
  final Widget child;

  bool get _complete => missing == 0;

  @override
  Widget build(BuildContext context) {
    final Widget trailing = !_complete
        ? _MissingPill(count: missing, flagged: flagged)
        : open
        ? _TextAction(label: 'Done', onTap: onDone)
        : _TextAction(label: 'Edit', onTap: onEdit);

    return BookingCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _Avatar(
                initials: name.isEmpty ? '' : initials,
                complete: _complete,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.05,
                        color: AppColors.inkFaint,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      name.isEmpty ? 'Add traveller' : name,
                      // A long passport name takes a second line rather
                      // than losing its end to an ellipsis.
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                        color: name.isEmpty
                            ? AppColors.inkFaint
                            : AppColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: KeyedSubtree(
                  key: ValueKey('$missing·$flagged·$open'),
                  child: trailing,
                ),
              ),
            ],
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: child,
          ),
        ],
      ),
    );
  }
}

/// "Edit" / "Done" in brand blue, the way an iOS list says it — a word, not
/// another pill competing with the name beside it.
class _TextAction extends StatelessWidget {
  const _TextAction({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: onTap,
      scale: 0.92,
      child: Padding(
        // A finger-sized target around a short word.
        padding: const EdgeInsets.fromLTRB(12, 10, 2, 10),
        child: Text(
          label,
          maxLines: 1,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.15,
            color: AppColors.primary,
          ),
        ),
      ),
    );
  }
}

/// Initials in the brand disc, or an empty seat, with a green tick on the
/// rim once everything the airline needs is in.
class _Avatar extends StatelessWidget {
  const _Avatar({required this.initials, required this.complete});

  final String initials;
  final bool complete;

  static const double _size = 44;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _size,
      height: _size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (initials.isEmpty)
            Container(
              width: _size,
              height: _size,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.surfaceAlt,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.lineOnCanvas),
              ),
              child: const Icon(
                AppIcons.user,
                size: 19,
                color: AppColors.inkFaint,
              ),
            )
          else
            InitialsDisc(initials: initials, size: _size),
          Positioned(
            right: -3,
            bottom: -3,
            child: AnimatedScale(
              scale: complete ? 1 : 0,
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutBack,
              child: Container(
                width: 20,
                height: 20,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.success,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.surface, width: 2),
                ),
                child: const Icon(
                  Icons.check_rounded,
                  size: 12,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "3 to fill" — grey while the traveller is still typing; "2 to fix" in red
/// once Continue has found the card short.
class _MissingPill extends StatelessWidget {
  const _MissingPill({required this.count, required this.flagged});

  final int count;
  final bool flagged;

  @override
  Widget build(BuildContext context) {
    final Color foreground = flagged ? AppColors.danger : AppColors.inkMuted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: flagged
            ? AppColors.danger.withValues(alpha: 0.09)
            : AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(100),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: flagged ? AppColors.danger : AppColors.inkFaint,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '$count ${flagged ? 'to fix' : 'to fill'}',
            maxLines: 1,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.05,
              color: foreground,
            ),
          ),
        ],
      ),
    );
  }
}

/// Saved travellers as one-tap chips, so the second seat on a couple's trip
/// is a tap rather than seven fields. The one the card holds is solid brand
/// blue with a tick; "Someone new" empties the card for a person not saved.
class SavedTravellerChips extends StatelessWidget {
  const SavedTravellerChips({
    super.key,
    required this.travellers,
    required this.selectedId,
    required this.onPick,
    this.onSomeoneNew,
  });

  final List<Traveller> travellers;

  /// The saved traveller the card was filled from.
  final String? selectedId;
  final ValueChanged<Traveller> onPick;

  /// Offered while the card holds a saved traveller.
  final VoidCallback? onSomeoneNew;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const PassengerGroupLabel('Fill from saved travellers'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final Traveller t in travellers)
              _Chip(
                label: t.isAccountHolder ? '${t.fullName} (you)' : t.fullName,
                selected: t.id == selectedId,
                adds: true,
                leading: t.id == selectedId
                    ? const Icon(
                        Icons.check_rounded,
                        size: 16,
                        color: Colors.white,
                      )
                    : InitialsDisc(initials: t.initials, size: 26),
                onTap: () => onPick(t),
              ),
            if (onSomeoneNew != null)
              _Chip(
                label: 'Someone new',
                selected: false,
                leading: const Icon(
                  AppIcons.travellerAdd,
                  size: 16,
                  color: AppColors.primary,
                ),
                onTap: onSomeoneNew!,
              ),
          ],
        ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.label,
    required this.selected,
    required this.leading,
    required this.onTap,
    this.adds = false,
  });

  final String label;
  final bool selected;
  final Widget leading;
  final VoidCallback onTap;

  /// Ends in a "+" while not chosen — tapping puts this person on the card.
  final bool adds;

  @override
  Widget build(BuildContext context) {
    return PressEffect(
      onTap: selected ? null : onTap,
      scale: 0.95,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 36,
        padding: EdgeInsets.fromLTRB(5, 0, adds && !selected ? 10 : 14, 0),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.surface,
          borderRadius: BorderRadius.circular(100),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.lineOnCanvas,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(width: 26, height: 26, child: Center(child: leading)),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.15,
                  color: selected ? Colors.white : AppColors.ink,
                ),
              ),
            ),
            if (adds && !selected) ...[
              const SizedBox(width: 6),
              const Icon(AppIcons.add, size: 15, color: AppColors.primary),
            ],
          ],
        ),
      ),
    );
  }
}

/// A complete card folded down to what a gate agent would check, two by
/// two under a hairline — no panel of its own inside the card.
class PassengerSummary extends StatelessWidget {
  const PassengerSummary({super.key, required this.facts});

  /// (label, value) pairs, read across then down.
  final List<(String, String)> facts;

  @override
  Widget build(BuildContext context) {
    final List<Widget> rows = [];
    for (int i = 0; i < facts.length; i += 2) {
      if (i > 0) rows.add(const SizedBox(height: 12));
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _Fact(fact: facts[i])),
            const SizedBox(width: 12),
            Expanded(
              child: i + 1 < facts.length
                  ? _Fact(fact: facts[i + 1])
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Divider(height: 1, thickness: 1, color: AppColors.line),
          const SizedBox(height: 14),
          ...rows,
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.fact});

  final (String, String) fact;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          fact.$1,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
            color: AppColors.inkFaint,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          fact.$2,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.15,
            color: AppColors.ink,
          ),
        ),
      ],
    );
  }
}
