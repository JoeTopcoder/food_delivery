// HotBite Rides — DRIVER active-trip lifecycle (new bidding model).
//
// Status-driven: driver_assigned → "I've arrived" (mark_arrived) → enter the
// passenger's 4-digit code to start (start_ride, 5-strike lock) → "Complete"
// (complete_ride; for CARD also captures the Stripe hold via stripe/ride) →
// settlement summary. No-show available once the free-wait window elapses
// (the server enforces the window). Reads the ride via rides_driver_current_ride.

import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:food_driver/config/supabase_config.dart';
import 'package:food_driver/config/app_constants.dart';
import '../customer/ride_safety.dart';

const _kPurple = Color(0xFF155EEF);
String _money(num cents) => '${AppConstants.currencySymbol}${(cents / 100).toStringAsFixed(0)}';

class DriverTripScreen extends ConsumerStatefulWidget {
  final String rideId;
  const DriverTripScreen({super.key, required this.rideId});
  @override
  ConsumerState<DriverTripScreen> createState() => _DriverTripScreenState();
}

class _DriverTripScreenState extends ConsumerState<DriverTripScreen> {
  final _sb = SupabaseConfig.client;
  Map<String, dynamic>? _ride;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  final _codeCtrl = TextEditingController();
  int? _attemptsLeft;
  Timer? _poll;
  Timer? _locPush;
  bool _pushing = false;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 6), (_) => _load(silent: true));
    _pushLocation();
    _locPush = Timer.periodic(const Duration(seconds: 10), (_) => _pushLocation());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _locPush?.cancel();
    _codeCtrl.dispose();
    super.dispose();
  }

  /// Post the driver's position so the passenger can follow the trip.
  /// Appends a ride_track_points row only while the ride is active (enforced
  /// server-side); best-effort — failures are silent.
  Future<void> _pushLocation() async {
    if (_pushing) return;
    _pushing = true;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return;
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return;
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      await _sb.rpc('rides_push_location', params: {
        'p_lat': pos.latitude, 'p_lng': pos.longitude, 'p_ride_id': widget.rideId,
      });
    } catch (_) {
      // best-effort; ignore
    } finally {
      _pushing = false;
    }
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final rows = await _sb.rpc('rides_driver_current_ride');
      final list = List<Map<String, dynamic>>.from(rows as List);
      if (mounted) {
        setState(() {
          _ride = list.isNotEmpty ? list.first : null;
          _loading = false;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() { _loading = false; _error = _clean(e); });
    }
  }

  Future<void> _rpc(String fn, [Map<String, dynamic>? args]) async {
    setState(() => _busy = true);
    try {
      await _sb.rpc(fn, params: args);
      await _load(silent: true);
    } catch (e) {
      _snack(_clean(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _start() async {
    final code = _codeCtrl.text.trim();
    if (code.length != 4) { _snack('Enter the 4-digit code'); return; }
    setState(() => _busy = true);
    try {
      final res = await _sb.rpc('start_ride', params: {'p_ride_id': widget.rideId, 'p_code': code});
      final row = (res is List && res.isNotEmpty) ? res.first as Map : res as Map;
      if (row['ok'] == true) {
        _codeCtrl.clear();
        await _load(silent: true);
      } else {
        setState(() => _attemptsLeft = row['attempts_left'] as int?);
        _snack(row['reason'] == 'code_locked'
            ? 'Code locked — ask the passenger to refresh it'
            : 'Wrong code · ${row['attempts_left']} tries left');
      }
    } catch (e) {
      _snack(_clean(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _complete() async {
    setState(() => _busy = true);
    try {
      await _sb.rpc('complete_ride', params: {'p_ride_id': widget.rideId});
      // Card rides: capture the hold + settle via the edge function.
      if ('${_ride?['payment_method']}' == 'card') {
        try {
          await _sb.functions.invoke('stripe/ride', body: {'action': 'capture', 'rideId': widget.rideId});
        } catch (e) {
          _snack('Trip completed, but card capture needs a retry: ${_clean(e)}');
        }
      }
      await _load(silent: true);
    } catch (e) {
      _snack(_clean(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _noShow() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Report no-show?'),
        content: const Text('Only after you have waited and tried to reach the passenger.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () => Navigator.pop(c, true), child: const Text('No-show')),
        ],
      ),
    );
    if (ok == true) await _rpc('mark_no_show', {'p_ride_id': widget.rideId});
  }

  Future<void> _cancel() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Cancel this ride?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep')),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: Colors.red),
              onPressed: () => Navigator.pop(c, true), child: const Text('Cancel ride')),
        ],
      ),
    );
    if (ok == true) await _rpc('cancel_ride', {'p_ride_id': widget.rideId, 'p_reason': 'driver cancelled'});
  }

  String _clean(Object e) => e.toString().replaceFirst(RegExp(r'^.*?:\s*'), '');
  void _snack(String m) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m))); }

  @override
  Widget build(BuildContext context) {
    final navBottom = MediaQuery.of(context).padding.bottom;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Your trip', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: _kPurple, foregroundColor: Colors.white,
        actions: [RideSafetyButton(rideId: widget.rideId, allowShare: false)],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: _kPurple))
          : _ride == null
              ? Center(child: Text(_error ?? 'No active trip', style: const TextStyle(color: Colors.black54)))
              : _body(navBottom),
    );
  }

  Widget _body(double navBottom) {
    final r = _ride!;
    final status = '${r['ride_status']}';
    final pay = '${r['payment_method']}'.toUpperCase();
    final fareCents = ((r['final_fare'] ?? 0) as num) * 100;

    return ListView(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 24 + navBottom),
      children: [
        // Passenger + fare
        Card(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const CircleAvatar(backgroundColor: _kPurple, child: Icon(Icons.person, color: Colors.white)),
                const SizedBox(width: 12),
                Expanded(child: Text('${r['passenger_name'] ?? 'Passenger'}',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
                Text(_money(fareCents), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18, color: _kPurple)),
              ]),
              const SizedBox(height: 4),
              Text('$pay · ${status.replaceAll('_', ' ')}', style: const TextStyle(color: Colors.black54, fontSize: 12)),
              if ((r['passenger_phone'] ?? '').toString().isNotEmpty && status != 'ride_completed') ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: _kPurple, side: const BorderSide(color: _kPurple)),
                  icon: const Icon(Icons.phone, size: 18),
                  label: Text('Call ${r['passenger_phone']}'),
                  onPressed: () {},
                ),
              ],
            ]),
          ),
        ),
        const SizedBox(height: 12),
        _addrRow(Icons.my_location, 'Pickup', '${r['pickup_address'] ?? '—'}'),
        _addrRow(Icons.flag, 'Destination', '${r['destination_address'] ?? '—'}'),
        const SizedBox(height: 20),
        ..._actions(status),
      ],
    );
  }

  Widget _addrRow(IconData icon, String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 18, color: _kPurple),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(fontSize: 11, color: Colors.black54)),
            Text(value, style: const TextStyle(fontSize: 14)),
          ])),
        ]),
      );

  List<Widget> _actions(String status) {
    switch (status) {
      case 'driver_assigned':
      case 'driver_arriving':
        return [
          _primary('I\'ve arrived at pickup', () => _rpc('mark_arrived', {'p_ride_id': widget.rideId})),
          _secondary('Cancel ride', _cancel),
        ];
      case 'driver_arrived':
        return [
          const Text('Ask the passenger for their 4-digit code',
              style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 10),
          TextField(
            controller: _codeCtrl,
            keyboardType: TextInputType.number,
            maxLength: 4,
            style: const TextStyle(fontSize: 24, letterSpacing: 8),
            textAlign: TextAlign.center,
            decoration: InputDecoration(
              counterText: '',
              hintText: '----',
              errorText: _attemptsLeft != null && _attemptsLeft! > 0 ? '$_attemptsLeft tries left' : null,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          _primary('Start ride', _start),
          _secondary('Report no-show', _noShow),
        ];
      case 'ride_started':
        return [_primary('Complete ride', _complete)];
      case 'ride_completed':
        final comm = _ride?['commission_cents'];
        final earn = _ride?['driver_earnings_cents'];
        return [
          Card(
            color: const Color(0xFFE7F7EE),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(children: [
                const Icon(Icons.check_circle, color: Color(0xFF12B76A), size: 40),
                const SizedBox(height: 8),
                const Text('Trip completed', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                if (earn != null) ...[
                  const SizedBox(height: 8),
                  Text('You earn ${_money(earn as num)}', style: const TextStyle(fontSize: 15)),
                  if (comm != null)
                    Text('Platform commission ${_money(comm as num)}',
                        style: const TextStyle(fontSize: 12, color: Colors.black54)),
                ],
              ]),
            ),
          ),
          const SizedBox(height: 12),
          _primary('Done', () => Navigator.of(context).pop()),
        ];
      case 'cancelled':
        return [
          const Text('This ride was cancelled.', style: TextStyle(color: Colors.red)),
          const SizedBox(height: 12),
          _primary('Back', () => Navigator.of(context).pop()),
        ];
      default:
        return [Text('Status: $status')];
    }
  }

  Widget _primary(String label, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: SizedBox(
          width: double.infinity, height: 52,
          child: FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _kPurple),
            onPressed: _busy ? null : onTap,
            child: _busy
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : Text(label, style: const TextStyle(fontSize: 16)),
          ),
        ),
      );

  Widget _secondary(String label, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: SizedBox(
          width: double.infinity,
          child: TextButton(onPressed: _busy ? null : onTap,
              child: Text(label, style: const TextStyle(color: Colors.black54))),
        ),
      );
}
