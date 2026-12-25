import 'dart:convert';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../config/app_constants.dart';
import '../../models/money/earning_model.dart';
import '../../utils/app_logger.dart';

/// Service that loads app_config from the database and updates AppConstants.
/// Call [load] once at startup (e.g. in main.dart after Supabase init).
class AppConfigService {
  final SupabaseClient _client;
  AppConfigService(this._client);

  /// Fetches all config from the `app_config` table and hydrates
  /// [AppConstants] with the DB values. Falls back to compiled defaults on error.
  Future<void> load() async {
    try {
      AppLogger.info('[AppConfig] fetching app_config table...');
      final rows = await _client
          .from('app_config')
          .select('key, value, value_type')
          .timeout(const Duration(seconds: 5));

      AppLogger.info('[AppConfig] got ${rows.length} rows');

      if (rows.isEmpty) {
        AppLogger.info('[AppConfig] EMPTY - using defaults');
        return;
      }

      final config = <String, dynamic>{};
      for (final row in rows) {
        final key = row['key'] as String;
        final rawValue = row['value'] as String? ?? '';
        final valueType = row['value_type'] as String? ?? 'string';
        config[key] = _parseValue(rawValue, valueType);
      }

      _applyConfig(config);
      AppLogger.info(
        '[AppConfig] LOADED ${config.length} settings — '
        'deliveryBaseFee=${AppConstants.deliveryBaseFee}, '
        'deliveryPerKmFee=${AppConstants.deliveryPerKmFee}, '
        'defaultDeliveryFee=${AppConstants.defaultDeliveryFee}, '
        'minDeliveryFee=${AppConstants.minDeliveryFee}, '
        'surgeMult=${AppConstants.deliverySurgeMultiplier}',
      );
    } catch (e, st) {
      AppLogger.error('[AppConfig] FAILED: $e');
      AppLogger.error('[AppConfig] stack: $st');
    }
  }

  /// Parse a raw string value from the DB into its typed form.
  dynamic _parseValue(String raw, String valueType) {
    switch (valueType) {
      case 'number':
        var n = raw.trim();
        if (n.length > 2 && n.startsWith('"') && n.endsWith('"')) {
          n = n.substring(1, n.length - 1);
        }
        return num.tryParse(n) ?? 0;
      case 'boolean':
        return raw == 'true';
      case 'json':
        try {
          return jsonDecode(raw);
        } catch (_) {
          return raw;
        }
      default:
        return raw;
    }
  }

  void _applyConfig(Map<String, dynamic> c) {
    // Fees
    AppConstants.taxRate = _double(c, 'tax_rate', AppConstants.taxRate);
    AppConstants.taxEnabled = _bool(c, 'tax_enabled', AppConstants.taxEnabled);
    AppConstants.platformCommissionCap = _double(c, 'platform_commission_cap', AppConstants.platformCommissionCap);
    AppConstants.defaultDeliveryFee = _double(c, 'default_delivery_fee', AppConstants.defaultDeliveryFee);
    AppConstants.groceryDeliveryFee = _double(c, 'grocery_delivery_fee', AppConstants.groceryDeliveryFee);
    AppConstants.pickupServiceFee = _double(c, 'pickup_service_fee', AppConstants.pickupServiceFee);
    AppConstants.studentDeliveryFee = _double(c, 'student_delivery_fee', AppConstants.studentDeliveryFee);
    AppConstants.browseMaxKm = _double(c, 'browse_max_km', AppConstants.browseMaxKm);
    AppConstants.defaultOriginLat = _double(c, 'default_origin_lat', AppConstants.defaultOriginLat);
    AppConstants.defaultOriginLng = _double(c, 'default_origin_lng', AppConstants.defaultOriginLng);
    AppConstants.driverFeePerDelivery = _double(c, 'driver_fee_per_delivery', AppConstants.driverFeePerDelivery);
    AppConstants.cardFeePercent = _double(c, 'card_fee_percent', AppConstants.cardFeePercent);
    AppConstants.cashFeePercent = _double(c, 'cash_fee_percent', AppConstants.cashFeePercent);
    AppConstants.bankTransferFeePercent = _double(c, 'bank_transfer_fee_percent', AppConstants.bankTransferFeePercent);
    AppConstants.cardVerificationChargeMin = _double(c, 'card_verification_charge_min', AppConstants.cardVerificationChargeMin);
    AppConstants.cardVerificationChargeMax = _double(c, 'card_verification_charge_max', AppConstants.cardVerificationChargeMax);

    // Ride promotional banners
    AppConstants.ridePromoFirstRideEnabled = _bool(
      c,
      'ride_promo_first_ride_enabled',
      AppConstants.ridePromoFirstRideEnabled,
    );
    AppConstants.ridePromoFirstRideTitle = _str(
      c,
      'ride_promo_first_ride_title',
      AppConstants.ridePromoFirstRideTitle,
    );
    AppConstants.ridePromoFirstRideSubtitle = _str(
      c,
      'ride_promo_first_ride_subtitle',
      AppConstants.ridePromoFirstRideSubtitle,
    );
    AppConstants.ridePromoFirstRideCode = _str(
      c,
      'ride_promo_first_ride_code',
      AppConstants.ridePromoFirstRideCode,
    );
    AppConstants.ridePromoFirstRideCta = _str(
      c,
      'ride_promo_first_ride_cta',
      AppConstants.ridePromoFirstRideCta,
    );
    AppConstants.ridePromoReturningTitle = _str(
      c,
      'ride_promo_returning_title',
      AppConstants.ridePromoReturningTitle,
    );
    AppConstants.ridePromoReturningSubtitle = _str(
      c,
      'ride_promo_returning_subtitle',
      AppConstants.ridePromoReturningSubtitle,
    );
    AppConstants.ridePromoReturningCta = _str(
      c,
      'ride_promo_returning_cta',
      AppConstants.ridePromoReturningCta,
    );

    // Delivery ($2–$2.50/mile pricing)
    AppConstants.deliveryBaseFee = _double(
      c,
      'delivery_base_fee',
      AppConstants.deliveryBaseFee,
    );
    AppConstants.deliveryPerMileFee = _double(
      c,
      'delivery_per_mile_fee',
      AppConstants.deliveryPerMileFee,
    );
    AppConstants.deliveryPerMileFeePeak = _double(
      c,
      'delivery_per_mile_fee_peak',
      AppConstants.deliveryPerMileFeePeak,
    );
    AppConstants.deliveryPerKmFee = _double(
      c,
      'delivery_per_km_fee',
      AppConstants.deliveryPerKmFee,
    );
    AppConstants.deliveryBaseMiles = _double(
      c,
      'delivery_base_miles',
      AppConstants.deliveryBaseMiles,
    );
    AppConstants.deliveryBaseKm = _double(
      c,
      'delivery_base_km',
      AppConstants.deliveryBaseKm,
    );
    AppConstants.deliveryMaxKm = _double(
      c,
      'delivery_max_km',
      AppConstants.deliveryMaxKm,
    );
    AppConstants.deliverySurgeMultiplier = _double(
      c,
      'delivery_surge_multiplier',
      AppConstants.deliverySurgeMultiplier,
    );
    AppConstants.driverPayPercent = _double(
      c,
      'driver_pay_percent',
      AppConstants.driverPayPercent,
    );
    AppConstants.minDeliveryFee = _double(
      c,
      'min_delivery_fee',
      AppConstants.minDeliveryFee,
    );
    AppConstants.maxDeliveryFee = _double(
      c,
      'delivery_max_fee',
      AppConstants.maxDeliveryFee,
    );
    AppConstants.driverBonusPerOrder = _double(
      c,
      'driver_bonus_per_order',
      AppConstants.driverBonusPerOrder,
    );

    // Driver pay rates
    AppConstants.driverRatePerMile = _double(c, 'driver_rate_per_mile', AppConstants.driverRatePerMile);
    AppConstants.driverRatePerKm = _double(c, 'driver_rate_per_km', AppConstants.driverRatePerKm);
    AppConstants.driverRatePerMinute = _double(c, 'driver_rate_per_minute', AppConstants.driverRatePerMinute);
    AppConstants.driverWaitPayPerMinute = _double(c, 'driver_wait_pay_per_minute', AppConstants.driverWaitPayPerMinute);
    AppConstants.driverMinBasePay = _double(c, 'driver_base_pay_minimum', AppConstants.driverMinBasePay);
    AppConstants.driverEarningsFloor = _double(c, 'driver_earnings_floor', AppConstants.driverEarningsFloor);
    AppConstants.driverBoostAmount = _double(c, 'driver_boost_amount', AppConstants.driverBoostAmount);

    // Driver order stacking
    AppConstants.driverMaxStackOrders = _int(c, 'driver_max_stack_orders', AppConstants.driverMaxStackOrders);
    AppConstants.driverStackDistanceKm = _double(c, 'driver_stack_distance_km', AppConstants.driverStackDistanceKm);
    AppConstants.driverStackMaxDelay = _int(c, 'driver_stack_max_delay', AppConstants.driverStackMaxDelay);
    AppConstants.driverStackMinIncrease = _double(c, 'driver_stack_min_increase', AppConstants.driverStackMinIncrease);

    // Driver tiers
    AppConstants.driverTierSilverScore = _int(c, 'driver_tier_silver_score', AppConstants.driverTierSilverScore);
    AppConstants.driverTierGoldScore = _int(c, 'driver_tier_gold_score', AppConstants.driverTierGoldScore);
    AppConstants.driverTierEliteScore = _int(c, 'driver_tier_elite_score', AppConstants.driverTierEliteScore);

    // Peak hour pricing
    AppConstants.peakAddonFee = _double(
      c,
      'peak_addon_fee',
      AppConstants.peakAddonFee,
    );
    AppConstants.peakHoursStart = _int(
      c,
      'peak_hours_start',
      AppConstants.peakHoursStart,
    );
    AppConstants.peakHoursEnd = _int(
      c,
      'peak_hours_end',
      AppConstants.peakHoursEnd,
    );
    AppConstants.peakHoursStart2 = _int(
      c,
      'peak_hours_start_2',
      AppConstants.peakHoursStart2,
    );
    AppConstants.peakHoursEnd2 = _int(
      c,
      'peak_hours_end_2',
      AppConstants.peakHoursEnd2,
    );

    // Loyalty
    AppConstants.loyaltyPointValue = _double(
      c,
      'loyalty_point_value',
      AppConstants.loyaltyPointValue,
    );
    AppConstants.loyaltyMaxRedemptionPercent = _double(
      c,
      'loyalty_max_redemption_percent',
      AppConstants.loyaltyMaxRedemptionPercent,
    );
    AppConstants.loyaltyPointsPer100 = _int(
      c,
      'loyalty_points_per_100',
      AppConstants.loyaltyPointsPer100,
    );
    AppConstants.loyaltyTierSilverThreshold = _int(
      c,
      'loyalty_tier_silver_threshold',
      AppConstants.loyaltyTierSilverThreshold,
    );
    AppConstants.loyaltyTierGoldThreshold = _int(
      c,
      'loyalty_tier_gold_threshold',
      AppConstants.loyaltyTierGoldThreshold,
    );
    AppConstants.loyaltyTierPlatinumThreshold = _int(
      c,
      'loyalty_tier_platinum_threshold',
      AppConstants.loyaltyTierPlatinumThreshold,
    );
    AppConstants.loyaltyMultiplierBronze = _double(
      c,
      'loyalty_multiplier_bronze',
      AppConstants.loyaltyMultiplierBronze,
    );
    AppConstants.loyaltyMultiplierSilver = _double(
      c,
      'loyalty_multiplier_silver',
      AppConstants.loyaltyMultiplierSilver,
    );
    AppConstants.loyaltyMultiplierGold = _double(
      c,
      'loyalty_multiplier_gold',
      AppConstants.loyaltyMultiplierGold,
    );
    AppConstants.loyaltyMultiplierPlatinum = _double(
      c,
      'loyalty_multiplier_platinum',
      AppConstants.loyaltyMultiplierPlatinum,
    );

    // Commission
    AppConstants.defaultCommissionRate = _double(c, 'default_commission_rate', AppConstants.defaultCommissionRate);
    AppConstants.restaurantCommissionPct = _double(c, 'restaurant_commission_pct', AppConstants.restaurantCommissionPct);

    // Car Services
    AppConstants.carServiceMobileFee = _double(
      c,
      'car_service_mobile_fee',
      AppConstants.carServiceMobileFee,
    );
    AppConstants.carServicePlatformFeePct = _double(
      c,
      'car_service_platform_fee_pct',
      AppConstants.carServicePlatformFeePct,
    );
    AppConstants.carServiceServiceFee = _double(
      c,
      'car_service_service_fee',
      AppConstants.carServiceServiceFee,
    );

    // ── Earning system ──────────────────────────────────────────────
    EarningConfig.referrerSignupBonus = _double(
      c,
      'earning_referrer_signup_bonus',
      EarningConfig.referrerSignupBonus,
    );
    EarningConfig.referredFirstOrderBonus = _double(
      c,
      'earning_referred_first_order',
      EarningConfig.referredFirstOrderBonus,
    );
    EarningConfig.directOrderRate = _double(
      c,
      'earning_direct_order_rate',
      EarningConfig.directOrderRate,
    );
    EarningConfig.indirectOrderRate = _double(
      c,
      'earning_indirect_order_rate',
      EarningConfig.indirectOrderRate,
    );
    EarningConfig.builderMinRefs = _int(
      c,
      'earning_builder_min_refs',
      EarningConfig.builderMinRefs,
    );
    EarningConfig.builderMinOrders = _int(
      c,
      'earning_builder_min_orders',
      EarningConfig.builderMinOrders,
    );
    EarningConfig.leaderMinRefs = _int(
      c,
      'earning_leader_min_refs',
      EarningConfig.leaderMinRefs,
    );
    EarningConfig.leaderMinOrders = _int(
      c,
      'earning_leader_min_orders',
      EarningConfig.leaderMinOrders,
    );
    EarningConfig.volumeBonus300 = _double(
      c,
      'earning_volume_bonus_300',
      EarningConfig.volumeBonus300,
    );
    EarningConfig.volumeBonus1000 = _double(
      c,
      'earning_volume_bonus_1000',
      EarningConfig.volumeBonus1000,
    );
    EarningConfig.volumeBonus3000 = _double(
      c,
      'earning_volume_bonus_3000',
      EarningConfig.volumeBonus3000,
    );
    EarningConfig.monthlyCap = _double(
      c,
      'earning_monthly_cap',
      EarningConfig.monthlyCap,
    );
    EarningConfig.creditExpiryDays = _int(
      c,
      'earning_credit_expiry_days',
      EarningConfig.creditExpiryDays,
    );
    EarningConfig.minOrderToUse = _double(
      c,
      'earning_min_order_to_use',
      EarningConfig.minOrderToUse,
    );
    EarningConfig.maxCreditPct = _double(
      c,
      'earning_max_credit_pct',
      EarningConfig.maxCreditPct,
    );
    EarningConfig.restaurantRefCredits = _double(
      c,
      'earning_restaurant_ref_credits',
      EarningConfig.restaurantRefCredits,
    );
    EarningConfig.restaurantRefCommissionDiscount = _double(
      c,
      'earning_restaurant_ref_commission_discount',
      EarningConfig.restaurantRefCommissionDiscount,
    );

    // Currency
    AppConstants.currencyCode = _str(c, 'currency_code', AppConstants.currencyCode);
    AppConstants.currencySymbol = _str(c, 'currency_symbol', AppConstants.currencySymbol);
    AppConstants.currencyName = _str(c, 'currency_name', AppConstants.currencyName);
    AppConstants.checkoutCurrency =
        _str(c, 'checkout_currency', AppConstants.checkoutCurrency);
    AppConstants.paymentProvider =
        _str(c, 'payment_provider', AppConstants.paymentProvider);

    // Stripe
    if (c.containsKey('stripe_publishable_key')) {
      var v = c['stripe_publishable_key'];
      if (v is String && v.isNotEmpty) {
        // Strip surrounding JSON double-quotes that Supabase Table Editor can introduce
        // e.g. '"pk_live_..."' stored/returned as raw jsonb text → strip to 'pk_live_...'
        v = v.trim();
        if (v.length > 2 && v.startsWith('"') && v.endsWith('"')) {
          v = v.substring(1, v.length - 1);
        }
        if (v.isNotEmpty) {
          AppConstants.stripePublishableKey = v;
        }
      }
    }

    // Lunipay (deprecated - Stripe only)
    // Legacy Lunipay config removed

    // Subscription (HotBite+)
    AppConstants.subscriptionBasicPrice = _double(
      c,
      'subscription_basic_price',
      AppConstants.subscriptionBasicPrice,
    );
    AppConstants.subscriptionBasicDeliveries = _int(
      c,
      'subscription_basic_deliveries',
      AppConstants.subscriptionBasicDeliveries,
    );
    AppConstants.subscriptionProPrice = _double(
      c,
      'subscription_pro_price',
      AppConstants.subscriptionProPrice,
    );
    AppConstants.subscriptionProDeliveries = _int(
      c,
      'subscription_pro_deliveries',
      AppConstants.subscriptionProDeliveries,
    );
    AppConstants.subscriptionMinCart = _double(
      c,
      'subscription_min_cart',
      AppConstants.subscriptionMinCart,
    );
    AppConstants.subscriptionServiceFeeDiscount = _double(
      c,
      'subscription_service_fee_discount',
      AppConstants.subscriptionServiceFeeDiscount,
    );

    // Tips
    if (c.containsKey('preset_tips')) {
      final raw = c['preset_tips'];
      if (raw is List) {
        AppConstants.presetTips = raw
            .map((e) => (e as num).toDouble())
            .toList();
      }
    }

    // Platform fees
    AppConstants.platformServiceFeeRate = _double(
      c,
      'platform_service_fee_rate',
      AppConstants.platformServiceFeeRate,
    );

    // Ride sharing
    AppConstants.airportSurcharge = _double(
      c,
      'airport_surcharge_jmd',
      AppConstants.airportSurcharge,
    );
    AppConstants.rideBookingAdvanceDays = _int(
      c,
      'ride_booking_advance_days',
      AppConstants.rideBookingAdvanceDays,
    );
    AppConstants.scheduledRideBufferHours = _int(
      c,
      'scheduled_ride_buffer_hours',
      AppConstants.scheduledRideBufferHours,
    );
    AppConstants.rideDriverOfferTimeoutSecs = _int(c, 'ride_driver_offer_timeout_secs', AppConstants.rideDriverOfferTimeoutSecs);
    AppConstants.rideMaxSearchRadiusKm = _double(c, 'ride_max_search_radius_km', AppConstants.rideMaxSearchRadiusKm);
    AppConstants.rideDriverSchedAdvanceHours = _int(c, 'ride_driver_sched_advance_hours', AppConstants.rideDriverSchedAdvanceHours);

    // Support contact
    AppConstants.supportPhone = _str(c, 'support_phone', AppConstants.supportPhone);
    AppConstants.supportEmail = _str(c, 'support_email', AppConstants.supportEmail);
    AppConstants.supportWhatsApp = _str(c, 'support_whatsapp', AppConstants.supportWhatsApp);

    // Service toggles — admin can flip these to show "Coming Soon" to customers
    // Optional verticals default false (fail closed) so an inactive service is
    // never shown when its config key is absent. Food & grocery are core.
    AppConstants.serviceFoodEnabled        = _bool(c, 'service_food_enabled',        true);
    AppConstants.serviceGroceryEnabled     = _bool(c, 'service_grocery_enabled',     true);
    AppConstants.serviceRidesEnabled       = _bool(c, 'service_rides_enabled',       false);
    AppConstants.serviceLaundryEnabled     = _bool(c, 'service_laundry_enabled',     false);
    AppConstants.serviceCarServiceEnabled  = _bool(c, 'service_car_service_enabled', false);
    AppConstants.serviceGasEnabled         = _bool(c, 'service_gas_enabled',         false);
    AppConstants.servicePharmacyEnabled    = _bool(c, 'service_pharmacy_enabled',    false);

    // Grocery white-label brand shown to customers instead of real store names.
    AppConstants.groceryPublicBrand = _str(c, 'grocery_public_brand', AppConstants.groceryPublicBrand);

    AppConstants.screenHomeEnabled         = _bool(c, 'screen_home_enabled',         true);
    AppConstants.screenGroceryEnabled      = _bool(c, 'screen_grocery_enabled',      true);
    AppConstants.screenOrdersEnabled       = _bool(c, 'screen_orders_enabled',       true);
    AppConstants.screenCarServicesEnabled  = _bool(c, 'screen_car_services_enabled', false);
    AppConstants.screenProfileEnabled      = _bool(c, 'screen_profile_enabled',      true);
    AppConstants.screenFlightEnabled       = _bool(c, 'screen_flight_enabled',       true);

    // System / maintenance
    AppConstants.maintenanceMode = _bool(c, 'maintenance_mode', AppConstants.maintenanceMode);
    AppConstants.apiTimeout = _int(c, 'api_timeout', AppConstants.apiTimeout);
    AppConstants.connectionTimeout = _int(
      c,
      'connection_timeout',
      AppConstants.connectionTimeout,
    );
    AppConstants.pageSize = _int(c, 'page_size', AppConstants.pageSize);
    AppConstants.orderAssignmentCutoffMinutes = _int(
      c,
      'order_assignment_cutoff_minutes',
      AppConstants.orderAssignmentCutoffMinutes,
    );
  }

  double _double(Map<String, dynamic> c, String key, double fallback) {
    final v = c[key];
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v) ?? fallback;
    return fallback;
  }

  int _int(Map<String, dynamic> c, String key, int fallback) {
    final v = c[key];
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? fallback;
    return fallback;
  }

  bool _bool(Map<String, dynamic> c, String key, bool fallback) {
    final v = c[key];
    if (v is bool) return v;
    if (v is String) return v == 'true' || v == '1';
    return fallback;
  }

  String _str(Map<String, dynamic> c, String key, String fallback) {
    var v = c[key];
    if (v is! String || v.isEmpty) return fallback;
    v = v.trim();
    // Strip surrounding JSON double-quotes that can appear when values are
    // edited via the Supabase Table Editor (stores as raw jsonb text).
    if (v.length > 2 && v.startsWith('"') && v.endsWith('"')) {
      v = v.substring(1, v.length - 1);
    }
    return v.isNotEmpty ? v : fallback;
  }
}
