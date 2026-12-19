import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

/// The §3 carrier dial-in route for the no-mobile-data fallback: the rider dials
/// a HotBite relay number and enters this order-scoped PIN. Agora's inbound
/// call-lookup validates it server-side and bridges the call privately.
class DialInRoute {
  final String orderId;
  final String relayNumber;
  final String pin;
  final DateTime expiresAt;

  const DialInRoute({
    required this.orderId,
    required this.relayNumber,
    required this.pin,
    required this.expiresAt,
  });

  bool get isValid =>
      relayNumber.isNotEmpty &&
      pin.isNotEmpty &&
      DateTime.now().isBefore(expiresAt);

  Map<String, dynamic> toJson() => {
        'order_id': orderId,
        'relay_number': relayNumber,
        'pin': pin,
        'expires_at': expiresAt.toIso8601String(),
      };

  static DialInRoute? fromJson(Map<String, dynamic> j) {
    final relay = j['relay_number'] as String?;
    final pin = j['pin'] as String?;
    final exp = DateTime.tryParse((j['expires_at'] ?? '').toString());
    if (relay == null || pin == null || exp == null) return null;
    return DialInRoute(
      orderId: (j['order_id'] ?? '').toString(),
      relayNumber: relay,
      pin: pin,
      expiresAt: exp,
    );
  }
}

/// Fetches a dial-in route WHILE ONLINE and caches it locally, so the rider can
/// still reach the customer over carrier voice when they have no mobile data.
/// The server rejects revoked/expired routes even if a device still has one
/// cached, so caching is safe.
class DialInRouteService {
  final SupabaseClient _client;
  DialInRouteService(this._client);

  static const _prefix = 'cf_dialin_route_';

  String _key(String orderId) => '$_prefix$orderId';

  /// Issue + cache a route for an assigned order. Call while the app has data
  /// (e.g. on order assignment). No-op/null when the feature is off or the
  /// rider isn't authorized. Never returns the customer's number.
  Future<DialInRoute?> fetchAndCache(String orderId) async {
    try {
      final res = await _client
          .rpc('cf_issue_dialin_route', params: {'p_order_id': orderId});
      if (res is! Map || res['ok'] != true) return null;
      final relay = res['relay_number'] as String?;
      final pin = res['pin'] as String?;
      final exp = DateTime.tryParse((res['expires_at'] ?? '').toString());
      if (relay == null || relay.isEmpty || pin == null || exp == null) {
        // Route issued but no relay number provisioned yet — nothing to cache.
        return null;
      }
      final route = DialInRoute(
        orderId: orderId, relayNumber: relay, pin: pin, expiresAt: exp);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key(orderId), jsonEncode(route.toJson()));
      return route;
    } catch (e) {
      if (kDebugMode) debugPrint('DialInRouteService.fetchAndCache: $e');
      return null;
    }
  }

  /// Read a cached route (for the no-data path). Returns null if missing/expired
  /// — and clears an expired entry.
  Future<DialInRoute?> getCached(String orderId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key(orderId));
      if (raw == null) return null;
      final route = DialInRoute.fromJson(
          jsonDecode(raw) as Map<String, dynamic>);
      if (route == null || !route.isValid) {
        await prefs.remove(_key(orderId));
        return null;
      }
      return route;
    } catch (_) {
      return null;
    }
  }

  /// Clear the cached route for an order (assignment ended / delivered).
  Future<void> clear(String orderId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key(orderId));
  }

  /// Clear ALL cached routes (sign-out).
  Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    for (final k in prefs.getKeys().where((k) => k.startsWith(_prefix))) {
      await prefs.remove(k);
    }
  }

  /// Open the native dialer to the relay number. Works without a backend
  /// request — the rider enters the PIN when prompted. Returns false if no
  /// valid route / dialer available.
  Future<bool> dial(DialInRoute route) async {
    if (!route.isValid) return false;
    final uri = Uri(scheme: 'tel', path: route.relayNumber);
    try {
      if (await canLaunchUrl(uri)) {
        return await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      if (kDebugMode) debugPrint('DialInRouteService.dial: $e');
    }
    return false;
  }
}
