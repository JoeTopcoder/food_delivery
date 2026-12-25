import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../services/payment/payment_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/date_picker_sheet.dart';
import '../../core/widgets/primary_button.dart';
import '../../data/cars_service.dart';
import '../../data/stays_service.dart' show StaySuggestion;
import '../stays/stays_flow.dart' show showDestinationSheet;

/// Duffel Cars flow, embedded in the flight app:
///   [CarSearchCard] → [CarResultsScreen] → [CarCheckoutScreen] → confirmation.

String _money(String? amount, String? currency) {
  if (amount == null) return '';
  final n = double.tryParse(amount) ?? 0;
  final c = (currency ?? '').toUpperCase();
  return c.isEmpty ? Fmt.grouped(n) : '$c ${Fmt.grouped(n)}';
}

// ── Search card ─────────────────────────────────────────────────────────────

class CarSearchCard extends StatefulWidget {
  const CarSearchCard({super.key});
  @override
  State<CarSearchCard> createState() => _CarSearchCardState();
}

class _CarSearchCardState extends State<CarSearchCard> {
  StaySuggestion? _location;
  late DateTime _pickup = _roundHour(DateTime.now().add(const Duration(days: 1)));
  late DateTime _dropoff = _roundHour(DateTime.now().add(const Duration(days: 3)));
  int _driverAge = 30;

  static DateTime _roundHour(DateTime d) => DateTime(d.year, d.month, d.day, 10, 0);
  DateTime get _today => DateUtils.dateOnly(DateTime.now());

  Future<void> _pickLocation() async {
    final picked = await showDestinationSheet(context);
    if (picked != null && mounted) setState(() => _location = picked);
  }

  Future<void> _pickDateTime({required bool pickup}) async {
    final current = pickup ? _pickup : _dropoff;
    final first = pickup ? _today : DateUtils.dateOnly(_pickup);
    final date = await showDatePickerSheet(
      context,
      title: pickup ? 'Pick-up date' : 'Drop-off date',
      initialDate: current.isBefore(first) ? first : DateUtils.dateOnly(current),
      firstDate: first,
      lastDate: _today.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current.hour, minute: current.minute),
    );
    final chosen = DateTime(date.year, date.month, date.day, time?.hour ?? 10, time?.minute ?? 0);
    setState(() {
      if (pickup) {
        _pickup = chosen;
        if (!_dropoff.isAfter(_pickup)) _dropoff = _pickup.add(const Duration(days: 1));
      } else {
        _dropoff = chosen;
      }
    });
  }

  void _search() {
    if (_location == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Choose where to pick up the car.'),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 2),
      ));
      return;
    }
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => CarResultsScreen(
        location: _location!,
        pickup: _pickup,
        dropoff: _dropoff,
        driverAge: _driverAge,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 22, offset: const Offset(0, 10))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Field(
          icon: Icons.location_on_rounded,
          label: 'Pick-up & drop-off',
          value: _location?.name ?? 'Search city or airport',
          sub: _location?.subtitle,
          placeholder: _location == null,
          onTap: _pickLocation,
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: _Field(
            icon: Icons.event_rounded,
            label: 'Pick-up',
            value: '${Fmt.dayMonth(_pickup)}, ${_hhmm(_pickup)}',
            onTap: () => _pickDateTime(pickup: true),
          )),
          const SizedBox(width: 10),
          Expanded(child: _Field(
            icon: Icons.event_available_rounded,
            label: 'Drop-off',
            value: '${Fmt.dayMonth(_dropoff)}, ${_hhmm(_dropoff)}',
            onTap: () => _pickDateTime(pickup: false),
          )),
        ]),
        const SizedBox(height: 10),
        _Stepper(
          icon: Icons.person_rounded,
          label: 'Driver age',
          value: _driverAge,
          min: 18, max: 90,
          onChanged: (v) => setState(() => _driverAge = v),
        ),
        const SizedBox(height: 16),
        PrimaryButton(label: 'Search cars', icon: Icons.directions_car_rounded, expand: true, onTap: _search),
      ]),
    );
  }

  static String _hhmm(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

class _Field extends StatelessWidget {
  const _Field({required this.icon, required this.label, required this.value, this.sub, this.placeholder = false, required this.onTap});
  final IconData icon;
  final String label;
  final String value;
  final String? sub;
  final bool placeholder;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(14), border: AppColors.innerBorder),
          child: Row(children: [
            Icon(icon, size: 20, color: AppColors.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.inkFaint, letterSpacing: 0.3)),
                Text(value, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: placeholder ? AppColors.inkFaint : AppColors.ink)),
                if (sub != null) Text(sub!, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.inkMuted)),
              ]),
            ),
          ]),
        ),
      );
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.icon, required this.label, required this.value, required this.min, required this.max, required this.onChanged});
  final IconData icon;
  final String label;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(14), border: AppColors.innerBorder),
        child: Row(children: [
          Icon(icon, size: 18, color: AppColors.primary),
          const SizedBox(width: 8),
          Expanded(child: Text('$label: $value',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.ink))),
          _Round(icon: Icons.remove_rounded, on: value > min, onTap: () => onChanged(value - 1)),
          const SizedBox(width: 6),
          _Round(icon: Icons.add_rounded, on: value < max, onTap: () => onChanged(value + 1)),
        ]),
      );
}

class _Round extends StatelessWidget {
  const _Round({required this.icon, required this.on, required this.onTap});
  final IconData icon;
  final bool on;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: on ? onTap : null,
        child: Container(
          width: 28, height: 28,
          decoration: BoxDecoration(
            color: on ? AppColors.primary.withValues(alpha: 0.12) : const Color(0xFFEDEFF3),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 16, color: on ? AppColors.primary : AppColors.inkFaint),
        ),
      );
}

// ── Results (rates) ─────────────────────────────────────────────────────────

class CarResultsScreen extends StatefulWidget {
  const CarResultsScreen({super.key, required this.location, required this.pickup, required this.dropoff, required this.driverAge});
  final StaySuggestion location;
  final DateTime pickup;
  final DateTime dropoff;
  final int driverAge;

  @override
  State<CarResultsScreen> createState() => _CarResultsScreenState();
}

class _CarResultsScreenState extends State<CarResultsScreen> {
  final CarsService _cars = CarsService();
  late Future<List<CarRate>> _future;

  @override
  void initState() {
    super.initState();
    _future = _cars.search(
      latitude: widget.location.latitude!,
      longitude: widget.location.longitude!,
      pickup: widget.pickup,
      dropoff: widget.dropoff,
      driverAge: widget.driverAge,
    );
  }

  @override
  Widget build(BuildContext context) {
    final days = widget.dropoff.difference(widget.pickup).inDays.clamp(1, 60);
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.location.name, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          Text('${Fmt.dayMonth(widget.pickup)} – ${Fmt.dayMonth(widget.dropoff)} · $days day${days == 1 ? '' : 's'}',
              style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 12, color: Colors.white70)),
        ]),
      ),
      body: FutureBuilder<List<CarRate>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return _ErrorState(message: snap.error.toString().replaceFirst('Exception: ', ''));
          }
          final rates = snap.data ?? const [];
          if (rates.isEmpty) {
            return const _ErrorState(message: 'No cars available for these dates. Try different dates or a nearby location.');
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
            itemCount: rates.length,
            itemBuilder: (_, i) => Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: _CarCard(
                rate: rates[i],
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => CarCheckoutScreen(rate: rates[i], pickup: widget.pickup, dropoff: widget.dropoff),
                )),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _CarCard extends StatelessWidget {
  const _CarCard({required this.rate, required this.onTap});
  final CarRate rate;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final v = rate.vehicle;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 12, offset: const Offset(0, 4))],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (v?.imageUrl != null)
            Container(
              height: 140,
              color: AppColors.surfaceAlt,
              width: double.infinity,
              child: Image.network(v!.imageUrl!, fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const Center(child: Icon(Icons.directions_car_rounded, size: 48, color: AppColors.inkFaint))),
            )
          else
            Container(height: 100, width: double.infinity, color: AppColors.surfaceAlt,
                child: const Center(child: Icon(Icons.directions_car_rounded, size: 44, color: AppColors.inkFaint))),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(v?.name ?? 'Vehicle', maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.ink)),
              if (v?.category != null)
                Text(v!.category!, style: const TextStyle(fontSize: 12, color: AppColors.inkMuted)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 6, children: [
                if (v?.passengerCapacity != null) _spec(Icons.person_rounded, '${v!.passengerCapacity} seats'),
                if (v?.bagCapacity != null) _spec(Icons.luggage_rounded, '${v!.bagCapacity} bags'),
                if (v?.transmission != null) _spec(Icons.settings_rounded, v!.transmission!),
                if (v?.airConditioning == true) _spec(Icons.ac_unit_rounded, 'A/C'),
              ]),
              const SizedBox(height: 8),
              Row(children: [
                Icon(Icons.payments_rounded, size: 14, color: rate.isPrepaid ? AppColors.primary : AppColors.inkMuted),
                const SizedBox(width: 4),
                Text(carPaymentLabel(rate.paymentType),
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.inkMuted)),
                if (rate.supplierName != null) ...[
                  const Spacer(),
                  Text(rate.supplierName!, style: const TextStyle(fontSize: 11, color: AppColors.inkFaint)),
                ],
              ]),
              const SizedBox(height: 12),
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(child: Text(_money(rate.displayAmount, rate.currency),
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.primary))),
                PrimaryButton(label: 'Select', onTap: onTap, height: 44),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _spec(IconData i, String t) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(8)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(i, size: 13, color: AppColors.inkMuted),
          const SizedBox(width: 4),
          Text(t, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.inkMuted)),
        ]),
      );
}

// ── Checkout (quote → pay/book) ─────────────────────────────────────────────

class CarCheckoutScreen extends StatefulWidget {
  const CarCheckoutScreen({super.key, required this.rate, required this.pickup, required this.dropoff});
  final CarRate rate;
  final DateTime pickup;
  final DateTime dropoff;

  @override
  State<CarCheckoutScreen> createState() => _CarCheckoutScreenState();
}

class _CarCheckoutScreenState extends State<CarCheckoutScreen> {
  final _formKey = GlobalKey<FormState>();
  final CarsService _cars = CarsService();
  late final PaymentService _payments = PaymentService(supabaseClient: Supabase.instance.client);

  final _givenCtrl = TextEditingController();
  final _familyCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  DateTime? _dob;

  CarQuote? _quote;
  bool _loadingQuote = true;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final user = Supabase.instance.client.auth.currentUser;
    if (user?.email != null) _emailCtrl.text = user!.email!;
    _loadQuote();
  }

  @override
  void dispose() {
    _givenCtrl.dispose();
    _familyCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadQuote() async {
    try {
      final q = await _cars.quote(widget.rate.id);
      if (mounted) setState(() { _quote = q; _loadingQuote = false; });
    } catch (e) {
      if (mounted) setState(() { _loadingQuote = false; _error = e.toString().replaceFirst('Exception: ', ''); });
    }
  }

  double get _cardAmount =>
      double.tryParse(_quote?.sellAmount ?? widget.rate.sellAmount ?? widget.rate.totalAmount ?? '0') ?? 0;
  String get _currency => (_quote?.currency ?? widget.rate.currency ?? 'USD');
  bool get _prepaid => (_quote?.isPrepaid ?? widget.rate.isPrepaid);

  Future<void> _submit() async {
    setState(() => _error = null);
    if (!_formKey.currentState!.validate()) return;
    if (_dob == null) { setState(() => _error = 'Please set the driver\'s date of birth.'); return; }
    final quote = _quote;
    if (quote == null) { setState(() => _error = 'The quote expired. Go back and reselect.'); return; }
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) { setState(() => _error = 'Please sign in to book a car.'); return; }

    setState(() => _submitting = true);
    try {
      final leadName = '${_givenCtrl.text.trim()} ${_familyCtrl.text.trim()}'.trim();

      // Prepaid rates are charged now; guarantee/postpaid are paid at the counter.
      String? paymentIntentId;
      if (_prepaid && quote.liveMode) {
        paymentIntentId = await _payments.presentFlightStripeSheet(
          amount: _cardAmount,
          currency: _currency,
          customerEmail: _emailCtrl.text.trim(),
          customerName: leadName,
        );
        if (paymentIntentId == null) { setState(() => _submitting = false); return; }
      }

      final booking = await _cars.book(
        quoteId: quote.id,
        givenName: _givenCtrl.text.trim(),
        familyName: _familyCtrl.text.trim(),
        email: _emailCtrl.text.trim(),
        phoneNumber: _e164(_phoneCtrl.text),
        dateOfBirth: _ymd(_dob!),
      );

      try {
        await _cars.saveBooking(
          booking,
          driverName: leadName.isEmpty ? null : leadName,
          amountPaid: (_prepaid && quote.liveMode) ? _cardAmount : null,
          stripePaymentIntentId: paymentIntentId,
        );
      } catch (_) {/* booking already made */}

      if (!mounted) return;
      Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
        builder: (_) => _CarConfirmedScreen(
          booking: booking,
          paidAmount: (_prepaid && quote.liveMode) ? _cardAmount : null,
          paidCurrency: _currency,
        ),
      ));
    } catch (e) {
      if (!mounted) return;
      setState(() { _submitting = false; _error = e.toString().replaceFirst('Exception: ', ''); });
    }
  }

  Future<void> _pickDob() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dob ?? DateTime(now.year - 30),
      firstDate: DateTime(now.year - 100),
      lastDate: now,
    );
    if (picked != null) setState(() => _dob = picked);
  }

  static String _e164(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    return digits.isEmpty ? '' : '+$digits';
  }

  static String _ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final v = _quote?.vehicle ?? widget.rate.vehicle;
    final payAtCounter = !_prepaid;
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: const Text('Driver details', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(16)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(v?.name ?? 'Vehicle', style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text('${Fmt.dayMonth(widget.pickup)} ${_hhmm(widget.pickup)} → ${Fmt.dayMonth(widget.dropoff)} ${_hhmm(widget.dropoff)}',
                      style: const TextStyle(color: Colors.white70, fontSize: 13)),
                  const SizedBox(height: 10),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Text(payAtCounter ? 'Pay at counter' : 'Total', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                    _loadingQuote
                        ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : Text(_money(_cardAmount.toStringAsFixed(2), _currency),
                            style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
                  ]),
                ]),
              ),
              const SizedBox(height: 18),
              const Text('Main driver', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.ink)),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: TextFormField(controller: _givenCtrl, decoration: _dec('First name'),
                    validator: (x) => (x == null || x.trim().isEmpty) ? 'Required' : null)),
                const SizedBox(width: 10),
                Expanded(child: TextFormField(controller: _familyCtrl, decoration: _dec('Last name'),
                    validator: (x) => (x == null || x.trim().isEmpty) ? 'Required' : null)),
              ]),
              const SizedBox(height: 10),
              TextFormField(controller: _emailCtrl, keyboardType: TextInputType.emailAddress, decoration: _dec('Email'),
                  validator: (x) => (x == null || !x.contains('@')) ? 'Enter a valid email' : null),
              const SizedBox(height: 10),
              TextFormField(controller: _phoneCtrl, keyboardType: TextInputType.phone, decoration: _dec('Phone (e.g. +18761234567)'),
                  validator: (x) => (x == null || x.trim().length < 7) ? 'Enter a phone number' : null),
              const SizedBox(height: 10),
              InkWell(
                onTap: _pickDob,
                child: InputDecorator(
                  decoration: _dec('Date of birth'),
                  child: Text(_dob == null ? 'Tap to select' : _ymd(_dob!),
                      style: TextStyle(color: _dob == null ? AppColors.inkFaint : AppColors.ink)),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Colors.red.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(10)),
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
                onPressed: (_submitting || _loadingQuote || _quote == null) ? null : _submit,
                child: _submitting
                    ? const SizedBox(height: 22, width: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text(
                        payAtCounter
                            ? 'Reserve car'
                            : 'Pay ${_money(_cardAmount.toStringAsFixed(2), _currency)} & Book',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(height: 10),
              Text(
                payAtCounter
                    ? 'No charge now — you pay at the rental counter on pick-up.'
                    : 'Your card is charged now, then the rental is confirmed with the supplier.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: AppColors.inkMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _hhmm(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  static InputDecoration _dec(String label) => InputDecoration(
        labelText: label,
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      );
}

// ── Confirmation ────────────────────────────────────────────────────────────

class _CarConfirmedScreen extends StatelessWidget {
  const _CarConfirmedScreen({required this.booking, this.paidAmount, this.paidCurrency});
  final CarBooking booking;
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
            const Text('Car booked', textAlign: TextAlign.center,
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.ink)),
            const SizedBox(height: 6),
            Text(booking.vehicle?.name ?? 'Your rental car is booked.',
                textAlign: TextAlign.center, style: const TextStyle(color: AppColors.inkMuted)),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10)],
              ),
              child: Column(children: [
                const Text('Booking reference', style: TextStyle(fontSize: 12, color: AppColors.inkMuted)),
                const SizedBox(height: 4),
                Text(booking.reference ?? booking.id,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.primary, letterSpacing: 1.5)),
                const SizedBox(height: 12),
                if (booking.pickupLocation?.name != null) _row('Pick-up', booking.pickupLocation!.name!),
                if (booking.pickupDate != null) _row('Date', '${booking.pickupDate} ${booking.pickupTime ?? ''}'),
                if (booking.driverName != null) _row('Driver', booking.driverName!),
                if (paidAmount != null)
                  _row('Paid', _money(paidAmount!.toStringAsFixed(2), paidCurrency))
                else
                  _row('Payment', carPaymentLabel(booking.paymentType)),
              ]),
            ),
            if (booking.pickupLocation?.phoneNumber != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(12)),
                child: Row(children: [
                  const Icon(Icons.call_rounded, size: 18, color: AppColors.primary),
                  const SizedBox(width: 10),
                  Expanded(child: Text('Pick-up desk: ${booking.pickupLocation!.phoneNumber}',
                      style: const TextStyle(fontSize: 13, color: AppColors.inkMuted))),
                ]),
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
          ],
        ),
      ),
    );
  }

  Widget _row(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(k, style: const TextStyle(fontSize: 13, color: AppColors.inkMuted)),
          Flexible(child: Text(v, textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.ink))),
        ]),
      );
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message});
  final String message;
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.directions_car_rounded, size: 48, color: AppColors.inkFaint),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: AppColors.inkMuted, height: 1.4)),
          ]),
        ),
      );
}
