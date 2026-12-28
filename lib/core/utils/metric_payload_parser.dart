import 'package:ovms_connect/core/utils/constants.dart';

/// Turns a raw MQTT metric payload into the value stored in
/// `OvmsDataProvider.metrics`.
///
/// [relativeTopic] is the topic without the metric prefix (`v/b/soc`); it decides
/// whether the payload is a list. Payloads carry no type, so the text decides:
/// `yes`/`no` and `open`/`closed` become `bool`, anything `int.tryParse` or
/// `double.tryParse` accepts a number, the rest stays a string, including a literal
/// `N/A`, which the module does send.
dynamic parseMetricPayload(String relativeTopic, String payload) {
  if (listTopics.contains(relativeTopic)) {
    final trimmed = payload.trim();
    if (trimmed.isEmpty || trimmed.toLowerCase() == 'n/a') {
      return <String>[];
    }
    // Semicolon first: a decimal comma in a semicolon-separated list must not split
    // the entry.
    if (trimmed.contains(';')) {
      return trimmed.split(';').map((e) => e.trim()).toList();
    }
    if (trimmed.contains(',')) {
      return trimmed.split(',').map((e) => e.trim()).toList();
    }
    return [trimmed];
  }

  final lower = payload.toLowerCase();
  if (lower == 'yes' || lower == 'open') return true;
  if (lower == 'no' || lower == 'close' || lower == 'closed') return false;

  // tryParse accepts surrounding whitespace, so a padded number still parses; the
  // bool check above does not, so ` yes ` stays a string.
  final asInt = int.tryParse(payload);
  if (asInt != null) return asInt;

  final asDouble = double.tryParse(payload);
  if (asDouble != null) return asDouble;

  return payload;
}
