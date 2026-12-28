/// Which app settings travel in a configuration backup, and how.
///
/// An **allowlist** with a type and, where the app's setter has one, a range per
/// key:
///  * A new preference (a module PIN, say) stays out until someone decides;
///    `config_backup_secrets_test.dart` checks every `prefsKey*` constant against
///    [configBackupSettingKeys] ∪ [configBackupExcludedKeys].
///  * The type lets `apply()` refuse a wrongly shaped value; `setInt` would throw
///    half way through a restore.
///  * A value outside the range (or non-finite) is discarded and named, never
///    clamped: a clamped value is one the user did not choose.
///
/// Enums are written by **name**, never by index, so they survive a reorder.
///
/// No `dart:io` here, so tests import it directly.
library;

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:ovms_connect/core/models/dashboard_field_catalog.dart';
import 'package:ovms_connect/core/models/metric_history_models.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/utils/provider_constants.dart';
import 'package:ovms_connect/core/utils/battery_card_icons.dart';
import 'package:ovms_connect/core/utils/feature_hints.dart';
import 'package:ovms_connect/core/utils/release_notes.dart';

/// How a preference is stored: decides its encoding in the document and which
/// payload values are accepted back.
enum BackupValueType {
  boolValue,
  intValue,
  doubleValue,
  stringValue,
  stringListValue,

  /// A JSON document kept as a *string* in the preferences. A real object in the
  /// payload, for readability; re-encoded on apply.
  jsonValue,

  /// An enum persisted by index. Carried by `.name`.
  enumValue,
}

class BackupSettingKey {
  const BackupSettingKey(
    this.key,
    this.type, {
    this.enumValues,
    this.min,
    this.max,
    this.allowed,
    this.maxLength,
  })  : assert(type != BackupValueType.enumValue || enumValues != null),
        assert((min == null && max == null) ||
            type == BackupValueType.intValue ||
            type == BackupValueType.doubleValue),
        assert(allowed == null ||
            type == BackupValueType.intValue ||
            type == BackupValueType.stringValue),
        assert(maxLength == null || type == BackupValueType.stringListValue);

  final String key;
  final BackupValueType type;

  /// For [BackupValueType.enumValue]: the enum's `values`.
  final List<Enum>? enumValues;

  /// For a number: the closed range the setter clamps to.
  final num? min;
  final num? max;

  /// For a number or string: the only values the app offers.
  final Set<Object>? allowed;

  /// For a list: the most entries the setter keeps.
  final int? maxLength;

  /// Whether a value of the right type is also inside this key's range. A
  /// non-finite number never is.
  bool accepts(Object value) {
    if (value is num && !value.isFinite) return false;
    if (allowed != null && !allowed!.contains(value)) return false;
    if (value is num) {
      if (min != null && value < min!) return false;
      if (max != null && value > max!) return false;
    }
    if (value is List && maxLength != null && value.length > maxLength!) {
      return false;
    }
    return true;
  }
}

/// Every preference a backup carries. A new setting goes here or in
/// [configBackupExcludedKeys]; the secrets test enforces it.
const List<BackupSettingKey> configBackupSettingKeys = [
  BackupSettingKey(prefsKeyPressureUnit, BackupValueType.enumValue,
      enumValues: PressureUnit.values),
  BackupSettingKey(prefsKeyConsumptionUnit, BackupValueType.enumValue,
      enumValues: ConsumptionUnit.values),
  BackupSettingKey(prefsKeyUnitSystem, BackupValueType.enumValue,
      enumValues: UnitSystem.values),
  BackupSettingKey(prefsKeyTemperatureUnit, BackupValueType.enumValue,
      enumValues: TemperatureUnit.values),
  BackupSettingKey(prefsKeyPostCommandDelay, BackupValueType.intValue,
      min: kPostCommandDelayMinSeconds, max: kPostCommandDelayMaxSeconds),
  BackupSettingKey(prefsKeyTheme, BackupValueType.stringValue),
  BackupSettingKey(prefsKeyThemeLight, BackupValueType.stringValue),
  BackupSettingKey(prefsKeyThemeMode, BackupValueType.enumValue,
      enumValues: AppThemeMode.values),
  BackupSettingKey(prefsKeyLocale, BackupValueType.stringValue),
  BackupSettingKey(prefsKeyFontFamily, BackupValueType.stringValue,
      allowed: availableFontFamilyKeys),
  BackupSettingKey(prefsKeyMapProvider, BackupValueType.enumValue,
      enumValues: MapProviderType.values),
  BackupSettingKey(prefsKeyProtomapsUrl, BackupValueType.stringValue),
  BackupSettingKey(prefsKeyMapLabelFontSize, BackupValueType.doubleValue,
      min: kMapLabelFontSizeMin, max: kMapLabelFontSizeMax),
  BackupSettingKey(prefsKeyMapStyle, BackupValueType.enumValue,
      enumValues: MapStyleType.values),
  BackupSettingKey(prefsKeyMapStyleLight, BackupValueType.enumValue,
      enumValues: MapStyleType.values),
  BackupSettingKey(prefsKeyChargePointMapLimit, BackupValueType.intValue,
      allowed: {...chargePointMapLimitOptions}),
  BackupSettingKey(prefsKeyMetricRefreshMethod, BackupValueType.enumValue,
      enumValues: MetricRefreshMethod.values),
  BackupSettingKey(prefsKeyDateCorrectStatisticsBars, BackupValueType.boolValue),
  BackupSettingKey(prefsKeyCustomAppThemeColors, BackupValueType.jsonValue),
  BackupSettingKey(prefsKeyCustomAppThemeColorsLight, BackupValueType.jsonValue),
  BackupSettingKey(prefsKeyCustomMapThemeColors, BackupValueType.jsonValue),
  BackupSettingKey(prefsKeyCustomMapThemeColorsLight, BackupValueType.jsonValue),
  BackupSettingKey(prefsKeyVisibleMapButtons, BackupValueType.stringListValue),
  BackupSettingKey(prefsKeyTimelineHiddenSources, BackupValueType.stringListValue,
      maxLength: 3),
  BackupSettingKey(prefsKeyMapAutoZoom, BackupValueType.boolValue),
  BackupSettingKey(prefsKeyMapAutoZoomCurve, BackupValueType.stringValue),
  BackupSettingKey(prefsKeyChargingDashboardFields, BackupValueType.stringListValue,
      maxLength: kDashboardFieldsMax),
  BackupSettingKey(prefsKeyGeneratorDashboardFields, BackupValueType.stringListValue,
      maxLength: kDashboardFieldsMax),
  BackupSettingKey(prefsKeyDrivingDashboardFields, BackupValueType.stringListValue,
      maxLength: kDashboardFieldsMax),
  // One style per custom metric across the three detail cards.
  BackupSettingKey(prefsKeyDashboardCustomMetrics, BackupValueType.stringListValue,
      maxLength: kDashboardFieldsMax * 3),
  BackupSettingKey(prefsKeyBatteryCardFields, BackupValueType.stringListValue,
      maxLength: kDashboardFieldsMax),
  BackupSettingKey(prefsKeyBatteryCardConditions, BackupValueType.stringListValue,
      maxLength: kDashboardFieldsMax),
  BackupSettingKey(prefsKeyBatteryCardLayout, BackupValueType.stringListValue,
      maxLength: kDashboardFieldsMax),
  BackupSettingKey(prefsKeyBatteryCardSocSize, BackupValueType.stringValue,
      allowed: batteryCardSizeNames),
  BackupSettingKey(prefsKeyBatteryCardSocField, BackupValueType.boolValue),
  BackupSettingKey(prefsKeyBatteryCardBar, BackupValueType.jsonValue),
  BackupSettingKey(prefsKeyBatteryCardCustomMetrics, BackupValueType.stringListValue,
      maxLength: kDashboardFieldsMax),
  BackupSettingKey(prefsKeyBatteryCardIcon, BackupValueType.stringValue,
      allowed: {...batteryCardIconKeys}),
  BackupSettingKey(prefsKeyPushNotificationsEnabled, BackupValueType.boolValue),
  BackupSettingKey(prefsKeyAllowUnattendedDeepLinks, BackupValueType.boolValue),
  BackupSettingKey(prefsKeyKeepScreenOn, BackupValueType.boolValue),
  BackupSettingKey(prefsKeyLayoutEditorSnapToGrid, BackupValueType.boolValue),
  BackupSettingKey(prefsKeyDashboardSpreadButtons, BackupValueType.boolValue),
  BackupSettingKey(prefsKeyMetricLayoutStyle, BackupValueType.enumValue,
      enumValues: MetricLayoutStyle.values),
  BackupSettingKey(prefsKeyConsoleFavorites, BackupValueType.stringListValue),
  BackupSettingKey(prefsKeyHistorySeries, BackupValueType.stringListValue,
      maxLength: kHistoryMaxSeries),
];

/// Preferences that deliberately never travel: secrets, mirrors of runtime state,
/// or properties of *this* device or connection.
const Set<String> configBackupExcludedKeys = {
  // A backup from a phone with auto-backup on must not switch it on here.
  prefsKeyAutoBackupEnabled,
  // The name of *this* device; restored elsewhere, two devices would look like one.
  prefsKeyBackupDeviceName,
  // The scheduler's bookkeeping of this device's uploads: dirty flag, digest of the
  // last uploaded snapshot, time and result of the last attempt.
  'config_backup_dirty',
  'config_backup_last_uploaded_digest',
  'config_backup_last_upload_at',
  'config_backup_last_failure',
  // Connection identity. The user has just typed it when a restore is offered, on
  // PyOVMS `mqtt_username` is half of the API key, and a shareable ZIP must not
  // carry server address and account name.
  'mqtt_server',
  'mqtt_port',
  'mqtt_username',
  'ovms_username',
  'mqtt_use_tls',
  'mqtt_ignore_ssl_errors',
  'server_type',
  'custom_server_type',
  // Secrets, and the identity the device id is derived from.
  'mqtt_password',
  'ovms_api_key',
  'widget_api_key',
  'persistent_mqtt_client_id',
  'shortcut_deeplink_token',
  // Push registration state, re-established by the next connect.
  'active_push_service',
  'fcm_registration_status',
  'up_registration_status',
  'last_registered_push_token',
  'last_registered_push_vehicle_id',
  'last_registered_up_endpoint',
  'last_registered_up_vehicle_id',
  // Histories.
  prefsKeyNotifications,
  'console_command_history',
  // Layout state of this device's screen, not of the configuration.
  'tablet_nav_rail_visible',
  // Which one-off hints this install has shown (`feature_hints.dart`).
  prefsKeySeenFeatureHints,
  // Whether the first start has offered the tour.
  prefsKeyFeatureTourOffered,
  // The version whose release notes this install has shown (`release_notes.dart`).
  prefsKeyWhatsNewSeenVersion,
  // Developer options (`developer_mode.dart`): a restore must not switch on this
  // install's diagnostic log. A literal, because that file imports `dart:io`.
  'developer_mode_enabled',
  // Carried in their own sections of the document, not as settings.
  'saved_vehicles_data',
  'saved_vehicle_ids',
  'active_vehicle_id',
  prefsKeyCustomCommands,
  prefsKeyPredefinedCommandCustomizations,
};

/// Key families excluded wholesale: widget mirrors, per-host routing probes,
/// per-vehicle dashboard slots (they travel with their vehicle).
const List<String> configBackupExcludedKeyPrefixes = [
  'widget_',
  'routing_available_',
  prefsKeyDashboardCommandSlotsBase,
  // The background notification inbox, pending import into the excluded history.
  prefsKeyPendingNotificationPrefix,
];

/// Settings an **untrusted** backup (an imported file, possibly somebody else's)
/// may not write: a deep link that runs without asking, a URL the app fetches.
const Set<String> configBackupUntrustedExcludedKeys = {
  prefsKeyAllowUnattendedDeepLinks,
  prefsKeyProtomapsUrl,
};

/// Settings whose *value* is a URL. Server and allowlist check keys only, so a URL
/// with a credential (`?key=`, a signed query, `user:pass@`) would travel in clear
/// text. A value failing [urlCarriesCredentials] is left out and its key named in
/// `settingsOmitted`.
const Set<String> configBackupUrlValuedKeys = {prefsKeyProtomapsUrl};

/// Query-parameter name stems that mark a URL as a credential (`key`, `sig`,
/// `X-Amz-Signature`, `access_token`). Matched against the name without `_`/`-`.
const List<String> _credentialQueryStems = [
  'key', 'token', 'secret', 'sig', 'password', 'passwd', 'credential', 'auth', 'access',
];

/// Whether [url] carries something that must not travel in a backup: user info
/// before the host or a query parameter named like a credential. An unparsable
/// query counts as one.
bool urlCarriesCredentials(String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null) return true;
  if (uri.userInfo.isNotEmpty) return true;
  if (!uri.hasQuery) return false;
  try {
    for (final name in uri.queryParametersAll.keys) {
      final compact = name.toLowerCase().replaceAll('_', '').replaceAll('-', '');
      if (_credentialQueryStems.any(compact.contains)) return true;
    }
  } on FormatException {
    return true;
  }
  return false;
}

bool isConfigBackupExcludedKey(String key) =>
    configBackupExcludedKeys.contains(key) ||
    configBackupExcludedKeyPrefixes.any(key.startsWith);

BackupSettingKey? configBackupSettingFor(String key) {
  for (final entry in configBackupSettingKeys) {
    if (entry.key == key) return entry;
  }
  return null;
}

/// Name lookup with a fallback, so an unknown name never throws.
T decodeBackupEnum<T extends Enum>(List<T> values, Object? raw, T fallback) {
  if (raw is String) {
    for (final value in values) {
      if (value.name == raw) return value;
    }
  }
  return fallback;
}

/// The payload form of a stored preference; null when the key is absent or not
/// readable as the allowlist's type.
Object? encodeSettingForBackup(BackupSettingKey setting, SharedPreferences prefs) {
  final key = setting.key;
  if (!prefs.containsKey(key)) return null;
  try {
    switch (setting.type) {
      case BackupValueType.boolValue:
        return prefs.getBool(key);
      case BackupValueType.intValue:
        return prefs.getInt(key);
      case BackupValueType.doubleValue:
        return prefs.getDouble(key);
      case BackupValueType.stringValue:
        return prefs.getString(key);
      case BackupValueType.stringListValue:
        return prefs.getStringList(key);
      case BackupValueType.jsonValue:
        final raw = prefs.getString(key);
        if (raw == null) return null;
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, dynamic>) return decoded;
        } catch (_) {
          // Fall through to the raw carrier below.
        }
        return <String, dynamic>{'_raw': raw};
      case BackupValueType.enumValue:
        final index = prefs.getInt(key);
        final values = setting.enumValues!;
        if (index == null || index < 0 || index >= values.length) return null;
        return values[index].name;
    }
  } catch (_) {
    // Stored under a different type than the allowlist claims.
    return null;
  }
}

/// Why a payload value was not written.
enum BackupDiscardReason {
  unknownKey,
  wrongType,

  /// The right type, but outside the setter's range.
  outOfRange,
  excludedUntrusted,

  /// A vehicle whose id the app cannot use (`Vehicle.isValidId`).
  invalidId,

  /// A vehicle whose id (ignoring case) an earlier entry already carries.
  duplicateId,
}

class DiscardedBackupKey {
  const DiscardedBackupKey(this.key, this.reason);
  final String key;
  final BackupDiscardReason reason;

  @override
  String toString() => '$key (${reason.name})';
}

/// Writes one payload value to the preferences and returns null, or why it was
/// refused. Never throws on a wrong shape or an out-of-range value.
Future<BackupDiscardReason?> applySettingFromBackup(
  BackupSettingKey setting,
  Object? value,
  SharedPreferences prefs,
) async {
  final key = setting.key;
  switch (setting.type) {
    case BackupValueType.boolValue:
      if (value is! bool) return BackupDiscardReason.wrongType;
      await prefs.setBool(key, value);
      return null;
    case BackupValueType.intValue:
      if (value is! int) return BackupDiscardReason.wrongType;
      if (!setting.accepts(value)) return BackupDiscardReason.outOfRange;
      await prefs.setInt(key, value);
      return null;
    case BackupValueType.doubleValue:
      if (value is! num) return BackupDiscardReason.wrongType;
      if (!setting.accepts(value)) return BackupDiscardReason.outOfRange;
      await prefs.setDouble(key, value.toDouble());
      return null;
    case BackupValueType.stringValue:
      if (value is! String) return BackupDiscardReason.wrongType;
      if (!setting.accepts(value)) return BackupDiscardReason.outOfRange;
      await prefs.setString(key, value);
      return null;
    case BackupValueType.stringListValue:
      if (value is! List || value.any((e) => e is! String)) {
        return BackupDiscardReason.wrongType;
      }
      if (!setting.accepts(value)) return BackupDiscardReason.outOfRange;
      await prefs.setStringList(key, value.cast<String>());
      return null;
    case BackupValueType.jsonValue:
      if (value is Map) {
        final raw = value['_raw'];
        if (raw is String && value.length == 1) {
          await prefs.setString(key, raw);
        } else {
          await prefs.setString(key, jsonEncode(value));
        }
        return null;
      }
      if (value is String) {
        await prefs.setString(key, value);
        return null;
      }
      return BackupDiscardReason.wrongType;
    case BackupValueType.enumValue:
      if (value is! String) return BackupDiscardReason.wrongType;
      final values = setting.enumValues!;
      final currentIndex = prefs.getInt(key);
      final current = (currentIndex != null &&
              currentIndex >= 0 &&
              currentIndex < values.length)
          ? values[currentIndex]
          : values.first;
      final decoded = decodeBackupEnum(values, value, current);
      await prefs.setInt(key, decoded.index);
      return null;
  }
}

// The server's credential denylist, mirrored: PyOVMS refuses a backup containing an
// object *key* that looks like a credential (app/routers/api/config_backups.py), so
// a new setting's name can break auto-backups against an older server.
// config_backup_secrets_test.dart checks a real payload against this mirror.

const Set<String> _serverDeniedKeyNames = {
  'wifiappassword', 'wifiapssid', 'moduleapikey', 'mqtt_password', 'ovms_api_key',
  'apikey', 'api_key', 'password', 'hashed_password', 'secret', 'token',
};

const List<String> _serverDeniedKeyStems = [
  'password', 'passwd', 'secret', 'token', 'apikey', 'credential',
];

/// Whether PyOVMS would refuse a document containing this object key.
bool isServerDeniedBackupKey(String key) {
  final folded = key.toLowerCase();
  if (_serverDeniedKeyNames.contains(folded)) return true;
  final compact = folded.replaceAll('_', '').replaceAll('-', '');
  return _serverDeniedKeyStems.any(compact.contains);
}

/// PyOVMS refuses a document nested deeper than this with 422
/// (`MAX_DOCUMENT_DEPTH` in `app/routers/api/config_backups.py`). A real one is
/// about eight levels deep; the secrets test checks a collected one.
const int kServerMaxBackupDocumentDepth = 32;

/// Nesting depth as the server measures it, containers only: 1 for a flat object,
/// 2 for an object holding an object.
int backupDocumentDepth(Object? node) {
  var deepest = 0;
  final stack = <(Object?, int)>[(node, 1)];
  while (stack.isNotEmpty) {
    final (current, depth) = stack.removeLast();
    final Iterable<Object?> children;
    if (current is Map) {
      children = current.values;
    } else if (current is List) {
      children = current;
    } else {
      continue;
    }
    if (depth > deepest) deepest = depth;
    for (final child in children) {
      if (child is Map || child is List) stack.add((child, depth + 1));
    }
  }
  return deepest;
}

/// The path of the first object key in [node] the server would refuse, or null.
/// Checks keys only, never values, like the server.
String? findServerDeniedBackupKey(Object? node, [String path = r'$']) {
  if (node is Map) {
    for (final entry in node.entries) {
      final key = entry.key;
      final here = '$path.$key';
      if (key is String && isServerDeniedBackupKey(key)) return here;
      final found = findServerDeniedBackupKey(entry.value, here);
      if (found != null) return found;
    }
  } else if (node is List) {
    for (var i = 0; i < node.length; i++) {
      final found = findServerDeniedBackupKey(node[i], '$path[$i]');
      if (found != null) return found;
    }
  }
  return null;
}
