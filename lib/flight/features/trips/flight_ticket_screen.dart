import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/airport_ride_card.dart';
import '../../data/duffel_service.dart';
import '../../data/flight_bookings_service.dart';
import 'widgets/boarding_pass_card.dart';

/// The full ticket for one booked flight, opened by tapping a ticket on the
/// home screen or in My Flights. Built from a saved [FlightBooking] — a
/// boarding-pass with the route, time, date, airline, price, status and the
/// booking reference. Upcoming, confirmed bookings can be cancelled here; the
/// Cancelled tab updates in real time once it's confirmed.
class FlightTicketScreen extends StatefulWidget {
  const FlightTicketScreen({super.key, required this.booking});

  final FlightBooking booking;

  @override
  State<FlightTicketScreen> createState() => _FlightTicketScreenState();
}

class _FlightTicketScreenState extends State<FlightTicketScreen> {
  final DuffelService _duffel = DuffelService();
  final FlightBookingsService _bookings = FlightBookingsService();
  bool _cancelling = false;

  /// Whether Duffel still allows this order to be cancelled. Null until the
  /// check returns; the button only appears once it's confirmed true, so a
  /// non-cancellable (or already-flown-at-the-airline) booking never offers it.
  bool? _cancellableRemote;

  FlightBooking get booking => widget.booking;

  @override
  void initState() {
    super.initState();
    if (!booking.isCancelled && !booking.isPast && booking.duffelOrderId.isNotEmpty) {
      _checkCancellable();
    }
  }

  Future<void> _checkCancellable() async {
    try {
      final status = await _duffel.orderStatus(booking.duffelOrderId);
      if (mounted) setState(() => _cancellableRemote = status.canCancel);
    } catch (_) {
      if (mounted) setState(() => _cancellableRemote = false);
    }
  }

  /// Confirmed, not-yet-departed, and Duffel still allows cancelling it.
  bool get _canCancel =>
      !booking.isCancelled && !booking.isPast && (_cancellableRemote ?? false);

  Future<void> _cancel() async {
    // 1) Quote the refund first so the customer sees it before committing.
    setState(() => _cancelling = true);
    DuffelCancellation quote;
    try {
      quote = await _duffel.cancelQuote(booking.duffelOrderId);
    } catch (e) {
      if (!mounted) return;
      setState(() => _cancelling = false);
      _snack('Could not start cancellation: ${_clean(e)}');
      return;
    }
    if (!mounted) return;
    setState(() => _cancelling = false);

    final bool confirmed = await _confirmDialog(quote) ?? false;
    if (!confirmed || !mounted) return;

    // 2) Confirm it — this cancels at the airline and refunds us the net.
    setState(() => _cancelling = true);
    try {
      final result = await _duffel.cancelConfirm(quote.id);
      final double duffelRefund =
          result.refundValue > 0 ? result.refundValue : quote.refundValue;
      await _bookings.markCancelled(
        booking.duffelOrderId,
        refundAmount: duffelRefund,
        refundCurrency: result.refundCurrency ?? quote.refundCurrency,
      );
      // 3) Refund the customer's card (Duffel net − fee, capped at what they
      // paid). The function updates the row's refund fields to the real amount.
      final carded = await _bookings.refundCancelledToCard(
        duffelOrderId: booking.duffelOrderId,
        duffelRefund: duffelRefund,
      );
      if (!mounted) return;
      final String note = carded == null
          ? 'Flight cancelled. Any refund will follow shortly.'
          : carded <= 0
              ? 'Flight cancelled. No refund was due after the cancellation fee.'
              : 'Flight cancelled. ${_amount(carded, quote.refundCurrency)} refunded to your card.';
      _snack(note);
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _cancelling = false);
      _snack('Cancellation failed: ${_clean(e)}');
    }
  }

  Future<bool?> _confirmDialog(DuffelCancellation q) => showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Cancel this flight?'),
          content: Text(
            '${_refundLine(q)}\n\nThis cannot be undone.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Keep flight'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red.shade600),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Cancel flight'),
            ),
          ],
        ),
      );

  String _amount(double v, String? currency) {
    final cur = (currency ?? '').toUpperCase();
    return cur == 'USD' || cur.isEmpty ? Fmt.money(v) : '$cur ${Fmt.grouped(v)}';
  }

  /// What the dialog tells the customer they'll get back: the Duffel refund
  /// minus our cancellation fee, to their card.
  String _refundLine(DuffelCancellation q) {
    final refund = q.customerRefundValue;
    if (refund <= 0) {
      return q.cancellationFee > 0
          ? 'This fare is non-refundable after the '
              '${_amount(q.cancellationFee, q.refundCurrency)} cancellation fee, '
              'so no money will be returned.'
          : 'No refund is available for this booking.';
    }
    final feeNote = q.cancellationFee > 0
        ? ' (after a ${_amount(q.cancellationFee, q.refundCurrency)} cancellation fee)'
        : '';
    return 'You\'ll be refunded ${_amount(refund, q.refundCurrency)} to your card$feeNote.';
  }

  void _snack(String msg) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
      );

  static String _clean(Object e) => e.toString().replaceFirst('Exception: ', '');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: const Text('Your ticket',
            style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
          children: [
            // ── Digital boarding pass ─────────────────────────────────────
            // Generated for a confirmed, not-yet-flown booking: the scannable
            // Skyward pass with passenger, route, flight and seat.
            if (!booking.isCancelled && !booking.isPast) ...[
              const Padding(
                padding: EdgeInsets.only(left: 2, bottom: 10),
                child: Text('Digital boarding pass',
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink)),
              ),
              BoardingPassCard(booking: booking),
              const SizedBox(height: 22),
            ],
            Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(22),
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withValues(alpha: 0.07),
                      blurRadius: 18,
                      offset: const Offset(0, 8)),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Airline header.
                  Container(
                    color: AppColors.primary,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                    child: Row(
                      children: [
                        const Icon(Icons.flight_takeoff_rounded,
                            size: 22, color: Colors.white),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(booking.carrier ?? 'Your flight',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800)),
                        ),
                        _StatusChip(booking: booking),
                      ],
                    ),
                  ),
                  // Route.
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
                    child: Row(
                      children: [
                        _End(
                          code: booking.origin ?? '—',
                          sub: booking.departingAt == null
                              ? ''
                              : _hhmm(booking.departingAt!),
                          alignEnd: false,
                        ),
                        const Expanded(
                          child: Icon(Icons.flight_rounded,
                              size: 24, color: AppColors.primary),
                        ),
                        _End(
                          code: booking.destination ?? '—',
                          sub: booking.displayAmount == null
                              ? ''
                              : '${booking.totalCurrency ?? ''} ${booking.displayAmount}',
                          alignEnd: true,
                        ),
                      ],
                    ),
                  ),
                  const _Perforation(),
                  // Details.
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      children: [
                        _Row(
                            label: 'Date',
                            value: booking.departingAt == null
                                ? '—'
                                : _dateLong(booking.departingAt!)),
                        _Row(
                            label: 'Booking reference',
                            value: booking.bookingReference ??
                                booking.duffelOrderId),
                        if (booking.displayAmount != null)
                          _Row(
                              label: 'Total paid',
                              value:
                                  '${booking.totalCurrency ?? ''} ${booking.displayAmount}'),
                        _Row(label: 'Status', value: _statusLabel),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // ── Booking details ──────────────────────────────────────────
            // Rich manifest (itinerary, passengers, price breakdown) when the
            // full order was captured at booking; a compact summary otherwise.
            ..._detailSections(),
            const SizedBox(height: 16),
            const Text(
              'Show this reference at the airport. Keep an eye on your email for '
              'check-in and any schedule changes.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: AppColors.inkMuted),
            ),
            // Offer a cab to the airport for still-upcoming trips.
            if (booking.isUpcoming) ...[
              const SizedBox(height: 16),
              AirportRideCard(
                airportCode: booking.origin,
                airportCity: booking.originCity,
                departure: booking.departingAt,
              ),
            ],
            if (booking.isCancelled && booking.refundAmount != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'This flight was cancelled. Refunded '
                  '${(booking.refundCurrency ?? '').toUpperCase()} ${booking.refundAmount}.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Colors.red.shade700),
                ),
              ),
            ],
            if (_canCancel) ...[
              const SizedBox(height: 24),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.red.shade700,
                  side: BorderSide(color: Colors.red.shade300),
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: _cancelling ? null : _cancel,
                child: _cancelling
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.red))
                    : const Text('Cancel flight',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String get _statusLabel {
    if (booking.isCancelled) return 'Cancelled';
    if (booking.isPast) return 'Flown';
    return 'Confirmed';
  }

  String get _passengerName {
    final n = (booking.passengerName ?? '').trim();
    return n.isEmpty ? '—' : n;
  }

  String get _cabinLabel {
    final c = (booking.cabin ?? '').trim();
    if (c.isEmpty) return 'Economy';
    return c[0].toUpperCase() + c.substring(1).toLowerCase();
  }

  /// "Kingston (KIN)" — city with the code, or whichever we have.
  static String _place(String? city, String? code) {
    final c = (city ?? '').trim();
    final k = (code ?? '').trim();
    if (c.isNotEmpty && k.isNotEmpty) return '$c ($k)';
    return c.isNotEmpty ? c : (k.isEmpty ? '—' : k);
  }

  // ── Booking details sections ────────────────────────────────────────────

  /// The rich manifest when the full order was captured; otherwise a compact
  /// summary from the flat columns (older bookings).
  List<Widget> _detailSections() {
    final d = booking.details;
    if (d == null || (d.slices.isEmpty && d.passengers.isEmpty)) {
      return _compactSections();
    }
    final cur = (d.currency ?? booking.totalCurrency ?? '').toUpperCase();
    final total = booking.displayAmount ?? d.totalAmount;
    return [
      for (var i = 0; i < d.slices.length; i++) ...[
        _Section(
          title: d.slices.length > 1
              ? (i == 0 ? 'Outbound flight' : 'Return flight')
              : 'Flight details',
          rows: _sliceRows(d.slices[i]),
        ),
        const SizedBox(height: 14),
      ],
      _Section(
        title: d.passengers.length == 1
            ? 'Passenger'
            : 'Passengers (${d.passengers.length})',
        rows: _passengerRows(d),
      ),
      const SizedBox(height: 14),
      _Section(title: 'Price summary', rows: [
        if (d.baseAmount != null)
          _Row(label: 'Fare', value: '$cur ${d.baseAmount}'),
        if (d.taxAmount != null)
          _Row(label: 'Taxes & fees', value: '$cur ${d.taxAmount}'),
        if (total != null) _Row(label: 'Total', value: '$cur $total'),
        if (booking.isCancelled && booking.refundAmount != null)
          _Row(
              label: 'Refunded',
              value:
                  '${(booking.refundCurrency ?? '').toUpperCase()} ${booking.refundAmount}'),
        _Row(label: 'Status', value: _statusLabel),
      ]),
    ];
  }

  List<Widget> _sliceRows(BookingSlice s) {
    final segs = s.segments;
    final first = segs.isNotEmpty ? segs.first : null;
    final last = segs.isNotEmpty ? segs.last : null;
    final flights = segs
        .map((x) => x.flightNumber)
        .where((x) => (x ?? '').trim().isNotEmpty)
        .join(', ');
    final carrier = first?.carrier ?? booking.carrier;
    final bags = first?.baggages ?? const <BookingBaggage>[];
    return [
      if (flights.isNotEmpty)
        _Row(
            label: 'Flight',
            value: carrier == null || carrier.isEmpty
                ? flights
                : '$flights · $carrier'),
      if ((s.fareBrand ?? '').trim().isNotEmpty)
        _Row(label: 'Fare', value: s.fareBrand!),
      _Row(label: 'From', value: _place(s.originCity, s.origin)),
      if (first?.departingAt != null)
        _Row(
            label: 'Departs',
            value:
                '${_dateLong(first!.departingAt!)} · ${_hhmm(first.departingAt!)}'),
      _Row(label: 'To', value: _place(s.destinationCity, s.destination)),
      if (last?.arrivingAt != null)
        _Row(
            label: 'Arrives',
            value:
                '${_dateLong(last!.arrivingAt!)} · ${_hhmm(last.arrivingAt!)}'),
      if ((s.duration ?? '').isNotEmpty)
        _Row(label: 'Travel time', value: _dur(s.duration)),
      if (segs.length > 1)
        _Row(
            label: 'Stops',
            value: '${segs.length - 1} stop${segs.length - 1 == 1 ? '' : 's'}'),
      if ((first?.aircraft ?? '').trim().isNotEmpty)
        _Row(label: 'Aircraft', value: first!.aircraft!),
      if (bags.isNotEmpty) _Row(label: 'Baggage', value: _bagLabel(bags)),
    ];
  }

  List<Widget> _passengerRows(FlightBookingDetails d) {
    final rows = <Widget>[];
    for (var i = 0; i < d.passengers.length; i++) {
      final p = d.passengers[i];
      if (i > 0) rows.add(const Divider(height: 20));
      rows.add(_Row(
          label: 'Name',
          value: p.fullName.isEmpty ? 'Passenger ${i + 1}' : p.fullName));
      if ((p.bornOn ?? '').trim().isNotEmpty) {
        rows.add(_Row(label: 'Date of birth', value: _dob(p.bornOn!)));
      }
      final seatParts = <String>[];
      for (final s in d.slices) {
        for (final seg in s.segments) {
          final des = d.seatFor(p.id, seg.id);
          if (des != null && des.trim().isNotEmpty) {
            seatParts.add('${seg.origin ?? ''}→${seg.destination ?? ''} $des');
          }
        }
      }
      if (seatParts.isNotEmpty) {
        rows.add(_Row(label: 'Seat', value: seatParts.join(' · ')));
      }
    }
    return rows;
  }

  /// "1× Checked bag · Carry-on: none" from the segment's allowance.
  static String _bagLabel(List<BookingBaggage> bags) => bags
      .map((b) => b.quantity > 0 ? '${b.quantity}× ${b.label}' : '${b.label}: none')
      .join(' · ');

  /// Compact fallback for bookings saved before the full manifest was stored.
  List<Widget> _compactSections() => [
        _Section(title: 'Passenger', rows: [
          _Row(label: 'Name', value: _passengerName),
          _Row(label: 'Cabin', value: _cabinLabel),
          if ((booking.seat ?? '').trim().isNotEmpty)
            _Row(label: 'Seat', value: booking.seat!.trim().toUpperCase()),
        ]),
        const SizedBox(height: 14),
        _Section(title: 'Flight details', rows: [
          _Row(label: 'Airline', value: booking.carrier ?? '—'),
          if ((booking.flightNumber ?? '').isNotEmpty)
            _Row(label: 'Flight', value: booking.flightNumber!),
          _Row(label: 'From', value: _place(booking.originCity, booking.origin)),
          _Row(
              label: 'To',
              value: _place(booking.destinationCity, booking.destination)),
          _Row(
              label: 'Departs',
              value: booking.departingAt == null
                  ? '—'
                  : '${_dateLong(booking.departingAt!)} · ${_hhmm(booking.departingAt!)}'),
          if (booking.arrivingAt != null)
            _Row(label: 'Arrives', value: _hhmm(booking.arrivingAt!)),
        ]),
        const SizedBox(height: 14),
        _Section(title: 'Payment summary', rows: [
          _Row(
              label: 'Amount paid',
              value: booking.displayAmount == null
                  ? '—'
                  : '${(booking.totalCurrency ?? '').toUpperCase()} ${booking.displayAmount}'),
          if (booking.isCancelled && booking.refundAmount != null)
            _Row(
                label: 'Refunded',
                value:
                    '${(booking.refundCurrency ?? '').toUpperCase()} ${booking.refundAmount}'),
          _Row(label: 'Status', value: _statusLabel),
        ]),
      ];

  /// ISO 8601 duration `PT1H48M` → `1h 48m`.
  static String _dur(String? iso) {
    if (iso == null) return '';
    final m = RegExp(r'PT(?:(\d+)H)?(?:(\d+)M)?').firstMatch(iso);
    if (m == null) return '';
    final h = m.group(1);
    final min = m.group(2);
    return [if (h != null) '${h}h', if (min != null) '${min}m'].join(' ');
  }

  /// "1990-01-02" → "2 Jan 1990".
  static String _dob(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return iso;
    const months = [
      'Jan','Feb','Mar','Apr','May','Jun',
      'Jul','Aug','Sep','Oct','Nov','Dec'
    ];
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }

  static String _hhmm(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  static String _dateLong(DateTime d) {
    const months = [
      'January','February','March','April','May','June',
      'July','August','September','October','November','December'
    ];
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }
}

class _End extends StatelessWidget {
  const _End({required this.code, required this.sub, required this.alignEnd});
  final String code;
  final String sub;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment:
          alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(code,
            style: const TextStyle(
                fontSize: 30, fontWeight: FontWeight.w900, color: AppColors.ink)),
        if (sub.isNotEmpty)
          Text(sub,
              style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.inkMuted)),
      ],
    );
  }
}

/// A titled white card holding a set of label/value [_Row]s — one booking-
/// detail group (Passenger, Flight details, Payment summary).
class _Section extends StatelessWidget {
  const _Section({required this.title, required this.rows});
  final String title;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 12,
              offset: const Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink)),
          const SizedBox(height: 6),
          ...rows,
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(label,
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: AppColors.inkMuted)),
          ),
          Expanded(
            child: Text(value,
                textAlign: TextAlign.right,
                style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink)),
          ),
        ],
      ),
    );
  }
}

/// A dashed line across the ticket, the perforation between stub and body.
class _Perforation extends StatelessWidget {
  const _Perforation();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 1,
      child: LayoutBuilder(
        builder: (context, c) {
          const dash = 6.0;
          final count = (c.maxWidth / (dash * 2)).floor();
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(
              count,
              (_) => Container(
                  width: dash, height: 1, color: AppColors.lineOnCanvas),
            ),
          );
        },
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.booking});
  final FlightBooking booking;

  @override
  Widget build(BuildContext context) {
    final bool cancelled = booking.isCancelled;
    final String label = cancelled
        ? 'Cancelled'
        : booking.isPast
            ? 'Flown'
            : 'Confirmed';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(label,
          style: const TextStyle(
              color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
    );
  }
}
