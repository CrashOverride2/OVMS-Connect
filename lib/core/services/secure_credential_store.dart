import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

/// Sole owner of the OVMS API key ("MQTT password" in older names), which
/// authenticates every transport and grants remote control of the vehicle.
///
/// Kept in the Android Keystore / iOS Keychain; [readApiKey] migrates a legacy
/// plaintext copy on first access and removes it. On a device with a broken
/// Keystore the key falls back to SharedPreferences in plaintext, rather than
/// lock the user out of their car.
abstract final class SecureCredentialStore {
  /// SharedPreferences key of the plaintext copy: the legacy location and the
  /// fallback for a refused secure write.
  static const String legacyPrefsKey = 'mqtt_password';

  static const String _secureKey = 'ovms_api_key';

  static const FlutterSecureStorage _storage = FlutterSecureStorage(
    // Push registration, the FCM background handler and the widget refresh run
    // while the screen may be locked, so `unlocked` (the default) is too
    // strict. `first_unlock` still needs one unlock after a reboot.
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
    mOptions: MacOsOptions(accessibility: KeychainAccessibility.first_unlock),
  );

  static String? _cached;
  static bool _loaded = false;
  static Future<String?>? _inFlight;

  /// Advanced by every [writeApiKey]. A [_load] that started before a write
  /// must neither cache nor migrate what it read: both would restore the
  /// replaced key.
  static int _writeGeneration = 0;

  /// The API key, or null when the app is not provisioned yet. Cached after the
  /// first read.
  static Future<String?> readApiKey() {
    if (_loaded) return Future<String?>.value(_cached);
    return _inFlight ??= _load().whenComplete(() => _inFlight = null);
  }

  /// Stores [value], replacing whatever was there. An empty value clears it.
  ///
  /// When the secure store refuses, the value goes to SharedPreferences (empty
  /// marks a cleared key). That copy wins on the next read ([_load]), because
  /// the secure entry is the old key.
  static Future<void> writeApiKey(String value) async {
    final normalized = value.isEmpty ? null : value;
    _writeGeneration++;
    _cached = normalized;
    _loaded = true;

    final prefs = await SharedPreferences.getInstance();
    try {
      if (normalized == null) {
        await _storage.delete(key: _secureKey);
      } else {
        await _storage.write(key: _secureKey, value: normalized);
      }
      // Only drop the plaintext copy once the secure write has landed.
      await prefs.remove(legacyPrefsKey);
    } catch (e) {
      appLog('SecureCredentialStore: secure write failed ($e) — '
          'falling back to SharedPreferences so the app stays usable');
      await prefs.setString(legacyPrefsKey, normalized ?? '');
      await _tryDeleteSecure(_secureKey);
    }
  }

  /// Best effort: a store that refused a write may still allow a delete, which
  /// leaves one fewer copy of a replaced secret.
  static Future<void> _tryDeleteSecure(String key) async {
    try {
      await _storage.delete(key: key);
    } catch (e) {
      appLog('SecureCredentialStore: secure delete of $key failed too: $e');
    }
  }

  /// Clears the credential from the secure store and any plaintext copy.
  static Future<void> deleteApiKey() => writeApiKey('');

  /// Drops the in-memory copy, which is otherwise valid for the app's lifetime.
  @visibleForTesting
  static void resetCacheForTesting() {
    _cached = null;
    _loaded = false;
    _inFlight = null;
  }

  static Future<String?> _load() async {
    final generation = _writeGeneration;
    final prefs = await SharedPreferences.getInstance();
    String? value;
    if (prefs.containsKey(legacyPrefsKey)) {
      // A plaintext copy (before the migration, or after a failed secure write)
      // is always newer than the secure entry.
      value = await _migrateFromPrefs(generation);
    } else {
      try {
        value = await _storage.read(key: _secureKey);
      } catch (e) {
        // Fails with a corrupted key store, and after an Android restore: the
        // master key never leaves the source device.
        appLog('SecureCredentialStore: secure read failed: $e');
      }
    }

    // A write since this load began is the answer now.
    if (generation != _writeGeneration) return _cached;
    _cached = (value == null || value.isEmpty) ? null : value;
    _loaded = true;
    return _cached;
  }

  // V2 server passwords, one per vehicle: the V2 protocol authenticates a
  // vehicle, not an account. Not cached, unlike [readApiKey]: they are read
  // once per connection.

  static String _v2Key(String vehicleId) =>
      'ovms_v2_password_${vehicleId.toUpperCase()}';

  /// The V2 server password for [vehicleId], or null if none is stored.
  ///
  /// A SharedPreferences copy exists only after a failed secure write, so it is
  /// newer and wins (empty marks a cleared password).
  static Future<String?> readV2Password(String vehicleId) =>
      _readEntry(_v2Key(vehicleId));

  /// Stores the V2 server password for [vehicleId]. An empty value clears it.
  static Future<void> writeV2Password(String vehicleId, String value) =>
      _writeEntry(_v2Key(vehicleId), value);

  /// Removes a vehicle's V2 password, for when the vehicle is deleted.
  static Future<void> deleteV2Password(String vehicleId) =>
      writeV2Password(vehicleId, '');

  // Module secrets, one pair per vehicle. The module password is the module's
  // `apikey` (full shell access, firmware upload) and by convention also the
  // passphrase of its access point.
  //
  // Never written to the vehicle list's JSON (`Vehicle.toStorageJson`), which
  // Android backs up and iOS mirrors into the App Group; `Vehicle` holds them
  // in memory only. Vehicle ids are case-insensitive, as for the V2 password.

  static String _moduleApiKeyKey(String vehicleId) =>
      'ovms_module_api_key_${vehicleId.toUpperCase()}';

  static String _wifiApPasswordKey(String vehicleId) =>
      'ovms_wifi_ap_password_${vehicleId.toUpperCase()}';

  /// The module password (`apikey`) stored for [vehicleId], or null.
  static Future<String?> readModuleApiKey(String vehicleId) =>
      _readEntry(_moduleApiKeyKey(vehicleId), migrateFallback: true);

  /// Stores the module password for [vehicleId]. An empty value clears it.
  static Future<void> writeModuleApiKey(String vehicleId, String value) =>
      _writeEntry(_moduleApiKeyKey(vehicleId), value);

  /// The module access point's passphrase stored for [vehicleId], or null.
  static Future<String?> readWifiApPassword(String vehicleId) =>
      _readEntry(_wifiApPasswordKey(vehicleId), migrateFallback: true);

  /// Stores the access point passphrase for [vehicleId]. Empty clears it.
  static Future<void> writeWifiApPassword(String vehicleId, String value) =>
      _writeEntry(_wifiApPasswordKey(vehicleId), value);

  /// Deletes every secret held for [vehicleId]: V2 password, module password
  /// and access point passphrase. For a deleted vehicle and the factory reset.
  static Future<void> deleteVehicleSecrets(String vehicleId) async {
    await deleteV2Password(vehicleId);
    await writeModuleApiKey(vehicleId, '');
    await writeWifiApPassword(vehicleId, '');
  }

  // The key `ShortcutTokenService` signs shortcut links with. A legacy plain
  // SharedPreferences copy under this name is moved in here on the first read.

  static const String shortcutTokenKey = 'shortcut_deeplink_token';

  /// The shortcut signing token, or null when none has been made yet.
  static Future<String?> readShortcutToken() =>
      _readEntry(shortcutTokenKey, migrateFallback: true);

  /// Stores the shortcut signing token. An empty value clears it.
  static Future<void> writeShortcutToken(String value) =>
      _writeEntry(shortcutTokenKey, value);

  /// Reads [key]. A SharedPreferences copy under the same name (legacy, or from
  /// a failed secure write) is newer than the secure entry and wins; empty
  /// marks a cleared value. With [migrateFallback] the copy is moved into the
  /// secure store, and removed once that write has landed.
  static Future<String?> _readEntry(String key,
      {bool migrateFallback = false}) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.containsKey(key)) {
      final fallback = prefs.getString(key);
      final value = (fallback == null || fallback.isEmpty) ? null : fallback;
      if (migrateFallback) {
        try {
          if (value == null) {
            await _storage.delete(key: key);
          } else {
            await _storage.write(key: key, value: value);
          }
          // Only if nothing replaced the copy meanwhile.
          if (prefs.getString(key) == fallback) await prefs.remove(key);
        } catch (e) {
          // Keep the plaintext copy; the next read retries.
          appLog('SecureCredentialStore: moving $key into the secure store '
              'failed, keeping the plaintext copy: $e');
        }
      }
      return value;
    }
    try {
      final value = await _storage.read(key: key);
      if (value != null && value.isNotEmpty) return value;
    } catch (e) {
      appLog('SecureCredentialStore: secure read of $key failed: $e');
    }
    return null;
  }

  /// Writes [key]; an empty [value] clears it. When the secure store refuses,
  /// the value goes to SharedPreferences under the same name, so a device with
  /// a broken Keystore stays usable.
  static Future<void> _writeEntry(String key, String value) async {
    final normalized = value.isEmpty ? null : value;
    final prefs = await SharedPreferences.getInstance();
    try {
      if (normalized == null) {
        await _storage.delete(key: key);
      } else {
        await _storage.write(key: key, value: normalized);
      }
      await prefs.remove(key);
    } catch (e) {
      appLog('SecureCredentialStore: secure write of $key failed ($e) — '
          'falling back to SharedPreferences so the app stays usable');
      await prefs.setString(key, normalized ?? '');
      await _tryDeleteSecure(key);
    }
  }

  /// Moves the plaintext copy into the secure store and returns it (null for
  /// the empty marker of a cleared key). Skipped when a write has overtaken the
  /// load of [generation]: the copy is then the replaced key.
  static Future<String?> _migrateFromPrefs(int generation) async {
    final prefs = await SharedPreferences.getInstance();
    final legacy = prefs.getString(legacyPrefsKey);
    if (generation != _writeGeneration) return legacy;

    try {
      if (legacy == null || legacy.isEmpty) {
        await _storage.delete(key: _secureKey);
      } else {
        await _storage.write(key: _secureKey, value: legacy);
      }
      if (generation == _writeGeneration) await prefs.remove(legacyPrefsKey);
      appLog('SecureCredentialStore: migrated API key out of plaintext '
          'SharedPreferences');
    } catch (e) {
      // Keep the plaintext copy rather than lose the credential; the next
      // launch retries.
      appLog('SecureCredentialStore: migration failed, keeping legacy '
          'plaintext key: $e');
    }
    return legacy;
  }
}
