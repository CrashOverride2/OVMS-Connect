/// Models for the PyOVMS server's per-vehicle configuration: optional services
/// (trip tracking, charge logging), notification targets and uploaded history
/// records. All from `/api/v1`, which only a PyOVMS server has; the screen is gated
/// on `ServerProfile.isPyovms`.
library;

/// A vehicle as the server knows it, not as the app has it configured.
///
/// [dbId] is the server's row id and the only address the update endpoint accepts;
/// [vehicleId] is the module id used elsewhere. Match them by listing the
/// vehicles, never by guessing.
class PyovmsVehicleConfig {
  const PyovmsVehicleConfig({
    required this.dbId,
    required this.vehicleId,
    this.vehicleName,
    this.protocol = 'both',
    this.notificationPreference,
    this.enableTripTracking = false,
    this.enableChargeLogging = false,
    this.enableMetricHistory,
  });

  final int dbId;
  final String vehicleId;
  final String? vehicleName;

  /// `'v2'`, `'v3'` or `'both'`.
  final String protocol;

  /// Which protocol sends notifications while [protocol] is `both`. Null when the
  /// server never set one.
  final String? notificationPreference;

  final bool enableTripTracking;
  final bool enableChargeLogging;

  /// The metric history opt-in. Null when the server has no history or has it
  /// switched off server-wide; the screen then shows no switch.
  final bool? enableMetricHistory;

  // The row's enable_ntfy/email/fcm/apns/unified_push flags and its single ntfy
  // topic, e-mail and push token are deliberately not modelled: the dispatcher
  // uses them only when a channel has no row in push_subscriptions. What decides
  // delivery is [PushSubscriptionInfo].

  /// True while both protocols are active, the only case where
  /// [notificationPreference] matters.
  bool get usesBothProtocols => protocol == 'both';

  static bool _bool(dynamic value) => value == true;

  static String? _string(dynamic value) {
    if (value == null) return null;
    final text = '$value'.trim();
    return text.isEmpty ? null : text;
  }

  factory PyovmsVehicleConfig.fromJson(Map<String, dynamic> json) {
    return PyovmsVehicleConfig(
      dbId: (json['id'] as num).toInt(),
      vehicleId: '${json['vehicle_id']}',
      vehicleName: _string(json['vehicle_name']),
      protocol: _string(json['protocol']) ?? 'both',
      notificationPreference: _string(json['notification_preference']),
      enableTripTracking: _bool(json['enable_trip_tracking']),
      enableChargeLogging: _bool(json['enable_charge_logging']),
      // Absent without the history, null when switched off server-wide.
      enableMetricHistory: json['enable_metric_history'] is bool
          ? json['enable_metric_history'] as bool
          : null,
    );
  }
}

/// One kind of uploaded history record, with how many there are.
class DataLogType {
  const DataLogType({
    required this.recordType,
    required this.totalRecords,
    required this.distinctRecords,
    this.description,
    this.fields = const [],
    this.first,
    this.last,
  });

  final String recordType;
  final int totalRecords;
  final int distinctRecords;

  /// Set for record types the server defines (`*-LOG-Trip`, `*-LOG-Grid`, …), null
  /// for those invented by a vehicle module.
  final String? description;

  /// Column names for a known type; empty otherwise, and the records render as
  /// `F1..Fn`.
  final List<String> fields;

  /// Oldest and newest stored record of this type, in local time.
  final DateTime? first;
  final DateTime? last;

  factory DataLogType.fromJson(Map<String, dynamic> json) {
    return DataLogType(
      recordType: '${json['record_type']}',
      totalRecords: (json['total_records'] as num?)?.toInt() ?? 0,
      distinctRecords: (json['distinct_records'] as num?)?.toInt() ?? 0,
      description: PyovmsVehicleConfig._string(json['description']),
      fields: [
        for (final field in (json['fields'] as List? ?? const [])) '$field',
      ],
      first: DateTime.tryParse('${json['first']}')?.toLocal(),
      last: DateTime.tryParse('${json['last']}')?.toLocal(),
    );
  }
}

/// One history record: a timestamp and the comma-separated fields as stored.
class DataLogRecord {
  const DataLogRecord(
      {this.timestamp, this.recordNumber, this.fields = const []});

  final DateTime? timestamp;
  final int? recordNumber;
  final List<String> fields;

  factory DataLogRecord.fromJson(Map<String, dynamic> json) {
    return DataLogRecord(
      timestamp: DateTime.tryParse('${json['timestamp']}')?.toLocal(),
      recordNumber: (json['record_number'] as num?)?.toInt(),
      fields: [
        for (final field in (json['fields'] as List? ?? const [])) '$field',
      ],
    );
  }
}

/// One page of [DataLogRecord]s plus the headers they are read against.
class DataLogPage {
  const DataLogPage({
    required this.recordType,
    required this.headers,
    required this.records,
    required this.page,
    required this.hasMore,
    this.description,
  });

  final String recordType;

  /// Named columns where the server knows the type, `F1..Fn` otherwise. Sized to
  /// the widest record on this page, so possibly shorter than the type's fields.
  final List<String> headers;

  final List<DataLogRecord> records;
  final int page;
  final bool hasMore;
  final String? description;

  factory DataLogPage.fromJson(Map<String, dynamic> json) {
    return DataLogPage(
      recordType: '${json['record_type']}',
      headers: [
        for (final header in (json['headers'] as List? ?? const [])) '$header',
      ],
      records: [
        for (final record in (json['records'] as List? ?? const []))
          DataLogRecord.fromJson(record as Map<String, dynamic>),
      ],
      page: (json['page'] as num?)?.toInt() ?? 1,
      hasMore: json['has_more'] == true,
      description: PyovmsVehicleConfig._string(json['description']),
    );
  }
}

/// A crash report the module uploaded, already split into fields by the server.
class CrashLogEntry {
  const CrashLogEntry({
    required this.recordType,
    required this.protocol,
    this.timestamp,
    this.firmware,
    this.buildId,
    this.reasonCode,
    this.reasonText,
    this.isAbort = false,
    this.pc,
    this.excCause,
    this.crashTaskName,
    this.crashTaskPrio,
    this.runningTaskName,
    this.runningTaskPrio,
    this.backtrace,
  });

  final String recordType;

  /// `'v2'` or `'v3'`: which protocol carried the report.
  final String protocol;

  final DateTime? timestamp;
  final String? firmware;
  final String? buildId;
  final String? reasonCode;
  final String? reasonText;
  final bool isAbort;
  final String? pc;
  final String? excCause;
  final String? crashTaskName;
  final String? crashTaskPrio;
  final String? runningTaskName;
  final String? runningTaskPrio;
  final String? backtrace;

  factory CrashLogEntry.fromJson(Map<String, dynamic> json) {
    String? s(String key) => PyovmsVehicleConfig._string(json[key]);
    return CrashLogEntry(
      recordType: '${json['record_type']}',
      protocol: s('protocol') ?? 'v2',
      timestamp: DateTime.tryParse('${json['timestamp']}')?.toLocal(),
      firmware: s('firmware'),
      buildId: s('build_id'),
      reasonCode: s('reason_code'),
      reasonText: s('reason_text'),
      isAbort: json['is_abort'] == true,
      pc: s('pc'),
      excCause: s('exc_cause'),
      crashTaskName: s('crash_task_name'),
      crashTaskPrio: s('crash_task_prio'),
      runningTaskName: s('running_task_name'),
      runningTaskPrio: s('running_task_prio'),
      backtrace: s('backtrace'),
    );
  }
}

/// A debug record: free-form text as the module sent it.
class DebugLogEntry {
  const DebugLogEntry({
    required this.recordType,
    required this.protocol,
    required this.data,
    this.timestamp,
  });

  final String recordType;
  final String protocol;
  final String data;
  final DateTime? timestamp;

  factory DebugLogEntry.fromJson(Map<String, dynamic> json) {
    return DebugLogEntry(
      recordType: '${json['record_type']}',
      protocol: PyovmsVehicleConfig._string(json['protocol']) ?? 'v2',
      data: '${json['data'] ?? ''}',
      timestamp: DateTime.tryParse('${json['timestamp']}')?.toLocal(),
    );
  }
}

/// The crash and debug records of one vehicle.
class VehicleLogs {
  const VehicleLogs({
    required this.crashLogs,
    required this.debugLogs,
    this.truncated = false,
  });

  final List<CrashLogEntry> crashLogs;
  final List<DebugLogEntry> debugLogs;

  /// True when the server's response byte budget, not the requested limit, cut
  /// these lists. Must be shown, or a shortened list looks complete. Usually the
  /// debug list is cut: its records reach 64 KiB and crash reports go first. False
  /// for a server without the field, whose lists are complete.
  final bool truncated;

  bool get isEmpty => crashLogs.isEmpty && debugLogs.isEmpty;

  factory VehicleLogs.fromJson(Map<String, dynamic> json) {
    return VehicleLogs(
      crashLogs: [
        for (final entry in (json['crash_logs'] as List? ?? const []))
          CrashLogEntry.fromJson(entry as Map<String, dynamic>),
      ],
      debugLogs: [
        for (final entry in (json['debug_logs'] as List? ?? const []))
          DebugLogEntry.fromJson(entry as Map<String, dynamic>),
      ],
      truncated: json['truncated'] == true,
    );
  }
}

/// One notification target of a vehicle on the server.
///
/// [endpoint] is null for `fcm`, `apns` (a push token) and `up` (the distributor
/// URL, where posting is itself the authorisation to notify): these are
/// credentials, so the server withholds them.
class PushSubscriptionInfo {
  const PushSubscriptionInfo({
    required this.id,
    required this.pushType,
    required this.deviceId,
    required this.createdAt,
    this.endpoint,
    this.ntfyServerUrl,
    this.hasAuth = false,
    this.confirmed = true,
  });

  final int id;

  /// `'fcm'`, `'apns'`, `'up'`, `'ntfy'` or `'email'`.
  final String pushType;

  final String deviceId;
  final DateTime? createdAt;
  final String? endpoint;
  final String? ntfyServerUrl;
  final bool hasAuth;

  /// False for an e-mail address not yet confirmed through the server's link;
  /// nothing is sent there. A server before 2.8.0 omits the field and delivers at
  /// once, so absent means confirmed.
  final bool confirmed;

  /// Push types whose endpoint the server withholds. Mirrors
  /// `_CREDENTIAL_ENDPOINT_TYPES` in the server's `app/routers/api/main.py`.
  static const opaqueEndpointTypes = {'fcm', 'apns', 'up'};

  /// True when [endpoint] is null *because the server redacted it*, not because the
  /// target has none, so a tile can say "registered".
  bool get hasOpaqueEndpoint => opaqueEndpointTypes.contains(pushType);

  factory PushSubscriptionInfo.fromJson(Map<String, dynamic> json) {
    return PushSubscriptionInfo(
      id: (json['id'] as num).toInt(),
      pushType: '${json['push_type']}',
      deviceId: '${json['device_id']}',
      createdAt: DateTime.tryParse('${json['created_at']}')?.toLocal(),
      endpoint: PyovmsVehicleConfig._string(json['endpoint']),
      ntfyServerUrl: PyovmsVehicleConfig._string(json['ntfy_server_url']),
      hasAuth: json['has_auth'] == true,
      confirmed: json['confirmed'] != false,
    );
  }
}
