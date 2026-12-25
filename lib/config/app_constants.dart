class AppConstants {
  // App Info
  static const String appName = 'HotBite';
  static const String appVersion = '1.0.0';
  // Name shown to customers in the Stripe Payment Sheet and on their card
  // statement (statement descriptor) for card payments.
  static const String cardMerchantName = 'HotBite Tech';

  // Supabase Configuration (override via --dart-define at build time)
  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://yharweliruemjexmuuxn.supabase.co',
  );
  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'sb_publishable_Wws-3041OFpgbbNuh140Rw_AgZR5P52',
  );

  // Stripe Payment Configuration — Stripe is the ONLY payment method
  // PRODUCTION BUILD: pass live keys via --dart-define STRIPE_PK=pk_live_... STRIPE_RK=rk_live_...
  // Defaults below are TEST keys — real payments will be rejected in test mode.
  static String stripePublishableKey = String.fromEnvironment(
    'STRIPE_PK',
    defaultValue:
        'pk_live_51TMsI4IxFR3jJr2ajK6WRDk3qwgoWdeQ9OuHMlZwBcEj3O8LvFsOXcBkzq7OBhL5YooUFk7ERF1dGgnAerQcRGzI00bV3je0f5',
  );
  // stripeRestrictedKey removed — restricted keys are server-side only (edge functions)
  // and must never be embedded in client code.

  /// Returns true when the app is running with test-mode Stripe keys.
  /// Checked at payment-screen entry to surface a visible warning in debug.
  static bool get stripeIsTestMode =>
      stripePublishableKey.startsWith('pk_test');
  static const String stripePaymentFunction = 'stripe/payment';
  // Apple Pay merchant identifier. MUST be empty unless the iOS app has the
  // Apple Pay capability + this merchant id registered in the Apple Developer
  // account. Setting an UNREGISTERED id makes Stripe.applySettings() throw on
  // iOS, which left Stripe uninitialised and silently broke the card payment
  // sheet (it never presented on Pay Now) — Android ignores this value, so only
  // iOS was affected. Empty = Apple Pay off; card payments work normally.
  // To enable Apple Pay later: add the capability/entitlement, register the id,
  // then set it back here.
  static const String stripeMerchantId = '';

  // Stripe-only: Legacy Lunipay and WiPay configurations removed

  // Stripe-only: Legacy NCB, WiPay, and Lunipay configurations removed

  static const String appBaseUrl = 'https://hotbite.app';
  static const String privacyPolicyUrl = '$appBaseUrl/privacy-policy';
  static const String termsOfServiceUrl = '$appBaseUrl/terms-of-service';

  // ── Compliance / Legal ────────────────────────────────────────────────────
  static const String appDisplayName = 'HotBite';
  static const String businessLegalName = 'HotBite Delivery Limited';
  static const String supportEmailAddress = 'sales@thehotbite.com';
  static const String supportPhoneDisplay = 'TODO_CONFIGURE';
  static const String supportWhatsAppDisplay = 'TODO_CONFIGURE';
  static const String businessAddress = 'TODO_CONFIGURE';
  static const String supportHours = 'Monday–Friday, 9 AM–6 PM EST';

  // Reviewer demo credentials (for App Store / Play Store reviewers)
  static const String reviewerEmail = 'reviewer@hotbite.app';
  static const String reviewerPassword = 'Review123!';

  // Compliance table names
  static const String tableSupportRequests = 'support_requests';
  static const String tableUserDeletionRequests = 'user_deletion_requests';
  static const String tableChatReports = 'chat_reports';

  static String get supabaseFunctionsBaseUrl => '$supabaseUrl/functions/v1';
  static String get ncbCallbackUrlFull =>
      '$supabaseUrl/functions/v1/ncb-payment-callback';

  // User Roles
  static const String roleCustomer = 'customer';
  static const String roleUser = 'user';
  static const String roleRestaurant = 'restaurant';
  static const String roleDriver = 'driver';
  static const String roleAdmin = 'admin';
  static const String roleServiceProvider = 'service_provider';

  // Order Status
  static const String orderPending = 'pending';
  static const String orderConfirmed = 'confirmed';
  static const String orderPreparing = 'preparing';
  static const String orderReady = 'ready';
  static const String orderPickedUp = 'picked_up';
  // 'out_for_delivery' is the canonical DB value; 'on_the_way' is legacy
  static const String orderOnTheWay = 'out_for_delivery';
  static const String orderDelivered = 'delivered';
  static const String orderCancelled = 'cancelled';
  static const String orderPartiallyCancelled = 'partially_cancelled';

  // Payment Status
  static const String paymentPending = 'pending';
  static const String paymentCompleted = 'completed';
  static const String paymentFailed = 'failed';

  // Database Tables
  static const String tableUsers = 'users';
  static const String tableRestaurants = 'restaurants';
  static const String tableMenus = 'menus';
  static const String tableOrders = 'orders';
  static const String tableOrderItems = 'order_items';
  static const String tableDrivers = 'drivers';
  static const String tablePayments = 'payments';
  static const String tableReviews = 'reviews';
  static const String tableNotifications = 'notifications';
  static const String tableMenuItemSides = 'menu_item_sides';
  static const String tableOrderItemSides = 'order_item_sides';
  static const String tableMenuOptionGroups = 'menu_option_groups';
  static const String tableMenuOptionChoices = 'menu_option_choices';
  static const String tableUserEvents = 'user_events';
  static const String tableUserIntelligenceProfiles =
      'user_intelligence_profiles';
  static const String tableAiRecommendations = 'ai_recommendations';
  static const String tableUserCoupons = 'user_coupons';
  static const String tableRestaurantEmbeddings = 'restaurant_embeddings';
  // Multi-restaurant order tables
  static const String tableMasterOrders = 'master_orders';
  static const String tableRestaurantOrders = 'restaurant_orders';
  static const String tableRestaurantOrderItems = 'restaurant_order_items';

  // Laundry Module Tables
  static const String tableLaundryProviders = 'laundry_providers';
  static const String tableLaundryServices = 'laundry_services';
  static const String tableLaundryProviderServices =
      'laundry_provider_services';
  static const String tableLaundryPricing = 'laundry_pricing';
  static const String tableLaundryBookings = 'laundry_bookings';
  static const String tableLaundryBookingItems = 'laundry_booking_items';
  static const String tableLaundryStatusHistory = 'laundry_status_history';
  static const String tableLaundryPhotos = 'laundry_photos';
  static const String tableLaundryWeights = 'laundry_weights';
  static const String tableLaundryDriverAssignments =
      'laundry_driver_assignments';
  static const String tableLaundryReviews = 'laundry_reviews';
  static const String tableLaundryDisputes = 'laundry_disputes';

  // Laundry Role
  static const String roleLaundryProvider = 'laundry_provider';

  // Notification Types
  static const String notificationTypeNewOrder = 'new_order';
  static const String notificationTypeOrderStatus = 'order_status_update';
  static const String notificationTypeDeliveryUpdate = 'delivery_update';
  static const String notificationTypePaymentStatus = 'payment_status';

  // FCM Topics
  static String getFCMTopicRestaurant(String restaurantId) =>
      'restaurant_$restaurantId';
  static String getFCMTopicDriver(String driverId) => 'driver_$driverId';
  static String getFCMTopicCustomer(String customerId) =>
      'customer_$customerId';
  static const String fcmTopicAdmins = 'admins';
  static const String fcmTopicAvailableDrivers = 'available_drivers';
  static const String fcmTopicAllRestaurants = 'all_restaurants';

  // Agora Voice Call (override via --dart-define for production)
  static const String agoraAppId = String.fromEnvironment(
    'AGORA_APP_ID',
    defaultValue: '821e6ba951734d04910ff6c6d5b5fba5',
  );

  // Timeouts (in seconds) — overridden from DB at startup
  static int apiTimeout = 30;
  static int connectionTimeout = 10;

  // Pagination
  static int pageSize = 20;

  // Currency — overridden from app_config table at startup
  // Compile-time fallbacks only — both are overwritten from app_config at
  // startup, which is the authority. They match the configured values so a
  // first frame rendered before config loads is not briefly wrong.
  static String currencySymbol = 'J\$';

  /// Customer-facing order/receipt number without the daily sequence suffix,
  /// e.g. "GRO-20260912-0001" -> "GRO-20260912". The full value stays stored
  /// for lookups; this is display only. Returns [fallback] when empty.
  static String displayOrderNumber(String? raw, {String fallback = ''}) {
    final v = raw?.trim();
    if (v == null || v.isEmpty) return fallback;
    return v.replaceFirst(RegExp(r'-\d+$'), '');
  }

  static String currencyCode = 'JMD';
  static String currencyName = 'US Dollar';
  static const String countryName = 'Cayman Islands';

  /// Which currency the CHECKOUT totals are displayed in. Admin-controlled via
  /// the `checkout_currency` app_config row ('JMD' or 'USD'); overwritten from
  /// app_config at startup. 'USD' shows totals converted at the live USD/JMD
  /// rate; anything else (default) shows JMD.
  static String checkoutCurrency = 'JMD';

  /// Card-payment provider, admin-controlled via the `payment_provider`
  /// app_config row: 'stripe' (default), 'ncb' (NCB Genius Checkout), or 'auto'
  /// (NCB first, fall back to Stripe). Overwritten from app_config at startup.
  static String paymentProvider = 'stripe';
  static bool get useNcbPayments =>
      paymentProvider == 'ncb' || paymentProvider == 'auto';

  // ── Business Constants (defaults — overridden from app_config table) ──────

  // Fees
  static double taxRate = 0.0;
  static bool taxEnabled = false;
  // Kept for backward compatibility (loaded from app_config DB row).
  // No longer drives the customer-facing fee — use calculateServiceFee() instead.
  static double platformServiceFeeRate = 0.05;
  static double platformCommissionCap = 0.85;

  // Platform service fee components, in JMD:
  //   (subtotal × 2.9%) + J$46.50 + J$155
  //
  // The rate is a percentage and is currency-independent. The two cash amounts
  // are not: they were US$0.30 and US$1.00 and have been redenominated at 155
  // JMD/USD alongside the rest of the platform, so the economics are unchanged.
  //
  // The fixed component is the processor's per-transaction charge. When this
  // moves from Stripe to NCB it should be reset to whatever NCB actually
  // charges rather than left as a converted Stripe figure.
  static const double stripeFeeRate = 0.029; // processor percentage
  static const double stripeFixedFee = 46.50; // processor per-transaction (JMD)
  static const double platformFlatFee = 155.00; // platform margin (JMD)

  /// Hard ceiling on the customer-facing service fee (JMD). The fee grows with
  /// basket size via the percentage component, but it must never exceed this —
  /// a large order should not be punished with a runaway service fee.
  static const double serviceFeeCap = 650.00;

  /// Customer-facing platform service fee.
  ///
  /// Recovers Stripe's cut plus the platform's flat margin. Stripe charges its
  /// percentage on the TOTAL amount captured — food + delivery + this fee —
  /// but the old formula applied it to the subtotal alone, so every order
  /// under-recovered (about $0.20 on a $25 order, $0.35 on a $220 one) and the
  /// gap widened with basket size.
  ///
  /// The fee sits inside the amount it is charged on, so it is solved rather
  /// than approximated:
  ///   f = (subtotal + other + f) * rate + fixed + flat
  ///   f = ((subtotal + other) * rate + fixed + flat) / (1 - rate)
  ///
  /// [otherCharges] is everything else being captured on the same transaction
  /// (delivery, extra-stop fees). Callers that pass nothing get the same
  /// correct recovery on the subtotal alone.
  static double calculateServiceFee(double subtotal, {double otherCharges = 0}) {
    final base = subtotal + otherCharges;
    final fee =
        ((base * stripeFeeRate) + stripeFixedFee + platformFlatFee) /
        (1 - stripeFeeRate);
    // Never charge more than the cap, no matter how large the basket is.
    final capped = fee > serviceFeeCap ? serviceFeeCap : fee;
    return double.parse(capped.toStringAsFixed(2));
  }

  /// Stripe processing portion only (for reporting).
  static double calculateStripeFee(double subtotal) {
    final fee = (subtotal * stripeFeeRate) + stripeFixedFee;
    return double.parse(fee.toStringAsFixed(2));
  }

  static double defaultDeliveryFee = 775.0; // JMD; overwritten from app_config
  /// Flat delivery fee charged on every grocery delivery (admin-configurable
  /// `grocery_delivery_fee`). The grocery order flow prices delivery at this
  /// flat amount, not per-km. Overwritten from app_config at startup.
  static double groceryDeliveryFee = 500.0; // JMD
  static double pickupServiceFee = 0.0; // JMD; overwritten from app_config

  /// Flat delivery fee for an order sent to a student at their school.
  /// Replaces the distance-based fee entirely: a parent pays the same to send
  /// lunch to school whether the restaurant is around the corner or across
  /// town. Overwritten from app_config (`student_delivery_fee`).
  static double studentDeliveryFee = 350.0; // JMD

  /// How far from the customer a store may be and still appear in listings, in
  /// km. Overwritten from app_config (`browse_max_km`).
  ///
  /// This is a BROWSE limit, separate from `delivery_max_km`, which is what
  /// actually refuses an order. Set it above the delivery radius and customers
  /// will find stores that reject them at checkout.
  // Customers only see stores within this many km of their location; stores
  // farther away are hidden from browse (delivery feasibility/fee is still
  // handled per-order at checkout). Matches `delivery_max_km` so the browse
  // list and what we'll actually deliver stay in step. Set to 0 to disable the
  // filter entirely. Overwritten from app_config (`browse_max_km`) at startup.
  static double browseMaxKm = 25;

  /// Where to measure from when we do not know where the customer is — a fresh
  /// account with no address, or location permission refused.
  ///
  /// Kingston. The alternative is showing every store in the catalogue, which
  /// on a Jamaican launch means showing the 34 Cayman restaurants left over
  /// from the app's previous life. A new customer should see the same Kingston
  /// list a Kingston customer sees. Overwritten from app_config
  /// (`default_origin_lat` / `default_origin_lng`).
  static double defaultOriginLat = 18.0179;
  static double defaultOriginLng = -76.8099;
  static double driverFeePerDelivery = 465.0; // JMD; overwritten from app_config
  static double cardFeePercent = 0;
  static double cashFeePercent = 0;
  static double bankTransferFeePercent = 0;
  static double cardVerificationChargeMin = 0;
  static double cardVerificationChargeMax = 500;

  // Ride promotional banners
  static bool ridePromoFirstRideEnabled = true;
  static String ridePromoFirstRideTitle = 'First ride free!';
  static String ridePromoFirstRideSubtitle = 'Use code FIRSTRIDE at checkout';
  static String ridePromoFirstRideCode = 'FIRSTRIDE';
  static String ridePromoFirstRideCta = 'Book now';
  static String ridePromoReturningTitle = 'Ready for your next ride?';
  static String ridePromoReturningSubtitle =
      'Fast, reliable rides at your fingertips';
  static String ridePromoReturningCta = 'Book a ride';

  // Delivery (distance-based, JMD — J$310–J$390 per mile)
  //
  // These are overwritten from app_config at startup; the literals are the
  // fallback used before config arrives or if the fetch fails. They were left
  // in USD after the JMD redenomination, which meant a delivery fee could
  // render as 3.00 instead of J$465 on the first frame — the same number the
  // app would charge with if config never loaded.
  static double deliveryBaseFee = 465.0; // base fee for first baseMiles
  static double deliveryPerMileFee = 310.0; // per mile, standard
  static double deliveryPerMileFeePeak = 390.0; // per mile, peak
  static double deliveryPerKmFee = 500.0; // per km (fallback)
  static double deliveryBaseMiles = 1.0; // miles included in base fee
  static double deliveryBaseKm = 1.6; // ~1 mile in km (fallback)
  static double deliveryMaxKm = 30.0;
  static double deliverySurgeMultiplier = 1.0; // multiplier, not currency
  static double driverPayPercent = 0.80; // share, not currency
  static double minDeliveryFee = 700.0;
  // Hard maximum delivery fee (JMD). 0 disables the cap. Overridden from
  // app_config `delivery_max_fee` at startup.
  static double maxDeliveryFee = 1250.0;
  static double driverBonusPerOrder = 0.0;

  // Driver pay ($1.50/mile compliance)
  static double driverRatePerMile = 1.50;
  static double driverRatePerKm = 0.93; // $1.50/mi ÷ 1.609
  static double driverRatePerMinute = 0.15;
  static double driverWaitPayPerMinute = 0.20;
  static double driverMinBasePay = 3.0;
  static double driverEarningsFloor = 20.0;
  static double driverBoostAmount = 0.0;
  static const double kmToMiles = 0.621371;

  // Driver order stacking
  static int driverMaxStackOrders = 3;
  static double driverStackDistanceKm = 2.0;
  static int driverStackMaxDelay = 10;
  static double driverStackMinIncrease = 0.30;

  // Driver tiers (score thresholds 0–100)
  static int driverTierSilverScore = 60;
  static int driverTierGoldScore = 75;
  static int driverTierEliteScore = 90;

  // Peak hour pricing
  static double peakAddonFee = 1.0;
  static int peakHoursStart = 11;
  static int peakHoursEnd = 14;
  static int peakHoursStart2 = 18;
  static int peakHoursEnd2 = 21;

  /// Returns true if the current local hour falls within a peak window.
  static bool get isPeakHour {
    final h = DateTime.now().hour;
    return (h >= peakHoursStart && h < peakHoursEnd) ||
        (h >= peakHoursStart2 && h < peakHoursEnd2);
  }

  // Loyalty (DB-driven via app_config; these are fallback defaults)
  // 3 pts per $100 × $1.00/pt = $3 back per $100 spent (3% effective reward).
  static double loyaltyPointValue = 1.00;
  static double loyaltyMaxRedemptionPercent = 0.20;
  static int loyaltyPointsPer100 = 3;
  static int loyaltyTierSilverThreshold = 500;
  static int loyaltyTierGoldThreshold = 2000;
  static int loyaltyTierPlatinumThreshold = 5000;
  static double loyaltyMultiplierBronze = 1.0;
  static double loyaltyMultiplierSilver = 1.25;
  static double loyaltyMultiplierGold = 1.5;
  static double loyaltyMultiplierPlatinum = 2.0;

  // Commission
  static double defaultCommissionRate = 0.15;
  static double restaurantCommissionPct = 0.15;

  // Car Services
  static double carServiceMobileFee = 15.00;
  static double carServicePlatformFeePct = 0.20;
  static double carServiceServiceFee = 2.50;

  // Tips, in JMD. These were US$2/5/10/20 and were missed when the rest of
  // the platform was redenominated, so the chips read "J$2" while meaning a
  // US tip — small enough on a J$ order to look like a mistake by the
  // customer rather than by us.
  static List<double> presetTips = [200, 300, 500, 1000];

  // Subscription (HotBite+) — overridden from app_config table
  static double subscriptionBasicPrice = 12.0;
  static int subscriptionBasicDeliveries = 9;
  static double subscriptionProPrice = 24.0;
  static int subscriptionProDeliveries = 22;
  static double subscriptionMinCart = 15.0;
  static double subscriptionServiceFeeDiscount = 0.50;

  // Ride sharing — overridden from app_config table at startup
  static double airportSurcharge = 10.0;
  static int rideBookingAdvanceDays = 30;
  static int scheduledRideBufferHours = 1;
  static int rideDriverOfferTimeoutSecs = 90;
  static double rideMaxSearchRadiusKm = 30.0;
  static int rideDriverSchedAdvanceHours = 72;

  // Support contact — overridden from app_config table at startup
  static String supportPhone = '';
  static String supportEmail = '';
  static String supportWhatsApp = '';

  // System
  static int orderAssignmentCutoffMinutes = 30;
  static bool maintenanceMode = false;

  // ── Service Toggles (controlled by admin via app_config) ─────────────────
  // Optional verticals fail CLOSED: hidden unless app_config explicitly enables
  // them, so a customer never sees an inactive service if config hasn't loaded
  // or the key is missing. Food & grocery are the core services (default on).
  static bool serviceFoodEnabled = true;
  static bool serviceGroceryEnabled = true;
  static bool serviceRidesEnabled = false;
  static bool serviceLaundryEnabled = false;
  static bool serviceCarServiceEnabled = false;
  static bool serviceGasEnabled = false; // Cooking Gas (LPG) vertical — off by default
  static bool servicePharmacyEnabled = false; // Health & Pharmacy vertical — off until compliance

  // ── Grocery white-label storefront ───────────────────────────────────────
  // Partner grocery stores are anonymised to customers: they never see the real
  // store name (e.g. "Loshusan Supermarket"), only this brand or a per-store
  // public alias. Admin / store owner / driver still see the real name.
  static String groceryPublicBrand = 'HotBite Groceries';

  // Customer bottom-nav tab visibility (admin-controlled via app_config).
  // false = tab hidden from customers entirely.
  static bool screenHomeEnabled = true;
  static bool screenGroceryEnabled = true;
  static bool screenOrdersEnabled = true;
  static bool screenCarServicesEnabled = false;
  static bool screenProfileEnabled = true;
  // Flight-booking module tab (lib/flight). UI demo (mock data).
  static bool screenFlightEnabled = true;

  /// Canonical food categories surfaced on the customer home screen.
  /// Restaurants should tag their menu items with one of these names so they
  /// appear when a customer taps the matching category chip.
  static const List<Map<String, String>> homeFoodCategories = [
    {'emoji': '🍳', 'name': 'Breakfast'},
    {'emoji': '🍔', 'name': 'Fast Food'},
    {'emoji': '🍕', 'name': 'Pizza'},
    {'emoji': '🍗', 'name': 'Chicken'},
    {'emoji': '🌮', 'name': 'Mexican'},
    {'emoji': '🍜', 'name': 'Chinese'},
    {'emoji': '🍣', 'name': 'Sushi'},
    {'emoji': '🥗', 'name': 'Healthy'},
    {'emoji': '🍰', 'name': 'Dessert'},
    {'emoji': '☕', 'name': 'Coffee'},
    {'emoji': '🧋', 'name': 'Drinks'},
    {'emoji': '🌱', 'name': 'Vegan'},
  ];

  /// Just the names from [homeFoodCategories].
  static List<String> get homeFoodCategoryNames =>
      homeFoodCategories.map((c) => c['name']!).toList();
}
