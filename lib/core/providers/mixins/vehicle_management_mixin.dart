import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:home_widget/home_widget.dart';
import 'package:ovms_connect/core/models/vehicle.dart';
import 'package:ovms_connect/core/models/vehicle_status_card.dart';
import 'package:ovms_connect/core/models/vehicle_dashboard_fields.dart';
import 'package:ovms_connect/core/services/mqtt_service.dart';
import 'package:ovms_connect/core/services/notification_service.dart';
import 'package:ovms_connect/core/services/secure_credential_store.dart';
import '../ovms_data_provider_base.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

/// Writes the App Group mirror of the vehicle list off iOS too, so a test can
/// see it.
@visibleForTesting
bool debugMirrorVehiclesToAppGroup = false;

mixin VehicleManagementMixin on OvmsDataProviderBase {
  NotificationService get notificationService;
  // Methods from other mixins that are needed
  Future<void> loadDashboardCommandSlots();
  Future<void> registerForPushNotificationsIfNeeded();
  Future<void> startActivePingAndPublishActive();
  Future<void> stopActivePingAndPublishInactive({bool isDisconnecting = false});
  Future<void> exitDirectMode({bool reconnectCloud = true});
  Future<void> exitV2Mode({bool reconnectCloud = false});
  set lastDataUpdateTime(DateTime? value);
  void clearEventLog();
  Future<void> removeNotificationsForVehicle(String vehicleId);
  set activeVehicleLayoutConfig(VehicleLayoutConfig? value);

  /// From OvmsDataProvider: makes [vehicle] the active one and swaps the
  /// metrics in the same synchronous step, caching the outgoing car's under its
  /// own id. Awaiting it waits for a restore from disk.
  Future<void> adoptActiveVehicle(Vehicle vehicle);

  /// From OvmsDataProvider: drops every cached reading of [vehicleId], in
  /// memory and on disk, and blocks new writes until a car of that id is made
  /// active.
  Future<void> forgetVehicleMetrics(String vehicleId);

  /// Whether the stored vehicle list has been read. Nothing may write it before
  /// that: saving the not yet loaded list would replace every stored vehicle.
  bool _vehicleListLoaded = false;

  /// Stored entries that did not decode, written back verbatim with every save
  /// so one bad field does not cost the vehicle.
  final List<String> _unreadableVehicleEntries = [];

  /// The module secrets as the secure store holds them, per [Vehicle.idKey]. A
  /// save writes only secrets that differ from this. Absent means nothing
  /// stored.
  final Map<String, ({String? apiKey, String? wifiPassword})>
      _storedVehicleSecrets = {};

  /// Saves run one at a time: two writing a secret side by side could land the
  /// older value last.
  Future<void> _vehicleSaveTail = Future.value();

  static String? _secretOrNull(String? value) =>
      (value == null || value.isEmpty) ? null : value;

  /// Reads the account name, the vehicle list and the active vehicle. Returns
  /// whether the active vehicle changed.
  ///
  /// On a reload (backup restore) that change goes through [adoptActiveVehicle]
  /// and leaves the direct link or V2, as a switch does. Reconnecting is the
  /// caller's decision.
  Future<bool> loadOvmsUsernameAndVehicles() async {
    final prefs = await SharedPreferences.getInstance();
    ovmsUsername = prefs.getString('ovms_username') ?? '';
    final wasLoaded = _vehicleListLoaded;
    final previousActiveId = activeVehicle?.id;

    List<String>? vehiclesJson;
    try {
      vehiclesJson = prefs.getStringList('saved_vehicles_data');
    } catch (e) {
      // Not a list: nothing in it can be kept, so the next save may replace it.
      appLog('OvmsDataProvider: Stored vehicle list is unreadable, ignored: $e');
    }

    // Decoded into a separate list and swapped in only once each vehicle has
    // its secrets back: a save in between would write the vehicles without
    // them.
    final loaded = <Vehicle>[];
    final unreadable = <String>[];
    final secrets = <String, ({String? apiKey, String? wifiPassword})>{};
    // Old entries carry the secrets in clear text. Those are newer than the
    // secure store's, so they win, and the list is written again without them.
    var carriesPlaintextSecrets = false;
    if (vehiclesJson != null) {
      for (final jsonString in vehiclesJson) {
        Map<String, dynamic>? map;
        Vehicle vehicle;
        try {
          map = jsonDecode(jsonString) as Map<String, dynamic>;
          vehicle = Vehicle.fromJson(map);
        } catch (e) {
          final kept = await _withoutPlaintextSecrets(jsonString, map);
          if (kept != jsonString) carriesPlaintextSecrets = true;
          unreadable.add(kept);
          appLog('OvmsDataProvider: Kept an unreadable vehicle entry as stored: $e');
          continue;
        }
        if (Vehicle.secureStoredFields.any(map.containsKey)) {
          carriesPlaintextSecrets = true;
        } else if (map[Vehicle.storedSecretsMarker] == true) {
          final stored = (
            apiKey: await SecureCredentialStore.readModuleApiKey(vehicle.id),
            wifiPassword: await SecureCredentialStore.readWifiApPassword(vehicle.id),
          );
          secrets[Vehicle.idKey(vehicle.id)] = stored;
          vehicle.moduleApiKey = stored.apiKey;
          vehicle.wifiApPassword = stored.wifiPassword;
        }
        loaded.add(vehicle);
      }
    }

    savedVehicles
      ..clear()
      ..addAll(loaded);
    _unreadableVehicleEntries
      ..clear()
      ..addAll(unreadable);
    _storedVehicleSecrets
      ..clear()
      ..addAll(secrets);
    // Only now is the list in memory the stored one, and safe to save.
    _vehicleListLoaded = true;
    if (vehiclesJson == null) {
      final savedVehicleIds = prefs.getStringList('saved_vehicle_ids') ?? [];
      savedVehicles.addAll(savedVehicleIds.map((id) => Vehicle(id: id)));
      if (savedVehicleIds.isNotEmpty) await saveVehiclesToPrefs();
    } else if (carriesPlaintextSecrets) {
      // Writes the plaintext secrets to the secure store before it writes the
      // list (and the App Group mirror) without them.
      appLog('OvmsDataProvider: Moving module secrets out of the stored vehicle list');
      await saveVehiclesToPrefs();
    }
    savedVehicles.sort((a, b) => a.displayName.compareTo(b.displayName));

    Vehicle? find(String? id) {
      if (id == null) return null;
      for (final v in savedVehicles) {
        if (v.id == id) return v;
      }
      return null;
    }

    final activeVehicleId = prefs.getString('active_vehicle_id');
    Vehicle? next = activeVehicleId != null
        ? find(activeVehicleId)
        : find(activeVehicle?.id);
    if (next == null && savedVehicles.isNotEmpty) {
      next = savedVehicles.first;
      await prefs.setString('active_vehicle_id', next.id);
    }

    final changed = next?.id != previousActiveId;
    if (!wasLoaded) {
      activeVehicle = next;
    } else {
      // On a reload the readings on screen are the previous car's. Assigning
      // [activeVehicle] directly would file them under the new car.
      if (changed) {
        flushCoalescedNotifications();
        // These sessions are bound to the previous car. Left before the
        // adoption, so its readings are cached under its own id.
        if (isDirectMode) await exitDirectMode(reconnectCloud: false);
        if (isV2Mode) await exitV2Mode();
      }
      if (next != null) {
        await adoptActiveVehicle(next);
      } else if (activeVehicle != null) {
        activeVehicle = null;
        clearMetrics();
        clearEventLog();
      }
    }
    if (activeVehicle != null) {
      await loadVehicleLayoutConfig();
    } else if (wasLoaded) {
      activeVehicleLayoutConfig = null;
    }
    notifyListeners();
    return changed;
  }

  /// Writes the vehicle list: first the module secrets to the secure store,
  /// then the list without them ([Vehicle.toStorageJson]) to the preferences
  /// and, on iOS, the App Group mirror. This order, so secrets are never
  /// dropped before they are safe.
  @override
  Future<void> saveVehiclesToPrefs() {
    final run = _vehicleSaveTail.then((_) => _saveVehiclesNow());
    _vehicleSaveTail = run.then<void>((_) {}, onError: (Object e) {
      appLog('OvmsDataProvider: Saving the vehicle list failed: $e');
    });
    return run;
  }

  Future<void> _saveVehiclesNow() async {
    if (!_vehicleListLoaded) {
      appLog('OvmsDataProvider: Vehicle list not loaded — not overwriting the stored one.');
      return;
    }
    await _saveVehicleSecrets();
    final prefs = await SharedPreferences.getInstance();
    final List<String> vehiclesJson =
        savedVehicles.map((v) => jsonEncode(v.toStorageJson())).toList();
    await prefs.setStringList(
        'saved_vehicles_data', [...vehiclesJson, ..._unreadableVehicleEntries]);

    // For the iOS widgets: readable entries only, since the widget decodes
    // every entry.
    if (Platform.isIOS || debugMirrorVehiclesToAppGroup) {
      try {
        // As one JSON string: Swift can't easily read a stringList from
        // UserDefaults.
        await HomeWidget.saveWidgetData<String>('saved_vehicles_data', jsonEncode(vehiclesJson));
        appLog('OvmsDataProvider: Saved ${vehiclesJson.length} vehicles to iOS App Group as JSON string');
      } catch (e) {
        appLog('OvmsDataProvider: Error saving vehicles to iOS App Group: $e');
      }
    }
  }

  /// Writes the module secrets that differ from [_storedVehicleSecrets]. If the
  /// store refuses, [SecureCredentialStore] falls back to SharedPreferences.
  Future<void> _saveVehicleSecrets() async {
    for (final vehicle in List<Vehicle>.of(savedVehicles)) {
      final key = Vehicle.idKey(vehicle.id);
      final apiKey = _secretOrNull(vehicle.moduleApiKey);
      final wifiPassword = _secretOrNull(vehicle.wifiApPassword);
      final stored = _storedVehicleSecrets[key];
      if (stored?.apiKey != apiKey) {
        await SecureCredentialStore.writeModuleApiKey(vehicle.id, apiKey ?? '');
      }
      if (stored?.wifiPassword != wifiPassword) {
        await SecureCredentialStore.writeWifiApPassword(vehicle.id, wifiPassword ?? '');
      }
      if (apiKey == null && wifiPassword == null) {
        _storedVehicleSecrets.remove(key);
      } else {
        _storedVehicleSecrets[key] = (apiKey: apiKey, wifiPassword: wifiPassword);
      }
    }
  }

  /// Returns [jsonString], an entry that did not decode as a vehicle, without
  /// its plaintext secrets. If it names a vehicle id, they are first moved to
  /// the secure store and the entry is marked as having stored secrets.
  Future<String> _withoutPlaintextSecrets(
      String jsonString, Map<String, dynamic>? map) async {
    if (map == null || !Vehicle.secureStoredFields.any(map.containsKey)) {
      return jsonString;
    }
    final id = map['id'];
    if (id is String && id.isNotEmpty) {
      final apiKey = map['moduleApiKey'];
      final wifiPassword = map['wifiApPassword'];
      if (apiKey is String && apiKey.isNotEmpty) {
        await SecureCredentialStore.writeModuleApiKey(id, apiKey);
      }
      if (wifiPassword is String && wifiPassword.isNotEmpty) {
        await SecureCredentialStore.writeWifiApPassword(id, wifiPassword);
      }
    }
    final cleaned = Map<String, dynamic>.of(map)
      ..removeWhere((key, _) => Vehicle.secureStoredFields.contains(key));
    if (id is String && id.isNotEmpty) cleaned[Vehicle.storedSecretsMarker] = true;
    return jsonEncode(cleaned);
  }

  Future<bool> addNewVehicleToList(String vehicleId, {String? modelKey, String? colorKey, bool makeActive = false, String? customTopicPath}) async {
    if (vehicleId.isEmpty) return false;
    appLog("addNewVehicleToList called for '$vehicleId' with modelKey: '$modelKey', colorKey: '$colorKey'");

    int existingIndex = savedVehicles.indexWhere((v) => v.id == vehicleId);

    if (existingIndex != -1) {
      appLog("Vehicle '$vehicleId' already exists. Updating properties.");
      Vehicle existingVehicle = savedVehicles[existingIndex];
      bool changed = false;
      bool topicPathChanged = false;

      if (modelKey != null && modelKey != 'defaults' && existingVehicle.modelKey != modelKey) {
        existingVehicle.modelKey = modelKey;
        appLog("  - Updating modelKey to: '$modelKey'");
        changed = true;
      }
      if (colorKey != null && existingVehicle.colorKey != colorKey) {
        existingVehicle.colorKey = colorKey;
        appLog("  - Updating colorKey to: '$colorKey'");
        changed = true;
      }
      if (customTopicPath != null && existingVehicle.customTopicPath != customTopicPath) {
        existingVehicle.customTopicPath = customTopicPath;
        appLog("  - Updating customTopicPath to: '$customTopicPath'");
        changed = true;
        topicPathChanged = true;
      }

      if (changed) {
        savedVehicles[existingIndex] = existingVehicle;
        await saveVehiclesToPrefs();
        notifyListeners();
        // The active vehicle is normally this very object, so
        // setActiveVehicle's "already active" check cannot see the change.
        // Renew layout and topics here.
        if (activeVehicle?.id == vehicleId) {
          await loadVehicleLayoutConfig();
          if (topicPathChanged) await connectFromSavedSettings();
        }
      }

      if (makeActive) {
        await setActiveVehicle(existingVehicle);
      }
      return true;
    } else {
      appLog("Vehicle '$vehicleId' is new. Adding to the list.");
      Vehicle newVehicle = Vehicle(
        id: vehicleId,
        modelKey: modelKey,
        colorKey: colorKey,
        customTopicPath: customTopicPath,
      );
      savedVehicles.add(newVehicle);
      savedVehicles.sort((a, b) => a.displayName.compareTo(b.displayName));
      await saveVehiclesToPrefs();

      if (makeActive || activeVehicle == null) {
        await setActiveVehicle(newVehicle);
      } else {
        notifyListeners();
      }
      return true;
    }
  }
  
  Future<void> updateVehicleDetails(Vehicle vehicleToUpdate) async {
    final index = savedVehicles.indexWhere((v) => v.id == vehicleToUpdate.id);
    if (index != -1) {
      final Vehicle oldVehicle = savedVehicles[index];
      savedVehicles[index] = vehicleToUpdate;
      savedVehicles.sort((a, b) => a.displayName.compareTo(b.displayName));
      await saveVehiclesToPrefs();
      if (activeVehicle?.id == vehicleToUpdate.id) {
        bool topicPathChanged = oldVehicle.customTopicPath != vehicleToUpdate.customTopicPath;
        activeVehicle = vehicleToUpdate;
        await loadVehicleLayoutConfig(); 

        if (topicPathChanged) {
          await connectFromSavedSettings();
        } 
      } else {
        notifyListeners();
      }
    }
  }

  /// Gives the active vehicle its own status card; does nothing without one.
  /// Notifies before it writes, so a screen reading the card right after the
  /// call sees the new one.
  Future<void> setActiveVehicleStatusCard(VehicleStatusCardConfig config) async {
    final active = activeVehicle;
    if (active == null || active.statusCard == config) return;
    active.statusCard = config;
    for (final vehicle in savedVehicles) {
      if (vehicle.id == active.id) vehicle.statusCard = config;
    }
    notifyListeners();
    await saveVehiclesToPrefs();
  }

  /// Gives the active vehicle its own detail card fields; otherwise as
  /// [setActiveVehicleStatusCard].
  Future<void> setActiveVehicleDashboardFields(VehicleDashboardFields config) async {
    final active = activeVehicle;
    if (active == null || active.dashboardFields == config) return;
    active.dashboardFields = config;
    for (final vehicle in savedVehicles) {
      if (vehicle.id == active.id) vehicle.dashboardFields = config;
    }
    notifyListeners();
    await saveVehiclesToPrefs();
  }

  Future<void> deleteVehicle(Vehicle vehicleToDelete) async {
    final prefs = await SharedPreferences.getInstance();
    final vehicleIdToDelete = vehicleToDelete.id;

    savedVehicles.removeWhere((v) => v.id == vehicleIdToDelete);
    // Before the switch below, which would otherwise cache the deleted car's
    // readings again under its id.
    await forgetVehicleMetrics(vehicleIdToDelete);
    await saveVehiclesToPrefs();
    // The V2 server password, module password and access point passphrase live
    // outside the vehicle list, keyed by vehicle id, and must go too.
    await SecureCredentialStore.deleteVehicleSecrets(vehicleIdToDelete);
    _storedVehicleSecrets.remove(Vehicle.idKey(vehicleIdToDelete));
    // The history is shared between vehicles; the deleted one's entries must go
    // too.
    await removeNotificationsForVehicle(vehicleIdToDelete);
    // Not awaited: two requests to a server that may not answer.
    unawaited(notificationService.unregisterVehicle(vehicleIdToDelete));

    if (activeVehicle?.id == vehicleIdToDelete) {
      if (savedVehicles.isNotEmpty) {
        // Don't pre-assign activeVehicle: setActiveVehicle's already-active
        // check would pass and skip the reconnect, leaving the deleted car's
        // topics connected.
        await setActiveVehicle(savedVehicles.first);
      } else {
        activeVehicle = null;
        await prefs.remove('active_vehicle_id');
        activeVehicleLayoutConfig = null;
        dashboardCommandSlots.clear();
        clearEventLog();
        if (isDirectMode) {
          await exitDirectMode(reconnectCloud: false);
        } else if (isV2Mode) {
          // The MQTT disconnect does nothing on V2: without this the deleted
          // car's V2 socket and reconnect loop keep running.
          await exitV2Mode();
        } else if (connectionStatus != OvmsMqttState.disconnected) {
            mqttService.disconnect();
        } else {
            await stopActivePingAndPublishInactive(isDisconnecting: true);
        }
        clearMetrics();
        lastDataUpdateTime = null;
      }
    }
    // Last: until the switch above its readings still arrive, and a late write
    // would restore the keys.
    await notificationService.widgetService.forgetVehicle(vehicleIdToDelete);
    notifyListeners();
  }

  /// The last adoption started; each waits for the one before it.
  Future<void> _vehicleSwitchTail = Future.value();

  /// Counts the switches requested, so a waiting one can tell whether a newer
  /// one exists.
  int _vehicleSwitchSerial = 0;

  /// Makes [vehicle] the active one and connects for it. Completes `true` when
  /// [vehicle] is still active at the end; on `false` a newer switch replaced
  /// it, and a caller about to send a command must not send it.
  ///
  /// Adoptions run one at a time, since each is several awaits long, and one
  /// overtaken while waiting is skipped. The connect runs outside that chain,
  /// so a newer switch need not wait for its timeout; an overtaken connect is
  /// retired by `OvmsDataProvider.connectToServer` and the transports'
  /// generations.
  Future<bool> setActiveVehicle(Vehicle vehicle) {
    final serial = ++_vehicleSwitchSerial;
    final adopted = _vehicleSwitchTail.then<bool>((_) async {
      if (serial != _vehicleSwitchSerial) {
        appLog('OvmsDataProvider: Switch to ${vehicle.id} superseded before it started.');
        return false;
      }
      return _adoptVehicleForSwitch(vehicle);
    });
    // The chain survives a failed switch; the caller still sees the error.
    _vehicleSwitchTail = adopted.then<void>((_) {}, onError: (Object e) {
      appLog('OvmsDataProvider: Vehicle switch to ${vehicle.id} failed: $e');
    });
    return adopted.then<bool>((needsConnect) async {
      // Even when a newer switch is waiting: connectFromSavedSettings connects
      // for whichever vehicle is active by then, while a newer switch to this
      // same vehicle connects nothing ("already active").
      if (needsConnect) await connectFromSavedSettings();
      return activeVehicle?.id == vehicle.id;
    });
  }

  /// The serialised half of [setActiveVehicle]. Returns whether the caller
  /// still has to connect for [vehicle].
  Future<bool> _adoptVehicleForSwitch(Vehicle vehicle) async {
    if (activeVehicle?.id == vehicle.id &&
        connectionStatus == OvmsMqttState.connected &&
        getMetricTopicPrefix().contains(vehicle.id) &&
        metrics.isNotEmpty &&
        activeVehicle?.modelKey == vehicle.modelKey &&
        activeVehicle?.colorKey == vehicle.colorKey
        ) {
      appLog("OvmsDataProvider: Vehicle ${vehicle.id} is already active and connected with same model/colorKey.");

      if(!savedVehicles.any((v) => v.id == vehicle.id)) {
          savedVehicles.add(vehicle);
          savedVehicles.sort((a,b) => a.displayName.compareTo(b.displayName));
          await saveVehiclesToPrefs();
      }

      if (connectionStatus == OvmsMqttState.connected) {
        // Not awaited: the active publish below must not wait for two HTTP
        // round trips.
        unawaited(registerForPushNotificationsIfNeeded().catchError((Object e) {
          appLog('OvmsDataProvider: Push registration failed: $e');
        }));
      }

      if (!isAppInBackground && connectionStatus == OvmsMqttState.connected) {
          await startActivePingAndPublishActive();
      }
      notifyListeners();
      return false;
    }

    // Flush while the buffered notification still describes the outgoing
    // vehicle.
    flushCoalescedNotifications();

    // A direct session is bound to the previous vehicle's module. Leave it
    // here: connectFromSavedSettings() returns early without a complete cloud
    // config, and the old module's frames would land in the new vehicle's topic
    // space.
    if (isDirectMode && activeVehicle?.id != vehicle.id) {
      await exitDirectMode(reconnectCloud: false);
    }

    // Likewise for V2, which only exitV2Mode leaves reliably:
    // connectFromSavedSettings() returns early without a stored password,
    // server or vehicle. Done while activeVehicle still names the outgoing car,
    // so exitV2Mode caches the metrics under the right id.
    if (isV2Mode && activeVehicle?.id != vehicle.id) {
      await exitV2Mode();
    }

    if(!savedVehicles.any((v) => v.id == vehicle.id)) {
        savedVehicles.add(vehicle);
        savedVehicles.sort((a,b) => a.displayName.compareTo(b.displayName));
        await saveVehiclesToPrefs();
    }
    // Vehicle and metrics change in one synchronous step, so nothing (e.g. the
    // 30 s cache timer) sees the new id over the old readings. A restore from
    // disk is awaited below and never overwrites a reading that arrived first.
    final restore = adoptActiveVehicle(savedVehicles.firstWhere((v) => v.id == vehicle.id));
    // Not the notification history, which is one list for all vehicles.
    clearEventLog();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('active_vehicle_id', vehicle.id);

    // Tells unconfigured widgets and the widget extension which vehicle is
    // active.
    if (Platform.isIOS) {
      try {
        await HomeWidget.saveWidgetData<String>('active_vehicle_id', vehicle.id);
        appLog('OvmsDataProvider: Updated active_vehicle_id in iOS App Group for widgets');
      } catch (e) {
        appLog('OvmsDataProvider: Error updating active_vehicle_id in iOS App Group: $e');
      }
    }

    await loadVehicleLayoutConfig();
    await loadDashboardCommandSlots();
    await restore;
    notifyListeners();
    return true;
  }
}