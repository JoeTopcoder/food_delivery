import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import '../../models/comms/chat_model.dart';
import '../../models/ordering/order_model.dart';
import '../../models/catalog/restaurant_model.dart';
import '../../providers/comms/chat_provider.dart';
import '../../providers/auth_user/user_provider.dart';
import '../../services/social/agora_service.dart';
import '../../services/call/call_fallback_service.dart';
import '../../services/call/dialin_route_service.dart';
import '../../config/supabase_config.dart';
import '../../providers/platform/feature_providers.dart';
import '../../services/notifications/notification_service.dart';
import '../../utils/app_theme.dart';
import '../../config/app_constants.dart';
import '../../utils/app_feedback_widgets.dart';

class CallScreen extends ConsumerStatefulWidget {
  final CallRecord call;
  final bool isCaller;
  final String? otherPartyName;

  /// Role of the caller ('driver' | 'admin' | 'restaurant' | 'user'). Used to
  /// show the receiver who's calling (e.g. "Driver", "HotBite").
  final String? callerRole;

  /// When true, the receiver already tapped "Answer" (on the CallKit
  /// notification), so the screen accepts the call immediately instead of
  /// showing the ringing state and waiting for a second in-app Answer tap.
  final bool autoAccept;

  const CallScreen({
    super.key,
    required this.call,
    required this.isCaller,
    this.otherPartyName,
    this.callerRole,
    this.autoAccept = false,
  });

  @override
  ConsumerState<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends ConsumerState<CallScreen>
    with TickerProviderStateMixin {
  // ── Call state ─────────────────────────────────────────────────────────────
  late CallStatus _callStatus;
  int _seconds = 0;
  Timer? _durationTimer;
  Timer? _ringTimer;
  AudioPlayer? _ringPlayer;
  // Pending ringtone teardown. On iOS the native channel must be the only thing
  // touching AVAudioSession during the call (see AgoraService.init), so call
  // audio activation waits for the ringtone player to fully stop first.
  Future<void>? _ringtoneStopping;

  // ── Audio controls ─────────────────────────────────────────────────────────
  bool _isMuted = false;
  // Calls default to speakerphone — the engine forces the speaker route on join
  // so a flaky Bluetooth device can't hijack and silence the call. Keep this in
  // sync with that default so the toggle shows the correct state.
  bool _isSpeaker = true;

  // ── Stage indicators ───────────────────────────────────────────────────────
  // ignore: unused_field
  bool _micReady = false;
  // ignore: unused_field
  bool _engineReady = false;
  // ignore: unused_field
  bool _tokenReady = false;
  bool _channelReady = false;
  bool _audioReady = false;
  String? _stageError;

  // ── Join state ─────────────────────────────────────────────────────────────
  String? _token;
  bool _isJoining = false;
  int _joinRetryCount = 0;
  Timer? _remoteLeftTimer; // grace period before ending call on user leave

  // ── Telephone fallback (separate from Agora; feature-flagged) ───────────────
  final CallFallbackService _fallback = CallFallbackService();
  Timer? _connectTimeoutTimer; // accepted-but-never-connected watchdog
  bool _rtcEverConnected = false;
  bool _fallbackEnabled = false;
  // §3 no-mobile-data carrier dial-in: issued + cached while online so the rider
  // can still reach the customer over carrier voice with no data.
  final DialInRouteService _dialInService =
      DialInRouteService(SupabaseConfig.client);
  DialInRoute? _dialInRoute;
  bool _showPhoneButton = false; // manual "Connect by phone" after no-answer
  FallbackPhase _fallbackPhase = FallbackPhase.idle;
  String? _fallbackId;
  bool _fallbackMock = false;
  bool _fallbackInFlight = false;

  // ── Animation ──────────────────────────────────────────────────────────────
  late AnimationController _pulseCtrl;
  late Animation<double> _pulseAnim;

  final _agora = AgoraService.instance;

  // ── Lifecycle ──────────────────────────────────────────────────────────────
  @override
  void initState() {
    super.initState();
    _callStatus = widget.call.status;

    // "Answer" tapped on the CallKit notification: treat the call as accepted
    // from the start so _initCall() runs the proper mic → engine → join path
    // (same as pressing Answer in-app) and audio connects immediately, instead
    // of opening in the ringing state and needing a second Answer tap.
    final bool answerFromNotification = widget.autoAccept &&
        !widget.isCaller &&
        _callStatus == CallStatus.ringing;
    if (answerFromNotification) _callStatus = CallStatus.accepted;

    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    _pulseAnim = Tween<double>(
      begin: 1.0,
      end: 1.35,
    ).animate(CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeOut));

    if (_callStatus == CallStatus.ringing) _startRinging();
    if (_callStatus == CallStatus.accepted) {
      _startDurationTimer();
      _startConnectTimeout();
    }
    // Server-side bookkeeping for a notification-answered call: dismiss the
    // CallKit ring and tell the backend the call was accepted. The media path
    // is handled by _initCall() because status is already 'accepted'.
    if (answerFromNotification) {
      _stopRinging();
      // Keep the native (CallKit) call alive on iOS — see onCallAnsweredNatively.
      NotificationService().onCallAnsweredNatively(widget.call.id);
      ref
          .read(chatServiceProvider)
          .updateCallStatus(widget.call.id, CallStatus.accepted);
    }

    // Read the telephone-fallback feature flag once (default off). Agora is
    // unaffected whether this is on or off.
    ref.read(callFallbackEnabledProvider.future).then((enabled) {
      if (mounted) setState(() => _fallbackEnabled = enabled);
      // Driver only: issue + cache a no-data dial-in route while we have data,
      // so it's available if the online fallback later fails without network.
      if (enabled && widget.isCaller) _prepareDialInRoute();
    }).catchError((_) {});

    _listenForCallUpdates();
    _initCall();

    // If the other party cancels/ends, a call_cancelled push arrives — close
    // this screen immediately rather than waiting on the realtime row update.
    NotificationService.onNativeCallEnded = () {
      if (mounted) _endCall();
    };

    NotificationService.onCallCancelled = (callId) {
      if (!mounted) return;
      if (callId != null && callId != widget.call.id) return;
      if (_callStatus == CallStatus.ended) return;
      _stopRinging();
      _durationTimer?.cancel();
      if (mounted) setState(() => _callStatus = CallStatus.ended);
      _agora.leaveChannel().then((_) {
        if (mounted) Navigator.of(context).maybePop();
      });
    };
  }

  @override
  void dispose() {
    NotificationService.onCallCancelled = null;
    NotificationService.onNativeCallEnded = null;
    // Whatever way the screen closed (remote hang-up, cancel push, timeout),
    // release the native CallKit call kept alive since the answer.
    NotificationService().cancelCallNotification();
    _durationTimer?.cancel();
    _ringTimer?.cancel();
    _disposeRingtone();
    _remoteLeftTimer?.cancel();
    _connectTimeoutTimer?.cancel();
    _fallback.dispose();
    _pulseCtrl.dispose();
    _agora.clearCallbacks();
    _agora.leaveChannel();
    _deactivateIosAudio();
    super.dispose();
  }

  // ── Init: permission → engine → join ──────────────────────────────────────
  Future<void> _initCall() async {
    // 0. Force-leave any stale channel from a previous call
    await _agora.leaveChannel();

    // 0b. Start fetching the Agora token NOW, in parallel with mic-permission
    // and engine init. The server round-trip to mint the token is the slowest
    // step, so overlapping it means the token is already in hand by the time we
    // join — audio connects right away instead of lagging a few seconds after
    // the call is answered (covers the auto-accept path too, which skips the
    // ringing pre-warm below).
    final Future<String?> tokenFuture =
        (_token != null && _token!.isNotEmpty)
            ? Future<String?>.value(_token)
            : _fetchToken();

    // 1. Microphone permission
    final hasMic = await _agora.requestMicPermission();
    if (!mounted) return;
    if (!hasMic) {
      setState(() => _stageError = 'Microphone permission denied');
      if (mounted) {
        AppSnackbar.warning(
          context,
          'Microphone permission required for calls',
        );
      }
      return;
    }
    setState(() => _micReady = true);

    // 2. Wire up engine callbacks
    _wireCallbacks();

    // 3. Initialize engine (idempotent)
    final ok = await _agora.init();
    if (!mounted) return;
    if (!ok) {
      setState(() => _stageError = 'Engine failed to start');
      return;
    }

    // 4. Caller joins immediately; receiver joins after accepting
    if (widget.isCaller || _callStatus == CallStatus.accepted) {
      // iOS owns the AVAudioSession (Agora is restricted from it — see
      // AgoraService.init), so activate the native playAndRecord session BEFORE
      // joining, otherwise mic capture can start against an inactive session and
      // the call is silent until the post-join activation lands.
      await _activateIosAudio();
      if (!mounted) return;
      // Use the token already being fetched in parallel (0b) so joining isn't
      // blocked on a cold server round-trip.
      _token ??= await tokenFuture;
      if (!mounted) return;
      await _joinChannel();
    } else if (_callStatus == CallStatus.ringing) {
      // Receiver: PRE-WARM the Agora token while the phone is still ringing so
      // that when the user taps Answer we only have to joinChannel — audio is
      // essentially immediate instead of waiting for a cold token fetch.
      _token ??= await tokenFuture;
    }
  }

  /// Wire Agora callbacks. Extracted so we can re-wire after forceReinit.
  void _wireCallbacks() {
    _agora.onEngineReady = () {
      if (mounted) setState(() => _engineReady = true);
    };
    _agora.onJoined = (_) async {
      if (!mounted) return;
      setState(() {
        _channelReady = true;
        _audioReady = true; // local audio is live once we join
        _isJoining = false;
        _joinRetryCount = 0;
        _stageError = null; // a successful join clears any earlier transient error
      });
      await _agora.ensureAudioActive();
      _agora.setVolumes();
      // Local audio is live — make sure iOS has an active playAndRecord session.
      await _activateIosAudio();
    };
    _agora.onUserJoined = (_) {
      if (mounted) {
        setState(() {
          _audioReady = true;
          _stageError = null; // remote joined — we're connected
        });
      }
      // Remote user reconnected — cancel any pending end-call timer
      _remoteLeftTimer?.cancel();
      _remoteLeftTimer = null;
      _onRtcConnected();
    };
    _agora.onRemoteAudioActive = () {
      if (mounted) {
        setState(() {
          _audioReady = true;
          _stageError = null; // audio flowing — connected
        });
      }
      _remoteLeftTimer?.cancel();
      _remoteLeftTimer = null;
      _onRtcConnected();
    };
    _agora.onUserLeft = (_) {
      if (mounted) setState(() => _audioReady = false);
      // Don't end immediately — give 10s for the remote party to reconnect
      // (covers brief network hiccups, app backgrounding, etc.)
      if (mounted && _callStatus == CallStatus.accepted) {
        _remoteLeftTimer?.cancel();
        _remoteLeftTimer = Timer(const Duration(seconds: 10), () {
          if (!mounted || _callStatus == CallStatus.ended) return;
          // Established call dropped and did not recover within the grace window.
          // If fallback is enabled and the call had actually connected, bridge by
          // phone instead of silently ending. Otherwise keep the old behavior.
          if (_fallbackEnabled && _rtcEverConnected) {
            _triggerFallback(FallbackReason.reconnectFailed);
          } else {
            _endCall();
          }
        });
      } else if (mounted && _callStatus == CallStatus.ringing) {
        // During ringing, the other party hasn't connected yet — ignore
      }
    };
    _agora.onConnectionFailed = () {
      if (!mounted) return;
      setState(() {
        _stageError = 'Connection failed — retrying';
        _channelReady = false;
        _audioReady = false;
      });
      _retryJoin();
    };
    _agora.onTokenExpiring = _renewToken;
    _agora.onError = (err) {
      if (mounted) setState(() => _stageError = err);
    };
  }

  // ── Fetch Agora token ──────────────────────────────────────────────────────
  Future<String?> _fetchToken() async {
    try {
      final result = await ref
          .read(chatServiceProvider)
          .fetchAgoraToken(widget.call.id, widget.call.channelName);
      if (result != null && result.token.isNotEmpty) {
        if (mounted) setState(() => _tokenReady = true);
        return result.token;
      }
      if (mounted) setState(() => _stageError = 'Empty token from server');
      return null;
    } catch (e) {
      if (mounted) setState(() => _stageError = 'Token error: $e');
      return null;
    }
  }

  // ── Join Agora channel ─────────────────────────────────────────────────────
  Future<void> _joinChannel() async {
    if (_isJoining) {
      if (kDebugMode)
        debugPrint('CallScreen: _joinChannel skipped — already joining');
      return;
    }
    if (_agora.isInChannel) {
      if (kDebugMode)
        debugPrint('CallScreen: already in channel — marking ready');
      if (mounted) {
        setState(() {
          _channelReady = true;
          _audioReady = true;
        });
      }
      return;
    }
    _isJoining = true;
    if (mounted) setState(() => _stageError = null);

    // Reuse a token pre-fetched during ringing; only hit the server if we
    // don't already have one (or a retry cleared it).
    _token ??= await _fetchToken();
    if (!mounted) {
      _isJoining = false;
      return;
    }
    if (_token == null || _token!.isEmpty) {
      if (kDebugMode)
        debugPrint('CallScreen: token null/empty — will retry in 3s');
      _isJoining = false;
      // Auto-retry after 3 s
      Future.delayed(const Duration(seconds: 3), () {
        if (mounted && !_agora.isInChannel) {
          _joinChannel();
        }
      });
      return;
    }

    if (kDebugMode) {
      debugPrint(
        'CallScreen: calling joinChannel with token (${_token!.length} chars)',
      );
    }
    final joined = await _agora.joinChannel(
      token: _token!,
      channelName: widget.call.channelName,
    );
    _isJoining = false;

    if (!joined && mounted) {
      setState(() => _stageError = 'Join returned false — retrying');
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted && !_agora.isInChannel && !_isJoining) _retryJoin();
      });
      return;
    }

    // Safety net: retry after 8 s if channel not connected
    Future.delayed(const Duration(seconds: 8), () {
      if (mounted && !_agora.isInChannel && !_isJoining) _retryJoin();
    });
  }

  Future<void> _retryJoin() async {
    if (_isJoining) return;
    _joinRetryCount++;
    if (_joinRetryCount > 6) {
      if (mounted) {
        setState(
          () => _stageError = 'Could not connect — check your connection',
        );
      }
      return;
    }
    if (kDebugMode)
      debugPrint('CallScreen: retry #$_joinRetryCount — re-joining...');

    // If the engine has accumulated failures, force a full reinit
    if (_agora.needsReinit) {
      if (kDebugMode)
        debugPrint('CallScreen: engine corrupted — forcing reinit');
      if (mounted) setState(() => _stageError = 'Reinitializing audio...');
      final ok = await _agora.forceReinit();
      if (!mounted) return;
      if (!ok) {
        setState(() => _stageError = 'Engine reinit failed');
        return;
      }
      // Re-wire callbacks after reinit since forceReinit clears them
      _wireCallbacks();
      setState(() {
        _engineReady = true;
        _stageError = null;
      });
    }

    if (mounted) {
      setState(() {
        _stageError = 'Retrying (#$_joinRetryCount)...';
        _tokenReady = false;
        _channelReady = false;
        _audioReady = false;
      });
    }
    _token = null;
    await _agora.leaveChannel();
    await Future.delayed(const Duration(milliseconds: 800));
    if (mounted) _joinChannel();
  }

  Future<void> _renewToken() async {
    final newToken = await _fetchToken();
    if (newToken != null) {
      _token = newToken;
      await _agora.renewToken(newToken);
    }
  }

  // ── Call lifecycle ─────────────────────────────────────────────────────────
  Future<void> _acceptCall() async {
    _stopRinging();
    NotificationService().cancelCallNotification();
    await ref
        .read(chatServiceProvider)
        .updateCallStatus(widget.call.id, CallStatus.accepted);
    if (mounted) {
      setState(() => _callStatus = CallStatus.accepted);
      _startDurationTimer();
      _startConnectTimeout();
    }

    // Ensure engine is ready before joining
    if (!_agora.isInChannel && !_isJoining) {
      // Re-init engine if needed (idempotent)
      final ok = await _agora.init();
      if (!mounted) return;
      if (!ok) {
        setState(() => _stageError = 'Engine failed on accept');
        return;
      }
      await _joinChannel();
    }
  }

  Future<void> _declineCall() async {
    _stopRinging();
    NotificationService().cancelCallNotification();
    await ref
        .read(chatServiceProvider)
        .updateCallStatus(widget.call.id, CallStatus.declined);
    await _agora.leaveChannel();
    if (mounted) Navigator.of(context).pop();
  }

  // ── Telephone-fallback hooks (separate from Agora) ──────────────────────────

  /// RTC connected (remote joined / audio flowing). Cancels the connect-timeout
  /// watchdog and, if a fallback was mid-request, resolves the race by cancelling
  /// it — a working Agora call must never be replaced by a phone bridge.
  // ── iOS audio session ──────────────────────────────────────────────────
  // iOS stays silent on a voice call unless the shared AVAudioSession is in
  // .playAndRecord and active. Agora's own management isn't reliable here, so
  // we explicitly drive it through a native method channel. No-op on Android.
  static const MethodChannel _callAudioChannel =
      MethodChannel('hotbite/call_audio');

  Future<void> _activateIosAudio() async {
    if (!Platform.isIOS) return;
    // Never reconfigure the session while the ringtone player is still
    // releasing it — concurrent session mutation is what crashed Agora.
    final stopping = _ringtoneStopping;
    if (stopping != null) {
      await stopping.timeout(const Duration(seconds: 2), onTimeout: () {});
    }
    try {
      await _callAudioChannel.invokeMethod('activate', {'speaker': _isSpeaker});
    } catch (_) {/* best-effort */}
  }

  Future<void> _deactivateIosAudio() async {
    if (!Platform.isIOS) return;
    try {
      await _callAudioChannel.invokeMethod('deactivate');
    } catch (_) {/* best-effort */}
  }

  void _onRtcConnected() {
    // Make sure iOS actually has an active audio session now that media is up.
    _activateIosAudio();
    _rtcEverConnected = true;
    _connectTimeoutTimer?.cancel();
    _connectTimeoutTimer = null;
    if (mounted && _showPhoneButton) setState(() => _showPhoneButton = false);
    // Agora won the race — cancel any pending (not-yet-bridged) fallback.
    if (_fallbackId != null &&
        _fallbackPhase != FallbackPhase.phoneConnected &&
        _fallbackPhase != FallbackPhase.idle) {
      final id = _fallbackId!;
      _fallback.cancel(id);
      _fallback.dispose();
      if (mounted) {
        setState(() {
          _fallbackPhase = FallbackPhase.idle;
          _fallbackId = null;
        });
      }
    }
  }

  /// Accepted call that never establishes RTC within 15s → request phone fallback.
  void _startConnectTimeout() {
    if (!_fallbackEnabled) return;
    _connectTimeoutTimer?.cancel();
    _connectTimeoutTimer = Timer(const Duration(seconds: 15), () {
      if (!mounted) return;
      if (_rtcEverConnected || _audioReady) return; // connected in time
      if (_callStatus == CallStatus.ended) return;
      _triggerFallback(FallbackReason.connectTimeout);
    });
  }

  /// Switch from Agora to the private phone bridge. Terminates the Agora attempt
  /// first (so the customer can't answer a stale invite), then asks the backend
  /// to bridge. Atomic: if Agora connects before commit, _onRtcConnected cancels.
  Future<void> _triggerFallback(FallbackReason reason) async {
    if (!_fallbackEnabled || _fallbackInFlight) return;
    if (_fallbackPhase == FallbackPhase.phoneConnected) return;
    _fallbackInFlight = true;
    _connectTimeoutTimer?.cancel();

    if (mounted) {
      setState(() {
        _fallbackPhase = FallbackPhase.requesting;
        _showPhoneButton = false;
      });
    }

    // Terminate the Agora attempt through its existing cleanup/signaling path so
    // a stale invitation can't be answered. We do NOT navigate away.
    try {
      await _agora.leaveChannel();
    } catch (_) {}

    final res = await _fallback.request(
      orderId: widget.call.orderId ?? '',
      callId: widget.call.id,
      reason: reason,
    );
    _fallbackInFlight = false;
    if (!mounted) return;

    if (!res.ok || res.fallbackId == null) {
      setState(() => _fallbackPhase = FallbackPhase.failed);
      return;
    }
    setState(() {
      _fallbackId = res.fallbackId;
      _fallbackMock = res.mock;
      _fallbackPhase = FallbackPhase.connectingByPhone;
    });
    _fallback.watch(res.fallbackId!, (phase) {
      if (mounted) setState(() => _fallbackPhase = phase);
    });
  }

  Future<void> _cancelFallback() async {
    final id = _fallbackId;
    if (id != null) await _fallback.cancel(id);
    _fallback.dispose();
    if (mounted) {
      setState(() {
        _fallbackPhase = FallbackPhase.idle;
        _fallbackId = null;
      });
    }
  }

  // §3: fetch+cache the dial-in route now (online), or fall back to a cached one.
  Future<void> _prepareDialInRoute() async {
    final orderId = widget.call.orderId;
    if (orderId == null || orderId.isEmpty) return;
    final route = await _dialInService.fetchAndCache(orderId) ??
        await _dialInService.getCached(orderId);
    if (mounted && route != null) setState(() => _dialInRoute = route);
  }

  // §3: open the native dialer to the HotBite relay number (works with no data).
  // The PIN is shown so the rider can enter it when prompted.
  Future<void> _dialInByPhone() async {
    final route = _dialInRoute;
    if (route == null || !route.isValid) return;
    final ok = await _dialInService.dial(route);
    if (!ok && mounted) {
      AppSnackbar.error(context, 'Could not open the dialer.');
    }
  }

  // Driver-facing fallback status. NEVER shows a phone number.
  ({IconData icon, String title, String body}) _fallbackCopy() {
    switch (_fallbackPhase) {
      case FallbackPhase.requesting:
        return (icon: Icons.sync_rounded, title: 'In-app call could not connect',
            body: 'Switching to a phone call…');
      case FallbackPhase.connectingByPhone:
        return (icon: Icons.phone_forwarded_rounded, title: 'Connecting by phone',
            body: 'A regular incoming HotBite call will arrive on your phone shortly.');
      case FallbackPhase.answerIncoming:
        return (icon: Icons.ring_volume_rounded, title: 'Answer the incoming HotBite call',
            body: 'Pick up and press 1 to be connected to your customer.');
      case FallbackPhase.callingCustomer:
        return (icon: Icons.phone_in_talk_rounded, title: 'Calling customer',
            body: 'Please hold while we connect you.');
      case FallbackPhase.phoneConnected:
        return (icon: Icons.check_circle_rounded, title: 'Phone call connected',
            body: 'You are now connected by phone.');
      case FallbackPhase.customerNoAnswer:
        return (icon: Icons.phone_missed_rounded, title: 'Customer did not answer',
            body: 'You can try again shortly.');
      case FallbackPhase.failed:
        return (icon: Icons.error_outline_rounded, title: 'Phone connection failed',
            body: 'Please try again, or contact support.');
      case FallbackPhase.cancelled:
        return (icon: Icons.cancel_rounded, title: 'Cancelled', body: '');
      case FallbackPhase.idle:
        return (icon: Icons.phone_rounded, title: '', body: '');
    }
  }

  Widget _buildFallbackSheet() {
    final c = _fallbackCopy();
    final pending = _fallbackPhase == FallbackPhase.requesting ||
        _fallbackPhase == FallbackPhase.connectingByPhone ||
        _fallbackPhase == FallbackPhase.answerIncoming ||
        _fallbackPhase == FallbackPhase.callingCustomer;
    final terminal = _fallbackPhase == FallbackPhase.phoneConnected ||
        _fallbackPhase == FallbackPhase.failed ||
        _fallbackPhase == FallbackPhase.customerNoAnswer ||
        _fallbackPhase == FallbackPhase.cancelled;
    return SafeArea(
      top: false,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 16)],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(c.icon, color: AppTheme.primaryColor),
              const SizedBox(width: 10),
              Expanded(
                child: Text(c.title,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ),
              if (_fallbackMock)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                      color: Colors.orange.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6)),
                  child: const Text('MOCK',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.orange)),
                ),
            ]),
            if (c.body.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(c.body, style: const TextStyle(fontSize: 13, color: Colors.black54)),
            ],
            // §3: no-data carrier dial-in — offered when the online path failed
            // / no answer and a valid route is cached. Works without network.
            if ((_fallbackPhase == FallbackPhase.failed ||
                    _fallbackPhase == FallbackPhase.customerNoAnswer) &&
                (_dialInRoute?.isValid ?? false)) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('No internet? Call the customer over your phone line.',
                        style: TextStyle(fontSize: 12.5, color: Colors.black87)),
                    const SizedBox(height: 6),
                    Text('When prompted, enter PIN  ${_dialInRoute!.pin}',
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _dialInByPhone,
                        icon: const Icon(Icons.dialpad_rounded, size: 18),
                        label: const Text('Call customer by phone (no data)'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            Row(children: [
              if (pending)
                Expanded(
                  child: OutlinedButton(
                    onPressed: _cancelFallback,
                    child: const Text('Cancel'),
                  ),
                ),
              if (terminal)
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      setState(() => _fallbackPhase = FallbackPhase.idle);
                      _endCall();
                    },
                    child: const Text('Done'),
                  ),
                ),
            ]),
          ],
        ),
      ),
    );
  }

  Future<void> _endCall() async {
    if (_callStatus == CallStatus.ended) return;
    _durationTimer?.cancel();
    _remoteLeftTimer?.cancel();
    _remoteLeftTimer = null;
    _stopRinging();
    NotificationService().cancelCallNotification();
    if (mounted) setState(() => _callStatus = CallStatus.ended);
    await ref
        .read(chatServiceProvider)
        .updateCallStatus(widget.call.id, CallStatus.ended);
    await _agora.leaveChannel();
    await _deactivateIosAudio();
    if (mounted) {
      await Future.delayed(const Duration(milliseconds: 400));
      if (mounted) Navigator.of(context).pop();
    }
  }

  // ── Real-time call status listener ────────────────────────────────────────
  void _listenForCallUpdates() {
    final userId = widget.isCaller
        ? widget.call.callerId
        : widget.call.receiverId;
    ref.listenManual(activeCallsProvider(userId), (_, next) {
      next.whenData((calls) {
        final match = calls.where((c) => c.id == widget.call.id).toList();
        if (match.isEmpty) return;
        final updated = match.first;
        if (updated.status == _callStatus) return;
        if (!mounted) return;
        // Never regress a call that's already accepted/connected back to
        // 'ringing'. When the receiver answers (especially straight from the
        // CallKit notification), we flip to accepted locally and connect
        // immediately, but the server row still reads 'ringing' for a moment
        // until our own accept commits — applying that stale value would flash
        // the ringing screen for a few seconds.
        if (updated.status == CallStatus.ringing &&
            _callStatus == CallStatus.accepted) {
          return;
        }
        setState(() => _callStatus = updated.status);
        switch (_callStatus) {
          case CallStatus.accepted:
            _stopRinging();
            _startDurationTimer();
            // Receiver joins now that call was accepted
            if (!_agora.isInChannel && !_isJoining) {
              _joinChannel();
            }
            break;
          case CallStatus.ended:
          case CallStatus.declined:
          case CallStatus.missed:
          case CallStatus.failed:
            _stopRinging();
            _durationTimer?.cancel();
            _agora.leaveChannel().then((_) {
              if (mounted) Navigator.of(context).pop();
            });
            break;
          default:
            break;
        }
      });
    });
  }

  // ── Ringing helpers ────────────────────────────────────────────────────────
  // Role-based ringtone for the receiver (same sounds Android plays natively).
  String get _ringtoneAsset {
    switch (widget.callerRole) {
      case 'driver':
        return 'assets/sounds/hotbite_ring_driver.mp3';
      case 'restaurant':
        return 'assets/sounds/hotbite_ring_restaurant.mp3';
      case 'customer':
        return 'assets/sounds/hotbite_ring_customer.mp3';
      default:
        return 'assets/sounds/call_ringtone.wav';
    }
  }

  Future<void> _playRingtone() async {
    // Only the receiver hears a ringtone, and never after answering on CallKit.
    if (widget.isCaller || widget.autoAccept) return;
    final player = AudioPlayer();
    _ringPlayer = player;
    try {
      await player.setAsset(_ringtoneAsset);
      await player.setLoopMode(LoopMode.one);
      // Ringing may have stopped (answered/declined) while the asset loaded.
      if (_ringPlayer != player || _callStatus != CallStatus.ringing) {
        await player.dispose();
        return;
      }
      // Not awaited: play() completes only when playback stops.
      unawaited(player.play());
    } catch (e) {
      if (kDebugMode) debugPrint('Ringtone failed: $e');
    }
  }

  void _disposeRingtone() {
    final player = _ringPlayer;
    _ringPlayer = null;
    if (player != null) {
      _ringtoneStopping = player
          .stop()
          .whenComplete(player.dispose)
          .catchError((Object _) {});
    }
  }

  void _startRinging() {
    _pulseCtrl.repeat(reverse: true);
    _playRingtone();
    HapticFeedback.mediumImpact();
    _ringTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (_callStatus == CallStatus.ringing && mounted) {
        HapticFeedback.mediumImpact();
      }
    });
    // Customer hasn't answered the in-app invite within 30s → offer the driver a
    // manual "Connect by phone" button (we don't auto-switch on no-answer).
    if (widget.isCaller && _fallbackEnabled) {
      Timer(const Duration(seconds: 30), () {
        if (!mounted) return;
        if (_callStatus == CallStatus.ringing && !_rtcEverConnected) {
          setState(() => _showPhoneButton = true);
        }
      });
    }
  }

  void _stopRinging() {
    _ringTimer?.cancel();
    _ringTimer = null;
    _disposeRingtone();
    _pulseCtrl
      ..stop()
      ..reset();
  }

  void _startDurationTimer() {
    _durationTimer?.cancel();
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _seconds++);
    });
  }

  String get _formattedDuration {
    final m = (_seconds ~/ 60).toString().padLeft(2, '0');
    final s = (_seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Color get _accent =>
      widget.isCaller ? AppTheme.primaryColor : const Color(0xFF22C55E);

  /// What the receiver sees as the caller. Admin → "HotBite", driver →
  /// "Driver", restaurant → the store/name, otherwise the caller's name.
  String get _displayName {
    if (!widget.isCaller) {
      switch (widget.callerRole) {
        case 'admin':
          return 'HotBite';
        case 'driver':
          return 'Driver';
        case 'restaurant':
          return widget.otherPartyName ?? 'Restaurant';
      }
    }
    return widget.otherPartyName ?? 'Order Participant';
  }

  /// Small line under the name describing who this is on the call.
  String? get _subtitle {
    // The party being shown. When we're the caller, that's the other party's
    // role, which we don't always know — so key off callerRole when we're the
    // receiver, and infer "delivery driver" for the common customer↔driver case.
    switch (widget.callerRole) {
      case 'admin':
        return 'HotBite Support';
      case 'driver':
        return 'Your delivery driver';
      case 'restaurant':
        return 'Restaurant';
    }
    // Caller side (e.g. driver calling the customer) — label the person we rang.
    return widget.isCaller ? 'On your order' : null;
  }

  /// Avatar icon for role-based callers (initials look odd for "HotBite").
  IconData? get _callerIcon {
    if (widget.isCaller) return null;
    switch (widget.callerRole) {
      case 'admin':
        return Icons.support_agent_rounded;
      case 'driver':
        return Icons.delivery_dining_rounded;
      case 'restaurant':
        return Icons.storefront_rounded;
    }
    return null;
  }

  String get _initials {
    final parts = _displayName.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts[1].substring(0, 1))
        .toUpperCase();
  }

  // ── Build ──────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final accent = _accent;
    return Scaffold(
      floatingActionButton: (_showPhoneButton && _fallbackPhase == FallbackPhase.idle)
          ? FloatingActionButton.extended(
              onPressed: () => _triggerFallback(FallbackReason.noAnswerManual),
              backgroundColor: const Color(0xFF22C55E),
              icon: const Icon(Icons.phone_in_talk_rounded),
              label: const Text('Connect by phone'),
            )
          : null,
      bottomSheet: _fallbackPhase == FallbackPhase.idle ? null : _buildFallbackSheet(),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF1A1F35), Color(0xFF0B0D16)],
          ),
        ),
        child: Stack(
          children: [
            // Soft brand glow behind the avatar.
            Positioned(
              top: -60,
              left: -40,
              right: -40,
              height: 360,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    colors: [accent.withValues(alpha: 0.22), Colors.transparent],
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Column(
                children: [
                  const SizedBox(height: 14),
                  _topLabel(),
                  const Spacer(flex: 2),
                  _buildAvatar(),
                  const SizedBox(height: 26),
                  Text(
                    _displayName,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 25,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                    ),
                  ),
                  if (_subtitle != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      _subtitle!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.55),
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  _statusPill(),
                  if (_callStatus == CallStatus.accepted) ...[
                    const SizedBox(height: 14),
                    Text(
                      _formattedDuration,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 34,
                        fontWeight: FontWeight.w300,
                        letterSpacing: 1.5,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  _buildConnectionStages(),
                  const Spacer(flex: 3),
                  _buildControls(),
                  const SizedBox(height: 24),
                  _buildOrderCard(),
                  const SizedBox(height: 18),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _topLabel() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.phone_in_talk_rounded, size: 15, color: _accent),
        const SizedBox(width: 6),
        Text(
          'HotBite Call',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.55),
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.4,
          ),
        ),
      ],
    );
  }

  Widget _statusPill() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: _buildStatusText(),
    );
  }

  Widget _buildAvatar() {
    final accent = _accent;
    final ringing = _callStatus == CallStatus.ringing;
    final connected = _callStatus == CallStatus.accepted;
    final borderColor = connected
        ? const Color(0xFF22C55E)
        : (ringing ? accent : const Color(0xFF6B7280));

    const radius = 28.0;
    final core = Container(
      width: 124,
      height: 124,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withValues(alpha: 0.85),
            accent.withValues(alpha: 0.45),
          ],
        ),
        border: Border.all(color: borderColor, width: 3),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: connected || ringing ? 0.45 : 0.25),
            blurRadius: 28,
            spreadRadius: 2,
          ),
        ],
      ),
      alignment: Alignment.center,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius - 3),
        child: Image.asset(
          'assets/images/app_icon.png',
          width: 118,
          height: 118,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _callerIcon != null
              ? Icon(_callerIcon, color: Colors.white, size: 52)
              : Text(
                  _initials,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 42,
                    fontWeight: FontWeight.w800,
                  ),
                ),
        ),
      ),
    );

    if (!ringing) return core;

    // Animated pulse rings while ringing.
    return AnimatedBuilder(
      animation: _pulseAnim,
      builder: (_, __) {
        final t = (_pulseAnim.value - 1.0) / 0.35; // 0..1
        return SizedBox(
          width: 180,
          height: 180,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Transform.scale(
                scale: _pulseAnim.value,
                child: Container(
                  width: 150,
                  height: 150,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(34),
                    border: Border.all(
                      color: accent.withValues(alpha: 0.35 * (1 - t)),
                      width: 2,
                    ),
                  ),
                ),
              ),
              Transform.scale(
                scale: 1 + (_pulseAnim.value - 1) * 0.6,
                child: Container(
                  width: 132,
                  height: 132,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(
                      color: accent.withValues(alpha: 0.5 * (1 - t)),
                      width: 2,
                    ),
                  ),
                ),
              ),
              core,
            ],
          ),
        );
      },
    );
  }

  Widget _buildConnectionStages() {
    // Show nothing while ringing (status text already covers it)
    if (_callStatus == CallStatus.ringing &&
        !_channelReady &&
        _stageError == null) {
      return const SizedBox.shrink();
    }

    // Determine overall connection state. Being in the Agora channel is
    // authoritative — the flags can lag, and a transient onConnectionFailed
    // must never surface once we're actually joined or the call is answered.
    final bool isConnected = _agora.isInChannel ||
        (_channelReady && _audioReady) ||
        _callStatus == CallStatus.accepted;
    final bool hasFailed = _stageError != null;

    // Connected wins over a stale transient error — never show "Connection
    // failed" once we're actually in the channel with audio.
    if (isConnected) return const SizedBox.shrink();

    if (!hasFailed) {
      // Still connecting — show a subtle spinner
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Color(0xFF6B7280),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            'Connecting...',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 13,
            ),
          ),
        ],
      );
    }

    if (hasFailed) {
      // Show the actual stage that failed under the headline — a bare
      // "Connection failed" made field reports impossible to diagnose.
      final reason = _stageError!;
      final detail = reason == 'Microphone permission denied'
          ? 'Microphone access is off. Turn it on in Settings › HotBite › Microphone.'
          : reason;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Connection failed',
            style: TextStyle(color: Color(0xFFEF4444), fontSize: 13),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          Text(
            detail,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 12,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      );
    }

    // Connected — nothing extra needed (status text shows "Connected")
    return const SizedBox.shrink();
  }

  Widget _buildStatusText() {
    switch (_callStatus) {
      case CallStatus.ringing:
        return widget.isCaller
            ? Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppTheme.primaryColor,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Ringing...',
                    style: TextStyle(
                      color: AppTheme.primaryColor,
                      fontSize: 15,
                    ),
                  ),
                ],
              )
            : const Text(
                'is calling…',
                style: TextStyle(color: Color(0xFF22C55E), fontSize: 15),
              );
      case CallStatus.accepted:
        return const Text(
          'Connected',
          style: TextStyle(color: Color(0xFF22C55E), fontSize: 15),
        );
      case CallStatus.ended:
        return Text(
          'Call ended',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 15,
          ),
        );
      case CallStatus.declined:
        return const Text(
          'Call declined',
          style: TextStyle(color: Color(0xFFEF4444), fontSize: 15),
        );
      case CallStatus.missed:
        return const Text(
          'Missed call',
          style: TextStyle(color: Color(0xFFEF4444), fontSize: 15),
        );
      case CallStatus.failed:
        return const Text(
          'Call failed',
          style: TextStyle(color: Color(0xFFEF4444), fontSize: 15),
        );
    }
  }

  // ── Bottom order card (real order + restaurant data) ───────────────────────
  Widget _buildOrderCard() {
    final orderId = widget.call.orderId;
    if (orderId == null || orderId.isEmpty) return const SizedBox.shrink();

    final orderAsync = ref.watch(orderByIdProvider(orderId));
    return orderAsync.maybeWhen(
      data: (order) {
        if (order == null) return const SizedBox.shrink();
        final restaurantAsync = ref.watch(
          restaurantByIdProvider(order.restaurantId),
        );
        final restaurant = restaurantAsync.asData?.value;
        return _orderCardShell(order, restaurant);
      },
      orElse: () => const SizedBox.shrink(),
    );
  }

  Widget _orderCardShell(Order order, Restaurant? restaurant) {
    final itemName = _orderItemsLabel(order);
    final restaurantName = restaurant?.name ?? 'your restaurant';
    final imageUrl = restaurant?.imageUrl;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Row(
          children: [
            // Thumbnail
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                width: 58,
                height: 58,
                child: (imageUrl != null && imageUrl.isNotEmpty)
                    ? Image.network(
                        imageUrl,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => _thumbFallback(),
                      )
                    : _thumbFallback(),
              ),
            ),
            const SizedBox(width: 12),
            // Order text
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Your Order',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.5),
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    itemName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'from $restaurantName',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.55),
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            // Status + ETA
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                _statusChip(order.status),
                if (_etaLabel(order) != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    _etaLabel(order)!,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.55),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _thumbFallback() {
    return Container(
      color: Colors.white.withValues(alpha: 0.08),
      alignment: Alignment.center,
      child: Icon(
        Icons.restaurant_rounded,
        color: Colors.white.withValues(alpha: 0.6),
        size: 26,
      ),
    );
  }

  String _orderItemsLabel(Order order) {
    if (order.items.isEmpty) {
      return 'Order #${order.id.substring(0, 8).toUpperCase()}';
    }
    final first = order.items.first;
    final name = first.quantity > 1
        ? '${first.quantity}× ${first.itemName}'
        : first.itemName;
    final extra = order.items.length - 1;
    return extra > 0 ? '$name  +$extra more' : name;
  }

  Widget _statusChip(String status) {
    final label = _statusLabel(status);
    final color = _statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_statusIcon(status), size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  String _statusLabel(String status) {
    switch (status) {
      case 'pending':
        return 'Pending';
      case 'confirmed':
        return 'Confirmed';
      case 'preparing':
        return 'Preparing';
      case 'ready':
        return 'Ready';
      case 'out_for_delivery':
        return 'Out for Delivery';
      case 'delivered':
        return 'Delivered';
      case 'cancelled':
        return 'Cancelled';
      default:
        return status.isEmpty
            ? 'Order'
            : status[0].toUpperCase() + status.substring(1);
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'out_for_delivery':
      case 'delivered':
        return const Color(0xFF22C55E);
      case 'preparing':
      case 'ready':
      case 'confirmed':
        return const Color(0xFFF59E0B);
      case 'cancelled':
        return const Color(0xFFEF4444);
      default:
        return const Color(0xFF9CA3AF);
    }
  }

  IconData _statusIcon(String status) {
    switch (status) {
      case 'out_for_delivery':
        return Icons.delivery_dining_rounded;
      case 'delivered':
        return Icons.check_circle_rounded;
      case 'preparing':
      case 'ready':
        return Icons.soup_kitchen_rounded;
      case 'cancelled':
        return Icons.cancel_rounded;
      default:
        return Icons.receipt_long_rounded;
    }
  }

  /// "Arriving in N min" when we have a future ETA, else the order total.
  String? _etaLabel(Order order) {
    final eta = order.estimatedDeliveryAt;
    if (eta != null) {
      final mins = eta.difference(DateTime.now()).inMinutes;
      if (mins > 0) return 'Arriving in $mins min';
      if (mins > -5 && order.status == 'out_for_delivery') return 'Arriving soon';
    }
    return '${AppConstants.currencySymbol}${order.totalAmount.toStringAsFixed(2)}';
  }

  Widget _buildControls() {
    switch (_callStatus) {
      case CallStatus.ringing:
        if (!widget.isCaller) {
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _CallButton(
                icon: Icons.call_end_rounded,
                color: const Color(0xFFEF4444),
                label: 'Decline',
                onTap: _declineCall,
              ),
              _CallButton(
                icon: Icons.call_rounded,
                color: const Color(0xFF22C55E),
                label: 'Accept',
                onTap: _acceptCall,
              ),
            ],
          );
        }
        return _CallButton(
          icon: Icons.call_end_rounded,
          color: const Color(0xFFEF4444),
          label: 'Cancel',
          onTap: _endCall,
          large: true,
        );
      case CallStatus.accepted:
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _CallButton(
              icon: _isMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
              color: _isMuted
                  ? const Color(0xFFEF4444)
                  : const Color(0xFF2A2D3E),
              label: _isMuted ? 'Unmute' : 'Mute',
              onTap: () {
                setState(() => _isMuted = !_isMuted);
                _agora.setMuted(_isMuted);
              },
            ),
            _CallButton(
              icon: Icons.call_end_rounded,
              color: const Color(0xFFEF4444),
              label: 'End',
              onTap: _endCall,
              large: true,
            ),
            _CallButton(
              icon: _isSpeaker
                  ? Icons.volume_up_rounded
                  : Icons.volume_down_rounded,
              color: _isSpeaker
                  ? AppTheme.primaryColor
                  : const Color(0xFF2A2D3E),
              label: 'Speaker',
              onTap: () {
                setState(() => _isSpeaker = !_isSpeaker);
                _agora.setSpeaker(_isSpeaker);
                // Keep the iOS native route in sync with the toggle.
                if (Platform.isIOS) {
                  _callAudioChannel.invokeMethod(
                      'setSpeaker', {'speaker': _isSpeaker}).catchError((_) {});
                }
              },
            ),
          ],
        );
      default:
        return Text(
          'Call Ended',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 16,
          ),
        );
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Reusable widgets
// ─────────────────────────────────────────────────────────────────────────────

class _CallButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;
  final bool large;

  const _CallButton({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
    this.large = false,
  });

  @override
  Widget build(BuildContext context) {
    final size = large ? 74.0 : 62.0;
    // "Glassy" neutral buttons keep a subtle translucent look; coloured action
    // buttons (accept/decline/end) stay solid with a matching glow.
    final isNeutral = color == const Color(0xFF2A2D3E);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: isNeutral ? Colors.white.withValues(alpha: 0.08) : color,
            border: isNeutral
                ? Border.all(color: Colors.white.withValues(alpha: 0.14))
                : null,
            boxShadow: isNeutral
                ? null
                : [
                    BoxShadow(
                      color: color.withValues(alpha: 0.45),
                      blurRadius: 20,
                      spreadRadius: 1,
                    ),
                  ],
          ),
          child: Material(
            color: Colors.transparent,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Icon(icon, color: Colors.white, size: large ? 32 : 26),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.7),
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
