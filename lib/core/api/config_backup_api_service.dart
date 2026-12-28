import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'package:ovms_connect/core/api/ovms_api_client.dart';
import 'package:ovms_connect/core/models/config_backup.dart';

/// Why the server refused to store a backup. The user can act on both limits:
/// delete a pinned backup, or free storage.
enum ConfigBackupLimit { manualFull, storageFull }

class ConfigBackupLimitException implements Exception {
  const ConfigBackupLimitException(this.limit, this.cause);
  final ConfigBackupLimit limit;
  final OvmsApiException cause;

  @override
  String toString() => 'ConfigBackupLimitException(${limit.name})';
}

/// The answer to an upload. [created] is the server's 201, a new row.
///
/// 200 means this device's newest row already holds the snapshot: unchanged
/// content (the row takes a new label but keeps its `created_at`, the date of
/// the content), coalesced into it, or unchanged content seen less than a
/// minute ago. Changed content is never merely acknowledged.
class ConfigBackupUploadResult {
  const ConfigBackupUploadResult({required this.summary, required this.created});
  final ConfigBackupSummary summary;
  final bool created;
}

/// What the scheduler needs from the API, small enough for a test to fake.
abstract class ConfigBackupUploader {
  Future<ConfigBackupUploadResult> upload(ConfigBackupPayload payload);
  void dispose();
}

/// `/api/v1/config-backups` on a PyOVMS server. `upload()` strips the images
/// itself, so no caller can send them to the server.
class ConfigBackupApiService extends OvmsApiClient implements ConfigBackupUploader {
  ConfigBackupApiService({
    super.client,
    Duration? timeout,
    Future<String?> Function()? ownDeviceId,
  })  : _ownDeviceId = ownDeviceId ?? _deviceIdFromPrefs,
        super(apiPath: 'v1', timeout: timeout ?? const Duration(seconds: 30));

  static const String _path = 'config-backups';

  /// The `detail` a server with the feature switched off answers 403 with.
  static const String detailDisabled = 'config_backups_disabled';

  final Future<String?> Function() _ownDeviceId;

  static Future<String?> _deviceIdFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final clientId = prefs.getString('persistent_mqtt_client_id');
    if (clientId == null || clientId.isEmpty) return null;
    return configBackupDeviceId(clientId);
  }

  Future<ConfigBackupListResult> list() async {
    final own = await _ownDeviceId();
    return getJson(_path, parse: (json) {
      final map = json as Map<String, dynamic>;
      final items = (map['items'] as List? ?? const [])
          .whereType<Map>()
          .map((m) => ConfigBackupSummary.fromJson(m.cast<String, dynamic>(), ownDeviceId: own))
          .toList();
      return ConfigBackupListResult(enabled: map['enabled'] != false, items: items);
    });
  }

  Future<ConfigBackupQuota> quota() => getJson('$_path/quota',
      parse: (json) => ConfigBackupQuota.fromJson(json as Map<String, dynamic>));

  Future<ConfigBackupPayload> fetch(int id) => getJson('$_path/$id',
      parse: (json) => ConfigBackupPayload.fromJson(json as Map<String, dynamic>));

  @override
  Future<ConfigBackupUploadResult> upload(ConfigBackupPayload payload) async {
    final stripped = payload.stripAssets();
    final own = await _ownDeviceId();
    final meta = stripped.meta;
    try {
      final (summary, status) = await postJsonWithStatus(
        _path,
        body: {
          'kind': meta.kind.name,
          if (meta.label != null) 'label': meta.label,
          if (meta.deviceId != null) 'device_id': meta.deviceId,
          if (meta.deviceName != null) 'device_name': meta.deviceName,
          // Plain JSON text: no gzip, no base64.
          'payload': jsonEncode(stripped.toJson()),
        },
        // See [ConfigBackupUploadResult]: with either status the newest row of
        // this device holds this snapshot.
        expectedStatus: const {200, 201},
        parse: (json) =>
            ConfigBackupSummary.fromJson(json as Map<String, dynamic>, ownDeviceId: own),
      );
      return ConfigBackupUploadResult(summary: summary, created: status == 201);
    } on OvmsApiException catch (e) {
      throw _asLimit(e) ?? e;
    }
  }

  /// Turns an automatic snapshot into a pinned one, the only way to keep a row
  /// the rolling window is about to evict.
  Future<ConfigBackupSummary> pin(int id) async {
    final own = await _ownDeviceId();
    try {
      return await patchJson(
        '$_path/$id',
        body: const {'kind': 'manual'},
        parse: (json) =>
            ConfigBackupSummary.fromJson(json as Map<String, dynamic>, ownDeviceId: own),
      );
    } on OvmsApiException catch (e) {
      throw _asLimit(e) ?? e;
    }
  }

  Future<void> remove(int id) => delete('$_path/$id');

  ConfigBackupLimitException? _asLimit(OvmsApiException e) => switch (e.statusCode) {
        409 => ConfigBackupLimitException(ConfigBackupLimit.manualFull, e),
        413 => ConfigBackupLimitException(ConfigBackupLimit.storageFull, e),
        _ => null,
      };
}
