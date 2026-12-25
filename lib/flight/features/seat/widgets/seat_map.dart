import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_fonts.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/widgets/press_effect.dart';
import '../../../models/models.dart';
import 'cabin_layout.dart';
import 'cabin_painter.dart';

/// One section of the cabin, seen from above with the nose at the top — the
/// way a traveller pictures the aircraft they are about to board.
///
/// The aircraft itself is painted in one layer ([CabinPainter]): the
/// fuselage with a window beside every row, the flight deck's windscreen in
/// the nose, wings out past the over-wing rows, EXIT marks at the doors, the
/// tail cone and its stabilisers on the last section. Over it sit the parts
/// that are touched or read: the galley and lavatory blocks, the column
/// letters, and the seats, each drawn as a seat — backrest, cushion and
/// armrests — facing the nose with the row number in the aisle beside it.
///
/// A party books seats one traveller at a time. The traveller being seated
/// takes the solid brand fill with their initials; everyone else in the
/// booking keeps their seat tinted with theirs — still visible beside yours,
/// and not a seat anyone else can be put in.
class SeatMap extends StatelessWidget {
  const SeatMap({
    super.key,
    required this.seats,
    required this.selected,
    required this.onSelect,
    this.selectedInitials,
    this.companions = const {},
    this.cabin = CabinClass.economy,
    this.nose = true,
    this.tail = false,
    this.wings = false,
    this.previous,
    this.next,
  });

  final List<CabinSeat> seats;

  /// The seat of the traveller being seated now.
  final String? selected;
  final ValueChanged<CabinSeat> onSelect;

  /// "AP" — printed on [selected] in place of the letter, so the seat reads
  /// as whose it is. Null keeps the letter.
  final String? selectedInitials;

  /// The rest of the party's seats on this flight: "12B" → "MK".
  final Map<String, String> companions;

  /// Economy's narrow seats, or the wider, deeper ones up front.
  final CabinClass cabin;

  /// The section starts at the nose, with the flight deck.
  final bool nose;

  /// And ends at the tail.
  final bool tail;

  /// The wings sit beside this section's over-wing rows.
  final bool wings;

  /// "Rows 1–16" and a way there — the section ahead of this one, linked
  /// from its cut-off top.
  final SectionLink? previous;

  /// The section behind, linked from the bottom.
  final SectionLink? next;

  /// The flight deck — what the cabin opens on.
  static const Key noseKey = ValueKey('seat-map-nose');

  @override
  Widget build(BuildContext context) {
    final List<List<CabinSeat>> rows = [
      for (int i = 0; i < seats.length; i += 4)
        seats.sublist(i, (i + 4).clamp(0, seats.length)),
    ];
    final CabinGeometry g = CabinGeometry.of(cabin);
    final bool still = MediaQuery.disableAnimationsOf(context);

    return MediaQuery.withClampedTextScaling(
      // A diagram: the seats are drawn to size, so their type may grow a
      // little with the reader's setting but not past what fits in them.
      maxScaleFactor: 1.1,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final CabinLayout layout = CabinLayout(
            geometry: g,
            extraRows: [for (final row in rows) row.first.extraLegroom],
            width: constraints.maxWidth,
            nose: nose,
            tail: tail,
            wings: wings,
          );
          final List<double> cols = layout.columns;

          return RepaintBoundary(
            child: SizedBox(
              width: layout.width,
              height: layout.height,
              child: CustomPaint(
                painter: CabinPainter(layout: layout, label: _exitStyle),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    if (layout.hasNose)
                      Positioned(
                        left: layout.hullLeft,
                        width: layout.hullWidth,
                        top: 0,
                        height: layout.noseLength,
                        child: const SizedBox(key: noseKey),
                      ),
                    ..._facilities(layout),
                    Positioned(
                      left: cols[0],
                      top: layout.headerTop,
                      height: CabinLayout.headerHeight,
                      child: IgnorePointer(
                        child: ExcludeSemantics(child: _ColumnLetters(g)),
                      ),
                    ),
                    for (final (i, row) in rows.indexed)
                      Positioned(
                        left: cols[0],
                        top: layout.rowTops[i],
                        height: g.seatHeight,
                        child: _SeatRow(
                          seats: row,
                          geometry: g,
                          selected: selected,
                          selectedInitials: selectedInitials,
                          companions: companions,
                          onSelect: onSelect,
                          still: still,
                        ),
                      ),
                    if (previous != null)
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 10,
                        child: Center(
                          child: _SectionPill(link: previous!, up: true),
                        ),
                      ),
                    if (next != null)
                      Positioned(
                        left: 0,
                        right: 0,
                        top: layout.rowsBottom + 18,
                        child: Center(
                          child: _SectionPill(link: next!, up: false),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  static const TextStyle _exitStyle = TextStyle(
    fontFamily: AppFonts.sans,
    fontSize: 8,
    height: 1,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.9,
    color: AppColors.primary,
  );

  /// Galley and lavatories behind the flight deck or between two cabins,
  /// and the rear galley ahead of the tail.
  List<Widget> _facilities(CabinLayout layout) {
    final List<double> cols = layout.columns;
    final double pair = layout.geometry.pairWidth;
    const double h = CabinLayout.blockHeight - 8;

    Widget tile(double left, double top, double width, _Facility kind) =>
        Positioned(
          left: left,
          top: top,
          width: width,
          height: h,
          child: _FacilityTile(kind: kind),
        );

    final double front = layout.blockTop + 4;
    return [
      tile(cols[0], front, pair, _Facility.lavatory),
      tile(cols[2], front, pair, _Facility.galley),
      if (layout.rearTop != null) ...[
        tile(cols[0], layout.rearTop!, pair, _Facility.lavatory),
        tile(cols[2], layout.rearTop!, pair, _Facility.lavatory),
        tile(
          cols[0],
          layout.rearTop! + CabinLayout.blockHeight - 2,
          cols[3] + layout.geometry.seatWidth - cols[0],
          _Facility.galley,
        ),
      ],
    ];
  }
}

/// A way to the next section along, shown where the drawing is cut off.
@immutable
class SectionLink {
  const SectionLink({required this.label, required this.onTap});

  /// "Rows 17–32"
  final String label;
  final VoidCallback onTap;
}

class _SectionPill extends StatelessWidget {
  const _SectionPill({required this.link, required this.up});

  final SectionLink link;
  final bool up;

  @override
  Widget build(BuildContext context) {
    final Widget arrow = RotatedBox(
      quarterTurns: up ? 2 : 0,
      child: const Icon(
        AppIcons.chevronDown,
        size: 13,
        color: AppColors.primary,
      ),
    );
    return PressEffect(
      onTap: link.onTap,
      scale: 0.94,
      child: Container(
        height: 30,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(100),
          border: Border.all(color: AppColors.lineOnCanvas),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            arrow,
            const SizedBox(width: 6),
            Text(
              link.label,
              maxLines: 1,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.1,
                color: AppColors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _Facility { galley, lavatory }

/// A galley or lavatory: a soft tile with its sign on it.
class _FacilityTile extends StatelessWidget {
  const _FacilityTile({required this.kind});

  final _Facility kind;

  @override
  Widget build(BuildContext context) {
    final bool galley = kind == _Facility.galley;
    return Semantics(
      label: galley ? 'Galley' : 'Lavatory',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: AppColors.line),
        ),
        child: Center(
          child: galley
              ? const Icon(AppIcons.meal, size: 15, color: AppColors.inkFaint)
              : const Text(
                  'WC',
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: AppColors.inkFaint,
                  ),
                ),
        ),
      ),
    );
  }
}

/// A B · C D — over the seat columns, once, at the top of the section.
class _ColumnLetters extends StatelessWidget {
  const _ColumnLetters(this.g);

  final CabinGeometry g;

  @override
  Widget build(BuildContext context) {
    Widget letter(String l) => SizedBox(
      width: g.seatWidth,
      child: Center(
        child: Text(
          l,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
            color: AppColors.inkFaint,
          ),
        ),
      ),
    );
    return Row(
      children: [
        letter('A'),
        SizedBox(width: g.pairGap),
        letter('B'),
        SizedBox(width: g.aisle),
        letter('C'),
        SizedBox(width: g.pairGap),
        letter('D'),
      ],
    );
  }
}

/// One row of the aircraft, window to window, its number in the aisle.
class _SeatRow extends StatelessWidget {
  const _SeatRow({
    required this.seats,
    required this.geometry,
    required this.selected,
    required this.selectedInitials,
    required this.companions,
    required this.onSelect,
    required this.still,
  });

  final List<CabinSeat> seats;
  final CabinGeometry geometry;
  final String? selected;
  final String? selectedInitials;
  final Map<String, String> companions;
  final ValueChanged<CabinSeat> onSelect;
  final bool still;

  @override
  Widget build(BuildContext context) {
    final CabinGeometry g = geometry;
    Widget seatAt(int index) => index < seats.length
        ? _Seat(
            seat: seats[index],
            geometry: g,
            isSelected: seats[index].label == selected,
            selectedInitials: selectedInitials,
            companion: companions[seats[index].label],
            onTap: () => onSelect(seats[index]),
            still: still,
          )
        : SizedBox(width: g.seatWidth, height: g.seatHeight);

    return Row(
      children: [
        seatAt(0),
        SizedBox(width: g.pairGap),
        seatAt(1),
        // The walkway carries the row number — the way a cabin is actually
        // read, and what stops the seats needing to spell it out.
        SizedBox(
          width: g.aisle,
          child: Center(
            child: Text(
              seats.isEmpty ? '' : '${seats.first.row}',
              maxLines: 1,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.1,
                color: AppColors.inkFaint,
              ),
            ),
          ),
        ),
        seatAt(2),
        SizedBox(width: g.pairGap),
        seatAt(3),
      ],
    );
  }
}

/// The colours one state of a seat is drawn in.
@immutable
class _SeatLook {
  const _SeatLook(this.fill, this.back, this.border, this.ink);

  final Color fill;
  final Color back;
  final Color border;
  final Color ink;

  static const _SeatLook available = _SeatLook(
    AppColors.surface,
    Color(0xFFF0F3F9),
    Color(0xFFCCD5E5),
    AppColors.inkMuted,
  );

  static const _SeatLook extra = _SeatLook(
    Color(0xFFE6F6FD),
    Color(0xFFCDEBF8),
    Color(0xFF8ACFEE),
    AppColors.secondaryDeep,
  );

  static const _SeatLook taken = _SeatLook(
    AppColors.line,
    Color(0xFFDCE1EB),
    Color(0x00000000),
    Color(0x00000000),
  );

  static const _SeatLook selected = _SeatLook(
    AppColors.primary,
    AppColors.primaryDeep,
    AppColors.primary,
    Colors.white,
  );

  static const _SeatLook companion = _SeatLook(
    AppColors.primarySoft,
    Color(0xFFD5DDF5),
    AppColors.primary,
    AppColors.primary,
  );
}

class _Seat extends StatelessWidget {
  const _Seat({
    required this.seat,
    required this.geometry,
    required this.isSelected,
    required this.onTap,
    required this.still,
    this.selectedInitials,
    this.companion,
  });

  final CabinSeat seat;
  final CabinGeometry geometry;
  final bool isSelected;
  final VoidCallback onTap;
  final bool still;
  final String? selectedInitials;

  /// Initials of the travelling companion sitting here, if one is.
  final String? companion;

  @override
  Widget build(BuildContext context) {
    final bool taken = seat.status == SeatStatus.taken;

    final _SeatLook look;
    String? text = seat.letter;
    if (isSelected) {
      look = _SeatLook.selected;
      text = selectedInitials ?? seat.letter;
    } else if (companion != null) {
      look = _SeatLook.companion;
      text = companion;
    } else if (taken) {
      look = _SeatLook.taken;
      // Sold seats carry no letter: a cabin reads faster when what is gone
      // is simply a shape and only what you can take is labelled.
      text = null;
    } else if (seat.extraLegroom) {
      look = _SeatLook.extra;
    } else {
      look = _SeatLook.available;
    }

    Widget shape = SeatShape(
      fill: look.fill,
      back: look.back,
      border: look.border,
      premium: geometry.premium,
      width: geometry.seatWidth,
      height: geometry.seatHeight,
      child: text == null
          ? null
          : Text(
              text,
              maxLines: 1,
              style: TextStyle(
                fontSize: text.length > 1 ? 11 : 12.5,
                fontWeight: FontWeight.w700,
                letterSpacing: text.length > 1 ? 0 : -0.2,
                color: look.ink,
              ),
            ),
    );

    // The pick settles into the seat rather than blinking on.
    if (isSelected && !still) {
      shape = TweenAnimationBuilder<double>(
        key: ValueKey('picked-${seat.label}'),
        tween: Tween(begin: 0.8, end: 1),
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutBack,
        builder: (context, s, child) => Transform.scale(scale: s, child: child),
        child: shape,
      );
    }

    final bool open = !taken && companion == null;
    return Semantics(
      label:
          'Seat ${seat.label}'
          '${seat.extraLegroom ? ', extra legroom' : ''}'
          '${taken ? ', taken' : ''}',
      button: open,
      selected: isSelected,
      excludeSemantics: true,
      child: GestureDetector(
        // A companion's seat is held for them: it takes no taps any more
        // than a sold one does.
        onTap: open ? onTap : null,
        behavior: HitTestBehavior.opaque,
        child: shape,
      ),
    );
  }
}

/// A seat seen from above, facing the nose: the backrest across the back,
/// an armrest down either side, and the cushion between them.
///
/// Three rounded pieces rather than one square — a rounded square alone is a
/// button, and the same square with a backrest and arms is unmistakably a
/// seat.
class SeatShape extends StatelessWidget {
  const SeatShape({
    super.key,
    required this.fill,
    required this.border,
    this.back,
    this.premium = false,
    this.width = 40,
    this.height = 42,
    this.child,
  });

  /// A recliner: broader arms, and a leg rest folded out in front.
  final bool premium;

  /// The cushion.
  final Color fill;

  /// The backrest and armrests — a shade deeper than [fill] for depth.
  final Color? back;

  final Color border;
  final double width;
  final double height;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _SeatPainter(
        fill: fill,
        back: back ?? fill,
        border: border,
        premium: premium,
      ),
      child: SizedBox(
        width: width,
        height: height,
        // Centred on the cushion rather than the whole seat, so the letter
        // does not drift back into the backrest.
        child: child == null
            ? null
            : Align(
                alignment: Alignment(0, premium ? -0.06 : -0.2),
                child: child,
              ),
      ),
    );
  }
}

class _SeatPainter extends CustomPainter {
  const _SeatPainter({
    required this.fill,
    required this.back,
    required this.border,
    required this.premium,
  });

  final Color fill;
  final Color back;
  final Color border;
  final bool premium;

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;
    final double arm = (w * (premium ? 0.17 : 0.15)).clamp(3.0, 9.0);
    // A recliner's leg rest takes the front of the seat; the cushion starts
    // behind it.
    final double front = premium ? h * 0.15 : h * 0.03;

    final RRect cushion = RRect.fromLTRBAndCorners(
      arm * 0.55,
      front,
      w - arm * 0.55,
      h * 0.82,
      topLeft: Radius.circular(w * (premium ? 0.16 : 0.24)),
      topRight: Radius.circular(w * (premium ? 0.16 : 0.24)),
      bottomLeft: const Radius.circular(3),
      bottomRight: const Radius.circular(3),
    );
    final double armTop = premium ? h * 0.3 : h * 0.24;
    final Radius armRadius = Radius.circular(arm / 2);
    final RRect leftArm = RRect.fromLTRBR(0, armTop, arm, h * 0.86, armRadius);
    final RRect rightArm = RRect.fromLTRBR(
      w - arm,
      armTop,
      w,
      h * 0.86,
      armRadius,
    );
    final RRect backrest = RRect.fromLTRBAndCorners(
      0,
      h * 0.74,
      w,
      h,
      topLeft: Radius.circular(h * 0.08),
      topRight: Radius.circular(h * 0.08),
      bottomLeft: Radius.circular(w * 0.2),
      bottomRight: Radius.circular(w * 0.2),
    );

    final Paint face = Paint()..color = fill;
    final Paint deep = Paint()..color = back;
    final Paint line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = border;
    final bool outlined = border.a > 0;

    if (premium) {
      final RRect legRest = RRect.fromLTRBR(
        w * 0.2,
        0,
        w * 0.8,
        front + 4,
        Radius.circular(w * 0.1),
      );
      canvas.drawRRect(legRest, deep);
      if (outlined) canvas.drawRRect(legRest, line);
    }
    canvas.drawRRect(cushion, face);
    if (outlined) canvas.drawRRect(cushion, line);
    for (final RRect part in [leftArm, rightArm, backrest]) {
      canvas.drawRRect(part, deep);
      if (outlined) canvas.drawRRect(part, line);
    }
  }

  @override
  bool shouldRepaint(_SeatPainter old) =>
      old.fill != fill ||
      old.back != back ||
      old.border != border ||
      old.premium != premium;
}

/// Key explaining the seat states, drawn as the seats themselves.
class SeatLegend extends StatelessWidget {
  const SeatLegend({super.key, this.companions = false, this.extraNote});

  /// The party is more than one, so their seats need a key of their own.
  final bool companions;

  /// "$18" — what extra legroom costs on this fare, beside its key.
  final String? extraNote;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 13,
      runSpacing: 8,
      children: [
        const _LegendChip(look: _SeatLook.available, label: 'Available'),
        const _LegendChip(look: _SeatLook.selected, label: 'Selected'),
        if (companions)
          const _LegendChip(look: _SeatLook.companion, label: 'Your party'),
        const _LegendChip(look: _SeatLook.taken, label: 'Taken'),
        const _LegendChip(look: _SeatLook.extra, label: 'Extra legroom'),
      ],
    );
  }
}

class _LegendChip extends StatelessWidget {
  const _LegendChip({required this.look, required this.label});

  final _SeatLook look;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SeatShape(
          fill: look.fill,
          back: look.back,
          border: look.border,
          width: 15,
          height: 16,
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
            color: AppColors.inkMuted,
          ),
        ),
      ],
    );
  }
}
