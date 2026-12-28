import 'package:ovms_connect/core/models/ovms_notification.dart';

/// How long a notification can suppress its twin. Generous, because the push takes
/// a slower path (server, push service) than the MQTT message.
const Duration notificationDuplicateWindow = Duration(minutes: 5);

/// Below this many characters a containment match says nothing: "Charging" occurs
/// in half the messages a module sends.
const int _minComparableLength = 12;

/// Whether [a] and [b] are the same event delivered by both transports: MQTT
/// `notify/<type>/...` and the server's push. Matched by containment of the
/// normalized texts, because the push puts a decoration in front of the module's
/// text (`Not charging\nSOC: 50.0% …`):
///
///     ℹ️ OVMS Info: MYCAR (charge/done): Not charging\nSOC: 50.0% …
bool isSameNotificationEvent(String a, String b) {
  final na = normalizeNotificationText(a);
  final nb = normalizeNotificationText(b);
  if (na.isEmpty || nb.isEmpty) return false;
  final shorter = na.length <= nb.length ? na : nb;
  final longer = na.length <= nb.length ? nb : na;
  if (shorter.length < _minComparableLength) return shorter == longer;
  return longer.contains(shorter);
}

/// Removes the meaningless differences between two renderings of one event: line
/// breaks vs. spaces, and case.
String normalizeNotificationText(String text) =>
    text.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

/// True when [history] already holds the event [message] describes, delivered within
/// [notificationDuplicateWindow] of [at]. The first copy to arrive is kept.
///
/// The history spans all vehicles and two cars send the same texts, so an entry
/// counts only for the same [vehicleId]. A null on either side matches any vehicle:
/// losing a genuine second event is preferred to showing one twice.
bool isDuplicateNotification(
  List<OvmsNotification> history,
  String message,
  DateTime at, {
  String? vehicleId,
}) {
  for (final existing in history) {
    final age = at.difference(existing.timestamp).abs();
    // No early exit: the history is ordered by arrival, but pushes carry the
    // server's date and background pushes are imported late.
    if (age > notificationDuplicateWindow) continue;
    if (vehicleId != null &&
        existing.vehicleId != null &&
        !existing.belongsTo(vehicleId)) {
      continue;
    }
    if (isSameNotificationEvent(existing.message, message)) return true;
  }
  return false;
}
