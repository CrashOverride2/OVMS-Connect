import 'dart:convert';
import 'package:latlong2/latlong.dart' as latlong;
import 'package:ovms_connect/core/models/pagination.dart';

num _parseDynamicNum(dynamic value) {
  if (value is num) return value;
  if (value is String) return num.tryParse(value) ?? 0;
  return 0;
}

double? _parseOptionalDouble(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

int? _parseOptionalInt(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}

/// The API sends ids and paths as strings; a numeric id is stringified, not
/// rejected.
String _parseString(dynamic value, {String fallback = ''}) {
  if (value == null) return fallback;
  if (value is String) return value;
  return value.toString();
}

String? _parseOptionalString(dynamic value) {
  if (value == null) return null;
  if (value is String) return value;
  return value.toString();
}

class TripSummary {
  final String id;
  final String vehicleId;

  /// `completed`, or `in_progress` for a running trip, which has no end figures.
  /// The list holds completed trips only; a running one is reached through
  /// [CurrentTrip] or its id.
  final String status;
  final DateTime startTime;
  final DateTime? endTime;
  final int? durationSeconds;
  final double? distanceKm;
  final double? distanceMiles;
  final double? socUsed;
  final double? averageSpeedKph;
  final double? averageSpeedMph;
  final String mapPreviewPath;
  /// Light-themed twin of [mapPreviewPath]. Empty for older trips and for the
  /// staticmap3 fallback, which has no styling; see [previewPathFor].
  final String mapPreviewPathLight;
  final double? startSoc;
  final double? endSoc;
  final double? energyUsedKwh;
  final double? consumptionKwhPer100km;
  final double? consumptionKwhPer100mi;

  TripSummary({
    required this.id,
    required this.vehicleId,
    this.status = 'completed',
    required this.startTime,
    this.endTime,
    this.durationSeconds,
    this.distanceKm,
    this.distanceMiles,
    this.socUsed,
    this.averageSpeedKph,
    this.averageSpeedMph,
    required this.mapPreviewPath,
    this.mapPreviewPathLight = '',
    this.startSoc,
    this.endSoc,
    this.energyUsedKwh,
    this.consumptionKwhPer100km,
    this.consumptionKwhPer100mi,
  });

  bool get isInProgress => status == 'in_progress';

  /// The preview for the given mode; the dark one when there is no light variant.
  String previewPathFor({required bool light}) =>
      light && mapPreviewPathLight.isNotEmpty
          ? mapPreviewPathLight
          : mapPreviewPath;

  factory TripSummary.fromJson(Map<String, dynamic> json) {
    return TripSummary(
      id: _parseString(json['id']),
      vehicleId: _parseString(json['vehicle_id']),
      status: _parseString(json['status'], fallback: 'completed'),
      startTime: DateTime.parse(json['start_time'] as String),
      endTime: json['end_time'] != null ? DateTime.parse(json['end_time'] as String) : null,
      durationSeconds: _parseOptionalInt(json['duration_seconds']),
      distanceKm: _parseOptionalDouble(json['distance_km']),
      distanceMiles: _parseOptionalDouble(json['distance_miles']),
      socUsed: _parseOptionalDouble(json['soc_used']),
      averageSpeedKph: _parseOptionalDouble(json['average_speed_kph']),
      averageSpeedMph: _parseOptionalDouble(json['average_speed_mph']),
      mapPreviewPath: _parseString(json['map_preview_path']),
      mapPreviewPathLight: _parseString(json['map_preview_path_light']),
      startSoc: _parseOptionalDouble(json['start_soc']),
      endSoc: _parseOptionalDouble(json['end_soc']),
      energyUsedKwh: _parseOptionalDouble(json['energy_used_kwh']),
      consumptionKwhPer100km: _parseOptionalDouble(json['consumption_kwh_per_100km']),
      consumptionKwhPer100mi: _parseOptionalDouble(json['consumption_kwh_per_100mi']),
    );
  }
}

class PaginatedTripSummary {
  final PaginationInfo pagination;
  final List<TripSummary> trips;

  PaginatedTripSummary({required this.pagination, required this.trips});

  factory PaginatedTripSummary.fromJson(Map<String, dynamic> json) {
    return PaginatedTripSummary(
      pagination: PaginationInfo.fromJson(json['pagination'] as Map<String, dynamic>),
      trips: parsePageRows(json['trips'], TripSummary.fromJson, what: 'trips'),
    );
  }
}

class TripDetail extends TripSummary {
  final List<latlong.LatLng> geojson;

  TripDetail({
    required super.id,
    required super.vehicleId,
    super.status,
    required super.startTime,
    super.endTime,
    super.durationSeconds,
    super.distanceKm,
    super.distanceMiles,
    super.socUsed,
    super.averageSpeedKph,
    super.averageSpeedMph,
    required super.mapPreviewPath,
    super.mapPreviewPathLight,
    super.startSoc,
    super.endSoc,
    super.energyUsedKwh,
    super.consumptionKwhPer100km,
    super.consumptionKwhPer100mi,
    required this.geojson,
  });

  /// A running trip with its figures so far folded in: the trip row has no end
  /// figures until it is finished, so the newest point stands in for the end and
  /// the current SoC for the end SoC.
  TripDetail withProgress(CurrentTrip current) {
    final energy = current.energyUsedKwh;
    final km = current.distanceKm;
    final per100km =
        energy != null && km != null && km > 0 ? energy / km * 100 : null;
    return TripDetail(
      id: id,
      vehicleId: vehicleId,
      status: status,
      startTime: startTime,
      endTime: current.lastPointTime,
      durationSeconds: current.durationSeconds,
      distanceKm: km,
      distanceMiles: current.distanceMiles,
      socUsed: current.socUsed,
      averageSpeedKph: current.averageSpeedKph,
      averageSpeedMph: current.averageSpeedMph,
      mapPreviewPath: mapPreviewPath,
      mapPreviewPathLight: mapPreviewPathLight,
      startSoc: startSoc ?? current.startSoc,
      endSoc: current.currentSoc,
      energyUsedKwh: energy,
      consumptionKwhPer100km: per100km,
      consumptionKwhPer100mi: per100km != null ? per100km * 1.60934 : null,
      geojson: geojson,
    );
  }

  factory TripDetail.fromJson(Map<String, dynamic> json) {
    List<latlong.LatLng> coordinates = [];

    dynamic geojsonRaw = json['geojson'];
    Map<String, dynamic>? geojsonMap;

    if (geojsonRaw is String) {
      try {
        geojsonMap = jsonDecode(geojsonRaw) as Map<String, dynamic>;
      } catch (e) {
        // Malformed GeoJSON: no route.
      }
    } else if (geojsonRaw is Map<String, dynamic>) {
      geojsonMap = geojsonRaw;
    }

    if (geojsonMap != null) {
      if (geojsonMap['coordinates'] != null && geojsonMap['coordinates'] is List) {
        final coordinatesList = geojsonMap['coordinates'] as List;
        for (var coord in coordinatesList) {
          if (coord is List && coord.length >= 2) {
            // Skip a pair with a missing half; read as 0 it would draw the route
            // through 0°/0°.
            final lon = _parseOptionalDouble(coord[0]);
            final lat = _parseOptionalDouble(coord[1]);
            if (lon == null || lat == null) continue;
            if (!lon.isFinite || !lat.isFinite) continue;
            if (lat.abs() > 90 || lon.abs() > 180) continue;
            coordinates.add(latlong.LatLng(lat, lon));
          }
        }
      }
    }

    return TripDetail(
      id: _parseString(json['id']),
      vehicleId: _parseString(json['vehicle_id']),
      status: _parseString(json['status'], fallback: 'completed'),
      startTime: DateTime.parse(json['start_time'] as String),
      endTime: json['end_time'] != null ? DateTime.parse(json['end_time'] as String) : null,
      durationSeconds: _parseOptionalInt(json['duration_seconds']),
      distanceKm: _parseOptionalDouble(json['distance_km']),
      distanceMiles: _parseOptionalDouble(json['distance_miles']),
      socUsed: _parseOptionalDouble(json['soc_used']),
      averageSpeedKph: _parseOptionalDouble(json['average_speed_kph']),
      averageSpeedMph: _parseOptionalDouble(json['average_speed_mph']),
      mapPreviewPath: _parseString(json['map_preview_path']),
      mapPreviewPathLight: _parseString(json['map_preview_path_light']),
      startSoc: _parseOptionalDouble(json['start_soc']),
      endSoc: _parseOptionalDouble(json['end_soc']),
      energyUsedKwh: _parseOptionalDouble(json['energy_used_kwh']),
      consumptionKwhPer100km: _parseOptionalDouble(json['consumption_kwh_per_100km']),
      consumptionKwhPer100mi: _parseOptionalDouble(json['consumption_kwh_per_100mi']),
      geojson: coordinates,
    );
  }
}

class TotalStats {
  final double totalDistanceKm;
  final int totalDurationSeconds;
  final int totalTrips;
  final double averageDistancePerTripKm;
  final int averageDurationPerTripSeconds;
  final double overallAverageSpeedKph;
  final double longestTripKm;
  final double shortestTripKm;
  final String? mostActiveDayOfWeek;
  final double? totalSocUsed;
  final double? totalEnergyUsedKwh;

  TotalStats({
    required this.totalDistanceKm,
    required this.totalDurationSeconds,
    required this.totalTrips,
    required this.averageDistancePerTripKm,
    required this.averageDurationPerTripSeconds,
    required this.overallAverageSpeedKph,
    required this.longestTripKm,
    required this.shortestTripKm,
    this.mostActiveDayOfWeek,
    this.totalSocUsed,
    this.totalEnergyUsedKwh,
  });

  factory TotalStats.fromJson(Map<String, dynamic> json) {
    return TotalStats(
      totalDistanceKm: _parseDynamicNum(json['total_distance_km']).toDouble(),
      totalDurationSeconds: _parseDynamicNum(json['total_duration_seconds']).toInt(),
      totalTrips: _parseDynamicNum(json['total_trips']).toInt(),
      averageDistancePerTripKm: _parseDynamicNum(json['average_distance_per_trip_km']).toDouble(),
      averageDurationPerTripSeconds: _parseDynamicNum(json['average_duration_per_trip_seconds']).toInt(),
      overallAverageSpeedKph: _parseDynamicNum(json['overall_average_speed_kph']).toDouble(),
      longestTripKm: _parseDynamicNum(json['longest_trip_km']).toDouble(),
      shortestTripKm: _parseDynamicNum(json['shortest_trip_km']).toDouble(),
      mostActiveDayOfWeek: _parseOptionalString(json['most_active_day_of_week']),
      totalSocUsed: _parseOptionalDouble(json['total_soc_used']),
      totalEnergyUsedKwh: _parseOptionalDouble(json['total_energy_used_kwh']),
    );
  }
}

class StatDetail {
  final DateTime period;
  final double totalDistanceKm;
  final int totalDurationSeconds;
  final int tripCount;
  final double averageDistancePerTripKm;
  final int averageDurationPerTripSeconds;
  final double overallAverageSpeedKph;
  final double longestTripKm;
  final double shortestTripKm;
  final String? mostActiveDayOfWeek;
  final double? totalSocUsed;
  final double? totalEnergyUsedKwh;

  StatDetail({
    required this.period,
    required this.totalDistanceKm,
    required this.totalDurationSeconds,
    required this.tripCount,
    required this.averageDistancePerTripKm,
    required this.averageDurationPerTripSeconds,
    required this.overallAverageSpeedKph,
    required this.longestTripKm,
    required this.shortestTripKm,
    this.mostActiveDayOfWeek,
    this.totalSocUsed,
    this.totalEnergyUsedKwh,
  });

  factory StatDetail.fromJson(Map<String, dynamic> json) {
    return StatDetail(
      period: DateTime.parse(json['period'] as String),
      totalDistanceKm: _parseDynamicNum(json['total_distance_km']).toDouble(),
      totalDurationSeconds: _parseDynamicNum(json['total_duration_seconds']).toInt(),
      tripCount: _parseDynamicNum(json['trip_count']).toInt(),
      averageDistancePerTripKm: _parseDynamicNum(json['average_distance_per_trip_km']).toDouble(),
      averageDurationPerTripSeconds: _parseDynamicNum(json['average_duration_per_trip_seconds']).toInt(),
      overallAverageSpeedKph: _parseDynamicNum(json['overall_average_speed_kph']).toDouble(),
      longestTripKm: _parseDynamicNum(json['longest_trip_km']).toDouble(),
      shortestTripKm: _parseDynamicNum(json['shortest_trip_km']).toDouble(),
      mostActiveDayOfWeek: _parseOptionalString(json['most_active_day_of_week']),
      totalSocUsed: _parseOptionalDouble(json['total_soc_used']),
      totalEnergyUsedKwh: _parseOptionalDouble(json['total_energy_used_kwh']),
    );
  }
}

class TripStatistics {
  final TotalStats total;
  final List<StatDetail> daily;
  final List<StatDetail> weekly;
  final List<StatDetail> monthly;

  TripStatistics({
    required this.total,
    required this.daily,
    required this.weekly,
    required this.monthly,
  });

  factory TripStatistics.fromJson(Map<String, dynamic> json) {
    return TripStatistics(
      total: TotalStats.fromJson(json['total'] as Map<String, dynamic>),
      daily: parsePageRows(json['daily'], StatDetail.fromJson, what: 'daily stats'),
      weekly: parsePageRows(json['weekly'], StatDetail.fromJson, what: 'weekly stats'),
      monthly: parsePageRows(json['monthly'], StatDetail.fromJson, what: 'monthly stats'),
    );
  }
}

/// Where a running trip is: driven, or switched off and in the server's end grace
/// period. [unknown] until the server picks the trip up again after a restart.
enum CurrentTripPhase { driving, ending, unknown }

/// The trip in progress as recorded so far (`GET vehicles/{id}/trips/current`).
/// Not final: a too short trip is discarded when it ends.
class CurrentTrip {
  final String id;
  final String vehicleId;
  final DateTime startTime;
  final double? startSoc;
  final DateTime? lastPointTime;
  final double? lastLat;
  final double? lastLon;
  final double? lastSpeedKph;
  final int? durationSeconds;
  final double? distanceKm;
  final double? distanceMiles;
  final double? averageSpeedKph;
  final double? averageSpeedMph;
  final CurrentTripPhase phase;
  final double? currentSoc;
  final double? socUsed;
  final double? energyUsedKwh;

  const CurrentTrip({
    required this.id,
    required this.vehicleId,
    required this.startTime,
    this.startSoc,
    this.lastPointTime,
    this.lastLat,
    this.lastLon,
    this.lastSpeedKph,
    this.durationSeconds,
    this.distanceKm,
    this.distanceMiles,
    this.averageSpeedKph,
    this.averageSpeedMph,
    this.phase = CurrentTripPhase.unknown,
    this.currentSoc,
    this.socUsed,
    this.energyUsedKwh,
  });

  factory CurrentTrip.fromJson(Map<String, dynamic> json) {
    DateTime? optionalTime(dynamic v) =>
        v is String ? DateTime.tryParse(v) : null;
    return CurrentTrip(
      id: _parseString(json['id']),
      vehicleId: _parseString(json['vehicle_id']),
      startTime: DateTime.parse(json['start_time'] as String),
      startSoc: _parseOptionalDouble(json['start_soc']),
      lastPointTime: optionalTime(json['last_point_time']),
      lastLat: _parseOptionalDouble(json['last_lat']),
      lastLon: _parseOptionalDouble(json['last_lon']),
      lastSpeedKph: _parseOptionalDouble(json['last_speed_kph']),
      durationSeconds: _parseOptionalInt(json['duration_seconds']),
      distanceKm: _parseOptionalDouble(json['distance_km']),
      distanceMiles: _parseOptionalDouble(json['distance_miles']),
      averageSpeedKph: _parseOptionalDouble(json['average_speed_kph']),
      averageSpeedMph: _parseOptionalDouble(json['average_speed_mph']),
      phase: switch (json['phase']) {
        'driving' => CurrentTripPhase.driving,
        'ending' => CurrentTripPhase.ending,
        _ => CurrentTripPhase.unknown,
      },
      currentSoc: _parseOptionalDouble(json['current_soc']),
      socUsed: _parseOptionalDouble(json['soc_used']),
      energyUsedKwh: _parseOptionalDouble(json['energy_used_kwh']),
    );
  }

  /// By value: the list re-reads the trip every 30 s, and an equal answer must not
  /// rebuild it.
  @override
  bool operator ==(Object other) =>
      other is CurrentTrip &&
      other.id == id &&
      other.vehicleId == vehicleId &&
      other.startTime == startTime &&
      other.startSoc == startSoc &&
      other.lastPointTime == lastPointTime &&
      other.lastLat == lastLat &&
      other.lastLon == lastLon &&
      other.lastSpeedKph == lastSpeedKph &&
      other.durationSeconds == durationSeconds &&
      other.distanceKm == distanceKm &&
      other.distanceMiles == distanceMiles &&
      other.averageSpeedKph == averageSpeedKph &&
      other.averageSpeedMph == averageSpeedMph &&
      other.phase == phase &&
      other.currentSoc == currentSoc &&
      other.socUsed == socUsed &&
      other.energyUsedKwh == energyUsedKwh;

  @override
  int get hashCode => Object.hash(
        id,
        vehicleId,
        startTime,
        startSoc,
        lastPointTime,
        lastLat,
        lastLon,
        lastSpeedKph,
        durationSeconds,
        distanceKm,
        distanceMiles,
        averageSpeedKph,
        averageSpeedMph,
        phase,
        currentSoc,
        socUsed,
        energyUsedKwh,
      );
}
