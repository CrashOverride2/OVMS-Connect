/// The configuration backup document and the types around it.
///
/// One document, `backup.json`, in two shapes: the local ZIP carries it **with**
/// the user's vehicle images under `images/`, the server gets it **without**.
/// `stripAssets()` is the only path between the two, so the server never sees an
/// image. Format: `docs/technical/config-backup-format.md`.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:ovms_connect/core/models/vehicle.dart';

/// Bumped only for a change of *structure*. Added or removed settings and
/// vehicle fields are absorbed by the rules in `ConfigBackupService.apply`.
const int kConfigBackupSchemaVersion = 1;

/// Marks a vehicle's image path as a reference into `assets`. Written and read
/// only in [Vehicle.backupAssetPathFields], so a name or topic starting with it
/// is left alone. Cannot collide with a real path: local ones are absolute,
/// bundled ones start with `assets/`.
const String kConfigBackupAssetPrefix = 'asset:';

/// The asset id [value] refers to, or null when it is not a reference.
String? backupAssetIdOf(Object? value) =>
    value is String && value.startsWith(kConfigBackupAssetPrefix)
        ? value.substring(kConfigBackupAssetPrefix.length)
        : null;

enum ConfigBackupKind { auto, manual }

/// The server's limit (`String(64)`). A longer value or one with a line break is
/// refused with 422, which would fail every upload from this device.
const int kBackupDeviceNameMaxLength = 64;

/// A device name the server accepts: control characters become spaces,
/// whitespace runs collapse, and the result is cut to
/// [kBackupDeviceNameMaxLength] without splitting a surrogate pair. Empty means
/// "no name".
String sanitizeBackupDeviceName(String raw) {
  var name = raw
      .replaceAll(RegExp(r'[\x00-\x1F\x7F]+'), ' ')
      .replaceAll(RegExp(r'\s{2,}'), ' ')
      .trim();
  if (name.length > kBackupDeviceNameMaxLength) {
    var cut = kBackupDeviceNameMaxLength;
    final unit = name.codeUnitAt(cut - 1);
    if (unit >= 0xD800 && unit <= 0xDBFF) cut--;
    name = name.substring(0, cut).trimRight();
  }
  return name;
}

/// `sha256(persistent client id)[:16]`: stable across starts and restores (the
/// client id is never in a payload) and not reversible to the MQTT client id.
/// The server keys its rolling window on it.
String configBackupDeviceId(String persistentClientId) =>
    sha256.convert(utf8.encode(persistentClientId)).toString().substring(0, 16);

/// [value] if it is a string, else null; a cast would throw.
String? _optionalString(Object? value) => value is String ? value : null;

/// The strings in [value] if it is a list, else nothing.
List<String> _stringList(Object? value) =>
    value is List ? value.whereType<String>().toList() : const [];

class ConfigBackupMeta {
  const ConfigBackupMeta({
    required this.createdAt,
    required this.appVersion,
    required this.platform,
    required this.kind,
    this.deviceName,
    this.deviceId,
    this.label,
  });

  final DateTime createdAt;
  final String appVersion;
  final String platform;
  final String? deviceName;
  final String? deviceId;
  final ConfigBackupKind kind;
  final String? label;

  Map<String, dynamic> toJson() => {
        'createdAt': createdAt.toUtc().toIso8601String(),
        'appVersion': appVersion,
        'platform': platform,
        'deviceName': deviceName,
        'deviceId': deviceId,
        'kind': kind.name,
        'label': label,
      };

  /// Never throws: nothing here is structural, a non-string field is absent.
  factory ConfigBackupMeta.fromJson(Map<String, dynamic> json) {
    final createdRaw = json['createdAt'];
    return ConfigBackupMeta(
      createdAt: createdRaw is String
          ? (DateTime.tryParse(createdRaw)?.toUtc() ??
              DateTime.fromMillisecondsSinceEpoch(0, isUtc: true))
          : DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      appVersion: json['appVersion']?.toString() ?? '',
      platform: json['platform']?.toString() ?? '',
      deviceName: _optionalString(json['deviceName']),
      deviceId: _optionalString(json['deviceId']),
      kind: json['kind'] == 'auto' ? ConfigBackupKind.auto : ConfigBackupKind.manual,
      label: _optionalString(json['label']),
    );
  }

  ConfigBackupMeta copyWith({ConfigBackupKind? kind, String? label}) =>
      ConfigBackupMeta(
        createdAt: createdAt,
        appVersion: appVersion,
        platform: platform,
        deviceName: deviceName,
        deviceId: deviceId,
        kind: kind ?? this.kind,
        label: label ?? this.label,
      );
}

/// One image carried in the ZIP. [data] is the file's bytes verbatim, without
/// downscaling or re-encoding; null in the server form.
class ConfigBackupAsset {
  const ConfigBackupAsset({
    required this.file,
    required this.mime,
    required this.bytes,
    this.data,
  });

  /// Entry name inside the ZIP, e.g. `images/a1.png`.
  final String file;
  final String mime;

  /// Size in bytes, as declared in the document.
  final int bytes;
  final Uint8List? data;

  Map<String, dynamic> toJson() => {'file': file, 'mime': mime, 'bytes': bytes};

  /// Null for an entry without a `file` name; the caller drops it and nulls its
  /// references.
  static ConfigBackupAsset? fromJson(Map<String, dynamic> json) {
    final file = json['file'];
    if (file is! String || file.isEmpty) return null;
    final bytes = json['bytes'];
    return ConfigBackupAsset(
      file: file,
      mime: json['mime']?.toString() ?? 'application/octet-stream',
      bytes: bytes is num ? bytes.toInt() : 0,
    );
  }

  ConfigBackupAsset withData(Uint8List data) =>
      ConfigBackupAsset(file: file, mime: mime, bytes: data.length, data: data);
}

class ConfigBackupPayload {
  const ConfigBackupPayload({
    required this.schemaVersion,
    required this.meta,
    required this.settings,
    required this.vehicles,
    required this.commands,
    this.activeVehicleId,
    this.assets = const {},
    this.imagesOmitted = const [],
    this.settingsOmitted = const [],
  });

  final int schemaVersion;
  final ConfigBackupMeta meta;

  /// Preference key → payload value (enums by name, JSON settings as objects).
  final Map<String, dynamic> settings;

  /// `Vehicle.toBackupJson()` plus `dashboardCommandSlots`, image paths as
  /// `asset:<id>` references or null.
  final List<Map<String, dynamic>> vehicles;
  final String? activeVehicleId;

  /// `{'custom': [...], 'predefinedCustomizations': [...]}`.
  final Map<String, dynamic> commands;

  /// Only in the ZIP form.
  final Map<String, ConfigBackupAsset> assets;

  /// Vehicles whose own images did not travel — the report names them.
  final List<String> imagesOmitted;

  /// Preference keys left out because their value carried a credential (a map URL
  /// with an access key), so the restore can say what to enter again.
  final List<String> settingsOmitted;

  bool get hasAssets => assets.isNotEmpty;

  /// `sha256` over the configuration sections, never over [meta], whose
  /// `createdAt` moves on every collect. The scheduler skips the upload when it
  /// equals the digest of the last successful one. The server's own digest need
  /// not match byte for byte; each is compared only with itself.
  String get contentDigest {
    final canonical = jsonEncode({
      'schemaVersion': schemaVersion,
      'settings': settings,
      'vehicles': vehicles,
      'activeVehicleId': activeVehicleId,
      'commands': commands,
      'imagesOmitted': imagesOmitted,
      'settingsOmitted': settingsOmitted,
    });
    return sha256.convert(utf8.encode(canonical)).toString();
  }

  List<Map<String, dynamic>> get customCommands => _mapList(commands['custom']);

  List<Map<String, dynamic>> get predefinedCustomizations =>
      _mapList(commands['predefinedCustomizations']);

  /// The objects in a list, or nothing when [value] is not one: a getter must not
  /// throw on an edited document.
  static List<Map<String, dynamic>> _mapList(Object? value) => value is List
      ? value.whereType<Map>().map((m) => m.cast<String, dynamic>()).toList()
      : const [];

  Map<String, dynamic> toJson() => {
        'schemaVersion': schemaVersion,
        'meta': meta.toJson(),
        'settings': settings,
        'vehicles': vehicles,
        'activeVehicleId': activeVehicleId,
        'commands': commands,
        if (assets.isNotEmpty)
          'assets': {for (final e in assets.entries) e.key: e.value.toJson()},
        if (imagesOmitted.isNotEmpty) 'imagesOmitted': imagesOmitted,
        if (settingsOmitted.isNotEmpty) 'settingsOmitted': settingsOmitted,
      };

  /// Parses a document. Structural problems (the four sections, the version)
  /// throw [ConfigBackupFormatException]; an unknown newer version is a separate
  /// outcome, so the caller can say "created with a newer app".
  ///
  /// Everything else is read leniently (wrong type = absent, not a list = empty):
  /// `apply()` judges the values one by one and names what it refuses.
  factory ConfigBackupPayload.fromJson(Map<String, dynamic> json) {
    final version = json['schemaVersion'];
    if (version is! int || version < 1) {
      throw const ConfigBackupFormatException(ConfigBackupFormatError.notABackup,
          'schemaVersion missing');
    }
    final metaJson = json['meta'];
    final settings = json['settings'];
    final vehicles = json['vehicles'];
    final commands = json['commands'];
    if (metaJson is! Map || settings is! Map || vehicles is! List || commands is! Map) {
      throw const ConfigBackupFormatException(ConfigBackupFormatError.notABackup,
          'document sections missing');
    }
    final assetsJson = json['assets'];
    final assets = <String, ConfigBackupAsset>{};
    if (assetsJson is Map) {
      for (final e in assetsJson.entries) {
        final value = e.value;
        if (value is! Map) continue;
        final asset = ConfigBackupAsset.fromJson(value.cast<String, dynamic>());
        if (asset != null) assets[e.key.toString()] = asset;
      }
    }
    final payload = ConfigBackupPayload(
      schemaVersion: version,
      meta: ConfigBackupMeta.fromJson(metaJson.cast<String, dynamic>()),
      settings: settings.cast<String, dynamic>(),
      vehicles: vehicles
          .whereType<Map>()
          .map((m) => m.cast<String, dynamic>())
          .where((m) => m['id'] is String && (m['id'] as String).isNotEmpty)
          .toList(),
      activeVehicleId: _optionalString(json['activeVehicleId']),
      commands: commands.cast<String, dynamic>(),
      assets: assets,
      imagesOmitted: _stringList(json['imagesOmitted']),
      settingsOmitted: _stringList(json['settingsOmitted']),
    );
    // Also null references to assets missing from the table, so the vehicle is
    // reported as needing its image.
    return payload.withoutAssets(payload._danglingAssetIds());
  }

  /// Ids referenced from the vehicles that [assets] has no entry for.
  Set<String> _danglingAssetIds() {
    final ids = <String>{};
    for (final vehicle in vehicles) {
      for (final field in Vehicle.backupAssetPathFields) {
        final id = backupAssetIdOf(vehicle[field]);
        if (id != null && !assets.containsKey(id)) ids.add(id);
      }
    }
    return ids;
  }

  /// The server form: no `assets`, every `asset:<id>` reference nulled, and
  /// the vehicles that lost one listed in `imagesOmitted`.
  ConfigBackupPayload stripAssets() => withoutAssets(assets.keys.toSet());

  /// Drops the assets in [ids] and every reference to them, recording the
  /// affected vehicles.
  ConfigBackupPayload withoutAssets(Set<String> ids) {
    if (ids.isEmpty) return this;
    final omitted = <String>[...imagesOmitted];
    final vehiclesOut = <Map<String, dynamic>>[];
    for (final vehicle in vehicles) {
      var lost = false;
      final stripped = Map<String, dynamic>.from(vehicle);
      for (final field in Vehicle.backupAssetPathFields) {
        final id = backupAssetIdOf(vehicle[field]);
        if (id != null && ids.contains(id)) {
          stripped[field] = null;
          lost = true;
        }
      }
      vehiclesOut.add(stripped);
      final id = vehicle['id'];
      if (lost && id is String && !omitted.contains(id)) omitted.add(id);
    }
    return ConfigBackupPayload(
      schemaVersion: schemaVersion,
      meta: meta,
      settings: settings,
      vehicles: vehiclesOut,
      activeVehicleId: activeVehicleId,
      commands: commands,
      assets: {
        for (final e in assets.entries)
          if (!ids.contains(e.key)) e.key: e.value,
      },
      imagesOmitted: omitted,
      settingsOmitted: settingsOmitted,
    );
  }

  ConfigBackupPayload copyWith({ConfigBackupMeta? meta, List<String>? imagesOmitted}) =>
      ConfigBackupPayload(
        schemaVersion: schemaVersion,
        meta: meta ?? this.meta,
        settings: settings,
        vehicles: vehicles,
        activeVehicleId: activeVehicleId,
        commands: commands,
        assets: assets,
        imagesOmitted: imagesOmitted ?? this.imagesOmitted,
        settingsOmitted: settingsOmitted,
      );
}

/// Which of a vehicle's connection addresses a restore would change. Each
/// receives a locally stored secret: the module key (direct and home-network
/// links), the V2 server password (V2 host), or commands including an appended
/// PIN (custom topic path).
enum RestoreHostKind { direct, home, v2, topic }

/// One address of an *existing* vehicle that a payload would rewrite, for the
/// confirmation dialog. [from]/[to] are null for "none".
class RestoreHostChange {
  const RestoreHostChange({
    required this.vehicleId,
    required this.kind,
    required this.from,
    required this.to,
  });

  final String vehicleId;
  final RestoreHostKind kind;
  final String? from;
  final String? to;

  @override
  String toString() => 'RestoreHostChange($vehicleId ${kind.name}: $from → $to)';
}

/// One row of the server's list. What the screen decides about a row is a
/// property here, so `config_backup_list_test.dart` needs no widget.
class ConfigBackupSummary {
  const ConfigBackupSummary({
    required this.id,
    required this.kind,
    required this.schemaVersion,
    required this.storedChars,
    required this.createdAt,
    required this.isThisDevice,
    this.label,
    this.deviceId,
    this.deviceName,
    this.appVersion,
    this.platform,
  });

  final int id;
  final ConfigBackupKind kind;
  final String? label;
  final String? deviceId;
  final String? deviceName;
  final String? appVersion;
  final String? platform;
  final int schemaVersion;
  final int storedChars;
  final DateTime createdAt;

  /// Whether [deviceId] is this installation's.
  final bool isThisDevice;

  /// False for a row written by a newer app; shown greyed out rather than failing
  /// after download and confirmation.
  bool get restorable => schemaVersion <= kConfigBackupSchemaVersion;

  factory ConfigBackupSummary.fromJson(Map<String, dynamic> json,
      {required String? ownDeviceId}) {
    final deviceId = json['device_id'] as String?;
    return ConfigBackupSummary(
      id: (json['id'] as num).toInt(),
      kind: json['kind'] == 'auto' ? ConfigBackupKind.auto : ConfigBackupKind.manual,
      label: json['label'] as String?,
      deviceId: deviceId,
      deviceName: json['device_name'] as String?,
      appVersion: json['app_version'] as String?,
      platform: json['platform'] as String?,
      schemaVersion: (json['schema_version'] as num?)?.toInt() ?? 1,
      storedChars: (json['stored_chars'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '')?.toLocal() ??
          DateTime.fromMillisecondsSinceEpoch(0),
      isThisDevice: deviceId != null && ownDeviceId != null && deviceId == ownDeviceId,
    );
  }
}

/// Display order: this device's rows first, then the other devices', each part
/// in the server's newest-first order.
List<ConfigBackupSummary> orderBackupsForDisplay(List<ConfigBackupSummary> items) => [
      ...items.where((b) => b.isThisDevice),
      ...items.where((b) => !b.isThisDevice),
    ];

class ConfigBackupListResult {
  const ConfigBackupListResult({required this.enabled, required this.items});
  final bool enabled;
  final List<ConfigBackupSummary> items;
}

class ConfigBackupQuota {
  const ConfigBackupQuota({
    required this.storedChars,
    required this.maxStoredChars,
    required this.autoUsed,
    required this.autoMax,
    required this.manualUsed,
    required this.manualMax,
  });

  final int storedChars;
  final int maxStoredChars;
  final int autoUsed;
  final int autoMax;
  final int manualUsed;
  final int manualMax;

  factory ConfigBackupQuota.fromJson(Map<String, dynamic> json) => ConfigBackupQuota(
        storedChars: (json['stored_chars'] as num).toInt(),
        maxStoredChars: (json['max_stored_chars'] as num).toInt(),
        autoUsed: (json['auto_used'] as num).toInt(),
        autoMax: (json['auto_max'] as num).toInt(),
        manualUsed: (json['manual_used'] as num).toInt(),
        manualMax: (json['manual_max'] as num).toInt(),
      );
}

/// What a restore may touch, and how much the source is trusted.
class RestoreOptions {
  const RestoreOptions({
    this.settings = true,
    this.vehicles = true,
    this.commands = true,
    this.removeVehiclesNotInBackup = false,
    required this.trusted,
    this.reconnect = true,
  });

  final bool settings;
  final bool vehicles;
  final bool commands;

  /// Off by default: merge by id, so a restore never silently deletes a car.
  final bool removeVehiclesNotInBackup;

  /// True for a backup from the user's own authenticated account, false for any
  /// imported file. An untrusted restore leaves an *existing* vehicle's connection
  /// fields and two security-relevant settings alone.
  final bool trusted;

  /// Whether a changed vehicle set may reconnect the MQTT session. Off during
  /// setup, where a fresh connection follows anyway.
  final bool reconnect;
}

/// What a restore did, with names rather than counts alone.
class ConfigRestoreReport {
  const ConfigRestoreReport({
    required this.settingsApplied,
    required this.vehiclesMerged,
    required this.commandsApplied,
    required this.discardedKeys,
    required this.vehiclesNeedingImages,
    required this.vehiclesNeedingV2Password,
    required this.mergedExistingVehicleIds,
    required this.vehicleSetChanged,
  });

  final int settingsApplied;
  final int vehiclesMerged;
  final int commandsApplied;
  final List<String> discardedKeys;

  /// Vehicles whose own image did not come along and must be re-selected.
  final List<String> vehiclesNeedingImages;

  /// Vehicles on a V2 server with no stored server password.
  final List<String> vehiclesNeedingV2Password;

  /// Ids that existed before and were merged into.
  final List<String> mergedExistingVehicleIds;

  /// Whether the set of vehicle ids changed (which is what needs a reconnect).
  final bool vehicleSetChanged;
}

enum ConfigBackupFormatError {
  /// Neither a ZIP nor a JSON document, or missing the required sections.
  notABackup,

  /// A `schemaVersion` above [kConfigBackupSchemaVersion].
  tooNew,

  /// More ZIP entries than a backup of this app can have.
  tooManyEntries,

  /// An entry outside `backup.json` / `images/…`, or with `..` or an absolute name.
  badEntryName,

  /// No `backup.json` in the archive.
  missingDocument,

  /// `backup.json` larger than the document limit.
  documentTooLarge,

  /// The archive's declared or actual uncompressed size exceeds the limit.
  archiveTooLarge,

  /// The archive or the document could not be decoded.
  corrupt,
}

class ConfigBackupFormatException implements Exception {
  const ConfigBackupFormatException(this.error, [this.detail]);
  final ConfigBackupFormatError error;
  final String? detail;

  @override
  String toString() =>
      'ConfigBackupFormatException(${error.name}${detail != null ? ': $detail' : ''})';
}
