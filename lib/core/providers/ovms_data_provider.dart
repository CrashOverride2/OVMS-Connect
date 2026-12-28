import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'package:ovms_connect/core/api/ovms_api_client.dart'
    show storedCertificateExemptHost;
import 'package:ovms_connect/core/services/module_shell.dart'
    show containsShellControlCharacter;
import 'package:ovms_connect/core/models/vehicle.dart';
import 'package:ovms_connect/core/models/custom_command.dart';
import 'package:ovms_connect/core/models/predefined_command_customization.dart';
import 'package:ovms_connect/core/models/log_entry.dart';
import 'package:ovms_connect/core/models/ovms_notification.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/services/direct_connection_service.dart';
import 'package:ovms_connect/core/services/module_live_log.dart';
import 'package:ovms_connect/core/services/ovms_command_channel.dart'
    show kEmptyReplyText, kSyntheticReplyKey, kSyntheticUnsent;
import 'package:ovms_connect/core/services/wifi_connect_service.dart';
import 'package:ovms_connect/core/services/mqtt_service.dart';
import 'package:ovms_connect/core/services/notification_inbox.dart';
import 'package:ovms_connect/core/services/notification_service.dart';
import 'package:ovms_connect/core/services/widget_service.dart';
import 'package:ovms_connect/core/services/metrics_cache_service.dart';
import 'package:ovms_connect/core/utils/provider_constants.dart';

import 'ovms_data_provider_base.dart';
import 'mixins/vehicle_management_mixin.dart';
import 'mixins/command_management_mixin.dart';
import 'mixins/notification_management_mixin.dart';
import 'mixins/message_processing_mixin.dart';
import 'mixins/connection_lifecycle_mixin.dart';
import 'mixins/topic_generation_mixin.dart';
import 'mixins/config_management_mixin.dart';
import 'package:ovms_connect/core/services/v2/ovms_v2_codec.dart';
import 'package:ovms_connect/core/services/v2/ovms_v2_command_queue.dart'
    show isV2SyntheticReply, isV2UnsentReply;
import 'package:ovms_connect/core/services/v2/ovms_v2_connection.dart';
import 'package:ovms_connect/core/services/secure_credential_store.dart';
import 'package:ovms_connect/core/services/server_profile.dart';
import 'package:ovms_connect/core/utils/app_log.dart';
import 'package:ovms_connect/core/utils/display_units.dart';

class OvmsDataProvider extends OvmsDataProviderBase with
  VehicleManagementMixin,
  CommandManagementMixin,
  NotificationManagementMixin,
  MessageProcessingMixin,
  ConnectionLifecycleMixin,
  TopicGenerationMixin,
  ConfigManagementMixin
{
  @override
  final MqttService mqttService;
  final NotificationService _notificationService;
  final WidgetService _widgetService;
  @override
  NotificationService get notificationService => _notificationService;
  @override
  WidgetService get widgetService => _widgetService;
  @override
  final String persistentClientId;
  final AppSettingsProvider _settingsProvider;
  @override
  final Uuid uuid = const Uuid();

  /// The metric cache on disk. Injectable, since SQLite does not exist under
  /// `flutter test`.
  final MetricsCacheService _metricsCacheService;

  bool _isInitialized = false;
  final Completer<void> _initializationCompleter = Completer<void>();

  bool get isInitialized => _isInitialized;

  /// Completes when initialization is done, failed or not.
  Future<void> get initializationComplete => _initializationCompleter.future;

  StreamSubscription? _messageSubscription;

  Timer? _metricsCacheSaveTimer;

  static const Duration _metricsCacheSaveInterval = Duration(seconds: 30);

  /// Fewer metrics than this are not worth a periodic save.
  static const int _minMetricsForCache = 5;

  @override
  final Map<String, dynamic> metrics = {};
  @override
  final List<Vehicle> savedVehicles = [];
  @override
  final List<CustomCommand> customCommands = [];
  @override
  final Map<int, String> dashboardCommandSlots = {};
  @override
  final Map<String, PredefinedCommandCustomization> predefinedCommandCustomizations = {};
  @override
  final List<OvmsNotification> notifications = [];

  // Metrics per vehicle for fast switching. Bounded for fleet accounts; an
  // evicted entry costs one SQLite read on the next switch.
  static const int _maxCachedVehicleMetrics = 8;
  final Map<String, Map<String, dynamic>> _vehicleMetricsCache = {};

  /// Stores a vehicle's metrics, evicting the least recently used entry when
  /// full. Relies on `Map` keeping insertion order: removing and re-inserting a
  /// key moves it to the back.
  void _cacheVehicleMetrics(String vehicleId, Map<String, dynamic> snapshot) {
    _vehicleMetricsCache.remove(vehicleId);
    _vehicleMetricsCache[vehicleId] = snapshot;

    while (_vehicleMetricsCache.length > _maxCachedVehicleMetrics) {
      _vehicleMetricsCache.remove(_vehicleMetricsCache.keys.first);
    }
  }

  /// Reads a vehicle's cached metrics and marks the entry as recently used.
  Map<String, dynamic>? _readCachedVehicleMetrics(String vehicleId) {
    final cached = _vehicleMetricsCache.remove(vehicleId);
    if (cached == null) return null;
    _vehicleMetricsCache[vehicleId] = cached;
    return cached;
  }

  /// True for values that carry no data (never-set metrics). They stay out of
  /// the metrics map and its caches, because menus key off metric presence and
  /// the cloud transport never delivers them. false and 0 are real values.
  static bool _isEmptyMetricValue(dynamic value) =>
      value == null ||
      (value is String && value.trim().isEmpty) ||
      (value is List && value.isEmpty);

  /// Deep-copies nested maps, dropping empty metric values (old caches hold
  /// them).
  Map<String, dynamic> _deepCopyMetrics(Map<String, dynamic> source) {
    final Map<String, dynamic> result = {};
    source.forEach((key, value) {
      if (value is Map<String, dynamic>) {
        result[key] = _deepCopyMetrics(value);
      } else if (value is Map) {
        result[key] = _deepCopyMetrics(Map<String, dynamic>.from(value));
      } else if (!_isEmptyMetricValue(value)) {
        result[key] = value;
      }
    });
    return result;
  }

  OvmsMqttState _connectionStatus = OvmsMqttState.disconnected;
  Map<String, dynamic> _currentConnectionParams = {};

  /// Direct connection to the module over its WiFi AP. Not persisted: the app
  /// always starts in cloud mode.
  @override
  final DirectConnectionService directService = DirectConnectionService();
  ConnectionMode _connectionMode = ConnectionMode.cloud;
  StreamSubscription? _directFrameSubscription;
  late VoidCallback _directStateListenerCallback;

  /// The module's log from the direct link's websocket ([ModuleLiveLog]).
  /// Records from the provider's creation, before its page is opened.
  late final ModuleLiveLog liveLog;

  /// The OVMS V2 TCP transport, idle unless the configured server speaks V2.
  /// Injectable so a test can drive the protocol without a socket.
  @override
  final OvmsV2Connection v2Service;
  StreamSubscription<V2Record>? _v2RecordSubscription;
  bool _v2ParanoidReported = false;

  /// The [OvmsV2Connection.moduleDataAsOf] listeners were last notified of (see
  /// [_handleV2Record]).
  DateTime? _v2NotifiedDataAsOf;
  late VoidCallback _v2StateListenerCallback;

  @override
  bool get isDirectMode => _connectionMode == ConnectionMode.direct;

  @override
  bool get isV2Mode => _connectionMode == ConnectionMode.v2;
  ConnectionMode get connectionMode => _connectionMode;

  /// The topics currently subscribed to, i.e. what a vehicle switch
  /// unsubscribes.
  List<String> _currentSubscribedTopics = [];
  
  VehicleLayoutConfig? _activeVehicleLayoutConfig;

  bool _isDiscoveringVehicles = false;
  final Set<String> _discoveredVehicleIds = {};
  Timer? _discoveryTimer;

  /// Whether the *transport in use* was closed on purpose rather than lost. Not
  /// simply the MQTT service's answer: entering V2 mode disconnects MQTT on
  /// purpose, so that would be true for a whole healthy V2 session.
  bool get isManuallyDisconnected => isV2Mode
      ? v2Service.isManuallyDisconnected
      : mqttService.isManuallyDisconnected;

  final StreamController<Map<String, String>> _consoleResponseController = StreamController<Map<String, String>>.broadcast();
  final StreamController<LogEntry> _eventLogController = StreamController<LogEntry>.broadcast();
  final List<LogEntry> _eventLog = [];
  
  final StreamController<OvmsNotification> _newNotificationController = StreamController<OvmsNotification>.broadcast();
  final StreamController<OvmsNotification> _newPushNotificationController = StreamController<OvmsNotification>.broadcast();
  
  final Map<String, String> _activeCommandRequests = {};
  Timer? _activePingTimer;
  bool _isAppInBackground = false;

  /// Counts the connects started. One that sees a newer number after an await
  /// is superseded and stops ([connectToServer]).
  int _connectSerial = 0;

  /// Counts [disconnectFromServer]. For a connect that has no [_connectSerial]
  /// yet (still reading its settings, or entering V2 mode) and must stop when
  /// the user disconnects.
  int _disconnectSerial = 0;

  /// The last topic swap started ([_serialiseTopicSwap]).
  Future<void> _topicSwapTail = Future.value();

  /// Topic swaps queued or running ([connectToServer]).
  int _topicSwapsPending = 0;

  /// Set during the `mqttService.disconnect()` of a vehicle-only reconnect
  /// ([connectToServer]), so the state listener keeps the readings.
  bool _keepMetricsOnDisconnect = false;
  DateTime? _lastDataUpdateTime;

  late VoidCallback _connectionStateListenerCallback;
  late VoidCallback _autoReconnectAttemptsListenerCallback;

  @override
  OvmsMqttState get connectionStatus => _connectionStatus;
  VehicleLayoutConfig? get activeVehicleLayoutConfig => _activeVehicleLayoutConfig;

  /// Fingerprint of what a metric screen depends on: the values of
  /// [relativeTopics] plus connection, active vehicle, transport and layout
  /// config. [BuildContext.watchMetrics] selects on it; a screen reading other
  /// provider state needs its own selector.
  String uiDigest(List<String> relativeTopics) {
    final prefix = getMetricTopicPrefix();
    final buffer = StringBuffer()
      ..write(_connectionStatus.index)
      ..write('|')
      ..write(activeVehicle?.id)
      ..write('|')
      ..write(isDirectMode)
      ..write('|')
      // By identity: layout configs are swapped wholesale, never mutated.
      ..write(identityHashCode(_activeVehicleLayoutConfig));
    for (final topic in relativeTopics) {
      buffer
        ..write(metrics['$prefix$topic'])
        // NUL terminator: metric values are free-form, so with a printable
        // separator two value sets could share a digest.
        ..writeCharCode(0);
    }
    return buffer.toString();
  }

  /// Fingerprint of *whether* each of [relativeTopics] has a usable value,
  /// never of the values. For the frame that decides which rows exist; each row
  /// watches its own value with [BuildContext.watchMetric].
  ///
  /// Same validity rule as [isMetricValidAndNotEmpty]: `N/A` and an empty
  /// string count as absent.
  String metricPresenceDigest(List<String> relativeTopics) {
    final buffer = StringBuffer()
      ..write(_connectionStatus.index)
      ..write('|')
      ..write(activeVehicle?.id)
      ..write('|')
      ..write(isDirectMode);
    for (final topic in relativeTopics) {
      buffer.write(isMetricValidAndNotEmpty(topic) ? '1' : '0');
    }
    return buffer.toString();
  }

  /// Fingerprint of what the app chrome renders: the vehicle list, the active
  /// vehicle and the transport. Must hold no metric.
  ///
  /// A signature because [savedVehicles] is mutated in place, which a selector
  /// on the list would miss. Cached on [structuralRevision], which MQTT traffic
  /// does not move.
  String get vehicleChromeDigest {
    if (_vehicleChromeDigestRevision == structuralRevision) {
      return _vehicleChromeDigestCache!;
    }
    _vehicleChromeDigestRevision = structuralRevision;
    return _vehicleChromeDigestCache = _buildVehicleChromeDigest();
  }

  String? _vehicleChromeDigestCache;
  int _vehicleChromeDigestRevision = -1;

  String _buildVehicleChromeDigest() {
    final buffer = StringBuffer()
      ..write(isDirectMode)
      ..writeCharCode(0)
      ..write(activeVehicle?.id)
      ..writeCharCode(0);
    for (final vehicle in savedVehicles) {
      buffer
        ..write(vehicle.id)
        ..writeCharCode(0)
        ..write(vehicle.displayName)
        ..writeCharCode(0)
        // Covers the switcher thumbnail and its file-vs-asset branch.
        ..write(vehicle.getSideImagePath())
        ..writeCharCode(0)
        ..write(vehicle.customSideImagePath)
        ..writeCharCode(0)
        // Decides whether the WiFi quick-connect action is shown.
        ..write(vehicle.hasDirectConnectionConfig)
        ..writeCharCode(0);
    }
    return buffer.toString();
  }

  /// Fingerprint of the notification history. [notifications] is mutated in
  /// place, so a selector on the list would miss changes.
  ///
  /// The revision is needed besides length, unread count and newest entry: in a
  /// full history a push inserted by server time can leave all three unchanged.
  String get notificationsDigest =>
      '${notifications.length}|$unreadNotificationCount|'
      '${notifications.isEmpty ? '' : notifications.first.id}|$historyRevision';

  /// Fingerprint of the event log, which is mutated in place too.
  String get eventLogDigest => _eventLog.isEmpty
      ? '0'
      : '${_eventLog.length}|${_eventLog.first.timestamp.microsecondsSinceEpoch}'
          '|${_eventLog.first.message}';

  /// Fingerprint of what the command screens render: custom commands,
  /// customizations of the predefined ones and the dashboard slots. Must hold
  /// no metric. Cached on [structuralRevision], as [vehicleChromeDigest].
  String get commandCatalogDigest {
    if (_commandCatalogDigestRevision == structuralRevision) {
      return _commandCatalogDigestCache!;
    }
    _commandCatalogDigestRevision = structuralRevision;
    return _commandCatalogDigestCache = _buildCommandCatalogDigest();
  }

  String? _commandCatalogDigestCache;
  int _commandCatalogDigestRevision = -1;

  String _buildCommandCatalogDigest() {
    final buffer = StringBuffer()
      ..write(activeVehicle?.id)
      ..writeCharCode(0);
    for (final command in customCommands) {
      buffer
        ..write(command.id)
        ..writeCharCode(0)
        ..write(command.name)
        ..writeCharCode(0)
        ..write(command.commandString)
        ..writeCharCode(0)
        ..write(command.needsPin)
        ..writeCharCode(0)
        // Icon and color are drawn on the button.
        ..write(command.iconCodepointHex)
        ..writeCharCode(0)
        ..write(command.colorHex)
        ..writeCharCode(0);
    }
    for (final entry in predefinedCommandCustomizations.entries) {
      buffer
        ..write(entry.key)
        ..writeCharCode(0)
        ..write(entry.value.nameOverride)
        ..writeCharCode(0)
        ..write(entry.value.iconCodepointHex)
        ..writeCharCode(0)
        ..write(entry.value.colorHex)
        ..writeCharCode(0);
    }
    for (final entry in dashboardCommandSlots.entries) {
      buffer
        ..write(entry.key)
        ..writeCharCode(0)
        ..write(entry.value)
        ..writeCharCode(0);
    }
    return buffer.toString();
  }

  @override
  bool get isDiscoveringVehicles => _isDiscoveringVehicles;
  @override
  Set<String> get discoveredVehicleIds => _discoveredVehicleIds;
  @override
  set lastDataUpdateTime(DateTime? value) => _lastDataUpdateTime = value;
  @override
  Timer? get activePingTimer => _activePingTimer;
  @override
  set activePingTimer(Timer? value) => _activePingTimer = value;
  @override
  bool get isAppInBackground => _isAppInBackground;
  @override
  Map<String, String> get activeCommandRequests => _activeCommandRequests;
  @override
  StreamController<Map<String, String>> get consoleResponseController => _consoleResponseController;
  @override
  set isAppInBackground(bool value) => _isAppInBackground = value;

  @override
  List<LogEntry> get eventLogList => _eventLog;

  @override
  void addToEventLog(LogEntry entry) {
    _eventLog.insert(0, entry);
    if (_eventLog.length > 200) _eventLog.removeLast();
    _eventLogController.add(entry);
  }

  @override
  void addNotificationToStream(OvmsNotification notification) {
    _newNotificationController.add(notification);
  }

  @override
  void addPushNotificationToStream(OvmsNotification notification) {
    _newPushNotificationController.add(notification);
  }

  @override
  void clearEventLog() {
    _eventLog.clear();
    notifyListeners();
  }

  @override
  set activeVehicleLayoutConfig(VehicleLayoutConfig? value) {
    _activeVehicleLayoutConfig = value;
  }

  Stream<Map<String, String>> get consoleResponses => _consoleResponseController.stream;
  Stream<LogEntry> get newEventStream => _eventLogController.stream;
  Stream<OvmsNotification> get newPushNotificationStream => _newPushNotificationController.stream;
  List<OvmsNotification> get notificationsView => List.unmodifiable(notifications);
  Stream<OvmsNotification> get newNotificationStream => _newNotificationController.stream;
  int get autoReconnectAttempts => mqttService.autoReconnectAttemptsNotifier.value;
  DateTime? get lastDataUpdateTime => _lastDataUpdateTime;
  List<LogEntry> get eventLog => List.unmodifiable( _eventLog);
  /// The raw, English technical detail of the last connection failure of the
  /// transport in use. The status banner is visible only while this is
  /// non-null.
  String? get lastConnectionError =>
      isV2Mode ? v2Service.lastErrorDetail : mqttService.lastConnectionError;
  /// Like [lastConnectionError] this follows the transport: on V2 the MQTT
  /// service is idle and has nothing to report.
  MqttErrorKind? get lastConnectionErrorKind {
    if (!isV2Mode) return mqttService.lastConnectionErrorKind;
    return switch (v2Service.lastError) {
      V2ConnectionError.network => MqttErrorKind.network,
      // A V2 server closes the socket without a word for a wrong vehicle ID and
      // a wrong password alike; the settings screen names both.
      V2ConnectionError.rejected => MqttErrorKind.rejected,
      V2ConnectionError.serverAuthFailed => MqttErrorKind.rejected,
      V2ConnectionError.streamDesync => MqttErrorKind.unknown,
      V2ConnectionError.unsupportedProtection => MqttErrorKind.unknown,
      null => null,
    };
  }
  /// When the readings on screen were current, on the V2 transport; null off V2
  /// and until the login burst lands.
  ///
  /// [lastDataUpdateTime] cannot tell: the server replays its stored burst at
  /// every login, so weeks-old readings arrive *now*.
  /// [OvmsV2Connection.moduleDataAsOf] combines the burst's age (`T`) with the
  /// car's online state (`Z`).
  DateTime? get v2ModuleDataAsOf => isV2Mode ? v2Service.moduleDataAsOf : null;

  /// Whether the module itself is logged in to the V2 server, unlike
  /// [connectionStatus], which is this app's own socket. Null off V2 and until
  /// the server has said so in the login burst.
  bool? get v2CarOnline => isV2Mode ? v2Service.carOnline : null;

  List<CustomCommand> get customCommandsView => List.unmodifiable(customCommands);
  Map<int, String> get dashboardCommandSlotsView => Map.unmodifiable(dashboardCommandSlots);
  String get activePushServiceName => _notificationService.activePushServiceName;
  UpRegistrationStatus get upRegistrationStatus => _notificationService.upRegistrationStatus;
  UpRegistrationStatus get fcmRegistrationStatus => _notificationService.fcmRegistrationStatus;

  /// Clears the stored registration cache and re-runs push registration.
  Future<void> forceReregisterPush() async {
    await _notificationService.clearRegistrationCache();
    await registerForPushNotificationsIfNeeded();
  }

  OvmsDataProvider(this.mqttService, this._notificationService, this._widgetService, this.persistentClientId, this._settingsProvider,
      {OvmsV2Connection? v2Connection, MetricsCacheService? metricsCache})
      : v2Service = v2Connection ?? OvmsV2Connection(),
        _metricsCacheService = metricsCache ?? MetricsCacheService() {

    // The widgets ask which car is active at write time, so a write queued
    // before a switch does not land over the new car's keys. Both instances:
    // metrics go through the notification service's, settings through this one.
    _widgetService.activeVehicleIdSource = () => activeVehicle?.id;
    _notificationService.widgetService.activeVehicleIdSource =
        () => activeVehicle?.id;

    _initializeAsync();
    loadCustomCommands();
    loadPredefinedCommandCustomizations();
    // The stored history first, then the pushes shown while no provider was
    // running (FCM background isolate, headless UnifiedPush engine).
    loadNotifications().then((_) => importPendingNotifications());
    // iOS: a direct-APNs push shown in the foreground is only in the inbox.
    NotificationInbox.setPendingListener(importPendingNotifications);

    _notificationService.onUpMessage = (title, body, data) {
      addUnifiedPushNotification(title, body, data);
    };

    _notificationService.onPushStatusChanged = () => notifyListeners();

    _connectionStateListenerCallback = () async {
      // On the other transports MQTT is disconnected on purpose; late MQTT
      // events must not overwrite the state of the transport in use.
      if (isDirectMode || isV2Mode) return;
      OvmsMqttState previousStatus = _connectionStatus;
      _connectionStatus = mqttService.connectionStateNotifier.value;
      appLog("OvmsDataProvider: Connection state changed: $previousStatus -> $_connectionStatus");

      // Metrics are cleared only on an explicit disconnect, not on an error or
      // while reconnecting.
      if (_connectionStatus == OvmsMqttState.disconnected && previousStatus != OvmsMqttState.switchingVehicle) {
        _stopPeriodicCacheSave();

        // The disconnect of a vehicle-only reconnect (connectToServer): the
        // readings are already the incoming car's.
        if (_keepMetricsOnDisconnect) {
          appLog("OvmsDataProvider: MQTT Disconnected for a vehicle switch. Keeping the incoming car's readings.");
        } else if (!mqttService.isManuallyDisconnected) {
          // A failed connect attempt passes through this state too. Without a
          // network the readings restored from the cache are all there is to
          // show.
          appLog("OvmsDataProvider: MQTT connect failed. Keeping metrics for display. Error: ${mqttService.lastConnectionError}");
          await _saveMetricsToCacheQuietly();
        } else {
          appLog("OvmsDataProvider: MQTT Disconnected. Clearing metrics. Error: ${mqttService.lastConnectionError}");
          // The save takes its snapshot before its first await, so clear at
          // once. Clearing after the await would wipe what a newer connection
          // delivered.
          final saved = _saveMetricsToCacheQuietly();
          clearMetrics();
          _lastDataUpdateTime = null;
          await saved;
        }

        await stopActivePingAndPublishInactive(isDisconnecting: true);
      } else if (_connectionStatus == OvmsMqttState.error) {
        appLog("OvmsDataProvider: MQTT Error state. Keeping metrics for display. Error: ${mqttService.lastConnectionError}");
        // Metrics stay: stale data beats none.
        await stopActivePingAndPublishInactive(isDisconnecting: false);
      } else if (_connectionStatus == OvmsMqttState.reconnecting) {
        appLog("OvmsDataProvider: MQTT Reconnecting. Keeping metrics for display.");
        // Metrics stay here as well.
      } else if (_connectionStatus == OvmsMqttState.switchingVehicle) {
        appLog("OvmsDataProvider: MQTT Vehicle switch in progress.");
        // Handled in connectToServer.
      } else if (_connectionStatus == OvmsMqttState.backgrounded) {
        appLog("OvmsDataProvider: MQTT Backgrounded. Saving metrics to cache.");
        unawaited(_saveMetricsToCacheQuietly());
      } else if (_connectionStatus == OvmsMqttState.connected) {
        final freshConnection = previousStatus != OvmsMqttState.connected &&
            previousStatus != OvmsMqttState.switchingVehicle;
        if (freshConnection) {
            appLog("OvmsDataProvider: MQTT Connected.");

            _startPeriodicCacheSave();
        }

        // FIRST: subscribe, even on a reconnect.
        if (ovmsUsername.isNotEmpty || (activeVehicle?.customTopicPath?.isNotEmpty ?? false) ) {
          final topicsToSubscribe = generateFullTopicList();
          if (topicsToSubscribe.isNotEmpty) {
            // The broker now sends retained copies of unknown age. The status
            // line must not read them as the module's current cadence.
            resetLiveModuleTraffic();
            // Recorded before the wait for the SUBACK: a vehicle switch during
            // it swaps topics from this list, and a later write would put the
            // old car's topics over the new car's.
            _currentSubscribedTopics = topicsToSubscribe;
            await mqttService.subscribeMultipleWithAck(topicsToSubscribe);
            appLog("OvmsDataProvider: Subscribed to topics: $topicsToSubscribe");

            // SECOND: publish the active status, on a fresh connection only.
            if (previousStatus != OvmsMqttState.connected) {
              if (!_isAppInBackground) {
                await startActivePingAndPublishActive();
              } else {
                appLog("OvmsDataProvider: Reconnected while in background, ensuring inactive status.");
                await publishClientActiveStatus(false);
              }

              // THIRD: request a metric refresh. With byRequestTopic the
              // screens request what they need.
              if (_connectionStatus == OvmsMqttState.connected) {
                if (_settingsProvider.metricRefreshMethod == MetricRefreshMethod.legacy) {
                  appLog("OvmsDataProvider: Triggering full metric refresh after new connection (legacy method).");
                  unawaited(refreshMetricsForScreen(refreshAll: true).catchError((Object e) {
                    appLog('OvmsDataProvider: Metric refresh after connect failed: $e');
                  }));
                } else {
                  appLog("OvmsDataProvider: Skipping initial metric refresh (using byRequestTopic method - screens will request what they need).");
                }
              }
            }
          } else {
            appLog("OvmsDataProvider: No topics to subscribe (prefix empty).");
          }
        } else {
          appLog("OvmsDataProvider: Cannot subscribe, OVMS username or Active Vehicle not set.");
        }

        // LAST, and not awaited: two HTTP round trips and a Firebase token
        // fetch, each allowed 20 s. Subscription, active publish and readings
        // must not wait for them.
        if (freshConnection) {
          unawaited(registerForPushNotificationsIfNeeded().catchError((Object e) {
            appLog('OvmsDataProvider: Push registration failed: $e');
          }));
        }
      }
      // The provider may have been disposed during the awaits above.
      if (isDisposed) return;
      notifyListeners();
    };

    _autoReconnectAttemptsListenerCallback = () {
      notifyListeners();
    };

    mqttService.connectionStateNotifier.addListener(_connectionStateListenerCallback);
    mqttService.autoReconnectAttemptsNotifier.addListener(_autoReconnectAttemptsListenerCallback);

    _messageSubscription = mqttService.messages.listen((message) {
      if (!message.retained && _isActiveMetricTopic(message.topic)) {
        markLiveModuleTraffic();
      }
      processMessage(message.topic, message.payload);
    });

    _directStateListenerCallback = () {
      if (!isDirectMode) return;
      final previousStatus = _connectionStatus;
      _connectionStatus = directService.connectionStateNotifier.value;
      appLog("OvmsDataProvider: Direct connection state changed: $previousStatus -> $_connectionStatus");
      if (_connectionStatus == OvmsMqttState.connected && previousStatus != OvmsMqttState.connected) {
        _startPeriodicCacheSave();
      } else if (_connectionStatus == OvmsMqttState.disconnected ||
          // The link closes after a short background grace, as V2's does. Last
          // chance to write the cache before the process may be killed.
          _connectionStatus == OvmsMqttState.backgrounded) {
        _stopPeriodicCacheSave();
        unawaited(_saveMetricsToCacheQuietly());
      }
      notifyListeners();
    };
    directService.connectionStateNotifier.addListener(_directStateListenerCallback);
    _directFrameSubscription = directService.frames.listen(_handleDirectFrame);
    liveLog = ModuleLiveLog(
      frames: directService.frames,
      linkState: directService.connectionStateNotifier,
    );

    _v2StateListenerCallback = () {
      if (!isV2Mode) return;
      final previousStatus = _connectionStatus;
      _connectionStatus = v2Service.connectionStateNotifier.value;
      appLog(
          "OvmsDataProvider: V2 connection state changed: $previousStatus -> $_connectionStatus");
      if (_connectionStatus == OvmsMqttState.connected &&
          previousStatus != OvmsMqttState.connected) {
        _matchAppUnitsToV2();
        _startPeriodicCacheSave();
      } else if (_connectionStatus == OvmsMqttState.disconnected ||
          // V2 drops its socket on the way into the background. Last chance to
          // write the cache before the process may be killed.
          _connectionStatus == OvmsMqttState.backgrounded) {
        _stopPeriodicCacheSave();
        unawaited(_saveMetricsToCacheQuietly());
      }
      notifyListeners();
    };
    v2Service.connectionStateNotifier.addListener(_v2StateListenerCallback);
    _v2RecordSubscription = v2Service.records.listen(_handleV2Record);
  }

  /// Translates one V2 record into the MQTT topic space and feeds it through
  /// the regular ingest path, as [_handleDirectFrame] does.
  void _handleV2Record(V2Record record) {
    if (!isV2Mode) return;
    // The socket belongs to one vehicle, but `activeVehicle` moves on before a
    // switch reopens the connection. Such a record would be filed under the
    // *new* vehicle. `vehicleId` is null only before the first connect.
    final connectedVehicleId = v2Service.vehicleId;
    if (connectedVehicleId != null &&
        connectedVehicleId != activeVehicle?.id.toUpperCase()) {
      return;
    }
    final metricPrefix = getMetricTopicPrefix();
    if (metricPrefix.isEmpty) return;

    // On V2 the module's `units.distance` decides the display unit. Every
    // record carries its `K`/`M`, not just `S`. The setter returns at once
    // unless it changed.
    unawaited(_settingsProvider.setUnitSystemFromModule(record.distanceUnit));

    // A V2 server pushes and never sends retained values, so this is live
    // traffic.
    markLiveModuleTraffic();

    for (final reading
        in decodeV2(record.code, record.payload,
            distanceUnit: record.distanceUnit)) {
      processMessage('$metricPrefix${reading.key}', reading.value);
    }

    // `Z` and `T` describe the *car's* connection and decode to no readings, so
    // processMessage has notified nobody, although a car dropping off is
    // announced by them alone. Likewise a record with only unchanged readings
    // still moves `moduleDataAsOf` and the age shown beside "connected".
    final dataAsOf = v2Service.moduleDataAsOf;
    if (record.code == 'Z' ||
        record.code == 'T' ||
        dataAsOf != _v2NotifiedDataAsOf) {
      _v2NotifiedDataAsOf = dataAsOf;
      notifyListenersCoalesced();
    }

    // Paranoid mode makes the records unreadable to this app; say so once. Not
    // keyed on the `E` code alone: only a wrapped `EM` proves it, while the
    // server replays a stored `ET` token at every login, even after paranoid
    // mode was switched off ([OvmsV2Connection.paranoidModeDetected]).
    if (record.code == 'E' &&
        v2Service.paranoidModeDetected &&
        !_v2ParanoidReported) {
      _v2ParanoidReported = true;
      processMessage(
        '${getBaseTopicPrefix()}notify/alert/v2',
        _settingsProvider.l10n.v2ParanoidModeNotice,
      );
      return;
    }

    // Notifications arrive as 'P' with a one-character class; the firmware
    // emits `PI`, `PE` and `PA` (`ovms_server_v2.cpp:1794`, `:1824`, `:1854`).
    if (record.code == 'P' && record.payload.length > 1) {
      final type = switch (record.payload[0]) {
        'A' => 'alert',
        'E' => 'error',
        _ => 'info',
      };
      processMessage(
        '${getBaseTopicPrefix()}notify/$type/v2',
        decodeMpEncodedText(record.payload.substring(1)),
      );
    }
  }

  /// Puts the active vehicle's cached readings under the prefix of the
  /// transport now in use, and drops everything under any other.
  ///
  /// `metrics` is keyed on the **full** topic and each transport has its own
  /// prefix. Entries under another one are unreachable, and the next cache save
  /// would write them back to this vehicle's row. The restore also keeps the
  /// car from being empty until the new transport delivers.
  Future<void> _adoptCachedMetricsForTransport() async {
    final vehicle = activeVehicle;
    if (vehicle == null) return;
    final prefix = getMetricTopicPrefix();
    if (prefix.isEmpty) {
      // No prefix (cloud without an account name): nothing in the map is
      // reachable, and a cache save would write the other transport's set back.
      if (metrics.isNotEmpty) {
        metrics.clear();
        bumpMetricsRevision();
        bumpVehicleSpecificMetricsRevision();
        notifyListeners();
      }
      return;
    }

    metrics.removeWhere((topic, _) => !topic.startsWith(prefix));

    Map<String, dynamic>? cached = _readCachedVehicleMetrics(vehicle.id);
    if (cached == null) {
      try {
        final stored = await _metricsCacheService.loadMetrics(vehicle.id);
        if (stored != null && stored.metrics.isNotEmpty) {
          cached = stored.metrics;
          _cacheVehicleMetrics(vehicle.id, _deepCopyMetrics(stored.metrics));
        }
      } catch (e) {
        // An unreadable cache must not prevent a connection.
        appLog('OvmsDataProvider: cache read on transport change failed: $e');
      }
      // The vehicle or transport changed during the read: these are not its
      // readings.
      if (activeVehicle?.id != vehicle.id || getMetricTopicPrefix() != prefix) {
        return;
      }
    }
    if (cached != null) {
      _deepCopyMetrics(cached).forEach((topic, value) {
        if (!topic.startsWith(prefix)) return;
        // Never over a reading that already arrived on the new transport.
        metrics.putIfAbsent(topic, () => value);
      });
    }
    bumpMetricsRevision();
    bumpVehicleSpecificMetricsRevision();
    notifyListeners();
  }

  /// Makes [vehicle] the active one and swaps the metrics in one synchronous
  /// step. Every change of the active vehicle must go through here, or the
  /// outgoing car's readings stand under the new id and get cached there.
  ///
  /// The outgoing readings are cached in memory and on disk under their own id
  /// (the save takes its snapshot before its first await). The incoming ones
  /// come from memory at once, or from disk with the returned future. A running
  /// cache timer restarts with a full period. The same vehicle again only
  /// replaces the object.
  @override
  Future<void> adoptActiveVehicle(Vehicle vehicle) {
    // Active again, so its readings may be kept again.
    _forgottenVehicleIds.remove(vehicle.id);
    final previous = activeVehicle;
    if (previous != null && previous.id == vehicle.id) {
      activeVehicle = vehicle;
      return _adoptCachedMetricsForTransport();
    }
    final timerWasRunning = _metricsCacheSaveTimer != null;
    _stopPeriodicCacheSave();
    // Not for a deleted car, whose readings [forgetVehicleMetrics] has dropped.
    if (previous != null &&
        metrics.isNotEmpty &&
        !_forgottenVehicleIds.contains(previous.id)) {
      _cacheVehicleMetrics(previous.id, _deepCopyMetrics(metrics));
      unawaited(_saveMetricsToCacheQuietly());
    }
    activeVehicle = vehicle;
    clearMetrics();
    _lastDataUpdateTime = null;
    // Not the notification history, which is shared between vehicles.
    _eventLog.clear();
    if (timerWasRunning) _startPeriodicCacheSave();
    // Synchronous up to the disk read, so a car held in memory is on screen
    // before this returns.
    return _adoptCachedMetricsForTransport();
  }

  /// Switches to the direct WiFi transport for [vehicle]. The UI must have
  /// checked the module's identity before. [hostOverride] replaces the
  /// vehicle's AP host: the Android loopback relay (`127.0.0.1:<port>`) or the
  /// module's address in the home network.
  Future<bool> enterDirectMode(Vehicle vehicle, {String? hostOverride}) async {
    // Nothing below closes a V2 socket. Left before the switch, while
    // `activeVehicle` names the outgoing car, so exitV2Mode caches the metrics
    // under the right id; it also releases the module's unit override.
    if (isV2Mode) {
      await exitV2Mode();
    }
    if (activeVehicle == null || activeVehicle!.id != vehicle.id) {
      // From one car's link to another's: the first websocket stays open until
      // `connect` below, and its frames carry no vehicle, so they would be
      // filed under the new one. Not exitDirectMode, which would leave the WiFi
      // network just joined for this car.
      if (isDirectMode) {
        await _saveMetricsToCacheQuietly();
        directService.disconnect();
      }
      final restore = adoptActiveVehicle(vehicle);
      if (!savedVehicles.any((v) => v.id == vehicle.id)) {
        savedVehicles.add(vehicle);
        savedVehicles.sort((a, b) => a.displayName.compareTo(b.displayName));
        await saveVehiclesToPrefs();
      }
      await SharedPreferences.getInstance()
          .then((prefs) => prefs.setString('active_vehicle_id', vehicle.id));
      await loadVehicleLayoutConfig();
      await loadDashboardCommandSlots();
      await restore;
    }

    if (!isDirectMode) {
      // Mode is flipped first, so the MQTT state listener's guard keeps the
      // metrics on screen until the websocket's full dump. The serial retires a
      // cloud connect under way, whose next step would leave this mode again.
      _connectSerial++;
      await stopActivePingAndPublishInactive(isDisconnecting: true);
      _connectionMode = ConnectionMode.direct;
      _stopPeriodicCacheSave();
      if (!mqttService.isManuallyDisconnected) {
        mqttService.disconnect();
      }
      // Again: the restore above ran under the outgoing transport's prefix, not
      // `ovms/direct/<id>/`.
      await _adoptCachedMetricsForTransport();
    }

    _connectionStatus = OvmsMqttState.connecting;
    notifyListeners();

    traceLog('DIRECT', 'entering direct mode for ${vehicle.id} via '
        '${hostOverride ?? vehicle.effectiveDirectHost}');
    return directService.connect(
      host: hostOverride ?? vehicle.effectiveDirectHost,
      apiKey: vehicle.moduleApiKey,
    );
  }

  /// Forces app-side *temperature* conversion for a V2 session, keeping the
  /// user's display preference. Distance is decided by the module's `K`/`M`
  /// through `setUnitSystemFromModule`.
  ///
  /// Never undone: "as received" Fahrenheit is wrong on every transport
  /// (`display_units.dart`). Runs once connected, so a failed handshake moves
  /// no setting.
  void _matchAppUnitsToV2() {
    final settings = _settingsProvider;
    // The module cannot decide this: `units.temp` only changes what its shell
    // prints. `ovms_server_v2.cpp` never reads it and sends every temperature
    // with `AsString("0")`, i.e. in Celsius.
    final temperatureUnit = temperatureUnitFor(
        wantsFahrenheit: showsFahrenheit(settings.temperatureUnit));
    if (settings.temperatureUnit != temperatureUnit) {
      appLog('OvmsDataProvider: V2 delivers Celsius — moving the app to '
          'app-side conversion, keeping Fahrenheit.');
      settings.setTemperatureUnit(temperatureUnit);
    }
  }

  /// Switches to the OVMS V2 TCP transport for [vehicle]. V2 authenticates per
  /// vehicle, so the vehicle ID and its *server* password are passed in rather
  /// than read from the server settings.
  Future<bool> enterV2Mode({
    required Vehicle vehicle,
    required String host,
    required String serverPassword,
    int? port,
    bool useTls = false,
    bool ignoreSslErrors = false,
  }) async {
    final disconnects = _disconnectSerial;
    if (isDirectMode) {
      await exitDirectMode(reconnectCloud: false);
    }
    // Per vehicle: switching cars within V2 mode skips the teardown below, and
    // a second module in paranoid mode must be reported too.
    _v2ParanoidReported = false;
    if (!isV2Mode) {
      // Mode is flipped before disconnecting, so the MQTT state listener
      // ignores the deliberate teardown.
      _connectSerial++;
      await stopActivePingAndPublishInactive(isDisconnecting: true);
      if (disconnects != _disconnectSerial) return false;
      _connectionMode = ConnectionMode.v2;
      _stopPeriodicCacheSave();
      if (!mqttService.isManuallyDisconnected) {
        mqttService.disconnect();
      }
      // After the mode flip, so it filters on the V2 prefix.
      await _adoptCachedMetricsForTransport();
      // Disconnected meanwhile: the mode is the cloud's again, and a socket
      // opened now would have its records dropped.
      if (disconnects != _disconnectSerial) return false;
    }

    _connectionStatus = OvmsMqttState.connecting;
    notifyListeners();

    return v2Service.connect(
      host: host,
      vehicleId: vehicle.id,
      password: serverPassword,
      port: port,
      useTls: useTls,
      allowBadCertificate: ignoreSslErrors,
    );
  }

  /// Leaves the V2 transport. Does not reconnect to a broker by default, since
  /// a V2 install has none.
  @override
  Future<void> exitV2Mode({bool reconnectCloud = false}) async {
    if (!isV2Mode) return;
    _v2ParanoidReported = false;
    // Hand the unit back to the user's setting, or the last module's `K`/`M`
    // would go on dictating the display over MQTT.
    await _settingsProvider.setUnitSystemFromModule(null);
    await _saveMetricsToCacheQuietly();
    _stopPeriodicCacheSave();
    v2Service.disconnect();
    _connectionMode = ConnectionMode.cloud;
    _connectionStatus = OvmsMqttState.disconnected;
    // After the mode flip: drops the `ovms/v2/<id>/` entries, which the next
    // cache save would store beside the MQTT set, and restores the cloud
    // readings.
    await _adoptCachedMetricsForTransport();
    notifyListeners();
    if (reconnectCloud) {
      await connectFromSavedSettings();
    }
  }

  /// Leaves direct mode and (by default) reconnects to the cloud broker.
  @override
  Future<void> exitDirectMode({bool reconnectCloud = true}) async {
    if (!isDirectMode) return;
    await _saveMetricsToCacheQuietly();
    _stopPeriodicCacheSave();
    directService.disconnect();
    // Release the app-scoped WiFi network: Android otherwise keeps all app
    // traffic bound to the AP, which has no internet.
    await WifiConnectService.disconnect();
    _connectionMode = ConnectionMode.cloud;
    _connectionStatus = OvmsMqttState.disconnected;
    // As on leaving V2: nothing under the direct prefix may stay in the map.
    await _adoptCachedMetricsForTransport();
    notifyListeners();
    if (reconnectCloud) {
      await connectFromSavedSettings();
    }
  }

  /// Translates a websocket frame from the module into the MQTT topic space and
  /// feeds it through the regular ingest path.
  void _handleDirectFrame(Map<String, dynamic> frame) {
    if (!isDirectMode) return;
    final basePrefix = getBaseTopicPrefix();
    if (basePrefix.isEmpty) return;

    final metricsFrame = frame['metrics'];
    if (metricsFrame is Map) {
      final metricPrefix = getMetricTopicPrefix();
      metricsFrame.forEach((name, value) {
        if (name is! String || name.isEmpty) return;
        // The websocket dump includes never-set (empty) metrics, which the
        // cloud never delivers. Menus and detail screens key off metric
        // presence, so skip them.
        final payload = DirectConnectionService.payloadStringOf(value);
        if (payload.isEmpty) return;
        processMessage(
          '$metricPrefix${DirectConnectionService.metricNameToTopicSuffix(name)}',
          payload,
        );
      });
      return;
    }

    final event = frame['event'];
    if (event is String && event.isNotEmpty) {
      processMessage(getEventTopic(), event);
      return;
    }

    final notify = frame['notify'];
    if (notify is Map) {
      final type = notify['type']?.toString() ?? 'info';
      final subtype = notify['subtype']?.toString() ?? '';
      final value = notify['value']?.toString() ?? '';
      // 'data'/'stream' types are filtered inside processMessage, same as MQTT.
      processMessage('${basePrefix}notify/$type/$subtype', value);
      return;
    }
    // 'log' frames go to [liveLog], which listens to the same stream; 'units'
    // frames are not used.
  }

  /// Loads the vehicle list, the history and the active vehicle's cached
  /// readings. The metric cache has its own `try`: if its database fails, the
  /// vehicle list must still load, or the next save would replace every stored
  /// vehicle.
  Future<void> _initializeAsync() async {
    try {
      try {
        await _metricsCacheService.initialize();
      } catch (e) {
        // Later reads and writes try again and fail quietly.
        appLog('OvmsDataProvider: Metric cache unavailable, starting without it: $e');
      }

      // Loads the active vehicle's layout as well.
      await loadOvmsUsernameAndVehicles();

      if (activeVehicle != null) {
        await loadDashboardCommandSlots();
        // Only what is under the starting prefix goes into the map; the full
        // set goes to the in-memory cache for a later transport change.
        await _adoptCachedMetricsForTransport();
        appLog('OvmsDataProvider: Loaded cached metrics for ${activeVehicle?.id}');
      }
      // Whoever waits on initialization expects the stored list, and
      // notifications added earlier wait for it.
      await historyLoaded;
    } catch (e) {
      appLog('OvmsDataProvider: Error during async initialization: $e');
    } finally {
      _isInitialized = true;
      if (!_initializationCompleter.isCompleted) {
        _initializationCompleter.complete();
      }
      appLog('OvmsDataProvider: Initialization complete (${savedVehicles.length} vehicles)');
    }
  }

  /// Metrics revision at the last completed cache save, per vehicle, so the 30
  /// s timer does not rewrite an unchanged snapshot of a parked car.
  final Map<String, int> _cachedMetricsRevision = {};

  /// Writes the metric cache and never lets a failure reach the caller: a
  /// database that will not open must not abort a transport exit or a vehicle
  /// switch, nor surface as an unhandled async error.
  Future<void> _saveMetricsToCacheQuietly() async {
    if (activeVehicle == null || metrics.isEmpty) return;
    try {
      await saveMetricsToCache();
    } catch (e) {
      appLog('OvmsDataProvider: cache save on transport exit failed: $e');
    }
  }

  Future<void> saveMetricsToCache() async {
    final vehicle = activeVehicle;
    if (vehicle == null || metrics.isEmpty) return;
    if (_forgottenVehicleIds.contains(vehicle.id)) return;
    final vehicleId = vehicle.id;
    final revision = metricsRevision;

    if (_cachedMetricsRevision[vehicleId] == revision) {
      return;
    }

    // Vehicle, readings and revision are taken together before the first await:
    // a switch or disconnect may change the map while the database opens, and
    // readings arriving during the write must not count as saved. A shallow
    // copy suffices, since values are replaced, never mutated.
    final snapshot = Map<String, dynamic>.of(metrics);
    final prefs = await SharedPreferences.getInstance();
    // Deleted while the preferences were read.
    if (_forgottenVehicleIds.contains(vehicleId)) return;
    final saved = await _metricsCacheService.saveMetrics(
      vehicleId,
      snapshot,
      server: prefs.getString('mqtt_server'),
      username: prefs.getString('ovms_username'),
    );
    // Record only a write that happened: a parked car's revision never moves
    // again, so a failed insert would never be retried.
    if (!saved) return;
    _cachedMetricsRevision[vehicleId] = revision;
    appLog('OvmsDataProvider: [$vehicleId] Periodic cache save (${snapshot.length} metrics)');
  }

  /// Vehicles deleted in this run, whose readings must not be written until the
  /// same id is made active again.
  final Set<String> _forgottenVehicleIds = {};

  /// Drops everything cached for a deleted [vehicleId]: the in-memory copy, the
  /// row on disk and the save bookkeeping. A car re-added under that id must
  /// not get the old position and readings.
  @override
  Future<void> forgetVehicleMetrics(String vehicleId) async {
    _forgottenVehicleIds.add(vehicleId);
    _vehicleMetricsCache.remove(vehicleId);
    _cachedMetricsRevision.remove(vehicleId);
    try {
      await _metricsCacheService.clearCache(vehicleId);
    } catch (e) {
      appLog('OvmsDataProvider: cache clear for a deleted vehicle failed: $e');
    }
  }

  void _startPeriodicCacheSave() {
    _metricsCacheSaveTimer?.cancel();

    _metricsCacheSaveTimer = Timer.periodic(_metricsCacheSaveInterval, (_) {
      if (_connectionStatus == OvmsMqttState.connected && metrics.length >= _minMetricsForCache) {
        unawaited(_saveMetricsToCacheQuietly());
      }
    });
    appLog('OvmsDataProvider: Started periodic cache save timer (every ${_metricsCacheSaveInterval.inSeconds}s)');
  }

  void _stopPeriodicCacheSave() {
    _metricsCacheSaveTimer?.cancel();
    _metricsCacheSaveTimer = null;
  }

  @override
  String getDashboardCommandSlotsPrefsKey() {
    if (activeVehicle == null) return '';
    return '${prefsKeyDashboardCommandSlotsBase}_${activeVehicle!.id}';
  }

  /// Counts layout loads, so one overtaken by a newer load (vehicle switch,
  /// edit) is not applied over it.
  int _layoutLoadSerial = 0;

  @override
  Future<void> loadVehicleLayoutConfig() async {
    final serial = ++_layoutLoadSerial;
    final vehicle = activeVehicle;
    if (vehicle == null) {
      _activeVehicleLayoutConfig = null;
      notifyListeners();
      return;
    }

    if (vehicle.customLayoutConfig != null) {
      _activeVehicleLayoutConfig = vehicle.customLayoutConfig;
      appLog("Loaded custom layout config for ${vehicle.id}");
      notifyListeners();
      return;
    }

    // Checked after the asset reads, during which a newer load may have applied
    // its own layout.
    bool superseded() =>
        serial != _layoutLoadSerial || activeVehicle?.id != vehicle.id;

    VehicleLayoutConfig config;
    final String path = vehicle.getLayoutConfigPath();
    try {
      appLog("Attempting to load layout config from: $path");
      final String jsonString = await rootBundle.loadString(path);
      if (superseded()) return;
      final Map<String, dynamic> jsonMap = jsonDecode(jsonString) as Map<String, dynamic>;
      config = VehicleLayoutConfig.fromJson(jsonMap);
      appLog("Loaded layout config for ${vehicle.modelKey ?? vehicle.id} from $path");
    } catch (e) {
      if (superseded()) return;
      appLog("Error loading layout config for ${vehicle.modelKey ?? vehicle.id} from $path: $e. Trying default.");
      try {
        final String jsonString = await rootBundle.loadString('assets/vehicle_configs/default_layout.json');
        if (superseded()) return;
        final Map<String, dynamic> jsonMap = jsonDecode(jsonString) as Map<String, dynamic>;
        config = VehicleLayoutConfig.fromJson(jsonMap);
        appLog("Loaded default layout config.");
      } catch (e2) {
        if (superseded()) return;
        appLog("Error loading default layout config: $e2");
        config = VehicleLayoutConfig();
      }
    }
    _activeVehicleLayoutConfig = config;
    notifyListeners();
  }

  Future<void> initialConnectFromPrefs() async {
    if (_connectionStatus == OvmsMqttState.connected || _connectionStatus == OvmsMqttState.connecting) {
      return;
    }
    await connectFromSavedSettings();
  }

  Future<void> reconnect() async {
    await connectFromSavedSettings();
  }

  @override
  Future<void> connectFromSavedSettings() async {
    final disconnects = _disconnectSerial;
    bool disconnected() {
      if (disconnects == _disconnectSerial) return false;
      appLog("Connect from saved settings dropped: disconnected meanwhile.");
      return true;
    }

    final prefs = await SharedPreferences.getInstance();
    final server = prefs.getString('mqtt_server');

    if (server == null || server.isEmpty || savedVehicles.isEmpty) {
      appLog("Cannot connect from saved settings: server or vehicle list is empty.");
      return;
    }

    // V2 authenticates per vehicle: the credential comes from the vehicle, not
    // from the global API key.
    if (ServerProfile.kind.value == ServerKind.v2) {
      unawaited(widgetService.dropWidgetAPIConfig());
      final vehicle = activeVehicle;
      if (vehicle == null) {
        appLog("Cannot connect to V2 server: no active vehicle.");
        return;
      }
      final v2Password = await SecureCredentialStore.readV2Password(vehicle.id);
      if (disconnected()) return;
      // A newer switch may have made another car active during the read; its
      // own connect logs that one in.
      if (activeVehicle?.id != vehicle.id) {
        appLog("Connect for ${vehicle.id} superseded by a vehicle switch.");
        return;
      }
      if (v2Password == null) {
        appLog("Cannot connect to V2 server: no password stored for ${vehicle.id}.");
        _connectionStatus = OvmsMqttState.error;
        notifyListeners();
        return;
      }
      // A vehicle may name its own V2 server, since V2 authenticates the
      // vehicle and not an account. Unset means the configured one.
      final host = vehicle.hasV2ServerOverride ? vehicle.v2Host!.trim() : server;
      final useTls = vehicle.v2UseTls ?? (prefs.getBool('mqtt_use_tls') ?? false);
      // With its own host but no port, use the protocol default for the TLS
      // setting: the configured port belongs to a different machine.
      final port = vehicle.v2Port ??
          (vehicle.hasV2ServerOverride ? null : prefs.getInt('mqtt_port'));
      // The certificate exemption covers only the host it was granted for.
      // Inherited by a vehicle's own V2 host, it would let anyone on the path
      // collect the handshake digest of the vehicle password.
      final exemptHost = storedCertificateExemptHost(prefs);
      final ignoreSslErrors = vehicle.hasV2ServerOverride
          ? exemptHost != null && exemptHost == host.toLowerCase()
          : (prefs.getBool('mqtt_ignore_ssl_errors') ?? false);
      await enterV2Mode(
        vehicle: vehicle,
        host: host,
        serverPassword: v2Password,
        port: port,
        useTls: useTls,
        ignoreSslErrors: ignoreSslErrors,
      );
      return;
    }

    final port = prefs.getInt('mqtt_port');
    final mqttBrokerUsername = prefs.getString('mqtt_username');
    final password = await SecureCredentialStore.readApiKey();
    if (disconnected()) return;
    final ovmsUsernameForTopic = prefs.getString('ovms_username') ?? '';
    final useTLS = prefs.getBool('mqtt_use_tls') ?? false;
    final ignoreSslErrors = prefs.getBool('mqtt_ignore_ssl_errors') ?? false;

    if (port != null &&
        (ovmsUsernameForTopic.isNotEmpty || (activeVehicle?.customTopicPath?.isNotEmpty ?? false)) &&
        activeVehicle != null) {

      await connectToServer(
        server: server,
        port: port,
        username: mqttBrokerUsername,
        password: password,
        ovmsUsername: ovmsUsernameForTopic,
        ovmsVehicleId: activeVehicle!.id,
        useTLS: useTLS,
        ignoreSslErrors: ignoreSslErrors,
      );
    } else {
        appLog("Cannot connect from saved settings: connection parameters incomplete.");
    }
  }

  /// Whether [topic] is a metric of the active vehicle. Only those tighten the
  /// status line's staleness window, not another car's widget metrics,
  /// notifications or command responses on the same connection.
  bool _isActiveMetricTopic(String topic) {
    final prefix = getMetricTopicPrefix();
    return prefix.isNotEmpty && topic.startsWith(prefix);
  }

  /// Base topic prefix of the connection being left. On a vehicle switch
  /// `activeVehicle` is already the new car, so it is rebuilt from the current
  /// connection's parameters. Same precedence as `_computeBaseTopicPrefix`: a
  /// custom topic path wins.
  String previousBaseTopicPrefix() =>
      baseTopicPrefixForParams(_currentConnectionParams);

  /// The pure half of [previousBaseTopicPrefix], testable without a broker.
  static String baseTopicPrefixForParams(Map<String, dynamic> params) {
    final custom = params['custom_topic_path'] as String?;
    if (custom != null && custom.isNotEmpty) {
      return custom.endsWith('/') ? custom : '$custom/';
    }
    final username = params['ovms_username'] as String?;
    final vehicleId = params['ovms_vehicle_id'] as String?;
    if (username == null || username.isEmpty || vehicleId == null || vehicleId.isEmpty) {
      return '';
    }
    return 'ovms/$username/$vehicleId/';
  }

  /// Runs [body] after every topic swap started before it. A swap takes several
  /// broker round trips between reading the old topic list and recording the
  /// new one; interleaved, two would leave the first car's topics subscribed.
  Future<T> _serialiseTopicSwap<T>(Future<T> Function() body) {
    _topicSwapsPending++;
    final run = _topicSwapTail.then((_) => body());
    _topicSwapTail = run.then<void>((_) {}, onError: (Object _) {}).whenComplete(
        () => _topicSwapsPending--);
    return run;
  }

  /// Whether a newer connect has superseded the one numbered [serial], and does
  /// the work for the vehicle active now.
  bool _connectSuperseded(int serial, String vehicleId) {
    if (serial == _connectSerial) return false;
    appLog("OvmsDataProvider: Connect for $vehicleId superseded by a newer one.");
    return true;
  }

  Future<bool> connectToServer({
    required String server,
    required int port,
    String? username,
    String? password,
    required String ovmsUsername,
    required String ovmsVehicleId,
    required bool useTLS,
    bool ignoreSslErrors = false,
  }) async {
    // Taken before the first await and checked after each: a vehicle switch
    // does not wait for the previous connect, so two can run side by side. The
    // newer wins; the older must not write its vehicle to the preferences, swap
    // topics or sign on. The MQTT service retires the older socket by its own
    // generation.
    final serial = ++_connectSerial;
    // Vehicle switches, server changes and manual reconnects all come through
    // here, and a cloud connect leaves direct mode first.
    if (isDirectMode) {
      await exitDirectMode(reconnectCloud: false);
    }
    if (isV2Mode) {
      await exitV2Mode(reconnectCloud: false);
    }
    if (_connectSuperseded(serial, ovmsVehicleId)) return false;
    // A topic swap commits its vehicle's parameters and topics only when it
    // ends. Read earlier (A→B→A), they still name A: this connect would find
    // nothing to change, and the swap would then subscribe B's topics under A.
    //
    // Waited for only while a swap is pending, so otherwise the decision falls
    // in the calling step. A vehicle switch during the wait makes
    // [ovmsVehicleId] stale; it connects for its own car, so this one stops.
    if (_topicSwapsPending > 0) {
      final activeBefore = activeVehicle?.id;
      await _topicSwapTail;
      if (_connectSuperseded(serial, ovmsVehicleId)) return false;
      if (activeVehicle?.id != activeBefore) {
        appLog("OvmsDataProvider: Connect for $ovmsVehicleId superseded by a vehicle switch.");
        return false;
      }
    }
    this.ovmsUsername = ovmsUsername;
    // A failed attempt keeps the readings, so another account's may still be
    // here: unreachable under this prefix, but saved into the car's cache row.
    final metricPrefix = getMetricTopicPrefix();
    if (metricPrefix.isNotEmpty &&
        metrics.keys.any((topic) => !topic.startsWith(metricPrefix))) {
      metrics.removeWhere((topic, _) => !topic.startsWith(metricPrefix));
      bumpMetricsRevision();
      bumpVehicleSpecificMetricsRevision();
    }

    final bool isDiscoveryConnect = ovmsVehicleId == 'discovery' || ovmsVehicleId == 'setup';

    final String? newCustomTopicPath = isDiscoveryConnect ? null : activeVehicle?.customTopicPath;

    final newConnectionParams = {
      'server': server,
      'port': port,
      'mqtt_broker_username': username,
      'useTLS': useTLS,
      'ignoreSslErrors': ignoreSslErrors,
      'ovms_username': this.ovmsUsername,
      'ovms_vehicle_id': ovmsVehicleId,
      'custom_topic_path': newCustomTopicPath,
    };

    bool significantChange = !mapEquals(_currentConnectionParams, newConnectionParams);

    // Entering or leaving discovery mode always needs a full disconnect.
    final String? oldVehicleId = _currentConnectionParams['ovms_vehicle_id'] as String?;
    final bool wasDiscoveryMode = oldVehicleId == 'discovery' || oldVehicleId == 'setup';
    final bool isDiscoveryModeNow = isDiscoveryConnect;
    final bool switchingDiscoveryMode = wasDiscoveryMode != isDiscoveryModeNow;

    // If ONLY the vehicle changed (same server and username), topics can be
    // swapped without disconnecting.
    final bool onlyVehicleChanged = significantChange &&
        _currentConnectionParams['server'] == server &&
        _currentConnectionParams['port'] == port &&
        _currentConnectionParams['mqtt_broker_username'] == username &&
        _currentConnectionParams['useTLS'] == useTLS &&
        _currentConnectionParams['ovms_username'] == this.ovmsUsername &&
        _currentConnectionParams['ovms_vehicle_id'] != ovmsVehicleId &&
        !switchingDiscoveryMode;

    final bool isFastSwitch = onlyVehicleChanged && _connectionStatus == OvmsMqttState.connected;

    // A fast switch changes activeVehicle itself, further down.
    if (!isFastSwitch && !isDiscoveryConnect && (activeVehicle == null || activeVehicle!.id != ovmsVehicleId)) {
      final vehicleToSetActive = savedVehicles.firstWhere(
          (v) => v.id == ovmsVehicleId,
          orElse: () => Vehicle(id: ovmsVehicleId));
      // Caches the outgoing car's readings and restores the incoming car's in
      // the same step.
      final restore = adoptActiveVehicle(vehicleToSetActive);
      if (!savedVehicles.any((v) => v.id == ovmsVehicleId)) {
        savedVehicles.add(vehicleToSetActive);
         savedVehicles.sort((a,b) => a.displayName.compareTo(b.displayName));
         await saveVehiclesToPrefs();
      }
      await SharedPreferences.getInstance().then((prefs) => prefs.setString('active_vehicle_id', ovmsVehicleId));
      await loadVehicleLayoutConfig();
      await loadDashboardCommandSlots();
      await restore;
      appLog("OvmsDataProvider: Switched to $ovmsVehicleId with ${metrics.length} cached metrics");
      notifyListeners();
    } else if(isDiscoveryConnect) {
      activeVehicle = null;
    }
    if (_connectSuperseded(serial, ovmsVehicleId)) return false;

    if ((significantChange || switchingDiscoveryMode) && (_connectionStatus == OvmsMqttState.connected || _connectionStatus == OvmsMqttState.connecting)) {
      if (onlyVehicleChanged && _connectionStatus == OvmsMqttState.connected) {
        appLog("OvmsDataProvider: Only vehicle changed ($oldVehicleId → $ovmsVehicleId). Swapping topics without disconnect.");

        // A no-op when setActiveVehicle has made the switch already; called
        // directly, it caches the outgoing car's readings under its own id.
        // Messages still in flight are ignored from here on, as the metric
        // prefix is the new car's.
        final vehicleToSetActive = savedVehicles.firstWhere(
            (v) => v.id == ovmsVehicleId,
            orElse: () => Vehicle(id: ovmsVehicleId));
        final restore = adoptActiveVehicle(vehicleToSetActive);
        if (!savedVehicles.any((v) => v.id == ovmsVehicleId)) {
          savedVehicles.add(vehicleToSetActive);
          savedVehicles.sort((a,b) => a.displayName.compareTo(b.displayName));
          await saveVehiclesToPrefs();
        }
        if (_connectSuperseded(serial, ovmsVehicleId)) return false;
        await SharedPreferences.getInstance().then((prefs) => prefs.setString('active_vehicle_id', ovmsVehicleId));
        await loadVehicleLayoutConfig();
        await loadDashboardCommandSlots();

        // One swap at a time ([_serialiseTopicSwap]). A connect superseded
        // while waiting skips it. One superseded mid-swap must finish: the
        // newer connect waits for it and swaps from what it committed, while
        // old parameters over an emptied subscription would tell it there is
        // nothing to change.
        final swapped = await _serialiseTopicSwap<bool>(() async {
          if (_connectSuperseded(serial, ovmsVehicleId)) return false;

          activePingTimer?.cancel();

          // Sign off the old vehicle.
          final oldBaseTopic = previousBaseTopicPrefix();
          if (oldBaseTopic.isNotEmpty) {
            final oldActiveTopic = '${oldBaseTopic}client/$persistentClientId/active';
            appLog("OvmsDataProvider: Publishing inactive for old vehicle ${_currentConnectionParams['ovms_vehicle_id']} on $oldActiveTopic");
            mqttService.publish(oldActiveTopic, '0', retain: false);
            // No delay needed: UNSUBACK sequencing flushes this publish before
            // the broker processes the unsubscribe.
          }

          final oldTopics = List<String>.from(_currentSubscribedTopics);
          final newTopics = generateFullTopicList();

          // Unsubscribe first, to prevent late messages (batch: 1 RTT).
          if (oldTopics.isNotEmpty) {
            await mqttService.unsubscribeMultipleWithAck(oldTopics);
            _currentSubscribedTopics = [];
            appLog("OvmsDataProvider: Unsubscribed from old vehicle topics");
          }

          // The new car's cached readings; only an evicted vehicle still waits
          // for SQLite.
          await restore;
          appLog("OvmsDataProvider: [$ovmsVehicleId] ${metrics.length} cached metrics on screen");

          _currentConnectionParams = newConnectionParams;

          // Show the cached data now.
          notifyListeners();

          // Batch: 1 RTT. Recorded even if a newer connect has started, since
          // that one unsubscribes from this list.
          if (newTopics.isNotEmpty) {
            // The new car's retained burst follows, and the previous car's
            // traffic says nothing about this one's cadence.
            resetLiveModuleTraffic();
            await mqttService.subscribeMultipleWithAck(newTopics);
            _currentSubscribedTopics = newTopics;
            appLog("OvmsDataProvider: Subscribed to new vehicle topics");
          }
          return true;
        });
        if (!swapped) return false;
        // Superseded mid-swap, this car's parameters and topics are still
        // committed. A newer connect for the same car then finds nothing to
        // change and signs nothing on, so this one must, as long as its car is
        // active.
        if (serial != _connectSerial && activeVehicle?.id != ovmsVehicleId) {
          appLog("OvmsDataProvider: Connect for $ovmsVehicleId superseded by a newer one.");
          return false;
        }

        await startActivePingAndPublishActive();

        // Push subscriptions are per vehicle and device, and the connect path
        // registers only on the transition *into* `connected`, which a fast
        // switch never makes. Not awaited: two HTTP round trips with a 20 s
        // timeout each.
        unawaited(registerForPushNotificationsIfNeeded().catchError((Object e) {
          appLog('OvmsDataProvider: Push registration failed: $e');
        }));

        _startPeriodicCacheSave();

        // With byRequestTopic the screens request what they need.
        if (_connectionStatus == OvmsMqttState.connected) {
          if (_settingsProvider.metricRefreshMethod == MetricRefreshMethod.legacy) {
            appLog("OvmsDataProvider: Triggering full metric refresh after vehicle switch (legacy method).");
            unawaited(refreshMetricsForScreen(refreshAll: true).catchError((Object e) {
              appLog('OvmsDataProvider: Metric refresh after vehicle switch failed: $e');
            }));
          } else {
            appLog("OvmsDataProvider: Skipping initial metric refresh after vehicle switch (using byRequestTopic method - screens will request what they need).");
          }
        }

        return true;

      } else {
        appLog("OvmsDataProvider: Connection parameters changed (significant=$significantChange, switchingDiscovery=$switchingDiscoveryMode). Disconnecting first.");

        final String oldBaseTopic =
            wasDiscoveryMode ? '' : previousBaseTopicPrefix();

        if (oldBaseTopic.isNotEmpty) {
            final activeTopic = '${oldBaseTopic}client/$persistentClientId/active';
            appLog("OvmsDataProvider (connectToServer): Publishing inactive for old vehicle $oldVehicleId on topic $activeTopic due to connection change.");
            mqttService.publish(activeTopic, '0', retain: false);
        }

        // On a vehicle change alone the readings stay: the incoming car's were
        // adopted with it. The flag tells the state listener, which runs
        // synchronously inside disconnect() and would otherwise clear them.
        _keepMetricsOnDisconnect = onlyVehicleChanged;
        try {
          mqttService.disconnect();
        } finally {
          _keepMetricsOnDisconnect = false;
        }
        if (!onlyVehicleChanged) {
          clearMetrics();
          _lastDataUpdateTime = null;
        }
      }
    }

    _currentConnectionParams = newConnectionParams;

    if ((this.ovmsUsername.isEmpty && !(activeVehicle?.customTopicPath?.isNotEmpty ?? false)) || (isDiscoveryConnect && this.ovmsUsername.isEmpty)) {
      appLog("OvmsDataProvider: OVMS username is empty, and no custom topic path is set. Cannot connect.");
      if (_connectionStatus != OvmsMqttState.disconnected) {
          mqttService.disconnect();
      } else {
          await stopActivePingAndPublishInactive(isDisconnecting: true);
          clearMetrics();
          _lastDataUpdateTime = null;
      }
      return false;
    }
    appLog("OvmsDataProvider: Attempting to connect with OVMS User: ${this.ovmsUsername}, Vehicle: $ovmsVehicleId, App Client ID: $persistentClientId, Ignore SSL: $ignoreSslErrors");
    // The will signs the app off when the process is killed or the socket dies
    // without a DISCONNECT. activeVehicle is already the vehicle being
    // connected for.
    //
    // It is part of the CONNECT packet, so after a fast vehicle switch it still
    // names the previous vehicle: the new one then gets no sign-off, never a
    // wrong one, since the switch itself publishes active=0 for the old
    // vehicle.
    final baseTopic = getBaseTopicPrefix();
    final willTopic = (isDiscoveryConnect || baseTopic.isEmpty)
        ? null
        : '${baseTopic}client/$persistentClientId/active';

    return await mqttService.connect(
      server: server,
      port: port,
      username: username,
      password: password,
      useTLS: useTLS,
      ignoreSslErrors: ignoreSslErrors,
      ovmsUsername: this.ovmsUsername,
      vehicleId: ovmsVehicleId,
      willTopic: willTopic,
    );
  }

  Future<void> disconnectFromServer() async {
    // A connect still in an await must not reopen what the user has just
    // closed.
    _connectSerial++;
    _disconnectSerial++;
    // A V2 session is its own TCP socket, which the MQTT disconnect below would
    // not close.
    if (isV2Mode) {
      await exitV2Mode();
      return;
    }
    // Must precede the disconnect.
    await stopActivePingAndPublishInactive(isDisconnecting: true);
    mqttService.disconnect();
  }

  /// The vehicle ids a plain broker knows under the user's name.
  ///
  /// Only listens: modules publish `m/version` retained, so the broker answers
  /// for an offline car too, and the active vehicle's topics stay in use.
  Future<Set<String>> discoverVehicles() async {
    final completer = Completer<Set<String>>();
    if (isDirectMode || isV2Mode) {
      // Neither transport can enumerate vehicles: direct mode talks to one
      // module, a V2 login is for one vehicle.
      appLog("Cannot discover vehicles on this transport.");
      completer.complete({});
      return completer.future;
    }
    if (connectionStatus != OvmsMqttState.connected) {
      appLog("Cannot discover vehicles, not connected.");
      completer.complete({});
      return completer.future;
    }
    if (_isDiscoveringVehicles) {
      appLog("Vehicle discovery already in progress.");
      completer.complete({});
      return completer.future;
    }

    final discoveryTopic = 'ovms/$ovmsUsername/+/metric/m/version';
    appLog("Starting vehicle discovery on topic: $discoveryTopic");

    _isDiscoveringVehicles = true;
    _discoveredVehicleIds.clear();
    notifyListeners();

    mqttService.subscribe(discoveryTopic);

    _discoveryTimer = Timer(const Duration(seconds: 7), () async {
      appLog("Vehicle discovery period finished.");
      mqttService.unsubscribe(discoveryTopic);
      _isDiscoveringVehicles = false;

      final Set<String> newVehicleIds = _discoveredVehicleIds.toSet();
      _discoveredVehicleIds.clear();

      notifyListeners();
      completer.complete(newVehicleIds);
    });

    return completer.future;
  }
  
  Future<void> requestMetricsUpdateViaRequestTopic({List<String>? specificMetrics, String? pattern}) async {
    // The websocket pushes a full dump on connect and then deltas every ~250
    // ms.
    if (isDirectMode) return;
    // V2 has no way to ask for a resend: the module sends on its own 60-second
    // cadence and the server replays the stored state on login.
    if (isV2Mode) return;
    if (_connectionStatus != OvmsMqttState.connected) {
      appLog("OvmsDataProvider: Cannot request metrics (request topic), MQTT not connected.");
      return;
    }

    final requestTopic = "${getRequestTopicPrefix()}metric";
    if (!requestTopic.endsWith("/request/metric")) {
         appLog("OvmsDataProvider: Cannot request metrics (request topic), base topic prefix is invalid.");
         return;
    }

    if (specificMetrics != null && specificMetrics.isNotEmpty) {
        appLog("OvmsDataProvider: Requesting ${specificMetrics.length} specific metric(s) via request topic.");
        for (String metricNameSlash in specificMetrics) {
            String metricNameDot = metricNameSlash.replaceAll('/', '.');
            appLog("  -> Requesting: $metricNameDot on $requestTopic");
            mqttService.publish(requestTopic, metricNameDot);
            await Future.delayed(const Duration(milliseconds: 50));
        }
    } else if (pattern != null && pattern.isNotEmpty) {
        String patternDot = pattern.replaceAll('/', '.');
        appLog("OvmsDataProvider: Requesting metric update with pattern: $patternDot on $requestTopic");
        mqttService.publish(requestTopic, patternDot);
    } else {
        appLog("OvmsDataProvider: Requesting ALL metric updates ('*') on $requestTopic");
        mqttService.publish(requestTopic, "*");
    }
  }

  Future<void> triggerMetricsRefreshCommand({bool refreshAll = false}) async {
    if (isDirectMode) return;
    // `server v3 update` is a V3 command; a V2 module would answer
    // "unsupported".
    if (isV2Mode) return;
    if (_connectionStatus != OvmsMqttState.connected) {
      appLog("OvmsDataProvider: Cannot trigger metrics refresh command, MQTT not connected.");
      return;
    }
    String command = refreshAll ? "server v3 update all" : "server v3 update modified";
    appLog("OvmsDataProvider: Triggering metrics refresh via command: '$command'");
    await sendCommand(command, customRequestId: "trigger_refresh_${refreshAll ? 'all' : 'modified'}");
  }

  Future<void> refreshMetricsForScreen({List<String>? specificMetrics, List<String>? patterns, bool refreshAll = false}) async {
    if (isDirectMode) return;
    if (isV2Mode) return;
    if (_connectionStatus != OvmsMqttState.connected) {
      appLog("OvmsDataProvider: Cannot refresh metrics, MQTT not connected.");
      return;
    }

    if (_settingsProvider.metricRefreshMethod == MetricRefreshMethod.byRequestTopic) {
      if (refreshAll) {
        await requestMetricsUpdateViaRequestTopic(pattern: "v.*"); 
        return;
      }
      final bool hasSpecificMetrics = specificMetrics != null && specificMetrics.isNotEmpty;
      final bool hasPatterns = patterns != null && patterns.isNotEmpty;
      if (hasSpecificMetrics) await requestMetricsUpdateViaRequestTopic(specificMetrics: specificMetrics);
      if (hasPatterns) {
        for (var pattern in patterns) {
          await requestMetricsUpdateViaRequestTopic(pattern: pattern);
          await Future.delayed(const Duration(milliseconds: 25));
        }
      }
      if (!hasSpecificMetrics && !hasPatterns) {
        appLog("OvmsDataProvider: Generic refresh called with byRequestTopic method. Requesting v.*");
        await requestMetricsUpdateViaRequestTopic(pattern: "v.*");
      }
    } else {
      await triggerMetricsRefreshCommand(refreshAll: refreshAll);
    }
  }

  /// How long a reply is waited for unless the caller says otherwise.
  static const Duration defaultCommandTimeout = Duration(seconds: 15);

  /// Answers [requestId] with a reply the module never gave (timeout, failed
  /// link), marked with [kSyntheticReplyKey] so callers don't read it as
  /// success. The console shows the text.
  void _completeSynthetic(
      String requestId, String command, String text, String reason) {
    if (!_activeCommandRequests.containsKey(requestId)) return;
    _activeCommandRequests.remove(requestId);
    _consoleResponseController.add({
      'requestId': requestId,
      'command': command,
      'response': text,
      kSyntheticReplyKey: reason,
    });
  }

  /// [pin] is the PIN the caller appended to [command]. Passed so the log lines
  /// carry its length and not its digits ([redactShellCommand]).
  @override
  Future<String?> sendCommand(String command,
      {String? customRequestId, Duration? timeout, String? pin}) async {
    // After this window the reply is dropped as expired. Slow commands pass a
    // longer one (`ota status` fetches over the module's uplink; a modem DNS
    // timeout alone is 14 s). On V2 the floor is `kV2CommandTimeout`, since the
    // server abandons after 20 s; the command channel's timer has the same
    // floor.
    final replyWindow = timeout ?? defaultCommandTimeout;
    // Log only this: a `config set` may carry a SIM PIN, APN or wifi password,
    // and the log can be exported from a release build.
    final logged = redactShellCommand(command, pin: pin);
    // A line break ends the command on the module (web shell and line editor
    // alike), so the text could carry a second command that no dialog showed
    // and no redaction saw. Refused on every transport; the PIN is part of the
    // text.
    if (containsShellControlCharacter(command) ||
        (pin != null && containsShellControlCharacter(pin))) {
      // Not the text: the redaction reads its first line only.
      appLog("OvmsDataProvider: Refused a command containing a control character (${command.length} chars).");
      _consoleResponseController.add({
        'requestId': 'error_control_character',
        'command': command,
        'response': 'Error: Command contains a control character and was not sent.',
      });
      return null;
    }
    if (_connectionStatus != OvmsMqttState.connected) {
      appLog("OvmsDataProvider: Cannot send command, MQTT not connected.");
      _consoleResponseController.add({'requestId': 'error_no_connection', 'command': command, 'response': 'Error: Not connected.'});
      return null;
    }

    if (isDirectMode) {
      final perCommandRequestId = customRequestId ?? uuid.v4();
      _activeCommandRequests[perCommandRequestId] = command;
      // The HTTP response is fed back through processMessage on a synthetic
      // response topic, which reuses the regular command correlation.
      final responseTopic = '${getBaseTopicPrefix()}client/$persistentClientId/response/$perCommandRequestId';
      appLog("OvmsDataProvider: Sending direct command '$logged' (ID: $perCommandRequestId) via /api/execute");
      // Pick up module password edits made since the connection was opened.
      directService.updateApiKey(activeVehicle?.moduleApiKey);
      unawaited(directService.executeCommand(command, timeout: replyWindow).then((text) {
        processMessage(responseTopic, text.isEmpty ? kEmptyReplyText : text);
      }).catchError((Object e) {
        // A refusal (wrong apikey, HTTP status) is the module's answer; a
        // request that never reached it or was never answered is not.
        if (e is DirectCommandException && e.linkFailed) {
          _completeSynthetic(perCommandRequestId, command, 'ERROR: $e', 'link');
        } else {
          processMessage(responseTopic, 'ERROR: $e');
        }
      }));
      Timer(replyWindow, () {
        if (_activeCommandRequests.containsKey(perCommandRequestId)) {
          appLog("OvmsDataProvider: Direct command '$logged' (ID: $perCommandRequestId) timed out.");
          _completeSynthetic(perCommandRequestId, command,
              '--- Command timed out ---', 'timeout');
        }
      });
      return perCommandRequestId;
    }

    if (isV2Mode) {
      final perCommandRequestId = customRequestId ?? uuid.v4();
      _activeCommandRequests[perCommandRequestId] = command;
      // As in the direct branch: the answer goes through processMessage on a
      // synthetic response topic, so the regular correlation works.
      final responseTopic =
          '${getBaseTopicPrefix()}client/$persistentClientId/response/$perCommandRequestId';
      // The queue owns the timeout (the caller's window, at least
      // `kV2CommandTimeout`) and serialises commands sharing a command number,
      // because the server silently discards the second one.
      final payload = v2Service.sendCommand(
        perCommandRequestId,
        command,
        (requestId, text) {
          // The queue's own timeout and abort reasons are not answers.
          if (isV2SyntheticReply(text)) {
            _completeSynthetic(perCommandRequestId, command, text,
                isV2UnsentReply(text) ? kSyntheticUnsent : 'timeout');
          } else {
            processMessage(responseTopic, text);
          }
        },
        window: replyWindow,
      );
      // Only the payload's number: its arguments are the command's.
      appLog(
          "OvmsDataProvider: Sending V2 command '$logged' as '${payload?.split(',').first}' (ID: $perCommandRequestId)");
      return perCommandRequestId;
    }

    final commandTopicPrefix = getCommandTopicPrefix();
    if (commandTopicPrefix.isEmpty) {
      appLog("OvmsDataProvider: Cannot send command, OVMS Username or Active Vehicle ID is missing.");
      _consoleResponseController.add({'requestId': 'error_no_ids', 'command': command, 'response': 'Error: OVMS IDs missing.'});
      return null;
    }

    final perCommandRequestId = customRequestId ?? uuid.v4();
    _activeCommandRequests[perCommandRequestId] = command;

    final fullTopic = '$commandTopicPrefix$perCommandRequestId';
    appLog("OvmsDataProvider: Sending command '$logged' (Per-cmd ID: $perCommandRequestId, App Client: $persistentClientId) to topic '$fullTopic'");
    if (!mqttService.publish(fullTopic, command)) {
      // The socket is gone, but the shown state is held back briefly so a quick
      // reconnect does not flash. Nothing was sent, so answer now rather than
      // after a timeout.
      appLog("OvmsDataProvider: Command '$logged' (ID: $perCommandRequestId) not sent, the connection is down.");
      _activeCommandRequests.remove(perCommandRequestId);
      _consoleResponseController.add({'requestId': 'error_no_connection', 'command': command, 'response': 'Error: Not connected.'});
      return null;
    }

    Timer(replyWindow, () {
      if (_activeCommandRequests.containsKey(perCommandRequestId)) {
        appLog("OvmsDataProvider: Command '$logged' (ID: $perCommandRequestId) timed out.");
        _completeSynthetic(perCommandRequestId, command,
            '--- Command timed out ---', 'timeout');
      }
    });
    return perCommandRequestId;
  }

  @override
  void dispose() {
    appLog("OvmsDataProvider: Disposing...");
    NotificationInbox.clearPendingListener(importPendingNotifications);
    _discoveryTimer?.cancel();
    _metricsCacheSaveTimer?.cancel();

    // Notifications still inside the save debounce would be lost with the
    // provider.
    flushNotificationsSave().catchError((e) {
      appLog("OvmsDataProvider: Error flushing notifications on dispose: $e");
    });

    if (activeVehicle != null && metrics.isNotEmpty) {
      saveMetricsToCache().catchError((e) {
        appLog("OvmsDataProvider: Error saving cache on dispose: $e");
      });
    }

    stopActivePingAndPublishInactive(isDisconnecting: true).catchError((e) {
        appLog("OvmsDataProvider: Error during final inactive publish on dispose: $e");
    });
    _messageSubscription?.cancel();
    _directFrameSubscription?.cancel();
    liveLog.dispose();
    directService.connectionStateNotifier.removeListener(_directStateListenerCallback);
    directService.dispose();
    _v2RecordSubscription?.cancel();
    v2Service.connectionStateNotifier.removeListener(_v2StateListenerCallback);
    v2Service.dispose();
    mqttService.connectionStateNotifier.removeListener(_connectionStateListenerCallback);
    mqttService.autoReconnectAttemptsNotifier.removeListener(_autoReconnectAttemptsListenerCallback);
    _consoleResponseController.close();
    _eventLogController.close();
    _newNotificationController.close();
    _newPushNotificationController.close();
    _activePingTimer?.cancel();
    appLog("OvmsDataProvider: Dispose complete.");
    super.dispose();
  }
}
