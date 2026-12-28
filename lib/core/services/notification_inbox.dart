import 'dart:convert';
import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'package:ovms_connect/core/models/ovms_notification.dart';
import 'package:ovms_connect/core/services/notification_service.dart';
import 'package:ovms_connect/core/utils/app_log.dart';
import 'package:ovms_connect/core/utils/provider_constants.dart';

/// The server's dispatch `timestamp` of a push (ISO 8601, UTC) as local time,
/// or null when absent (older server) or unreadable.
///
/// Preferred over the arrival time: a push can be delivered late, and the
/// duplicate check compares it with the module's own copy of the event.
DateTime? parsePushTimestamp(Object? raw) {
  if (raw is! String || raw.isEmpty) return null;
  return DateTime.tryParse(raw)?.toLocal();
}

String? _nonEmptyString(Object? raw) =>
    raw is String && raw.isNotEmpty ? raw : null;

/// The history type of a push from the server's `notification_type` letter
/// (`A`/`W`/`E`/`I`, `F` for firmware on V2), named as in the MQTT topic
/// `notify/<type>/…`. Null for anything else; the caller falls back to `push`.
String? pushNotificationType(Object? raw) => switch (raw) {
      'A' || 'a' => 'alert',
      'W' || 'w' => 'warn',
      'E' || 'e' => 'error',
      'I' || 'i' => 'info',
      'F' || 'f' => 'firmware',
      _ => null,
    };

/// The history entry of an FCM message, or null when it has no text to show
/// (a `widget_update`, an empty body).
///
/// The id is the FCM `messageId` if there is one, so a push recorded in the
/// background is recognised when a tap delivers it again.
OvmsNotification? notificationFromRemoteMessage(
  RemoteMessage message, {
  required String fallbackId,
  DateTime? now,
}) {
  // A data-only push has its text in the data payload (title/message).
  final notification = message.notification;
  String? title = notification?.title;
  String? body = notification?.body;
  if (notification == null) {
    final content = NotificationService.dataMessageContent(message);
    if (content == null) return null;
    title = content.title;
    body = content.body;
  }
  if (body == null || body.isEmpty) return null;

  final data = message.data;
  return OvmsNotification(
    id: message.messageId ?? fallbackId,
    timestamp: parsePushTimestamp(data['timestamp']) ??
        message.sentTime ??
        now ??
        DateTime.now(),
    type: pushNotificationType(data['notification_type']) ??
        _nonEmptyString(data['type']) ??
        'push',
    message: title != null && title.isNotEmpty ? '$title: $body' : body,
    fullTopic: "push/${message.from ?? 'fcm'}",
    vehicleId: _nonEmptyString(data['vehicle_id']),
  );
}

/// The history entry of a UnifiedPush message.
///
/// [payload] is the whole decoded push, `{"title", "message", "badge",
/// "data": {...}}`; vehicle and timestamp are in the nested `data`.
OvmsNotification? notificationFromUnifiedPush({
  required String title,
  required String body,
  required Map<String, dynamic> payload,
  required String id,
  DateTime? now,
}) {
  final text = title.isNotEmpty ? '$title: $body' : body;
  if (text.isEmpty) return null;
  final nested = payload['data'];
  final data = nested is Map ? nested : const {};
  return OvmsNotification(
    id: id,
    timestamp:
        parsePushTimestamp(data['timestamp']) ?? now ?? DateTime.now(),
    type: pushNotificationType(data['notification_type']) ??
        _nonEmptyString(payload['type']) ??
        'push',
    message: text,
    fullTopic: 'push/unifiedpush',
    vehicleId: _nonEmptyString(data['vehicle_id']),
  );
}

/// The history entry an iOS Notification Service Extension filed under [key]
/// in the App Group defaults, or null when [raw] carries nothing to show.
///
/// [raw] is JSON: `title`, `body` (PIN already masked), `vehicle_id`,
/// `timestamp` (server), `received_at` (extension clock), `notification_type`
/// and `message_id` — FCM's `gcm.message_id`, equal to the
/// `RemoteMessage.messageId` of a later tap. Without one (direct APNs push)
/// the key's uuid is the id, stable across a repeated import.
OvmsNotification? notificationFromAppGroupEntry(
  String key,
  String raw, {
  DateTime? now,
}) {
  final Object? decoded;
  try {
    decoded = jsonDecode(raw);
  } on FormatException {
    return null;
  }
  if (decoded is! Map) return null;
  final body = _nonEmptyString(decoded['body']);
  if (body == null) return null;
  final title = _nonEmptyString(decoded['title']);
  final messageId = _nonEmptyString(decoded['message_id']);
  final id = messageId ??
      (key.startsWith(prefsKeyPendingNotificationPrefix)
          ? key.substring(prefsKeyPendingNotificationPrefix.length)
          : key);
  return OvmsNotification(
    id: id,
    timestamp: parsePushTimestamp(decoded['timestamp']) ??
        parsePushTimestamp(decoded['received_at']) ??
        now ??
        DateTime.now(),
    type: pushNotificationType(decoded['notification_type']) ?? 'push',
    message: title != null ? '$title: $body' : body,
    fullTopic: messageId != null ? 'push/fcm' : 'push/apns',
    vehicleId: _nonEmptyString(decoded['vehicle_id']),
  );
}

/// Pushes shown while no provider was running (FCM background isolate,
/// headless UnifiedPush engine), waiting to be added to the history.
///
/// Each entry is its own key, `<prefix><uuid>`, written once: producers run in
/// other isolates or engines, and a shared list would lose entries to
/// interleaved read-modify-writes. The app removes exactly the keys it read.
///
/// Uses [SharedPreferencesAsync], which has no cache: the legacy API would need
/// `reload()`, which drops settings this isolate writes while it is in flight.
/// On Android its store (DataStore) is not reached by the legacy
/// `prefs.clear()`, so the factory reset must call [clear].
///
/// On iOS the Notification Service Extension writes the same kind of key into
/// the App Group defaults, reached only through the
/// `com.crashoverride.ovms/notification_inbox` channel
/// (`NotificationInboxCoordinator`, AppDelegate.swift). [read] returns those
/// under [appGroupKeyMarker] + key; [remove] and [clear] route them back.
/// Without the channel (off iOS, tests) that half is a silent no-op.
abstract final class NotificationInbox {
  static const Uuid _uuid = Uuid();

  /// The store, replaceable for tests.
  static SharedPreferencesAsync Function() store = SharedPreferencesAsync.new;

  static const MethodChannel _appGroupChannel =
      MethodChannel('com.crashoverride.ovms/notification_inbox');

  /// Marks a key [read] found in the iOS App Group, so [remove] knows its
  /// store. Never stored.
  static const String appGroupKeyMarker = 'app_group:';

  /// The platform check, replaceable for tests.
  @visibleForTesting
  static bool Function() isIOS = () => Platform.isIOS;

  static Future<void> Function()? _onPendingAvailable;

  /// Has [onAvailable] called when iOS reports an entry nobody else will: a
  /// direct APNs push (no `gcm.message_id`) in the foreground, which
  /// firebase_messaging does not hand to `onMessage`. One listener at a time;
  /// the newest wins.
  static void setPendingListener(Future<void> Function() onAvailable) {
    _onPendingAvailable = onAvailable;
    _appGroupChannel.setMethodCallHandler((call) async {
      if (call.method != 'pendingAvailable') return null;
      await _onPendingAvailable?.call();
      return null;
    });
  }

  /// Clears the listener only if it is still [onAvailable], so a disposed
  /// provider does not unhook its replacement.
  static void clearPendingListener(Future<void> Function() onAvailable) {
    if (_onPendingAvailable != onAvailable) return;
    _onPendingAvailable = null;
    _appGroupChannel.setMethodCallHandler(null);
  }

  /// Files [notification] for the next import.
  static Future<void> deposit(OvmsNotification notification) async {
    final key = '$prefsKeyPendingNotificationPrefix${_uuid.v4()}';
    await store().setString(key, jsonEncode(notification.toJson()));
    appLog('NotificationInbox: filed a push for the history');
  }

  /// Files an FCM message, if it is one with text to show.
  static Future<void> depositRemoteMessage(RemoteMessage message) async {
    final notification =
        notificationFromRemoteMessage(message, fallbackId: _uuid.v4());
    if (notification == null) return;
    await deposit(notification);
  }

  /// Files a UnifiedPush message. The id is made here, once, so a repeated
  /// import of the entry is recognised.
  static Future<void> depositUnifiedPush(
    String title,
    String body,
    Map<String, dynamic> payload,
  ) async {
    final notification = notificationFromUnifiedPush(
        title: title, body: body, payload: payload, id: _uuid.v4());
    if (notification == null) return;
    await deposit(notification);
  }

  static Future<Set<String>> _keys(SharedPreferencesAsync prefs) async =>
      (await prefs.getKeys())
          .where((k) => k.startsWith(prefsKeyPendingNotificationPrefix))
          .toSet();

  /// Every pending entry by key. An unparsable entry maps to null; the caller
  /// must remove it too, or it is read again on every import.
  ///
  /// Values come in one `getAll`, not one platform round trip per key.
  static Future<Map<String, OvmsNotification?>> read() async {
    final prefs = store();
    final entries = <String, OvmsNotification?>{};
    final keys = await _keys(prefs);
    if (keys.isNotEmpty) {
      final values = await prefs.getAll(allowList: keys);
      for (final key in keys) {
        OvmsNotification? notification;
        try {
          final raw = values[key];
          if (raw is String) {
            notification = OvmsNotification.fromJson(
                jsonDecode(raw) as Map<String, dynamic>);
          }
        } catch (e) {
          appLog('NotificationInbox: dropping an unreadable entry: $e');
        }
        entries[key] = notification;
      }
    }
    for (final MapEntry(:key, :value) in (await _readAppGroup()).entries) {
      entries['$appGroupKeyMarker$key'] = notificationFromAppGroupEntry(key, value);
    }
    return entries;
  }

  /// Removes exactly [keys], never the whole prefix: it may have gained an
  /// entry since they were read.
  static Future<void> remove(Iterable<String> keys) async {
    final ownKeys = <String>{};
    final appGroupKeys = <String>[];
    for (final key in keys) {
      if (key.startsWith(appGroupKeyMarker)) {
        appGroupKeys.add(key.substring(appGroupKeyMarker.length));
      } else {
        ownKeys.add(key);
      }
    }
    // Never with an empty allow list: its meaning is up to the platform.
    if (ownKeys.isNotEmpty) await store().clear(allowList: ownKeys);
    await _removeAppGroup(appGroupKeys);
  }

  /// Empties the inbox including the iOS App Group half (factory reset).
  static Future<void> clear() async {
    final prefs = store();
    await remove(await _keys(prefs));
    await _removeAppGroup((await _readAppGroup()).keys.toList());
  }

  /// The extension's entries, key → JSON. Empty off iOS, without the channel
  /// and on any failure; the entries then wait for the next import.
  static Future<Map<String, String>> _readAppGroup() async {
    if (!isIOS()) return const {};
    try {
      final raw = await _appGroupChannel.invokeMapMethod<String, Object?>('readPending');
      if (raw == null) return const {};
      return {
        for (final MapEntry(:key, :value) in raw.entries)
          if (key.startsWith(prefsKeyPendingNotificationPrefix))
            key: value is String ? value : '',
      };
    } on MissingPluginException {
      return const {};
    } catch (e) {
      appLog('NotificationInbox: reading the App Group inbox failed: $e');
      return const {};
    }
  }

  static Future<void> _removeAppGroup(List<String> keys) async {
    if (!isIOS() || keys.isEmpty) return;
    try {
      await _appGroupChannel.invokeMethod<bool>('removePending', {'keys': keys});
    } on MissingPluginException {
      return;
    } catch (e) {
      // Entries left behind are read again and recognised by their ids.
      appLog('NotificationInbox: could not remove ${keys.length} App Group entries: $e');
    }
  }
}
