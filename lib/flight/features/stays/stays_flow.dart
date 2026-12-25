import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../services/payment/payment_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/date_picker_sheet.dart';
import '../../core/widgets/primary_button.dart';
import '../../data/stays_service.dart';

/// The whole Duffel Stays flow, embedded in the flight app:
///   [StaySearchCard] → [StayResultsScreen] → [StayDetailScreen]
///   → [StayCheckoutScreen] → confirmation.
///
/// Prices shown are the customer-facing sell amount (markup applied server-side);
/// the Duffel net never reaches the app.

String _money(String? amount, String? currency) {
  if (amount == null) return '';
  final n = double.tryParse(amount) ?? 0;
  final c = (currency ?? '').toUpperCase();
  final grouped = Fmt.grouped(n);
  return c.isEmpty ? grouped : '$c $grouped';
}

int _nights(DateTime a, DateTime b) => b.difference(a).inDays.clamp(1, 60);

String _ymdPretty(String? ymd) {
  if (ymd == null) return '';
  final d = DateTime.tryParse(ymd);
  if (d == null) return ymd;
  const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
  return '${d.day} ${months[d.month - 1]}';
}

/// A reusable destination picker (city/area → coordinates), via Duffel's
/// suggestions. Shared by Stays and Cars, which both search around a point.
Future<StaySuggestion?> showDestinationSheet(BuildContext context) {
  return showModalBottomSheet<StaySuggestion>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _StayDestinationSheet(stays: StaysService()),
  );
}

// ── Search card (shown on Home when the Stays tab is picked) ────────────────

class StaySearchCard extends StatefulWidget {
  const StaySearchCard({super.key});

  @override
  State<StaySearchCard> createState() => _StaySearchCardState();
}

class _StaySearchCardState extends State<StaySearchCard> {
  final StaysService _stays = StaysService();
  StaySuggestion? _destination;
  late DateTime _checkIn = DateUtils.dateOnly(DateTime.now().add(const Duration(days: 1)));
  late DateTime _checkOut = DateUtils.dateOnly(DateTime.now().add(const Duration(days: 3)));
  int _rooms = 1;
  int _adults = 2;

  DateTime get _today => DateUtils.dateOnly(DateTime.now());

  Future<void> _pickDestination() async {
    final picked = await showModalBottomSheet<StaySuggestion>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _StayDestinationSheet(stays: _stays),
    );
    if (picked != null && mounted) setState(() => _destination = picked);
  }

  Future<void> _pickCheckIn() async {
    final d = await showDatePickerSheet(
      context,
      title: 'Check-in',
      initialDate: _checkIn.isBefore(_today) ? _today : _checkIn,
      firstDate: _today,
      lastDate: _today.add(const Duration(days: 365)),
    );
    if (d == null) return;
    setState(() {
      _checkIn = d;
      if (!_checkOut.isAfter(_checkIn)) {
        _checkOut = _checkIn.add(const Duration(days: 2));
      }
    });
  }

  Future<void> _pickCheckOut() async {
    final d = await showDatePickerSheet(
      context,
      title: 'Check-out',
      initialDate: _checkOut,
      firstDate: _checkIn.add(const Duration(days: 1)),
      lastDate: _checkIn.add(const Duration(days: 365)),
      rangeStart: _checkIn,
    );
    if (d != null) setState(() => _checkOut = d);
  }

  void _search() {
    if (_destination == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Choose where you want to stay.'),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 2),
      ));
      return;
    }
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => StayResultsScreen(
        destination: _destination!,
        checkIn: _checkIn,
        checkOut: _checkOut,
        rooms: _rooms,
        adults: _adults,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final nights = _nights(_checkIn, _checkOut);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 22, offset: const Offset(0, 10))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Field(
            icon: Icons.location_on_rounded,
            label: 'Where to',
            value: _destination?.name ?? 'Search city or hotel',
            sub: _destination?.subtitle,
            placeholder: _destination == null,
            onTap: _pickDestination,
          ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: _Field(
              icon: Icons.login_rounded,
              label: 'Check-in',
              value: Fmt.dayMonth(_checkIn),
              onTap: _pickCheckIn,
            )),
            const SizedBox(width: 10),
            Expanded(child: _Field(
              icon: Icons.logout_rounded,
              label: 'Check-out',
              value: Fmt.dayMonth(_checkOut),
              sub: '$nights night${nights == 1 ? '' : 's'}',
              onTap: _pickCheckOut,
            )),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: _Stepper(
              icon: Icons.meeting_room_rounded,
              label: 'Rooms',
              value: _rooms,
              min: 1, max: 5,
              onChanged: (v) => setState(() => _rooms = v),
            )),
            const SizedBox(width: 10),
            Expanded(child: _Stepper(
              icon: Icons.person_rounded,
              label: 'Guests',
              value: _adults,
              min: 1, max: 8,
              onChanged: (v) => setState(() => _adults = v),
            )),
          ]),
          const SizedBox(height: 16),
          PrimaryButton(label: 'Search stays', icon: Icons.search_rounded, expand: true, onTap: _search),
        ],
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.icon,
    required this.label,
    required this.value,
    this.sub,
    this.placeholder = false,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final String value;
  final String? sub;
  final bool placeholder;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(14),
          border: AppColors.innerBorder,
        ),
        child: Row(children: [
          Icon(icon, size: 20, color: AppColors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.inkFaint, letterSpacing: 0.3)),
              Text(value,
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: placeholder ? AppColors.inkFaint : AppColors.ink)),
              if (sub != null)
                Text(sub!, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.inkMuted)),
            ]),
          ),
        ]),
      ),
    );
  }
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
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(14),
        border: AppColors.innerBorder,
      ),
      child: Row(children: [
        Icon(icon, size: 18, color: AppColors.primary),
        const SizedBox(width: 8),
        Expanded(child: Text('$value $label',
            maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.ink))),
        _Round(icon: Icons.remove_rounded, on: value > min, onTap: () => onChanged(value - 1)),
        const SizedBox(width: 6),
        _Round(icon: Icons.add_rounded, on: value < max, onTap: () => onChanged(value + 1)),
      ]),
    );
  }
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

// ── Destination suggestions sheet ───────────────────────────────────────────

class _StayDestinationSheet extends StatefulWidget {
  const _StayDestinationSheet({required this.stays});
  final StaysService stays;
  @override
  State<_StayDestinationSheet> createState() => _StayDestinationSheetState();
}

class _StayDestinationSheetState extends State<_StayDestinationSheet> {
  final _ctrl = TextEditingController();
  Timer? _debounce;
  List<StaySuggestion> _results = const [];
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _onChanged(String q) {
    _debounce?.cancel();
    if (q.trim().length < 2) {
      setState(() { _results = const []; _error = null; });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () => _run(q));
  }

  Future<void> _run(String q) async {
    setState(() { _loading = true; _error = null; });
    try {
      final r = await widget.stays.suggest(q);
      if (mounted) setState(() { _results = r; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _loading = false; _error = e.toString().replaceFirst('Exception: ', ''); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        padding: EdgeInsets.fromLTRB(16, 12, 16, MediaQuery.paddingOf(context).bottom + 12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 40, height: 4, decoration: BoxDecoration(color: AppColors.line, borderRadius: BorderRadius.circular(2))),
          const SizedBox(height: 14),
          TextField(
            controller: _ctrl,
            autofocus: true,
            onChanged: _onChanged,
            decoration: InputDecoration(
              hintText: 'City, area or hotel name',
              prefixIcon: const Icon(Icons.search_rounded, color: AppColors.inkFaint),
              filled: true,
              fillColor: AppColors.surfaceAlt,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 10),
          if (_loading) const Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()),
          if (_error != null) Padding(padding: const EdgeInsets.all(16), child: Text(_error!, style: TextStyle(color: Colors.red.shade600))),
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: _results.length,
              separatorBuilder: (_, _) => const Divider(height: 1, color: AppColors.line),
              itemBuilder: (_, i) {
                final s = _results[i];
                return ListTile(
                  leading: Icon(s.type == 'accommodation' ? Icons.hotel_rounded : Icons.location_city_rounded, color: AppColors.primary),
                  title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: s.subtitle.isEmpty ? null : Text(s.subtitle),
                  onTap: () => Navigator.of(context).pop(s),
                );
              },
            ),
          ),
        ]),
      ),
    );
  }
}

// ── Results ─────────────────────────────────────────────────────────────────

class StayResultsScreen extends StatefulWidget {
  const StayResultsScreen({
    super.key,
    required this.destination,
    required this.checkIn,
    required this.checkOut,
    required this.rooms,
    required this.adults,
  });
  final StaySuggestion destination;
  final DateTime checkIn;
  final DateTime checkOut;
  final int rooms;
  final int adults;

  @override
  State<StayResultsScreen> createState() => _StayResultsScreenState();
}

class _StayResultsScreenState extends State<StayResultsScreen> {
  final StaysService _stays = StaysService();
  late Future<List<StayResult>> _future;

  @override
  void initState() {
    super.initState();
    _future = _stays.search(
      latitude: widget.destination.latitude!,
      longitude: widget.destination.longitude!,
      checkIn: widget.checkIn,
      checkOut: widget.checkOut,
      rooms: widget.rooms,
      adults: widget.adults,
    );
  }

  @override
  Widget build(BuildContext context) {
    final nights = _nights(widget.checkIn, widget.checkOut);
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.destination.name, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          Text('${Fmt.dayMonth(widget.checkIn)} – ${Fmt.dayMonth(widget.checkOut)} · $nights night${nights == 1 ? '' : 's'} · ${widget.adults} guest${widget.adults == 1 ? '' : 's'}',
              style: const TextStyle(fontWeight: FontWeight.w500, fontSize: 12, color: Colors.white70)),
        ]),
      ),
      body: FutureBuilder<List<StayResult>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return _ErrorState(message: snap.error.toString().replaceFirst('Exception: ', ''));
          }
          final results = snap.data ?? const [];
          if (results.isEmpty) {
            return const _ErrorState(message: 'No stays found for these dates. Try different dates or a nearby area.');
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
            itemCount: results.length,
            itemBuilder: (_, i) => Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: _StayCard(
                result: results[i],
                nights: nights,
                onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => StayDetailScreen(
                    result: results[i],
                    checkIn: widget.checkIn,
                    checkOut: widget.checkOut,
                    adults: widget.adults,
                  ),
                )),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _StayCard extends StatelessWidget {
  const _StayCard({required this.result, required this.nights, required this.onTap});
  final StayResult result;
  final int nights;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final acc = result.accommodation;
    final photo = acc.photos.isNotEmpty ? acc.photos.first : null;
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
          if (photo != null)
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Image.network(photo, fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Container(color: AppColors.surfaceAlt, child: const Icon(Icons.hotel_rounded, size: 40, color: AppColors.inkFaint))),
            )
          else
            Container(height: 120, color: AppColors.surfaceAlt, child: const Center(child: Icon(Icons.hotel_rounded, size: 40, color: AppColors.inkFaint))),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(acc.name, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.ink)),
              const SizedBox(height: 4),
              Row(children: [
                if (acc.rating != null) ...[
                  const Icon(Icons.star_rounded, size: 15, color: Color(0xFFF0AE33)),
                  Text(' ${acc.rating}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.inkMuted)),
                  const SizedBox(width: 8),
                ],
                Expanded(child: Text(acc.city ?? acc.address ?? '',
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: AppColors.inkMuted))),
              ]),
              const SizedBox(height: 10),
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_money(result.displayFrom, result.currency),
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.primary)),
                    Text('total · $nights night${nights == 1 ? '' : 's'}',
                        style: const TextStyle(fontSize: 11, color: AppColors.inkFaint)),
                  ]),
                ),
                const Text('View rooms', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.primary)),
                const Icon(Icons.chevron_right_rounded, color: AppColors.primary),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

// ── Detail + rates ──────────────────────────────────────────────────────────

class StayDetailScreen extends StatefulWidget {
  const StayDetailScreen({
    super.key,
    required this.result,
    required this.checkIn,
    required this.checkOut,
    required this.adults,
  });
  final StayResult result;
  final DateTime checkIn;
  final DateTime checkOut;
  final int adults;

  @override
  State<StayDetailScreen> createState() => _StayDetailScreenState();
}

class _StayDetailScreenState extends State<StayDetailScreen> {
  final StaysService _stays = StaysService();
  late Future<StayResult> _future;

  @override
  void initState() {
    super.initState();
    _future = _stays.rates(widget.result.id);
  }

  @override
  Widget build(BuildContext context) {
    final nights = _nights(widget.checkIn, widget.checkOut);
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: Text(widget.result.accommodation.name, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
      ),
      body: FutureBuilder<StayResult>(
        future: _future,
        builder: (context, snap) {
          final acc = (snap.data ?? widget.result).accommodation;
          final photos = acc.photos.isNotEmpty ? acc.photos : widget.result.accommodation.photos;
          return ListView(
            padding: EdgeInsets.zero,
            children: [
              if (photos.isNotEmpty)
                SizedBox(
                  height: 220,
                  child: PageView(
                    children: [for (final p in photos) Image.network(p, fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(color: AppColors.surfaceAlt))],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(acc.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.ink)),
                  const SizedBox(height: 4),
                  Row(children: [
                    if (acc.rating != null) ...[
                      const Icon(Icons.star_rounded, size: 16, color: Color(0xFFF0AE33)),
                      Text(' ${acc.rating}  ', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.inkMuted)),
                    ],
                    Expanded(child: Text([acc.address, acc.city].where((e) => (e ?? '').isNotEmpty).join(', '),
                        style: const TextStyle(fontSize: 13, color: AppColors.inkMuted))),
                  ]),
                  if (acc.amenities.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final a in acc.amenities.take(8))
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(8)),
                          child: Text(a.replaceAll('_', ' '), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.inkMuted)),
                        ),
                    ]),
                  ],
                  if (acc.description != null) ...[
                    const SizedBox(height: 14),
                    Text(acc.description!, style: const TextStyle(fontSize: 13, height: 1.5, color: AppColors.inkMuted)),
                  ],
                  const SizedBox(height: 20),
                  const Text('Choose a room', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.ink)),
                  const SizedBox(height: 10),
                  if (snap.connectionState == ConnectionState.waiting)
                    const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator())),
                  if (snap.hasError)
                    _ErrorState(message: snap.error.toString().replaceFirst('Exception: ', '')),
                  if (snap.hasData)
                    for (final room in acc.rooms)
                      for (final rate in room.rates)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _RateRow(
                            roomName: room.name,
                            rate: rate,
                            nights: nights,
                            onBook: () => Navigator.of(context).push(MaterialPageRoute<void>(
                              builder: (_) => StayCheckoutScreen(
                                accommodationName: acc.name,
                                address: acc.address,
                                city: acc.city,
                                photo: photos.isNotEmpty ? photos.first : null,
                                roomName: room.name,
                                rate: rate,
                                checkIn: widget.checkIn,
                                checkOut: widget.checkOut,
                                adults: widget.adults,
                              ),
                            )),
                          ),
                        ),
                  if (snap.hasData && acc.rooms.every((r) => r.rates.isEmpty))
                    const _ErrorState(message: 'No rooms are available for these dates.'),
                ]),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _RateRow extends StatelessWidget {
  const _RateRow({required this.roomName, required this.rate, required this.nights, required this.onBook});
  final String roomName;
  final StayRate rate;
  final int nights;
  final VoidCallback onBook;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.lineOnCanvas),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(roomName, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.ink)),
        const SizedBox(height: 6),
        Row(children: [
          Icon(rate.boardType == 'breakfast' ? Icons.free_breakfast_rounded : Icons.bed_rounded, size: 15, color: AppColors.inkMuted),
          const SizedBox(width: 6),
          Text(rate.boardLabel, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.inkMuted)),
          const SizedBox(width: 12),
          Icon(rate.refundable ? Icons.check_circle_rounded : Icons.cancel_rounded,
              size: 15, color: rate.refundable ? Colors.green : AppColors.inkFaint),
          const SizedBox(width: 4),
          Text(rate.refundable ? 'Refundable' : 'Non-refundable',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: rate.refundable ? Colors.green.shade700 : AppColors.inkFaint)),
        ]),
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_money(rate.displayAmount, rate.currency),
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.primary)),
              Text('total · $nights night${nights == 1 ? '' : 's'}', style: const TextStyle(fontSize: 11, color: AppColors.inkFaint)),
            ]),
          ),
          PrimaryButton(label: 'Select', onTap: onBook, height: 44),
        ]),
      ]),
    );
  }
}

// ── Checkout (quote → pay → book) ───────────────────────────────────────────

class StayCheckoutScreen extends StatefulWidget {
  const StayCheckoutScreen({
    super.key,
    required this.accommodationName,
    required this.roomName,
    required this.rate,
    required this.checkIn,
    required this.checkOut,
    required this.adults,
    this.address,
    this.city,
    this.photo,
  });
  final String accommodationName;
  final String roomName;
  final StayRate rate;
  final DateTime checkIn;
  final DateTime checkOut;
  final int adults;
  final String? address;
  final String? city;
  final String? photo;

  @override
  State<StayCheckoutScreen> createState() => _StayCheckoutScreenState();
}

class _StayCheckoutScreenState extends State<StayCheckoutScreen> {
  final _formKey = GlobalKey<FormState>();
  final StaysService _stays = StaysService();
  late final PaymentService _payments = PaymentService(supabaseClient: Supabase.instance.client);

  final _givenCtrl = TextEditingController();
  final _familyCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _requestsCtrl = TextEditingController();

  StayQuote? _quote;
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
    _requestsCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadQuote() async {
    try {
      final q = await _stays.quote(widget.rate.id);
      if (mounted) setState(() { _quote = q; _loadingQuote = false; });
    } catch (e) {
      if (mounted) setState(() { _loadingQuote = false; _error = e.toString().replaceFirst('Exception: ', ''); });
    }
  }

  double get _cardAmount =>
      double.tryParse(_quote?.sellAmount ?? widget.rate.sellAmount ?? widget.rate.totalAmount ?? '0') ?? 0;
  String get _currency => (_quote?.currency ?? widget.rate.currency ?? 'USD');

  Future<void> _submit() async {
    setState(() => _error = null);
    if (!_formKey.currentState!.validate()) return;
    final quote = _quote;
    if (quote == null) { setState(() => _error = 'The quote is no longer available. Go back and reselect.'); return; }
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) { setState(() => _error = 'Please sign in to book a stay.'); return; }

    setState(() => _submitting = true);
    try {
      final leadName = '${_givenCtrl.text.trim()} ${_familyCtrl.text.trim()}'.trim();

      // 1) Charge the card first (live mode only — test quotes are not real).
      String? paymentIntentId;
      if (quote.liveMode) {
        paymentIntentId = await _payments.presentFlightStripeSheet(
          amount: _cardAmount,
          currency: _currency,
          customerEmail: _emailCtrl.text.trim(),
          customerName: leadName,
        );
        if (paymentIntentId == null) { setState(() => _submitting = false); return; }
      }

      // 2) Book the quote.
      final booking = await _stays.book(
        quoteId: quote.id,
        email: _emailCtrl.text.trim(),
        phoneNumber: _e164(_phoneCtrl.text),
        guests: [StayGuest(givenName: _givenCtrl.text.trim(), familyName: _familyCtrl.text.trim())],
        specialRequests: _requestsCtrl.text,
      );

      // 3) Persist (best-effort).
      try {
        await _stays.saveBooking(
          booking,
          guestName: leadName.isEmpty ? null : leadName,
          amountPaid: quote.liveMode ? _cardAmount : null,
          stripePaymentIntentId: paymentIntentId,
        );
      } catch (_) {/* booking already made */}

      if (!mounted) return;
      Navigator.of(context).pushReplacement(MaterialPageRoute<void>(
        builder: (_) => _StayConfirmedScreen(
          booking: booking,
          paidAmount: quote.liveMode ? _cardAmount : null,
          paidCurrency: _currency,
        ),
      ));
    } catch (e) {
      if (!mounted) return;
      setState(() { _submitting = false; _error = e.toString().replaceFirst('Exception: ', ''); });
    }
  }

  static String _e164(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    return digits.isEmpty ? '' : '+$digits';
  }

  @override
  Widget build(BuildContext context) {
    final nights = _nights(widget.checkIn, widget.checkOut);
    final live = _quote?.liveMode ?? false;
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        title: const Text('Guest details', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            children: [
              // Summary
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(16)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(widget.accommodationName, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text('${widget.roomName} · ${widget.rate.boardLabel}', style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Text('${Fmt.dayMonth(widget.checkIn)} → ${Fmt.dayMonth(widget.checkOut)} · $nights night${nights == 1 ? '' : 's'}',
                      style: const TextStyle(color: Colors.white70, fontSize: 13)),
                  const SizedBox(height: 10),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    const Text('Total', style: TextStyle(color: Colors.white70, fontSize: 13)),
                    _loadingQuote
                        ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : Text(_money(_cardAmount.toStringAsFixed(2), _currency),
                            style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
                  ]),
                ]),
              ),
              const SizedBox(height: 18),
              const Text('Lead guest', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.ink)),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: TextFormField(controller: _givenCtrl, decoration: _dec('First name'),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null)),
                const SizedBox(width: 10),
                Expanded(child: TextFormField(controller: _familyCtrl, decoration: _dec('Last name'),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null)),
              ]),
              const SizedBox(height: 10),
              TextFormField(controller: _emailCtrl, keyboardType: TextInputType.emailAddress, decoration: _dec('Email'),
                  validator: (v) => (v == null || !v.contains('@')) ? 'Enter a valid email' : null),
              const SizedBox(height: 10),
              TextFormField(controller: _phoneCtrl, keyboardType: TextInputType.phone, decoration: _dec('Phone (e.g. +18761234567)'),
                  validator: (v) => (v == null || v.trim().length < 7) ? 'Enter a phone number' : null),
              const SizedBox(height: 10),
              TextFormField(controller: _requestsCtrl, maxLines: 2, decoration: _dec('Special requests (optional)')),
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
                    : Text(live ? 'Pay ${_money(_cardAmount.toStringAsFixed(2), _currency)} & Book' : 'Book stay (test — no charge)',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ),
              const SizedBox(height: 10),
              Text(
                live
                    ? 'Your card is charged first, then the stay is confirmed with the property.'
                    : 'Test mode: this books a sample stay with no real payment.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: AppColors.inkMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static InputDecoration _dec(String label) => InputDecoration(
        labelText: label,
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      );
}

// ── Confirmation ────────────────────────────────────────────────────────────

class _StayConfirmedScreen extends StatelessWidget {
  const _StayConfirmedScreen({required this.booking, this.paidAmount, this.paidCurrency});
  final StayBooking booking;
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
            const Text('Stay confirmed', textAlign: TextAlign.center,
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.ink)),
            const SizedBox(height: 6),
            Text(booking.accommodationName ?? 'Your accommodation is booked.',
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
                _row('Check-in', _ymdPretty(booking.checkInDate)),
                _row('Check-out', _ymdPretty(booking.checkOutDate)),
                if (paidAmount != null) _row('Paid', _money(paidAmount!.toStringAsFixed(2), paidCurrency)),
              ]),
            ),
            if (booking.keyCollection != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: AppColors.surfaceAlt, borderRadius: BorderRadius.circular(12)),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Icon(Icons.vpn_key_rounded, size: 18, color: AppColors.primary),
                  const SizedBox(width: 10),
                  Expanded(child: Text(booking.keyCollection!, style: const TextStyle(fontSize: 13, height: 1.4, color: AppColors.inkMuted))),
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
          Text(v, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.ink)),
        ]),
      );
}

// ── Shared ──────────────────────────────────────────────────────────────────

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message});
  final String message;
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.hotel_rounded, size: 48, color: AppColors.inkFaint),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: AppColors.inkMuted, height: 1.4)),
          ]),
        ),
      );
}
