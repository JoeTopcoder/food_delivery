import 'dart:convert';
import 'dart:io';
import '../../widgets/driver/driver_order_alert.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import 'package:flutter_callkit_incoming/entities/entities.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/comms/chat_model.dart';
import '../../utils/app_logger.dart';

/// Tracks call IDs already shown to prevent duplicate call notifications
final Set<String> _shownCallIds = {};

/// Top-level handler for background FCM messages (must be top-level function)
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();

  final type = message.data['type'];

  // Caller cancelled — dismiss any ringing call UI
  if (type == 'call_cancelled') {
    await FlutterCallkitIncoming.endAllCalls();
    return;
  }

  if (type == 'incoming_call') {
    final callId =
        message.data['call_id'] ??
        DateTime.now().millisecondsSinceEpoch.toString();
    if (_shownCallIds.contains(callId)) return;
    _shownCallIds.add(callId);
    final callerName = message.data['caller_name'] ?? 'Incoming Call';
    final channelName = message.data['channel_name'] ?? '';
    // Role-based HotBite ringtone (res/raw/<name>.mp3), chosen server-side.
    final ringtone = (message.data['ringtone'] as String?)?.trim();

    final params = CallKitParams(
      id: callId,
      nameCaller: callerName,
      appName: 'HotBite',
      type: 0, // 0 = audio call
      duration: 60000,
      textAccept: 'Answer',
      textDecline: 'Decline',
      extra: {
        'call_id': callId,
        'caller_id': message.data['caller_id'] ?? '',
        'caller_name': callerName,
        'order_id': message.data['order_id'] ?? '',
        'channel_name': channelName,
        'user_id': message.data['user_id'] ?? '',
      },
      android: AndroidParams(
        isCustomNotification: true,
        isShowLogo: false,
        // Role-based HotBite ringtone bundled under android/app/src/main/res/raw/
        // (referenced by resource name, no extension), chosen server-side. Falls
        // back to the generic call_ringtone if none was supplied.
        ringtonePath: (ringtone == null || ringtone.isEmpty)
            ? 'call_ringtone'
            : ringtone,
        backgroundColor: '#1B1B2F',
        actionColor: '#7C3AED',
        incomingCallNotificationChannelName: 'Incoming Calls',
        missedCallNotificationChannelName: 'Missed Calls',
      ),
      ios: const IOSParams(
        handleType: 'generic',
        supportsVideo: false,
        maximumCallGroups: 1,
        maximumCallsPerCallGroup: 1,
        audioSessionMode: 'default',
        audioSessionActive: true,
        audioSessionPreferredSampleRate: 44100.0,
        audioSessionPreferredIOBufferDuration: 0.005,
        supportsDTMF: false,
        supportsHolding: false,
        supportsGrouping: false,
        supportsUngrouping: false,
        configureAudioSession: true,
      ),
    );

    await FlutterCallkitIncoming.showCallkitIncoming(params);
  }
}

/// Handles Firebase Cloud Messaging and local notifications
class NotificationService {
  static final NotificationService _instance = NotificationService._internal();

  factory NotificationService() {
    return _instance;
  }

  NotificationService._internal();

  // Lazy: accessing FirebaseMessaging.instance throws if no Firebase app exists
  // (e.g. on web without firebase_options.dart). Use a getter so construction
  // of this singleton doesn't crash boot.
  FirebaseMessaging get _messaging => FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;

  /// Dedup map: tracks (type_orderId) → last-seen timestamp.
  /// Prevents bursts of identical notifications caused by per-row DB triggers
  /// firing when a bulk cancel updates multiple restaurant_orders rows.
  final Map<String, DateTime> _recentNotifKeys = {};

  /// Global navigator key — set from main.dart so notifications can navigate
  static GlobalKey<NavigatorState>? navigatorKey;

  /// FCM message that launched the app from terminated state.
  /// Stored during initialize() and processed later once the main navigator is ready.
  static RemoteMessage? _pendingLaunchMessage;

  /// Last call id we navigated to, so a cold-start answer that arrives via both
  /// the queued CallKit event and checkForLaunchCall() only opens one screen.
  static String? _navigatedCallId;

  /// Callback fired when a new_order notification arrives while app is in foreground
  static VoidCallback? onNewOrderReceived;
  static VoidCallback? onNewOrderForRestaurant;
  static VoidCallback? onNewOrderForAdmin;
  static VoidCallback? onNewPackageReceived;
  static VoidCallback? onNewRideReceived;

  /// Fired when the other party cancels/ends a call (via a call_cancelled push).
  /// An open CallScreen subscribes so it closes even if the realtime row update
  /// is delayed. Carries the cancelled call id (may be null).
  static void Function(String? callId)? onCallCancelled;

  /// Callback fired for order lifecycle notifications (order placed, preparing,
  /// rider assigned, delivered, etc.) — used by the notifications screen to
  /// immediately add the notification to the in-memory list while in foreground.
  static void Function(
    String type,
    String title,
    String body,
    Map<String, dynamic> data,
  )?
  onOrderNotificationReceived;

  /// Android notification channel with custom long sound
  static const AndroidNotificationChannel _channel = AndroidNotificationChannel(
    'food_hub_notifications_v3',
    'FoodHub Order Alerts',
    description: 'Notifications for orders, deliveries, and updates',
    importance: Importance.max,
    playSound: true,
    enableVibration: true,
    sound: RawResourceAndroidNotificationSound('order_alert'),
  );

  /// Dedicated call notification channel with ringtone sound
  static const AndroidNotificationChannel _callChannel =
      AndroidNotificationChannel(
        'food_hub_calls_v3',
        'Incoming Calls',
        description: 'Incoming voice call alerts',
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
        sound: RawResourceAndroidNotificationSound('call_ringtone'),
      );

  /// Initialize notification service
  Future<void> initialize() async {
    if (_initialized) return;
    // Skip FCM/CallKit/local notifications on web — Firebase web messaging
    // requires firebase_options.dart and a service worker, neither of which
    // are configured here. The web restaurant dashboard doesn't need push.
    if (kIsWeb) {
      _initialized = true;
      AppLogger.info('Notification service skipped on web');
      return;
    }
    try {
      // On Android 13+, POST_NOTIFICATIONS is a runtime permission that
      // defaults to denied on fresh install. firebase_messaging returns
      // AuthorizationStatus.denied (not notDetermined) for unasked Android
      // permissions, so we use permission_handler to reliably prompt the user.
      if (!kIsWeb && Platform.isAndroid) {
        final status = await Permission.notification.status;
        if (!status.isGranted) {
          await Permission.notification.request();
        }
      }

      // iOS: use firebase_messaging's requestPermission for APNs registration.
      final NotificationSettings settings;
      if (!kIsWeb && !Platform.isAndroid) {
        final existingSettings = await _messaging.getNotificationSettings();
        if (existingSettings.authorizationStatus ==
            AuthorizationStatus.notDetermined) {
          settings = await _messaging.requestPermission(
            alert: true,
            badge: true,
            sound: true,
            provisional: false,
          );
        } else {
          settings = existingSettings;
        }
      } else {
        settings = await _messaging.getNotificationSettings();
      }
      AppLogger.info(
        'Notification permission: ${settings.authorizationStatus}',
      );

      // Create Android notification channel
      await _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.createNotificationChannel(_channel);

      // Create call notification channel
      await _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.createNotificationChannel(_callChannel);

      // Initialize local notifications
      const androidSettings = AndroidInitializationSettings(
        '@drawable/ic_stat_notification',
      );
      const iosSettings = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      const initSettings = InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      );
      await _localNotifications.initialize(
        settings: initSettings,
        onDidReceiveNotificationResponse: _onNotificationTapped,
      );

      // Set up FCM message handlers
      FirebaseMessaging.onMessage.listen(_handleForegroundMessage);
      FirebaseMessaging.onMessageOpenedApp.listen(_handleMessageOpenedApp);
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

      // Suppress system notification display in foreground — we handle it
      // ourselves so incoming calls get custom Answer/Decline buttons
      await _messaging.setForegroundNotificationPresentationOptions(
        alert: false,
        badge: false,
        sound: false,
      );

      // Handle notification that launched the app from terminated state.
      // Store it and let processPendingLaunchMessage() be called by the
      // splash screen AFTER it has navigated to the main screen.
      final initialMessage = await _messaging.getInitialMessage();
      if (initialMessage != null) {
        _pendingLaunchMessage = initialMessage;
      }

      // Save FCM token to Supabase user profile
      await saveFCMToken();

      // Listen for token refresh
      _messaging.onTokenRefresh.listen((newToken) {
        _saveTokenToSupabase(newToken);
      });

      // Listen for CallKit answer/decline events
      FlutterCallkitIncoming.onEvent.listen((event) {
        if (event == null) return;
        switch (event.event) {
          case Event.actionCallAccept:
            final extra = event.body['extra'] as Map<dynamic, dynamic>? ?? {};
            final data = extra.map((k, v) => MapEntry(k.toString(), v));
            handleNotificationByType(
              'incoming_call',
              '',
              '',
              data,
              navigate: true,
              // This event fires when the user tapped the notification's
              // "Answer" action — accept the call automatically.
              autoAccept: true,
            );
            break;
          case Event.actionCallDecline:
            // Declining on the CallKit / call notification only dismissed it
            // locally — the caller kept ringing until timeout. Mark the call
            // declined (only while still ringing, so a race with an answer on
            // another path can't flip an accepted call).
            final declineExtra =
                event.body['extra'] as Map<dynamic, dynamic>? ?? const {};
            final declinedId =
                (declineExtra['call_id'] ?? event.body['id'])?.toString();
            if (declinedId != null && declinedId.isNotEmpty) {
              Supabase.instance.client
                  .from('calls')
                  .update({
                    'status': 'declined',
                    'ended_at': DateTime.now().toUtc().toIso8601String(),
                    'agora_token': null,
                  })
                  .eq('id', declinedId)
                  .eq('status', 'ringing')
                  .then((_) {}, onError: (Object e) {
                    AppLogger.error('Error marking call declined: $e');
                  });
            }
            FlutterCallkitIncoming.endAllCalls();
            break;
          case Event.actionCallEnded:
            // Hung up from the native call UI: end the in-app call (Agora +
            // call row) as well, not just the CallKit entry.
            final onEnded = NotificationService.onNativeCallEnded;
            if (onEnded != null) {
              onEnded();
            } else {
              FlutterCallkitIncoming.endAllCalls();
            }
            break;
          case Event.actionDidUpdateDevicePushTokenVoip:
            // iOS PushKit VoIP token — persist it so the backend can send the
            // VoIP push that rings CallKit when the app is backgrounded/locked.
            final voip = (event.body['deviceTokenVoIP'] ?? event.body['token'] ?? '')
                .toString();
            if (voip.isNotEmpty) _saveVoipToken(voip);
            break;
          default:
            break;
        }
      });

      // On iOS, also fetch any VoIP token already issued this launch.
      try {
        final existingVoip = await FlutterCallkitIncoming.getDevicePushTokenVoIP();
        if (existingVoip.isNotEmpty) _saveVoipToken(existingVoip);
      } catch (_) {/* non-iOS or not yet available */}

      _initialized = true;
      AppLogger.info('Notification service initialized with FCM');
    } catch (e) {
      AppLogger.error('Error initializing notification service: $e');
    }
  }

  /// Call this after the splash screen has navigated to the main screen.
  /// Processes any FCM notification that cold-launched the app so the user
  /// is taken to the correct screen (e.g. /notifications) instead of home.
  void processPendingLaunchMessage() {
    final msg = _pendingLaunchMessage;
    if (msg == null) return;
    _pendingLaunchMessage = null;
    _handleMessageOpenedApp(msg);
  }

  /// Cached data of the call the app was cold-launched from (null once checked
  /// and none found). Prefetched during splash so navigation can skip straight
  /// to the call screen without the usual splash delay.
  static Map<String, dynamic>? _launchCallData;
  static bool _launchCallChecked = false;

  /// Query the CallKit plugin once for the call that launched the app and cache
  /// it. Returns true if the app was launched by answering an incoming call.
  /// Safe to call as early as possible (e.g. at the very start of splash).
  Future<bool> prefetchLaunchCall() async {
    if (_launchCallChecked) return _launchCallData != null;
    _launchCallChecked = true;
    try {
      final calls = await FlutterCallkitIncoming.activeCalls();
      if (calls is! List || calls.isEmpty) return false;
      final first = calls.first;
      if (first is! Map) return false;
      final extra = (first['extra'] as Map?) ?? const {};
      final data = <String, dynamic>{
        for (final e in extra.entries) e.key.toString(): e.value,
      };
      data.putIfAbsent('call_id', () => first['id']);
      data.putIfAbsent('caller_name', () => first['nameCaller']);
      final callId = data['call_id'] as String?;
      final channelName = data['channel_name'] as String?;
      if (callId == null || channelName == null || channelName.isEmpty) {
        return false;
      }
      _launchCallData = data;
      return true;
    } catch (e) {
      AppLogger.error('prefetchLaunchCall error: $e');
      return false;
    }
  }

  /// Whether the app was cold-launched by answering a call (uses the prefetch
  /// result; does not itself hit the plugin).
  bool get hasLaunchCall => _launchCallData != null;

  /// When the app is launched from a fully-closed (terminated) state by
  /// answering an incoming call on the CallKit notification, the
  /// `actionCallAccept` event fires during native launch — before the Dart
  /// onEvent listener is attached — so it's lost and the app just opens to
  /// home. Recover it: open the call screen and auto-accept it so it connects
  /// immediately instead of dropping the user on home.
  Future<void> checkForLaunchCall() async {
    if (!_launchCallChecked) await prefetchLaunchCall();
    final data = _launchCallData;
    if (data == null) return;
    _launchCallData = null; // consume — only open once
    handleNotificationByType(
      'incoming_call',
      '',
      '',
      data,
      navigate: true,
      // Launched by answering → connect right away.
      autoAccept: true,
    );
  }

  /// Get current FCM token
  Future<String?> getFCMToken() async {
    try {
      // On iOS, getToken() returns null until the APNs token is available.
      // Fetch/await the APNs token first so the very first launch registers a
      // real FCM token (otherwise iOS devices never get a token → no push).
      if (!kIsWeb && Platform.isIOS) {
        var apns = await _messaging.getAPNSToken();
        // The APNs token can take a moment after permission is granted; retry
        // briefly so we don't give up and save a null token.
        for (var i = 0; i < 5 && apns == null; i++) {
          await Future.delayed(const Duration(seconds: 1));
          apns = await _messaging.getAPNSToken();
        }
        if (apns == null) {
          AppLogger.error('APNs token unavailable — iOS push cannot register '
              '(check APNs key in Firebase + Push capability provisioning)');
        } else {
          // iOS FCM tokens are keychain-backed and SURVIVE app deletion, so a
          // token first minted by a development (sandbox) build stays bound to
          // the sandbox APNs environment forever — every push then fails with
          // APNs "BadEnvironmentKeyInToken". Force a ONE-TIME delete+remint so
          // the token rebinds to this build's real environment (production for
          // TestFlight/App Store). Gated by a flag so we don't churn tokens on
          // every launch.
          await _forceRefreshStaleIosTokenOnce();
        }
      }
      return await _messaging.getToken();
    } catch (e) {
      AppLogger.error('Error getting FCM token: $e');
      return null;
    }
  }

  /// One-time (per install) forced FCM token regeneration on iOS — see caller.
  Future<void> _forceRefreshStaleIosTokenOnce() async {
    const flag = 'fcm_ios_env_refresh_v1';
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(flag) == true) return;
      await _messaging.deleteToken();
      // getToken() right after delete re-mints a token bound to the current
      // APNs environment; callers invoke getToken() immediately after this.
      AppLogger.info('iOS FCM token force-refreshed (rebinding APNs environment)');
      await prefs.setBool(flag, true);
    } catch (e) {
      // Best-effort: if anything fails, fall back to the existing token.
      AppLogger.error('iOS FCM token force-refresh failed: $e');
    }
  }

  /// Save FCM token to Supabase — call this after login to ensure the token
  /// is persisted for the authenticated user (initialize() runs before auth).
  Future<void> saveFCMToken() async {
    // Always runs on login/app-start; token may be null (e.g. iOS notification
    // permission denied), but we still record the device platform.
    final token = await getFCMToken();
    await _saveTokenToSupabase(token);

    // iOS: the VoIP token is also needed for CallKit ringing. initialize() runs
    // before login, when _saveVoipToken can't write (no user yet), so a fresh
    // sign-in would otherwise leave users.voip_token empty until next launch.
    if (!kIsWeb && Platform.isIOS) {
      try {
        final voip = await FlutterCallkitIncoming.getDevicePushTokenVoIP();
        if (voip is String && voip.isNotEmpty) await _saveVoipToken(voip);
      } catch (e) {
        AppLogger.error('Error reading VoIP token: $e');
      }
    } else {
      // Not an iPhone: drop any iOS VoIP token left by a previous iPhone login.
      // send-call-notification prefers voip_token and stops when APNs accepts
      // it, so a stale one rings the OLD iPhone and this device never rings.
      await _clearVoipToken();
    }
  }

  /// Call BEFORE auth.signOut(). On iOS, detaches this phone's VoIP token from
  /// the account so calls to the user stop ringing a logged-out iPhone. Only
  /// clears it if it is still this device's token (another iPhone may have
  /// logged in since).
  Future<void> clearVoipTokenOnSignOut() async {
    if (kIsWeb || !Platform.isIOS) return;
    try {
      final voip = await FlutterCallkitIncoming.getDevicePushTokenVoIP();
      if (voip is String && voip.isNotEmpty) await _clearVoipToken(onlyIf: voip);
    } catch (e) {
      AppLogger.error('Error clearing VoIP token on sign-out: $e');
    }
  }

  Future<void> _clearVoipToken({String? onlyIf}) async {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return;
      var q = Supabase.instance.client
          .from('users')
          .update({'voip_token': null})
          .eq('id', user.id)
          .not('voip_token', 'is', null);
      if (onlyIf != null) q = q.eq('voip_token', onlyIf);
      await q;
    } catch (e) {
      AppLogger.error('Error clearing VoIP token: $e');
    }
  }

  /// The platform this app instance is running on, for the admin customer view.
  String get _devicePlatform {
    if (kIsWeb) return 'web';
    if (Platform.isIOS) return 'ios';
    if (Platform.isAndroid) return 'android';
    return 'other';
  }

  /// Store the FCM token (when available) and the device platform on the user's
  /// profile row. Platform is written on every login so admins can see Android
  /// vs iOS; the token is only included when we actually have one.
  Future<void> _saveTokenToSupabase(String? token) async {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return;
      final data = <String, dynamic>{'device_platform': _devicePlatform};
      if (token != null) data['fcm_token'] = token;
      await Supabase.instance.client
          .from('users')
          .update(data)
          .eq('id', user.id);
      AppLogger.info('Device platform ($_devicePlatform) + FCM token saved');
    } catch (e) {
      AppLogger.error('Error saving FCM token / platform: $e');
    }
  }

  /// Persist the iOS PushKit VoIP token on the user's profile. The backend uses
  /// it to send the APNs VoIP push that rings CallKit on iOS.
  Future<void> _saveVoipToken(String token) async {
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null || token.isEmpty) return;
      await Supabase.instance.client
          .from('users')
          .update({'voip_token': token})
          .eq('id', user.id);
      AppLogger.info('iOS VoIP token saved');
    } catch (e) {
      AppLogger.error('Error saving VoIP token: $e');
    }
  }

  /// Returns true if this notification should be suppressed because an
  /// identical one (same type + same order) was already shown within 30 s.
  bool _isDuplicate(String? type, Map<String, dynamic> data) {
    if (type == null) return false;
    final orderId = data['order_id'] as String? ??
        data['master_order_id'] as String? ?? '';
    if (orderId.isEmpty) return false;

    final key = '${type}_$orderId';
    final now = DateTime.now();

    // Remove stale entries
    _recentNotifKeys.removeWhere(
      (k, v) => now.difference(v).inSeconds > 60,
    );

    if (_recentNotifKeys.containsKey(key) &&
        now.difference(_recentNotifKeys[key]!).inSeconds < 30) {
      AppLogger.info('Dedup: suppressing duplicate $key');
      return true;
    }
    _recentNotifKeys[key] = now;
    return false;
  }

  /// Handle foreground messages — show local notification
  void _handleForegroundMessage(RemoteMessage message) {
    final notification = message.notification;
    final type = message.data['type'] as String?;

    // Caller cancelled — dismiss the ringing call UI immediately
    if (type == 'call_cancelled') {
      cancelCallNotification();
      // Also tell any open in-app CallScreen to close (realtime can lag).
      onCallCancelled?.call(message.data['call_id'] as String?);
      return;
    }

    // Incoming call — always show our custom call notification with
    // Answer/Decline buttons (whether data-only or notification+data)
    if (type == 'incoming_call') {
      final title =
          message.data['title'] ?? notification?.title ?? 'Incoming Call';
      final body =
          message.data['body'] ??
          notification?.body ??
          'Someone is calling you';
      showCallNotification(title: title, body: body, data: message.data);
      handleNotificationByType(type, title, body, message.data);
      return;
    }

    // Suppress duplicates — DB row-level triggers can fire once per updated
    // restaurant_order row, flooding the user when a multi-order is cancelled.
    if (_isDuplicate(type, message.data)) return;

    // Show a local notification — fall back to data fields when the FCM
    // message has no notification block (data-only messages from edge functions).
    final title = notification?.title ?? message.data['title'] as String? ?? 'HotBite';
    final body  = notification?.body  ?? message.data['body']  as String? ?? '';

    // New order for a driver → show the in-app Uber-style banner (8s) over
    // whatever screen they're on, so they can accept without leaving it.
    if (type == 'new_order') {
      DriverOrderAlert.show(
        orderId: (message.data['order_id'] ?? '').toString(),
        title: title,
        body: body,
        data: message.data,
      );
    }
    if (title.isNotEmpty || body.isNotEmpty) {
      showNotification(title: title, body: body, data: message.data);
    }
    handleNotificationByType(type, title, body, message.data);
  }

  /// Handle when a notification opens the app
  void _handleMessageOpenedApp(RemoteMessage message) {
    AppLogger.info('Notification opened app: ${message.data}');
    handleNotificationByType(
      message.data['type'],
      message.notification?.title ?? '',
      message.notification?.body ?? '',
      message.data,
      navigate: true,
    );
  }

  /// Handle local notification tap
  void _onNotificationTapped(NotificationResponse response) {
    // Handle Answer/Decline action buttons
    if (response.actionId == 'answer_call') {
      AppLogger.info('Call answered via notification action');
      cancelCallNotification();
      if (response.payload != null) {
        try {
          final data = jsonDecode(response.payload!) as Map<String, dynamic>;
          handleNotificationByType(
            data['type'] as String?,
            '',
            '',
            data,
            navigate: true,
          );
        } catch (e) {
          AppLogger.error('Error parsing answer payload: $e');
        }
      }
      return;
    }
    if (response.actionId == 'decline_call') {
      AppLogger.info('Call declined via notification action');
      cancelCallNotification();
      return;
    }

    if (response.payload != null) {
      try {
        final data = jsonDecode(response.payload!) as Map<String, dynamic>;
        handleNotificationByType(
          data['type'] as String?,
          '',
          '',
          data,
          navigate: true,
        );
      } catch (e) {
        AppLogger.error('Error parsing notification payload: $e');
      }
    }
  }

  /// Show local notification
  Future<void> showNotification({
    required String title,
    required String body,
    Map<String, dynamic>? data,
  }) async {
    try {
      await _localNotifications.show(
        id: DateTime.now().millisecondsSinceEpoch ~/ 1000,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _channel.id,
            _channel.name,
            channelDescription: _channel.description,
            importance: Importance.max,
            priority: Priority.high,
            playSound: true,
            sound: const RawResourceAndroidNotificationSound('order_alert'),
            enableVibration: true,
            // Status-bar icon must be a flat white silhouette (alpha-only);
            // the full-colour logo shows as the large icon in the expanded view.
            icon: '@drawable/ic_stat_notification',
            largeIcon: const DrawableResourceAndroidBitmap('@mipmap/ic_launcher'),
          ),
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentBadge: true,
            presentSound: true,
          ),
        ),
        payload: data != null ? jsonEncode(data) : null,
      );
    } catch (e) {
      AppLogger.error('Error showing notification: $e');
    }
  }

  /// Show a high-priority call notification with full-screen intent
  Future<void> showCallNotification({
    required String title,
    required String body,
    Map<String, dynamic>? data,
  }) async {
    try {
      final callId =
          data?['call_id'] as String? ??
          DateTime.now().millisecondsSinceEpoch.toString();
      if (_shownCallIds.contains(callId)) return;
      _shownCallIds.add(callId);
      final callerName = data?['caller_name'] as String? ?? title;
      final ringtone = (data?['ringtone'] as String?)?.trim();

      final params = CallKitParams(
        id: callId,
        nameCaller: callerName,
        appName: 'HotBite',
        type: 0,
        duration: 60000,
        textAccept: 'Answer',
        textDecline: 'Decline',
        extra: data ?? {},
        android: AndroidParams(
          isCustomNotification: true,
          isShowLogo: false,
          // Role-based HotBite ringtone (res/raw/<name>.mp3), chosen server-side;
          // falls back to the generic call_ringtone.
          ringtonePath: (ringtone == null || ringtone.isEmpty)
              ? 'call_ringtone'
              : ringtone,
          backgroundColor: '#1B1B2F',
          actionColor: '#7C3AED',
          incomingCallNotificationChannelName: 'Incoming Calls',
          missedCallNotificationChannelName: 'Missed Calls',
        ),
        ios: const IOSParams(
          handleType: 'generic',
          supportsVideo: false,
          maximumCallGroups: 1,
          maximumCallsPerCallGroup: 1,
          audioSessionMode: 'default',
          audioSessionActive: true,
          audioSessionPreferredSampleRate: 44100.0,
          audioSessionPreferredIOBufferDuration: 0.005,
          supportsDTMF: false,
          supportsHolding: false,
          supportsGrouping: false,
          supportsUngrouping: false,
          configureAudioSession: true,
        ),
      );

      await FlutterCallkitIncoming.showCallkitIncoming(params);
    } catch (e) {
      AppLogger.error('Error showing call notification: $e');
    }
  }

  /// Cancel the call notification (when call is answered/declined)
  Future<void> cancelCallNotification() async {
    _shownCallIds.clear();
    await FlutterCallkitIncoming.endAllCalls();
  }

  /// The user answered on the native call UI (CallKit / call notification).
  ///
  /// iOS: do NOT end the CallKit call here. CallKit owns the audio session it
  /// just activated for the answer and is what keeps the app alive (and the
  /// mic usable) when answered from the lock screen. Ending it right after
  /// answering deactivated the session under Agora as it started and let iOS
  /// suspend the app — the call "crashed" the moment it was answered. Mark it
  /// connected instead; it is ended in [cancelCallNotification] when the call
  /// itself ends. Android: dismiss the ringing notification as before.
  Future<void> onCallAnsweredNatively(String callId) async {
    _shownCallIds.clear();
    if (!kIsWeb && Platform.isIOS) {
      try {
        await FlutterCallkitIncoming.setCallConnected(callId);
      } catch (e) {
        AppLogger.error('CallKit setCallConnected failed: $e');
      }
      return;
    }
    await FlutterCallkitIncoming.endAllCalls();
  }

  /// Set by the active CallScreen: the user hung up from the native iOS call
  /// UI (lock screen / Dynamic Island), so the app call must end too.
  static void Function()? onNativeCallEnded;

  /// Handle notification by type
  void handleNotificationByType(
    String? type,
    String title,
    String body,
    Map<String, dynamic> data, {
    bool navigate = false,
    bool autoAccept = false,
  }) {
    switch (type) {
      case 'new_order':
        AppLogger.info('New order notification: $title');
        // Trigger in-app refresh callback
        onNewOrderReceived?.call();
        if (navigate) {
          // Open the Orders hub on the Get Orders tab.
          navigatorKey?.currentState?.pushNamed('/driver-orders');
        }
        break;
      case 'new_restaurant_order':
        AppLogger.info('New restaurant order notification: $title');
        onNewOrderForRestaurant?.call();
        if (navigate) {
          navigatorKey?.currentState?.pushNamed('/restaurant-orders');
        }
        break;
      case 'new_order_admin':
        AppLogger.info('New order for admin: $title');
        onNewOrderForAdmin?.call();
        break;
      case 'order_placed':
      case 'order_confirmed':
      case 'preparing':
      case 'out_for_delivery':
      case 'delivered':
      case 'order_cancelled':
        AppLogger.info('Order lifecycle notification [$type]: $title');
        onOrderNotificationReceived?.call(type ?? '', title, body, data);
        if (navigate) {
          navigatorKey?.currentState?.pushNamed('/notifications');
        }
        break;
      case 'order_status_update':
        AppLogger.info('Order status update: $body');
        onOrderNotificationReceived?.call(
          type ?? 'order_status_update',
          title,
          body,
          data,
        );
        if (navigate) {
          navigatorKey?.currentState?.pushNamed('/notifications');
        }
        break;
      case 'new_package':
        AppLogger.info('New package delivery notification: $title');
        onNewPackageReceived?.call();
        if (navigate) {
          navigatorKey?.currentState?.pushNamed('/driver/packages');
        }
        break;
      case 'new_ride':
        AppLogger.info('New ride request notification: $title');
        onNewRideReceived?.call();
        if (navigate) {
          navigatorKey?.currentState?.pushNamed('/rides/driver/bidding');
        }
        break;
      case 'delivery_update':
        AppLogger.info('Delivery update: $body');
        if (navigate) {
          navigatorKey?.currentState?.pushNamed('/active-deliveries');
        }
        break;
      case 'incoming_call':
        AppLogger.info('Incoming call notification: $title');
        // Navigate to call screen if user taps the notification
        if (navigate) {
          final callId = data['call_id'] as String?;
          final callerId = data['caller_id'] as String?;
          final callerName = data['caller_name'] as String?;
          final orderId = data['order_id'] as String?;
          final channelName = data['channel_name'] as String?;
          final receiverId = data['user_id'] as String?;
          if (callId != null &&
              callerId != null &&
              orderId != null &&
              channelName != null) {
            // Dedup: a cold-start answer can arrive via both the queued
            // actionCallAccept event and checkForLaunchCall(); only open once.
            if (_navigatedCallId == callId) break;
            _navigatedCallId = callId;
            navigatorKey?.currentState?.pushNamed(
              '/call',
              arguments: {
                'call': CallRecord(
                  id: callId,
                  orderId: orderId,
                  callerId: callerId,
                  receiverId: receiverId ?? '',
                  channelName: channelName,
                  status: CallStatus.ringing,
                  createdAt: DateTime.now(),
                ),
                'isCaller': false,
                'otherPartyName': callerName,
                'callerRole': data['caller_role'] as String?,
                // When the user tapped "Answer" on the CallKit notification,
                // open the call already-accepted so it connects immediately
                // instead of making them press Answer again in-app.
                'autoAccept': autoAccept,
              },
            );
          }
        }
        break;
      case 'call_cancelled':
        AppLogger.info('Call cancelled remotely');
        cancelCallNotification();
        onCallCancelled?.call(data['call_id'] as String?);
        break;
      case 'promo':
      case 'admin_broadcast':
        AppLogger.info('Promo/broadcast notification: $title');
        if (navigate) {
          // Deterministic landing so tapping a marketing push always opens the
          // customer home cleanly (never leaves the app on a blank screen).
          navigatorKey?.currentState?.pushNamedAndRemoveUntil(
            '/customer-home',
            (route) => route.isFirst,
          );
        }
        break;
      case 'feedback_response':
        AppLogger.info('Feedback reply notification: $title');
        if (navigate) {
          navigatorKey?.currentState?.pushNamed('/feedback');
        }
        break;
      case 'birthday':
        AppLogger.info('Birthday notification: $title');
        if (navigate) {
          navigatorKey?.currentState?.pushNamed(
            '/birthday-reward',
            arguments: {
              'promoCode': data['promo_code'] as String?,
              'discountAmount': data['discount_amount'] as String?,
            },
          );
        }
        break;
      case 'new_message':
        AppLogger.info('New message notification: $title');
        if (navigate) {
          final orderId = data['order_id'] as String?;
          final senderName = data['sender_name'] as String? ?? 'Chat';
          if (orderId != null) {
            navigatorKey?.currentState?.pushNamed(
              '/chat',
              arguments: {'orderId': orderId, 'otherPartyName': senderName},
            );
          }
        }
        break;
      default:
        AppLogger.info('Notification: $title - $body');
    }
  }

  /// Subscribe to notification topic
  Future<void> subscribeToTopic(String topic) async {
    if (kIsWeb) return;
    try {
      await _messaging.subscribeToTopic(topic);
      AppLogger.info('Subscribed to topic: $topic');
    } catch (e) {
      AppLogger.error('Error subscribing to topic: $e');
    }
  }

  /// Unsubscribe from notification topic
  Future<void> unsubscribeFromTopic(String topic) async {
    if (kIsWeb) return;
    try {
      await _messaging.unsubscribeFromTopic(topic);
      AppLogger.info('Unsubscribed from topic: $topic');
    } catch (e) {
      AppLogger.error('Error unsubscribing from topic: $e');
    }
  }
}
