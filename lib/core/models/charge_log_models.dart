import 'package:ovms_connect/core/models/pagination.dart';

num _parseDynamicNum(dynamic value, {num defaultValue = 0}) {
  if (value == null) return defaultValue;
  if (value is num) return value;
  if (value is String) return num.tryParse(value) ?? defaultValue;
  return defaultValue;
}

/// The API sends ids as strings; a numeric one is stringified, not rejected.
String _parseString(dynamic value, {String fallback = ''}) {
  if (value == null) return fallback;
  if (value is String) return value;
  return value.toString();
}

/// `in_progress` as the server states it. Anything but a bool (field missing on
/// an older server, `null`, `1`, `"true"`) counts as silence, and an open row is
/// then taken as being recorded: read as false, a swipe could delete the session
/// under the recorder. The cost is an orphaned open row that cannot be swiped
/// away on such a server.
bool _parseInProgress(Map<String, dynamic> json) {
  final value = json['in_progress'];
  return value is bool ? value : json['end_time'] == null;
}

class PaginatedChargeSummary {
  final PaginationInfo pagination;
  final List<ChargeSummary> charges;

  PaginatedChargeSummary({required this.pagination, required this.charges});

  factory PaginatedChargeSummary.fromJson(Map<String, dynamic> json) {
    return PaginatedChargeSummary(
      pagination: PaginationInfo.fromJson(json['pagination'] as Map<String, dynamic>),
      charges: parsePageRows(json['charges'], ChargeSummary.fromJson,
          what: 'charges'),
    );
  }
}

class ChargeSummary {
  final String id;
  final DateTime startTime;
  final DateTime? endTime;
  final int? durationSeconds;

  /// SoC at the start of the session. Null when the server recorded none, which
  /// is not a charge from 0 %.
  final double? startSoc;
  final double? endSoc;
  final double? energyAddedKwh;
  final double? maxPowerKw;
  final double? averagePowerKw;
  final double? startLatitude;
  final double? startLongitude;
  final double? startOdometer;

  /// Open *and* being recorded. A row left open by a server restart has no end
  /// either, but is not in progress.
  final bool inProgress;

  ChargeSummary({
    required this.id,
    required this.startTime,
    this.endTime,
    this.durationSeconds,
    this.startSoc,
    this.endSoc,
    this.energyAddedKwh,
    this.maxPowerKw,
    this.averagePowerKw,
    this.startLatitude,
    this.startLongitude,
    this.startOdometer,
    this.inProgress = false,
  });

  factory ChargeSummary.fromJson(Map<String, dynamic> json) {
    return ChargeSummary(
      id: _parseString(json['id']),
      startTime: DateTime.parse(json['start_time'] as String),
      endTime:
          json['end_time'] != null ? DateTime.parse(json['end_time'] as String) : null,
      durationSeconds: json['duration_seconds'] != null
          ? _parseDynamicNum(json['duration_seconds']).toInt()
          : null,
      startSoc: json['start_soc'] != null
          ? _parseDynamicNum(json['start_soc']).toDouble()
          : null,
      endSoc:
          json['end_soc'] != null ? _parseDynamicNum(json['end_soc']).toDouble() : null,
      energyAddedKwh: json['energy_added_kwh'] != null
          ? _parseDynamicNum(json['energy_added_kwh']).toDouble()
          : null,
      maxPowerKw: json['max_power_kw'] != null
          ? _parseDynamicNum(json['max_power_kw']).toDouble()
          : null,
      averagePowerKw: json['average_power_kw'] != null
          ? _parseDynamicNum(json['average_power_kw']).toDouble()
          : null,
      startLatitude: json['start_latitude'] != null
          ? _parseDynamicNum(json['start_latitude']).toDouble()
          : null,
      startLongitude: json['start_longitude'] != null
          ? _parseDynamicNum(json['start_longitude']).toDouble()
          : null,
      startOdometer: json['start_odometer'] != null
          ? _parseDynamicNum(json['start_odometer']).toDouble()
          : null,
      inProgress: _parseInProgress(json),
    );
  }
}

class ChargeDetail extends ChargeSummary {
  final List<ChargePoint> points;

  ChargeDetail({
    required super.id,
    required super.startTime,
    super.endTime,
    super.durationSeconds,
    super.startSoc,
    super.endSoc,
    super.energyAddedKwh,
    super.maxPowerKw,
    super.averagePowerKw,
    super.startLatitude,
    super.startLongitude,
    super.startOdometer,
    super.inProgress,
    required this.points,
  });

  factory ChargeDetail.fromJson(Map<String, dynamic> json) {
    final points = parsePageRows(
        json['points'] ?? const [], ChargePoint.fromJson,
        what: 'charge points');

    return ChargeDetail(
      id: _parseString(json['id']),
      startTime: DateTime.parse(json['start_time'] as String),
      endTime:
          json['end_time'] != null ? DateTime.parse(json['end_time'] as String) : null,
      durationSeconds: json['duration_seconds'] != null
          ? _parseDynamicNum(json['duration_seconds']).toInt()
          : null,
      startSoc: json['start_soc'] != null
          ? _parseDynamicNum(json['start_soc']).toDouble()
          : null,
      endSoc:
          json['end_soc'] != null ? _parseDynamicNum(json['end_soc']).toDouble() : null,
      energyAddedKwh: json['energy_added_kwh'] != null
          ? _parseDynamicNum(json['energy_added_kwh']).toDouble()
          : null,
      maxPowerKw: json['max_power_kw'] != null
          ? _parseDynamicNum(json['max_power_kw']).toDouble()
          : null,
      averagePowerKw: json['average_power_kw'] != null
          ? _parseDynamicNum(json['average_power_kw']).toDouble()
          : null,
      startLatitude: json['start_latitude'] != null
          ? _parseDynamicNum(json['start_latitude']).toDouble()
          : null,
      startLongitude: json['start_longitude'] != null
          ? _parseDynamicNum(json['start_longitude']).toDouble()
          : null,
      startOdometer: json['start_odometer'] != null
          ? _parseDynamicNum(json['start_odometer']).toDouble()
          : null,
      inProgress: _parseInProgress(json),
      points: points,
    );
  }
}

class ChargePoint {
  final DateTime timestamp;
  final double soc;
  final double powerKw;
  final double? batteryTempC;

  ChargePoint({
    required this.timestamp,
    required this.soc,
    required this.powerKw,
    this.batteryTempC,
  });

  factory ChargePoint.fromJson(Map<String, dynamic> json) {
    return ChargePoint(
      timestamp: DateTime.parse(json['timestamp'] as String),
      soc: _parseDynamicNum(json['soc']).toDouble(),
      powerKw: _parseDynamicNum(json['power_kw']).toDouble(),
      batteryTempC: json['battery_temp_c'] != null
          ? _parseDynamicNum(json['battery_temp_c']).toDouble()
          : null,
    );
  }
}

class ChargeStatistics {
  final TotalChargeStats total;
  final List<MonthlyChargeStats> monthly;

  ChargeStatistics({required this.total, required this.monthly});

  factory ChargeStatistics.fromJson(Map<String, dynamic> json) {
    return ChargeStatistics(
      total: TotalChargeStats.fromJson(json['total'] as Map<String, dynamic>),
      monthly: parsePageRows(json['monthly'], MonthlyChargeStats.fromJson,
          what: 'monthly charge stats'),
    );
  }
}

class TotalChargeStats {
  final int totalCharges;
  final double totalEnergyKwh;
  final int totalDurationSeconds;
  final double averageEnergyKwh;
  final int averageDurationSeconds;
  final double totalSocGained;
  final double averageSocGained;

  TotalChargeStats({
    required this.totalCharges,
    required this.totalEnergyKwh,
    required this.totalDurationSeconds,
    required this.averageEnergyKwh,
    required this.averageDurationSeconds,
    required this.totalSocGained,
    required this.averageSocGained,
  });

  factory TotalChargeStats.fromJson(Map<String, dynamic> json) {
    return TotalChargeStats(
      totalCharges: _parseDynamicNum(json['total_charges']).toInt(),
      totalEnergyKwh: _parseDynamicNum(json['total_energy_kwh']).toDouble(),
      totalDurationSeconds:
          _parseDynamicNum(json['total_duration_seconds']).toInt(),
      averageEnergyKwh: _parseDynamicNum(json['average_energy_kwh']).toDouble(),
      averageDurationSeconds:
          _parseDynamicNum(json['average_duration_seconds']).toInt(),
      totalSocGained: _parseDynamicNum(json['total_soc_gained']).toDouble(),
      averageSocGained: _parseDynamicNum(json['average_soc_gained']).toDouble(),
    );
  }
}

class MonthlyChargeStats {
  final DateTime period;
  final int totalCharges;
  final double totalEnergyKwh;

  MonthlyChargeStats({
    required this.period,
    required this.totalCharges,
    required this.totalEnergyKwh,
  });

  factory MonthlyChargeStats.fromJson(Map<String, dynamic> json) {
    return MonthlyChargeStats(
      period: DateTime.parse(json['period'] as String),
      totalCharges: _parseDynamicNum(json['total_charges']).toInt(),
      totalEnergyKwh: _parseDynamicNum(json['total_energy_kwh']).toDouble(),
    );
  }
}