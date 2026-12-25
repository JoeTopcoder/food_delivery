import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../config/supabase_config.dart';
import '../../models/money/refund_model.dart';
import '../../models/ordering/group_order_model.dart';
import '../../models/rewards/subscription_model.dart';
import '../../models/platform/feedback_model.dart';
import '../../services/payment/refund_service.dart';
import '../../services/food/group_order_service.dart';
import '../../services/payment/subscription_service.dart';
import '../../services/social/feedback_service.dart';
import '../../services/driver/surge_service.dart';
import '../../services/driver/eta_service.dart';
import '../../services/food/cuisine_service.dart';
import '../../services/driver/delivery_fee_service.dart';
import '../../services/platform/app_config_service.dart';
import '../../config/app_constants.dart';
import '../../utils/app_logger.dart';
import '../auth_user/user_provider.dart';
import '../auth_user/address_provider.dart';
import '../auth_user/auth_provider.dart';

// ── Realtime config version ─────────────────────────────────
/// Incremented whenever `app_config` changes via Supabase Realtime.
/// Any provider that watches this will automatically recalculate.
final configVersionProvider = StateProvider<int>((ref) => 0);

/// False until AppConfigService.load() has populated AppConstants at startup.
/// The customer nav waits on this so it never renders tabs using the default
/// (all-on) flags before the admin's real screen-visibility flags arrive.
final configReadyProvider = StateProvider<bool>((ref) => false);

// ── Food categories (Browse by Category on home screen) ─────
/// Fetched from the `food_categories` table so admins can manage them
/// without an app release.  Falls back to an empty list on error.
final foodCategoriesProvider =
    FutureProvider.autoDispose<List<Map<String, String>>>((ref) async {
      ref.keepAlive();
      try {
        final rows = await SupabaseConfig.client
            .from('food_categories')
            .select('name, emoji, image_url')
            .eq('is_active', true)
            .order('sort_order');
        return (rows as List)
            .map(
              (r) => {
                'name': r['name'] as String,
                'emoji': r['emoji'] as String,
                'image_url': (r['image_url'] as String?) ?? '',
              },
            )
            .toList();
      } catch (_) {
        // image_url column may not exist yet — fall back to name + emoji only
        final rows = await SupabaseConfig.client
            .from('food_categories')
            .select('name, emoji')
            .eq('is_active', true)
            .order('sort_order');
        return (rows as List)
            .map(
              (r) => {
                'name': r['name'] as String,
                'emoji': r['emoji'] as String,
                'image_url': '',
              },
            )
            .toList();
      }
    });

/// Call `ref.read(appConfigRealtimeProvider)` once at startup to begin
/// listening for admin pricing changes in real time.
final appConfigRealtimeProvider = Provider<void>((ref) {
  final client = SupabaseConfig.client;
  final channel = client
      .channel('app_config_realtime')
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'app_config',
        callback: (payload) async {
          // Reload all config from DB into AppConstants
          await AppConfigService(client).load();
          // Clear cached delivery fees so new prices take effect
          ref.read(deliveryFeeServiceProvider).clearCache();
          // Bump version so watching providers recalculate
          ref.read(configVersionProvider.notifier).state++;
        },
      )
      .subscribe();
  ref.onDispose(() => client.removeChannel(channel));
});

// ── Service on/off toggle provider ─────────────────────────
/// Returns whether a service is enabled.  Re-evaluates whenever the admin
/// changes app_config (configVersionProvider bumps).
/// Keys: 'food', 'grocery', 'rides', 'laundry', 'car_service'
final serviceEnabledProvider = Provider.family<bool, String>((ref, key) {
  ref.watch(configVersionProvider); // re-run on any config change
  switch (key) {
    case 'food':
      return AppConstants.serviceFoodEnabled;
    case 'grocery':
      return AppConstants.serviceGroceryEnabled;
    case 'rides':
      return AppConstants.serviceRidesEnabled;
    case 'laundry':
      return AppConstants.serviceLaundryEnabled;
    case 'car_service':
      return AppConstants.serviceCarServiceEnabled;
    case 'gas':
      return AppConstants.serviceGasEnabled;
    case 'pharmacy':
      return AppConstants.servicePharmacyEnabled;
    default:
      return true;
  }
});

// ── Customer Priority Delivery config ──────────────────────
/// The admin-configured Priority Delivery setting: whether it's offered and the
/// additional fee. Read live from app_config (re-fetches when config changes).
/// The fee shown here is display-only — the place-order edge function is the
/// authority that actually charges the fee, so a stale client value can never
/// over- or under-charge.
class PriorityDeliveryConfig {
  final bool enabled;
  final double fee;
  const PriorityDeliveryConfig({required this.enabled, required this.fee});
  /// Priority is only truly offered when enabled AND the fee is positive.
  bool get available => enabled && fee > 0;
}

final priorityDeliveryConfigProvider =
    FutureProvider.autoDispose<PriorityDeliveryConfig>((ref) async {
  ref.watch(configVersionProvider);
  try {
    final rows = await SupabaseConfig.client
        .from('app_config')
        .select('key, value')
        .inFilter('key', ['priority_delivery_enabled', 'priority_delivery_fee']);
    var enabled = false;
    var fee = 0.0;
    for (final r in (rows as List)) {
      final v = r['value']?.toString() ?? '';
      if (r['key'] == 'priority_delivery_enabled') {
        enabled = v == 'true' || v == '1';
      } else if (r['key'] == 'priority_delivery_fee') {
        fee = double.tryParse(v) ?? 0.0;
      }
    }
    return PriorityDeliveryConfig(enabled: enabled, fee: fee);
  } catch (_) {
    return const PriorityDeliveryConfig(enabled: false, fee: 0);
  }
});

// ── Delivery-fee waiver (admin promo) ──────────────────────
/// Active delivery-fee discount the customer app should reflect. Mirrors the
/// server (place-order etc.): enabled, non-zero percent, and before the end
/// time. `fraction` is 0..1 (1 = fully free) and 0 when inactive.
class DeliveryDiscountConfig {
  final bool enabled;
  final double percent; // 0..100
  final DateTime? until; // null = no expiry
  const DeliveryDiscountConfig(
      {required this.enabled, required this.percent, this.until});

  double get fraction {
    if (!enabled || percent <= 0) return 0;
    if (until != null && !DateTime.now().toUtc().isBefore(until!.toUtc())) {
      return 0;
    }
    return (percent.clamp(0, 100)) / 100.0;
  }

  /// Apply the current waiver to a delivery fee.
  double apply(double fee) => fee <= 0 ? fee : fee * (1 - fraction);
}

final deliveryDiscountConfigProvider =
    FutureProvider.autoDispose<DeliveryDiscountConfig>((ref) async {
  ref.watch(configVersionProvider);
  try {
    final rows = await SupabaseConfig.client.from('app_config').select('key, value').inFilter(
        'key',
        ['delivery_discount_enabled', 'delivery_discount_percent', 'delivery_discount_until']);
    var enabled = false;
    var percent = 0.0;
    DateTime? until;
    for (final r in (rows as List)) {
      final v = r['value']?.toString() ?? '';
      switch (r['key']) {
        case 'delivery_discount_enabled':
          enabled = v == 'true' || v == '1';
        case 'delivery_discount_percent':
          percent = double.tryParse(v) ?? 0.0;
        case 'delivery_discount_until':
          until = v.trim().isEmpty ? null : DateTime.tryParse(v);
      }
    }
    return DeliveryDiscountConfig(
        enabled: enabled, percent: percent, until: until);
  } catch (_) {
    return const DeliveryDiscountConfig(enabled: false, percent: 0);
  }
});

// ── Screen (bottom-nav tab) visibility provider ────────────
/// Whether a customer bottom-nav tab is shown. Admin-controlled via app_config;
/// re-evaluates on any config change. Keys: 'home','grocery','orders',
/// 'car_services','profile'. false = tab hidden from customers.
final screenEnabledProvider = Provider.family<bool, String>((ref, key) {
  ref.watch(configVersionProvider);
  switch (key) {
    case 'home':
      return AppConstants.screenHomeEnabled;
    case 'grocery':
      return AppConstants.screenGroceryEnabled;
    case 'orders':
      return AppConstants.screenOrdersEnabled;
    case 'car_services':
      return AppConstants.screenCarServicesEnabled;
    case 'profile':
      return AppConstants.screenProfileEnabled;
    case 'flight':
      return AppConstants.screenFlightEnabled;
    default:
      return true;
  }
});

// ── Service Providers ───────────────────────────────────────
final refundServiceProvider = Provider<RefundService>(
  (ref) => RefundService(SupabaseConfig.client),
);

final groupOrderServiceProvider = Provider<GroupOrderService>(
  (ref) => GroupOrderService(SupabaseConfig.client),
);

final subscriptionServiceProvider = Provider<SubscriptionService>(
  (ref) => SubscriptionService(SupabaseConfig.client),
);

final feedbackServiceProvider = Provider<FeedbackService>(
  (ref) => FeedbackService(SupabaseConfig.client),
);

final surgeServiceProvider = Provider<SurgeService>(
  (ref) => SurgeService(SupabaseConfig.client),
);

final etaServiceProvider = Provider<EtaService>(
  (ref) => EtaService(SupabaseConfig.client),
);

final cuisineServiceProvider = Provider<CuisineService>(
  (ref) => CuisineService(SupabaseConfig.client),
);

final deliveryFeeServiceProvider = Provider<DeliveryFeeService>(
  (ref) => DeliveryFeeService(SupabaseConfig.client),
);

/// Delivery fee for a restaurant → delivery location pair.
/// Family key: `'$restaurantId|$deliveryLat|$deliveryLng|$restLat|$restLng|$restFee'`.
final deliveryFeeProvider = FutureProvider.autoDispose
    .family<DeliveryFeeResult?, String>((ref, key) async {
      // Keep alive for 30s so rapid key rebuilds don't restart from scratch
      final link = ref.keepAlive();
      Future.delayed(const Duration(seconds: 30), () => link.close());

      // Re-run whenever admin pricing changes in real time
      ref.watch(configVersionProvider);
      final parts = key.split('|');
      if (parts.length < 3) return null;
      final restaurantId = parts[0];
      var lat = double.tryParse(parts[1]);
      var lng = double.tryParse(parts[2]);
      var restLat = parts.length > 3 ? double.tryParse(parts[3]) : null;
      var restLng = parts.length > 4 ? double.tryParse(parts[4]) : null;
      var restFee = parts.length > 5 ? double.tryParse(parts[5]) : null;

      // If restaurant coords not in key, await from DB (not valueOrNull)
      if (restLat == null || restLng == null) {
        try {
          final rest = await ref.watch(
            restaurantByIdProvider(restaurantId).future,
          );
          if (rest != null) {
            restLat ??= rest.latitude;
            restLng ??= rest.longitude;
            restFee ??= rest.deliveryFee;
          }
        } catch (_) {
          // DB fetch failed — continue with what we have
        }
      }

      // If delivery coords missing, await user's default address from DB
      if (lat == null || lng == null) {
        final userId = ref.watch(currentUserIdProvider);
        if (userId != null) {
          try {
            final addr = await ref.watch(defaultAddressProvider(userId).future);
            lat ??= addr?.latitude;
            lng ??= addr?.longitude;
          } catch (_) {
            // address fetch failed — continue
          }
        }
      }

      // Need at least delivery coords to calculate
      if (lat == null || lng == null) return null;

      AppLogger.info(
        'deliveryFeeProvider: restLat=$restLat, restLng=$restLng, '
        'baseFee=${AppConstants.deliveryBaseFee}, perKm=${AppConstants.deliveryPerKmFee}, '
        'defaultFee=${AppConstants.defaultDeliveryFee}',
      );
      final result = await ref
          .watch(deliveryFeeServiceProvider)
          .calculate(
            restaurantId: restaurantId,
            deliveryLatitude: lat,
            deliveryLongitude: lng,
            restaurantLatitude: restLat,
            restaurantLongitude: restLng,
            restaurantDeliveryFee: restFee,
          );
      AppLogger.info(
        'deliveryFeeProvider: fee=${result?.deliveryFee}, '
        'dist=${result?.distanceKm}, calc=${result?.calculation}',
      );
      return result;
    });

// ── Multi-restaurant feature flags (read from app_config) ───
final multiRestaurantEnabledProvider = FutureProvider<bool>((ref) async {
  ref.watch(configVersionProvider);
  final client = SupabaseConfig.client;
  final row = await client
      .from('app_config')
      .select('value')
      .eq('key', 'enable_multi_restaurant_orders')
      .maybeSingle();
  final val = row?['value'] as String?;
  return val == 'true' || val == '1';
});

final maxRestaurantsPerOrderProvider = FutureProvider<int>((ref) async {
  ref.watch(configVersionProvider);
  final client = SupabaseConfig.client;
  final row = await client
      .from('app_config')
      .select('value')
      .eq('key', 'max_restaurants_per_order')
      .maybeSingle();
  return int.tryParse(row?['value'] as String? ?? '') ?? 2;
});

final extraStopFeeProvider = FutureProvider<double>((ref) async {
  ref.watch(configVersionProvider);
  final client = SupabaseConfig.client;
  final row = await client
      .from('app_config')
      .select('value')
      .eq('key', 'extra_stop_fee')
      .maybeSingle();
  return double.tryParse(row?['value'] as String? ?? '') ?? 2.0;
});

// ── Data Providers ──────────────────────────────────────────

// Refunds
final userRefundsProvider = FutureProvider.family
    .autoDispose<List<Refund>, String>(
      (ref, userId) => ref.watch(refundServiceProvider).getUserRefunds(userId),
    );

final allRefundsProvider = FutureProvider.autoDispose<List<Refund>>(
  (ref) => ref.watch(refundServiceProvider).getAllRefunds(),
);

// Disputes
final userDisputesProvider = FutureProvider.family
    .autoDispose<List<Dispute>, String>(
      (ref, userId) => ref.watch(refundServiceProvider).getUserDisputes(userId),
    );

final allDisputesProvider = FutureProvider.autoDispose<List<Dispute>>(
  (ref) => ref.watch(refundServiceProvider).getAllDisputes(),
);

// Group Orders
final userGroupOrdersProvider = FutureProvider.family
    .autoDispose<List<GroupOrder>, String>(
      (ref, userId) =>
          ref.watch(groupOrderServiceProvider).getUserGroupOrders(userId),
    );

// Subscriptions
final availablePlansProvider = FutureProvider.autoDispose<List<MealPlan>>(
  (ref) => ref.watch(subscriptionServiceProvider).getAvailablePlans(),
);

/// All meal plans (admin) — real-time via Supabase Realtime.
final allMealPlansProvider = FutureProvider.autoDispose<List<MealPlan>>((ref) {
  final channel = Supabase.instance.client.realtime.channel('meal_plans_all');
  channel
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'meal_plans',
        callback: (_) {
          ref.invalidateSelf();
          // Also refresh the customer-facing plans so they see changes instantly
          ref.invalidate(availablePlansProvider);
        },
      )
      .subscribe();
  ref.onDispose(() => Supabase.instance.client.realtime.removeChannel(channel));
  return ref.watch(subscriptionServiceProvider).getAllPlans();
});

final userSubscriptionsProvider = FutureProvider.family
    .autoDispose<List<UserSubscription>, String>(
      (ref, userId) =>
          ref.watch(subscriptionServiceProvider).getUserSubscriptions(userId),
    );

/// Active delivery subscription (Uber One-style) for the current user.
/// Listens to Supabase Realtime on user_subscriptions so it auto-updates
/// when the webhook activates/cancels/renews the subscription.
final activeSubscriptionProvider =
    FutureProvider.autoDispose<UserSubscription?>((ref) {
      final userId = ref.watch(currentUserIdProvider);
      if (userId == null) return Future.value(null);

      // Subscribe to Realtime changes on user_subscriptions for this user
      final channel = Supabase.instance.client.realtime.channel(
        'active_sub_${userId.hashCode.abs()}',
      );
      channel
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'user_subscriptions',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'user_id',
              value: userId,
            ),
            callback: (_) => ref.invalidateSelf(),
          )
          .subscribe();
      ref.onDispose(
        () => Supabase.instance.client.realtime.removeChannel(channel),
      );

      return ref
          .watch(subscriptionServiceProvider)
          .getActiveDeliverySubscription(userId);
    });

// Feedback
final userFeedbackProvider = FutureProvider.family
    .autoDispose<List<AppFeedback>, String>(
      (ref, userId) =>
          ref.watch(feedbackServiceProvider).getUserFeedback(userId),
    );

final allFeedbackProvider = FutureProvider.autoDispose<List<AppFeedback>>(
  (ref) => ref.watch(feedbackServiceProvider).getAllFeedback(),
);

// Cuisine Categories
final cuisineCategoriesProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>(
      (ref) => ref.watch(cuisineServiceProvider).getCategories(),
    );

// Surge Zones (admin) — real-time
final allSurgeZonesProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) {
      final channel = Supabase.instance.client.realtime.channel(
        'surge_zones_all',
      );
      channel
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'surge_zones',
            callback: (_) => ref.invalidateSelf(),
          )
          .subscribe();
      ref.onDispose(
        () => Supabase.instance.client.realtime.removeChannel(channel),
      );
      return ref.watch(surgeServiceProvider).getAllSurgeZones();
    });

/// Surge multiplier for a delivery location. Pass `'$lat,$lng'` as the family key.
/// Refreshes in real-time when surge_zones table changes.
final surgeMultiplierProvider = FutureProvider.autoDispose
    .family<double, String>((ref, latLng) async {
      final parts = latLng.split(',');
      if (parts.length != 2) return 1.0;
      final lat = double.tryParse(parts[0]);
      final lng = double.tryParse(parts[1]);
      if (lat == null || lng == null || (lat == 0 && lng == 0)) return 1.0;

      // Real-time: re-fetch when any surge zone is created/updated/deleted
      try {
        final channel = Supabase.instance.client.realtime.channel(
          'surge_mult_${latLng.hashCode.abs()}',
        );
        channel
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'surge_zones',
              callback: (_) => ref.invalidateSelf(),
            )
            .subscribe();
        ref.onDispose(
          () => Supabase.instance.client.realtime.removeChannel(channel),
        );
      } catch (_) {
        // Realtime subscription failed — still proceed with the DB query.
      }

      return ref
          .watch(surgeServiceProvider)
          .getSurgeMultiplier(latitude: lat, longitude: lng);
    });

// ── Maintenance mode ─────────────────────────────────────────────────────────

/// Returns true when the admin has enabled maintenance mode in app_config.
/// Re-evaluates in real time whenever any app_config row changes (via
/// [configVersionProvider] which is bumped by [appConfigRealtimeProvider]).
final maintenanceModeProvider = Provider<bool>((ref) {
  ref.watch(configVersionProvider); // re-read when admin changes any config
  return AppConstants.maintenanceMode;
});

// ── Airports ────────────────────────────────────────────────────────────────

/// Active airports from the DB — used for airport pickup/dropoff in ride booking.
/// Falls back to an empty list on error; the screen uses hardcoded constants as fallback.
final airportsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>((
  ref,
) async {
  ref.keepAlive();
  final rows = await SupabaseConfig.client
      .from('airports')
      .select(
        'code, name, city, address, latitude, longitude, surcharge, terminals',
      )
      .eq('is_active', true)
      .order('sort_order');
  return (rows as List).cast<Map<String, dynamic>>();
});

// ── Feature flags ────────────────────────────────────────────────────────────

/// Feature flags from the DB as `Map<String, bool>` keyed by flag name.
/// Empty map means all features are considered enabled (fail-open).
/// Admin can toggle any feature without an app release.
final featureFlagsProvider = FutureProvider.autoDispose<Map<String, bool>>((
  ref,
) async {
  ref.keepAlive();
  try {
    final rows = await SupabaseConfig.client
        .from('feature_flags')
        .select('name, enabled');
    return {
      for (final r in rows as List)
        r['name'] as String: r['enabled'] as bool? ?? true,
    };
  } catch (_) {
    return {}; // fail-open: treat all features as enabled
  }
});

/// Whether Company-Sponsored Ordering is enabled (admin app_config flag).
/// Defaults to true if unset; re-evaluates on any config change.
final companySponsorshipEnabledProvider =
    FutureProvider.autoDispose<bool>((ref) async {
  ref.watch(configVersionProvider);
  try {
    final row = await SupabaseConfig.client
        .from('app_config')
        .select('value')
        .eq('key', 'company_sponsorship_enabled')
        .maybeSingle();
    final v = row?['value']?.toString();
    if (v == null) return true;
    return v == 'true' || v == '1';
  } catch (_) {
    return true;
  }
});

/// Call fallback (private telephone bridge). Default FALSE — Agora is unaffected
/// when this is off. Read at call time so the UI only offers phone fallback when
/// an admin has enabled it. See CallFallbackService.
final callFallbackEnabledProvider =
    FutureProvider.autoDispose<bool>((ref) async {
  ref.watch(configVersionProvider);
  try {
    final row = await SupabaseConfig.client
        .from('app_config')
        .select('value')
        .eq('key', 'call_fallback_enabled')
        .maybeSingle();
    final v = row?['value']?.toString();
    return v == 'true' || v == '1';
  } catch (_) {
    return false;
  }
});

/// Voice ordering (press-to-talk) availability. Reads app_config
/// `voice_ordering_enabled` (default true); the voice button renders nothing
/// when false, so admins can disable the feature without a build.
final voiceOrderingEnabledProvider =
    FutureProvider.autoDispose<bool>((ref) async {
  ref.watch(configVersionProvider);
  try {
    final row = await SupabaseConfig.client
        .from('app_config')
        .select('value')
        .eq('key', 'voice_ordering_enabled')
        .maybeSingle();
    final v = row?['value']?.toString();
    if (v == null) return true;
    return v == 'true' || v == '1';
  } catch (_) {
    return true;
  }
});

/// Admin-configurable list of words. Customer-facing menus hide any item whose
/// name/category/description contains one of these (case-insensitive, whole
/// word). Managed in the admin "Menu Word Filter" screen via app_config
/// `menu_filter_words`. Empty list = nothing hidden.
final menuFilterWordsProvider = FutureProvider<List<String>>((ref) async {
  ref.watch(configVersionProvider);
  final client = SupabaseConfig.client;
  final row = await client
      .from('app_config')
      .select('value')
      .eq('key', 'menu_filter_words')
      .maybeSingle();
  final raw = (row?['value'] as String?) ?? '';
  return raw
      .split(',')
      .map((w) => w.trim().toLowerCase())
      .where((w) => w.isNotEmpty)
      .toList();
});
