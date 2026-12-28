import 'package:ovms_connect/core/utils/modem_pin.dart';

class OvmsNotification {
  final String id;
  final DateTime timestamp;
  final String type;
  final String message;
  final String fullTopic;

  /// The vehicle the notification is about, or null when unknown: an old stored
  /// entry, or a push without `vehicle_id`. The history is one list for all saved
  /// vehicles; the screen's filter and the per-vehicle duplicate check key on
  /// this. Null matches no vehicle and shows under *All* only.
  final String? vehicleId;
  bool isRead;

  /// [message] is masked with [maskModemPin] here and in
  /// [OvmsNotification.fromJson], where every notification is made: the
  /// `modem.wrongpincode` alert carries the SIM PIN in clear, and neither the list
  /// nor its persisted copy may hold it.
  OvmsNotification({
    required this.id,
    required this.timestamp,
    required this.type,
    required String message,
    required this.fullTopic,
    this.vehicleId,
    this.isRead = false,
  }) : message = maskModemPin(message);

  /// An entry stored without a vehicle id takes it from its MQTT topic
  /// ([vehicleIdFromTopic]). A push entry (`push/...`) stays unassigned.
  OvmsNotification.fromJson(Map<String, dynamic> json)
      : id = json['id'] as String,
        timestamp = DateTime.parse(json['timestamp'] as String),
        type = json['type'] as String,
        message = maskModemPin(json['message'] as String),
        fullTopic = json['fullTopic'] as String,
        vehicleId = _nonEmpty(json['vehicleId']) ??
            vehicleIdFromTopic(json['fullTopic'] as String),
        isRead = json['isRead'] as bool;

  Map<String, dynamic> toJson() => {
        'id': id,
        'timestamp': timestamp.toIso8601String(),
        'type': type,
        'message': message,
        'fullTopic': fullTopic,
        if (vehicleId != null) 'vehicleId': vehicleId,
        'isRead': isRead,
      };

  /// Whether this entry is about [otherVehicleId]. Case-insensitive, since the
  /// server and the app may spell the same module id differently.
  bool belongsTo(String otherVehicleId) =>
      vehicleId != null &&
      vehicleId!.toUpperCase() == otherVehicleId.toUpperCase();

  /// The vehicle named by a notify topic `ovms/<user>/<vehicleId>/notify/...`,
  /// including the V2 (`ovms/v2/<id>/`) and direct (`ovms/direct/<id>/`) prefixes.
  /// A custom topic path has no fixed shape and yields null.
  static String? vehicleIdFromTopic(String topic) {
    final parts = topic.split('/');
    if (parts.length < 5) return null;
    if (parts[0] != 'ovms' || parts[3] != 'notify') return null;
    final id = parts[2];
    if (id.isEmpty || id == 'discovery') return null;
    return id;
  }

  static String? _nonEmpty(Object? value) =>
      value is String && value.isNotEmpty ? value : null;
}
