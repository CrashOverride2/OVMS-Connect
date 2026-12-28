import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart' show protected;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:ovms_connect/core/models/ovms_notification.dart';
import 'package:ovms_connect/core/utils/notification_dedup.dart';
import 'package:ovms_connect/core/utils/provider_constants.dart';
import 'package:ovms_connect/core/services/notification_inbox.dart';
import 'package:ovms_connect/core/services/notification_service.dart';
import '../ovms_data_provider_base.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

mixin NotificationManagementMixin on OvmsDataProviderBase {
  NotificationService get notificationService;
  void addNotificationToStream(OvmsNotification notification);
  void addPushNotificationToStream(OvmsNotification notification);

  /// The load of the stored history. It replaces the list wholesale, so
  /// anything to be added earlier (a tapped push on a cold start, an inbox
  /// import) waits for it.
  Future<void>? _historyLoad;
  bool _historyLoaded = false;

  /// The import under way, so a resume during the start-up import does not read
  /// the same inbox keys twice.
  Future<int>? _inboxImport;

  /// The import queued behind [_inboxImport], shared by all callers that
  /// arrived while it ran.
  Future<int>? _inboxImportQueued;

  Future<void> loadNotifications() {
    _historyLoaded = false;
    return _historyLoad = _loadNotificationsNow();
  }

  /// Completes once the stored history has loaded or proved unreadable.
  Future<void> get historyLoaded => _historyLoad ?? Future.value();

  /// Drops an entry that does not decode, not the whole history.
  /// [_historyLoaded] is set whatever happens, so nothing waits forever.
  Future<void> _loadNotificationsNow() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final List<String>? notificationsJson = prefs.getStringList(prefsKeyNotifications);
      final loaded = <OvmsNotification>[];
      var dropped = 0;
      for (final jsonString in notificationsJson ?? const <String>[]) {
        try {
          loaded.add(OvmsNotification.fromJson(jsonDecode(jsonString) as Map<String, dynamic>));
        } catch (e) {
          dropped++;
        }
      }
      if (dropped > 0) {
        appLog('OvmsDataProvider: Dropped $dropped unreadable notification history entries.');
      }
      notifications
        ..clear()
        ..addAll(loaded);
      unreadNotificationCount = notifications.where((n) => !n.isRead).length;
      bumpHistoryRevision();
    } catch (e) {
      appLog('OvmsDataProvider: Loading the notification history failed: $e');
    } finally {
      _historyLoaded = true;
      notifyListeners();
    }
  }

  /// Runs [action] now if the history is loaded, otherwise once it is.
  @protected
  void afterHistoryLoad(void Function() action) {
    final load = _historyLoad;
    if (_historyLoaded || load == null) {
      action();
    } else {
      load.then((_) => action());
    }
  }

  @override
  Future<void> saveNotifications() async {
    // A pending debounced save would only repeat this one.
    cancelScheduledNotificationsSave();
    final prefs = await SharedPreferences.getInstance();
    final List<String> notificationsJson = notifications.map((n) => jsonEncode(n.toJson())).toList();
    await prefs.setStringList(prefsKeyNotifications, notificationsJson);
  }

  /// [saveNotifications] for callers that do not wait: a failed write is
  /// logged. The import awaits the plain one, since it must not remove the
  /// inbox keys after a failed save.
  void _saveNotificationsQuietly() {
    saveNotifications().catchError((Object e) {
      appLog('OvmsDataProvider: Saving the notification history failed: $e');
    });
  }

  void markNotificationsAsRead() {
    if (unreadNotificationCount == 0) return;
    for (var notification in notifications) {
      notification.isRead = true;
    }
    unreadNotificationCount = 0;
    notificationService.clearAllNotificationsAndBadge();
    _saveNotificationsQuietly();
    notifyListeners();
  }

  void clearAppBadge() {
    notificationService.clearBadge();
  }

  /// Empties the history. The inbox is drained into it first: on iOS the
  /// extension files every push, foreground ones too, and the next resume would
  /// import them again.
  Future<void> clearAllNotifications() async {
    await importPendingNotifications();
    notifications.clear();
    bumpHistoryRevision();
    unreadNotificationCount = 0;
    unawaited(notificationService.clearAllNotificationsAndBadge());
    _saveNotificationsQuietly();
    notifyListeners();
  }

  /// Removes one vehicle's entries (the screen's *clear* under a vehicle
  /// filter, or a deleted vehicle). Entries of other vehicles and those naming
  /// none stay. Drains the inbox first, as [clearAllNotifications] does.
  Future<void> removeNotificationsForVehicle(String vehicleId) async {
    await importPendingNotifications();
    final before = notifications.length;
    notifications.removeWhere((n) => n.belongsTo(vehicleId));
    if (notifications.length == before) return;
    bumpHistoryRevision();
    unreadNotificationCount = notifications.where((n) => !n.isRead).length;
    _saveNotificationsQuietly();
    notifyListeners();
  }

  /// Adds a push to the history and returns true, unless the same id or the
  /// same event over the other transport ([isDuplicateNotification]) is there
  /// already. The caller notifies.
  bool _admitPush(OvmsNotification notification) {
    if (notifications.any((n) => n.id == notification.id)) {
      appLog("OvmsDataProvider: Ignoring duplicate push notification: ${notification.id}");
      return false;
    }
    // While connected, the module's own `notify/...` message carries the same
    // event; the copy that arrives first is kept.
    if (isDuplicateNotification(notifications, notification.message, notification.timestamp,
        vehicleId: notification.vehicleId)) {
      appLog("OvmsDataProvider: Ignoring push notification already in the history.");
      return false;
    }
    if (!insertIntoHistory(notification)) return false;
    unreadNotificationCount++;
    return true;
  }

  void _publishPush(OvmsNotification notification) {
    notificationService.updateBadgeCount(unreadNotificationCount);
    addNotificationToStream(notification);
    addPushNotificationToStream(notification);
    scheduleNotificationsSave();
    notifyListeners();
  }

  void addPushNotification(RemoteMessage message) {
    final notification = notificationFromRemoteMessage(message, fallbackId: uuid.v4());
    if (notification == null) return;
    afterHistoryLoad(() {
      if (!_admitPush(notification)) return;
      appLog("OvmsDataProvider: Adding push notification to history (vehicle ${notification.vehicleId}).");
      _publishPush(notification);
    });
  }

  /// [payload] is the whole UnifiedPush message as `NotificationService`
  /// decoded it: `{"title", "message", "badge", "data": {...}}`. Vehicle and
  /// server timestamp are in its nested `data`.
  void addUnifiedPushNotification(String title, String body, Map<String, dynamic> payload) {
    final notification =
        notificationFromUnifiedPush(title: title, body: body, payload: payload, id: uuid.v4());
    if (notification == null) return;
    afterHistoryLoad(() {
      if (!_admitPush(notification)) return;
      _publishPush(notification);
    });
  }

  /// Moves the pushes shown while no provider was running ([NotificationInbox])
  /// into the history and returns how many were added. Called after the stored
  /// history has loaded and on every return to the foreground. They skip the
  /// snack-bar streams, since the system tray has already shown them.
  ///
  /// A call while an import runs queues one more instead of joining it: the
  /// running one has already read the inbox and would miss an entry filed
  /// since, which would then reappear after a clear.
  Future<int> importPendingNotifications() {
    final running = _inboxImport;
    if (running == null) {
      final run = _importPendingNotificationsNow().whenComplete(() => _inboxImport = null);
      _inboxImport = run;
      return run;
    }
    // `running` completes after its whenComplete, so [_inboxImport] is free
    // here.
    return _inboxImportQueued ??= running.then((_) {
      _inboxImportQueued = null;
      return importPendingNotifications();
    });
  }

  Future<int> _importPendingNotificationsNow() async {
    try {
      await _historyLoad;
      final pending = await NotificationInbox.read();
      if (pending.isEmpty) return 0;
      var added = 0;
      for (final notification in pending.values) {
        if (notification == null) continue;
        if (_admitPush(notification)) added++;
      }
      if (added > 0) {
        unawaited(notificationService.updateBadgeCount(unreadNotificationCount));
        notifyListeners();
      }
      // History first, inbox after: if killed in between, the entries are
      // imported again and recognised by id. The other order would lose them.
      await saveNotifications();
      await NotificationInbox.remove(pending.keys);
      appLog('OvmsDataProvider: Imported $added of ${pending.length} background notifications.');
      return added;
    } catch (e) {
      appLog('OvmsDataProvider: Importing background notifications failed: $e');
      return 0;
    }
  }
}
