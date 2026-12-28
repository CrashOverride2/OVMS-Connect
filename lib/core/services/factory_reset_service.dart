import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/services/app_restart.dart';
import 'package:ovms_connect/core/services/notification_inbox.dart';
import 'package:ovms_connect/core/services/notification_service.dart';
import 'package:ovms_connect/core/services/secure_credential_store.dart';
import 'package:ovms_connect/core/services/shortcut_token_service.dart';
import 'package:ovms_connect/core/services/widget_credential_store.dart';
import 'package:ovms_connect/core/services/widget_defaults.dart';
import 'package:ovms_connect/core/services/widget_service.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

/// Puts the app back to the state of a fresh install.
///
/// Wipes SharedPreferences, Keystore/Keychain, the iOS App Group defaults and
/// the app's directories, then ends the process, since nothing else reaches
/// every static cache.
///
/// Order matters: the connection closes first, so nothing is cached back to
/// disk during the wipe; SharedPreferences is cleared last, because the other
/// steps read it or fall back to it.
abstract final class FactoryResetService {
  /// Every value [WidgetService] writes, both bare and per vehicle. Needed on
  /// iOS, whose App Group defaults have no "clear all".
  static const List<String> _widgetKeys = [
    WidgetService.keySoc,
    WidgetService.keyRangeEst,
    WidgetService.keyIsCharging,
    WidgetService.keyChargeDurationFull,
    WidgetService.keyBatteryTemp,
    WidgetService.keyBatteryPower,
    WidgetService.keyChargePower,
    WidgetService.keyVehicleOn,
    WidgetService.keyTimestamp,
    WidgetService.keyDataTime,
    WidgetService.keyChargeDurationSoc,
    WidgetService.keyChargeLimitSoc,
    WidgetService.keySpeed,
    WidgetService.keyOdometer,
    WidgetService.keyChargeVoltage,
    WidgetService.keyChargeCurrent,
    WidgetService.keyRangeIdeal,
    WidgetService.keyVoltage12v,
    WidgetService.keyCabinTemp,
    WidgetService.keyAmbientTemp,
    WidgetService.keyLocked,
    WidgetService.keyVehicleId,
  ];

  static const List<String> _widgetGlobalKeys = [
    'active_vehicle_id',
    'saved_vehicles_data',
    'widget_api_server',
    'widget_use_imperial',
    'widget_use_fahrenheit',
    WidgetService.keyAppThemeMode,
    WidgetService.keyAppPaletteDark,
    WidgetService.keyAppPaletteLight,
  ];

  /// Wipes everything and terminates the process. Does not return on success.
  ///
  /// Every step is best-effort and logged, so one failure does not stop the
  /// rest. [exitProcess] is a seam for tests.
  static Future<void> run({
    required OvmsDataProvider provider,
    required NotificationService notifications,
    required SharedPreferences prefs,
    Future<void> Function() exitProcess = _exit,
  }) async {
    final vehicleIds =
        provider.savedVehicles.map((v) => v.id).toList(growable: false);

    await _step('disconnect', () => provider.disconnectFromServer());
    await _step('notifications', () async {
      await notifications.clearAllNotificationsAndBadge();
      // Stops the server's pushes for the old account. The registration token,
      // not the FID API: see NotificationService._getDeviceToken.
      // ignore: deprecated_member_use
      await FirebaseMessaging.instance.deleteToken();
    });
    await _step('credentials', () async {
      await SecureCredentialStore.deleteApiKey();
      for (final id in vehicleIds) {
        await SecureCredentialStore.deleteVehicleSecrets(id);
      }
      // The secure store is not cleared wholesale; a remaining token would keep
      // every shortcut signed before the reset running unasked.
      await ShortcutTokenService.delete();
      await WidgetCredentialStore.saveApiKey('');
    });
    await _step('widgets', () => _wipeWidgetData(vehicleIds));
    await _step('files', _wipeDirectories);
    // Lives in `SharedPreferencesAsync`, on Android a separate store that
    // `prefs.clear()` does not reach.
    await _step('notification inbox', NotificationInbox.clear);
    await _step('preferences', () => prefs.clear());

    await exitProcess();
  }

  static Future<void> _wipeWidgetData(List<String> vehicleIds) async {
    if (!Platform.isIOS) return; // Android: SharedPreferences, cleared below.
    // Never `saveWidgetData(key, null)`: on iOS the plugin turns that into an
    // uncatchable native crash (see WidgetDefaults).
    await WidgetDefaults.remove([
      ..._widgetGlobalKeys,
      for (final key in _widgetKeys) ...[
        key,
        for (final id in vehicleIds) '${key}_$id',
      ],
    ]);
  }

  /// Empties the app's private directories: vehicle images and exported backups
  /// (documents), map tile caches (support, cache, temp) and the MQTT log
  /// (app-specific external storage on Android).
  static Future<void> _wipeDirectories() async {
    final dirs = <Future<Directory?>>[
      getApplicationDocumentsDirectory(),
      getApplicationSupportDirectory(),
      getApplicationCacheDirectory(),
      getTemporaryDirectory(),
      if (Platform.isAndroid) getExternalStorageDirectory(),
    ];
    for (final pending in dirs) {
      Directory? dir;
      try {
        dir = await pending;
      } catch (e) {
        appLog('FactoryReset: directory unavailable: $e');
        continue;
      }
      if (dir == null || !await dir.exists()) continue;
      await for (final entry in dir.list(followLinks: false)) {
        try {
          await entry.delete(recursive: true);
        } catch (e) {
          appLog('FactoryReset: could not delete ${entry.path}: $e');
        }
      }
    }
  }

  static Future<void> _step(String name, Future<void> Function() body) async {
    try {
      await body();
    } catch (e) {
      appLog('FactoryReset: $name failed: $e');
    }
  }

  // Not `SystemNavigator.pop()`: on Android it only backgrounds the activity
  // and keeps the old providers alive. Not a bare `exit(0)`: on iOS the cleared
  // preferences may not have reached cfprefsd yet; [AppRestart.quit] flushes.
  static Future<void> _exit() => AppRestart.quit();
}
