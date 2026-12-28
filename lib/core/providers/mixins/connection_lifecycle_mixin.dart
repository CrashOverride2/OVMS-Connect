import 'dart:async';
import 'dart:io' show Platform;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ovms_connect/core/services/mqtt_logger.dart';
import 'package:ovms_connect/core/services/mqtt_service.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/services/direct_connection_service.dart';
import 'package:ovms_connect/core/services/v2/ovms_v2_connection.dart';
import 'package:ovms_connect/core/services/notification_service.dart';
import 'package:ovms_connect/core/services/widget_service.dart';
import '../ovms_data_provider_base.dart';
import 'package:ovms_connect/core/services/secure_credential_store.dart';
import 'package:ovms_connect/core/services/server_profile.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

mixin ConnectionLifecycleMixin on OvmsDataProviderBase {
  NotificationService get notificationService;
  WidgetService get widgetService;
  DirectConnectionService get directService;
  OvmsV2Connection get v2Service;
  Timer? get activePingTimer;
  set activePingTimer(Timer? value);

  /// Numbers [setAppInBackgroundStatus] calls, so one overtaken by a newer call
  /// during its awaits stops instead of undoing it.
  int _backgroundStatusSerial = 0;

  // Methods from TopicGenerationMixin
  String getBaseTopicPrefix();
  Future<void> registerForPushNotificationsIfNeeded() async {
    if (!ServerProfile.isPyovms.value) {
      appLog("Plain MQTT server - skipping push registration and widget API config");
      await widgetService.dropWidgetAPIConfig();
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    final server = prefs.getString('mqtt_server');
    final apiKey = await SecureCredentialStore.readApiKey();
    final vehicleId = activeVehicle?.id;

    if (server == null || server.isEmpty) {
      appLog("Cannot register for push notifications: MQTT server not configured.");
      return;
    }

    if (apiKey == null || apiKey.isEmpty) {
      appLog("Cannot register for push notifications: API key missing.");
      return;
    }

    // Not tied to push: the widgets' native refresh needs the server and the
    // key even when push is off or the server refuses the registration.
    appLog("Saving widget API config for background updates");
    await widgetService.saveWidgetAPIConfig(
      server: server,
      apiKey: apiKey,
    );

    if (vehicleId == null || vehicleId.isEmpty) {
      appLog("Cannot register for push notifications: Vehicle ID missing.");
      return;
    }

    // Widget data for the vehicles this connection does *not* carry; otherwise
    // their widgets wait for a native background cycle. Before the push
    // preference, since it does not depend on push. Not awaited: it reports its
    // own failures.
    unawaited(widgetService.refreshInactiveVehicles(
      vehicleIds: savedVehicles.map((vehicle) => vehicle.id).toList(),
      activeVehicleId: vehicleId,
    ));

    final pushEnabled = prefs.getBool(prefsKeyPushNotificationsEnabled) ?? true;
    if (!pushEnabled) {
      appLog("Push notification registration skipped (disabled by user for privacy).");
      return;
    }

    appLog("Triggering push notification registration for $vehicleId on server $server");
    if (Platform.isAndroid) {
      // Only attempt UnifiedPush when the server supports the endpoint.
      final serverSupportsUp = await notificationService.checkServerUnifiedPushSupport(server, apiKey, vehicleId);
      final upAvailable = serverSupportsUp && await notificationService.registerUnifiedPushForVehicle(vehicleId);
      if (!upAvailable) {
        await notificationService.setActivePushServiceName('Google FCM');
        await notificationService.registerDeviceWithPyOvms(
          server: server,
          apiKey: apiKey,
          vehicleId: vehicleId,
        );
      }
    } else {
      await notificationService.setActivePushServiceName('Firebase FCM');
      await notificationService.registerDeviceWithPyOvms(
        server: server,
        apiKey: apiKey,
        vehicleId: vehicleId,
      );
    }
  }

  Future<void> startActivePingAndPublishActive() async {
    // The service state, not the provider's cached status, whose listener may
    // not have fired yet: the connection may have died between CONNACK and the
    // subscribe phase.
    if (mqttService.state != OvmsMqttState.connected) {
      OvmsMqttLogger.log(
          "OvmsDataProvider: Not starting active ping (state: ${mqttService.state}).");
      return;
    }
    if (activePingTimer != null && activePingTimer!.isActive) {
        await publishClientActiveStatus(true);
        return;
    }
    await publishClientActiveStatus(true);
    activePingTimer?.cancel();
    // The module drops a client 120 s after its last `client/<id>/active`
    // (`OvmsServerV3::AddClient`) and then falls back from
    // `updatetime.connected` to `updatetime.idle`. 30 s leaves room for lost
    // publishes without wasting mobile data.
    activePingTimer = Timer.periodic(const Duration(seconds: 30), (timer) {
      if (connectionStatus == OvmsMqttState.connected && !isAppInBackground) {
        publishClientActiveStatus(true);
      } else {
        OvmsMqttLogger.log("OvmsDataProvider: Cancelling periodic active ping due to disconnect or app background.");
        timer.cancel();
      }
    });
    OvmsMqttLogger.log("OvmsDataProvider: Started active ping timer.");
  }

  Future<void> stopActivePingAndPublishInactive({bool isDisconnecting = false}) async {
    activePingTimer?.cancel();
    activePingTimer = null;
    OvmsMqttLogger.log("OvmsDataProvider: Stopped active ping timer. isDisconnecting: $isDisconnecting");
    await publishClientActiveStatus(false);
  }

  Future<void> publishClientActiveStatus(bool isActive) async {
    final baseTopic = getBaseTopicPrefix();
    if (baseTopic.isEmpty) {
      if (isActive) {
        OvmsMqttLogger.log("OvmsDataProvider: Cannot publish active status (base topic empty).");
      }
      return;
    }
    // The service state, not the provider's cached status. 'active=1' needs a
    // live connection. 'active=0' is also allowed when 'backgrounded': the
    // socket is still open then, and the sign-off on backgrounding would
    // otherwise be skipped.
    final state = mqttService.state;
    final canSignOff = state == OvmsMqttState.connected ||
        state == OvmsMqttState.switchingVehicle ||
        state == OvmsMqttState.backgrounded;
    if (isActive ? state != OvmsMqttState.connected : !canSignOff) {
      if (isActive) {
        OvmsMqttLogger.log(
            "OvmsDataProvider: Cannot publish 'active=1' as not connected. Status: $state");
      }
      return;
    }
    final activeTopic = '${baseTopic}client/$persistentClientId/active';
    bool shouldLog = !isActive || (activePingTimer == null || !activePingTimer!.isActive);
    if (shouldLog) {
      OvmsMqttLogger.log("OvmsDataProvider: Publishing client active status (App Client: $persistentClientId): $isActive to $activeTopic. Connection: $connectionStatus");
    }
    mqttService.publish(activeTopic, isActive ? '1' : '0', retain: false);
  }

  Future<void> setAppInBackgroundStatus(bool isInBackground) async {
    final serial = ++_backgroundStatusSerial;
    isAppInBackground = isInBackground;

    // First, for every transport: the OS may kill the process at any time, and
    // a notification inside the save debounce would be lost.
    if (isInBackground) {
      await flushNotificationsSave();
      // The app returned to the foreground during that await and has run its
      // own call; continuing would report "background" to every transport.
      if (serial != _backgroundStatusSerial) return;
    }

    // Both foreground transports hear every change, whichever is in use: the
    // flag outlives a disconnect, and a stale "background" would refuse the
    // next session. When not in use they only record it.
    directService.setAppInBackground(isInBackground);
    v2Service.setAppInBackground(isInBackground);
    // On the direct link and V2 the MQTT service is disconnected on purpose and
    // must not start reconnecting. V2 needs nothing further: the server replays
    // the whole vehicle state on the next login.
    if (isDirectMode || isV2Mode) return;
    if (isInBackground) {
      OvmsMqttLogger.log("OvmsDataProvider: App is going into background.");

      // Sign off *before* telling the service: that call moves the state to
      // 'backgrounded', and this is the last moment the publish is sure to go
      // out. Without it the module believes the app is watching until its own
      // timeout.
      OvmsMqttLogger.log("OvmsDataProvider: Publishing inactive due to app backgrounding.");
      await stopActivePingAndPublishInactive();
      // A resume during the sign-off already told MQTT it is in the foreground;
      // this stale call must not undo that.
      if (serial != _backgroundStatusSerial) return;

      // Prevents reconnection attempts and starts timing the background stay.
      mqttService.setAppInBackground(true);
    } else {
      OvmsMqttLogger.log("OvmsDataProvider: App is resuming from background.");

      // The service keeps the connection after <10 s in the background and
      // forces a fresh reconnect from 10 s, since mobile OSes kill TCP sockets
      // by then.
      mqttService.setAppInBackground(false);

      // mqttService.state, not connectionStatus, whose listener may not have
      // fired yet. If setAppInBackground already started a reconnect the state
      // is 'connecting', and a second connect must not be started.
      final freshState = mqttService.state;
      if (freshState == OvmsMqttState.connected) {
        await startActivePingAndPublishActive();
      } else if (freshState != OvmsMqttState.connecting &&
                 freshState != OvmsMqttState.reconnecting &&
                 !mqttService.isManuallyDisconnected) {
        OvmsMqttLogger.log("OvmsDataProvider: App resumed while disconnected, triggering immediate reconnect.");
        mqttService.resetReconnectTimerAndAttemptConnect();
      }
    }
  }
}
