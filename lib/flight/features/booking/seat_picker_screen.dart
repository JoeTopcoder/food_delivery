import 'package:material_ui/material_ui.dart';

import 'package:food_driver/utils/friendly_error.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../data/duffel_service.dart';

/// The chosen seat and the service that books it.
class SeatChoice {
  const SeatChoice({
    required this.designator,
    required this.service,
    this.segmentId,
  });
  final String designator;
  final DuffelSeatService service;
  final String? segmentId;

  /// The real Duffel net price — what gets paid to Duffel.
  double get amount => service.amountValue;

  /// What the customer is shown and charged (markup applied).
  double get sellAmount => service.sellValue;
  String get currency => (service.totalCurrency ?? '').toUpperCase();
}

/// A seat map for an offer, drawn as a cabin grid the customer can pick from.
///
/// Scope: the first segment's map (the seat the boarding pass shows). Only
/// seats the airline actually sells here are tappable; everything else — taken
/// seats, aisles, exits, lavatories — is shown but inert. Pops a [SeatChoice]
/// (or null) back to the booking screen.
class SeatPickerScreen extends StatefulWidget {
  const SeatPickerScreen({
    super.key,
    required this.offerId,
    this.initial,
  });

  final String offerId;
  final String? initial;

  @override
  State<SeatPickerScreen> createState() => _SeatPickerScreenState();
}

class _SeatPickerScreenState extends State<SeatPickerScreen> {
  final DuffelService _duffel = DuffelService();
  late Future<List<DuffelSeatMap>> _future;

  DuffelSeatElement? _selected;
  String? _segmentId;

  @override
  void initState() {
    super.initState();
    _future = _duffel.seatMaps(widget.offerId);
  }

  void _confirm() {
    final seat = _selected;
    final svc = seat?.cheapest;
    if (seat == null || svc == null) {
      Navigator.of(context).pop();
      return;
    }
    Navigator.of(context).pop(SeatChoice(
      designator: seat.designator ?? '',
      service: svc,
      segmentId: _segmentId,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: const Text('Choose your seat',
            style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(const _NoSeat()),
            child: const Text('Skip',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
      body: FutureBuilder<List<DuffelSeatMap>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(
                child: CircularProgressIndicator(color: AppColors.primary));
          }
          if (snap.hasError) {
            return _Message(
              friendlyError(snap.error),
              onSkip: () => Navigator.of(context).pop(const _NoSeat()),
            );
          }
          final maps = snap.data ?? const [];
          final map = maps.isNotEmpty ? maps.first : null;
          _segmentId ??= map?.segmentId;
          final cabins = map?.cabins ?? const [];
          final bool anySeat = cabins.any((c) => c.rows.any((r) =>
              r.sections.any((s) => s.elements.any((e) => e.isAvailable))));

          if (map == null || !anySeat) {
            return _Message(
              'No seats are available to pre-select on this flight — '
              'your seat is assigned at check-in.',
              onSkip: () => Navigator.of(context).pop(const _NoSeat()),
            );
          }

          return Column(
            children: [
              const _Legend(),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  child: Column(
                    children: [
                      for (final cabin in cabins)
                        _CabinGrid(
                          cabin: cabin,
                          selected: _selected,
                          onPick: (e) => setState(() => _selected = e),
                        ),
                    ],
                  ),
                ),
              ),
              _Footer(selected: _selected, onConfirm: _confirm),
            ],
          );
        },
      ),
    );
  }
}

/// Sentinel popped when the customer chooses no seat (vs. backing out).
class _NoSeat extends SeatChoice {
  const _NoSeat()
      : super(designator: '', service: const DuffelSeatService(id: ''));
}

/// Marks a result as "no seat" rather than "cancelled".
bool isNoSeat(Object? r) => r is _NoSeat;

class _CabinGrid extends StatelessWidget {
  const _CabinGrid({
    required this.cabin,
    required this.selected,
    required this.onPick,
  });

  final DuffelCabin cabin;
  final DuffelSeatElement? selected;
  final ValueChanged<DuffelSeatElement> onPick;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (cabin.cabinClass != null) ...[
          const SizedBox(height: 8),
          Text(_title(cabin.cabinClass!),
              style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                  color: AppColors.inkMuted)),
          const SizedBox(height: 8),
        ],
        for (final row in cabin.rows) _RowView(row: row, selected: selected, onPick: onPick),
      ],
    );
  }

  static String _title(String c) =>
      c.isEmpty ? '' : '${c[0].toUpperCase()}${c.substring(1)} cabin';
}

class _RowView extends StatelessWidget {
  const _RowView({required this.row, required this.selected, required this.onPick});

  final DuffelSeatRow row;
  final DuffelSeatElement? selected;
  final ValueChanged<DuffelSeatElement> onPick;

  @override
  Widget build(BuildContext context) {
    // Non-seat structural rows (exit, lavatory, galley) render as a thin label.
    final structural = _structuralLabel(row);
    if (structural != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          const Expanded(child: Divider(color: AppColors.lineOnCanvas)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(structural,
                style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1,
                    color: AppColors.inkFaint)),
          ),
          const Expanded(child: Divider(color: AppColors.lineOnCanvas)),
        ]),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var s = 0; s < row.sections.length; s++) ...[
            if (s > 0) const SizedBox(width: 18), // aisle
            for (final el in row.sections[s].elements)
              _SeatBox(
                element: el,
                isSelected: selected != null &&
                    el.designator != null &&
                    el.designator == selected!.designator,
                onPick: onPick,
              ),
          ],
        ],
      ),
    );
  }

  static String? _structuralLabel(DuffelSeatRow row) {
    final types = <String>{};
    bool anySeat = false;
    for (final sec in row.sections) {
      for (final e in sec.elements) {
        if (e.isSeat) anySeat = true;
        types.add(e.type);
      }
    }
    if (anySeat) return null;
    if (types.contains('exit_row')) return 'EXIT ROW';
    if (types.contains('lavatory')) return 'LAVATORY';
    if (types.contains('galley')) return 'GALLEY';
    if (types.contains('bar') || types.contains('closet') || types.contains('stairs')) {
      return 'CABIN';
    }
    return null;
  }
}

class _SeatBox extends StatelessWidget {
  const _SeatBox({
    required this.element,
    required this.isSelected,
    required this.onPick,
  });

  final DuffelSeatElement element;
  final bool isSelected;
  final ValueChanged<DuffelSeatElement> onPick;

  static const double _size = 38;

  @override
  Widget build(BuildContext context) {
    // Non-seat spacers (empty slots) keep the grid aligned.
    if (!element.isSeat) {
      return const SizedBox(width: _size + 6, height: _size);
    }
    final bool available = element.isAvailable;
    final Color bg = isSelected
        ? AppColors.primary
        : available
            ? Colors.white
            : const Color(0xFFE6E8EF);
    final Color fg = isSelected
        ? Colors.white
        : available
            ? AppColors.ink
            : AppColors.inkFaint;
    final Color border = isSelected
        ? AppColors.primary
        : available
            ? AppColors.primary.withValues(alpha: 0.5)
            : const Color(0xFFD5D8E2);

    return Padding(
      padding: const EdgeInsets.all(3),
      child: GestureDetector(
        onTap: available ? () => onPick(element) : null,
        child: Container(
          width: _size,
          height: _size,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: border, width: 1.4),
          ),
          alignment: Alignment.center,
          child: Text(
            element.designator ?? '',
            style: TextStyle(
                fontSize: 10, fontWeight: FontWeight.w800, color: fg),
          ),
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    Widget chip(Color c, Color border, String label) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: c,
                borderRadius: BorderRadius.circular(5),
                border: Border.all(color: border, width: 1.3),
              ),
            ),
            const SizedBox(width: 6),
            Text(label,
                style: const TextStyle(
                    fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.ink)),
          ],
        );

    return Container(
      width: double.infinity,
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Wrap(
        spacing: 16,
        runSpacing: 8,
        children: [
          chip(Colors.white, AppColors.primary.withValues(alpha: 0.5), 'Available'),
          chip(AppColors.primary, AppColors.primary, 'Selected'),
          chip(const Color(0xFFE6E8EF), const Color(0xFFD5D8E2), 'Unavailable'),
        ],
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.selected, required this.onConfirm});

  final DuffelSeatElement? selected;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) {
    final DuffelSeatService? svc = selected?.cheapest;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final bool has = svc != null;
    return Container(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + bottomInset),
      decoration: const BoxDecoration(
        color: Colors.white,
        boxShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 12, offset: Offset(0, -4))],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(has ? 'Seat ${selected!.designator}' : 'No seat selected',
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.ink)),
                if (svc != null)
                  Text(_price(svc),
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.primary)),
              ],
            ),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: onConfirm,
            child: Text(has ? 'Confirm seat' : 'Done',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }

  static String _price(DuffelSeatService svc) {
    final cur = (svc.totalCurrency ?? '').toUpperCase();
    // Show the customer-facing price (markup applied), not the Duffel net.
    final v = svc.sellValue;
    if (v == 0) return 'Free';
    if (cur == 'USD' || cur.isEmpty) return Fmt.money(v);
    return '$cur ${Fmt.grouped(v)}';
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text, {required this.onSkip});
  final String text;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.event_seat_rounded, size: 48, color: AppColors.inkFaint),
            const SizedBox(height: 14),
            Text(text,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.ink, fontWeight: FontWeight.w600)),
            const SizedBox(height: 18),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
              onPressed: onSkip,
              child: const Text('Continue'),
            ),
          ],
        ),
      ),
    );
  }
}
