import 'package:latlong2/latlong.dart';

class RouteManeuver {
  final int type;
  final String instruction;
  final double distanceKm;
  final double timeSeconds;
  final int beginShapeIndex;
  final int endShapeIndex;

  const RouteManeuver({
    required this.type,
    required this.instruction,
    required this.distanceKm,
    required this.timeSeconds,
    required this.beginShapeIndex,
    required this.endShapeIndex,
  });

  factory RouteManeuver.fromJson(Map<String, dynamic> json) {
    final begin = (json['begin_shape_index'] as num).toInt();
    return RouteManeuver(
      type: (json['type'] as num).toInt(),
      instruction: json['instruction'] as String? ?? '',
      distanceKm: (json['length'] as num?)?.toDouble() ?? 0.0,
      timeSeconds: (json['time'] as num?)?.toDouble() ?? 0.0,
      beginShapeIndex: begin,
      endShapeIndex: (json['end_shape_index'] as num?)?.toInt() ?? begin,
    );
  }
}

class RouteResult {
  final List<LatLng> points;
  final List<RouteManeuver> maneuvers;
  final double totalDistanceKm;
  final double totalTimeSeconds;

  const RouteResult({
    required this.points,
    required this.maneuvers,
    required this.totalDistanceKm,
    required this.totalTimeSeconds,
  });
}
