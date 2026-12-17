import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart' as riverpod_pkg;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../services/admin/admin_service.dart';
import '../../services/notifications/notification_service.dart';
import '../../config/supabase_config.dart';
import '../../utils/app_logger.dart';
import '../../models/user/user_model.dart' as user_models;
import '../../models/catalog/restaurant_model.dart';
import '../../models/driver/driver_model.dart';

/// Admin service provider
final adminServiceProvider = riverpod_pkg.Provider<AdminService>((ref) {
  final supabase = Supabase.instance.client;
  return AdminService(supabase);
});

// ==================== USER PROVIDERS ====================

/// All users provider
final allUsersProvider =
    riverpod_pkg.FutureProvider.autoDispose.family<
      List<user_models.User>,
      (int offset, int limit)
    >((ref, params) async {
      final adminService = ref.watch(adminServiceProvider);
      final (offset, limit) = params;
      return adminService.getAllUsers(offset: offset, limit: limit);
    });

/// Each user's address for the admin list: their default saved address (falling
/// back to the newest). One query, reduced to one address per user_id.
final userDefaultAddressesProvider =
    riverpod_pkg.FutureProvider.autoDispose<Map<String, String>>((ref) async {
  final rows = await SupabaseConfig.client
      .from('user_addresses')
      .select('user_id, address, is_default, created_at')
      .order('is_default', ascending: false)
      .order('created_at', ascending: false);
  final map = <String, String>{};
  for (final r in (rows as List)) {
    final uid = r['user_id'] as String?;
    final addr = (r['address'] as String?)?.trim();
    if (uid == null || addr == null || addr.isEmpty) continue;
    // First row per user wins (default first, then newest).
    map.putIfAbsent(uid, () => addr);
  }
  return map;
});

/// A customer's saved addresses, for the admin user-details view — default
/// first, then newest. Each row carries the full address text plus coordinates
/// (when the customer geocoded it) so admin can navigate to it on a map.
final customerAddressesProvider = riverpod_pkg.FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>((ref, userId) async {
  final rows = await SupabaseConfig.client
      .from('user_addresses')
      .select('label, address, latitude, longitude, is_default, created_at')
      .eq('user_id', userId)
      .order('is_default', ascending: false)
      .order('created_at', ascending: false);
  return (rows as List)
      .map((r) => Map<String, dynamic>.from(r as Map))
      .toList();
});

/// A customer's current (server-synced) carts — food and/or grocery — for the
/// admin user view. Empty when the customer has nothing in any cart. Each row
/// carries `store_name` (looked up from restaurants) alongside
/// cart_type, items, item_count, created_at (cart started) and updated_at.
final customerCartProvider = riverpod_pkg.FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, String>((ref, userId) async {
  final rows = await SupabaseConfig.client
      .from('customer_carts')
      .select('cart_type, items, item_count, restaurant_id, created_at, updated_at')
      .eq('user_id', userId)
      .order('cart_type');
  final carts =
      (rows as List).map((r) => Map<String, dynamic>.from(r as Map)).toList();

  final storeIds = carts
      .map((c) => c['restaurant_id'] as String?)
      .whereType<String>()
      .toSet()
      .toList();
  if (storeIds.isNotEmpty) {
    try {
      final stores = await SupabaseConfig.client
          .from('restaurants')
          .select('id, name')
          .inFilter('id', storeIds);
      final names = {
        for (final s in stores as List)
          (s as Map)['id'] as String: (s['name'] ?? '').toString(),
      };
      for (final c in carts) {
        c['store_name'] = names[c['restaurant_id']];
      }
    } catch (_) {/* names are best-effort */}
  }
  return carts;
});

/// Users search provider
final userSearchProvider =
    riverpod_pkg.FutureProvider.autoDispose.family<List<user_models.User>, String>((
      ref,
      query,
    ) async {
      final adminService = ref.watch(adminServiceProvider);
      return adminService.searchUsers(query);
    });

/// Users by role provider
final usersByRoleProvider =
    riverpod_pkg.FutureProvider.autoDispose.family<List<user_models.User>, String>((
      ref,
      role,
    ) async {
      final adminService = ref.watch(adminServiceProvider);
      return adminService.getUsersByRole(role);
    });

/// User statistics provider
final userStatisticsProvider =
    riverpod_pkg.FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
      final adminService = ref.watch(adminServiceProvider);
      return adminService.getUserStatistics();
    });

/// Which users have a card on file (and which of those are verified), so the
/// admin user list can show a "Card" / "No card" chip per user. saved_cards is
/// owner-only under RLS, so this goes through the SECURITY DEFINER
/// `admin_users_with_cards` RPC. Returns (anyCard, verifiedCard) id sets.
final usersWithCardsProvider = riverpod_pkg.FutureProvider.autoDispose<
    ({Set<String> anyCard, Set<String> verified})>((ref) async {
  try {
    final res = await SupabaseConfig.client.rpc('admin_users_with_cards');
    final map = (res as Map).cast<String, dynamic>();
    Set<String> toSet(dynamic v) =>
        ((v as List?) ?? const []).map((e) => e.toString()).toSet();
    return (anyCard: toSet(map['any']), verified: toSet(map['verified']));
  } catch (_) {
    return (anyCard: <String>{}, verified: <String>{});
  }
});

/// Which customers currently have items sitting in a server-synced cart (food
/// or grocery), so the admin user list can flag "In cart" per user — LIVE.
///
/// Backed by a Supabase Realtime stream on customer_carts (added to the
/// supabase_realtime publication in migration 20261212140000), so the chip
/// appears/disappears the moment a cart fills or empties, no refresh needed.
/// Realtime respects RLS: the `customer_carts_admin_read` (is_admin()) policy
/// lets admins see every cart. Emits the set of user_ids with a non-empty cart.
final usersWithCartsProvider =
    riverpod_pkg.StreamProvider.autoDispose<Set<String>>((ref) {
  return SupabaseConfig.client
      .from('customer_carts')
      .stream(primaryKey: ['user_id', 'cart_type']).map((rows) {
    final ids = <String>{};
    for (final r in rows) {
      final count = (r['item_count'] as num?)?.toInt() ?? 0;
      final uid = r['user_id']?.toString();
      if (count > 0 && uid != null) ids.add(uid);
    }
    return ids;
  });
});

/// Cash Flow data, keyed by the selected window + granularity.
typedef CashFlowArgs = ({DateTime from, DateTime to, String gran});
final cashFlowProvider = riverpod_pkg.FutureProvider.autoDispose
    .family<Map<String, dynamic>, CashFlowArgs>((ref, a) async {
  return ref
      .watch(adminServiceProvider)
      .getCashFlow(from: a.from, to: a.to, granularity: a.gran);
});

/// Platform breakdown (Android vs iOS vs Web) across the whole user base.
final platformBreakdownProvider =
    riverpod_pkg.FutureProvider.autoDispose<Map<String, int>>((ref) async {
      final adminService = ref.watch(adminServiceProvider);
      return adminService.getPlatformBreakdown();
    });

/// In-memory last-known super-admin result, keyed by user id. Survives provider
/// re-runs (it's autoDispose) so a brief backend hiccup can't flip the UI.
final Map<String, bool> _superAdminMemCache = {};

/// Read the last known super-admin value for [uid] — memory first, then the
/// persisted copy (survives app restarts). Null = never determined.
Future<bool?> _cachedSuperAdmin(String uid) async {
  if (_superAdminMemCache.containsKey(uid)) return _superAdminMemCache[uid];
  try {
    final prefs = await SharedPreferences.getInstance();
    final v = prefs.getBool('super_admin_$uid');
    if (v != null) _superAdminMemCache[uid] = v;
    return v;
  } catch (_) {
    return null;
  }
}

/// Persist a freshly confirmed super-admin value.
Future<void> _storeSuperAdmin(String uid, bool value) async {
  _superAdminMemCache[uid] = value;
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('super_admin_$uid', value);
  } catch (_) {/* cache is best-effort */}
}

/// Whether the signed-in admin is a SUPER admin (full dashboard) vs a regular
/// admin (restricted dashboard: orders, riders, restaurants, stores only).
///
/// STRICT RULE: a transient backend failure must NEVER change the user's role.
/// When the database is overloaded or briefly unreachable the RPC can time out
/// — the old code "failed closed" to `false`, which demoted a super admin to
/// the restricted admin dashboard (this actually happened during a DB outage).
/// Now we (1) retry a few times, and (2) on genuine failure fall back to the
/// LAST KNOWN value (persisted), never to `false`. This flag is only a UI
/// navigation gate anyway — real permissions are enforced server-side by RLS
/// and by each privileged RPC's own `is_super_admin` check — so keeping the
/// last known view on an outage is safe.
final adminIsSuperAdminProvider =
    riverpod_pkg.FutureProvider.autoDispose<bool>((ref) async {
  final uid = Supabase.instance.client.auth.currentUser?.id;
  if (uid == null) {
    // Not signed in yet — don't persist anything, don't assume a role.
    return false;
  }

  // Try a few times: a momentary hiccup (DB under load) must not demote anyone.
  for (var attempt = 0; attempt < 3; attempt++) {
    try {
      final res = await Supabase.instance.client
          .rpc('current_user_is_super_admin')
          .timeout(const Duration(seconds: 6));
      final isSuper = res == true;
      await _storeSuperAdmin(uid, isSuper); // remember the confirmed answer
      return isSuper;
    } catch (_) {
      if (attempt < 2) {
        await Future.delayed(Duration(milliseconds: 400 * (attempt + 1)));
      }
    }
  }

  // Backend unreachable after retries: KEEP the last known role rather than
  // demoting. Only if we've truly never confirmed this user do we show the
  // restricted view (first-ever load during an outage).
  final cached = await _cachedSuperAdmin(uid);
  if (cached != null) {
    AppLogger.warning(
      'current_user_is_super_admin unreachable — keeping last known '
      'super-admin=$cached (no role change on outage)',
    );
    return cached;
  }
  return false;
});

/// Count of orders still UNACTIONED (status 'pending') past the attention
/// threshold (5 minutes). Polls every 20s so the threshold crosses even without
/// a DB change. Drives the loud in-app order-attention alarm for admins.
final unactionedOrdersCountProvider =
    riverpod_pkg.StreamProvider.autoDispose<int>((ref) async* {
  final client = Supabase.instance.client;
  Future<int> fetch() async {
    try {
      final cutoff = DateTime.now()
          .toUtc()
          .subtract(const Duration(minutes: 5))
          .toIso8601String();
      final rows = await client
          .from('orders')
          .select('id')
          .eq('status', 'pending')
          .lt('ordered_at', cutoff);
      return (rows as List).length;
    } catch (_) {
      return 0;
    }
  }

  yield await fetch();
  await for (final _ in Stream<void>.periodic(const Duration(seconds: 20))) {
    yield await fetch();
  }
});

/// Live system-health summary for the super-admin overview strip.
/// Pulls the `admin_db_health()` RPC (connections + service signals) and the
/// `admin-lookup` edge function (`host_metrics`: host CPU/RAM/disk) in parallel.
/// Host metrics are allowed to fail softly (returns nulls for those fields).
final dbHealthSummaryProvider =
    riverpod_pkg.FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
  final client = Supabase.instance.client;
  Map<String, dynamic> host = {};
  final rpcFuture = client.rpc('admin_db_health');
  try {
    final res =
        await client.functions.invoke('admin-lookup', body: {'action': 'host_metrics'});
    if (res.data is Map) host = Map<String, dynamic>.from(res.data as Map);
  } catch (_) {
    host = {};
  }
  final rpc = Map<String, dynamic>.from(await rpcFuture as Map);
  return {'rpc': rpc, 'host': host};
});

/// Per-customer profile stats (wallet balance, order count/spend, last order)
/// for the admin user-details view.
final customerProfileProvider =
    riverpod_pkg.FutureProvider.autoDispose
        .family<Map<String, dynamic>, String>((ref, userId) async {
      final adminService = ref.watch(adminServiceProvider);
      return adminService.getCustomerProfile(userId);
    });

// ==================== RESTAURANT PROVIDERS ====================

/// All restaurants provider
final allRestaurantsAdminProvider =
    riverpod_pkg.FutureProvider.autoDispose.family<
      List<Restaurant>,
      (int offset, int limit)
    >((ref, params) async {
      final adminService = ref.watch(adminServiceProvider);
      final (offset, limit) = params;
      return adminService.getAllRestaurants(offset: offset, limit: limit);
    });

/// Pending restaurants provider
final pendingRestaurantsProvider =
    riverpod_pkg.FutureProvider.autoDispose<List<Restaurant>>((ref) async {
      final adminService = ref.watch(adminServiceProvider);
      return adminService.getPendingVerificationRestaurants();
    });

/// Rejected restaurants provider
final rejectedRestaurantsProvider =
    riverpod_pkg.FutureProvider.autoDispose<List<Restaurant>>((ref) async {
      final adminService = ref.watch(adminServiceProvider);
      return adminService.getRejectedRestaurants();
    });

/// Restaurant statistics provider
final restaurantStatisticsProvider =
    riverpod_pkg.FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
      final adminService = ref.watch(adminServiceProvider);
      return adminService.getRestaurantStatistics();
    });

// ==================== DRIVER PROVIDERS ====================

/// All drivers provider
final allDriversAdminProvider =
    riverpod_pkg.FutureProvider.autoDispose.family<List<Driver>, (int offset, int limit)>((
      ref,
      params,
    ) async {
      final adminService = ref.watch(adminServiceProvider);
      final (offset, limit) = params;
      return adminService.getAllDrivers(offset: offset, limit: limit);
    });

/// Pending drivers provider
final pendingDriversProvider = riverpod_pkg.FutureProvider.autoDispose<List<Driver>>((
  ref,
) async {
  final adminService = ref.watch(adminServiceProvider);
  return adminService.getPendingDrivers();
});

/// Approved drivers provider
final approvedDriversProvider = riverpod_pkg.FutureProvider.autoDispose<List<Driver>>((
  ref,
) async {
  final adminService = ref.watch(adminServiceProvider);
  return adminService.getApprovedDrivers();
});

/// Rejected drivers provider
final rejectedDriversProvider = riverpod_pkg.FutureProvider.autoDispose<List<Driver>>((
  ref,
) async {
  final adminService = ref.watch(adminServiceProvider);
  return adminService.getRejectedDrivers();
});

/// Driver statistics provider
final driverStatisticsProvider =
    riverpod_pkg.FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
      final adminService = ref.watch(adminServiceProvider);
      return adminService.getDriverStatistics();
    });

// ==================== ANALYTICS PROVIDERS ====================

// ==================== RESTAURANT ADS PROVIDERS ====================

/// All ads for a restaurant (admin view)
final restaurantAdsProvider =
    riverpod_pkg.FutureProvider.autoDispose.family<List<Map<String, dynamic>>, String?>((
      ref,
      restaurantId,
    ) async {
      final adminService = ref.watch(adminServiceProvider);
      return adminService.getRestaurantAds(restaurantId: restaurantId);
    });

/// Active ads for customer display
final activeAdsProvider =
    riverpod_pkg.FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
      final adminService = ref.watch(adminServiceProvider);
      return adminService.getActiveAds();
    });

/// Revenue statistics provider
final revenueStatisticsProvider =
    riverpod_pkg.FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
      final adminService = ref.watch(adminServiceProvider);
      return adminService.getRevenueStatistics();
    });

/// Order statistics provider
final orderStatisticsProvider =
    riverpod_pkg.FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
      final adminService = ref.watch(adminServiceProvider);
      return adminService.getOrderStatistics();
    });

/// Dashboard summary provider
final dashboardSummaryProvider =
    riverpod_pkg.FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
      final adminService = ref.watch(adminServiceProvider);
      return adminService.getDashboardSummary();
    });

/// Financial statistics provider
final financialStatisticsProvider =
    riverpod_pkg.FutureProvider.autoDispose<Map<String, dynamic>>((ref) async {
      final adminService = ref.watch(adminServiceProvider);
      return adminService.getFinancialStatistics();
    });

// ==================== DISPUTE PROVIDERS ====================

/// Pending disputes provider
final pendingDisputesProvider =
    riverpod_pkg.FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
      final adminService = ref.watch(adminServiceProvider);
      return adminService.getPendingDisputes();
    });

// ==================== REALTIME NOTIFICATIONS ====================

/// Watches the orders table via Supabase Realtime for any new orders.
/// Notifies admin in-app whenever a customer places an order.
/// Throttled to fire at most once per 2 s at peak order volume.
final adminNewOrderRealtimeProvider = riverpod_pkg.Provider.autoDispose<void>((
  ref,
) {
  DateTime? lastFire;

  final channel = SupabaseConfig.client.realtime.channel('admin_new_orders');

  channel.onPostgresChanges(
    event: PostgresChangeEvent.insert,
    schema: 'public',
    table: 'orders',
    callback: (payload) {
      final now = DateTime.now();
      if (lastFire != null && now.difference(lastFire!).inSeconds < 2) {
        return; // throttle — skip if fired within last 2 s
      }
      lastFire = now;

      final record = payload.newRecord;
      final orderId = record['id'] ?? '';
      final shortId = orderId.toString().length >= 8
          ? orderId.toString().substring(0, 8).toUpperCase()
          : orderId.toString().toUpperCase();
      final status = record['status'] as String?;

      AppLogger.info(
        'Admin Realtime: new order #$shortId placed (status: $status)',
      );
      NotificationService().showNotification(
        title: 'New Order Placed! 🛒',
        body: 'Order #$shortId has been placed by a customer.',
        data: {'type': 'new_order_admin', 'order_id': orderId.toString()},
      );
      ref.invalidate(dashboardSummaryProvider);
      ref.invalidate(orderStatisticsProvider);
      NotificationService.onNewOrderForAdmin?.call();
    },
  );

  channel.subscribe();

  ref.onDispose(() {
    channel.unsubscribe();
    AppLogger.info('Admin Realtime: admin_new_orders channel disposed');
  });
});

/// Watches drivers + restaurants tables for any INSERT/UPDATE so that the
/// "Needs Attention" pending counts on the dashboard refresh in real time.
final adminPendingRealtimeProvider = riverpod_pkg.Provider.autoDispose<void>((
  ref,
) {
  void onDriverChange(PostgresChangePayload payload) {
    AppLogger.info(
      'Admin Realtime: drivers table changed — refreshing pending',
    );
    ref.invalidate(dashboardSummaryProvider);
    ref.invalidate(pendingDriversProvider);
    ref.invalidate(approvedDriversProvider);
    ref.invalidate(rejectedDriversProvider);
    ref.invalidate(driverStatisticsProvider);
  }

  void onRestaurantChange(PostgresChangePayload payload) {
    AppLogger.info(
      'Admin Realtime: restaurants table changed — refreshing pending',
    );
    ref.invalidate(dashboardSummaryProvider);
    ref.invalidate(pendingRestaurantsProvider);
    ref.invalidate(restaurantStatisticsProvider);
  }

  final channel = SupabaseConfig.client
      .channel('admin_pending_attention')
      .onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'drivers',
        callback: onDriverChange,
      )
      .onPostgresChanges(
        event: PostgresChangeEvent.update,
        schema: 'public',
        table: 'drivers',
        callback: onDriverChange,
      )
      .onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'restaurants',
        callback: onRestaurantChange,
      )
      .onPostgresChanges(
        event: PostgresChangeEvent.update,
        schema: 'public',
        table: 'restaurants',
        callback: onRestaurantChange,
      )
      .subscribe();

  ref.onDispose(() {
    SupabaseConfig.client.removeChannel(channel);
    AppLogger.info('Admin Realtime: admin_pending_attention channel disposed');
  });
});
