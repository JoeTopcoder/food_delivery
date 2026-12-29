// HotBite Rides — PASSENGER bidding flow, redesigned to the approved mockups.
//
//   RideOfferScreen     : "What will you pay?" — full-bleed orange, big price,
//                         chance pill, slider (floor..official) with +/- steppers,
//                         Cash/Card/Wallet, note → rides/create.
//   RideOffersScreen    : driver offers as price bubbles on a map backdrop; a
//                         selected-driver card → accept_ride_offer (+ card auth).
//   PassengerTripScreen : arriving (reveal 4-digit code) → in-trip map → the
//                         "You made it" completion with inline rating.
//
// All backend wiring (rides edge fn, accept/cancel/code/location RPCs, Stripe
// ride authorize) is unchanged — only the presentation is new. Money is cents.

import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:food_driver/config/supabase_config.dart';
import 'package:food_driver/config/app_constants.dart';
import '../../theme/rides_ui.dart';
import 'ride_safety.dart';

String _m(num cents) => '${AppConstants.currencySymbol}${(cents / 100).toStringAsFixed(0)}';
String _clean(Object e) => e.toString().replaceFirst(RegExp(r'^.*?:\s*'), '');

// ═══════════════════════ 1. OFFER ═══════════════════════════════════════════
class RideOfferScreen extends ConsumerStatefulWidget {
  final double pickupLat, pickupLng, destLat, destLng;
  final String pickupAddress, destAddress, areaId, rideType, paymentMethod;
  const RideOfferScreen({
    super.key,
    required this.pickupLat, required this.pickupLng,
    required this.destLat, required this.destLng,
    required this.pickupAddress, required this.destAddress,
    this.areaId = 'kingston', this.rideType = 'city', this.paymentMethod = 'cash',
  });
  @override
  ConsumerState<RideOfferScreen> createState() => _RideOfferScreenState();
}

class _RideOfferScreenState extends ConsumerState<RideOfferScreen> {
  final _sb = SupabaseConfig.client;
  bool _loading = true, _submitting = false;
  String? _error;
  int _official = 0, _floor = 0;
  int _offer = 0; // whole dollars the passenger typed
  bool _launchReady = false;
  String get _pay => widget.paymentMethod;

  @override
  void initState() { super.initState(); _quote(); }

  Future<void> _quote() async {
    setState(() { _loading = true; _error = null; });
    try {
      final res = await _sb.functions.invoke('rides', body: {
        'action': 'quote',
        'pickupLat': widget.pickupLat, 'pickupLng': widget.pickupLng,
        'destLat': widget.destLat, 'destLng': widget.destLng,
        'areaId': widget.areaId, 'vehicleClass': 'standard',
      });
      final d = res.data as Map;
      if (d['floorCents'] == null) { setState(() { _error = 'Rides aren\'t available here yet.'; _loading = false; }); return; }
      setState(() {
        _official = d['officialFareCents'] as int;
        _floor = d['floorCents'] as int;
        _launchReady = d['launchReady'] == true;
        // Suggested opening fare — start at the official fare, rounded to J$25.
        // The passenger is free to type above it to get picked up faster.
        final suggested = ((_official <= 0 ? _floor : _official) / 2500).round() * 2500;
        _offer = (suggested.clamp(_floor, 1 << 30) / 100).round();
        _loading = false;
      });
    } catch (e) {
      setState(() { _error = _clean(e); _loading = false; });
    }
  }

  // ── Keypad editing (whole dollars) ──
  void _tap(String k) {
    setState(() {
      if (k == 'clr') { _offer = 0; return; }
      if (k == 'del') { _offer = _offer ~/ 10; return; }
      if (_offer.toString().length >= 7) return;
      _offer = _offer * 10 + int.parse(k);
    });
  }

  Future<void> _request() async {
    final offerCents = _offer * 100;
    if (_launchReady && offerCents < _floor) { _snack('The lowest you can offer is ${_m(_floor)}.'); return; }
    setState(() => _submitting = true);
    try {
      final res = await _sb.functions.invoke('rides', body: {
        'action': 'create',
        'pickupLat': widget.pickupLat, 'pickupLng': widget.pickupLng, 'pickupAddress': widget.pickupAddress,
        'destLat': widget.destLat, 'destLng': widget.destLng, 'destAddress': widget.destAddress,
        'areaId': widget.areaId, 'rideType': widget.rideType, 'vehicleClass': 'standard',
        'offerCents': offerCents, 'paymentMethod': _pay, 'note': '',
      });
      final d = res.data as Map;
      if (d['error'] != null) { _snack(_pretty('${d['error']}')); return; }
      final rideId = d['rideId'] as String;
      if (mounted) {
        // InDriver-style: watch drivers' live bids, pick one (accept_ride_offer).
        Navigator.of(context).pushReplacementNamed('/rides/offers',
            arguments: {'rideId': rideId, 'paymentMethod': _pay});
      }
    } catch (e) {
      _snack(_clean(e));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  String _pretty(String code) {
    switch (code) {
      case 'offer_above_official': return 'That is above the official fare.';
      case 'offer_below_floor': return 'That is below the minimum fare.';
      case 'area_not_enabled': return 'Rides aren\'t live in this area yet.';
      case 'fare_not_launch_ready': return 'Fares aren\'t published for this area yet.';
      default: return code;
    }
  }
  void _snack(String m) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m))); }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top;
    final navBottom = MediaQuery.of(context).padding.bottom;
    return Scaffold(
      backgroundColor: Colors.white,
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: RidesColors.orange))
          : _error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(24),
                  child: Text(_error!, textAlign: TextAlign.center, style: RidesText.title)))
              : Column(children: [
                  // Map backdrop with the route, back button floating on it.
                  SizedBox(
                    height: 230 + topPad,
                    child: Stack(children: [
                      const Positioned.fill(child: RidesMapBackdrop(
                        origin: Offset(0.34, 0.45), dest: Offset(0.82, 0.62),
                        route: [Offset(0.34, 0.45), Offset(0.6, 0.45), Offset(0.6, 0.78), Offset(0.82, 0.78), Offset(0.82, 0.62)],
                      )),
                      Positioned(top: topPad + 8, left: 16, child: const RidesBackButton()),
                    ]),
                  ),
                  // White sheet: Offer your fare + keypad. Scrolls if the screen
                  // is short; the "Find a driver" button stays pinned below.
                  Expanded(child: Transform.translate(
                    offset: const Offset(0, -26),
                    child: Container(
                      width: double.infinity,
                      decoration: const BoxDecoration(color: Colors.white,
                        borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
                      padding: EdgeInsets.fromLTRB(20, 20, 20, 12 + navBottom),
                      child: Column(children: [
                        Expanded(child: SingleChildScrollView(child: Column(children: [
                          const Text('Offer your fare', style: RidesText.h2),
                          const SizedBox(height: 12),
                          Text(_m(_offer * 100), style: const TextStyle(fontSize: 50, fontWeight: FontWeight.w800, color: RidesColors.ink, height: 1.0)),
                          const SizedBox(height: 8),
                          Container(width: 240, height: 3, color: RidesColors.orange),
                          const SizedBox(height: 8),
                          if (_launchReady)
                            Text('Suggested fare: ${_m(_official)} · offer more to get picked up faster',
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: RidesColors.green, fontWeight: FontWeight.w700, fontSize: 14)),
                          const SizedBox(height: 10),
                          SizedBox(height: 260, child: _keypad()),
                        ]))),
                        const SizedBox(height: 8),
                        RidesButton('Find a driver',
                          loading: _submitting,
                          onTap: _launchReady ? _request : null),
                      ]),
                    ),
                  )),
                ]),
    );
  }

  Widget _keypad() {
    Widget key(String label, String action, {bool plain = false}) => Expanded(child: Padding(
      padding: const EdgeInsets.all(6),
      child: Material(
        color: plain ? Colors.transparent : RidesColors.peach.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _tap(action),
          child: Center(child: action == 'del'
              ? const Icon(Icons.backspace_outlined, size: 26, color: RidesColors.ink)
              : Text(label, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: RidesColors.ink))),
        ),
      ),
    ));
    Widget row(List<Widget> kids) => Expanded(child: Row(children: kids));
    return Column(children: [
      row([key('1', '1'), key('2', '2'), key('3', '3')]),
      row([key('4', '4'), key('5', '5'), key('6', '6')]),
      row([key('7', '7'), key('8', '8'), key('9', '9')]),
      row([key('Clear', 'clr', plain: true), key('0', '0'), key('', 'del', plain: true)]),
    ]);
  }
}

// ═══════════════════════ 2. OFFERS ══════════════════════════════════════════
class RideOffersScreen extends ConsumerStatefulWidget {
  final String rideId;
  final String paymentMethod;
  const RideOffersScreen({super.key, required this.rideId, this.paymentMethod = 'cash'});
  @override
  ConsumerState<RideOffersScreen> createState() => _RideOffersScreenState();
}

class _RideOffersScreenState extends ConsumerState<RideOffersScreen> {
  final _sb = SupabaseConfig.client;
  List<Map<String, dynamic>> _offers = [];
  Timer? _poll;
  bool _accepting = false;
  int _selected = 0;
  // Customer sees a 2-minute window to pick a driver before offers expire.
  static const int _windowSeconds = 120;
  int _secondsLeft = _windowSeconds;
  int _asking = 0;          // current asking fare (cents)
  bool _showOffers = false; // false = "Asking…" sheet, true = "Choose a driver"
  bool _autoAccept = false; // take the first driver who agrees to the asking fare

  @override
  void initState() {
    super.initState();
    _loadRide();
    _refresh();
    _poll = Timer.periodic(const Duration(seconds: 3), (_) {
      _refresh();
      if (mounted) setState(() => _secondsLeft = (_secondsLeft - 3).clamp(0, _windowSeconds));
    });
  }
  @override
  void dispose() { _poll?.cancel(); super.dispose(); }

  Future<void> _refresh() async {
    try {
      final rows = await _sb.rpc('rides_request_offers', params: {'p_ride_id': widget.rideId});
      if (mounted) setState(() {
        _offers = List<Map<String, dynamic>>.from(rows as List)
          ..sort((a, b) => (a['offer_cents'] as int).compareTo(b['offer_cents'] as int));
        if (_selected >= _offers.length) _selected = 0;
      });
    } catch (_) {/* request may have moved state */}
  }

  Future<void> _accept(Map<String, dynamic> o) async {
    setState(() => _accepting = true);
    try {
      await _sb.rpc('accept_ride_offer',
          params: {'p_ride_id': widget.rideId, 'p_offer_id': o['offer_id'], 'p_request_key': null});
      if (widget.paymentMethod == 'card') {
        try {
          await _sb.functions.invoke('stripe/ride', body: {'action': 'authorize', 'rideId': widget.rideId});
        } catch (e) { _snack('Matched — card hold needs a retry: ${_clean(e)}'); }
      }
      _poll?.cancel();
      if (mounted) {
        Navigator.of(context).pushReplacementNamed('/rides/trip', arguments: {'rideId': widget.rideId});
      }
    } catch (e) {
      _snack(_clean(e));
    } finally {
      if (mounted) setState(() => _accepting = false);
    }
  }

  Future<void> _cancel() async {
    try {
      await _sb.rpc('cancel_ride', params: {'p_ride_id': widget.rideId, 'p_reason': 'passenger cancelled'});
      _poll?.cancel();
      if (mounted) Navigator.of(context).pop();
    } catch (e) { _snack(_clean(e)); }
  }
  void _snack(String m) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m))); }

  Future<void> _loadRide() async {
    try {
      final row = await _sb.from('ride_requests')
          .select('offer_cents').eq('id', widget.rideId).single();
      if (mounted) setState(() {
        _asking = (row['offer_cents'] as num?)?.toInt() ?? 0;
      });
    } catch (_) {/* ignore */}
  }

  // Change the asking fare (InDrive-style). No upper cap — the passenger may
  // raise above the suggested/official fare to get picked up faster.
  Future<void> _raise(int deltaCents) async {
    final target = (_asking + deltaCents).clamp(0, 1 << 30);
    if (target == _asking) return;
    setState(() => _asking = target);
    try {
      await _sb.rpc('raise_ride_offer', params: {'p_ride_id': widget.rideId, 'p_offer_cents': target});
    } catch (e) { _snack(_clean(e)); await _loadRide(); }
  }

  String get _timer {
    final m = _secondsLeft ~/ 60, s = _secondsLeft % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    // Auto-accept: take the first driver who agrees to (or beats) the asking fare.
    if (_autoAccept && !_accepting && _offers.isNotEmpty) {
      final match = _offers.firstWhere((o) => (o['offer_cents'] as int) <= _asking, orElse: () => const {});
      if (match.isNotEmpty) { WidgetsBinding.instance.addPostFrameCallback((_) => _accept(match)); }
    }
    return _showOffers ? _chooseDriver() : _asking_();
  }

  // ── 2a. "Asking at J$X" — map + fare adjuster + See N offers ────────────────
  Widget _asking_() {
    final topPad = MediaQuery.of(context).padding.top;
    final navBottom = MediaQuery.of(context).padding.bottom;
    final n = _offers.length;
    return Scaffold(
      backgroundColor: RidesColors.cream,
      body: Stack(children: [
        const Positioned.fill(child: RidesMapBackdrop(origin: Offset(0.42, 0.42),
          car: Offset(0.2, 0.3), route: null)),
        // "N drivers are looking" pill.
        Positioned(top: topPad + 10, left: 16, right: 16, child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22),
            boxShadow: const [BoxShadow(color: Color(0x1A000000), blurRadius: 10, offset: Offset(0, 3))]),
          child: Row(children: [
            SizedBox(width: 74, height: 34, child: Stack(children: [
              for (var i = 0; i < 3; i++) Positioned(left: i * 20.0, child: CircleAvatar(radius: 17,
                backgroundColor: [RidesColors.peach, RidesColors.mapGreen, const Color(0xFFF4C84B)][i],
                child: const Icon(Icons.person, size: 18, color: RidesColors.ink))),
            ])),
            const SizedBox(width: 8),
            Text(n == 0 ? 'Looking for drivers…' : '$n driver${n == 1 ? '' : 's'} are looking',
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: RidesColors.ink)),
          ]),
        )),
        Align(alignment: Alignment.bottomCenter, child: Container(
          width: double.infinity,
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.74),
          decoration: const BoxDecoration(color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
          padding: EdgeInsets.fromLTRB(20, 20, 20, 16 + navBottom),
          child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Asking at ${_m(_asking)}', style: RidesText.h2),
              Text(_timer, style: const TextStyle(fontWeight: FontWeight.w700, color: RidesColors.muted, fontSize: 16)),
            ]),
            const SizedBox(height: 10),
            // progress bar of the window remaining
            ClipRRect(borderRadius: BorderRadius.circular(4), child: LinearProgressIndicator(
              value: _secondsLeft / _windowSeconds, minHeight: 6,
              backgroundColor: RidesColors.peach, color: RidesColors.orange)),
            const SizedBox(height: 16),
            Row(children: [
              _stepBox('−25', () => _raise(-2500)),
              Expanded(child: Center(child: Text(_m(_asking),
                  style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: RidesColors.ink)))),
              _stepBox('+25', () => _raise(2500)),
            ]),
            const SizedBox(height: 12),
            RidesSoftButton('Raise fare', bg: const Color(0xFFE9E2DB), onTap: () => _raise(2500)),
            const SizedBox(height: 14),
            GestureDetector(
              onTap: () => setState(() => _autoAccept = !_autoAccept),
              child: Row(children: [
                Expanded(child: Text('Accept the first driver who agrees to ${_m(_asking)}',
                    style: const TextStyle(fontSize: 14, color: RidesColors.ink))),
                const SizedBox(width: 10),
                Icon(_autoAccept ? Icons.check_box : Icons.check_box_outline_blank,
                    color: _autoAccept ? RidesColors.orange : RidesColors.muted, size: 26),
              ]),
            ),
            const SizedBox(height: 18),
            Row(children: [
              Expanded(child: RidesSoftButton('Cancel', onTap: _cancel)),
              const SizedBox(width: 12),
              Expanded(flex: 2, child: RidesButton(
                n == 0 ? 'Waiting…' : 'See $n offer${n == 1 ? '' : 's'}',
                onTap: n == 0 ? null : () => setState(() => _showOffers = true))),
            ]),
          ])),
        )),
      ]),
    );
  }

  Widget _stepBox(String s, VoidCallback onTap) => Material(
        color: const Color(0xFFF2EDE8), borderRadius: BorderRadius.circular(16),
        child: InkWell(borderRadius: BorderRadius.circular(16), onTap: onTap,
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
            child: Text(s, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: RidesColors.ink)))),
      );

  // ── 2b. "Choose a driver" — full list of driver bids (Decline / Accept) ─────
  Widget _chooseDriver() {
    final navBottom = MediaQuery.of(context).padding.bottom;
    return Scaffold(
      backgroundColor: RidesColors.cream,
      body: Stack(children: [
        const Positioned.fill(child: RidesMapBackdrop(origin: Offset(0.4, 0.4))),
        Container(color: const Color(0x66000000)),
        SafeArea(child: Column(children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 10, 20, 10), child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              const Text('Choose a driver', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: Colors.white)),
              Material(color: Colors.white, borderRadius: BorderRadius.circular(22),
                child: InkWell(borderRadius: BorderRadius.circular(22),
                  onTap: () => setState(() => _showOffers = false),
                  child: const Padding(padding: EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    child: Text('Cancel', style: TextStyle(fontWeight: FontWeight.w800, color: RidesColors.ink))))),
            ])),
          Expanded(child: _offers.isEmpty
            ? const Center(child: Text('Waiting for drivers…', style: TextStyle(color: Colors.white, fontSize: 16)))
            : ListView.separated(
                padding: EdgeInsets.fromLTRB(16, 6, 16, 16 + navBottom),
                itemCount: _offers.length,
                separatorBuilder: (_, __) => const SizedBox(height: 14),
                itemBuilder: (_, i) => _driverOfferCard(_offers[i]),
              )),
        ])),
      ]),
    );
    // topPad referenced to keep SafeArea semantics explicit
  }

  Widget _driverOfferCard(Map<String, dynamic> o) {
    final price = o['offer_cents'] as int;
    final rating = o['driver_rating'];
    final trips = o['driver_trips'];
    final eta = o['minutes_away'];
    final kmAway = o['km_from_me'];
    final veh = [o['vehicle_colour'], o['vehicle_make'], o['vehicle_model']].where((x) => x != null).join(' ');
    final name = '${o['driver_name'] ?? 'Driver'}';
    final sub = [
      if (rating != null) '${(rating as num).toStringAsFixed(1)} rating',
      if (trips != null) '$trips rides',
    ].join(', ');
    return Container(
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // thin countdown bar on top
        ClipRRect(borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          child: LinearProgressIndicator(value: _secondsLeft / _windowSeconds, minHeight: 6,
            backgroundColor: const Color(0xFFEDE7E1), color: RidesColors.orange)),
        Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 16), child: Column(children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const CircleAvatar(radius: 26, backgroundColor: RidesColors.peach, child: Icon(Icons.person, color: RidesColors.ink, size: 28)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: RidesColors.ink)),
              if (sub.isNotEmpty) Text(sub, style: const TextStyle(fontSize: 13, color: RidesColors.muted)),
              if (veh.isNotEmpty) Text(veh, style: const TextStyle(fontSize: 13, color: RidesColors.muted)),
            ])),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(_m(price), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: RidesColors.ink)),
              if (eta != null) Text('$eta min', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: RidesColors.ink)),
              if (kmAway != null) Text('${(kmAway as num).toStringAsFixed(1)} km', style: const TextStyle(fontSize: 13, color: RidesColors.muted)),
            ]),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: RidesSoftButton('Decline', bg: const Color(0xFFF1ECE7),
                onTap: _accepting ? null : () => setState(() => _offers.remove(o)))),
            const SizedBox(width: 12),
            Expanded(flex: 2, child: RidesButton('Accept', loading: _accepting, onTap: () => _accept(o))),
          ]),
        ])),
      ]),
    );
  }
}

// ═══════════════════════ 3. TRIP ════════════════════════════════════════════
class PassengerTripScreen extends ConsumerStatefulWidget {
  final String rideId;
  const PassengerTripScreen({super.key, required this.rideId});
  @override
  ConsumerState<PassengerTripScreen> createState() => _PassengerTripScreenState();
}

class _PassengerTripScreenState extends ConsumerState<PassengerTripScreen> {
  final _sb = SupabaseConfig.client;
  Map<String, dynamic>? _ride;
  String? _code;
  bool _loading = true;
  Timer? _poll;
  Map<String, dynamic>? _driverLoc;
  int _stars = 5;
  final _reviewCtrl = TextEditingController();
  bool _sending = false;

  Future<void> _sendRating() async {
    setState(() => _sending = true);
    try {
      await _sb.rpc('rate_ride', params: {
        'p_ride_id': widget.rideId, 'p_stars': _stars,
        'p_tags': const <String>[], 'p_comment': _reviewCtrl.text.trim().isEmpty ? null : _reviewCtrl.text.trim(),
      });
    } catch (_) {/* best-effort */}
    if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 5), (_) => _load(silent: true));
  }
  @override
  void dispose() { _poll?.cancel(); super.dispose(); }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final rows = await _sb.rpc('rides_passenger_ride', params: {'p_ride_id': widget.rideId});
      final list = List<Map<String, dynamic>>.from(rows as List);
      if (mounted) setState(() { _ride = list.isNotEmpty ? list.first : null; _loading = false; });
      // Auto-reveal the start code once a driver is assigned (mockup 307).
      final st = _ride == null ? '' : '${_ride!['ride_status']}';
      const assigned = {'driver_assigned', 'driver_arriving', 'driver_arrived'};
      if (_code == null && assigned.contains(st)) await _revealCode();
      await _loadDriverLoc();
    } catch (e) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadDriverLoc() async {
    final status = _ride == null ? '' : '${_ride!['ride_status']}';
    const live = {'driver_assigned', 'driver_arriving', 'driver_arrived', 'ride_started'};
    if (!live.contains(status)) { if (_driverLoc != null && mounted) setState(() => _driverLoc = null); return; }
    try {
      final rows = await _sb.rpc('rides_driver_location', params: {'p_ride_id': widget.rideId});
      final list = List<Map<String, dynamic>>.from(rows as List);
      if (mounted) setState(() => _driverLoc = list.isNotEmpty ? list.first : null);
    } catch (_) {/* not available yet */}
  }

  Future<void> _revealCode() async {
    try {
      final c = await _sb.rpc('get_ride_code', params: {'p_ride_id': widget.rideId});
      if (mounted) setState(() => _code = c.toString());
    } catch (e) { _snack(_clean(e)); }
  }
  Future<void> _cancel() async {
    try {
      await _sb.rpc('cancel_ride', params: {'p_ride_id': widget.rideId, 'p_reason': 'passenger cancelled'});
      await _load(silent: true);
    } catch (e) { _snack(_clean(e)); }
  }
  Future<void> _openDriverOnMap() async {
    final loc = _driverLoc;
    if (loc == null) return;
    final uri = Uri.parse('https://maps.google.com/?q=${loc['lat']},${loc['lng']}');
    if (await canLaunchUrl(uri)) await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
  void _snack(String m) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m))); }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Scaffold(backgroundColor: RidesColors.cream,
      body: Center(child: CircularProgressIndicator(color: RidesColors.orange)));
    final r = _ride;
    if (r == null) return const Scaffold(backgroundColor: RidesColors.cream,
      body: Center(child: Text('Ride not found', style: RidesText.title)));

    final status = '${r['ride_status']}';
    switch (status) {
      case 'ride_started':
        return _tripInProgress(r);
      case 'ride_completed':
        return _completed(r);
      case 'cancelled':
        return _cancelled();
      default:
        return _arriving(r);
    }
  }

  // ── Arriving (mockup 307): map + driver card, start code, 4 actions ─────────
  Widget _arriving(Map<String, dynamic> r) {
    final topPad = MediaQuery.of(context).padding.top;
    final navBottom = MediaQuery.of(context).padding.bottom;
    final name = '${r['driver_name'] ?? 'your driver'}';
    final veh = [r['vehicle_colour'], r['vehicle_make'], r['vehicle_model']].where((x) => x != null).join(' ');
    final plate = '${r['vehicle_plate'] ?? '— — — —'}';
    final eta = r['minutes_away'];
    final fareCents = ((r['final_fare'] ?? r['offer_cents'] ?? 0) as num) * (r['final_fare'] != null ? 100 : 1);
    return Scaffold(
      backgroundColor: Colors.white,
      body: Column(children: [
        // Map region with the driver approaching the pickup.
        SizedBox(
          height: 320 + topPad,
          child: Stack(children: [
            const Positioned.fill(child: RidesMapBackdrop(
              origin: Offset(0.42, 0.55), car: Offset(0.18, 0.28),
              route: [Offset(0.18, 0.28), Offset(0.42, 0.55)],
            )),
            Positioned(top: topPad + 8, left: 16, child: Material(
              color: Colors.white, shape: const CircleBorder(),
              child: InkWell(customBorder: const CircleBorder(),
                onTap: () => Navigator.of(context).maybePop(),
                child: const SizedBox(width: 52, height: 52, child: Icon(Icons.menu, color: RidesColors.ink))),
            )),
          ]),
        ),
        Expanded(child: Transform.translate(offset: const Offset(0, -26), child: Container(
          width: double.infinity,
          decoration: const BoxDecoration(color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
          padding: EdgeInsets.fromLTRB(20, 22, 20, 14 + navBottom),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text(eta != null ? 'Arriving in $eta min' : 'On the way', style: RidesText.h2),
              Text(_m(fareCents), style: RidesText.title),
            ]),
            const SizedBox(height: 16),
            Row(children: [
              const CircleAvatar(radius: 26, backgroundColor: RidesColors.peach, child: Icon(Icons.person, color: RidesColors.ink, size: 28)),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: RidesColors.ink)),
                if (veh.isNotEmpty) Text(veh, style: RidesText.muted),
              ])),
              _plate(plate),
            ]),
            const SizedBox(height: 16),
            // Start code box (auto-revealed).
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(color: RidesColors.peach, borderRadius: BorderRadius.circular(16)),
              child: Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: const [
                  Text('Start code', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: RidesColors.ink)),
                  SizedBox(height: 2),
                  Text('Give it after you check the plate', style: TextStyle(fontSize: 13, color: RidesColors.muted)),
                ])),
                Text(_code ?? '••••', style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: RidesColors.ink, letterSpacing: 4)),
              ]),
            ),
            const SizedBox(height: 18),
            Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
              _circleAction(Icons.phone, 'Call', () {}),
              _circleAction(Icons.chat_bubble_outline, 'Message', () {}),
              _circleAction(Icons.ios_share, 'Share', () => showRideSafetySheet(context, rideId: widget.rideId)),
              _circleAction(Icons.shield_outlined, 'SOS', () => showRideSafetySheet(context, rideId: widget.rideId),
                  bg: RidesColors.sos, fg: Colors.white, labelColor: RidesColors.sos),
            ]),
            const SizedBox(height: 20),
            Row(children: [
              Expanded(child: RidesSoftButton('Cancel', onTap: _cancel)),
              const SizedBox(width: 12),
              Expanded(flex: 2, child: RidesButton('I am coming out',
                  onTap: () => _snack('The driver will start the trip when you are in the car'))),
            ]),
          ]),
        ))),
      ]),
    );
  }

  Widget _circleAction(IconData icon, String label, VoidCallback onTap,
          {Color bg = const Color(0xFFF1ECE7), Color fg = RidesColors.ink, Color labelColor = RidesColors.ink}) =>
      Column(mainAxisSize: MainAxisSize.min, children: [
        Material(color: bg, shape: const CircleBorder(),
          child: InkWell(customBorder: const CircleBorder(), onTap: onTap,
            child: SizedBox(width: 58, height: 58, child: Icon(icon, color: fg, size: 26)))),
        const SizedBox(height: 6),
        Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: labelColor)),
      ]);

  // ── In progress: map + driver card ─────────────────────────────────────────
  Widget _tripInProgress(Map<String, dynamic> r) {
    final topPad = MediaQuery.of(context).padding.top;
    final navBottom = MediaQuery.of(context).padding.bottom;
    final fareCents = ((r['final_fare'] ?? 0) as num) * 100;
    final name = '${r['driver_name'] ?? 'Driver'}';
    final veh = [r['vehicle_colour'], r['vehicle_make'], r['vehicle_model']].where((x) => x != null).join(' ');
    final plate = '${r['vehicle_plate'] ?? '— — — —'}';
    return Scaffold(
      backgroundColor: RidesColors.cream,
      body: Stack(children: [
        const Positioned.fill(child: RidesMapBackdrop(
          origin: Offset(0.38, 0.42), car: Offset(0.6, 0.6), dest: Offset(0.82, 0.72),
          route: [Offset(0.38, 0.42), Offset(0.62, 0.42), Offset(0.62, 0.72), Offset(0.82, 0.72)],
        )),
        // Top banner.
        Positioned(top: topPad + 10, left: 16, right: 16, child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: RidesColors.ink, borderRadius: BorderRadius.circular(22)),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('On the way', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
              Text('to ${r['destination_address'] ?? 'your destination'}', style: const TextStyle(color: Colors.white70, fontSize: 13)),
            ]),
            Text(_m(fareCents), style: const TextStyle(color: RidesColors.orange, fontSize: 22, fontWeight: FontWeight.w800)),
          ]),
        )),
        Positioned(right: 20, bottom: 230, child: _sosCircle()),
        // Driver card.
        Align(alignment: Alignment.bottomCenter, child: Container(
          width: double.infinity,
          decoration: const BoxDecoration(color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
          padding: EdgeInsets.fromLTRB(20, 20, 20, 16 + navBottom),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              const CircleAvatar(radius: 28, backgroundColor: RidesColors.peach, child: Icon(Icons.person, color: RidesColors.ink, size: 30)),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: RidesText.title),
                Text(veh.isEmpty ? '' : veh, style: RidesText.muted),
              ])),
              _plate(plate),
            ]),
            const SizedBox(height: 14),
            GestureDetector(onTap: _openDriverOnMap, child: Container(
              width: double.infinity, padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: const Color(0xFFDDEDE4), borderRadius: BorderRadius.circular(14)),
              child: Text(_driverLoc == null ? 'Tracking your trip' : 'Live location · tap to view on map',
                  style: const TextStyle(color: RidesColors.green, fontWeight: FontWeight.w700)),
            )),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(child: RidesSoftButton('Add a stop', onTap: () => _snack('Add a stop coming soon'))),
              const SizedBox(width: 12),
              Expanded(child: RidesButton('See arrival', height: 54, onTap: () => _snack('Arriving at ${r['destination_address'] ?? 'destination'}'))),
            ]),
          ]),
        )),
      ]),
    );
  }

  // ── Completed (mockup 305): Pay the driver + rate ──────────────────────────
  Widget _completed(Map<String, dynamic> r) {
    final topPad = MediaQuery.of(context).padding.top;
    final navBottom = MediaQuery.of(context).padding.bottom;
    final fareCents = ((r['final_fare'] ?? 0) as num) * 100;
    final name = '${r['driver_name'] ?? 'your driver'}';
    final first = name.split(' ').first;
    final payWord = '${r['payment_method'] ?? 'cash'}';
    final pickup = '${r['pickup_address'] ?? 'Pickup'}';
    final dest = '${r['destination_address'] ?? 'Destination'}';
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(child: Column(children: [
        Expanded(child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, topPad > 0 ? 8 : 20, 20, 10),
          child: Column(children: [
            const Text('Pay the driver', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: RidesColors.ink)),
            const SizedBox(height: 4),
            Text(_m(fareCents), style: const TextStyle(fontSize: 64, fontWeight: FontWeight.w900, color: RidesColors.ink, height: 1.05)),
            const SizedBox(height: 4),
            Text('${payWord[0].toUpperCase()}${payWord.substring(1)}, the fare you agreed', style: RidesText.muted),
            const SizedBox(height: 22),
            // Route box.
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(color: const Color(0xFFF4EFEA), borderRadius: BorderRadius.circular(18)),
              child: Column(children: [
                _routeLine(true, pickup, null),
                const SizedBox(height: 14),
                _routeLine(false, dest, null),
              ]),
            ),
            const SizedBox(height: 26),
            const CircleAvatar(radius: 40, backgroundColor: RidesColors.peach, child: Icon(Icons.person, size: 46, color: RidesColors.ink)),
            const SizedBox(height: 12),
            Text('Rate $first', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: RidesColors.ink)),
            const SizedBox(height: 14),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: List.generate(5, (i) => GestureDetector(
              onTap: () => setState(() => _stars = i + 1),
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Icon(Icons.star, size: 42, color: i < _stars ? RidesColors.orange : const Color(0xFFE6DED7))),
            ))),
            const SizedBox(height: 20),
            TextField(
              controller: _reviewCtrl,
              maxLines: 3,
              decoration: InputDecoration(
                hintText: 'Tell us about the ride',
                filled: true, fillColor: const Color(0xFFF4EFEA),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                contentPadding: const EdgeInsets.all(18),
              ),
            ),
          ]),
        )),
        Padding(padding: EdgeInsets.fromLTRB(20, 8, 20, 12 + navBottom),
          child: RidesButton('Send', loading: _sending, onTap: _sendRating)),
      ])),
    );
  }

  Widget _routeLine(bool origin, String label, String? time) => Row(children: [
        origin
            ? Container(width: 18, height: 18, decoration: BoxDecoration(shape: BoxShape.circle,
                border: Border.all(color: RidesColors.green, width: 4)))
            : Container(width: 18, height: 18, decoration: BoxDecoration(color: RidesColors.orange, borderRadius: BorderRadius.circular(4))),
        const SizedBox(width: 12),
        Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: RidesColors.ink))),
        if (time != null) Text(time, style: RidesText.muted),
      ]);

  Widget _cancelled() => Scaffold(
        backgroundColor: RidesColors.cream,
        body: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('This ride was cancelled', style: RidesText.h2),
          const SizedBox(height: 16),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 40),
            child: RidesButton('Back to home', onTap: () => Navigator.of(context).popUntil((route) => route.isFirst))),
        ])),
      );

  Widget _sosCircle() => GestureDetector(
        onTap: () => showRideSafetySheet(context, rideId: widget.rideId),
        child: Container(
          width: 64, height: 64,
          decoration: BoxDecoration(color: RidesColors.sos, shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3)),
          child: const Center(child: Text('SOS', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
        ),
      );

  Widget _plate(String plate) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(color: RidesColors.sos, borderRadius: BorderRadius.circular(10)),
        child: Text(plate, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18, letterSpacing: 2)),
      );

}
