import Firebase
import Flutter
import UIKit
import PushKit
import AVFoundation
import flutter_callkit_incoming

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, PKPushRegistryDelegate {
  // Must be retained for the app's lifetime: a PKPushRegistry held only in a
  // local variable is deallocated when didFinishLaunching returns, after which
  // iOS delivers no VoIP token updates and no incoming VoIP pushes at all.
  private var voipRegistry: PKPushRegistry?

  // Headless engine that hosts only the CallKit plugin when a VoIP push wakes
  // the app with no UI scene (see ensureCallkitPlugin).
  private var voipEngine: FlutterEngine?

  // Same UserDefaults key flutter_callkit_incoming reads in getDevicePushTokenVoIP.
  private static let voipTokenDefaultsKey = "DevicePushTokenVoIP"

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    FirebaseApp.configure()

    // ── Register for PushKit VoIP pushes ────────────────────────────────────
    // This is what lets iOS wake the app and ring (via CallKit) on an incoming
    // call even when the app is backgrounded or the phone is locked.
    let registry = PKPushRegistry(queue: DispatchQueue.main)
    registry.delegate = self
    registry.desiredPushTypes = [PKPushType.voIP]
    voipRegistry = registry

    // ── Expose the scene's window as the app delegate's window ──────────────
    // With the UIScene lifecycle the window belongs to the scene, so
    // `delegate.window` stays nil. flutter_stripe (stripe_ios 11.x) presents
    // every sheet from `UIApplication.shared.delegate?.window??.rootViewController
    // ?? UIViewController()` — with a nil window it presents from a detached
    // controller: the Payment Sheet "shows" off-screen and presentPaymentSheet
    // never returns, so Pay Now spins forever. Point `window` at the Flutter
    // window whenever it becomes key.
    NotificationCenter.default.addObserver(
      forName: UIWindow.didBecomeKeyNotification, object: nil, queue: .main
    ) { [weak self] note in
      guard let win = note.object as? UIWindow,
            win.rootViewController is FlutterViewController else { return }
      self?.window = win
    }

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  // The CallKit plugin instance is normally created when plugins register on
  // the implicit engine — which only exists once a UI scene connects. A VoIP
  // push that launches a killed app in the background has no scene, so the
  // plugin would be nil and the call never reported to CallKit; iOS then
  // terminates the app and, after repeated misses, stops delivering VoIP pushes.
  // Spin up a minimal headless engine hosting just that plugin. When the UI
  // engine registers later, the plugin's sharePluginWithRegister reuses this
  // same shared instance and attaches the UI engine's channels to it.
  private func ensureCallkitPlugin() {
    guard SwiftFlutterCallkitIncomingPlugin.sharedInstance == nil else { return }
    let engine = FlutterEngine(name: "hotbite_voip", project: nil, allowHeadlessExecution: true)
    engine.run(withEntrypoint: "voipBackgroundMain")
    if let registrar = engine.registrar(forPlugin: "FlutterCallkitIncomingVoIP") {
      SwiftFlutterCallkitIncomingPlugin.register(with: registrar)
    }
    voipEngine = engine
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    // ── Call audio session channel ──────────────────────────────────────────
    // iOS will stay SILENT on an Agora voice call unless the shared
    // AVAudioSession is put into .playAndRecord and activated. Agora's own
    // management is not reliable here (especially alongside the voip background
    // mode / CallKit), so Dart explicitly activates the session when a call
    // connects and deactivates it when the call ends.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "HotBiteCallAudio") {
      let channel = FlutterMethodChannel(
        name: "hotbite/call_audio", binaryMessenger: registrar.messenger())
      channel.setMethodCallHandler { [weak self] call, result in
        switch call.method {
        case "activate":
          let speaker = (call.arguments as? [String: Any])?["speaker"] as? Bool ?? true
          self?.configureCallAudio(active: true, speaker: speaker)
          result(true)
        case "setSpeaker":
          let speaker = (call.arguments as? [String: Any])?["speaker"] as? Bool ?? true
          self?.setSpeakerRoute(speaker)
          result(true)
        case "deactivate":
          self?.configureCallAudio(active: false, speaker: false)
          result(true)
        case "isSimulator":
          // Lets Dart skip mic capture on the Simulator, which borrows the host
          // Mac's microphone — on a Mac with none, Agora crashes on call connect.
          #if targetEnvironment(simulator)
          result(true)
          #else
          result(false)
          #endif
        case "requestMicPermission":
          // Ask iOS directly instead of via permission_handler: that plugin only
          // compiles microphone support in when a build-time flag is set
          // (Podfile macro under CocoaPods; Info.plist discovery under SwiftPM,
          // which fails for Xcode.app archives). Without it, calls failed with
          // "Microphone permission denied" and iOS never showed the prompt.
          // Returns the current answer immediately if already decided.
          let reply: (Bool) -> Void = { granted in
            DispatchQueue.main.async { result(granted) }
          }
          if #available(iOS 17.0, *) {
            AVAudioApplication.requestRecordPermission(completionHandler: reply)
          } else {
            AVAudioSession.sharedInstance().requestRecordPermission(reply)
          }
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }
  }

  // Put the shared audio session into a VoIP-ready state (or tear it down).
  private func configureCallAudio(active: Bool, speaker: Bool) {
    let session = AVAudioSession.sharedInstance()
    do {
      if active {
        try session.setCategory(
          .playAndRecord,
          mode: .voiceChat,
          options: [.allowBluetooth, .allowBluetoothA2DP, .defaultToSpeaker])
        try session.setActive(true, options: [])
        setSpeakerRoute(speaker)
      } else {
        try session.setActive(false, options: [.notifyOthersOnDeactivation])
      }
    } catch {
      NSLog("HotBiteCallAudio: session error \(error)")
    }
  }

  private func setSpeakerRoute(_ speaker: Bool) {
    let session = AVAudioSession.sharedInstance()
    do {
      try session.overrideOutputAudioPort(speaker ? .speaker : .none)
    } catch {
      NSLog("HotBiteCallAudio: route error \(error)")
    }
  }

  // ── PushKit: VoIP token updated ───────────────────────────────────────────
  // flutter_callkit_incoming stores the token and surfaces it to Dart via its
  // onEvent stream (Event.actionDidUpdateDevicePushTokenVoip), so the Dart side
  // can save it to the DB (users.voip_token). The backend sends the VoIP push
  // to THIS token (not the FCM token).
  func pushRegistry(_ registry: PKPushRegistry,
                    didUpdate pushCredentials: PKPushCredentials,
                    for type: PKPushType) {
    let deviceToken = pushCredentials.token.map { String(format: "%02x", $0) }.joined()
    // Persist directly too: this can fire before plugins have registered, in
    // which case the plugin call below is a no-op and the token would be lost.
    // Dart reads it back via FlutterCallkitIncoming.getDevicePushTokenVoIP().
    UserDefaults.standard.set(deviceToken, forKey: AppDelegate.voipTokenDefaultsKey)
    SwiftFlutterCallkitIncomingPlugin.sharedInstance?.setDevicePushTokenVoIP(deviceToken)
  }

  func pushRegistry(_ registry: PKPushRegistry,
                    didInvalidatePushTokenFor type: PKPushType) {
    UserDefaults.standard.set("", forKey: AppDelegate.voipTokenDefaultsKey)
    SwiftFlutterCallkitIncomingPlugin.sharedInstance?.setDevicePushTokenVoIP("")
  }

  // ── PushKit: incoming VoIP push → show the CallKit ring ───────────────────
  // iOS REQUIRES that a received VoIP push reports an incoming call to CallKit
  // (almost immediately) or it will terminate the app. The payload keys below
  // are what the backend's send-call-voip function must put in the VoIP push.
  func pushRegistry(_ registry: PKPushRegistry,
                    didReceiveIncomingPushWith payload: PKPushPayload,
                    for type: PKPushType,
                    completion: @escaping () -> Void) {
    let p = payload.dictionaryPayload
    let id          = (p["call_id"] as? String) ?? UUID().uuidString
    let nameCaller  = (p["caller_name"] as? String) ?? "HotBite"
    let handle      = (p["handle"] as? String) ?? "HotBite"
    let channelName = (p["channel_name"] as? String) ?? ""
    let callerId    = (p["caller_id"] as? String) ?? ""
    let orderId     = (p["order_id"] as? String) ?? ""

    let data = flutter_callkit_incoming.Data(
      id: id,
      nameCaller: nameCaller,
      handle: handle,
      type: 0 // 0 = audio call
    )
    data.extra = [
      "channel_name": channelName,
      "caller_id": callerId,
      "order_id": orderId,
      "call_id": id,
    ]

    // ── Cancel push: the caller hung up before the recipient answered ─────────
    // A silent (content-available) FCM cancel is unreliable when the app is
    // terminated — iOS throttles/drops it, so CallKit rings to its ~60s timeout.
    // The backend now sends the cancel as a VoIP push too (type=call_cancelled).
    // iOS still REQUIRES that we report a call to CallKit for every received VoIP
    // push, so we report it and end it immediately: the ring stops at once
    // instead of hanging. (A new ring push and this cancel share the same call_id,
    // so endCall targets exactly the ringing call.)
    // Both the ring and the cancel must report to CallKit, so make sure the
    // plugin exists first — a cancel is most useful precisely when the app was
    // killed, which is when the plugin would otherwise be nil (no UI scene).
    ensureCallkitPlugin()
    guard let plugin = SwiftFlutterCallkitIncomingPlugin.sharedInstance else {
      NSLog("HotBiteVoIP: CallKit plugin unavailable; call \(id) not reported")
      completion()
      return
    }

    let isCancel = (p["type"] as? String) == "call_cancelled"
      || (p["cancel"] as? String) == "true"
    if isCancel {
      // Report, then end once CallKit has registered it (reporting is async).
      plugin.showCallkitIncoming(data, fromPushKit: true) {
        plugin.endCall(data)
        completion()
      }
      return
    }

    // fromPushKit: true tells the plugin this came from a VoIP push so it reports
    // to CallKit right away (satisfying iOS's requirement). Only signal PushKit
    // completion once CallKit has been told about the call.
    plugin.showCallkitIncoming(data, fromPushKit: true) {
      completion()
    }
  }
}
