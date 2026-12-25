import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/flight_bookings_service.dart';

/// A boarding-pass card in the Skyward style — the dark-blue pass with the
/// route, passenger, flight details and a perforated barcode stub — built from
/// a real [FlightBooking]. Fields we don't collect (seat) show a dash.
class BoardingPassCard extends StatelessWidget {
  const BoardingPassCard({super.key, required this.booking, this.onTap});

  final FlightBooking booking;
  final VoidCallback? onTap;

  bool get _hasSeat => (booking.seat ?? '').trim().isNotEmpty;

  /// The stub's big value: the seat when one was chosen, else the booking ref.
  String get _stubValue {
    if (_hasSeat) return booking.seat!.trim().toUpperCase();
    final ref = (booking.bookingReference ?? '').trim();
    return ref.isEmpty ? '—' : ref.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final String passenger =
        (booking.passengerName ?? '').trim().isEmpty
            ? 'Passenger'
            : booking.passengerName!.trim().toUpperCase();

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.25),
                blurRadius: 20,
                offset: const Offset(0, 10)),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── Main pass ────────────────────────────────────────────
                Expanded(
                  child: Container(
                    color: AppColors.primary,
                    padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('BOARDING PASS',
                                      style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 0.5)),
                                  const SizedBox(height: 4),
                                  Row(children: [
                                    const Icon(Icons.flight_rounded,
                                        size: 13, color: Colors.white70),
                                    const SizedBox(width: 5),
                                    Flexible(
                                      child: Text(booking.carrier ?? 'Airline',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              color: Colors.white70,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600)),
                                    ),
                                  ]),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                const Text('BOARDING',
                                    style: TextStyle(
                                        color: Colors.white54,
                                        fontSize: 9,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 1)),
                                Text(_time(booking.departingAt),
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 20,
                                        fontWeight: FontWeight.w900)),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        const Text('PASSENGER',
                            style: TextStyle(
                                color: Colors.white54,
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1)),
                        const SizedBox(height: 2),
                        Text(passenger,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.w800)),
                        const SizedBox(height: 16),
                        // Route.
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _routeEnd(
                                code: booking.origin ?? '—',
                                city: booking.originCity ?? booking.origin ?? '',
                                alignEnd: false,
                                label: 'FROM'),
                            const Expanded(
                              child: Padding(
                                padding: EdgeInsets.symmetric(horizontal: 8),
                                child: _DottedPlane(),
                              ),
                            ),
                            _routeEnd(
                                code: booking.destination ?? '—',
                                city: booking.destinationCity ??
                                    booking.destination ?? '',
                                alignEnd: true,
                                label: 'TO'),
                          ],
                        ),
                        const SizedBox(height: 16),
                        // DATE / TIME / FLIGHT / SEAT well.
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              _fact('DATE', _dateShort(booking.departingAt)),
                              _fact('TIME', _time(booking.departingAt)),
                              _fact('FLIGHT', booking.flightNumber ?? '—'),
                              if (_hasSeat)
                                _fact('SEAT', booking.seat!.trim().toUpperCase(),
                                    last: true)
                              else
                                _fact('CLASS', _cabin(booking.cabin), last: true),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // ── Perforated barcode stub ──────────────────────────────
                Container(
                  width: 74,
                  color: AppColors.primary,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const RotatedBox(
                        quarterTurns: 1,
                        child: SizedBox(
                          width: 96,
                          height: 34,
                          child: _Barcode(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(_hasSeat ? 'SEAT' : 'BOOKING',
                          style: const TextStyle(
                              color: Colors.white54,
                              fontSize: 8,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1)),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(_stubValue,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: _hasSeat ? 16 : 13,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.5)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _routeEnd({
    required String code,
    required String city,
    required bool alignEnd,
    required String label,
  }) {
    return Column(
      crossAxisAlignment:
          alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(
                color: Colors.white54,
                fontSize: 9,
                fontWeight: FontWeight.w700,
                letterSpacing: 1)),
        Text(code,
            style: const TextStyle(
                color: Colors.white,
                fontSize: 30,
                fontWeight: FontWeight.w900,
                height: 1.05)),
        if (city.isNotEmpty)
          SizedBox(
            width: 92,
            child: Text(city,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: alignEnd ? TextAlign.right : TextAlign.left,
                style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                    fontWeight: FontWeight.w500)),
          ),
      ],
    );
  }

  Widget _fact(String label, String value, {bool last = false}) {
    return Expanded(
      child: Container(
        decoration: last
            ? null
            : const BoxDecoration(
                border: Border(
                    right: BorderSide(color: AppColors.lineOnCanvas))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: const TextStyle(
                    color: AppColors.inkMuted,
                    fontSize: 8,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5)),
            const SizedBox(height: 2),
            Text(value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: AppColors.ink,
                    fontSize: 13,
                    fontWeight: FontWeight.w800)),
          ],
        ),
      ),
    );
  }

  static String _time(DateTime? d) => d == null
      ? '--:--'
      : '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  /// The cabin, title-cased for the pass; "Economy" when none was recorded.
  static String _cabin(String? c) {
    final v = (c ?? '').trim();
    if (v.isEmpty) return 'Economy';
    return v[0].toUpperCase() + v.substring(1).toLowerCase();
  }

  static String _dateShort(DateTime? d) {
    if (d == null) return '—';
    const months = [
      'Jan','Feb','Mar','Apr','May','Jun',
      'Jul','Aug','Sep','Oct','Nov','Dec'
    ];
    return '${d.day} ${months[d.month - 1]}';
  }
}

/// A dotted line with a small plane in the middle, between the two airports.
///
/// Drawn with [CustomPaint] rather than a `LayoutBuilder` on purpose: this card
/// sits inside an [IntrinsicHeight], which must measure its children's intrinsic
/// height, and a `LayoutBuilder` cannot report one — using it here throws during
/// layout and leaves the whole pass blank.
class _DottedPlane extends StatelessWidget {
  const _DottedPlane();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(top: 18),
      child: Row(
        children: [
          Expanded(child: SizedBox(height: 2, child: _DotsPaint())),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: Icon(Icons.flight_rounded, size: 16, color: Colors.white),
          ),
          Expanded(child: SizedBox(height: 2, child: _DotsPaint())),
        ],
      ),
    );
  }
}

/// Evenly spaced dots across the available width.
class _DotsPaint extends StatelessWidget {
  const _DotsPaint();

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _DotsPainter(), size: Size.infinite);
}

class _DotsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0) return;
    final paint = Paint()..color = Colors.white54;
    final n = (size.width / 6).floor().clamp(1, 20);
    final cy = size.height / 2;
    if (n == 1) {
      canvas.drawCircle(Offset(size.width / 2, cy), 1, paint);
      return;
    }
    final gap = size.width / (n - 1);
    for (var i = 0; i < n; i++) {
      canvas.drawCircle(Offset(i * gap, cy), 1, paint);
    }
  }

  @override
  bool shouldRepaint(_DotsPainter oldDelegate) => false;
}

/// A simple decorative barcode (white bars on the blue stub).
class _Barcode extends StatelessWidget {
  const _Barcode();

  @override
  Widget build(BuildContext context) => CustomPaint(
      painter: _BarcodePainter(), size: const Size(96, 34));
}

class _BarcodePainter extends CustomPainter {
  // A fixed, plausible bar pattern (no live scan — purely visual).
  static const List<double> _widths = [
    2, 1, 3, 1, 1, 2, 1, 3, 2, 1, 1, 2, 3, 1, 2, 1, 1, 3, 1, 2, 2, 1, 3, 1,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white;
    double x = 0;
    for (var i = 0; i < _widths.length && x < size.width; i++) {
      final w = _widths[i];
      if (i.isEven) {
        canvas.drawRect(Rect.fromLTWH(x, 0, w, size.height), paint);
      }
      x += w + 1;
    }
  }

  @override
  bool shouldRepaint(_BarcodePainter oldDelegate) => false;
}
