// HotBite Rides — PASSENGER booking home, redesigned to the approved mockups.
//
//   RidesBookingHome   : stylised map + "City / Parish / Airport" selector,
//                        pickup & destination rows, fare + payment, "Find a
//                        driver" (mockup 341).
//   _RouteEntrySheet   : "Enter your route" — typed address with live
//                        geocoding suggestions (mockup 340).
//
// Stylised map art (RidesMapBackdrop), but real geocoding under the hood via
// Nominatim (OpenStreetMap) so any typed address resolves to real coordinates.
// "Find a driver" hands pickup/destination coordinates to the keypad
// (/rides/offer), which quotes the official fare and creates the request.

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:food_driver/config/supabase_config.dart';
import 'package:food_driver/config/app_constants.dart';
import '../../theme/rides_ui.dart';

const _kDefaultLat = 18.0060, _kDefaultLng = -76.7964; // Kingston fallback

class _Place {
  final double lat, lng;
  final String label;
  const _Place(this.lat, this.lng, this.label);
}

double _haversineKm(double la1, double lo1, double la2, double lo2) {
  const r = 6371.0;
  final dLa = (la2 - la1) * math.pi / 180, dLo = (lo2 - lo1) * math.pi / 180;
  final a = math.sin(dLa / 2) * math.sin(dLa / 2) +
      math.cos(la1 * math.pi / 180) * math.cos(la2 * math.pi / 180) *
          math.sin(dLo / 2) * math.sin(dLo / 2);
  return r * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
}

Future<List<_Place>> _searchPlaces(String q) async {
  if (q.trim().length < 2) return const [];
  try {
    final uri = Uri.https('nominatim.openstreetmap.org', '/search', {
      'q': q.trim(), 'format': 'json', 'limit': '6', 'countrycodes': 'jm',
    });
    final resp = await http.get(uri, headers: {
      'User-Agent': 'HotBite/1.0 (sales@thehotbite.com)', 'Accept-Language': 'en',
    }).timeout(const Duration(seconds: 8));
    if (resp.statusCode == 200) {
      final list = jsonDecode(resp.body) as List<dynamic>;
      return list.map((e) {
        final m = e as Map<String, dynamic>;
        return _Place(double.parse(m['lat'] as String), double.parse(m['lon'] as String),
            (m['display_name'] as String?) ?? 'Pinned location');
      }).toList();
    }
  } catch (_) {}
  return const [];
}

Future<_Place?> _reverseGeocode(double lat, double lng) async {
  try {
    final uri = Uri.https('nominatim.openstreetmap.org', '/reverse', {
      'lat': '$lat', 'lon': '$lng', 'format': 'json', 'zoom': '16',
    });
    final resp = await http.get(uri, headers: {
      'User-Agent': 'HotBite/1.0 (sales@thehotbite.com)', 'Accept-Language': 'en',
    }).timeout(const Duration(seconds: 8));
    if (resp.statusCode == 200) {
      final m = jsonDecode(resp.body) as Map<String, dynamic>;
      final name = (m['display_name'] as String?) ?? 'Current location';
      return _Place(lat, lng, name.split(',').take(2).join(',').trim());
    }
  } catch (_) {}
  return _Place(lat, lng, 'Current location');
}

class RidesBookingHome extends ConsumerStatefulWidget {
  final String? prefillDropoffAirportCode;
  final DateTime? prefillScheduledFor;
  const RidesBookingHome({super.key, this.prefillDropoffAirportCode, this.prefillScheduledFor});

  @override
  ConsumerState<RidesBookingHome> createState() => _RidesBookingHomeState();
}

class _RidesBookingHomeState extends ConsumerState<RidesBookingHome> {
  final _sb = SupabaseConfig.client;

  String _rideType = 'city';          // city | parish | airport
  String _pay = 'cash';               // cash | card | wallet
  _Place? _pickup;
  _Place? _dest;
  int _officialCents = 0;
  double _distanceKm = 0;
  bool _quoting = false;

  @override
  void initState() {
    super.initState();
    _loadPickup();
  }

  Future<void> _loadPickup() async {
    double lat = _kDefaultLat, lng = _kDefaultLng;
    try {
      final perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) await Geolocator.requestPermission();
      final ok = await Geolocator.isLocationServiceEnabled();
      if (ok) {
        final p = await Geolocator.getCurrentPosition().timeout(const Duration(seconds: 6));
        lat = p.latitude; lng = p.longitude;
      }
    } catch (_) {}
    final place = await _reverseGeocode(lat, lng);
    if (mounted) setState(() => _pickup = place);
  }

  Future<void> _quote() async {
    if (_pickup == null || _dest == null) return;
    final km = _haversineKm(_pickup!.lat, _pickup!.lng, _dest!.lat, _dest!.lng);
    setState(() { _quoting = true; _distanceKm = km; _officialCents = 0; });
    try {
      final res = await _sb.functions.invoke('rides', body: {
        'action': 'quote', 'areaId': 'kingston', 'vehicleClass': 'standard',
        'pickupLat': _pickup!.lat, 'pickupLng': _pickup!.lng,
        'destLat': _dest!.lat, 'destLng': _dest!.lng,
      });
      // Prefer the server's road distance for the km label when present.
      final d = res.data as Map?;
      if (mounted && d != null && d['officialFareCents'] != null) {
        setState(() {
          _officialCents = d['officialFareCents'] as int;
          if (d['distanceKm'] != null) _distanceKm = (d['distanceKm'] as num).toDouble();
        });
      }
    } catch (_) {/* best-effort — the keypad re-quotes authoritatively */}
    if (mounted) setState(() => _quoting = false);
  }

  Future<void> _pickPlace(bool isPickup) async {
    final res = await showModalBottomSheet<_Place>(
      context: context, isScrollControlled: true, backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (_) => _RouteEntrySheet(
        title: isPickup ? 'Set pickup' : 'Enter your route',
        originLabel: _pickup?.label ?? 'Pickup',
        from: _pickup),
    );
    if (res == null) return;
    setState(() { if (isPickup) { _pickup = res; } else { _dest = res; } });
    if (_pickup != null && _dest != null) _quote();
  }

  void _findDriver() {
    if (_dest == null) return;
    Navigator.of(context).pushNamed('/rides/offer', arguments: {
      'pickupLat': _pickup?.lat ?? _kDefaultLat,
      'pickupLng': _pickup?.lng ?? _kDefaultLng,
      'destLat': _dest!.lat, 'destLng': _dest!.lng,
      'pickupAddress': _pickup?.label ?? 'Pickup',
      'destAddress': _dest!.label,
      'areaId': 'kingston', 'rideType': _rideType, 'paymentMethod': _pay,
    });
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top;
    final navBottom = MediaQuery.of(context).padding.bottom;
    return Scaffold(
      backgroundColor: Colors.white,
      body: Column(children: [
        // Stylised map with menu + safety icons and nearby cars.
        SizedBox(
          height: 300 + topPad,
          child: Stack(children: [
            const Positioned.fill(child: RidesMapBackdrop(
              origin: Offset(0.42, 0.5),
              car: Offset(0.2, 0.3))),
            for (final o in const [Offset(0.14, 0.26), Offset(0.62, 0.30), Offset(0.78, 0.66), Offset(0.12, 0.70)])
              Positioned(left: o.dx * MediaQuery.of(context).size.width, top: topPad + o.dy * 300,
                child: const _CarDot()),
            Positioned(top: topPad + 10, left: 16, child: _circleIcon(Icons.menu, () => Navigator.of(context).maybePop())),
            Positioned(top: topPad + 10, right: 16, child: _circleIcon(Icons.shield_outlined, () => Navigator.of(context).pushNamed('/rides/trusted-contacts'))),
          ]),
        ),
        // Bottom sheet.
        Expanded(child: Transform.translate(
          offset: const Offset(0, -24),
          child: Container(
            width: double.infinity,
            decoration: const BoxDecoration(color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
            padding: EdgeInsets.fromLTRB(16, 18, 16, 12 + navBottom),
            child: SingleChildScrollView(child: Column(children: [
              Row(children: [
                _typeCard('City', Icons.local_taxi, 'city'),
                const SizedBox(width: 10),
                _typeCard('Parish', Icons.terrain, 'parish'),
                const SizedBox(width: 10),
                _typeCard('Airport', Icons.flight, 'airport'),
              ]),
              const SizedBox(height: 14),
              _addrRow(true),
              const SizedBox(height: 10),
              _addrRow(false),
              const SizedBox(height: 10),
              _fareRow(),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: _softRow(Icons.schedule, 'Now', () {})),
                const SizedBox(width: 10),
                Expanded(child: _softRow(Icons.chat_bubble_outline, 'Note', () {})),
              ]),
              const SizedBox(height: 14),
              RidesButton('Find a driver', onTap: _dest == null ? null : _findDriver),
            ])),
          ),
        )),
      ]),
    );
  }

  Widget _circleIcon(IconData i, VoidCallback onTap) => Material(
    color: Colors.white, shape: const CircleBorder(),
    child: InkWell(customBorder: const CircleBorder(), onTap: onTap,
      child: SizedBox(width: 48, height: 48, child: Icon(i, color: RidesColors.ink))));

  Widget _typeCard(String label, IconData icon, String key) {
    final sel = _rideType == key;
    return Expanded(child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => setState(() => _rideType = key),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: sel ? RidesColors.peach : const Color(0xFFF2EDE8),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: sel ? RidesColors.orange : Colors.transparent, width: 2)),
        child: Column(children: [
          Icon(icon, color: RidesColors.ink, size: 26),
          const SizedBox(height: 6),
          Text(label, style: const TextStyle(fontWeight: FontWeight.w800, color: RidesColors.ink)),
        ]),
      )));
  }

  Widget _addrRow(bool isPickup) {
    final place = isPickup ? _pickup : _dest;
    final hint = isPickup ? 'Pickup' : 'Where to?';
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => _pickPlace(isPickup),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        decoration: BoxDecoration(color: const Color(0xFFF2EDE8), borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          isPickup
            ? const Icon(Icons.circle, size: 14, color: RidesColors.green)
            : Container(width: 14, height: 14, decoration: BoxDecoration(
                color: RidesColors.orange, borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 12),
          Expanded(child: Text(place?.label ?? hint, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700,
              color: place == null ? RidesColors.muted : RidesColors.ink))),
          if (!isPickup && _dest != null && _distanceKm > 0)
            Text('${_distanceKm.toStringAsFixed(_distanceKm < 10 ? 1 : 0)} km', style: RidesText.muted),
        ]),
      ),
    );
  }

  Widget _fareRow() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
      decoration: BoxDecoration(color: const Color(0xFFF2EDE8), borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        Text(AppConstants.currencySymbol, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: RidesColors.muted)),
        const SizedBox(width: 8),
        Expanded(child: _quoting
          ? const Text('Getting fare…', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: RidesColors.muted))
          : Text(_officialCents > 0 ? '${(_officialCents / 100).round()}' : (_dest == null ? 'Set your route first' : 'You name it next'),
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800,
                color: _officialCents > 0 ? RidesColors.ink : RidesColors.muted))),
        _payChip('Cash', 'cash'),
        const SizedBox(width: 6),
        _payChip('Card', 'card'),
        const SizedBox(width: 6),
        _payChip('Wallet', 'wallet'),
      ]),
    );
  }

  Widget _payChip(String label, String key) {
    final sel = _pay == key;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => setState(() => _pay = key),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: sel ? RidesColors.orange : Colors.white,
          borderRadius: BorderRadius.circular(12)),
        child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700,
          color: sel ? Colors.white : RidesColors.muted)),
      ),
    );
  }

  Widget _softRow(IconData i, String label, VoidCallback onTap) => InkWell(
    borderRadius: BorderRadius.circular(16), onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(color: const Color(0xFFF2EDE8), borderRadius: BorderRadius.circular(16)),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(i, size: 18, color: RidesColors.ink), const SizedBox(width: 8),
        Text(label, style: const TextStyle(fontWeight: FontWeight.w700, color: RidesColors.ink)),
      ])));
}

class _CarDot extends StatelessWidget {
  const _CarDot();
  @override
  Widget build(BuildContext context) => Container(
    width: 42, height: 42,
    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
    child: const Icon(Icons.local_taxi, size: 22, color: RidesColors.ink));
}

// ── "Enter your route" (mockup 340) ─────────────────────────────────────────
class _RouteEntrySheet extends StatefulWidget {
  final String title, originLabel;
  final _Place? from;
  const _RouteEntrySheet({required this.title, required this.originLabel, this.from});
  @override
  State<_RouteEntrySheet> createState() => _RouteEntrySheetState();
}

class _RouteEntrySheetState extends State<_RouteEntrySheet> {
  final _ctrl = TextEditingController();
  Timer? _debounce;
  List<_Place> _results = const [];
  bool _searching = false;

  void _onChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () async {
      setState(() => _searching = true);
      final r = await _searchPlaces(v);
      if (mounted) setState(() { _results = r; _searching = false; });
    });
  }

  @override
  void dispose() { _debounce?.cancel(); _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final navBottom = MediaQuery.of(context).padding.bottom;
    final kb = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: kb),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.85,
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 18, 20, 12 + navBottom),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(widget.title, style: RidesText.h2)),
              _close(),
            ]),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
              decoration: BoxDecoration(color: const Color(0xFFF2EDE8), borderRadius: BorderRadius.circular(16)),
              child: Row(children: [
                const Icon(Icons.circle, size: 14, color: RidesColors.green),
                const SizedBox(width: 12),
                Expanded(child: Text(widget.originLabel, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: RidesColors.ink))),
              ]),
            ),
            const SizedBox(height: 10),
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: RidesColors.orange, width: 2)),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(children: [
                Container(width: 14, height: 14, decoration: BoxDecoration(
                  color: RidesColors.orange, borderRadius: BorderRadius.circular(3))),
                const SizedBox(width: 12),
                Expanded(child: TextField(
                  controller: _ctrl, autofocus: true, onChanged: _onChanged,
                  textInputAction: TextInputAction.search,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: RidesColors.ink),
                  decoration: const InputDecoration(
                    hintText: 'Where to?', border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(vertical: 16)),
                )),
              ]),
            ),
            const SizedBox(height: 16),
            if (_searching) const Padding(padding: EdgeInsets.all(8),
              child: Center(child: CircularProgressIndicator(color: RidesColors.orange))),
            Expanded(child: _results.isEmpty && !_searching && _ctrl.text.trim().length >= 2
              ? Center(child: Text('No results. Try a different spelling.', style: RidesText.muted))
              : ListView.separated(
                  itemCount: _results.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final p = _results[i];
                    final km = widget.from == null ? null
                      : _haversineKm(widget.from!.lat, widget.from!.lng, p.lat, p.lng);
                    final parts = p.label.split(',');
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.location_on_outlined, color: RidesColors.muted),
                      title: Text(parts.first.trim(),
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800, color: RidesColors.ink)),
                      subtitle: parts.length > 1 ? Text(parts.sublist(1).take(2).join(',').trim(),
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: RidesText.muted) : null,
                      trailing: km == null ? null : Text('${km.toStringAsFixed(km < 10 ? 1 : 0)} km', style: RidesText.muted),
                      onTap: () => Navigator.of(context).pop(_Place(p.lat, p.lng, parts.first.trim())),
                    );
                  },
                )),
          ]),
        ),
      ),
    );
  }

  Widget _close() => Material(
    color: const Color(0xFFF2EDE8), shape: const CircleBorder(),
    child: InkWell(customBorder: const CircleBorder(), onTap: () => Navigator.of(context).pop(),
      child: const SizedBox(width: 44, height: 44, child: Icon(Icons.close, color: RidesColors.ink))));
}
