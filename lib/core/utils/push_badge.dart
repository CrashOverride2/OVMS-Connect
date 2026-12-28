import 'package:firebase_messaging/firebase_messaging.dart';

/// The badge count of a push for `AndroidNotificationDetails.number`: a positive
/// integer (JSON may carry a string), or null, which leaves the number unset
/// instead of putting a 0 on the launcher.
///
/// The server sends the unread total over all of the account's vehicles and resets
/// it on `resetAllBadges` (start, resume, going to the background). Launchers such
/// as Samsung's show the number; a Pixel only draws a dot.
int? pushBadgeNumber(Object? raw) {
  final int? value = switch (raw) {
    int v => v,
    double v when v.isFinite && v == v.truncateToDouble() => v.toInt(),
    String v => int.tryParse(v.trim()),
    _ => null,
  };
  return value != null && value > 0 ? value : null;
}

/// [pushBadgeNumber] of an FCM message: `android.notification.notification_count`
/// if set, else the data payload's `badge` (a data-only push or an older server).
int? remoteMessageBadgeNumber(RemoteMessage message) =>
    pushBadgeNumber(message.notification?.android?.count) ??
    pushBadgeNumber(message.data['badge']);
