/// Collects the app's configuration into a backup document and applies one.
///
/// `collect()` reads SharedPreferences directly, not the providers' fields, so
/// it captures exactly what `apply()` writes back. `apply()` never leaves the
/// app half restored: every key and image file it touches is snapshotted first
/// and put back if a later step throws.
///
/// The compatibility rules that keep `schemaVersion` at 1 are in
/// [_applySettings] and [_mergeVehicle], pinned by
/// `config_backup_payload_test`.
library;

import 'dart:convert';
import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'package:ovms_connect/core/models/config_backup.dart';
import 'package:ovms_connect/core/models/custom_command.dart';
import 'package:ovms_connect/core/models/predefined_command_customization.dart';
import 'package:ovms_connect/core/models/vehicle.dart';
import 'package:ovms_connect/core/models/vehicle_status_card.dart';
import 'package:ovms_connect/core/models/vehicle_dashboard_fields.dart';
import 'package:ovms_connect/core/models/dashboard_field_catalog.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/services/config_backup_zip.dart';
import 'package:ovms_connect/core/services/mqtt_connection_state.dart';
import 'package:ovms_connect/core/services/secure_credential_store.dart';
import 'package:ovms_connect/core/services/server_profile.dart';
import 'package:ovms_connect/core/utils/app_log.dart';
import 'package:ovms_connect/core/utils/config_backup_keys.dart';
import 'package:ovms_connect/core/utils/provider_constants.dart';
import 'package:ovms_connect/core/utils/vehicle_map_icons.dart';

/// What the service needs from the device, injected so tests run without
/// platform channels; [ConfigBackupEnvironment.device] is the real one.
class ConfigBackupEnvironment {
  const ConfigBackupEnvironment({
    required this.appVersion,
    required this.platform,
    required this.deviceName,
    required this.documentsDirectory,
  });

  final Future<String> Function() appVersion;
  final String platform;
  final Future<String?> Function() deviceName;
  final Future<Directory> Function() documentsDirectory;

  factory ConfigBackupEnvironment.device() => ConfigBackupEnvironment(
        appVersion: () async {
          try {
            return (await PackageInfo.fromPlatform()).version;
          } catch (_) {
            return '';
          }
        },
        platform: Platform.isIOS
            ? 'ios'
            : Platform.isAndroid
                ? 'android'
                : Platform.operatingSystem,
        deviceName: _deviceModelName,
        documentsDirectory: getApplicationDocumentsDirectory,
      );

  static Future<String?> _deviceModelName() async {
    try {
      final plugin = DeviceInfoPlugin();
      if (Platform.isAndroid) {
        final info = await plugin.androidInfo;
        final name = '${info.manufacturer} ${info.model}'.trim();
        return name.isEmpty ? null : name;
      }
      if (Platform.isIOS) {
        final info = await plugin.iosInfo;
        final name = info.name.trim();
        return name.isNotEmpty ? name : info.model;
      }
    } catch (e) {
      appLog('ConfigBackup: device name unavailable: $e');
    }
    return null;
  }
}

class ConfigBackupService {
  ConfigBackupService({
    required SharedPreferences prefs,
    required OvmsDataProvider provider,
    required AppSettingsProvider settings,
    ConfigBackupEnvironment? environment,
    ImageDimensionProbe imageProbe = probeImageDimensions,
  })  : _prefs = prefs,
        _provider = provider,
        _settings = settings,
        _environment = environment ?? ConfigBackupEnvironment.device(),
        _imageProbe = imageProbe;

  final SharedPreferences _prefs;
  final OvmsDataProvider _provider;
  final AppSettingsProvider _settings;
  final ConfigBackupEnvironment _environment;
  final ImageDimensionProbe _imageProbe;

  /// Test seam: runs after the image files are written and before the
  /// preferences are touched; a throw exercises the rollback.
  @visibleForTesting
  Future<void> Function()? debugAfterImagesWritten;

  /// Test seam: runs after everything is written and before the reload; a throw
  /// rolls back a restore that already merged the vehicles.
  @visibleForTesting
  Future<void> Function()? debugBeforeReload;

  static const String _prefsSavedVehicles = 'saved_vehicles_data';
  static const String _prefsActiveVehicle = 'active_vehicle_id';
  static const String _prefsClientId = 'persistent_mqtt_client_id';

  static const String _slotsKeyPrefix = '${prefsKeyDashboardCommandSlotsBase}_';

  String _slotsKey(String vehicleId) => '$_slotsKeyPrefix$vehicleId';

  static bool _isSlotsKey(String key) => key.startsWith(_slotsKeyPrefix);

  /// This installation's device id, or null before a client id exists.
  String? get deviceId {
    final clientId = _prefs.getString(_prefsClientId);
    return (clientId == null || clientId.isEmpty)
        ? null
        : configBackupDeviceId(clientId);
  }

  /// The device name sent with a snapshot: the user's (`backupDeviceName`),
  /// else the platform's. Sanitized, because the server refuses an upload whose
  /// name exceeds 64 characters.
  Future<String?> effectiveDeviceName() async {
    final chosen = sanitizeBackupDeviceName(_settings.backupDeviceName);
    if (chosen.isNotEmpty) return chosen;
    final fromDevice = await _environment.deviceName();
    if (fromDevice == null) return null;
    final cleaned = sanitizeBackupDeviceName(fromDevice);
    return cleaned.isEmpty ? null : cleaned;
  }

  /// The platform's own name for this device; prefills the name field.
  Future<String?> deviceNameFromDevice() => _environment.deviceName();

  /// The current configuration as a document. Without [includeImages] the image
  /// fields are nulled and the vehicles listed in `imagesOmitted`.
  Future<ConfigBackupPayload> collect({
    required ConfigBackupKind kind,
    String? label,
    bool includeImages = true,
  }) async {
    final settings = <String, dynamic>{};
    for (final entry in configBackupSettingKeys) {
      final value = encodeSettingForBackup(entry, _prefs);
      if (value != null) settings[entry.key] = value;
    }
    // Allowlist and server denylist both work by key, so a credential inside a
    // URL value passes them. Left out and named, for the shareable ZIP too.
    final settingsOmitted = <String>[];
    for (final key in configBackupUrlValuedKeys) {
      final value = settings[key];
      if (value is String && urlCarriesCredentials(value)) {
        settings.remove(key);
        settingsOmitted.add(key);
      }
    }

    final vehicles = <Map<String, dynamic>>[];
    final assets = <String, ConfigBackupAsset>{};
    final omitted = <String>[];
    final candidates = <_ImageCandidate>[];
    var nextAsset = 1;

    for (final raw in _prefs.getStringList(_prefsSavedVehicles) ?? const <String>[]) {
      final Vehicle vehicle;
      try {
        vehicle = Vehicle.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      } catch (e) {
        appLog('ConfigBackup: skipping unreadable vehicle entry: $e');
        continue;
      }
      final map = vehicle.toBackupJson();

      final slots = _prefs.getString(_slotsKey(vehicle.id));
      if (slots != null && slots.isNotEmpty) {
        try {
          final decoded = jsonDecode(slots);
          if (decoded is Map) map['dashboardCommandSlots'] = decoded.cast<String, dynamic>();
        } catch (_) {
          // An unreadable slot table must not fail the backup.
        }
      }

      for (final field in Vehicle.backupAssetPathFields) {
        final path = map[field];
        map[field] = null;
        if (path is! String || path.isEmpty) continue;
        if (!includeImages) {
          if (!omitted.contains(vehicle.id)) omitted.add(vehicle.id);
          continue;
        }
        final file = File(path);
        if (!await file.exists()) continue;
        final bytes = await file.readAsBytes();
        final dimensions = await _imageProbe(bytes);
        if (bytes.length > kBackupMaxImageBytes ||
            dimensions == null ||
            !imageDimensionsAcceptable(dimensions)) {
          if (!omitted.contains(vehicle.id)) omitted.add(vehicle.id);
          continue;
        }
        final id = 'a${nextAsset++}';
        candidates.add(_ImageCandidate(
          id: id,
          vehicleId: vehicle.id,
          field: field,
          asset: ConfigBackupAsset(
            file: '$kBackupImagesPrefix$id${p.extension(path).toLowerCase()}',
            mime: mimeTypeForImageExtension(p.extension(path)),
            bytes: bytes.length,
            data: bytes,
          ),
        ));
        map[field] = '$kConfigBackupAssetPrefix$id';
      }
      vehicles.add(map);
    }

    // Over the total limit the largest images are dropped and their references
    // nulled, or the import would show broken images.
    var total = candidates.fold<int>(0, (sum, c) => sum + c.asset.bytes);
    final bySize = [...candidates]..sort((a, b) => b.asset.bytes.compareTo(a.asset.bytes));
    final dropped = <String>{};
    for (final candidate in bySize) {
      if (total <= kBackupMaxTotalImageBytes) break;
      dropped.add(candidate.id);
      total -= candidate.asset.bytes;
    }
    for (final candidate in candidates) {
      if (dropped.contains(candidate.id)) {
        for (final vehicle in vehicles) {
          if (vehicle['id'] == candidate.vehicleId) vehicle[candidate.field] = null;
        }
        if (!omitted.contains(candidate.vehicleId)) omitted.add(candidate.vehicleId);
      } else {
        assets[candidate.id] = candidate.asset;
      }
    }

    final custom = <Map<String, dynamic>>[];
    for (final raw in _prefs.getStringList(prefsKeyCustomCommands) ?? const <String>[]) {
      try {
        custom.add(CustomCommand.fromJson(jsonDecode(raw) as Map<String, dynamic>).toJson());
      } catch (_) {
        // Skip only the unreadable command.
      }
    }
    final predefined = <Map<String, dynamic>>[];
    final predefinedRaw = _prefs.getString(prefsKeyPredefinedCommandCustomizations);
    if (predefinedRaw != null && predefinedRaw.isNotEmpty) {
      try {
        for (final item in jsonDecode(predefinedRaw) as List) {
          predefined.add(PredefinedCommandCustomization.fromJson(
                  (item as Map).cast<String, dynamic>())
              .toJson());
        }
      } catch (_) {
        // Skip only the unreadable entry.
      }
    }

    final activeId = _prefs.getString(_prefsActiveVehicle);
    return ConfigBackupPayload(
      schemaVersion: kConfigBackupSchemaVersion,
      meta: ConfigBackupMeta(
        createdAt: DateTime.now().toUtc(),
        appVersion: await _environment.appVersion(),
        platform: _environment.platform,
        deviceName: await effectiveDeviceName(),
        deviceId: deviceId,
        kind: kind,
        label: label,
      ),
      settings: settings,
      vehicles: vehicles,
      activeVehicleId:
          vehicles.any((v) => v['id'] == activeId) ? activeId : null,
      commands: {'custom': custom, 'predefinedCustomizations': predefined},
      assets: assets,
      imagesOmitted: omitted,
      settingsOmitted: settingsOmitted,
    );
  }

  /// Applies [payload] and reloads the providers; rolls back on any failure
  /// (see the library comment).
  Future<ConfigRestoreReport> apply(
    ConfigBackupPayload payload,
    RestoreOptions options,
  ) async {
    // 1. Nothing is written for a document this app cannot read.
    if (payload.schemaVersion > kConfigBackupSchemaVersion) {
      throw ConfigBackupFormatException(
          ConfigBackupFormatError.tooNew, 'schemaVersion ${payload.schemaVersion}');
    }

    // 0. The rollback set: everything this call may touch, read before it is.
    final snapshot = _Snapshot(_prefs);
    final writtenFiles = <File>[];
    final replacedFiles = <File>[];

    final existingVehicles = _loadVehiclesFromPrefs();
    final existingIds = existingVehicles.map((v) => v.id).toSet();
    // Every id used below has passed here: valid shape, no duplicate, and an
    // existing vehicle's own spelling when only the case differs.
    final admitted = admitBackupVehicles(payload.vehicles, existingIds);
    final discarded = <DiscardedBackupKey>[...admitted.refused];
    snapshot.remember(_prefsSavedVehicles);
    snapshot.remember(_prefsActiveVehicle);
    snapshot.remember(prefsKeyCustomCommands);
    snapshot.remember(prefsKeyPredefinedCommandCustomizations);
    for (final id in existingIds) {
      snapshot.remember(_slotsKey(id));
    }
    for (final vehicle in admitted.entries) {
      snapshot.remember(_slotsKey(vehicle['id'] as String));
    }
    for (final key in payload.settings.keys) {
      snapshot.remember(key);
    }
    final pushBefore = _prefs.getBool(prefsKeyPushNotificationsEnabled) ?? true;

    try {
      // 2. Images, only when the payload carries them.
      final resolvedPaths = <String, String>{};
      if (options.vehicles && payload.hasAssets) {
        final dir = await _environment.documentsDirectory();
        for (final vehicle in admitted.entries) {
          final vehicleId = vehicle['id'] as String;
          for (final field in Vehicle.backupAssetPathFields) {
            final ref = vehicle[field];
            final assetId = backupAssetIdOf(ref);
            if (ref is! String || assetId == null) continue;
            final asset = payload.assets[assetId];
            final data = asset?.data;
            if (asset == null || data == null) continue;
            final role = field.contains('Top')
                ? 'top'
                : field.contains('Side')
                    ? 'side'
                    : 'image';
            final path = p.join(dir.path,
                '${vehicleId}_${role}_${const Uuid().v4()}${p.extension(asset.file)}');
            final file = File(path);
            await file.writeAsBytes(data, flush: true);
            writtenFiles.add(file);
            resolvedPaths[ref] = path;
          }
        }
      }

      await debugAfterImagesWritten?.call();

      // 3. Settings.
      var settingsApplied = 0;
      if (options.settings) {
        settingsApplied = await _applySettings(payload.settings, options, discarded);
      }

      // 4./5. Vehicles and their dashboard slots.
      var vehiclesMerged = 0;
      final mergedExisting = <String>[];
      final needImages = <String>[];
      var vehicleSetChanged = false;
      List<Vehicle> merged = existingVehicles;
      // Vehicles the restore removes. Their secrets are deleted only once the
      // whole apply has succeeded.
      final removedVehicleIds = <String>[];
      if (options.vehicles) {
        merged = <Vehicle>[];
        final byId = {for (final v in existingVehicles) v.id: v};
        final seen = <String>{};
        // Existing vehicles whose own images this merge left untouched: nothing
        // to re-select for them.
        final keptOwnImages = <String>{};
        for (final entry in admitted.entries) {
          final id = entry['id'] as String;
          seen.add(id);
          final existing = byId[id];
          final vehicle = _mergeVehicle(existing, entry, options, resolvedPaths,
              hasAssets: payload.hasAssets, discarded: discarded);
          if (existing != null) {
            mergedExisting.add(id);
            var unchanged = true;
            var hasImage = false;
            for (final field in Vehicle.backupAssetPathFields) {
              final before = existing.toJson()[field];
              final after = vehicle.toJson()[field];
              if (after != before) unchanged = false;
              if (after is String && after.isNotEmpty) hasImage = true;
              if (before is String && before.isNotEmpty && after != before) {
                replacedFiles.add(File(before));
              }
            }
            if (unchanged && hasImage) keptOwnImages.add(id);
          }
          merged.add(vehicle);
          vehiclesMerged++;
        }
        // Report every vehicle whose images did not come along, except those of
        // this device that kept theirs.
        for (final omitted in payload.imagesOmitted) {
          final id = admitted.canonical(omitted);
          if (id == null) continue;
          if (seen.contains(id) && !keptOwnImages.contains(id) && !needImages.contains(id)) {
            needImages.add(id);
          }
        }
        for (final existing in existingVehicles) {
          if (seen.contains(existing.id)) continue;
          if (options.removeVehiclesNotInBackup) {
            vehicleSetChanged = true;
            removedVehicleIds.add(existing.id);
          } else {
            merged.add(existing);
          }
        }
        if (merged.map((v) => v.id).toSet().difference(existingIds).isNotEmpty) {
          vehicleSetChanged = true;
        }
        merged.sort((a, b) => a.displayName.compareTo(b.displayName));

        // Persisted through the provider: it also writes the iOS App Group
        // mirror the widgets read.
        _provider.savedVehicles
          ..clear()
          ..addAll(merged);
        await _provider.saveVehiclesToPrefs();

        // Remove slot tables of vehicles outside the merged set; remembered
        // first, so a rollback restores them.
        final mergedIds = merged.map((v) => v.id).toSet();
        for (final key in _prefs.getKeys().where(_isSlotsKey).toList()) {
          if (mergedIds.contains(key.substring(_slotsKeyPrefix.length))) continue;
          snapshot.remember(key);
          await _prefs.remove(key);
        }

        // The loader parses `int → String` and drops the whole table on the
        // first bad entry; checked here so a bad table is reported.
        for (final entry in admitted.entries) {
          final id = entry['id'] as String;
          final slots = entry['dashboardCommandSlots'];
          if (slots == null) continue;
          if (slots is! Map || !_isSlotTable(slots)) {
            discarded.add(DiscardedBackupKey(
                'vehicles.$id.dashboardCommandSlots', BackupDiscardReason.wrongType));
            continue;
          }
          if (slots.isNotEmpty) {
            await _prefs.setString(_slotsKey(id), jsonEncode(slots));
          }
        }
      }

      // 6. Commands.
      var commandsApplied = 0;
      if (options.commands) {
        final custom = payload.customCommands;
        final encoded = <String>[];
        for (final json in custom) {
          try {
            encoded.add(jsonEncode(CustomCommand.fromJson(json).toJson()));
          } catch (_) {
            discarded.add(const DiscardedBackupKey('commands.custom', BackupDiscardReason.wrongType));
          }
        }
        await _prefs.setStringList(prefsKeyCustomCommands, encoded);
        commandsApplied += encoded.length;

        final predefined = <Map<String, dynamic>>[];
        for (final json in payload.predefinedCustomizations) {
          try {
            predefined.add(PredefinedCommandCustomization.fromJson(json).toJson());
          } catch (_) {
            discarded.add(const DiscardedBackupKey(
                'commands.predefinedCustomizations', BackupDiscardReason.wrongType));
          }
        }
        await _prefs.setString(prefsKeyPredefinedCommandCustomizations, jsonEncode(predefined));
        commandsApplied += predefined.length;
      }

      // 7. The active vehicle, only if it is in the merged set.
      final activeId = admitted.canonical(payload.activeVehicleId);
      if (options.vehicles && activeId != null && merged.any((v) => v.id == activeId)) {
        await _prefs.setString(_prefsActiveVehicle, activeId);
      }

      // 8. Missing secrets: a report, never a write.
      final needV2 = <String>[];
      if (options.vehicles) {
        for (final vehicle in merged) {
          final onV2 = ServerProfile.isV2.value || vehicle.hasV2ServerOverride;
          if (!onV2) continue;
          if (await SecureCredentialStore.readV2Password(vehicle.id) == null) {
            needV2.add(vehicle.id);
          }
        }
      }

      await debugBeforeReload?.call();

      // 9. Reload.
      await _reload(options, vehicleSetChanged, pushBefore);

      // Replaced images are deleted only now: a rollback would have pointed the
      // preferences back at them.
      for (final file in replacedFiles) {
        try {
          if (await file.exists()) await file.delete();
        } catch (e) {
          appLog('ConfigBackup: could not remove replaced image ${file.path}: $e');
        }
      }

      // Likewise the secrets of removed vehicles (V2 password, module password,
      // access point passphrase).
      for (final id in removedVehicleIds) {
        try {
          await SecureCredentialStore.deleteVehicleSecrets(id);
        } catch (e) {
          appLog('ConfigBackup: could not remove the secrets of $id: $e');
        }
      }

      return ConfigRestoreReport(
        settingsApplied: settingsApplied,
        vehiclesMerged: vehiclesMerged,
        commandsApplied: commandsApplied,
        discardedKeys: discarded.map((d) => d.toString()).toList(),
        vehiclesNeedingImages: needImages,
        vehiclesNeedingV2Password: needV2,
        mergedExistingVehicleIds: mergedExisting,
        vehicleSetChanged: vehicleSetChanged,
      );
    } catch (e) {
      appLog('ConfigBackup: restore failed, rolling back: $e');
      await snapshot.restore();
      for (final file in writtenFiles) {
        try {
          if (await file.exists()) await file.delete();
        } catch (_) {
          // Best effort.
        }
      }
      try {
        // A failure inside [_reload] leaves the restored values in memory; the
        // next setter would write them back.
        await _settings.reloadFromPrefs();
        await _provider.loadOvmsUsernameAndVehicles();
        await _provider.loadCustomCommands();
        await _provider.loadPredefinedCommandCustomizations();
        await _provider.loadDashboardCommandSlots();
        // Also rewrites the iOS App Group mirror the widgets read, which the
        // preference snapshot cannot reach.
        await _provider.saveVehiclesToPrefs();
      } catch (_) {
        // Best effort.
      }
      rethrow;
    }
  }

  /// Rules, one per case:
  ///  * key absent from the payload → current value stays (never a default);
  ///  * key unknown to this app → discarded;
  ///  * value of the wrong type → discarded and named;
  ///  * value outside the range the setter enforces → discarded and named;
  ///  * unknown enum name → falls back to the current value.
  Future<int> _applySettings(
    Map<String, dynamic> settings,
    RestoreOptions options,
    List<DiscardedBackupKey> discarded,
  ) async {
    var applied = 0;
    for (final entry in settings.entries) {
      final key = entry.key;
      final setting = configBackupSettingFor(key);
      if (setting == null) {
        discarded.add(DiscardedBackupKey(key, BackupDiscardReason.unknownKey));
        continue;
      }
      if (!options.trusted && configBackupUntrustedExcludedKeys.contains(key)) {
        discarded.add(DiscardedBackupKey(key, BackupDiscardReason.excludedUntrusted));
        continue;
      }
      final reason = await applySettingFromBackup(setting, entry.value, _prefs);
      if (reason != null) {
        discarded.add(DiscardedBackupKey(key, reason));
      } else {
        applied++;
      }
    }
    return applied;
  }

  /// Merges one payload entry over the vehicle of the same id, field by field.
  /// A field of the wrong type or range is discarded and named:
  /// [Vehicle.fromJson] throws on the first bad cast, and one edited value
  /// would fail the whole restore.
  Vehicle _mergeVehicle(
    Vehicle? existing,
    Map<String, dynamic> entry,
    RestoreOptions options,
    Map<String, String> resolvedPaths, {
    required bool hasAssets,
    required List<DiscardedBackupKey> discarded,
  }) {
    final id = entry['id'] as String;
    final base = existing?.toJson() ?? <String, dynamic>{};
    final incoming = <String, dynamic>{};
    for (final field in Vehicle.backupFields) {
      if (field == 'id' || !entry.containsKey(field)) continue;
      if (existing != null &&
          !options.trusted &&
          Vehicle.untrustedRestoreExcludedFields.contains(field)) {
        continue;
      }
      final value = entry[field];
      final reason = _vehicleFieldProblem(field, value);
      if (reason != null) {
        discarded.add(DiscardedBackupKey('vehicles.$id.$field', reason));
        continue;
      }
      // `Vehicle.fromJson` silently nulls a layout that is not a
      // `Map<String, dynamic>`, so pass the copy `_vehicleFieldProblem` parsed.
      incoming[field] = value is Map ? Map<String, dynamic>.from(value) : value;
    }
    // Image paths only from a payload with images. Otherwise an existing
    // vehicle keeps its file and a new one falls back to the bundled artwork.
    if (hasAssets) {
      for (final field in Vehicle.backupAssetPathFields) {
        final ref = entry[field];
        if (ref is String && resolvedPaths.containsKey(ref)) {
          incoming[field] = resolvedPaths[ref];
        } else if (entry.containsKey(field) && ref == null && existing == null) {
          incoming[field] = null;
        }
      }
    }
    // Excluded fields are never in `incoming`, so an existing vehicle's Wi-Fi
    // credentials and module key survive.
    return Vehicle.fromJson({...base, ...incoming, 'id': id});
  }

  /// Why a vehicle field cannot be taken from a payload, or null if it can. A
  /// null value is always acceptable: it clears the field.
  static BackupDiscardReason? _vehicleFieldProblem(String field, Object? value) {
    if (value == null) return null;
    switch (field) {
      case 'v2Port':
        // `Socket.connect` refuses any other port only at connect time.
        if (value is! int) return BackupDiscardReason.wrongType;
        return value >= 1 && value <= 65535 ? null : BackupDiscardReason.outOfRange;
      case 'v2UseTls':
        return value is bool ? null : BackupDiscardReason.wrongType;
      case 'mapIconColor':
        // The editor writes `rrggbb` only; the map would silently ignore
        // anything else.
        if (value is! String) return BackupDiscardReason.wrongType;
        return isVehicleMapIconColorHex(value) ? null : BackupDiscardReason.outOfRange;
      case 'statusCard' || 'dashboardFields':
        // `Vehicle.fromJson` would repair it silently; named here instead.
        final problem = field == 'statusCard'
            ? VehicleStatusCardConfig.problemIn(value)
            : VehicleDashboardFields.problemIn(value);
        return switch (problem) {
          null => null,
          DashboardConfigProblem.wrongType => BackupDiscardReason.wrongType,
          DashboardConfigProblem.outOfRange => BackupDiscardReason.outOfRange,
        };
      case 'customLayoutConfig':
        // `Vehicle.fromJson` would silently null an unparseable layout. A
        // non-finite number parses as a double, but `Positioned` cannot lay out
        // infinity.
        if (value is! Map) return BackupDiscardReason.wrongType;
        if (!_numbersFinite(value)) return BackupDiscardReason.outOfRange;
        try {
          // The same conversion `_mergeVehicle` stores.
          VehicleLayoutConfig.fromJson(Map<String, dynamic>.from(value));
        } catch (_) {
          return BackupDiscardReason.wrongType;
        }
        return null;
      default:
        return value is String ? null : BackupDiscardReason.wrongType;
    }
  }

  /// Whether [slots] has the shape `loadDashboardCommandSlots` reads: slot
  /// index → command, both as strings.
  static bool _isSlotTable(Map slots) => slots.entries.every((e) =>
      e.key is String && int.tryParse(e.key as String) != null && e.value is String);

  /// Whether every number anywhere in [node] is finite.
  static bool _numbersFinite(Object? node) {
    if (node is num) return node.isFinite;
    if (node is Map) return node.values.every(_numbersFinite);
    if (node is List) return node.every(_numbersFinite);
    return true;
  }

  /// The stored vehicle list plus the module secrets the provider holds. The
  /// list lacks them (`Vehicle.toStorageJson`), and saving a merge without them
  /// would clear them from the secure store.
  List<Vehicle> _loadVehiclesFromPrefs() {
    final inMemory = {for (final v in _provider.savedVehicles) v.id: v};
    final result = <Vehicle>[];
    for (final raw in _prefs.getStringList(_prefsSavedVehicles) ?? const <String>[]) {
      final Vehicle vehicle;
      try {
        vehicle = Vehicle.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      } catch (_) {
        // Dropped, as `loadOvmsUsernameAndVehicles` would.
        continue;
      }
      final held = inMemory[vehicle.id];
      if (held != null) {
        vehicle
          ..moduleApiKey = held.moduleApiKey
          ..wifiApPassword = held.wifiApPassword;
      }
      result.add(vehicle);
    }
    return result;
  }

  Future<void> _reload(RestoreOptions options, bool vehicleSetChanged, bool pushBefore) async {
    await _settings.reloadFromPrefs();
    // `ServerProfile.load` is deliberately not called: `server_type` is not in
    // the payload.
    final activeChanged = await _provider.loadOvmsUsernameAndVehicles();
    await _provider.loadCustomCommands();
    await _provider.loadPredefinedCommandCustomizations();
    // After the vehicles: the slot key is derived from the active vehicle.
    await _provider.loadDashboardCommandSlots();

    final pushAfter = _prefs.getBool(prefsKeyPushNotificationsEnabled) ?? true;
    if (!pushBefore && pushAfter) {
      try {
        await _provider.registerForPushNotificationsIfNeeded();
      } catch (e) {
        appLog('ConfigBackup: push registration after restore failed: $e');
      }
    }

    // The only path that re-derives the topic list (with the widget topics of
    // the other saved vehicles) and connects for a restored active vehicle; the
    // broker subscription is still the previous car's.
    if (options.reconnect &&
        (activeChanged ||
            (vehicleSetChanged &&
                _provider.connectionStatus == OvmsMqttState.connected &&
                !_provider.isDirectMode &&
                !_provider.isV2Mode))) {
      await _provider.reconnect();
    }
  }
}

class _ImageCandidate {
  const _ImageCandidate({
    required this.id,
    required this.vehicleId,
    required this.field,
    required this.asset,
  });
  final String id;
  final String vehicleId;
  final String field;
  final ConfigBackupAsset asset;
}

/// Snapshot of every preference an `apply()` may touch, written back (or
/// removed, for keys that did not exist) when it fails. Best effort, logged.
class _Snapshot {
  _Snapshot(this._prefs);
  final SharedPreferences _prefs;
  final Map<String, Object?> _values = {};

  void remember(String key) {
    if (_values.containsKey(key)) return;
    _values[key] = _prefs.get(key);
  }

  Future<void> restore() async {
    for (final entry in _values.entries) {
      try {
        final value = entry.value;
        if (value == null) {
          await _prefs.remove(entry.key);
        } else if (value is bool) {
          await _prefs.setBool(entry.key, value);
        } else if (value is int) {
          await _prefs.setInt(entry.key, value);
        } else if (value is double) {
          await _prefs.setDouble(entry.key, value);
        } else if (value is String) {
          await _prefs.setString(entry.key, value);
        } else if (value is List) {
          await _prefs.setStringList(entry.key, value.cast<String>());
        }
      } catch (e) {
        appLog('ConfigBackup: rollback of ${entry.key} failed: $e');
      }
    }
  }
}

/// The vehicle entries of a payload that a restore may use, under the id it
/// uses for them. See [admitBackupVehicles].
class AdmittedBackupVehicles {
  AdmittedBackupVehicles._(this.entries, this.refused, this._byKey);

  /// The payload's entries in order, each under the id it is restored as.
  final List<Map<String, dynamic>> entries;

  /// The entries left out, named as `vehicles.<id>` with the reason.
  final List<DiscardedBackupKey> refused;

  final Map<String, String> _byKey;

  /// The id an entry named [id] (in any case) is restored as, or null when no
  /// admitted entry carries it.
  String? canonical(String? id) => id == null ? null : _byKey[Vehicle.idKey(id)];
}

/// Decides which of [vehicles] a restore takes and under which id:
///  * an id `Vehicle.isValidId` refuses is left out: it becomes a file name
///    (`../x` escapes the documents directory), a topic segment and a
///    preferences key;
///  * an id an earlier entry carries, ignoring case, is left out: the server,
///    V2 protocol and V2 password store are case-insensitive;
///  * an id that matches an existing vehicle in another case is restored *as
///    that vehicle*, so fields an untrusted restore may not write stay
///    protected (a "new" `ABC1` could send `abc1`'s V2 password to a foreign
///    host).
AdmittedBackupVehicles admitBackupVehicles(
  List<Map<String, dynamic>> vehicles,
  Iterable<String> existingIds,
) {
  final existingByKey = <String, String>{};
  for (final id in existingIds) {
    existingByKey.putIfAbsent(Vehicle.idKey(id), () => id);
  }
  final entries = <Map<String, dynamic>>[];
  final refused = <DiscardedBackupKey>[];
  final byKey = <String, String>{};
  for (final entry in vehicles) {
    final raw = entry['id'];
    if (raw is! String || !Vehicle.isValidId(raw)) {
      // Quoted, so control characters or a path in it are visible.
      refused.add(DiscardedBackupKey(
          'vehicles.${jsonEncode(raw)}', BackupDiscardReason.invalidId));
      continue;
    }
    final key = Vehicle.idKey(raw);
    if (byKey.containsKey(key)) {
      refused.add(DiscardedBackupKey('vehicles.$raw', BackupDiscardReason.duplicateId));
      continue;
    }
    final id = existingByKey[key] ?? raw;
    byKey[key] = id;
    entries.add(id == raw ? entry : {...entry, 'id': id});
  }
  return AdmittedBackupVehicles._(entries, refused, byKey);
}

/// The connection addresses a payload would rewrite on *existing* vehicles.
///
/// Stored secrets are sent there (module key, V2 password, commands with PIN),
/// and a trusted restore writes them. Anyone with the account's API key can
/// plant a backup that looks like the user's own, so the confirmation dialog
/// names every change. Fields absent from an entry are no change; entries are
/// matched as in [admitBackupVehicles].
List<RestoreHostChange> restoreHostChanges(
  ConfigBackupPayload payload,
  Iterable<Vehicle> existing,
) {
  final byId = {for (final vehicle in existing) vehicle.id: vehicle};
  final changes = <RestoreHostChange>[];
  for (final entry in admitBackupVehicles(payload.vehicles, byId.keys).entries) {
    final vehicle = byId[entry['id']];
    if (vehicle == null) continue;
    final before = vehicle.toJson();
    final after = {
      ...before,
      for (final field in Vehicle.untrustedRestoreExcludedFields)
        if (entry.containsKey(field)) field: entry[field],
    };
    for (final kind in RestoreHostKind.values) {
      final from = _renderHost(before, kind);
      final to = _renderHost(after, kind);
      if (from != to) {
        changes.add(RestoreHostChange(vehicleId: vehicle.id, kind: kind, from: from, to: to));
      }
    }
  }
  return changes;
}

String? _renderHost(Map<String, dynamic> vehicle, RestoreHostKind kind) {
  String? nonEmpty(Object? value) =>
      value is String && value.trim().isNotEmpty ? value.trim() : null;
  switch (kind) {
    case RestoreHostKind.direct:
      return nonEmpty(vehicle['directHost']);
    case RestoreHostKind.home:
      return nonEmpty(vehicle['homeNetworkHost']);
    case RestoreHostKind.v2:
      final host = nonEmpty(vehicle['v2Host']);
      if (host == null) return null;
      final port = vehicle['v2Port'];
      final tls = vehicle['v2UseTls'] == true;
      return '$host${port is int ? ':$port' : ''}${tls ? ' TLS' : ''}';
    case RestoreHostKind.topic:
      return nonEmpty(vehicle['customTopicPath']);
  }
}
