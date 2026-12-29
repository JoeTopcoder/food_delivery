// HotBite Rides — SAFETY controls (new bidding model).
//
//   RideSafetyButton  : red shield IconButton for an active-ride app bar.
//   showRideSafetySheet : bottom sheet with SOS (raise_sos + dial 119),
//                      Share trip (create_ride_share → shareable link), and
//                      a jump to Trusted contacts.
//   TrustedContactsScreen : add / list / remove up to 5 trusted contacts
//                      (add/list/remove_trusted_contact RPCs).
//
// Backed by migration 20261227_rides_13_safety.sql. SOS works with or without
// a ride id. Jamaica emergency number is 119 (Police).

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:food_driver/config/supabase_config.dart';
import 'package:food_driver/config/app_constants.dart';

const _kRed = Color(0xFFD92D20);
String _clean(Object e) => e.toString().replaceFirst(RegExp(r'^.*?:\s*'), '');

// ═══════════════════════ app-bar button ═════════════════════════════════════
class RideSafetyButton extends StatelessWidget {
  /// Active ride id, or null to allow SOS without a ride.
  final String? rideId;

  /// Only the passenger (ride owner) can create a share link; hide it for the
  /// driver, whose create_ride_share call would be rejected as not_your_ride.
  final bool allowShare;
  const RideSafetyButton({super.key, this.rideId, this.allowShare = true});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Safety',
        icon: const Icon(Icons.shield_rounded, color: Colors.white),
        onPressed: () => showRideSafetySheet(context, rideId: rideId, allowShare: allowShare),
      );
}

void showRideSafetySheet(BuildContext context, {String? rideId, bool allowShare = true}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _SafetySheet(rideId: rideId, allowShare: allowShare),
  );
}

class _SafetySheet extends StatefulWidget {
  final String? rideId;
  final bool allowShare;
  const _SafetySheet({this.rideId, this.allowShare = true});
  @override
  State<_SafetySheet> createState() => _SafetySheetState();
}

class _SafetySheetState extends State<_SafetySheet> {
  final _sb = SupabaseConfig.client;
  bool _busy = false;

  void _snack(String m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  Future<Position?> _position() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
      if (p == LocationPermission.denied || p == LocationPermission.deniedForever) return null;
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _sos() async {
    setState(() => _busy = true);
    try {
      final pos = await _position();
      await _sb.rpc('raise_sos', params: {
        'p_ride_id': widget.rideId,
        'p_lat': pos?.latitude,
        'p_lng': pos?.longitude,
        'p_called_emergency': true,
        'p_note': null,
      });
    } catch (e) {
      _snack('Alert logged with an error: ${_clean(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    // Always place the call, even if logging failed.
    final uri = Uri(scheme: 'tel', path: '119');
    if (await canLaunchUrl(uri)) await launchUrl(uri);
  }

  Future<void> _shareTrip() async {
    if (widget.rideId == null) {
      _snack('No active ride to share.');
      return;
    }
    setState(() => _busy = true);
    try {
      final token = await _sb.rpc('create_ride_share', params: {'p_ride_id': widget.rideId});
      final link = '${AppConstants.appBaseUrl}/t/$token';
      final msg = 'Follow my HotBite ride in real time (link valid 6 hours): $link';
      if (mounted) Navigator.pop(context);
      await SharePlus.instance.share(ShareParams(text: msg));
    } catch (e) {
      _snack(_clean(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final navBottom = MediaQuery.of(context).padding.bottom;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 14, 20, 24 + navBottom),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 40, height: 4, decoration: BoxDecoration(
          color: Colors.grey[300], borderRadius: BorderRadius.circular(2))),
        const SizedBox(height: 16),
        const Icon(Icons.shield_rounded, color: _kRed, size: 36),
        const SizedBox(height: 8),
        const Text('Safety', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text('If you feel unsafe, call the police and alert HotBite.',
            textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: Colors.grey[700])),
        const SizedBox(height: 18),
        _tile(
          icon: Icons.sos_rounded, color: _kRed,
          label: 'Emergency SOS — call Police (119)',
          subtitle: 'Alerts HotBite with your location and dials 119',
          onTap: _busy ? null : _sos,
        ),
        if (widget.allowShare) ...[
          const SizedBox(height: 10),
          _tile(
            icon: Icons.share_location_rounded, color: const Color(0xFF0E7C5A),
            label: 'Share my trip',
            subtitle: 'Send a live tracking link to someone you trust',
            onTap: _busy ? null : _shareTrip,
          ),
        ],
        const SizedBox(height: 10),
        _tile(
          icon: Icons.contacts_rounded, color: const Color(0xFF1E40AF),
          label: 'Trusted contacts',
          subtitle: 'Manage who gets alerted',
          onTap: _busy ? null : () {
            Navigator.pop(context);
            Navigator.of(context).pushNamed('/rides/trusted-contacts');
          },
        ),
      ]),
    );
  }

  Widget _tile({
    required IconData icon,
    required Color color,
    required String label,
    required String subtitle,
    VoidCallback? onTap,
  }) =>
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color.withValues(alpha: 0.2)),
          ),
          child: Row(children: [
            Container(width: 40, height: 40, decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1), shape: BoxShape.circle),
              child: Icon(icon, color: color, size: 20)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: color)),
              Text(subtitle, style: TextStyle(fontSize: 11, color: Colors.grey[700])),
            ])),
            Icon(Icons.chevron_right_rounded, color: color.withValues(alpha: 0.5)),
          ]),
        ),
      );
}

// ═══════════════════════ trusted contacts screen ════════════════════════════
class TrustedContactsScreen extends ConsumerStatefulWidget {
  const TrustedContactsScreen({super.key});
  @override
  ConsumerState<TrustedContactsScreen> createState() => _TrustedContactsScreenState();
}

class _TrustedContactsScreenState extends ConsumerState<TrustedContactsScreen> {
  final _sb = SupabaseConfig.client;
  List<Map<String, dynamic>> _contacts = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final rows = await _sb.rpc('list_trusted_contacts');
      if (mounted) setState(() { _contacts = List<Map<String, dynamic>>.from(rows as List); _loading = false; });
    } catch (e) {
      if (mounted) setState(() => _loading = false);
      _snack(_clean(e));
    }
  }

  Future<void> _remove(String id) async {
    try {
      await _sb.rpc('remove_trusted_contact', params: {'p_contact_id': id});
      await _load();
    } catch (e) { _snack(_clean(e)); }
  }

  Future<void> _add() async {
    final result = await showModalBottomSheet<Map<String, String>>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => const _AddContactSheet(),
    );
    if (result == null) return;
    try {
      await _sb.rpc('add_trusted_contact', params: {
        'p_name': result['name'],
        'p_phone': result['phone'],
        'p_relationship': result['relationship'],
      });
      await _load();
    } catch (e) {
      _snack(_clean(e).contains('limit_reached')
          ? 'You can save up to 5 trusted contacts.'
          : _clean(e));
    }
  }

  void _snack(String m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Trusted contacts'),
        backgroundColor: const Color(0xFF0E7C5A), foregroundColor: Colors.white,
      ),
      floatingActionButton: _contacts.length >= 5
          ? null
          : FloatingActionButton.extended(
              backgroundColor: const Color(0xFF0E7C5A),
              onPressed: _add,
              icon: const Icon(Icons.add), label: const Text('Add'),
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF0E7C5A)))
          : _contacts.isEmpty
              ? const Center(child: Padding(padding: EdgeInsets.all(24),
                  child: Text('Add people who should be alerted and can follow your trips.',
                      textAlign: TextAlign.center, style: TextStyle(color: Colors.black54))))
              : ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: _contacts.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, i) {
                    final c = _contacts[i];
                    final rel = c['relationship'];
                    return Card(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      child: ListTile(
                        leading: const CircleAvatar(
                          backgroundColor: Color(0xFF0E7C5A),
                          child: Icon(Icons.person, color: Colors.white)),
                        title: Text('${c['name']}'),
                        subtitle: Text([c['phone'], if (rel != null) rel].join(' · ')),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline, color: _kRed),
                          onPressed: () => _remove('${c['id']}'),
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}

class _AddContactSheet extends StatefulWidget {
  const _AddContactSheet();
  @override
  State<_AddContactSheet> createState() => _AddContactSheetState();
}

class _AddContactSheetState extends State<_AddContactSheet> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _rel = TextEditingController();

  @override
  void dispose() { _name.dispose(); _phone.dispose(); _rel.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final viewInsets = MediaQuery.of(context).viewInsets.bottom;
    final navBottom = MediaQuery.of(context).padding.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 16 + viewInsets + navBottom),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(
          color: Colors.grey[300], borderRadius: BorderRadius.circular(2)))),
        const SizedBox(height: 16),
        const Text('Add trusted contact', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 16),
        TextField(controller: _name, textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Name', border: OutlineInputBorder())),
        const SizedBox(height: 12),
        TextField(controller: _phone, keyboardType: TextInputType.phone,
          decoration: const InputDecoration(labelText: 'Phone', border: OutlineInputBorder())),
        const SizedBox(height: 12),
        TextField(controller: _rel,
          decoration: const InputDecoration(labelText: 'Relationship (optional)', border: OutlineInputBorder())),
        const SizedBox(height: 20),
        SizedBox(height: 50, child: FilledButton(
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFF0E7C5A)),
          onPressed: () {
            final name = _name.text.trim();
            final phone = _phone.text.trim();
            if (name.isEmpty || phone.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Name and phone are required')));
              return;
            }
            Navigator.pop(context, {
              'name': name, 'phone': phone,
              'relationship': _rel.text.trim(),
            });
          },
          child: const Text('Save'),
        )),
      ]),
    );
  }
}
