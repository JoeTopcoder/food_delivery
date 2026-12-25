import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../services/payment/payment_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/airport_ride_card.dart';
import '../../data/duffel_service.dart';
import '../../data/flight_bookings_service.dart';
import 'seat_picker_screen.dart';

/// Real flight booking: collect passenger details, charge the customer's card
/// via Stripe (in the offer's own currency), then create the Duffel order and
/// show the booking reference.
///
/// Duffel requires you to charge the customer BEFORE creating the order, then
/// book with a `balance` payment — which is exactly this flow.
class FlightBookingScreen extends StatefulWidget {
  const FlightBookingScreen({
    super.key,
    required this.offer,
    required this.passengerRefs,
    this.cabin,
  });

  /// The offer the customer chose (from the results list).
  final DuffelOffer offer;

  /// The passenger ids Duffel assigned at search time — one form per ref.
  final List<DuffelPassengerRef> passengerRefs;

  /// The cabin class searched, stored on the booking for the boarding pass.
  final String? cabin;

  @override
  State<FlightBookingScreen> createState() => _FlightBookingScreenState();
}

class _FlightBookingScreenState extends State<FlightBookingScreen> {
  final _formKey = GlobalKey<FormState>();
  final DuffelService _duffel = DuffelService();
  late final PaymentService _payments =
      PaymentService(supabaseClient: Supabase.instance.client);

  late final List<_PassengerForm> _forms;
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();

  DuffelOffer _offer = const DuffelOffer(id: '', totalAmount: '0', totalCurrency: '');
  bool _loadingOffer = true;
  bool _submitting = false;
  String? _error;

  /// The chosen seat add-on, if any (null = seat at check-in).
  SeatChoice? _seat;

  /// Whether the chosen seat counts toward either total — it has a real service
  /// id and is priced in the fare's currency (Duffel validates the balance
  /// payment against fare + services, which must share one currency).
  bool get _seatCounts =>
      _seat != null &&
      _seat!.service.id.isNotEmpty &&
      _seat!.currency == _offer.totalCurrency.toUpperCase();

  /// The seat's real Duffel net price — part of the amount paid to Duffel.
  double get _seatNet => _seatCounts ? _seat!.amount : 0;

  /// The seat's customer-facing price (markup applied) — part of the card charge.
  double get _seatSell => _seatCounts ? _seat!.sellAmount : 0;

  /// Chosen baggage quantities, keyed by the bag service id.
  final Map<String, int> _bagQty = {};

  bool _bagCounts(DuffelBaggageService b) =>
      (b.totalCurrency ?? '').toUpperCase() == _offer.totalCurrency.toUpperCase();

  /// Baggage total at the real Duffel net price (paid to Duffel).
  double get _bagsNet {
    double sum = 0;
    for (final b in _offer.baggageServices) {
      final qty = _bagQty[b.id] ?? 0;
      if (qty > 0 && _bagCounts(b)) sum += b.amountValue * qty;
    }
    return sum;
  }

  /// Baggage total at the customer-facing price (charged to the card).
  double get _bagsSell {
    double sum = 0;
    for (final b in _offer.baggageServices) {
      final qty = _bagQty[b.id] ?? 0;
      if (qty > 0 && _bagCounts(b)) sum += b.sellValue * qty;
    }
    return sum;
  }

  /// Real Duffel net fare.
  double get _baseNet => _offer.totalAmountValue;

  /// Customer-facing fare (markup applied).
  double get _baseSell => _offer.sellAmountValue;

  /// What is paid to Duffel (balance payment): net fare + net services.
  double get _netAmount => _baseNet + _seatNet + _bagsNet;

  /// What the customer's card is charged and what the UI shows: marked-up fare
  /// + marked-up services. The margin (card − net) is HotBite's.
  double get _cardAmount => _baseSell + _seatSell + _bagsSell;

  @override
  void initState() {
    super.initState();
    _offer = widget.offer;
    _forms = widget.passengerRefs
        .map((p) => _PassengerForm(ref: p))
        .toList(growable: false);
    // Prefill contact from the signed-in user.
    final user = Supabase.instance.client.auth.currentUser;
    if (user?.email != null) _emailCtrl.text = user!.email!;
    _refreshOffer();
  }

  @override
  void dispose() {
    for (final f in _forms) {
      f.dispose();
    }
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _refreshOffer() async {
    try {
      final fresh = await _duffel.getOffer(widget.offer.id);
      if (!mounted) return;
      setState(() {
        _offer = fresh;
        _loadingOffer = false;
      });
    } catch (_) {
      // Keep the offer we were handed; its price may be slightly stale but the
      // create-order call validates the amount server-side.
      if (mounted) setState(() => _loadingOffer = false);
    }
  }

  Future<void> _submit() async {
    setState(() => _error = null);
    if (!_formKey.currentState!.validate()) return;
    for (final f in _forms) {
      if (f.bornOn == null) {
        setState(() => _error = 'Please set each passenger\'s date of birth.');
        return;
      }
    }

    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      setState(() => _error = 'Please sign in to book a flight.');
      return;
    }

    setState(() => _submitting = true);
    try {
      final currency = _offer.totalCurrency;
      // The order's balance payment to Duffel must equal the real net fare +
      // net services — NEVER the marked-up card amount, or Duffel rejects it.
      final amount = _netAmount.toStringAsFixed(2);
      // Add-ons: the seat (if chosen) plus any baggage with quantity > 0.
      final bool hasSeat = _seat != null && _seat!.service.id.isNotEmpty;
      final services = <Map<String, dynamic>>[
        if (hasSeat) {'id': _seat!.service.id, 'quantity': 1},
        for (final b in _offer.baggageServices)
          if ((_bagQty[b.id] ?? 0) > 0)
            {'id': b.id, 'quantity': _bagQty[b.id]},
      ];

      // 1) Charge the customer's card first — but ONLY for live offers. Test
      // offers (live_mode == false) are fake tickets booked against Duffel's
      // test balance, so charging a real card would be wrong. Skip payment and
      // book straight through while in test mode.
      // Captured so we can refund this exact charge if the trip is cancelled.
      String? paymentIntentId;
      if (_offer.liveMode) {
        final leadName =
            '${_forms.first.givenCtrl.text.trim()} ${_forms.first.familyCtrl.text.trim()}'.trim();
        paymentIntentId = await _payments.presentFlightStripeSheet(
          amount: _cardAmount,
          currency: currency,
          customerEmail: _emailCtrl.text.trim(),
          customerName: leadName,
        );
        if (paymentIntentId == null) {
          // User cancelled the payment sheet.
          setState(() => _submitting = false);
          return;
        }
      }

      // 2) Create the Duffel order (books against the Duffel balance).
      final passengers = _forms
          .map((f) => f.toDuffelPassenger(
                email: _emailCtrl.text.trim(),
                phone: _phoneCtrl.text.trim(),
              ))
          .toList();
      final order = await _duffel.createOrder(
        offerId: _offer.id,
        passengers: passengers,
        amount: amount,
        currency: currency,
        services: services,
      );

      // Persist the booking so it shows up in the Trips tab. Never let a
      // save hiccup hide a successful booking from the customer.
      try {
        final lead = _forms.isNotEmpty ? _forms.first : null;
        final leadName = lead == null
            ? null
            : '${lead.givenCtrl.text.trim()} ${lead.familyCtrl.text.trim()}'.trim();
        await FlightBookingsService().saveOrder(
          order,
          passengerName: (leadName == null || leadName.isEmpty) ? null : leadName,
          cabin: widget.cabin,
          // The order echoes the booked seat; fall back to what was chosen.
          seat: order.firstSeatDesignator ??
              (hasSeat ? _seat!.designator : null),
          // What the customer actually paid (fare + add-ons, markup included),
          // kept alongside the Duffel net on the order for our records.
          amountPaid: _offer.liveMode ? _cardAmount : null,
          // The charge to refund against if the trip is later cancelled.
          stripePaymentIntentId: paymentIntentId,
        );
      } catch (_) {/* booking already made; Trips will refresh later */}

      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => _BookingConfirmedScreen(
            order: order,
            paidAmount: _offer.liveMode ? _cardAmount : null,
            paidCurrency: currency,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: const Text('Passenger details',
            style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              _OfferSummary(offer: _offer, loading: _loadingOffer),
              const SizedBox(height: 16),
              for (var i = 0; i < _forms.length; i++) ...[
                Text('Passenger ${i + 1}',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.ink)),
                const SizedBox(height: 8),
                _PassengerCard(form: _forms[i], onPickDob: () => _pickDob(_forms[i])),
                const SizedBox(height: 16),
              ],
              const Text('Seat',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.ink)),
              const SizedBox(height: 8),
              _SeatRow(seat: _seat, onTap: _openSeatPicker),
              if (_offer.baggageServices.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text('Baggage',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.ink)),
                const SizedBox(height: 8),
                for (final bag in _offer.baggageServices)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _BagRow(
                      bag: bag,
                      qty: _bagQty[bag.id] ?? 0,
                      onChanged: (q) => setState(() {
                        if (q <= 0) {
                          _bagQty.remove(bag.id);
                        } else {
                          _bagQty[bag.id] = q;
                        }
                      }),
                    ),
                  ),
              ],
              const SizedBox(height: 16),
              const Text('Contact',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.ink)),
              const SizedBox(height: 8),
              TextFormField(
                controller: _emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: _dec('Email'),
                validator: (v) => (v == null || !v.contains('@')) ? 'Enter a valid email' : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: _dec('Phone (e.g. +18761234567)'),
                validator: (v) => (v == null || v.trim().length < 7) ? 'Enter a phone number' : null,
              ),
              if (_error != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(_error!, style: TextStyle(color: Colors.red.shade700, fontWeight: FontWeight.w600)),
                ),
              ],
              const SizedBox(height: 20),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: _submitting ? null : _submit,
                child: _submitting
                    ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text(
                        _offer.liveMode
                            ? 'Pay ${_offer.totalCurrency} ${_cardAmount.toStringAsFixed(2)} & Book'
                            : 'Book flight (test — no charge)',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(height: 10),
              Text(
                _offer.liveMode
                    ? 'Your card is charged first, then the booking is confirmed with the airline.'
                    : 'Test mode: this books a sample flight with no real payment or ticket.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: AppColors.ink),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openSeatPicker() async {
    if (_offer.id.isEmpty) return;
    final result = await Navigator.of(context).push<Object?>(
      MaterialPageRoute<Object?>(
        builder: (_) => SeatPickerScreen(
          offerId: _offer.id,
          initial: _seat?.designator,
        ),
      ),
    );
    if (!mounted) return;
    // A real choice, an explicit "no seat", or backing out (null = unchanged).
    if (isNoSeat(result)) {
      setState(() => _seat = null);
    } else if (result is SeatChoice) {
      setState(() => _seat = result);
    }
  }

  Future<void> _pickDob(_PassengerForm f) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: f.bornOn ?? DateTime(now.year - 30),
      firstDate: DateTime(now.year - 100),
      lastDate: now,
    );
    if (picked != null) setState(() => f.bornOn = picked);
  }

  static InputDecoration _dec(String label) => InputDecoration(
        labelText: label,
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      );
}

/// The seat row on the booking form: a tap-target that opens the seat map and
/// then shows the chosen seat and its add-on price.
class _SeatRow extends StatelessWidget {
  const _SeatRow({required this.seat, required this.onTap});

  final SeatChoice? seat;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool has = seat != null && seat!.service.id.isNotEmpty;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.lineOnCanvas),
        ),
        child: Row(
          children: [
            Icon(Icons.event_seat_rounded,
                size: 22, color: has ? AppColors.primary : AppColors.inkFaint),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(has ? 'Seat ${seat!.designator}' : 'Select a seat',
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.ink)),
                  Text(
                    has ? _priceLabel(seat!) : 'Optional — or let the airline assign one',
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.inkMuted),
                  ),
                ],
              ),
            ),
            Text(has ? 'Change' : 'Choose',
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.primary)),
            const Icon(Icons.chevron_right_rounded, color: AppColors.inkFaint),
          ],
        ),
      ),
    );
  }

  static String _priceLabel(SeatChoice s) {
    // Customer-facing price (markup applied), not the Duffel net.
    final v = s.sellAmount;
    if (v == 0) return 'Free seat';
    final cur = s.currency;
    return cur == 'USD' || cur.isEmpty
        ? '+${Fmt.money(v)}'
        : '+$cur ${Fmt.grouped(v)}';
  }
}

/// A baggage add-on row with a quantity stepper.
class _BagRow extends StatelessWidget {
  const _BagRow({required this.bag, required this.qty, required this.onChanged});

  final DuffelBaggageService bag;
  final int qty;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.lineOnCanvas),
      ),
      child: Row(
        children: [
          Icon(Icons.luggage_rounded,
              size: 22, color: qty > 0 ? AppColors.primary : AppColors.inkFaint),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(bag.label,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.ink)),
                Text(_price(),
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.inkMuted)),
              ],
            ),
          ),
          _StepBtn(icon: Icons.remove_rounded, onTap: qty > 0 ? () => onChanged(qty - 1) : null),
          SizedBox(
            width: 28,
            child: Text('$qty',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.ink)),
          ),
          _StepBtn(
              icon: Icons.add_rounded,
              onTap: qty < bag.maximumQuantity ? () => onChanged(qty + 1) : null),
        ],
      ),
    );
  }

  String _price() {
    final cur = (bag.totalCurrency ?? '').toUpperCase();
    // Customer-facing price (markup applied), not the Duffel net.
    final v = bag.sellValue;
    final each = cur == 'USD' || cur.isEmpty ? Fmt.money(v) : '$cur ${Fmt.grouped(v)}';
    return '$each each';
  }
}

class _StepBtn extends StatelessWidget {
  const _StepBtn({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bool on = onTap != null;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: on ? AppColors.primary.withValues(alpha: 0.1) : const Color(0xFFF0F1F5),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Icon(icon, size: 18, color: on ? AppColors.primary : AppColors.inkFaint),
      ),
    );
  }
}

// ── Passenger form state ──────────────────────────────────────────────────────

class _PassengerForm {
  _PassengerForm({required this.ref});
  final DuffelPassengerRef ref;
  final givenCtrl = TextEditingController();
  final familyCtrl = TextEditingController();
  String title = 'mr';
  String gender = 'm';
  DateTime? bornOn;

  void dispose() {
    givenCtrl.dispose();
    familyCtrl.dispose();
  }

  Map<String, dynamic> toDuffelPassenger({required String email, required String phone}) => {
        'id': ref.id,
        'title': title,
        'gender': gender,
        'given_name': givenCtrl.text.trim(),
        'family_name': familyCtrl.text.trim(),
        'born_on': _ymd(bornOn!),
        'email': email,
        'phone_number': _e164(phone),
      };

  /// Duffel requires the phone in E.164 — digits with a leading `+` and the
  /// country code. The form often gets "18768656904" or "876 865 6904"; this
  /// strips spacing and ensures the `+` so Duffel accepts it.
  static String _e164(String raw) {
    final String digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return '';
    return '+$digits';
  }

  static String _ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

class _PassengerCard extends StatelessWidget {
  const _PassengerCard({required this.form, required this.onPickDob});
  final _PassengerForm form;
  final VoidCallback onPickDob;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8)],
      ),
      child: StatefulBuilder(
        builder: (context, setLocal) => Column(
          children: [
            Row(children: [
              Expanded(
                child: TextFormField(
                  controller: form.givenCtrl,
                  decoration: _FlightBookingScreenState._dec('First name'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  controller: form.familyCtrl,
                  decoration: _FlightBookingScreenState._dec('Last name'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
              ),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: form.title,
                  decoration: _FlightBookingScreenState._dec('Title'),
                  items: const [
                    DropdownMenuItem(value: 'mr', child: Text('Mr')),
                    DropdownMenuItem(value: 'mrs', child: Text('Mrs')),
                    DropdownMenuItem(value: 'ms', child: Text('Ms')),
                    DropdownMenuItem(value: 'miss', child: Text('Miss')),
                    DropdownMenuItem(value: 'dr', child: Text('Dr')),
                  ],
                  onChanged: (v) => setLocal(() => form.title = v ?? 'mr'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: form.gender,
                  decoration: _FlightBookingScreenState._dec('Gender'),
                  items: const [
                    DropdownMenuItem(value: 'm', child: Text('Male')),
                    DropdownMenuItem(value: 'f', child: Text('Female')),
                  ],
                  onChanged: (v) => setLocal(() => form.gender = v ?? 'm'),
                ),
              ),
            ]),
            const SizedBox(height: 10),
            InkWell(
              onTap: () {
                onPickDob();
                setLocal(() {});
              },
              child: InputDecorator(
                decoration: _FlightBookingScreenState._dec('Date of birth'),
                child: Text(
                  form.bornOn == null ? 'Tap to select' : _PassengerForm._ymd(form.bornOn!),
                  style: TextStyle(
                    color: form.bornOn == null ? AppColors.ink.withValues(alpha: 0.5) : AppColors.ink,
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

class _OfferSummary extends StatelessWidget {
  const _OfferSummary({required this.offer, required this.loading});
  final DuffelOffer offer;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final slice = offer.slices.isNotEmpty ? offer.slices.first : null;
    final carrier = offer.owner?.name ?? 'Airline';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text(carrier,
                  style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
            ),
            Text('${offer.totalCurrency} ${offer.sellAmountValue.toStringAsFixed(2)}',
                style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
          ]),
          const SizedBox(height: 6),
          if (slice != null)
            Text(
              '${slice.origin?.iataCode ?? ''} → ${slice.destination?.iataCode ?? ''}'
              '${offer.slices.length > 1 ? '  (+${offer.slices.length - 1} more)' : ''}',
              style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600),
            ),
          if (loading)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('Refreshing latest price…',
                  style: TextStyle(color: Colors.white70, fontSize: 11)),
            ),
        ],
      ),
    );
  }
}

// ── Confirmation ──────────────────────────────────────────────────────────────

class _BookingConfirmedScreen extends StatelessWidget {
  const _BookingConfirmedScreen({
    required this.order,
    this.paidAmount,
    this.paidCurrency,
  });
  final DuffelOrder order;

  /// What the customer actually paid (markup included). Null in test mode.
  final double? paidAmount;
  final String? paidCurrency;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 28, 20, 28),
          children: [
            const Icon(Icons.check_circle_rounded, size: 64, color: Colors.green),
            const SizedBox(height: 14),
            const Text('Booking confirmed',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.ink)),
            const SizedBox(height: 6),
            const Text('Your flight is booked with the airline.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.ink)),
            const SizedBox(height: 20),

            // Reference + price header.
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10)],
              ),
              child: Column(children: [
                const Text('Booking reference', style: TextStyle(fontSize: 12, color: AppColors.ink)),
                const SizedBox(height: 4),
                Text(order.bookingReference ?? order.id,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.primary, letterSpacing: 2)),
                if (paidAmount != null) ...[
                  const SizedBox(height: 8),
                  Text('Paid ${paidCurrency ?? ''} ${paidAmount!.toStringAsFixed(2)}',
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.ink)),
                ] else if (order.totalAmount != null) ...[
                  const SizedBox(height: 8),
                  Text('${order.totalCurrency ?? ''} ${order.totalAmount}',
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.ink)),
                ],
              ]),
            ),

            // A ticket per flight in the order.
            for (final slice in order.slices) ...[
              const SizedBox(height: 14),
              _TicketCard(slice: slice, reference: order.bookingReference ?? order.id),
            ],

            // Offer a taxi to the departure airport, timed for the flight.
            if (order.slices.isNotEmpty) ...[
              const SizedBox(height: 14),
              AirportRideCard(
                airportCode: order.slices.first.origin?.iataCode,
                airportCity: order.slices.first.origin?.cityName,
                departure: order.slices.first.segments.isNotEmpty
                    ? order.slices.first.segments.first.departingAt
                    : null,
              ),
            ],

            const SizedBox(height: 24),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
              child: const Text('Done', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
            const SizedBox(height: 8),
            const Text('You can find this ticket any time under My Flights.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: AppColors.inkMuted)),
          ],
        ),
      ),
    );
  }
}

/// A boarding-pass-style ticket for one flight (slice) of the booked order:
/// the route with times, the date, the airline/flight number, and the booking
/// reference along a perforated stub.
class _TicketCard extends StatelessWidget {
  const _TicketCard({required this.slice, required this.reference});
  final DuffelSlice slice;
  final String reference;

  @override
  Widget build(BuildContext context) {
    final segs = slice.segments;
    final dep = segs.isNotEmpty ? segs.first : null;
    final arr = segs.isNotEmpty ? segs.last : null;
    final String from = slice.origin?.iataCode ?? dep?.origin?.iataCode ?? '—';
    final String to = slice.destination?.iataCode ?? arr?.destination?.iataCode ?? '—';
    final carrier = dep?.marketingCarrier?.name ?? 'Airline';
    final flightNo = dep?.flightNumber;
    final stops = slice.stops;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Airline strip.
          Container(
            color: AppColors.primary,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                const Icon(Icons.flight_takeoff_rounded, size: 18, color: Colors.white),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(carrier,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800)),
                ),
                if (flightNo != null)
                  Text(flightNo,
                      style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _end(from, _hhmm(dep?.departingAt), _dateShort(dep?.departingAt), false),
                    Expanded(
                      child: Column(
                        children: [
                          Text(_dur(slice.duration),
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.inkMuted)),
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 3),
                            child: Icon(Icons.flight_rounded, size: 18, color: AppColors.primary),
                          ),
                          Text(stops == 0 ? 'Direct' : '$stops stop${stops == 1 ? '' : 's'}',
                              style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: stops == 0 ? Colors.green.shade700 : AppColors.inkMuted)),
                        ],
                      ),
                    ),
                    _end(to, _hhmm(arr?.arrivingAt), _dateShort(arr?.arrivingAt), true),
                  ],
                ),
              ],
            ),
          ),
          // Perforated stub with the booking reference.
          Container(
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: AppColors.lineOnCanvas)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Booking ref',
                    style: TextStyle(fontSize: 11, color: AppColors.inkMuted)),
                Text(reference,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.primary, letterSpacing: 1)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _end(String code, String time, String date, bool alignEnd) {
    return Column(
      crossAxisAlignment: alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Text(time, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.ink)),
        Text(code, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.primary)),
        if (date.isNotEmpty)
          Text(date, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: AppColors.inkMuted)),
      ],
    );
  }

  static String _hhmm(DateTime? d) =>
      d == null ? '--:--' : '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  static String _dateShort(DateTime? d) {
    if (d == null) return '';
    const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
    return '${d.day} ${months[d.month - 1]}';
  }

  static String _dur(String? iso) {
    if (iso == null) return '';
    final m = RegExp(r'PT(?:(\d+)H)?(?:(\d+)M)?').firstMatch(iso);
    if (m == null) return '';
    final h = m.group(1);
    final min = m.group(2);
    return [if (h != null) '${h}h', if (min != null) '${min}m'].join(' ');
  }
}
