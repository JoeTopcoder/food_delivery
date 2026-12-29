// HotBite Rides — passenger home (redesigned to match the approved mockups).
//
// A stylised street backdrop with a "HotBite Rides" chip + Safety button, then
// a white sheet: "Where are you going?", a place field, three big mode tiles
// (Ride now / Parish to parish / Airport or later) and saved places.
//
// Saved places launch the real bidding flow (/rides/offer) using current GPS as
// pickup. The place field and Parish/Airport tiles open the existing map picker
// (/rides/booking) for now — the dedicated Parish & Airport screens come next.

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:food_driver/providers/auth_user/auth_provider.dart';
import '../../theme/rides_ui.dart';
import 'ride_safety.dart';

class _Place {
  final String name, sub;
  final double lat, lng;
  final IconData icon;
  final String km;
  const _Place(this.name, this.sub, this.lat, this.lng, this.icon, this.km);
}

const _saved = <_Place>[
  _Place('UWI Mona', 'Mona Road, Kingston 7', 18.0059, -76.7466, Icons.school_rounded, '8 km'),
  _Place('New Kingston', 'Knutsford Boulevard', 18.0098, -76.7890, Icons.apartment_rounded, '3 km'),
  _Place('Home', 'Kingston 6', 18.0280, -76.7760, Icons.home_rounded, '5 km'),
];

// Half Way Tree — fallback pickup when GPS is unavailable.
const _fallbackLat = 18.0115, _fallbackLng = -76.7975;

class RidesPassengerHome extends ConsumerStatefulWidget {
  const RidesPassengerHome({super.key});
  @override
  ConsumerState<RidesPassengerHome> createState() => _RidesPassengerHomeState();
}

class _RidesPassengerHomeState extends ConsumerState<RidesPassengerHome> {
  Future<({double lat, double lng})> _pickup() async {
    try {
      if (await Geolocator.isLocationServiceEnabled()) {
        var p = await Geolocator.checkPermission();
        if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
        if (p != LocationPermission.denied && p != LocationPermission.deniedForever) {
          final pos = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(accuracy: LocationAccuracy.high));
          return (lat: pos.latitude, lng: pos.longitude);
        }
      }
    } catch (_) {/* fall through */}
    return (lat: _fallbackLat, lng: _fallbackLng);
  }

  Future<void> _goOffer(_Place dest) async {
    final pk = await _pickup();
    if (!mounted) return;
    Navigator.pushNamed(context, '/rides/offer', arguments: {
      'pickupLat': pk.lat, 'pickupLng': pk.lng,
      'destLat': dest.lat, 'destLng': dest.lng,
      'pickupAddress': 'Current location', 'destAddress': dest.name,
      'areaId': 'kingston', 'rideType': 'city',
    });
  }

  void _picker() => Navigator.pushNamed(context, '/rides/booking');

  void _openMyRides() {
    final uid = ref.read(currentUserIdProvider) ?? '';
    Navigator.pushNamed(context, '/rides/history', arguments: uid);
  }

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top;
    final h = MediaQuery.of(context).size.height;
    return Scaffold(
      backgroundColor: RidesColors.cream,
      body: Stack(children: [
        // Map backdrop (top portion).
        SizedBox(
          height: h * 0.46,
          width: double.infinity,
          child: const RidesMapBackdrop(
            origin: Offset(0.4, 0.5),
            car: Offset(0.78, 0.28),
          ),
        ),
        // Header chips.
        Positioned(
          top: topPad + 12, left: 20, right: 20,
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22)),
              child: const Text('HotBite Rides', style: TextStyle(fontWeight: FontWeight.w800, color: RidesColors.ink)),
            ),
            Material(
              color: RidesColors.green,
              borderRadius: BorderRadius.circular(22),
              child: InkWell(
                borderRadius: BorderRadius.circular(22),
                onTap: () => showRideSafetySheet(context, rideId: null, allowShare: false),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                  child: Text('Safety', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                ),
              ),
            ),
          ]),
        ),
        // Bottom sheet.
        Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              color: RidesColors.cream,
              borderRadius: BorderRadius.vertical(top: Radius.circular(34)),
            ),
            padding: EdgeInsets.fromLTRB(20, 26, 20, 16 + MediaQuery.of(context).padding.bottom),
            margin: EdgeInsets.only(top: h * 0.40),
            child: SingleChildScrollView(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const Expanded(child: Text('Where are you going?', style: RidesText.h1)),
                    InkWell(
                      borderRadius: BorderRadius.circular(22),
                      onTap: _openMyRides,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        decoration: BoxDecoration(
                          color: RidesColors.peach,
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: const [
                          Icon(Icons.receipt_long_rounded, size: 18, color: RidesColors.ink),
                          SizedBox(width: 6),
                          Text('My rides', style: TextStyle(fontWeight: FontWeight.w800, color: RidesColors.ink)),
                        ]),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                // Place field.
                GestureDetector(
                  onTap: _picker,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
                    decoration: BoxDecoration(
                      color: RidesColors.peach,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: RidesColors.orange, width: 1.5),
                    ),
                    child: Row(children: const [
                      Icon(Icons.circle, size: 14, color: RidesColors.orange),
                      SizedBox(width: 12),
                      Text('Enter a place', style: TextStyle(fontSize: 16, color: RidesColors.muted)),
                    ]),
                  ),
                ),
                const SizedBox(height: 16),
                // Mode tiles.
                SizedBox(
                  height: 128,
                  child: Row(children: [
                    _modeTile('Ride now', Icons.directions_car_rounded, RidesColors.orange, Colors.white, _picker),
                    const SizedBox(width: 12),
                    _modeTile('Parish to\nparish', Icons.terrain_rounded, RidesColors.green, Colors.white, _picker),
                    const SizedBox(width: 12),
                    _modeTile('Airport\nor later', Icons.flight_rounded, RidesColors.airport, RidesColors.ink, _picker),
                  ]),
                ),
                const SizedBox(height: 18),
                for (final p in _saved) _savedRow(p),
              ]),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _modeTile(String label, IconData icon, Color bg, Color fg, VoidCallback onTap) => Expanded(
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text(label, style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: fg)),
                Align(alignment: Alignment.bottomRight, child: Icon(icon, size: 34, color: fg)),
              ]),
            ),
          ),
        ),
      );

  Widget _savedRow(_Place p) => InkWell(
        onTap: () => _goOffer(p),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(children: [
            Container(
              width: 46, height: 46,
              decoration: const BoxDecoration(color: RidesColors.peach, shape: BoxShape.circle),
              child: Icon(p.icon, color: RidesColors.ink),
            ),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.name, style: RidesText.title),
              Text(p.sub, style: RidesText.muted),
            ])),
            Text(p.km, style: RidesText.muted),
          ]),
        ),
      );
}
