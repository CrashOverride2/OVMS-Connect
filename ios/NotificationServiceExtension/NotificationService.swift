import Foundation
import UserNotifications
import os

/// Runs for every push the server marks `mutable-content: 1`, before iOS shows it, in any app
/// state. Dart never sees an alert displayed outside the foreground unless it is tapped, so this:
///
///  * **masks the SIM PIN**, which the `modem.wrongpincode` alert spells out ("Wrong pin code
///    (1234) entered!"), before any banner, lock screen or notification centre shows it;
///  * **files the push for the notification history** as `pending_notification_<uuid>` in the App
///    Group defaults (Android: `notification_inbox.dart`). The app reads the keys through
///    `com.crashoverride.ovms/notification_inbox` (`NotificationInboxCoordinator` in
///    AppDelegate.swift) and removes exactly those once the history is saved.
///
/// Limits: about 24 MB and 30 s, so no Flutter, Firebase or pods. Every path, errors and
/// `serviceExtensionTimeWillExpire` included, must call the content handler exactly once. Never
/// log a title or body.
final class NotificationService: UNNotificationServiceExtension {
  private static let appGroupId = "group.CrashOverride.OVMS"
  /// `prefsKeyPendingNotificationPrefix` on the Dart side.
  private static let inboxKeyPrefix = "pending_notification_"
  private static let log = Logger(subsystem: "com.CrashOverride.OVMS.NotificationServiceExtension",
                                  category: "inbox")

  private let lock = NSLock()
  private var contentHandler: ((UNNotificationContent) -> Void)?
  private var originalContent: UNNotificationContent?
  private var maskedContent: UNNotificationContent?

  override func didReceive(
    _ request: UNNotificationRequest,
    withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void
  ) {
    lock.lock()
    self.contentHandler = contentHandler
    self.originalContent = request.content
    // iOS may reuse this instance: a timeout must not deliver the previous push's content.
    self.maskedContent = nil
    lock.unlock()

    let masked = Self.masked(request.content)
    lock.lock()
    maskedContent = masked
    lock.unlock()

    Self.fileInInbox(masked, userInfo: request.content.userInfo)
    deliver(masked)
  }

  override func serviceExtensionTimeWillExpire() {
    lock.lock()
    let content = maskedContent ?? originalContent.map(Self.masked)
    lock.unlock()
    // Never the original: it may carry the PIN. The empty fallback only applies before
    // didReceive ran, when there is no handler either.
    deliver(content ?? UNNotificationContent())
  }

  /// Hands [content] to the system once: the handler is taken out under the lock, so a second call
  /// (the timeout racing the normal path) finds nothing.
  private func deliver(_ content: UNNotificationContent) {
    lock.lock()
    let handler = contentHandler
    contentHandler = nil
    lock.unlock()
    handler?(content)
  }

  // MARK: - Masking

  /// [content] with the PIN masked in title, subtitle, body and the `aps.alert` of its userInfo,
  /// where firebase_messaging reads the text on a tap. All else passes through, including the badge
  /// (`content.badge` and `aps.badge`, the server's count for the account).
  private static func masked(_ content: UNNotificationContent) -> UNNotificationContent {
    guard let copy = content.mutableCopy() as? UNMutableNotificationContent else {
      // Cannot happen for a UNNotificationContent; a blank alert is the safe answer.
      return UNNotificationContent()
    }
    copy.title = maskModemPin(copy.title)
    copy.subtitle = maskModemPin(copy.subtitle)
    copy.body = maskModemPin(copy.body)

    var userInfo = copy.userInfo
    if var aps = userInfo["aps"] as? [String: Any] {
      if let alert = aps["alert"] as? String {
        aps["alert"] = maskModemPin(alert)
      } else if var alert = aps["alert"] as? [String: Any] {
        for key in ["title", "subtitle", "body"] {
          if let text = alert[key] as? String { alert[key] = maskModemPin(text) }
        }
        aps["alert"] = alert
      }
      userInfo["aps"] = aps
      copy.userInfo = userInfo
    }
    return copy
  }

  /// Swift port of `maskModemPin` in `lib/core/utils/modem_pin.dart`; the digits become `****`.
  ///
  /// KEEP IN SYNC with `_pinPatterns` there (patterns, groups, case rule): `test/modem_pin_test.dart`
  /// reads `pinPatternSources` out of this file and fails when they differ.
  ///
  /// Fails closed: if a pattern does not compile (ICU), every digit of a text that mentions a PIN is
  /// masked. Debug builds stop.
  static func maskModemPin(_ text: String) -> String {
    guard !text.isEmpty else { return text }
    if pinPatterns.count != pinPatternSources.count {
      assertionFailure("A SIM PIN pattern does not compile")
      guard text.range(of: "PIN", options: .caseInsensitive) != nil else { return text }
      return text.replacingOccurrences(of: #"[0-9]"#, with: "*", options: .regularExpression)
    }
    var out = text
    for pattern in pinPatterns {
      let range = NSRange(out.startIndex..., in: out)
      out = pattern.stringByReplacingMatches(in: out, options: [], range: range,
                                             withTemplate: "$1****$2")
    }
    return out
  }

  private static let pinPatternSources: [(pattern: String, caseInsensitive: Bool)] = [
    (#"(Wrong PIN(?: code)? \()[^\r\n]*?(\) (?:previously )?entered)"#, true),
    (#"(Using PIN code ")[^"\r\n]*(")"#, false),
    (#"(AT\+CPIN=")[^"\r\n]*(")"#, false),
  ]

  private static let pinPatterns: [NSRegularExpression] = pinPatternSources.compactMap {
    try? NSRegularExpression(pattern: $0.pattern,
                             options: $0.caseInsensitive ? [.caseInsensitive] : [])
  }

  // MARK: - Inbox

  /// Writes one inbox entry for [content]. Best effort: a push that cannot be filed is still shown.
  private static func fileInInbox(_ content: UNNotificationContent, userInfo: [AnyHashable: Any]) {
    guard !content.body.isEmpty else { return }
    guard let defaults = UserDefaults(suiteName: appGroupId) else {
      log.error("App Group defaults unavailable; push not filed")
      return
    }

    var entry: [String: String] = [
      "title": content.title,
      "body": content.body,
      "received_at": ISO8601DateFormatter().string(from: Date()),
    ]
    // Top-level keys in userInfo, both over FCM and in a direct APNs payload.
    for key in ["vehicle_id", "timestamp", "notification_type"] {
      if let value = userInfo[key] as? String, !value.isEmpty { entry[key] = value }
    }
    // FCM's message id, equal to `RemoteMessage.messageId` on a later tap, which is then
    // recognised as a duplicate.
    if let messageId = userInfo["gcm.message_id"] as? String, !messageId.isEmpty {
      entry["message_id"] = messageId
    }

    guard let data = try? JSONSerialization.data(withJSONObject: entry),
          let json = String(data: data, encoding: .utf8) else {
      log.error("Could not encode an inbox entry")
      return
    }
    defaults.set(json, forKey: inboxKeyPrefix + UUID().uuidString.lowercased())
    // The process may be suspended once the handler returns; cfprefsd must have the write by then.
    defaults.synchronize()
    log.info("Filed a push for the notification history")
  }
}
