/// Persistence of the developer options' switch, which lives in
/// [OvmsMqttLogger.developerMode]. A property of this install, not of the
/// configuration: excluded from backups in `configBackupExcludedKeys`.
library;

import 'package:shared_preferences/shared_preferences.dart';

import 'package:ovms_connect/core/services/mqtt_logger.dart';

const String prefsKeyDeveloperMode = 'developer_mode_enabled';

/// Applies the stored switch. Must run before [OvmsMqttLogger.initFileLogging], so
/// a recorded session starts with its first line.
Future<void> loadDeveloperMode(SharedPreferences prefs) async {
  final enabled = prefs.getBool(prefsKeyDeveloperMode) ?? false;
  if (enabled) await OvmsMqttLogger.setDeveloperMode(true);
}

/// Sets and persists the developer mode. Never throws, as it is a switch's
/// `onChanged`: a failed write only costs the next start the setting.
Future<void> setDeveloperModeEnabled(bool enabled) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(prefsKeyDeveloperMode, enabled);
  } catch (e) {
    OvmsMqttLogger.log('DEV: developer mode not stored: $e');
  }
  await OvmsMqttLogger.setDeveloperMode(enabled);
}
