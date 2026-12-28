import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import 'package:ovms_connect/core/models/vehicle.dart';
import 'package:ovms_connect/core/models/custom_command.dart';
import 'package:ovms_connect/core/models/ovms_notification.dart';
import 'package:ovms_connect/core/models/predefined_command_customization.dart';
import 'package:ovms_connect/core/services/mqtt_service.dart';
import 'package:ovms_connect/core/utils/provider_constants.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

abstract class OvmsDataProviderBase with ChangeNotifier {
  MqttService get mqttService;
  String get persistentClientId;
  Uuid get uuid;

  /// True while the app talks to the module over its WiFi AP instead of MQTT.
  bool get isDirectMode;

  /// True while the app talks to an OVMS V2 server over TCP instead of MQTT.
  bool get isV2Mode;

  /// Whether asking the module to resend its readings has any effect. The
  /// refresh paths are MQTT only ([OvmsDataProvider.refreshMetricsForScreen]):
  /// the websocket pushes by itself and V2 has no request channel. The UI must
  /// not offer the gesture when this is false.
  bool get supportsMetricRefresh => !isDirectMode && !isV2Mode;

  Map<String, dynamic> get metrics;
  List<Vehicle> get savedVehicles;
  Vehicle? activeVehicle;

  List<CustomCommand> get customCommands;
  Map<int, String> get dashboardCommandSlots;
  Map<String, PredefinedCommandCustomization> get predefinedCommandCustomizations;
  List<OvmsNotification> get notifications;
  int unreadNotificationCount = 0;
  String ovmsUsername = '';
  OvmsMqttState get connectionStatus;

  Map<String, String> get activeCommandRequests;
  StreamController<Map<String, String>> get consoleResponseController;

  /// True while the app is backgrounded; widget updates are then written less
  /// often.
  bool get isAppInBackground;
  set isAppInBackground(bool value);

  /// Prefix of every metric topic of the active vehicle, or `''` when none is
  /// selected. Implemented by `TopicGenerationMixin`.
  String getMetricTopicPrefix();

  // Live module traffic. The broker answers a subscription with retained copies
  // that carry no timestamp, so a healthy parked car looks like one that has
  // been dark for a week. Only a publish that is *not* retained proves the
  // module is talking now (`lib/core/utils/module_data_freshness.dart`).

  bool _hasLiveModuleTraffic = false;

  /// True once a non-retained metric of the active vehicle has arrived since
  /// its topics were last subscribed.
  bool get hasLiveModuleTraffic => _hasLiveModuleTraffic;

  /// Records a live publish. Notifies on the first one, which changes the
  /// status line; the ingest path does not, if the reading itself is unchanged.
  void markLiveModuleTraffic() {
    if (_hasLiveModuleTraffic) return;
    _hasLiveModuleTraffic = true;
    notifyListenersCoalesced();
  }

  /// Call when a subscription is (re)established: the retained burst that
  /// follows says nothing about the module's state.
  void resetLiveModuleTraffic() {
    _hasLiveModuleTraffic = false;
  }

  // The screen showing the `x…` metrics has no fixed topic list to subscribe
  // to, so it selects on a counter.

  int _metricsRevision = 0;
  int _vehicleSpecificRevision = 0;

  /// Changes whenever [metrics] changed, so the cache writer can skip a
  /// snapshot already on disk.
  int get metricsRevision => _metricsRevision;

  /// Records that a metric changed. For the ingest path.
  @protected
  void bumpMetricsRevision() => _metricsRevision++;

  /// Changes whenever a vehicle-specific (`x…`) metric could have changed.
  /// Monotonic, so the bump in [clearMetrics] also covers wholesale swaps
  /// (vehicle switch, cache reload).
  int get vehicleSpecificMetricsRevision => _vehicleSpecificRevision;

  /// Records that a vehicle-specific metric changed. Only for `x…` topics; a
  /// `v/…` message must not move it.
  @protected
  void bumpVehicleSpecificMetricsRevision() => _vehicleSpecificRevision++;

  /// Empties [metrics]. Use instead of `metrics.clear()`, which would not move
  /// the revisions.
  void clearMetrics() {
    metrics.clear();
    _metricsRevision++;
    _vehicleSpecificRevision++;
  }

  Future<void> saveVehiclesToPrefs();
  Future<void> saveCustomCommands();
  Future<void> saveDashboardCommandSlots();
  Future<void> saveNotifications();

  /// Inserts [notification] into the history by time, newest first, and trims
  /// it to [maxNotifications]. Returns false when it was older than everything
  /// in a full history.
  ///
  /// Not at the front: pushes are dated by the server and background ones are
  /// imported late. The unread count follows an unread entry that is trimmed.
  @protected
  bool insertIntoHistory(OvmsNotification notification) {
    var index = 0;
    while (index < notifications.length &&
        notifications[index].timestamp.isAfter(notification.timestamp)) {
      index++;
    }
    notifications.insert(index, notification);
    bumpHistoryRevision();
    if (notifications.length > maxNotifications) {
      final dropped = notifications.removeLast();
      if (identical(dropped, notification)) return false;
      if (!dropped.isRead && unreadNotificationCount > 0) {
        unreadNotificationCount--;
      }
    }
    return true;
  }

  int _historyRevision = 0;

  /// Changes whenever the history's membership changed. An entry inserted
  /// mid-list into a full history can leave length, unread count and newest
  /// entry unchanged.
  int get historyRevision => _historyRevision;

  @protected
  void bumpHistoryRevision() => _historyRevision++;

  // Debounced, because `saveNotifications` encodes and writes the whole history
  // and a module draining its backlog would trigger it per message.

  /// Longest a notification may sit unpersisted, i.e. be lost if the app is
  /// killed.
  static const Duration notificationSaveDebounce = Duration(seconds: 2);

  Timer? _notificationSaveTimer;

  /// Persists the history at most once per [notificationSaveDebounce].
  void scheduleNotificationsSave() {
    if (_isDisposed) return;
    _notificationSaveTimer ??= Timer(notificationSaveDebounce, () {
      _notificationSaveTimer = null;
      if (_isDisposed) return;
      // Nobody awaits a timer, so a failed write is logged here.
      saveNotifications().catchError((Object e) {
        appLog('OvmsDataProvider: Saving the notification history failed: $e');
      });
    });
  }

  /// Writes a pending debounced save now. Call before the app can be killed
  /// (backgrounding, disposal).
  Future<void> flushNotificationsSave() async {
    if (_notificationSaveTimer == null) return;
    await saveNotifications();
  }

  /// Drops a pending debounced save. For [saveNotifications], which writes the
  /// same state.
  @protected
  void cancelScheduledNotificationsSave() {
    _notificationSaveTimer?.cancel();
    _notificationSaveTimer = null;
  }
  Future<void> connectFromSavedSettings();
  Future<void> loadVehicleLayoutConfig();
  String getDashboardCommandSlotsPrefsKey();

  // Coalesced notification: a streaming module delivers messages far faster
  // than the UI can usefully repaint.

  /// Longest a metric update may sit unpublished; below what a reader of
  /// telemetry notices.
  static const Duration notifyCoalesceWindow = Duration(milliseconds: 100);

  Timer? _coalesceTimer;
  bool _coalescePending = false;
  bool _isDisposed = false;
  bool _notifyingFromIngest = false;

  // Structural revision: a cache key for fingerprints of state MQTT traffic
  // cannot touch (vehicle list, command catalog), see
  // `OvmsDataProvider.vehicleChromeDigest`.
  //
  // It moves on every notification NOT from the ingest path, instead of at each
  // mutation: `activeVehicle` and `savedVehicles` are changed in many places,
  // and one forgotten bump would mean a stale screen. This holds only while
  // `processMessage` changes neither the vehicle list nor the commands.

  int _structuralRevision = 0;

  /// Changes on every notification that did not come from the MQTT ingest path.
  /// Coarse on purpose: an extra change only rebuilds a fingerprint.
  int get structuralRevision => _structuralRevision;

  @override
  void notifyListeners() {
    if (!_notifyingFromIngest) _structuralRevision++;
    super.notifyListeners();
  }

  /// [notifyListeners] for the ingest path, which must not move
  /// [structuralRevision].
  void _notifyFromIngest() {
    _notifyingFromIngest = true;
    try {
      notifyListeners();
    } finally {
      _notifyingFromIngest = false;
    }
  }

  /// True once [dispose] ran. The async ingest path may still be draining a
  /// frame then.
  bool get isDisposed => _isDisposed;

  /// Throttled [notifyListeners] for the ingest path. The first update fires at
  /// once; everything arriving within the window becomes one notification at
  /// its end, and the window rolls on while traffic continues.
  @protected
  void notifyListenersCoalesced() {
    if (_isDisposed) return;
    if (_coalesceTimer != null) {
      _coalescePending = true;
      return;
    }
    _notifyFromIngest();
    _coalesceTimer = Timer(notifyCoalesceWindow, _onCoalesceWindowElapsed);
  }

  void _onCoalesceWindowElapsed() {
    _coalesceTimer = null;
    if (_isDisposed || !_coalescePending) return;
    _coalescePending = false;
    _notifyFromIngest();
    // Traffic continues: keep the window open so the next message is throttled
    // too.
    _coalesceTimer = Timer(notifyCoalesceWindow, _onCoalesceWindowElapsed);
  }

  /// Publishes a pending coalesced notification now. Call before a change that
  /// must be visible synchronously, e.g. a vehicle switch.
  @protected
  void flushCoalescedNotifications() {
    _coalesceTimer?.cancel();
    _coalesceTimer = null;
    if (!_coalescePending) return;
    _coalescePending = false;
    // The ingest path's backlog, not a structural change; the caller notifies
    // for its own.
    if (!_isDisposed) _notifyFromIngest();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _coalesceTimer?.cancel();
    _coalesceTimer = null;
    _coalescePending = false;
    super.dispose();
  }
}