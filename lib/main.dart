import 'dart:async';
import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart' show kIsWeb, kDebugMode;
import 'dart:ui' show PlatformDispatcher;
import 'package:app_tracking_transparency/app_tracking_transparency.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_stripe/flutter_stripe.dart';
import 'package:flutter/services.dart';
import 'l10n/app_localizations.dart';
import 'config/supabase_config.dart';
import 'services/platform/app_config_service.dart';
import 'models/catalog/restaurant_model.dart';
import 'models/ordering/order_model.dart';
import 'providers/auth_user/auth_provider.dart'; // includes guestBrowsingProvider
import 'providers/comms/notification_provider.dart';
import 'providers/platform/theme_provider.dart';
import 'providers/platform/locale_provider.dart';
import 'services/notifications/notification_service.dart';
import 'config/app_constants.dart';
import 'utils/theme_service.dart';
import 'screens/auth/signin_screen.dart';
import 'screens/auth/signup_screen.dart';
import 'screens/auth/forgot_password_screen.dart';
import 'screens/auth/reset_password_screen.dart';
import 'screens/auth/role_selection_screen.dart';
import 'features/auth/screens/auth_launch_gate_screen.dart';
import 'features/customer/screens/customer_onboarding_screen.dart';
import 'features/driver/screens/driver_onboarding_screen.dart';
import 'features/restaurant/screens/restaurant_onboarding_screen.dart';
import 'features/car_services/screens/service_provider_onboarding_screen.dart';
import 'screens/driver/home/driver_dashboard_screen.dart';
import 'screens/driver/deliveries/available_orders_screen.dart';
import 'screens/driver/deliveries/driver_orders_screen.dart';
import 'screens/driver/deliveries/active_deliveries_screen.dart';
import 'screens/driver/deliveries/delivery_history_screen.dart';
import 'screens/driver/home/driver_profile_screen.dart';
import 'screens/admin/people/admin_users_screen.dart';
import 'screens/admin/people/admin_top_customers_screen.dart';
import 'screens/admin/catalog/admin_restaurants_screen.dart';
import 'screens/admin/people/admin_drivers_screen.dart';
import 'screens/customer/home/home_screen.dart';
import 'screens/customer/home/all_restaurants_screen.dart';
import 'screens/customer/home/restaurant_detail_screen.dart';
import 'screens/customer/ordering/cart_screen.dart';
import 'screens/admin/finance/admin_margin_screen.dart';
import 'screens/admin/core/admin_operating_dashboard_screen.dart';
import 'screens/admin/finance/admin_survival_screen.dart';
import 'screens/admin/finance/admin_tithes_screen.dart';
import 'features/concierge/presentation/concierge_screen.dart';
import 'screens/customer/grocery/grocery_cart_screen.dart';
import 'screens/customer/ordering/checkout_screen.dart';
import 'screens/customer/grocery/grocery_checkout_screen.dart';
import 'screens/customer/ordering/multi_restaurant_checkout_screen.dart';
import 'screens/customer/ordering/multi_restaurant_order_detail_screen.dart';
import 'screens/customer/ordering/order_tracking_screen.dart';
import 'screens/customer/account/profile_screen.dart';
import 'screens/customer/home/review_screen.dart';
import 'screens/customer/account/notifications_screen.dart';
import 'screens/customer/rewards/loyalty_screen.dart';
import 'screens/customer/rewards/hotbite_plus_screen.dart';
import 'screens/customer/account/address_book_screen.dart';
import 'screens/customer/ordering/order_history_screen.dart';
import 'screens/customer/rewards/birthday_reward_screen.dart';
import 'screens/customer/rewards/referral_screen.dart';
import 'screens/customer/wallet_payments/earnings_screen.dart';
import 'screens/driver/performance/driver_referral_screen.dart';
import 'screens/driver/onboarding/driver_application_status_screen.dart';
import 'screens/restaurant/marketing/restaurant_referral_screen.dart';
import 'screens/customer/home/favorites_screen.dart';
import 'screens/customer/home/smart_search_screen.dart';
import 'screens/customer/home/restaurant_reviews_screen.dart';
import 'screens/driver/performance/driver_leaderboard_screen.dart';
import 'screens/shared/chat_screen.dart';
import 'screens/shared/call_screen.dart';
import 'models/comms/chat_model.dart';
import 'screens/driver/earnings/driver_earnings_screen.dart';
import 'screens/driver/earnings/driver_wallet_screen.dart';
import 'screens/driver/earnings/advanced_earnings_screen.dart';
import 'screens/driver/performance/driver_performance_screen.dart';
import 'screens/driver/performance/demand_heatmap_screen.dart';
import 'screens/admin/marketing/admin_promos_screen.dart';
import 'screens/admin/marketing/admin_birthday_campaign_screen.dart';
import 'screens/admin/marketing/admin_email_notifications_screen.dart';
import 'screens/admin/operations/admin_chats_screen.dart';
import 'screens/admin/finance/admin_payouts_screen.dart';
import 'screens/admin/finance/admin_financials_screen.dart';
import 'screens/admin/finance/admin_cash_flow_screen.dart';
import 'screens/admin/finance/admin_accounting_export_screen.dart';
import 'screens/admin/ai/admin_analytics_screen.dart';
import 'screens/admin/ai/admin_ai_panel_screen.dart';
import 'screens/admin/ai/admin_ai_operations_screen.dart';
import 'screens/admin/ai_staff/ai_staff_screens.dart';
import 'screens/admin/marketing/admin_ai_banner_studio_screen.dart';
import 'screens/admin/marketing/admin_social_media_screen.dart';
import 'screens/admin/finance/admin_member_savings_report_screen.dart';
import 'screens/admin/marketing/admin_referral_screen.dart';
import 'screens/admin/core/admin_db_health_screen.dart';
import 'screens/admin/core/admin_stuck_operations_screen.dart';
import 'screens/admin/core/admin_reconciliation_screen.dart';
import 'screens/admin/core/admin_config_audit_screen.dart';
import 'screens/admin/core/admin_mock_data_screen.dart';
import 'screens/admin/core/admin_dispute_center_screen.dart';
import 'screens/admin/config/admin_delivery_discount_screen.dart';
import 'screens/admin/core/admin_mfa_setup_screen.dart';
import 'screens/admin/core/admin_gate.dart';
import 'screens/company/my_company_screen.dart';
import 'screens/company/company_dashboard_screen.dart';
import 'screens/admin/operations/admin_pickup_coordinator_screen.dart';
import 'screens/admin/marketing/admin_home_notice_screen.dart';
import 'screens/admin/marketing/admin_app_closure_screen.dart';
import 'screens/customer/rewards/earn_with_hotbite_screen.dart';
import 'screens/customer/rewards/referral_tree_screen.dart';
import 'screens/customer/rewards/referral_tree_diagram_screen.dart';
import 'screens/admin/ai/admin_executive_intelligence_screen.dart';
import 'screens/admin/ai/admin_business_intelligence_screen.dart';
import 'screens/admin/catalog/admin_restaurant_success_screen.dart';
import 'screens/admin/people/admin_driver_performance_screen.dart';
import 'screens/admin/ai/admin_menu_intelligence_screen.dart';
import 'screens/admin/ai/admin_menu_photos_screen.dart';
import 'screens/admin/marketing/admin_reputation_management_screen.dart';
import 'screens/admin/marketing/admin_ratings_reviews_screen.dart';
import 'screens/driver/home/driver_reviews_screen.dart';
import 'screens/driver/home/driver_contract_screen.dart';
import 'models/driver/driver_model.dart';
import 'screens/admin/ai/admin_ops_report_screen.dart';
import 'screens/admin/marketing/admin_marketing_content_screen.dart';
import 'screens/admin/operations/admin_dispatch_optimization_screen.dart';
import 'screens/admin/catalog/admin_restaurant_leads_screen.dart';
import 'screens/admin/ai/admin_workflow_station_screen.dart';
import 'screens/admin/marketing/admin_promotion_agent_screen.dart';
import 'screens/admin/people/admin_customer_retention_screen.dart';
import 'screens/admin/ai/admin_ask_ai_screen.dart';
import 'screens/admin/finance/admin_banking_screen.dart';
import 'screens/admin/operations/admin_escalation_queue_screen.dart';
import 'screens/admin/operations/admin_disputes_screen.dart';
import 'screens/admin/config/admin_feedback_screen.dart';
import 'screens/admin/finance/admin_surge_screen.dart';
import 'screens/admin/marketing/admin_banners_screen.dart';
import 'screens/admin/catalog/admin_categories_screen.dart';
import 'screens/admin/operations/admin_orders_screen.dart';
import 'screens/admin/people/admin_lookup_screen.dart';
import 'screens/admin/finance/admin_contract_screen_v2.dart';
import 'screens/admin/config/admin_regions_screen.dart';
import 'screens/admin/marketing/admin_ads_screen.dart';
import 'screens/admin/marketing/admin_ads_review_screen.dart';
import 'screens/admin/finance/admin_pricing_screen.dart';
import 'screens/admin/finance/admin_driver_pay_screen.dart';
import 'screens/admin/finance/admin_float_screen.dart';
import 'screens/admin/operations/admin_travel_bookings_screen.dart';
import 'screens/admin/config/admin_services_screen.dart';
import 'screens/admin/catalog/admin_hotbite_picks_screen.dart';
import 'screens/admin/catalog/admin_menu_filters_screen.dart';
import 'screens/admin/people/admin_driver_priority_screen.dart';
import 'screens/admin/finance/admin_priority_delivery_screen.dart';
import 'widgets/comms/incoming_call_listener.dart';
import 'widgets/home/sponsored_ad_carousel.dart' show sponsoredAdRouteObserver;
import 'screens/splash_screen.dart';
import 'screens/maintenance_screen.dart';
import 'widgets/common/role_guard.dart';
import 'screens/customer/wallet_payments/refund_dispute_screen.dart';
import 'screens/customer/ordering/group_order_screen.dart';
import 'screens/customer/ordering/group_order_detail_screen.dart';
import 'screens/customer/rewards/subscription_screen.dart';
import 'screens/customer/account/feedback_screen.dart';
import 'screens/customer/wallet_payments/wallet_screen.dart';
import 'screens/restaurant/home/restaurant_dashboard_screen.dart';
import 'screens/restaurant/orders/restaurant_order_management_screen.dart';
import 'web/restaurant/restaurant_web_app.dart';
import 'web/customer/customer_web_app.dart';
import 'web/driver/driver_web_app.dart';
import 'screens/restaurant/home/restaurant_analytics_screen.dart';
import 'screens/restaurant/home/restaurant_settings_screen.dart';
import 'screens/restaurant/menu/menu_management_screen.dart';
import 'screens/restaurant/menu/grocery_management_screen.dart';
import 'screens/admin/catalog/admin_grocery_stores_screen.dart';
import 'screens/admin/finance/admin_peak_time_screen.dart';
import 'screens/admin/finance/admin_payout_batch_screen.dart';
import 'screens/admin/people/student_verification_admin_screen.dart';
import 'screens/customer/account/student_verification_screen.dart';
import 'screens/restaurant/marketing/restaurant_loyalty_screen.dart';
import 'screens/restaurant/marketing/restaurant_offer_screen.dart';
import 'screens/restaurant/marketing/restaurant_ads_screen.dart';
import 'screens/restaurant/home/restaurant_contract_screen.dart';
import 'screens/admin/marketing/admin_loyalty_screen.dart';
import 'screens/admin/finance/admin_earnings_screen.dart';
import 'screens/admin/finance/admin_platform_earnings_screen.dart';
import 'screens/admin/catalog/admin_mealhub_screen.dart';
import 'screens/admin/catalog/admin_meal_plans_screen.dart';
import 'screens/admin/config/admin_shipping_companies_screen.dart';
import 'screens/admin/operations/admin_package_deliveries_screen.dart';
import 'modules/rides/screens/admin/admin_rides_screen.dart';
import 'screens/shared/app_settings_screen.dart';
import 'screens/shared/theme_screen.dart';
import 'screens/main_navigation_screen.dart';
// Car Services module
import 'modules/car_services/screens/customer/car_services_home_screen.dart';
import 'modules/gas/screens/customer/gas_landing_screen.dart';
import 'modules/pharmacy/screens/customer/pharmacy_landing_screen.dart';
import 'modules/pharmacy/screens/pharmacy/pharmacy_dashboard_screen.dart';
import 'modules/pharmacy/screens/driver/pharmacy_driver_screen.dart';
import 'modules/pharmacy/screens/admin/pharmacy_admin_screen.dart';
import 'modules/gas/screens/supplier/gas_supplier_dashboard_screen.dart';
import 'modules/gas/screens/admin/gas_admin_screen.dart';
import 'modules/car_services/screens/customer/car_service_provider_detail_screen.dart';
import 'modules/car_services/screens/customer/car_service_booking_screen.dart';
import 'modules/car_services/screens/customer/car_service_booking_summary_screen.dart';
import 'modules/car_services/screens/customer/car_service_tracking_screen.dart';
import 'modules/car_services/screens/customer/car_service_my_bookings_screen.dart';
import 'modules/car_services/screens/customer/car_service_history_screen.dart';
import 'modules/car_services/screens/customer/my_vehicles_screen.dart';
import 'modules/car_services/screens/provider/car_service_provider_dashboard_screen.dart';
import 'modules/car_services/screens/provider/car_service_provider_bookings_screen.dart';
import 'modules/car_services/screens/provider/car_service_provider_booking_detail_screen.dart';
import 'modules/car_services/screens/provider/car_service_provider_services_screen.dart';
import 'modules/car_services/screens/provider/car_service_provider_availability_screen.dart';
import 'modules/car_services/screens/provider/car_service_provider_earnings_screen.dart';
import 'modules/car_services/screens/provider/car_service_provider_profile_screen.dart';
import 'modules/car_services/screens/admin/car_service_admin_screen.dart';
// Laundry module
import 'modules/laundry/screens/customer/laundry_home_screen.dart';
import 'modules/laundry/screens/customer/laundry_booking_screen.dart';
import 'modules/laundry/screens/customer/laundry_tracking_screen.dart';
import 'modules/laundry/screens/customer/laundry_history_screen.dart';
import 'modules/laundry/screens/provider/laundry_provider_dashboard_screen.dart';
import 'modules/laundry/screens/provider/laundry_provider_onboarding_screen.dart';
import 'modules/laundry/screens/admin/admin_laundry_screen.dart';
import 'modules/car_services/models/index.dart' show CarServiceBooking;
// Rides module
import 'modules/rides/screens/customer/rides_booking_home.dart';
import 'modules/rides/screens/customer/searching_driver_screen.dart';
import 'modules/rides/screens/customer/active_ride_screen.dart';
import 'modules/rides/screens/customer/ride_history_screen.dart';
import 'modules/rides/screens/customer/passenger_bidding_screens.dart';
import 'modules/rides/screens/customer/ride_safety.dart';
import 'modules/rides/screens/customer/ride_rating_screen.dart';
import 'modules/rides/screens/driver/driver_mode_screen.dart';
import 'modules/rides/screens/driver/driver_bidding_screen.dart';
import 'modules/rides/screens/driver/driver_trip_screen.dart';
import 'modules/rides/screens/driver/active_ride_driver_screen.dart';
import 'modules/rides/screens/driver/driver_ride_history_screen.dart';
import 'modules/rides/screens/driver/driver_schedule_screen.dart';
import 'modules/packages/screens/customer/shipping_company_screen.dart';
import 'modules/packages/screens/driver/package_request_card.dart';
import 'modules/packages/models/package_delivery_request.dart';
// Compliance / Legal screens
import 'screens/legal/legal_center_screen.dart';
import 'screens/legal/privacy_policy_screen.dart';
import 'screens/legal/terms_conditions_screen.dart';
import 'screens/legal/refund_policy_screen.dart';
import 'screens/legal/cancellation_policy_screen.dart';
import 'screens/legal/driver_safety_policy_screen.dart';
import 'screens/legal/provider_terms_screen.dart';
import 'screens/legal/subscription_terms_screen.dart';
import 'screens/legal/about_screen.dart';
import 'screens/legal/delete_account_screen.dart';
import 'screens/legal/data_deletion_request_screen.dart';
import 'screens/legal/contact_support_screen.dart';
import 'screens/permissions/permission_explanation_screen.dart';
import 'screens/shared/report_user_screen.dart';
import 'screens/admin/operations/admin_support_requests_screen.dart';
import 'screens/admin/people/admin_deletion_requests_screen.dart';
import 'screens/admin/config/admin_call_fallback_log_screen.dart';
import 'screens/admin/ai/ai_decision_room.dart';
import 'screens/restaurant/staff/staff_management_screen.dart';
import 'screens/restaurant/orders/cashier_shift_screen.dart';
import 'screens/staff/accept_staff_invite_screen.dart';
import 'screens/admin/operations/admin_chat_reports_screen.dart';
import 'screens/stripe/earnings_dashboard_screen.dart';
import 'screens/stripe/payout_setup_screen.dart';
import 'screens/stripe/admin_payout_requests_screen.dart';

import 'utils/app_logger.dart';
import 'utils/app_theme.dart';
import 'services/core/cache_service.dart';
import 'services/user/last_address_store.dart';
import 'services/catalog/catalog_cache.dart';
import 'screens/admin/host_rewards/admin_host_rewards_screen.dart';
import 'screens/customer/host_rewards/host_referral_scan_screen.dart';
import 'screens/host/host_dashboard_screen.dart';
import 'providers/platform/feature_providers.dart';
import 'firebase_options.dart';

/// Entrypoint for the headless engine iOS starts when a VoIP push wakes a killed
/// app with no UI (see AppDelegate.ensureCallkitPlugin). That engine exists only
/// to host the CallKit plugin so the call can ring; it must NOT boot the app
/// (Supabase, Firebase, UI) — the normal [main] engine does that once the user
/// answers and the UI scene connects.
@pragma('vm:entry-point')
void voipBackgroundMain() {
  WidgetsFlutterBinding.ensureInitialized();
}

void main() {
  runZonedGuarded(
    () async {
      // ensureInitialized must be called inside the same zone as runApp.
      WidgetsFlutterBinding.ensureInitialized();

      // Larger image cache so list images aren't evicted + re-decoded when the
      // user scrolls back up — a common cause of repeat-scroll jank in
      // image-heavy lists. Decoded bitmaps are already downscaled via
      // AppCachedImage's memCacheWidth, so this stays well-bounded.
      PaintingBinding.instance.imageCache.maximumSizeBytes = 200 << 20; // 200 MB
      PaintingBinding.instance.imageCache.maximumSize = 400; // decoded images

      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
      ]);

      // Keep only the minimum boot dependencies on the critical path, and make
      // sure NONE of them can hang the launch. A flaky network used to let
      // Supabase's session-restore/token-refresh stall forever, leaving the app
      // frozen on the blank native screen *before* the splash ever appeared.
      // Each essential init now has its own timeout and is non-fatal; the app
      // always proceeds to runApp and recovers (retries/lazy-loads) afterwards.
      //
      // On web, pass explicit options so Firebase doesn't depend on a JS
      // script timing race. On Android/iOS, options=null reads from the
      // platform config files (google-services.json / GoogleService-Info.plist).
      Future<void> boot(String what, Future<void> Function() fn,
          {int seconds = 12}) async {
        try {
          await fn().timeout(Duration(seconds: seconds));
        } catch (e) {
          AppLogger.error('[Main] boot "$what" failed/timed out: $e');
        }
      }

      // Firebase + Supabase are essential but local-fast; cap them so a bad
      // network can't freeze the splash. Run in parallel.
      await Future.wait([
        boot('firebase', () => Firebase.initializeApp(
              options: kIsWeb ? DefaultFirebaseOptions.web : null,
            )),
        boot('supabase', () => SupabaseConfig.initialize()),
      ]);

      // Disk-backed caches only speed up first paint — never block launch on
      // them. Short timeout, and they keep loading in the background.
      unawaited(boot('cache', () => CacheService.init(), seconds: 6));
      unawaited(boot('last-address', () => LastAddressStore.init(), seconds: 6));
      unawaited(boot('catalog-cache', () => CatalogCache.init(), seconds: 6));

      // Initialize Stripe with the compiled-in key as a bootstrap value.
      // The real key (live or test) is loaded from app_config in
      // _hydrateDeferredStartup() and synced to Stripe.publishableKey there.
      // Do NOT guard on stripeIsTestMode here — the DB key may override it.
      if (!kIsWeb) {
        final stripeKey = AppConstants.stripePublishableKey;
        if (stripeKey.isNotEmpty) {
          Stripe.publishableKey = stripeKey;
          // Only set a merchant id when one is configured (Apple Pay). An
          // unregistered id makes applySettings() throw on iOS and breaks the
          // card sheet, so leave it unset when empty.
          if (AppConstants.stripeMerchantId.isNotEmpty) {
            Stripe.merchantIdentifier = AppConstants.stripeMerchantId;
          }
          Stripe.instance.applySettings().catchError((e) {
            AppLogger.error('[Stripe] applySettings failed: $e');
          });
        }
      }
      AppLogger.info(
        '[Main] After config load — defaultDeliveryFee=${AppConstants.defaultDeliveryFee}, baseFee=${AppConstants.deliveryBaseFee}',
      );

      FlutterError.onError = (FlutterErrorDetails details) {
        // silent=true means the widget already handled it (e.g. image 404 with errorWidget).
        // Logging those as "Uncaught" is misleading noise — skip them.
        if (details.silent) return;
        AppLogger.error(
          '[Flutter] Uncaught: ${details.exception}\n${details.stack}',
        );
      };

      // Catch native/platform errors that bypass the Flutter framework
      // (e.g. failed channel calls, plugin exceptions on iOS/Android).
      PlatformDispatcher.instance.onError = (error, stack) {
        AppLogger.error('[PlatformDispatcher] Uncaught: $error\n$stack');
        if (kDebugMode) {
          // In debug mode let Flutter's default handler also run so the
          // red-screen overlay still appears for easy diagnosis.
          return false;
        }
        // In release mode swallow the error — prevents hard crash and lets
        // the app continue (or show the ErrorWidget) instead of force-closing.
        return true;
      };

      // Replace the default red crash widget — show the real exception in
      // debug/web so we can diagnose it; hide in release on non-web.
      ErrorWidget.builder = (FlutterErrorDetails details) {
        AppLogger.error('[ErrorWidget] ${details.exception}');
        AppLogger.error('[ErrorWidget] ${details.stack}');
        final msg = details.exception.toString();
        // The first few app stack frames — enough to point at the file:line
        // that threw, without dumping the whole framework trace.
        final where = (details.stack?.toString() ?? '')
            .split('\n')
            .where((l) => l.contains('package:food_driver/'))
            .take(4)
            .join('\n');
        return Material(
          color: Colors.white,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    color: Colors.redAccent,
                    size: 52,
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Something went wrong',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  SelectableText(
                    msg,
                    style: TextStyle(color: Colors.grey),
                    textAlign: TextAlign.center,
                  ),
                  if (where.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    SelectableText(
                      where,
                      style: const TextStyle(color: Colors.black54, fontSize: 11),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      };

      runApp(const ProviderScope(child: MyApp()));

      // Request App Tracking Transparency permission on iOS — done after runApp
      // so it never blocks the first frame. ATT only needs to fire before data
      // is actually collected; SDK initialisation is fine beforehand.
      if (!kIsWeb) {
        Future.microtask(() async {
          try {
            final status =
                await AppTrackingTransparency.trackingAuthorizationStatus;
            if (status == TrackingStatus.notDetermined) {
              await Future.delayed(const Duration(milliseconds: 200));
              await AppTrackingTransparency.requestTrackingAuthorization();
            }
          } catch (_) {}
        });
      }
    },
    (error, stack) {
      AppLogger.error('[Zone] Uncaught: $error\n$stack');
    },
  );
}

/// Global scroll behavior: smooth iOS-style bouncing physics on every platform,
/// plus full pointer support (touch, mouse, trackpad, stylus) so wheel and
/// drag-to-scroll feel buttery across the whole app.
class SmoothScrollBehavior extends MaterialScrollBehavior {
  const SmoothScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
    PointerDeviceKind.invertedStylus,
    PointerDeviceKind.unknown,
  };

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    return const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());
  }

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    // Remove Android's stretch/glow overscroll indicator — bouncing physics
    // already communicate the boundary, the visual effect just adds jank.
    return child;
  }
}

class MyApp extends ConsumerStatefulWidget {
  const MyApp({super.key});

  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp> with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  bool _startupHydrated = false;
  Timer? _sessionRefreshTimer;
  AppLinks? _appLinks;
  StreamSubscription<Uri>? _linkSub;

  /// Host Rewards deep links: a scanned QR / tapped link of the form
  /// https://thehotbite.com/host/HBHOST-XXXX (or any URI containing the code)
  /// opens the claim screen with the code pre-filled. In-app scan still works
  /// without this; it's the smooth path for a link opened outside the app.
  Future<void> _initDeepLinks() async {
    _appLinks = AppLinks();
    try {
      final initial = await _appLinks!.getInitialLink();
      if (initial != null) _handleDeepLink(initial);
    } catch (_) {/* no initial link */}
    _linkSub = _appLinks!.uriLinkStream.listen(
      _handleDeepLink,
      onError: (_) {},
    );
  }

  void _handleDeepLink(Uri uri) {
    final match =
        RegExp(r'HBHOST-[A-Za-z0-9]+', caseSensitive: false).firstMatch(uri.toString());
    if (match == null) return;
    final code = match.group(0)!.toUpperCase();
    // Defer so the navigator exists even on a cold start.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _navigatorKey.currentState
          ?.pushNamed('/host-referral-scan', arguments: code);
    });
  }

  void _startSessionTimer() {
    _sessionRefreshTimer?.cancel();
    // Supabase JWTs expire in 60 min — refresh every 45 min to keep the
    // session alive for as long as the user has the app open.
    _sessionRefreshTimer = Timer.periodic(
      const Duration(minutes: 45),
      (_) => _refreshSession(),
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startSessionTimer();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _hydrateDeferredStartup();
    });

    // Start listening for admin pricing changes in real time
    ref.read(appConfigRealtimeProvider);

    // Share navigator key with notification service for tap navigation
    NotificationService.navigatorKey = _navigatorKey;

    // Host Rewards (and future) deep links.
    unawaited(_initDeepLinks());

    ref.listenManual<AuthState>(authNotifierProvider, (previous, next) {
      final wasAuthenticated = previous?.isAuthenticated ?? false;
      final isSignedOut = wasAuthenticated && !next.isAuthenticated;

      if (isSignedOut) {
        // Debounce: wait 2 s before treating this as a real sign-out.
        // Supabase can emit a transient unauthenticated state during a
        // token refresh on Android resume — jumping to home immediately
        // would look like the app "restarted" to the user.
        Future.delayed(const Duration(milliseconds: 2000), () {
          if (!mounted) return;
          final currentAuth = ref.read(authNotifierProvider);
          // Auth recovered within the window — do nothing.
          if (currentAuth.isAuthenticated) return;
          // Re-enable guest browsing so the home screen loads for the
          // signed-out user without requiring re-registration.
          ref.read(guestBrowsingProvider.notifier).state = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            // On web, return to the launch gate ('/') which renders the web
            // customer/restaurant shell. '/home' is the MOBILE nav screen and
            // must not be shown in the browser.
            _navigatorKey.currentState?.pushNamedAndRemoveUntil(
              kIsWeb ? '/' : '/home',
              (route) => false,
            );
          });
        });
      }

      // FCM topic subscriptions/unsubscriptions are handled inside AuthNotifier
      // (_subscribeToUserTopics / _unsubscribeFromAllTopics) — don't duplicate here.
      // Only save the FCM token on auth events (token may not be available at init).
      if (next.isAuthenticated) {
        unawaited(NotificationService().saveFCMToken());
      }
    });
  }

  Future<void> _hydrateDeferredStartup() async {
    await Future.wait([
      AppConfigService(SupabaseConfig.client).load(),
      ThemeService.load(),
      _refreshSession(),
    ]);

    if (!mounted) return;

    // Re-sync Stripe publishable key now that app_config has been loaded from DB.
    // The key set in main() uses the compiled default (pk_test_...); the live key
    // only becomes available after AppConfigService.load() above.
    if (!kIsWeb) {
      final dbKey = AppConstants.stripePublishableKey;
      if (dbKey.isNotEmpty && Stripe.publishableKey != dbKey) {
        Stripe.publishableKey = dbKey;
        Stripe.instance.applySettings().catchError((_) {});
      }
    }

    // Bump configVersionProvider so maintenanceModeProvider (and any other
    // provider watching config) re-evaluates with the values just loaded from DB.
    ref.read(configVersionProvider.notifier).state++;
    // Screen-visibility flags are now loaded — let the customer nav render.
    ref.read(configReadyProvider.notifier).state = true;
    setState(() {
      _startupHydrated = true;
    });
  }

  Future<void> _refreshSession() async {
    try {
      final session = SupabaseConfig.client.auth.currentSession;
      // No session to refresh — skip silently.
      if (session == null) return;
      // Supabase auto-refreshes tokens; only force-refresh if the JWT
      // expires within the next 10 minutes to avoid triggering unnecessary
      // null auth-state events that can look like a sign-out on resume.
      final expiresAt = session.expiresAt;
      if (expiresAt != null) {
        final expiry = DateTime.fromMillisecondsSinceEpoch(expiresAt * 1000);
        if (expiry.difference(DateTime.now()).inMinutes > 10) return;
      }
      await SupabaseConfig.client.auth.refreshSession();
    } catch (_) {
      // Not signed in yet or refresh failed — ignore.
    }
  }

  @override
  void dispose() {
    _sessionRefreshTimer?.cancel();
    _linkSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    if (lifecycle == AppLifecycleState.resumed) {
      // Silently refresh the Supabase JWT and reset the periodic timer.
      // No setState — the navigator stack is already intact on warm resume.
      _refreshSession();
      _startSessionTimer();
    }
  }

  // Set at build time via --dart-define=WEB_MODE=restaurant|admin|full
  static const _webMode = String.fromEnvironment(
    'WEB_MODE',
    defaultValue: 'full',
  );

  static Widget _getHomeForRole(String? role) {
    switch (role) {
      case 'customer':
      case 'user':
        if (kIsWeb && (_webMode == 'full' || _webMode == 'customer')) {
          return const CustomerWebApp();
        }
        return const MainNavigationScreen();
      case 'driver':
        if (kIsWeb) return const DriverWebApp();
        return const DriverDashboardScreen();
      case 'restaurant':
        if (kIsWeb) return const RestaurantWebApp();
        return const RestaurantDashboardScreen();
      case 'admin':
        // Two-step verification gate — checks (async) whether the admin still
        // needs to step up from aal1 and shows the challenge before the console
        // loads. Renders the web or mobile console internally.
        return const AdminGate();
      case 'service_provider':
        return const CarServiceProviderDashboardScreen();
      case 'laundry_provider':
        return const LaundryProviderDashboardScreen();
      case 'host':
        return const HostDashboardScreen();
      default:
        // Unknown/null role must never silently show the customer screen.
        // Return the gate — AuthLaunchGateScreen will sign them out.
        return const AuthLaunchGateScreen();
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authNotifierProvider);
    final themeMode = ref.watch(themeModeProvider);
    final locale = ref.watch(localeProvider);
    final isMaintenance = ref.watch(maintenanceModeProvider);
    // Initialize notifications
    ref.watch(initNotificationProvider);
    final _ = _startupHydrated;

    // Admins can still log in during maintenance to monitor / fix issues.
    final isAdmin = authState.user?.role == 'admin';
    if (isMaintenance && !isAdmin) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: themeMode,
        scrollBehavior: const SmoothScrollBehavior(),
        home: const MaintenanceScreen(),
      );
    }

    return IncomingCallListener(
      navigatorKey: _navigatorKey,
      child: MaterialApp(
        navigatorKey: _navigatorKey,
        navigatorObservers: [sponsoredAdRouteObserver],
        title: 'HotBite',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: themeMode,
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        scrollBehavior: const SmoothScrollBehavior(),
        home: const AppLaunchSplash(),
        onGenerateRoute: (settings) {
          switch (settings.name) {
            case '/':
              return MaterialPageRoute(
                builder: (context) => const AuthLaunchGateScreen(),
              );
            case '/role-selection':
              return MaterialPageRoute(
                builder: (context) => const RoleSelectionScreen(),
              );
            case '/onboarding/customer':
              if (authState.isAuthenticated) {
                return MaterialPageRoute(
                  builder: (context) => RoleGuard(
                    allowedRoles: const ['user', 'customer', 'admin'],
                    child: _getHomeForRole(authState.user?.role),
                  ),
                );
              }
              return MaterialPageRoute(
                builder: (context) => const CustomerOnboardingScreen(),
              );
            case '/onboarding/driver':
              if (authState.isAuthenticated) {
                return MaterialPageRoute(
                  builder: (context) => RoleGuard(
                    allowedRoles: const ['driver', 'admin'],
                    child: _getHomeForRole(authState.user?.role),
                  ),
                );
              }
              return MaterialPageRoute(
                builder: (context) => const DriverOnboardingScreen(),
              );
            case '/onboarding/restaurant':
              if (authState.isAuthenticated) {
                return MaterialPageRoute(
                  builder: (context) => RoleGuard(
                    allowedRoles: const ['restaurant', 'admin'],
                    child: _getHomeForRole(authState.user?.role),
                  ),
                );
              }
              return MaterialPageRoute(
                builder: (context) => const RestaurantOnboardingScreen(),
              );
            case '/onboarding/service-provider':
              return MaterialPageRoute(
                builder: (context) => const ServiceProviderOnboardingScreen(),
              );
            case '/join/driver':
              return MaterialPageRoute(
                builder: (context) => const DriverOnboardingScreen(),
              );
            case '/join/restaurant':
              return MaterialPageRoute(
                builder: (context) => const RestaurantOnboardingScreen(),
              );
            case '/signin':
              return MaterialPageRoute(
                builder: (context) => const SignInScreen(),
              );
            case '/signin/customer':
              return MaterialPageRoute(
                builder: (context) => const SignInScreen(role: 'user'),
              );
            case '/signin/driver':
              return MaterialPageRoute(
                builder: (context) => const SignInScreen(role: 'driver'),
              );
            case '/signin/restaurant':
              return MaterialPageRoute(
                builder: (context) => const SignInScreen(role: 'restaurant'),
              );
            case '/signup':
              final role = settings.arguments as String? ?? 'user';
              return MaterialPageRoute(
                builder: (context) => SignUpScreen(role: role),
              );
            case '/forgot-password':
              return MaterialPageRoute(
                builder: (context) => const ForgotPasswordScreen(),
              );
            case '/reset-password':
              return MaterialPageRoute(
                builder: (context) => const ResetPasswordScreen(),
              );
            case '/home':
              // No RoleGuard — guests can browse; MainNavigationScreen handles
              // null user state and prompts sign-in for protected actions.
              return MaterialPageRoute(
                builder: (context) => const MainNavigationScreen(),
              );
            // Driver Routes
            case '/driver-dashboard':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['driver'],
                  child: DriverDashboardScreen(),
                ),
              );
            case '/driver-application-status':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['driver'],
                  child: DriverApplicationStatusScreen(),
                ),
              );
            case '/driver-orders':
              final tab = settings.arguments is int
                  ? settings.arguments as int
                  : 0;
              return MaterialPageRoute(
                builder: (context) => RoleGuard(
                  allowedRoles: const ['driver'],
                  child: DriverOrdersScreen(initialTab: tab),
                ),
              );
            case '/available-orders':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['driver'],
                  child: AvailableOrdersScreen(),
                ),
              );
            case '/active-deliveries':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['driver'],
                  child: ActiveDeliveriesScreen(),
                ),
              );
            case '/delivery-history':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['driver'],
                  child: DeliveryHistoryScreen(),
                ),
              );
            case '/driver-profile':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['driver'],
                  child: DriverProfileScreen(),
                ),
              );
            // Admin Routes
            case '/admin-dashboard':
              return MaterialPageRoute(
                builder: (context) => RoleGuard(
                  allowedRoles: const ['admin'],
                  // Every login / redirect path lands on '/admin-dashboard', so
                  // the two-step verification gate lives HERE. AdminGate shows
                  // the TOTP challenge when needed, then the web or mobile
                  // console (it picks based on platform).
                  child: const AdminGate(),
                ),
              );
            case '/admin-operating-dashboard':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminOperatingDashboardScreen(),
                ),
              );
            case '/admin-survival':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminSurvivalScreen(),
                ),
              );
            case '/admin-margins':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminMarginScreen(),
                ),
              );
            case '/admin-users':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminUsersScreen(),
                ),
              );
            case '/admin-top-customers':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminTopCustomersScreen(),
                ),
              );
            case '/my-company':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['user', 'customer', 'admin', 'driver', 'restaurant'],
                  child: MyCompanyScreen(),
                ),
              );
            case '/company-dashboard':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['user', 'customer', 'admin', 'driver', 'restaurant'],
                  child: CompanyDashboardScreen(),
                ),
              );
            case '/admin-mfa-setup':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminMfaSetupScreen(),
                ),
              );
            case '/admin-restaurants':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminRestaurantsScreen(),
                ),
              );
            case '/admin-host-rewards':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminHostRewardsScreen(),
                ),
              );
            case '/host-referral-scan':
              // Customer: scan/enter a host QR code. Optional String arg = a
              // code from a deep link to claim immediately.
              return MaterialPageRoute(
                builder: (context) => HostReferralScanScreen(
                  initialCode: settings.arguments is String
                      ? settings.arguments as String
                      : null,
                ),
              );
            case '/host-dashboard':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['host', 'admin'],
                  child: HostDashboardScreen(),
                ),
              );
            case '/admin-drivers':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminDriversScreen(),
                ),
              );
            // Customer Routes
            case '/customer-home':
              // No RoleGuard — guests can view the home screen.
              return MaterialPageRoute(
                builder: (context) => const CustomerHomeScreen(),
              );
            case '/all-restaurants':
              // No RoleGuard — guests may browse the restaurant list.
              return MaterialPageRoute(
                builder: (context) => const AllRestaurantsScreen(),
              );
            // Restaurant Routes
            case '/restaurant-dashboard':
              return MaterialPageRoute(
                builder: (context) => RoleGuard(
                  allowedRoles: const ['restaurant'],
                  child:
                      (kIsWeb &&
                          (_webMode == 'full' || _webMode == 'restaurant'))
                      ? const RestaurantWebApp()
                      : const RestaurantDashboardScreen(),
                ),
              );
            case '/restaurant-orders':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['restaurant'],
                  child: RestaurantOrderManagementScreen(),
                ),
              );
            case '/restaurant-analytics':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['restaurant'],
                  child: RestaurantAnalyticsScreen(),
                ),
              );
            case '/restaurant-settings':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['restaurant'],
                  child: RestaurantSettingsScreen(),
                ),
              );
            case '/menu-management':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['restaurant'],
                  child: MenuManagementScreen(),
                ),
              );
            case '/grocery-management':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['restaurant'],
                  child: GroceryManagementScreen(),
                ),
              );
            case '/admin-grocery-products':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminGroceryStoresScreen(),
                ),
              );
            case '/admin-hotbite-picks':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminHotBitePicksScreen(),
                ),
              );
            case '/admin-menu-filters':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminMenuFiltersScreen(),
                ),
              );
            case '/admin-driver-priority':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminDriverPriorityScreen(),
                ),
              );
            case '/admin-priority-delivery':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminPriorityDeliveryScreen(),
                ),
              );
            case '/admin-peak-time':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminPeakTimeScreen(),
                ),
              );
            case '/admin-student-verification':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: StudentVerificationAdminScreen(),
                ),
              );
            case '/student-verification':
              return MaterialPageRoute(
                builder: (context) => const StudentVerificationScreen(),
              );
            case '/restaurant-detail':
              // No RoleGuard — guests may view restaurant menus and pricing.
              // Auth-required actions (add to cart) are guarded inside the screen.
              if (settings.arguments is! Restaurant) return null;
              final restaurant = settings.arguments as Restaurant;
              return MaterialPageRoute(
                builder: (context) =>
                    RestaurantDetailScreen(restaurant: restaurant),
              );
            case '/cart':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['user'],
                  child: CartScreen(),
                ),
              );
            case '/concierge':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['user'],
                  child: ConciergeScreen(),
                ),
              );
            case '/grocery-concierge':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['user'],
                  child: ConciergeScreen(grocery: true),
                ),
              );
            case '/grocery-cart':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['user'],
                  child: GroceryCartScreen(),
                ),
              );
            case '/checkout':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['user'],
                  child: CheckoutScreen(),
                ),
              );
            case '/grocery-checkout':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['user'],
                  child: GroceryCheckoutScreen(),
                ),
              );
            case '/multi-restaurant-checkout':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['user'],
                  child: MultiRestaurantCheckoutScreen(),
                ),
              );
            case '/multi-order-detail':
              final mid = settings.arguments as String?;
              return MaterialPageRoute(
                builder: (context) => RoleGuard(
                  allowedRoles: const ['user'],
                  child: MultiRestaurantOrderDetailScreen(
                    masterOrderId: mid ?? '',
                  ),
                ),
              );
            case '/order-tracking':
              final orderId = settings.arguments as String?;
              return MaterialPageRoute(
                builder: (context) => RoleGuard(
                  allowedRoles: const ['user'],
                  child: OrderTrackingScreen(orderId: orderId),
                ),
              );
            case '/customer-profile':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['user'],
                  child: CustomerProfileScreen(),
                ),
              );
            case '/review':
              if (settings.arguments is! Order) return null;
              final order = settings.arguments as Order;
              return MaterialPageRoute(
                builder: (context) => RoleGuard(
                  allowedRoles: const ['user'],
                  child: ReviewScreen(order: order),
                ),
              );
            case '/notifications':
              // Notifications are per-user and available to every signed-in
              // role (driver, restaurant, admin, etc.) — not just customers.
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: [
                    'user',
                    'customer',
                    'driver',
                    'restaurant',
                    'admin',
                    'service_provider',
                    'laundry_provider',
                  ],
                  child: NotificationsScreen(),
                ),
              );
            case '/loyalty':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['user'],
                  child: LoyaltyScreen(),
                ),
              );
            case '/hotbite-plus':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['user', 'customer'],
                  child: HotBitePlusScreen(),
                ),
              );
            case '/address-book':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['user'],
                  child: AddressBookScreen(),
                ),
              );
            case '/order-history':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['user'],
                  child: OrderHistoryScreen(),
                ),
              );
            case '/birthday-reward':
              final args = settings.arguments as Map<String, dynamic>?;
              return MaterialPageRoute(
                builder: (context) => RoleGuard(
                  allowedRoles: const ['user'],
                  child: BirthdayRewardScreen(
                    promoCode: args?['promoCode'] as String?,
                  ),
                ),
              );
            case '/driver-earnings':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['driver'],
                  child: DriverEarningsScreen(),
                ),
              );
            case '/driver-wallet':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['driver'],
                  child: DriverWalletScreen(),
                ),
              );
            case '/driver-earnings-advanced':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['driver'],
                  child: AdvancedEarningsScreen(),
                ),
              );
            case '/driver-performance':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['driver'],
                  child: DriverPerformanceScreen(),
                ),
              );
            case '/driver-heatmap':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['driver'],
                  child: DemandHeatmapScreen(),
                ),
              );
            case '/admin-promos':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminPromosScreen(),
                ),
              );
            case '/admin-birthday-campaign':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminBirthdayCampaignScreen(),
                ),
              );
            case '/admin-email-notifications':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminEmailNotificationsScreen(),
                ),
              );
            case '/admin-chats':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminChatsScreen(),
                ),
              );
            case '/admin-payouts':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminPayoutsScreen(),
                ),
              );
            case '/admin-banking':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminBankingScreen(),
                ),
              );
            case '/admin-payout-batch':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminPayoutBatchScreen(),
                ),
              );
            case '/admin-financials':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminFinancialsScreen(),
                ),
              );
            case '/admin-cash-flow':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminCashFlowScreen(),
                ),
              );
            case '/admin-accounting-export':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminAccountingExportScreen(),
                ),
              );
            case '/admin-db-health':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminDbHealthScreen(),
                ),
              );
            case '/admin-analytics':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminAnalyticsScreen(),
                ),
              );
            case '/admin-ai-panel':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminAiPanelScreen(),
                ),
              );
            case '/admin-ai-operations':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminAiOperationsScreen(),
                ),
              );
            case '/admin-ai-staff':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'], child: AiStaffHubScreen()));
            case '/admin-ai-banner-studio':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'], child: AdminAiBannerStudioScreen()));
            case '/admin-social-media':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'], child: AdminSocialMediaScreen()));
            case '/admin-member-savings':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'], child: AdminMemberSavingsReportScreen()));
            case '/admin-referral':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'], child: AdminReferralScreen()));
            case '/admin-pickup-coordinator':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'], child: AdminPickupCoordinatorScreen()));
            case '/admin-home-notice':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'], child: AdminHomeNoticeScreen()));
            case '/admin-app-closure':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'], child: AdminAppClosureScreen()));
            case '/earn-hotbite':
              return MaterialPageRoute(
                builder: (context) => const EarnWithHotBiteScreen());
            case '/referral-tree':
              return MaterialPageRoute(
                builder: (context) => const ReferralTreeScreen());
            case '/referral-tree-diagram':
              return MaterialPageRoute(
                builder: (context) => const ReferralTreeDiagramScreen());
            case '/admin-ai-staff/briefing':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'], child: AiBriefingScreen()));
            case '/admin-ai-staff/roles':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'], child: AiRolesScreen()));
            case '/admin-ai-staff/suggestions':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'], child: AiSuggestionsScreen()));
            case '/admin-ai-staff/alerts':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'], child: AiAlertsScreen()));
            case '/admin-ai-staff/history':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'], child: AiHistoryScreen()));
            case '/admin-ai/executive':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminExecutiveIntelligenceScreen(),
                ),
              );
            case '/admin-ai/business-intelligence':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminBusinessIntelligenceScreen(),
                ),
              );
            case '/admin-ai/restaurant-success':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminRestaurantSuccessScreen(),
                ),
              );
            case '/admin-ai/driver-performance':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminDriverPerformanceScreen(),
                ),
              );
            case '/admin-ai/menu-intelligence':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminMenuIntelligenceScreen(),
                ),
              );
            case '/admin-ai/menu-photos':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminMenuPhotosScreen(),
                ),
              );
            case '/admin-ai/reputation':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminReputationManagementScreen(),
                ),
              );
            case '/admin-ai/live-orders':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminOpsReportScreen(
                    agentSlug: 'live_order_ops',
                    title: 'Live Order Operations',
                    buttonLabel: 'Check Active Orders',
                  ),
                ),
              );
            case '/admin-ai/driver-compliance':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminOpsReportScreen(
                    agentSlug: 'driver_compliance',
                    title: 'Driver Compliance',
                    buttonLabel: 'Check Compliance',
                  ),
                ),
              );
            case '/admin-ai/fraud-risk':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminOpsReportScreen(
                    agentSlug: 'fraud_risk',
                    title: 'Fraud & Risk',
                    buttonLabel: 'Scan for Risk Patterns',
                  ),
                ),
              );
            case '/admin-ai/finance':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminOpsReportScreen(
                    agentSlug: 'finance_reconciliation',
                    title: 'Finance & Reconciliation',
                    buttonLabel: 'Run Reconciliation Check',
                  ),
                ),
              );
            case '/admin-ai/payouts':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminOpsReportScreen(
                    agentSlug: 'payout_agent',
                    title: 'Payout Agent',
                    buttonLabel: 'Triage Pending Payouts',
                  ),
                ),
              );
            case '/admin-ai/refunds':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminOpsReportScreen(
                    agentSlug: 'refund_resolution',
                    title: 'Refund & Resolution',
                    buttonLabel: 'Review Open Disputes',
                  ),
                ),
              );
            case '/admin-ai/retention':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminCustomerRetentionScreen(),
                ),
              );
            case '/admin-ai/promotions':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminPromotionAgentScreen(),
                ),
              );
            case '/admin-ai/ask':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminAskAiScreen(),
                ),
              );
            case '/admin-escalation-queue':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminEscalationQueueScreen(),
                ),
              );
            case '/admin-ai/restaurant-onboarding':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminOpsReportScreen(
                    agentSlug: 'restaurant_onboarding',
                    title: 'Restaurant Onboarding',
                    buttonLabel: 'Check Onboarding Pipeline',
                  ),
                ),
              );
            case '/admin-ai/driver-recruitment':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminOpsReportScreen(
                    agentSlug: 'driver_recruitment',
                    title: 'Driver Recruitment',
                    buttonLabel: 'Check Applicant Pipeline',
                  ),
                ),
              );
            case '/admin-ai/marketing-strategy':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminOpsReportScreen(
                    agentSlug: 'marketing_strategy',
                    title: 'Marketing Strategy',
                    buttonLabel: 'Analyze Active Promos',
                  ),
                ),
              );
            case '/admin-ai/marketing-content':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminMarketingContentScreen(),
                ),
              );
            case '/admin-ai/dispatch':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminDispatchOptimizationScreen(),
                ),
              );
            case '/admin-ai/market-expansion':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminOpsReportScreen(
                    agentSlug: 'market_expansion',
                    title: 'Market Expansion',
                    buttonLabel: 'Analyze Zone Coverage',
                  ),
                ),
              );
            case '/admin-ai/technical-operations':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminOpsReportScreen(
                    agentSlug: 'technical_operations',
                    title: 'Technical Operations',
                    buttonLabel: 'Check AI Agent Health',
                  ),
                ),
              );
            case '/admin-ai/restaurant-leads':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminOpsReportScreen(
                    agentSlug: 'restaurant_lead_gen',
                    title: 'Restaurant Lead Gen',
                    buttonLabel: 'Score & Dedupe New Leads',
                  ),
                ),
              );
            case '/admin-ai/restaurant-sales':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminRestaurantLeadsScreen(),
                ),
              );
            case '/admin-workflow-station':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminWorkflowStationScreen(),
                ),
              );
            case '/admin-earnings':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminEarningsScreen(),
                ),
              );
            case '/admin-platform-earnings':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminPlatformEarningsScreen(),
                ),
              );
            case '/admin-orders':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminOrdersScreen(),
                ),
              );
            case '/chat':
              final args = settings.arguments as Map<String, dynamic>?;
              return MaterialPageRoute(
                builder: (context) => ChatScreen(
                  orderId: args?['orderId'] as String?,
                  rideId: args?['rideId'] as String?,
                  otherPartyName: args?['otherPartyName'] as String? ?? 'Chat',
                  receiverId: args?['receiverId'] as String?,
                ),
              );
            case '/call':
              final args = settings.arguments as Map<String, dynamic>?;
              final call = args?['call'] as CallRecord?;
              if (call == null) return null;
              final isCaller = args?['isCaller'] as bool? ?? true;
              final otherPartyName = args?['otherPartyName'] as String?;
              final callerRole = args?['callerRole'] as String?;
              final autoAccept = args?['autoAccept'] as bool? ?? false;
              return MaterialPageRoute(
                builder: (context) => CallScreen(
                  call: call,
                  isCaller: isCaller,
                  otherPartyName: otherPartyName,
                  callerRole: callerRole,
                  autoAccept: autoAccept,
                ),
              );
            case '/referrals':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['user'],
                  child: ReferralScreen(),
                ),
              );
            case '/driver-referral':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['driver'],
                  child: DriverReferralScreen(),
                ),
              );
            case '/restaurant-referral':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['restaurant'],
                  child: RestaurantReferralScreen(),
                ),
              );
            case '/earnings':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['user'],
                  child: EarningsScreen(),
                ),
              );
            case '/favorites':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['user'],
                  child: FavoritesScreen(),
                ),
              );
            case '/search':
              // No RoleGuard — guests may search restaurants and products.
              return MaterialPageRoute(
                builder: (context) => const SmartSearchScreen(),
              );
            case '/driver-leaderboard':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['driver'],
                  child: DriverLeaderboardScreen(),
                ),
              );
            case '/restaurant-reviews':
              final args = settings.arguments as Map<String, dynamic>?;
              return MaterialPageRoute(
                builder: (context) => RestaurantReviewsScreen(
                  restaurantId: args?['restaurantId'] as String? ?? '',
                  restaurantName:
                      args?['restaurantName'] as String? ?? 'Reviews',
                  isOwner: args?['isOwner'] as bool? ?? false,
                ),
              );
            case '/driver-reviews':
              final args = settings.arguments as Map<String, dynamic>?;
              return MaterialPageRoute(
                builder: (context) => DriverReviewsScreen(
                  driverId: args?['driverId'] as String? ?? '',
                ),
              );
            case '/admin-ratings-reviews':
              return MaterialPageRoute(
                builder: (context) => const AdminRatingsReviewsScreen(),
              );
            case '/driver-contract':
              final args = settings.arguments as Map<String, dynamic>?;
              final driver = args?['driver'] as Driver?;
              if (driver == null) {
                return MaterialPageRoute(
                  builder: (context) => const Scaffold(
                    body: Center(child: Text('Driver not found')),
                  ),
                );
              }
              return MaterialPageRoute(
                builder: (context) => DriverContractScreen(
                  driver: driver,
                  readOnly: args?['readOnly'] as bool? ?? false,
                ),
              );
            // ── New Feature Routes ──
            case '/refund-dispute':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['user'],
                  child: RefundDisputeScreen(),
                ),
              );
            case '/group-orders':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['user'],
                  child: GroupOrderScreen(),
                ),
              );
            case '/group-order-detail':
              final groupOrderId = settings.arguments as String?;
              if (groupOrderId == null) return null;
              return MaterialPageRoute(
                builder: (context) => RoleGuard(
                  allowedRoles: const ['user'],
                  child: GroupOrderDetailScreen(groupOrderId: groupOrderId),
                ),
              );
            case '/subscriptions':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['user'],
                  child: SubscriptionScreen(),
                ),
              );
            case '/feedback':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['user'],
                  child: FeedbackScreen(),
                ),
              );
            case '/admin-disputes':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminDisputesScreen(),
                ),
              );
            case '/admin-feedback':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminFeedbackScreen(),
                ),
              );
            case '/admin-surge':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminSurgeScreen(),
                ),
              );
            case '/admin-tithes':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminTithesScreen(),
                ),
              );
            case '/admin-banners':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminBannersScreen(),
                ),
              );
            case '/admin-categories':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminCategoriesScreen(),
                ),
              );
            case '/admin-lookup':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminLookupScreen(),
                ),
              );
            case '/admin-contract':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminContractScreen(),
                ),
              );
            case '/admin-regions':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminRegionsScreen(),
                ),
              );
            case '/admin-ads':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminAdsScreen(),
                ),
              );
            case '/admin-restaurant-ads':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminAdsReviewScreen(),
                ),
              );
            case '/admin-pricing':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminPricingScreen(),
                ),
              );
            case '/admin-driver-pay':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminDriverPayScreen(),
                ),
              );
            case '/admin-float':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminFloatScreen(),
                ),
              );
            case '/admin-travel-bookings':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminTravelBookingsScreen(),
                ),
              );
            case '/admin-stuck-ops':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminStuckOperationsScreen(),
                ),
              );
            case '/admin-reconciliation':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminReconciliationScreen(),
                ),
              );
            case '/admin-config-audit':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminConfigAuditScreen(),
                ),
              );
            case '/admin-mock-data':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminMockDataScreen(),
                ),
              );
            case '/admin-refund-center':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminDisputeCenterScreen(),
                ),
              );
            case '/admin-delivery-waiver':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminDeliveryDiscountScreen(),
                ),
              );
            case '/admin-services':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminServicesScreen(),
                ),
              );
            case '/admin-call-fallback-log':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminCallFallbackLogScreen(),
                ),
              );
            case '/admin-ai-decision-room':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AiDecisionDashboardScreen(),
                ),
              );
            case '/staff-management':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['restaurant', 'admin'],
                  child: StaffManagementEntry(),
                ),
              );
            case '/my-shift':
              return MaterialPageRoute(builder: (context) => const CashierShiftScreen());
            case '/accept-staff-invite':
              final tok = settings.arguments is String ? settings.arguments as String : null;
              return MaterialPageRoute(builder: (context) => AcceptStaffInviteScreen(token: tok));
            case '/wallet':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['user'],
                  child: WalletScreen(),
                ),
              );
            case '/restaurant-loyalty':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['restaurant'],
                  child: RestaurantLoyaltyScreen(),
                ),
              );
            case '/restaurant-offer':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['restaurant'],
                  child: RestaurantOfferScreen(),
                ),
              );
            case '/restaurant-ads':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['restaurant'],
                  child: RestaurantAdsScreen(),
                ),
              );
            case '/restaurant-contract':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['restaurant'],
                  child: RestaurantContractScreen(),
                ),
              );
            case '/admin-loyalty':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminLoyaltyScreen(),
                ),
              );
            case '/admin-mealhub':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminMealhubScreen(),
                ),
              );
            case '/admin-meal-plans':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminMealPlansScreen(),
                ),
              );
            case '/admin-shipping-companies':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminShippingCompaniesScreen(),
                ),
              );
            case '/admin-rides':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminRidesScreen(initialTab: 0),
                ),
              );
            case '/admin-rides/list':
            case '/admin-rides/driver-approval':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminRidesScreen(initialTab: 1),
                ),
              );
            case '/admin-rides/pricing':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminRidesScreen(initialTab: 2),
                ),
              );
            case '/admin-rides/launch':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminRidesScreen(initialTab: 4),
                ),
              );
            case '/admin-packages':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminPackageDeliveriesScreen(initialTab: 0),
                ),
              );
            case '/admin-packages/deliveries':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminPackageDeliveriesScreen(initialTab: 1),
                ),
              );
            case '/admin-packages/records':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminPackageDeliveriesScreen(initialTab: 2),
                ),
              );
            case '/settings':
              return MaterialPageRoute(
                builder: (context) => const AppSettingsScreen(),
              );

            case '/theme':
              return MaterialPageRoute(
                builder: (context) => const ThemeScreen(),
              );

            // ── Rides – Customer ──────────────────────────────────────────
            case '/ride-home':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['user'],
                  child: RidesBookingHome(),
                ),
              );
            case '/rides/booking':
              // Optional prefill when launched from the flight "ride to the
              // airport" flow: {'dropoffAirportCode': 'KIN', 'scheduledFor': DateTime}.
              final rideArgs = settings.arguments is Map
                  ? settings.arguments as Map
                  : const {};
              return MaterialPageRoute(
                builder: (context) => RoleGuard(
                  allowedRoles: const ['user'],
                  child: RidesBookingHome(
                    prefillDropoffAirportCode:
                        rideArgs['dropoffAirportCode'] as String?,
                    prefillScheduledFor: rideArgs['scheduledFor'] as DateTime?,
                  ),
                ),
              );
            case '/rides/offer':
              final oa = settings.arguments as Map<String, dynamic>? ?? const {};
              return MaterialPageRoute(
                builder: (context) => RoleGuard(
                  allowedRoles: const ['user'],
                  child: RideOfferScreen(
                    pickupLat: (oa['pickupLat'] as num).toDouble(),
                    pickupLng: (oa['pickupLng'] as num).toDouble(),
                    destLat: (oa['destLat'] as num).toDouble(),
                    destLng: (oa['destLng'] as num).toDouble(),
                    pickupAddress: oa['pickupAddress'] as String? ?? 'Pickup',
                    destAddress: oa['destAddress'] as String? ?? 'Destination',
                    areaId: oa['areaId'] as String? ?? 'kingston',
                    rideType: oa['rideType'] as String? ?? 'city',
                    paymentMethod: oa['paymentMethod'] as String? ?? 'cash',
                  ),
                ),
              );
            case '/rides/offers':
              final fa = settings.arguments as Map<String, dynamic>? ?? const {};
              return MaterialPageRoute(
                builder: (context) => RoleGuard(
                  allowedRoles: const ['user'],
                  child: RideOffersScreen(
                    rideId: fa['rideId'] as String? ?? '',
                    paymentMethod: fa['paymentMethod'] as String? ?? 'cash',
                  ),
                ),
              );
            case '/rides/trip':
              final pa = settings.arguments as Map<String, dynamic>? ?? const {};
              return MaterialPageRoute(
                builder: (context) => RoleGuard(
                  allowedRoles: const ['user'],
                  child: PassengerTripScreen(rideId: pa['rideId'] as String? ?? ''),
                ),
              );
            case '/rides/trusted-contacts':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['user'],
                  child: TrustedContactsScreen(),
                ),
              );
            case '/rides/rate':
              final rrId = settings.arguments as String? ?? '';
              return MaterialPageRoute(
                builder: (context) => RoleGuard(
                  allowedRoles: const ['user'],
                  child: RideRatingScreen(rideId: rrId),
                ),
              );
            case '/rides/searching':
              final rideId = settings.arguments as String? ?? '';
              return MaterialPageRoute(
                builder: (context) => RoleGuard(
                  allowedRoles: const ['user'],
                  child: SearchingDriverScreen(rideId: rideId),
                ),
              );
            case '/rides/active':
              final rideId = settings.arguments as String? ?? '';
              return MaterialPageRoute(
                builder: (context) => RoleGuard(
                  allowedRoles: const ['user'],
                  child: ActiveRideScreen(rideId: rideId),
                ),
              );
            case '/rides/history':
              final customerId = settings.arguments as String? ?? '';
              return MaterialPageRoute(
                builder: (context) => RoleGuard(
                  allowedRoles: const ['user'],
                  child: RideHistoryScreen(customerId: customerId),
                ),
              );

            // ── Rides – Driver ────────────────────────────────────────────
            case '/rides/driver/mode':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['driver'],
                  child: DriverModeScreen(),
                ),
              );
            case '/rides/driver/bidding':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['driver'],
                  child: DriverBiddingScreen(),
                ),
              );
            case '/rides/driver/trip':
              final tArgs = settings.arguments as Map<String, dynamic>?;
              final tRideId = tArgs?['rideId'] as String? ?? '';
              return MaterialPageRoute(
                builder: (context) => RoleGuard(
                  allowedRoles: const ['driver'],
                  child: DriverTripScreen(rideId: tRideId),
                ),
              );
            case '/rides/driver/active':
              final args = settings.arguments as Map<String, dynamic>?;
              final rideId = args?['rideId'] as String? ?? '';
              return MaterialPageRoute(
                builder: (context) => RoleGuard(
                  allowedRoles: const ['driver'],
                  child: ActiveRideDriverScreen(
                    rideId: rideId,
                    pickupAddress: args?['pickupAddress'] as String?,
                    destinationAddress: args?['destinationAddress'] as String?,
                  ),
                ),
              );
            case '/rides/driver/trips':
              final tripArgs = settings.arguments as Map<String, dynamic>?;
              final driverId = tripArgs?['driverId'] as String? ?? '';
              return MaterialPageRoute(
                builder: (context) => RoleGuard(
                  allowedRoles: const ['driver'],
                  child: DriverRideHistoryScreen(driverId: driverId),
                ),
              );
            case '/rides/driver/schedule':
              final schedArgs = settings.arguments as Map<String, dynamic>?;
              final schedDriverId = schedArgs?['driverId'] as String? ?? '';
              return MaterialPageRoute(
                builder: (context) => RoleGuard(
                  allowedRoles: const ['driver'],
                  child: DriverScheduleScreen(driverId: schedDriverId),
                ),
              );

            // ── Laundry – Customer ───────────────────────────────────
            case '/laundry':
              return MaterialPageRoute(
                builder: (_) => const RoleGuard(
                  allowedRoles: ['user', 'customer'],
                  child: LaundryHomeScreen(),
                ),
              );
            case '/laundry/provider-detail':
              return MaterialPageRoute(
                builder: (_) => RoleGuard(
                  allowedRoles: const ['user', 'customer'],
                  child: LaundryBookingScreen(
                    provider: settings.arguments as dynamic,
                  ),
                ),
              );
            case '/laundry/book':
              return MaterialPageRoute(
                builder: (_) => RoleGuard(
                  allowedRoles: const ['user', 'customer'],
                  child: LaundryBookingScreen(
                    provider: settings.arguments as dynamic,
                  ),
                ),
              );
            case '/laundry/tracking':
              final bookingId = settings.arguments as String;
              return MaterialPageRoute(
                builder: (_) => RoleGuard(
                  allowedRoles: const ['user', 'customer'],
                  child: LaundryTrackingScreen(bookingId: bookingId),
                ),
              );
            case '/laundry/history':
              return MaterialPageRoute(
                builder: (_) => const RoleGuard(
                  allowedRoles: ['user', 'customer'],
                  child: LaundryHistoryScreen(),
                ),
              );

            // ── Laundry – Provider ────────────────────────────────────
            case '/laundry/provider-onboarding':
              return MaterialPageRoute(
                builder: (_) => const RoleGuard(
                  allowedRoles: ['laundry_provider', 'admin'],
                  child: LaundryProviderOnboardingScreen(),
                ),
              );
            case '/laundry/provider-dashboard':
              return MaterialPageRoute(
                builder: (_) => const RoleGuard(
                  allowedRoles: ['laundry_provider', 'admin'],
                  child: LaundryProviderDashboardScreen(),
                ),
              );

            // ── Laundry – Admin ───────────────────────────────────────
            case '/admin/laundry':
              return MaterialPageRoute(
                builder: (_) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminLaundryScreen(),
                ),
              );

            // ── Car Services – Customer ───────────────────────────────
            case '/car-services':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['user', 'customer'],
                  child: CarServicesHomeScreen(),
                ),
              );
            case '/gas':
              return MaterialPageRoute(
                builder: (_) => const RoleGuard(
                  allowedRoles: ['user', 'customer'],
                  child: GasLandingScreen(),
                ),
              );
            case '/pharmacy':
              return MaterialPageRoute(
                builder: (_) => const RoleGuard(
                  allowedRoles: ['user', 'customer'],
                  child: PharmacyLandingScreen(),
                ),
              );
            case '/pharmacy-dashboard':
              return MaterialPageRoute(
                builder: (_) => const RoleGuard(
                  allowedRoles: ['restaurant', 'admin'],
                  child: PharmacyDashboardScreen(),
                ),
              );
            case '/pharmacy-driver':
              return MaterialPageRoute(
                builder: (_) => const RoleGuard(
                  allowedRoles: ['driver'],
                  child: PharmacyDriverScreen(),
                ),
              );
            case '/pharmacy-admin':
              return MaterialPageRoute(
                builder: (_) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: PharmacyAdminScreen(),
                ),
              );
            case '/gas-supplier-dashboard':
              return MaterialPageRoute(
                builder: (_) => const RoleGuard(
                  allowedRoles: ['restaurant', 'admin'],
                  child: GasSupplierDashboardScreen(),
                ),
              );
            case '/gas-admin':
              return MaterialPageRoute(
                builder: (_) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: GasAdminScreen(),
                ),
              );
            case '/car-services/provider-detail':
              return MaterialPageRoute(
                settings: settings,
                builder: (context) => const RoleGuard(
                  allowedRoles: ['user', 'customer'],
                  child: CarServiceProviderDetailScreen(),
                ),
              );
            case '/car-services/book':
              return MaterialPageRoute(
                settings: settings,
                builder: (context) => const RoleGuard(
                  allowedRoles: ['user', 'customer'],
                  child: CarServiceBookingScreen(),
                ),
              );
            case '/car-services/booking-summary':
              return MaterialPageRoute(
                settings: settings,
                builder: (context) => const RoleGuard(
                  allowedRoles: ['user', 'customer'],
                  child: CarServiceBookingSummaryScreen(),
                ),
              );
            case '/car-services/tracking':
              return MaterialPageRoute(
                settings: settings,
                builder: (context) => const RoleGuard(
                  allowedRoles: ['user', 'customer'],
                  child: CarServiceTrackingScreen(),
                ),
              );
            case '/car-services/my-bookings':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['user', 'customer'],
                  child: CarServiceMyBookingsScreen(),
                ),
              );
            case '/car-services/history':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['user', 'customer'],
                  child: CarServiceHistoryScreen(),
                ),
              );
            case '/my-vehicles':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['user', 'customer'],
                  child: MyVehiclesScreen(),
                ),
              );

            // ── Car Services – Provider (Washer) ──────────────────────
            case '/car-services/provider':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['service_provider', 'admin'],
                  child: CarServiceProviderDashboardScreen(),
                ),
              );
            case '/car-services/provider/bookings':
              return MaterialPageRoute(
                settings: settings,
                builder: (context) => const RoleGuard(
                  allowedRoles: ['service_provider', 'admin'],
                  child: CarServiceProviderBookingsScreen(),
                ),
              );
            case '/car-services/provider/booking-detail':
              final csBooking = settings.arguments as CarServiceBooking;
              return MaterialPageRoute(
                builder: (context) => RoleGuard(
                  allowedRoles: const ['service_provider', 'admin'],
                  child: CarServiceProviderBookingDetailScreen(
                    booking: csBooking,
                  ),
                ),
              );
            case '/car-services/provider/services':
              return MaterialPageRoute(
                settings: settings,
                builder: (context) => const RoleGuard(
                  allowedRoles: ['service_provider', 'admin'],
                  child: CarServiceProviderServicesScreen(),
                ),
              );
            case '/car-services/provider/availability':
              return MaterialPageRoute(
                settings: settings,
                builder: (context) => const RoleGuard(
                  allowedRoles: ['service_provider', 'admin'],
                  child: CarServiceProviderAvailabilityScreen(),
                ),
              );
            case '/car-services/provider/earnings':
              return MaterialPageRoute(
                settings: settings,
                builder: (context) => const RoleGuard(
                  allowedRoles: ['service_provider', 'admin'],
                  child: CarServiceProviderEarningsScreen(),
                ),
              );
            case '/car-services/provider/profile':
              return MaterialPageRoute(
                settings: settings,
                builder: (context) => const RoleGuard(
                  allowedRoles: ['service_provider', 'admin'],
                  child: CarServiceProviderProfileScreen(),
                ),
              );

            // ── Car Services – Admin ───────────────────────────────────
            case '/admin/car-services':
              return MaterialPageRoute(
                builder: (context) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: CarServiceAdminScreen(),
                ),
              );

            // ── Stripe Connect Payouts ───────────────────────────────
            case '/driver-payouts':
              return MaterialPageRoute(
                builder: (_) => const RoleGuard(
                  allowedRoles: ['driver'],
                  child: EarningsDashboardScreen(role: 'driver'),
                ),
              );
            case '/restaurant-payouts':
              return MaterialPageRoute(
                builder: (_) => const RoleGuard(
                  allowedRoles: ['restaurant'],
                  child: EarningsDashboardScreen(role: 'restaurant'),
                ),
              );
            case '/payout-setup':
              {
                final args = settings.arguments as Map<String, dynamic>?;
                return MaterialPageRoute(
                  builder: (_) => PayoutSetupScreen(
                    role: args?['role'] as String? ?? 'driver',
                  ),
                );
              }
            case '/admin/stripe-payout-requests':
              return MaterialPageRoute(
                builder: (_) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminPayoutRequestsScreen(),
                ),
              );

            // ── Package Delivery ──────────────────────────────────────
            case '/packages':
              return MaterialPageRoute(
                builder: (_) => const RoleGuard(
                  allowedRoles: ['user', 'customer'],
                  child: ShippingCompanyScreen(),
                ),
              );
            case '/packages/driver/request':
              final req = settings.arguments as PackageDeliveryRequest;
              return MaterialPageRoute(
                builder: (ctx) => RoleGuard(
                  allowedRoles: const ['driver'],
                  child: Scaffold(
                    backgroundColor: Colors.black54,
                    body: Center(
                      child: PackageRequestCard(
                        request: req,
                        onDismiss: () => Navigator.pop(ctx),
                      ),
                    ),
                  ),
                ),
              );

            // ── Legal / Compliance (public — no auth required) ────────
            case '/legal':
              return MaterialPageRoute(
                builder: (_) => const LegalCenterScreen(),
              );
            case '/privacy-policy':
              return MaterialPageRoute(
                builder: (_) => const PrivacyPolicyScreen(),
              );
            case '/terms':
              return MaterialPageRoute(
                builder: (_) => const TermsConditionsScreen(),
              );
            case '/refund-policy':
              return MaterialPageRoute(
                builder: (_) => const RefundPolicyScreen(),
              );
            case '/cancellation-policy':
              return MaterialPageRoute(
                builder: (_) => const CancellationPolicyScreen(),
              );
            case '/driver-safety-policy':
              return MaterialPageRoute(
                builder: (_) => const DriverSafetyPolicyScreen(),
              );
            case '/provider-terms':
              return MaterialPageRoute(
                builder: (_) => const ProviderTermsScreen(),
              );
            case '/subscription-terms':
              return MaterialPageRoute(
                builder: (_) => const SubscriptionTermsScreen(),
              );
            case '/about':
              return MaterialPageRoute(builder: (_) => const AboutScreen());
            case '/data-deletion-request':
              return MaterialPageRoute(
                builder: (_) => const DataDeletionRequestScreen(),
              );
            case '/contact-support':
              return MaterialPageRoute(
                builder: (_) => const ContactSupportScreen(),
              );

            // ── Auth-required compliance screens ──────────────────────
            case '/delete-account':
              return MaterialPageRoute(
                builder: (_) => const DeleteAccountScreen(),
              );
            case '/report-user':
              final args = settings.arguments as Map<String, dynamic>?;
              return MaterialPageRoute(
                builder: (_) => ReportUserScreen(
                  reportedUserId: args?['reportedUserId'] as String?,
                  messageId: args?['messageId'] as String?,
                  orderId: args?['orderId'] as String?,
                  reportedUserName: args?['reportedUserName'] as String?,
                ),
              );

            // ── Permission explanation screens ────────────────────────
            case '/permissions/location':
              return MaterialPageRoute(
                builder: (_) => PermissionExplanationScreen(
                  permissionType: AppPermissionType.location,
                  onResult: settings.arguments as void Function(dynamic)?,
                ),
              );
            case '/permissions/camera':
              return MaterialPageRoute(
                builder: (_) => PermissionExplanationScreen(
                  permissionType: AppPermissionType.camera,
                  onResult: settings.arguments as void Function(dynamic)?,
                ),
              );
            case '/permissions/microphone':
              return MaterialPageRoute(
                builder: (_) => PermissionExplanationScreen(
                  permissionType: AppPermissionType.microphone,
                  onResult: settings.arguments as void Function(dynamic)?,
                ),
              );
            case '/permissions/notifications':
              return MaterialPageRoute(
                builder: (_) => PermissionExplanationScreen(
                  permissionType: AppPermissionType.notifications,
                  onResult: settings.arguments as void Function(dynamic)?,
                ),
              );

            // ── Admin compliance screens ──────────────────────────────
            case '/admin-support-requests':
              return MaterialPageRoute(
                builder: (_) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminSupportRequestsScreen(),
                ),
              );
            case '/admin-deletion-requests':
              return MaterialPageRoute(
                builder: (_) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminDeletionRequestsScreen(),
                ),
              );
            case '/admin-chat-reports':
              return MaterialPageRoute(
                builder: (_) => const RoleGuard(
                  allowedRoles: ['admin'],
                  child: AdminChatReportsScreen(),
                ),
              );

            default:
              return MaterialPageRoute(
                builder: (context) => const AuthLaunchGateScreen(),
              );
          }
        },
        onUnknownRoute: (settings) => MaterialPageRoute(
          builder: (context) => const AuthLaunchGateScreen(),
        ),
      ),
    );
  }
}

// Note: MainNavigationScreen is now imported from screens/main_navigation_screen.dart
