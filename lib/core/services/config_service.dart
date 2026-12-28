import 'dart:async';

import 'package:ovms_connect/core/models/config_models.dart';
import 'package:ovms_connect/core/models/vehicle.dart';

/// Interface of the two config backends; `ConfigManagementMixin` picks one at
/// runtime by firmware version.
abstract interface class ConfigService {
  /// List of all configuration files (parameters) on the module.
  Future<List<ConfigFile>> getConfigFiles();

  /// All key/value items of a single configuration file.
  Future<ConfigFileDetail> getConfigItems(String filename);

  /// Writes a value. Returns whether the module confirmed the write.
  Future<bool> setConfigValue(String filename, String key, String value);

  /// Removes an item so the module falls back to its default.
  Future<bool> removeConfigValue(String filename, String key);
}

/// The slice of the provider the config services need. Narrow, because
/// `ConfigManagementMixin` constructs them and is not itself an
/// `OvmsDataProviderBase`.
abstract interface class ConfigProviderHost {
  Vehicle? get activeVehicle;

  /// Command responses; `requestId` is the id [sendCommand] returned.
  StreamController<Map<String, String>> get consoleResponseController;

  /// Returns the request id, or `null` if the command could not be sent.
  Future<String?> sendCommand(String command,
      {String? customRequestId, Duration? timeout});
}
