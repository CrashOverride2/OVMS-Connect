import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:home_widget/home_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ovms_connect/core/services/widget_defaults.dart';
import 'package:ovms_connect/core/utils/app_log.dart';
import 'package:ovms_connect/core/utils/platform_channel_retry.dart';

/// The home screen widgets' copy of the API key. They refresh without a
/// Flutter engine (`WidgetUpdateWorker`, the WidgetKit timeline) and cannot ask
/// [SecureCredentialStore]. Kept out of platform backups:
///
/// * **Android**: a preference file of its own, `ovms_widget_credentials`,
///   excluded from cloud backup and device transfer by
///   `data_extraction_rules.xml` / `backup_rules.xml`. Plaintext on disk: the
///   worker cannot decrypt what the Flutter plugin wrote.
/// * **iOS**: the Keychain, in the `group.CrashOverride.OVMS` access group for
///   the extension, device-bound (`first_unlock_this_device`).
///
/// Best effort: a failure costs the widget its background refresh, never the
/// app its connection.
abstract final class WidgetCredentialStore {
  /// The legacy location: a plain preference on Android, an App Group default
  /// on iOS, both in platform backups. Read for the migration.
  static const String legacyKey = 'widget_api_key';

  static const MethodChannel _androidChannel =
      MethodChannel('ovms_connect/widget_credentials');

  static const String _iosAppGroupId = 'group.CrashOverride.OVMS';

  static const FlutterSecureStorage _iosStorage = FlutterSecureStorage(
    iOptions: IOSOptions(
      // The widget extension holds the same app group entitlement; without
      // this the item is invisible to it.
      groupId: _iosAppGroupId,
      // The widget timeline runs while the screen is locked, so `unlocked` is
      // too strict; `_this_device` keeps the copy out of encrypted backups.
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  /// Stores [apiKey] where the native widget code looks for it, then drops the
  /// legacy plaintext copy. An empty key clears the entry.
  static Future<void> saveApiKey(String apiKey) async {
    final normalized = apiKey.isEmpty ? null : apiKey;
    try {
      if (Platform.isAndroid) {
        await invokeWithChannelRetry(
          () => _androidChannel
              .invokeMethod<bool>('saveApiKey', {'apiKey': normalized}),
          label: 'WidgetCredentialStore',
        );
      } else if (Platform.isIOS) {
        if (normalized == null) {
          await _iosStorage.delete(key: legacyKey);
        } else {
          await _iosStorage.write(key: legacyKey, value: normalized);
          // Read back before dropping the old copy: a wrong access group would
          // leave the widget with no key and no way to report it.
          if (await _iosStorage.read(key: legacyKey) != normalized) {
            appLog('WidgetCredentialStore: keychain write did not stick, '
                'keeping the App Group copy');
            return;
          }
        }
      } else {
        return;
      }
      await _removeLegacyCopy();
    } catch (e) {
      // MissingPluginException in an Android background isolate (no activity,
      // no channel), or a Keychain failure. The stored key stays and the next
      // connect retries; the widget falls back to the legacy location.
      appLog('WidgetCredentialStore: could not store the widget API key: $e');
    }
  }

  /// Moves an existing plaintext key into the new store; a no-op once done.
  /// Runs at startup, not only on connect, so an install that never reconnects
  /// still loses its backed-up copy.
  static Future<void> migrateLegacyKey() async {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    try {
      final legacy = Platform.isAndroid
          ? (await SharedPreferences.getInstance()).getString(legacyKey)
          : await HomeWidget.getWidgetData<String>(legacyKey);
      if (legacy == null || legacy.isEmpty) return;

      appLog('WidgetCredentialStore: migrating widget API key out of '
          'backed-up storage');
      await saveApiKey(legacy);
    } catch (e) {
      appLog('WidgetCredentialStore: migration failed: $e');
    }
  }

  static Future<void> _removeLegacyCopy() async {
    if (Platform.isAndroid) {
      await (await SharedPreferences.getInstance()).remove(legacyKey);
    } else if (Platform.isIOS) {
      // Not `saveWidgetData(legacyKey, null)`, which crashes iOS natively (see
      // [WidgetDefaults]).
      await WidgetDefaults.remove(const [legacyKey]);
    }
  }
}
