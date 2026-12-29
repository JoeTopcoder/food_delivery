// HotBite Rides — DRIVER bidding home (new passenger-offer model).
//
// Go online (eligibility-gated) → browse OPEN requests (approx pickup only) →
// accept the passenger's price or counter within [floor, official] → when the
// passenger picks you, jump to the lifecycle screen. All calls go through the
// SECURITY DEFINER RPCs (rides_go_online/offline, rides_open_requests,
// submit_ride_offer, rides_my_offers). The exact pickup is never shown here.
//
// Separate from the legacy DriverModeScreen (fixed-fare dispatch), which stays.

import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:food_driver/config/supabase_config.dart';
import 'package:food_driver/config/app_constants.dart';
import 'package:food_driver/modules/rides/utils/ride_alert_sound.dart';
import '../../theme/rides_ui.dart';

// A driver never sees more than this many open requests at once.
const _kMaxVisibleRequests = 6;

String _money(num cents) =>
    '${AppConstants.currencySymbol}${(cents / 100).toStringAsFixed(0)}';

class DriverBiddingScreen extends ConsumerStatefulWidget {
  const DriverBiddingScreen({super.key});
  @override
  ConsumerState<DriverBiddingScreen> createState() =>
      _DriverBiddingScreenState();
}

class _DriverBiddingScreenState extends ConsumerState<DriverBiddingScreen> {
  final _sb = SupabaseConfig.client;
  bool _online = false;
  bool _busy = false;
  String? _eligibilityError;
  List<Map<String, dynamic>> _feed = [];
  List<Map<String, dynamic>> _myOffers = [];
  Timer? _poll;
  final _area = 'kingston'; // first launch area
  // Guards against re-pushing the trip screen every poll for the same ride.
  String? _routedRideId;
  // Ride states that mean the trip is over — never route to the trip screen.
  static const _terminalRideStatuses = {
    'ride_completed', 'completed', 'cancelled', 'canceled', 'expired',
    'no_driver', 'rejected',
  };

  @override
  void initState() {
    super.initState();
    _refreshPresence();
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _refreshPresence() async {
    try {
      final rows = await _sb.rpc('rides_my_offers');
      if (mounted)
        setState(
          () => _myOffers = List<Map<String, dynamic>>.from(rows as List),
        );
      _maybeRouteToMatched();
    } catch (_) {
      /* ignore */
    }
    // Restore the real online state so the toggle isn't stuck on "Offline"
    // (and so the request feed polls) when the driver is already online.
    try {
      final pres = await _sb.rpc('rides_my_presence');
      final row = (pres is List && pres.isNotEmpty) ? pres.first as Map : null;
      if (row != null && row['is_online'] == true && mounted && !_online) {
        setState(() => _online = true);
        _poll ??= Timer.periodic(
          const Duration(seconds: 5),
          (_) => _refreshFeed(),
        );
        await _refreshFeed();
      }
    } catch (_) {
      /* presence optional */
    }
  }

  void _maybeRouteToMatched() {
    if (!mounted) return;
    // Only route for an accepted offer whose ride is still live (not finished).
    final match = _myOffers.firstWhere(
      (o) =>
          o['offer_status'] == 'accepted' &&
          o['ride_id'] != null &&
          !_terminalRideStatuses.contains('${o['ride_status']}'),
      orElse: () => const <String, dynamic>{},
    );
    final rideId = match['ride_id'] as String?;
    if (rideId == null || rideId == _routedRideId) return;
    _routedRideId = rideId;
    Navigator.of(
      context,
    ).pushNamed('/rides/driver/trip', arguments: {'rideId': rideId});
  }

  Future<void> _toggleOnline(bool on) async {
    setState(() {
      _busy = true;
      _eligibilityError = null;
    });
    try {
      if (on) {
        double? lat, lng;
        try {
          final pos = await Geolocator.getCurrentPosition().timeout(
            const Duration(seconds: 6),
          );
          lat = pos.latitude;
          lng = pos.longitude;
        } catch (_) {
          /* location optional */
        }
        final res = await _sb.rpc(
          'rides_go_online',
          params: {'p_lat': lat, 'p_lng': lng, 'p_area': _area},
        );
        final row = (res is List && res.isNotEmpty)
            ? res.first as Map
            : res as Map;
        if (row['ok'] != true) {
          setState(() {
            _online = false;
            _eligibilityError = _prettyReason('${row['reason']}');
          });
          return;
        }
        setState(() => _online = true);
        _poll = Timer.periodic(
          const Duration(seconds: 5),
          (_) => _refreshFeed(),
        );
        await _refreshFeed();
      } else {
        await _sb.rpc('rides_go_offline');
        _poll?.cancel();
        setState(() {
          _online = false;
          _feed = [];
        });
      }
    } catch (e) {
      _snack('Error: ${_clean(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refreshFeed() async {
    try {
      final rows = await _sb.rpc('rides_open_requests');
      final offers = await _sb.rpc('rides_my_offers');
      if (mounted) {
        // Show at most 4 open requests at a time.
        final all = List<Map<String, dynamic>>.from(rows as List);
        final capped = all.take(_kMaxVisibleRequests).toList();
        // Loud alert if any request we haven't seen before just arrived.
        final prevIds = _feed.map((r) => r['ride_id']).toSet();
        final hasNew = capped.any((r) => !prevIds.contains(r['ride_id']));
        setState(() {
          _feed = capped;
          _myOffers = List<Map<String, dynamic>>.from(offers as List);
        });
        if (hasNew) RideAlertSound.play();
        _maybeRouteToMatched();
      }
    } catch (_) {
      /* transient */
    }
  }

  // Driver's share factor, e.g. 0.85 when commission is 15%.
  double _keep(Map<String, dynamic> r) {
    final c = (r['commission_percent'] as num?)?.toDouble() ?? 15.0;
    return (100 - c) / 100.0;
  }

  // Net earning for a given gross fare in cents (what the driver takes home).
  int _netOf(Map<String, dynamic> r, int grossCents) =>
      (grossCents * _keep(r)).round();

  // Gross fare the passenger pays so the driver nets the requested amount,
  // keeping the company's commission % the same.
  int _grossForNet(Map<String, dynamic> r, int netCents) =>
      (netCents / _keep(r)).round();

  // Gross (rider-pays) fare options strictly above the rider's offer, up to the
  // official fare — three steps. Used by the "Offer your fare" chips (303).
  List<int> _grossOptions(int offerGross, int officialGross) {
    if (officialGross <= offerGross) return const [];
    final span = officialGross - offerGross;
    final opts = <int>{
      offerGross + (span / 3).round(),
      offerGross + (2 * span / 3).round(),
      officialGross,
    }..removeWhere((v) => v <= offerGross);
    final list = opts.toList()..sort();
    return list;
  }

  // Submit a bid at the chosen driver-net amount.
  Future<void> _placeBid(Map<String, dynamic> r, int chosenNet) async {
    final offerGross = (r['offer_cents'] as num?)?.toInt() ?? 0;
    final officialGross = (r['official_fare_cents'] as num?)?.toInt() ?? 0;
    final floorGross = (r['floor_cents'] as num?)?.toInt() ?? 0;
    final netOffer =
        (r['driver_net_cents'] as num?)?.toInt() ?? _netOf(r, offerGross);

    // Accept the passenger's price when the choice matches it, otherwise counter.
    final isAccept = chosenNet == netOffer;
    // Ceiling is the higher of the official fare and what the passenger offered,
    // so a driver can always accept a passenger who offered above official.
    final ceilingGross = officialGross > offerGross ? officialGross : offerGross;
    final grossToSend =
        _grossForNet(r, chosenNet).clamp(floorGross, ceilingGross);
    try {
      await _sb.rpc(
        'submit_ride_offer',
        params: {
          'p_ride_id': r['ride_id'],
          'p_offer_cents': isAccept ? null : grossToSend,
          'p_minutes_away': (r['km_from_me'] is num)
              ? ((r['km_from_me'] as num) * 2).round().clamp(1, 60)
              : 5,
          'p_kind': isAccept ? 'accept' : 'counter',
        },
      );
      _snack('Bid sent — rider pays ${_money(_grossForNet(r, chosenNet))}, '
          'you earn ${_money(chosenNet)}');
      await _refreshFeed();
    } catch (e) {
      _snack('Could not send: ${_clean(e)}');
    }
  }

  // ── Offer sheet (mockup 303): accept the rider's fare or offer your own ─────
  Future<void> _openOfferSheet(Map<String, dynamic> r) async {
    final offerGross = (r['offer_cents'] as num?)?.toInt() ?? 0;
    final officialGross = (r['official_fare_cents'] as num?)?.toInt() ?? 0;
    final floorGross = (r['floor_cents'] as num?)?.toInt() ?? 0;
    final km = r['km_from_me'];
    final dist = r['distance_km'];
    final name = '${r['passenger_name'] ?? 'Passenger'}';
    final rating = r['passenger_rating'];
    final trips = r['passenger_trips'];
    final pay = '${r['payment_method'] ?? 'cash'}';
    final perKm = (dist is num && dist > 0) ? (officialGross / dist).round() : null;
    final options = _grossOptions(offerGross, officialGross);

    final chosenGross = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final nav = MediaQuery.of(ctx).padding.bottom;
        return Column(mainAxisSize: MainAxisSize.min, children: [
          // Map strip with the pickup→dest route.
          SizedBox(height: 220, child: Stack(children: [
            const Positioned.fill(child: RidesMapBackdrop(
              origin: Offset(0.38, 0.45), dest: Offset(0.82, 0.6), car: Offset(0.12, 0.28),
              route: [Offset(0.38, 0.45), Offset(0.66, 0.45), Offset(0.66, 0.78), Offset(0.82, 0.78), Offset(0.82, 0.6)])),
            Positioned(top: 10, right: 12, child: Material(color: Colors.white, shape: const CircleBorder(),
              child: InkWell(customBorder: const CircleBorder(), onTap: () => Navigator.of(ctx).pop(),
                child: const SizedBox(width: 48, height: 48, child: Icon(Icons.close, color: RidesColors.ink))))),
          ])),
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(30))),
            padding: EdgeInsets.fromLTRB(20, 20, 20, 16 + nav),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const CircleAvatar(radius: 26, backgroundColor: RidesColors.peach, child: Icon(Icons.person, color: RidesColors.ink, size: 28)),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: RidesColors.ink)),
                  Text([
                    if (rating != null) '${(rating as num).toStringAsFixed(1)} rating',
                    if (trips != null) '$trips rides',
                    pay,
                  ].join(', '), style: RidesText.muted),
                ])),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(_money(offerGross), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: RidesColors.ink)),
                  if (perKm != null) Text('${_money(perKm)} per km', style: RidesText.muted),
                ]),
              ]),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: const Color(0xFFF4EFEA), borderRadius: BorderRadius.circular(16)),
                child: Column(children: [
                  Row(children: [
                    Container(width: 14, height: 14, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: RidesColors.green, width: 4))),
                    const SizedBox(width: 10),
                    Expanded(child: Text('${r['pickup_address'] ?? 'Pickup'}', maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800, color: RidesColors.ink))),
                    Text(km is num ? '${(km * 2).round()} min, ${km.toStringAsFixed(1)} km' : '', style: RidesText.muted),
                  ]),
                  const SizedBox(height: 12),
                  Row(children: [
                    Container(width: 14, height: 14, decoration: BoxDecoration(color: RidesColors.orange, borderRadius: BorderRadius.circular(3))),
                    const SizedBox(width: 10),
                    Expanded(child: Text('${r['destination_address'] ?? 'Destination'}', maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800, color: RidesColors.ink))),
                    Text(dist is num ? '${(dist * 2.5).round()} min, ${dist.toStringAsFixed(0)} km' : '', style: RidesText.muted),
                  ]),
                ]),
              ),
              const SizedBox(height: 16),
              RidesButton('Accept for ${_money(offerGross)}', onTap: () => Navigator.of(ctx).pop(offerGross)),
              if (options.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text('Offer your fare', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: RidesColors.ink)),
                const SizedBox(height: 12),
                Row(children: [
                  for (var i = 0; i < options.length; i++) ...[
                    if (i > 0) const SizedBox(width: 12),
                    Expanded(child: Material(color: RidesColors.peach, borderRadius: BorderRadius.circular(16),
                      child: InkWell(borderRadius: BorderRadius.circular(16), onTap: () => Navigator.of(ctx).pop(options[i]),
                        child: Padding(padding: const EdgeInsets.symmetric(vertical: 20),
                          child: Center(child: Text(_money(options[i]),
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: RidesColors.ink))))))),
                  ],
                ]),
                const SizedBox(height: 12),
                Text('${_money(officialGross)} is the official fare for this trip. '
                    'HotBite takes ${(_commissionPct(r)).toStringAsFixed(0)}%.',
                    textAlign: TextAlign.center, style: RidesText.muted),
              ],
              const SizedBox(height: 16),
              RidesSoftButton('Skip', bg: const Color(0xFFF1ECE7), onTap: () => Navigator.of(ctx).pop()),
            ]),
          ),
        ]);
      },
    );
    if (chosenGross == null) return;
    final ceilingGross = officialGross > offerGross ? officialGross : offerGross;
    final net = _netOf(r, chosenGross.clamp(floorGross, ceilingGross));
    await _placeBid(r, net);
    if (mounted) _showWaiting(r, chosenGross, net);
  }

  double _commissionPct(Map<String, dynamic> r) =>
      (r['commission_percent'] as num?)?.toDouble() ?? 15.0;

  // ── Waiting for the passenger to answer (mockup 302) ────────────────────────
  void _showWaiting(Map<String, dynamic> r, int grossCents, int netCents) {
    final name = '${r['passenger_name'] ?? 'the passenger'}';
    final first = name.split(' ').first;
    final offerId = r['my_offer_id'];
    showDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: const Color(0x99000000),
      builder: (ctx) {
        int left = 60;
        Timer? t;
        return StatefulBuilder(builder: (ctx, setS) {
          t ??= Timer.periodic(const Duration(seconds: 1), (timer) async {
            // Poll for acceptance; close + let the feed route to the trip.
            try {
              final rows = await _sb.rpc('rides_my_offers');
              final mine = List<Map<String, dynamic>>.from(rows as List)
                  .firstWhere((o) => o['ride_id'] == r['ride_id'], orElse: () => const {});
              if (mine['offer_status'] == 'accepted') {
                timer.cancel();
                if (ctx.mounted) Navigator.of(ctx).pop();
                _refreshPresence();
                return;
              }
            } catch (_) {/* ignore */}
            if (!ctx.mounted) { timer.cancel(); return; }
            setS(() => left -= 1);
            if (left <= 0) { timer.cancel(); if (ctx.mounted) Navigator.of(ctx).pop(); }
          });
          return Dialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(width: 108, height: 108, child: Stack(alignment: Alignment.center, children: [
                  SizedBox(width: 108, height: 108, child: CircularProgressIndicator(
                    value: left / 60, strokeWidth: 5, backgroundColor: const Color(0xFFEDE7E1), color: RidesColors.orange)),
                  const CircleAvatar(radius: 42, backgroundColor: RidesColors.mapGreen, child: Icon(Icons.person, size: 46, color: RidesColors.ink)),
                ])),
                const SizedBox(height: 18),
                Text('Waiting for $first to answer', textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: RidesColors.ink)),
                const SizedBox(height: 10),
                Text.rich(TextSpan(style: RidesText.body, children: [
                  const TextSpan(text: 'Your fare '),
                  TextSpan(text: _money(grossCents), style: const TextStyle(fontWeight: FontWeight.w800)),
                  TextSpan(text: ', $left seconds left'),
                ])),
                const SizedBox(height: 20),
                Row(children: [
                  Expanded(child: RidesSoftButton('Withdraw', bg: const Color(0xFFF1ECE7), onTap: () {
                    t?.cancel();
                    if (offerId != null) _withdraw(offerId as String);
                    Navigator.of(ctx).pop();
                  })),
                  const SizedBox(width: 12),
                  Expanded(child: RidesButton('She accepted', height: 56, onTap: () {
                    t?.cancel();
                    Navigator.of(ctx).pop();
                    _refreshPresence();
                  })),
                ]),
              ]),
            ),
          );
        });
      },
    );
  }

  Future<void> _withdraw(String offerId) async {
    try {
      await _sb.rpc('withdraw_ride_offer', params: {'p_offer_id': offerId});
      await _refreshFeed();
    } catch (e) {
      _snack('Withdraw failed: ${_clean(e)}');
    }
  }

  String _clean(Object e) => e.toString().replaceFirst(RegExp(r'^.*?:\s*'), '');
  String _prettyReason(String r) {
    if (r.startsWith('documents_missing'))
      return 'Some PPV documents are missing or expired.';
    if (r == 'not_ride_approved') return 'Your ride approval is still pending.';
    if (r == 'background_incomplete')
      return 'Background checks are incomplete.';
    if (r == 'no_taxi_profile') return 'No taxi driver profile yet.';
    return r;
  }

  void _snack(String m) {
    if (mounted)
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top;
    final navBottom = MediaQuery.of(context).padding.bottom;
    return Scaffold(
      backgroundColor: Colors.white,
      body: Column(children: [
        // Header: menu · "Ride requests" · On/Off toggle.
        Padding(
          padding: EdgeInsets.fromLTRB(16, topPad + 10, 16, 10),
          child: Row(children: [
            IconButton(onPressed: () => Navigator.of(context).maybePop(), icon: const Icon(Icons.menu, color: RidesColors.ink)),
            const Expanded(child: Center(child: Text('Ride requests',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: RidesColors.ink)))),
            Text(_online ? 'On' : 'Off', style: const TextStyle(fontWeight: FontWeight.w700, color: RidesColors.muted)),
            _busy
                ? const Padding(padding: EdgeInsets.all(8), child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2)))
                : Switch(value: _online, activeThumbColor: Colors.white, activeTrackColor: RidesColors.green, onChanged: _toggleOnline),
          ]),
        ),
        if (_eligibilityError != null)
          Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(_eligibilityError!, style: const TextStyle(color: RidesColors.sos, fontSize: 12))),
        const Divider(height: 1),
        Expanded(
          child: !_online
              ? const Center(child: Text('Go online to see ride requests', style: RidesText.muted))
              : RefreshIndicator(
                  color: RidesColors.orange,
                  onRefresh: _refreshFeed,
                  child: _feed.isEmpty
                      ? ListView(children: const [SizedBox(height: 140),
                          Center(child: Text('No ride requests right now', style: RidesText.muted))])
                      : ListView.separated(
                          padding: const EdgeInsets.only(bottom: 12),
                          itemCount: _feed.length,
                          separatorBuilder: (_, __) => const Divider(height: 1, indent: 20, endIndent: 20),
                          itemBuilder: (_, i) => _requestRow(_feed[i]),
                        ),
                ),
        ),
        // Bottom nav.
        Container(
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0x14000000)))),
          padding: EdgeInsets.fromLTRB(0, 8, 0, 6 + navBottom),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
            _navItem(Icons.format_list_bulleted, 'Requests', true, () {}),
            _navItem(Icons.bar_chart, 'My income', false, () => Navigator.of(context).pushNamed('/rides/driver/trips')),
            _navItem(Icons.shield_outlined, 'Documents', false, () => _snack('Documents')),
          ]),
        ),
      ]),
    );
  }

  Widget _navItem(IconData icon, String label, bool active, VoidCallback onTap) {
    final c = active ? RidesColors.orange : RidesColors.muted;
    return InkWell(onTap: onTap, child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, color: c, size: 24),
        const SizedBox(height: 3),
        Text(label, style: TextStyle(color: c, fontSize: 12, fontWeight: active ? FontWeight.w700 : FontWeight.w500)),
      ]),
    ));
  }

  String _ago(Map<String, dynamic> r) {
    final ts = r['created_at'];
    if (ts == null) return 'Just now';
    final t = DateTime.tryParse('$ts');
    if (t == null) return 'Just now';
    final mins = DateTime.now().toUtc().difference(t.toUtc()).inMinutes;
    if (mins <= 0) return 'Just now';
    if (mins == 1) return '1 min';
    if (mins < 60) return '$mins min';
    return '${mins ~/ 60} h';
  }

  // One request row (mockup 304). Tapping opens the offer sheet (303).
  Widget _requestRow(Map<String, dynamic> r) {
    final offerGross = (r['offer_cents'] as num?)?.toInt() ?? 0;
    final km = r['km_from_me'];
    final dist = r['distance_km'];
    final mine = r['my_offer_id'] != null;
    final name = '${r['passenger_name'] ?? 'Rider'}';
    final first = name.split(' ').first;
    final pay = '${r['payment_method'] ?? 'cash'}';
    return InkWell(
      onTap: mine ? null : () => _openOfferSheet(r),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Column(children: [
            const CircleAvatar(radius: 26, backgroundColor: RidesColors.mapGreen, child: Icon(Icons.person, color: RidesColors.ink, size: 28)),
            const SizedBox(height: 4),
            SizedBox(width: 64, child: Text(first, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: RidesColors.muted))),
          ]),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_money(offerGross), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: RidesColors.ink)),
            const SizedBox(height: 6),
            _endpoint(true, '${r['pickup_address'] ?? r['area_id'] ?? 'Pickup'}'),
            const SizedBox(height: 4),
            _endpoint(false, '${r['destination_address'] ?? 'Destination'}'),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 6, children: [
              if (km is num) _chip('${km.toStringAsFixed(1)} km away'),
              if (dist is num) _chip('${dist.toStringAsFixed(0)} km'),
              _chip(pay[0].toUpperCase() + pay.substring(1)),
            ]),
            if (mine) const Padding(padding: EdgeInsets.only(top: 8),
              child: Text('Offer sent — awaiting rider', style: TextStyle(color: RidesColors.orange, fontWeight: FontWeight.w700, fontSize: 13))),
          ])),
          const SizedBox(width: 8),
          Text(_ago(r), style: const TextStyle(fontSize: 13, color: RidesColors.muted)),
        ]),
      ),
    );
  }

  Widget _endpoint(bool origin, String label) => Row(children: [
        origin
            ? Container(width: 15, height: 15, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: RidesColors.green, width: 4)))
            : Container(width: 15, height: 15, decoration: BoxDecoration(color: RidesColors.orange, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 10),
        Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: RidesColors.ink))),
      ]);

  Widget _chip(String s) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: const Color(0xFFF2EDE8), borderRadius: BorderRadius.circular(10)),
        child: Text(s, style: const TextStyle(fontSize: 13, color: RidesColors.ink)),
      );
}
