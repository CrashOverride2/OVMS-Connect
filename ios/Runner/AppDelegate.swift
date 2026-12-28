import Flutter
import Network
import NetworkExtension
import UIKit
import UserNotifications
import flutter_local_notifications
import FirebaseCore
import FirebaseMessaging

final class DeepLinkChannelCoordinator {
  static let shared = DeepLinkChannelCoordinator()

  private var deepLinkChannel: FlutterMethodChannel?
  private var pendingUrl: String?

  /// Whether Dart has asked for its launch link, which it does once its `onDeepLink` handler is in
  /// place. The channel exists earlier, but the engine silently drops what is sent before then.
  private var dartIsListening = false

  private init() {}

  func configure(with messenger: FlutterBinaryMessenger) {
    let badgeChannel = FlutterMethodChannel(
      name: "com.crashoverride.ovms/badge",
      binaryMessenger: messenger
    )
    badgeChannel.setMethodCallHandler { call, result in
      guard call.method == "clearBadge" else {
        result(FlutterMethodNotImplemented)
        return
      }
      if #available(iOS 17.0, *) {
        UNUserNotificationCenter.current().setBadgeCount(0) { _ in
          result(nil)
        }
      } else {
        UIApplication.shared.applicationIconBadgeNumber = 0
        result(nil)
      }
    }

    let deepLinkChannel = FlutterMethodChannel(
      name: "com.crashoverride.ovms/deeplink",
      binaryMessenger: messenger
    )
    deepLinkChannel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "getInitialUri" else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.dartIsListening = true
      result(self?.pendingUrl)
      self?.pendingUrl = nil
    }

    self.deepLinkChannel = deepLinkChannel
  }

  @discardableResult
  func handle(url: URL) -> Bool {
    guard url.scheme == "ovms" else {
      return false
    }

    let urlString = url.absoluteString
    if let deepLinkChannel, dartIsListening {
      deepLinkChannel.invokeMethod("onDeepLink", arguments: urlString)
    } else {
      pendingUrl = urlString
    }
    return true
  }
}

// MARK: - Network Monitor Coordinator

final class NetworkCoordinator: NSObject, FlutterStreamHandler {
  static let shared = NetworkCoordinator()

  private var pathMonitor: NWPathMonitor?
  private var eventSink: FlutterEventSink?
  private let monitorQueue = DispatchQueue(label: "com.CrashOverride.OVMS.network", qos: .background)

  private override init() {}

  func configure(with messenger: FlutterBinaryMessenger) {
    let methodChannel = FlutterMethodChannel(
      name: "ovms_connect/network",
      binaryMessenger: messenger
    )
    methodChannel.setMethodCallHandler { call, result in
      guard call.method == "hasValidatedInternet" else {
        result(FlutterMethodNotImplemented)
        return
      }
      // The path handler and the fallback share this serial queue, so `answered` needs no lock
      // and exactly one of them replies.
      let queue = DispatchQueue(label: "com.CrashOverride.OVMS.network.check")
      let monitor = NWPathMonitor()
      var answered = false
      monitor.pathUpdateHandler = { path in
        guard !answered else { return }
        answered = true
        monitor.cancel()
        DispatchQueue.main.async { result(path.status == .satisfied) }
      }
      monitor.start(queue: queue)
      // Fallback: assume connectivity if the monitor has not responded.
      queue.asyncAfter(deadline: .now() + 2) {
        guard !answered else { return }
        answered = true
        monitor.cancel()
        DispatchQueue.main.async { result(true) }
      }
    }

    let eventChannel = FlutterEventChannel(
      name: "ovms_connect/network_events",
      binaryMessenger: messenger
    )
    eventChannel.setStreamHandler(self)
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    self.eventSink = events

    pathMonitor = NWPathMonitor()
    pathMonitor?.pathUpdateHandler = { [weak self] path in
      guard let self = self else { return }
      // Plain reachability, advisory only: the MQTT layer relies on its keepalive to detect dead
      // connections, so no teardown is forced on interface handoffs.
      let isConnected = path.status == .satisfied
      DispatchQueue.main.async {
        self.eventSink?(isConnected)
      }
    }
    pathMonitor?.start(queue: monitorQueue)

    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    pathMonitor?.cancel()
    pathMonitor = nil
    eventSink = nil
    return nil
  }
}

// MARK: - WiFi Direct-Connect Coordinator

/// Joins the OVMS module's WiFi AP via NEHotspotConfiguration. Requires the Hotspot Configuration
/// entitlement (com.apple.developer.networking.HotspotConfiguration).
final class WifiCoordinator {
  static let shared = WifiCoordinator()

  private var configuredSsid: String?

  private init() {}

  func configure(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "ovms_connect/wifi",
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "connectToWifi":
        guard
          let args = call.arguments as? [String: Any],
          let ssid = args["ssid"] as? String, !ssid.isEmpty
        else {
          result(FlutterError(code: "INVALID_ARGUMENTS", message: "ssid is required", details: nil))
          return
        }
        let password = args["password"] as? String ?? ""
        let config = password.isEmpty
          ? NEHotspotConfiguration(ssid: ssid)
          : NEHotspotConfiguration(ssid: ssid, passphrase: password, isWEP: false)
        // Temporary association: iOS drops it once the app is done with the network.
        config.joinOnce = true

        NEHotspotConfigurationManager.shared.apply(config) { error in
          DispatchQueue.main.async {
            if let nsError = error as NSError? {
              if nsError.domain == NEHotspotConfigurationErrorDomain,
                 nsError.code == NEHotspotConfigurationError.alreadyAssociated.rawValue {
                self?.configuredSsid = ssid
                result(true)
              } else {
                let detail = WifiCoordinator.joinFailureDetail(nsError)
                NSLog("🔴 WifiCoordinator: join \(ssid) failed: \(detail)")
                // A FlutterError, not `false`: Dart shows its message as the reason under
                // "auto-join failed".
                result(FlutterError(code: "JOIN_FAILED", message: detail, details: nil))
              }
            } else {
              self?.configuredSsid = ssid
              self?.confirmAssociation(with: ssid, result: result)
            }
          }
        }
      case "disconnectWifi":
        if let ssid = self?.configuredSsid {
          NEHotspotConfigurationManager.shared.removeConfiguration(forSSID: ssid)
          self?.configuredSsid = nil
        }
        result(true)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  /// `apply` reports success once the *configuration* is installed; the association may still be
  /// running, and iOS reports no error for an AP that never comes up. Waits until the AP is the
  /// current network, or the caller would probe 192.168.4.1 over cellular.
  private func confirmAssociation(
    with ssid: String,
    deadline: Date = Date().addingTimeInterval(8),
    result: @escaping FlutterResult
  ) {
    guard #available(iOS 14.0, *) else {
      result(true)
      return
    }
    NEHotspotNetwork.fetchCurrent { network in
      DispatchQueue.main.async {
        // nil: the app may not read the current network. Trust `apply` rather than fail a join
        // that probably worked.
        guard let network = network else {
          result(true)
          return
        }
        if network.ssid == ssid {
          result(true)
          return
        }
        guard Date() < deadline else {
          NSLog("🔴 WifiCoordinator: still on \"\(network.ssid)\" instead of \"\(ssid)\"")
          result(FlutterError(
            code: "NOT_ASSOCIATED",
            message: "Still connected to \"\(network.ssid)\"",
            details: nil
          ))
          return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
          self.confirmAssociation(with: ssid, deadline: deadline, result: result)
        }
      }
    }
  }

  /// NEHotspotConfigurationError's localizedDescription is the same generic sentence for most codes,
  /// so name the cases the user can act on.
  private static func joinFailureDetail(_ error: NSError) -> String {
    guard error.domain == NEHotspotConfigurationErrorDomain,
          let code = NEHotspotConfigurationError(rawValue: error.code)
    else {
      return error.localizedDescription
    }
    switch code {
    case .userDenied: return "Join declined"
    case .invalidWPAPassphrase, .invalidWEPPassphrase:
      return "Invalid WiFi password (8–63 characters)"
    case .invalidSSID, .invalidSSIDPrefix: return "Invalid SSID"
    case .applicationIsNotInForeground:
      return "The app must be in the foreground to join a network"
    case .systemConfiguration:
      return "Blocked by system configuration (MDM profile)"
    case .pending: return "A previous join is still pending"
    default: return "\(error.localizedDescription) (code \(error.code))"
    }
  }
}

// MARK: - AppDelegate

/// Process exit for the Dart side (`AppRestart`): `restart` after a restored configuration, `quit`
/// after the factory reset. iOS has no sanctioned relaunch, so both just quit.
///
/// Never a bare `exit()`: `UserDefaults` hands writes to cfprefsd asynchronously.
/// `CFPreferencesAppSynchronize` blocks until they are through, for the app and for the app group
/// (the widgets' data). Keychain writes are synchronous.
final class LifecycleCoordinator {
  static let shared = LifecycleCoordinator()

  private static let appGroupId = "group.CrashOverride.OVMS"

  private init() {}

  func configure(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "com.crashoverride.ovms/lifecycle",
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "restart", "quit":
        CFPreferencesAppSynchronize(kCFPreferencesCurrentApplication)
        CFPreferencesAppSynchronize(LifecycleCoordinator.appGroupId as CFString)
        NSLog("🔵 LifecycleCoordinator: preferences flushed, ending the process (\(call.method))")
        result(nil)
        exit(0)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

/// Removes entries from the widgets' App Group defaults.
///
/// home_widget's `saveWidgetData` must not be used for that: a Dart `null` arrives as `NSNull`,
/// passes its `!= nil` check and makes `UserDefaults.setValue` throw `NSInvalidArgumentException`,
/// an NSException Dart cannot catch, which ends the process.
final class WidgetDefaultsCoordinator {
  static let shared = WidgetDefaultsCoordinator()

  private static let appGroupId = "group.CrashOverride.OVMS"

  private init() {}

  func configure(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "ovms_connect/widget_defaults",
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "remove":
        guard let args = call.arguments as? [String: Any],
              let keys = args["keys"] as? [String] else {
          result(FlutterError(code: "invalid_arguments",
                              message: "remove expects {keys: [String]}",
                              details: nil))
          return
        }
        guard let defaults = UserDefaults(suiteName: WidgetDefaultsCoordinator.appGroupId) else {
          result(FlutterError(code: "no_app_group",
                              message: "App Group defaults unavailable",
                              details: nil))
          return
        }
        for key in keys {
          defaults.removeObject(forKey: key)
        }
        result(true)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

/// The widgets' data store, written by `WidgetStorage` in `widget_storage.dart`, one call per batch.
///
/// Removals first, then the values in the order given (two lists, as a map arrives unordered): the
/// timestamp comes last, so the extension never sees it vouch for a value not yet there. Values
/// are typed (NSNumber/NSString), as `saveWidgetData` stored them.
final class WidgetStorageCoordinator {
  static let shared = WidgetStorageCoordinator()

  private static let appGroupId = "group.CrashOverride.OVMS"

  private init() {}

  func configure(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "ovms_connect/widget_storage",
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { call, result in
      guard let defaults = UserDefaults(suiteName: WidgetStorageCoordinator.appGroupId) else {
        result(FlutterError(code: "no_app_group",
                            message: "App Group defaults unavailable",
                            details: nil))
        return
      }
      switch call.method {
      case "apply":
        guard let args = call.arguments as? [String: Any],
              let remove = args["remove"] as? [String],
              let keys = args["keys"] as? [String],
              let values = args["values"] as? [Any],
              keys.count == values.count else {
          result(FlutterError(code: "invalid_arguments",
                              message: "apply expects {remove, keys, values} of equal length",
                              details: nil))
          return
        }
        for key in remove {
          defaults.removeObject(forKey: key)
        }
        for (key, value) in zip(keys, values) {
          // Never NSNull into UserDefaults (see WidgetDefaultsCoordinator).
          if value is NSNull {
            defaults.removeObject(forKey: key)
          } else {
            defaults.set(value, forKey: key)
          }
        }
        result(nil)
      case "read":
        guard let args = call.arguments as? [String: Any],
              let key = args["key"] as? String else {
          result(FlutterError(code: "invalid_arguments",
                              message: "read expects {key: String}",
                              details: nil))
          return
        }
        // Not `string(forKey:)`, which renders a number as text.
        result(defaults.object(forKey: key) as? String)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

/// The App Group half of the notification inbox. `NotificationServiceExtension` files every push
/// as one JSON string under `pending_notification_<uuid>`.
///
/// Dart (`NotificationInbox`) reads them with `readPending`, saves the history and only then passes
/// exactly the keys it read to `removePending`, so an entry written meanwhile survives. The factory
/// reset clears them the same way.
///
/// `pendingAvailable` tells Dart to import at once: firebase_messaging forwards only FCM messages,
/// so a foreground push straight from APNs (no `gcm.message_id`) never reaches `onMessage`.
final class NotificationInboxCoordinator {
  static let shared = NotificationInboxCoordinator()

  private static let appGroupId = "group.CrashOverride.OVMS"
  private static let keyPrefix = "pending_notification_"

  private var channel: FlutterMethodChannel?

  private init() {}

  /// Tells Dart that the extension filed an entry nobody else will report. Without an engine there is
  /// no channel; the import at start-up picks the entry up.
  func announcePending() {
    channel?.invokeMethod("pendingAvailable", arguments: nil)
  }

  func configure(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(
      name: "com.crashoverride.ovms/notification_inbox",
      binaryMessenger: messenger
    )
    self.channel = channel
    channel.setMethodCallHandler { call, result in
      guard let defaults = UserDefaults(suiteName: NotificationInboxCoordinator.appGroupId) else {
        result(FlutterError(code: "no_app_group",
                            message: "App Group defaults unavailable",
                            details: nil))
        return
      }
      switch call.method {
      case "readPending":
        // The extension, another process, writes these keys: do not read a cached view.
        defaults.synchronize()
        var pending: [String: String] = [:]
        for (key, value) in defaults.dictionaryRepresentation()
        where key.hasPrefix(NotificationInboxCoordinator.keyPrefix) {
          // A non-string value is reported as an empty entry, so the caller removes it.
          pending[key] = value as? String ?? ""
        }
        result(pending)
      case "removePending":
        guard let args = call.arguments as? [String: Any],
              let keys = args["keys"] as? [String] else {
          result(FlutterError(code: "invalid_arguments",
                              message: "removePending expects {keys: [String]}",
                              details: nil))
          return
        }
        for key in keys where key.hasPrefix(NotificationInboxCoordinator.keyPrefix) {
          defaults.removeObject(forKey: key)
        }
        defaults.synchronize()
        result(true)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }
}

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {

  private var applicationRegistrar: FlutterApplicationRegistrar?

  /// The implicit engine's messenger, or nil while there is none: an App Intent can launch the
  /// process in the background, where no scene connects and the engine is never created. The intent
  /// then waits briefly and answers "open the app".
  var flutterBinaryMessenger: FlutterBinaryMessenger? {
    applicationRegistrar?.messenger()
  }

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    NSLog("🔵 AppDelegate: didFinishLaunchingWithOptions called")

    FirebaseApp.configure()
    NSLog("🟢 AppDelegate: Firebase configured")

    FlutterLocalNotificationsPlugin.setPluginRegistrantCallback { (registry) in
      GeneratedPluginRegistrant.register(with: registry)
    }
    if #available(iOS 10.0, *) {
      UNUserNotificationCenter.current().delegate = self
    }

    Messaging.messaging().delegate = self
    NSLog("🟢 AppDelegate: FCM Messaging delegate set")

    application.registerForRemoteNotifications()

    if let url = launchOptions?[.url] as? URL {
      _ = DeepLinkChannelCoordinator.shared.handle(url: url)
    }

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    NSLog("🔵 AppDelegate: Implicit Flutter engine initialized")
    applicationRegistrar = engineBridge.applicationRegistrar
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    DeepLinkChannelCoordinator.shared.configure(with: engineBridge.applicationRegistrar.messenger())
    NetworkCoordinator.shared.configure(with: engineBridge.applicationRegistrar.messenger())
    WifiCoordinator.shared.configure(with: engineBridge.applicationRegistrar.messenger())
    LifecycleCoordinator.shared.configure(with: engineBridge.applicationRegistrar.messenger())
    WidgetDefaultsCoordinator.shared.configure(with: engineBridge.applicationRegistrar.messenger())
    WidgetStorageCoordinator.shared.configure(with: engineBridge.applicationRegistrar.messenger())
    NotificationInboxCoordinator.shared.configure(with: engineBridge.applicationRegistrar.messenger())
    NSLog("🟢 AppDelegate: Flutter channels configured")
  }

  // MARK: - URL Handling for Deep Links
  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey : Any] = [:]
  ) -> Bool {
    // Never the URL itself: a command link carries the PIN, the shortcut signature and a raw shell
    // command, and the system log ends up in sysdiagnose archives. Only target and parameter names.
    var shown = URLComponents(url: url, resolvingAgainstBaseURL: false)
    let keys = shown?.queryItems?.map { $0.name } ?? []
    shown?.query = nil
    NSLog("🔵 AppDelegate: URL opened: \(shown?.string ?? url.scheme ?? "?") params: \(keys)")

    if DeepLinkChannelCoordinator.shared.handle(url: url) {
      NSLog("🟢 AppDelegate: Deep link handled")
      return true
    }

    return super.application(app, open: url, options: options)
  }

  // MARK: - APNS Token Registration
  override func application(
    _ application: UIApplication,
    didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
  ) {
    NSLog("🟢 AppDelegate: APNS token received")

    Messaging.messaging().apnsToken = deviceToken
  }

  override func application(
    _ application: UIApplication,
    didFailToRegisterForRemoteNotificationsWithError error: Error
  ) {
    NSLog("🔴 AppDelegate: Failed to register for remote notifications: \(error)")
  }

  // MARK: - Foreground presentation
  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    // A push without FCM's id came straight from APNs and never reaches `onMessage`; only the
    // extension's inbox entry knows it. Leave FCM pushes alone: `onMessage` records those, and an
    // import racing it would take the entry first and suppress its snack bar.
    let userInfo = notification.request.content.userInfo
    if notification.request.trigger is UNPushNotificationTrigger,
       userInfo["gcm.message_id"] == nil {
      NotificationInboxCoordinator.shared.announcePending()
    }
    super.userNotificationCenter(center, willPresent: notification,
                                 withCompletionHandler: completionHandler)
  }

  // MARK: - Silent Push Notification Handler
  override func application(
    _ application: UIApplication,
    didReceiveRemoteNotification userInfo: [AnyHashable: Any],
    fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
  ) {
    NSLog("🔵 AppDelegate: didReceiveRemoteNotification, app state \(application.applicationState.rawValue)")

    // FCM messages must go on to firebase_messaging, which runs the Dart background handler
    // (`content-available`) or `onMessage` (silent, foreground) and calls the completion handler.
    // `super` reaches the plugins through `FlutterAppDelegate`'s forwarding
    // (`forwardingTargetForSelector`). No plugin answers a push straight from APNs, so the handler
    // is called here.
    if userInfo["gcm.message_id"] != nil {
      super.application(application, didReceiveRemoteNotification: userInfo,
                        fetchCompletionHandler: completionHandler)
    } else {
      completionHandler(.noData)
    }
  }

}

// MARK: - MessagingDelegate
extension AppDelegate: MessagingDelegate {
  func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
    // Never the token itself: it addresses pushes to this device, and NSLog reaches the system log
    // and sysdiagnose archives in a release build.
    NSLog("🟢 AppDelegate: FCM registration token \(fcmToken == nil ? "cleared" : "received")")

    let dataDict: [String: String] = ["token": fcmToken ?? ""]
    NotificationCenter.default.post(
      name: Notification.Name("FCMToken"),
      object: nil,
      userInfo: dataDict
    )
  }
}
