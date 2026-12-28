import 'package:intl/intl.dart';
import 'package:ovms_connect/core/services/mqtt_connection_state.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

/// Localized text for a connection failure. The MQTT service's technical English
/// message stays in the log; only the classification reaches the UI.
String formatConnectionError(AppLocalizations l10n, MqttErrorKind? kind) {
  switch (kind) {
    case MqttErrorKind.timeout:
      return l10n.widget_connection_errorTimeout;
    case MqttErrorKind.rejected:
      return l10n.widget_connection_errorRejected;
    case MqttErrorKind.tls:
      return l10n.widget_connection_errorTls;
    case MqttErrorKind.tlsConfiguration:
      return l10n.widget_connection_errorTlsConfig;
    case MqttErrorKind.network:
      return l10n.widget_connection_errorNetwork;
    case MqttErrorKind.unknown:
    case null:
      return l10n.widget_connection_errorUnknown;
  }
}

/// Minutes each timezone abbreviation the module can emit (`strftime` `%Z`) is
/// *ahead* of UTC. Ambiguous ones (`CST`, `IST`) are left out on purpose; anything
/// not listed is treated as UTC, as the metric topics are.
const Map<String, int> _zoneAbbreviationOffsets = {
  'UTC': 0, 'GMT': 0, 'WET': 0, 'UT': 0,
  'WEST': 60, 'CET': 60, 'BST': 60,
  'CEST': 120, 'EET': 120, 'SAST': 120,
  'EEST': 180, 'MSK': 180,
  'EST': -300, 'EDT': -240, 'CDT': -300,
  'MST': -420, 'MDT': -360, 'PST': -480, 'PDT': -420,
  'AKST': -540, 'AKDT': -480, 'HST': -600,
  'JST': 540, 'KST': 540,
  'AWST': 480, 'ACST': 570, 'ACDT': 630, 'AEST': 600, 'AEDT': 660,
  'NZST': 720, 'NZDT': 780,
};

/// `yyyy-MM-dd HH:mm[:ss[.fff]]`, with `T` or a space between date and time.
final RegExp _naiveTimestampPattern =
    RegExp(r'^(\d{4})-(\d{2})-(\d{2})[T ](\d{2}):(\d{2})(?::(\d{2}))?(?:\.\d+)?$');

/// A trailing numeric UTC offset: `+0200` or `-05:00`. The minutes are required, or
/// a bare `2024-03-05` would read its day as a `-05` offset.
final RegExp _numericOffsetPattern = RegExp(r'\s?([+-])(\d{2}):?(\d{2})$');

/// A trailing zone abbreviation: the ` CEST` in `2024-03-05 16:30:00 CEST`.
final RegExp _zoneAbbreviationPattern = RegExp(r'\s+([A-Za-z]{1,5})$');

/// Splits a timestamp into its wall-clock part and how many minutes that clock is
/// ahead of UTC. An unknown trailing abbreviation is dropped and read as UTC: a
/// wrong offset beats echoing the raw payload.
(String, int) _splitTrailingZone(String raw) {
  if (raw.endsWith('Z') || raw.endsWith('z')) {
    return (raw.substring(0, raw.length - 1).trim(), 0);
  }

  final numeric = _numericOffsetPattern.firstMatch(raw);
  if (numeric != null) {
    final sign = numeric.group(1) == '-' ? -1 : 1;
    final hours = int.parse(numeric.group(2)!);
    final minutes = int.parse(numeric.group(3)!);
    return (raw.substring(0, numeric.start).trim(), sign * (hours * 60 + minutes));
  }

  final abbreviation = _zoneAbbreviationPattern.firstMatch(raw);
  if (abbreviation != null) {
    final offset = _zoneAbbreviationOffsets[abbreviation.group(1)!.toUpperCase()];
    return (raw.substring(0, abbreviation.start).trim(), offset ?? 0);
  }

  return (raw, 0);
}

/// Renders a module timestamp in the device's local time.
///
/// Accepts ISO-8601 with or without `Z` and `yyyy-MM-dd HH:mm:ss`, optionally with
/// a trailing abbreviation (`CEST`) or numeric offset (`+0200`). No zone means UTC,
/// as on the metric topics.
String formatUtcTime(dynamic utcTimeStringDyn, String locale) {
  if (utcTimeStringDyn == null ||
      utcTimeStringDyn == 'N/A' ||
      (utcTimeStringDyn is String && utcTimeStringDyn.isEmpty)) {
    return 'N/A';
  }
  final String utcTimeString = utcTimeStringDyn.toString();
  final (body, offsetMinutes) = _splitTrailingZone(utcTimeString.trim());
  final match = _naiveTimestampPattern.firstMatch(body);
  if (match == null) {
    appLog("Error formatting UTC time '$utcTimeString': unrecognised format");
    return utcTimeString;
  }

  // The fields are a wall clock in `offsetMinutes`; subtracting it yields the
  // instant.
  final wallClock = DateTime.utc(
    int.parse(match.group(1)!),
    int.parse(match.group(2)!),
    int.parse(match.group(3)!),
    int.parse(match.group(4)!),
    int.parse(match.group(5)!),
    int.parse(match.group(6) ?? '0'),
  );
  final instant = wallClock.subtract(Duration(minutes: offsetMinutes));
  return DateFormat.yMd(locale).add_Hms().format(instant.toLocal());
}

String formatDurationHHMMSS(int totalSeconds) {
  final duration = Duration(seconds: totalSeconds);
  String twoDigits(int n) => n.toString().padLeft(2, '0');
  final hours = twoDigits(duration.inHours);
  final minutes = twoDigits(duration.inMinutes.remainder(60));
  final seconds = twoDigits(duration.inSeconds.remainder(60));
  return "$hours:$minutes:$seconds";
}

String formatMonotonicTime(dynamic secondsDyn) {
  if (secondsDyn == null || secondsDyn == 'N/A') return 'N/A';
  int totalSeconds;
  if (secondsDyn is String) {
    totalSeconds = int.tryParse(secondsDyn) ?? 0;
  } else if (secondsDyn is num) {
    totalSeconds = secondsDyn.toInt();
  } else {
    return 'Invalid';
  }

  if (totalSeconds == 0 && secondsDyn.toString() != "0") return secondsDyn.toString();

  final duration = Duration(seconds: totalSeconds);
  String twoDigits(int n) => n.toString().padLeft(2, "0");
  final days = duration.inDays;
  final hours = twoDigits(duration.inHours.remainder(24));
  final minutes = twoDigits(duration.inMinutes.remainder(60));
  final seconds = twoDigits(duration.inSeconds.remainder(60));

  List<String> parts = [];
  if (days > 0) parts.add("${days}d");
  parts.add("${hours}h");
  parts.add("${minutes}m");
  parts.add("${seconds}s");
  return parts.join(' ');
}

String formatChargeDuration(AppLocalizations l10n, dynamic minutesRaw) {
  if (minutesRaw == null || minutesRaw == 'N/A') return l10n.valueNotAvailable;
  int totalMinutes;
  if (minutesRaw is String) {
    totalMinutes = int.tryParse(minutesRaw) ?? -1;
  } else if (minutesRaw is num) {
    totalMinutes = minutesRaw.toInt();
  } else {
    return l10n.valueNotAvailable;
  }

  if (totalMinutes < 0) return l10n.dashboard_calculating;
  if (totalMinutes == 0) return l10n.dashboard_complete;

  // Hours are the largest unit here: "25h 10m", not "1d 1h".
  return _largestUnits(l10n, Duration(minutes: totalMinutes),
      count: 2, withDays: false);
}

/// [span] in its largest non-zero unit and the next [count] − 1 units down, zero
/// ones left out ("1d", not "1d 0h"). Units: days (unless not [withDays]), hours,
/// minutes. A negative span counts as zero; a non-zero one under a minute reads
/// "<1m". Shared by the durations shown in words.
String _largestUnits(AppLocalizations l10n, Duration span,
    {required int count, bool withDays = true}) {
  if (span.isNegative) span = Duration.zero;
  final units = <(int, String Function(int))>[
    if (withDays) (span.inDays, l10n.durationDays),
    (withDays ? span.inHours.remainder(24) : span.inHours, l10n.durationHours),
    (span.inMinutes.remainder(60), l10n.durationMinutes),
  ];
  final first = units.indexWhere((u) => u.$1 > 0);
  if (first < 0) {
    return span > Duration.zero
        ? '<${l10n.durationMinutes(1)}'
        : l10n.durationMinutes(0);
  }
  return [
    for (var i = first; i < units.length && i < first + count; i++)
      if (i == first || units[i].$1 > 0) units[i].$2(units[i].$1),
  ].join(' ');
}

/// The sign of a change: "+", "−" (minus sign, not a hyphen) or "±" for none. Put
/// it before the *absolute* value, or a loss reads "−-2".
String changeSign(num delta) => delta > 0
    ? '+'
    : delta < 0
        ? '−'
        : '±';

/// A span in its two largest units ("2h 28m", "1d 4h", "45m"), for the timeline,
/// whose rows have no room for seconds.
String formatCompactDuration(AppLocalizations l10n, Duration span) =>
    _largestUnits(l10n, span, count: 2);

/// The age of a set of readings in its largest unit only. For the V2 connection
/// status line, where the login replay may be hours old beside "connected".
String formatDataAge(AppLocalizations l10n, Duration age) =>
    _largestUnits(l10n, age, count: 1);
