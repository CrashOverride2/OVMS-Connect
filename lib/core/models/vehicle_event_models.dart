import 'package:ovms_connect/core/models/pagination.dart';

/// What a parked vehicle did on its own, besides trips and charges, from the
/// server's event log (`/api/chargelogs/v1/vehicles/{id}/events`).
enum VehicleEventKind {
  /// Climate control while parked: preconditioning, whatever started it.
  climate,

  /// The 12 V battery charged through the DC/DC converter with nothing else running
  /// ("boosting").
  auxCharge,

  /// A kind unknown to this app; shown generically.
  other,
}

/// What the server recognised an event from.
enum VehicleEventSource {
  /// The standard metrics (`v.e.hvac`, `v.e.charging12v`, …).
  metric,

  /// The module's own events (`vehicle.charge.12v.start` / `.stop`).
  event,

  /// Both: the module's event first, the metric confirming it.
  both,
}

VehicleEventSource? _parseSource(dynamic value) => switch (value) {
      'metric' => VehicleEventSource.metric,
      'event' => VehicleEventSource.event,
      'both' => VehicleEventSource.both,
      // Field missing (older server) or unknown word: null, never a guess.
      _ => null,
    };

VehicleEventKind _parseKind(dynamic value) => switch (value) {
      'climate' => VehicleEventKind.climate,
      'aux_charge' => VehicleEventKind.auxCharge,
      _ => VehicleEventKind.other,
    };

double? _double(dynamic value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

class VehicleEventSummary {
  final String id;
  final VehicleEventKind kind;
  final DateTime startTime;
  final DateTime? endTime;
  final int? durationSeconds;
  final double? startSoc;
  final double? endSoc;
  final double? latitude;
  final double? longitude;
  final double? cabinTempStart;
  final double? cabinTempEnd;
  final double? cabinSetpoint;
  final double? ambientTemp;

  /// The 12 V battery was charged during the event; for a climate event, by the
  /// DC/DC converter that runs with the heating.
  final bool auxCharged;
  final double? auxVoltageStart;
  final double? auxVoltageEnd;
  final double? auxEnergyWh;

  /// What the server recognised the event from; null when it does not say.
  final VehicleEventSource? source;

  /// Open *and* being recorded, as for a charge. If the server does not say, an open
  /// row counts as in progress, so the event being recorded is never swipeable.
  final bool inProgress;

  const VehicleEventSummary({
    required this.id,
    required this.kind,
    required this.startTime,
    this.endTime,
    this.durationSeconds,
    this.startSoc,
    this.endSoc,
    this.latitude,
    this.longitude,
    this.cabinTempStart,
    this.cabinTempEnd,
    this.cabinSetpoint,
    this.ambientTemp,
    this.auxCharged = false,
    this.auxVoltageStart,
    this.auxVoltageEnd,
    this.auxEnergyWh,
    this.source,
    this.inProgress = false,
  });

  factory VehicleEventSummary.fromJson(Map<String, dynamic> json) {
    final inProgress = json['in_progress'];
    return VehicleEventSummary(
      id: '${json['id']}',
      kind: _parseKind(json['kind']),
      startTime: DateTime.parse(json['start_time'] as String),
      endTime: json['end_time'] is String
          ? DateTime.parse(json['end_time'] as String)
          : null,
      durationSeconds: _double(json['duration_seconds'])?.toInt(),
      startSoc: _double(json['start_soc']),
      endSoc: _double(json['end_soc']),
      latitude: _double(json['latitude']),
      longitude: _double(json['longitude']),
      cabinTempStart: _double(json['cabin_temp_start']),
      cabinTempEnd: _double(json['cabin_temp_end']),
      cabinSetpoint: _double(json['cabin_setpoint']),
      ambientTemp: _double(json['ambient_temp']),
      auxCharged: json['aux_charged'] == true,
      auxVoltageStart: _double(json['aux_voltage_start']),
      auxVoltageEnd: _double(json['aux_voltage_end']),
      auxEnergyWh: _double(json['aux_energy_wh']),
      source: _parseSource(json['source']),
      inProgress:
          inProgress is bool ? inProgress : json['end_time'] == null,
    );
  }

  /// How long it ran, or up to [now] while it runs; null when unknown.
  Duration? durationAt(DateTime now) {
    final end = endTime;
    if (end != null) return end.difference(startTime);
    if (durationSeconds != null) return Duration(seconds: durationSeconds!);
    return inProgress ? now.difference(startTime) : null;
  }
}

class PaginatedVehicleEvents {
  final PaginationInfo pagination;
  final List<VehicleEventSummary> events;

  const PaginatedVehicleEvents({required this.pagination, required this.events});

  factory PaginatedVehicleEvents.fromJson(Map<String, dynamic> json) =>
      PaginatedVehicleEvents(
        pagination: PaginationInfo.fromJson(
            json['pagination'] as Map<String, dynamic>),
        events: parsePageRows(json['events'], VehicleEventSummary.fromJson,
            what: 'vehicle events'),
      );
}
