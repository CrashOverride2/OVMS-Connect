import 'package:ovms_connect/core/utils/app_log.dart';

/// A vehicle's metric history as PyOVMS records it
/// (`/api/v1/vehicles/{id}/history`): a few standard metrics stored as a step
/// line. A value holds until the next one, with a gap where the vehicle was not
/// heard.

double? _double(dynamic value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

/// One recordable metric, as the server lists it.
class HistoryMetricInfo {
  /// The metric's name with dots (`v.b.soc`), as in the request path.
  final String key;

  /// The server's unit for the values (`%`, `km`, `°C`, …).
  final String unit;

  /// `battery`, `aux`, `charge`, `climate`, `vehicle`, or one unknown to this app.
  final String group;

  /// Whether the server holds any value of it for this vehicle.
  final bool recorded;

  const HistoryMetricInfo({
    required this.key,
    required this.unit,
    required this.group,
    required this.recorded,
  });

  factory HistoryMetricInfo.fromJson(Map<String, dynamic> json) =>
      HistoryMetricInfo(
        key: json['key'] as String,
        unit: json['unit'] as String? ?? '',
        group: json['group'] as String? ?? '',
        recorded: json['recorded'] == true,
      );
}

/// The answer of `GET vehicles/{id}/history`.
class MetricHistoryInfo {
  final String vehicleId;

  /// False when the server records no history at all.
  final bool enabled;

  /// The owner's opt-in for this vehicle. False stops new recording; older data
  /// stays. A server without the opt-in records every vehicle, so a missing field
  /// equals [enabled].
  final bool recording;
  final int retentionDays;

  /// How long daily values are kept; 0 means forever.
  final int dailyRetentionDays;

  /// Every recordable metric, in the server's order.
  final List<HistoryMetricInfo> metrics;

  const MetricHistoryInfo({
    required this.vehicleId,
    required this.enabled,
    this.recording = true,
    required this.retentionDays,
    required this.dailyRetentionDays,
    required this.metrics,
  });

  /// The metrics with data, in the server's order.
  List<HistoryMetricInfo> get recordedMetrics =>
      metrics.where((m) => m.recorded).toList();

  /// The metric a screen opens on: the state of charge if recorded, else the first
  /// recorded one, else null.
  String? get defaultMetric {
    final recorded = recordedMetrics;
    if (recorded.isEmpty) return null;
    return recorded.any((m) => m.key == 'v.b.soc')
        ? 'v.b.soc'
        : recorded.first.key;
  }

  factory MetricHistoryInfo.fromJson(Map<String, dynamic> json) {
    final metrics = <HistoryMetricInfo>[];
    final rows = json['metrics'];
    if (rows is! List) throw const FormatException('metrics is not a list');
    for (final row in rows) {
      try {
        metrics.add(HistoryMetricInfo.fromJson(row as Map<String, dynamic>));
      } catch (e) {
        appLog('Metric history: skipped unreadable metric entry: $e');
      }
    }
    final enabled = json['enabled'] != false;
    return MetricHistoryInfo(
      vehicleId: json['vehicle_id'] as String? ?? '',
      enabled: enabled,
      recording: enabled && json['recording'] != false,
      retentionDays: (json['retention_days'] as num?)?.toInt() ?? 0,
      dailyRetentionDays: (json['daily_retention_days'] as num?)?.toInt() ?? 0,
      metrics: metrics,
    );
  }
}

enum HistoryResolution {
  /// One point per recorded change; a null value where the vehicle was not heard.
  raw,

  /// One point per day (mean, min, max), for ranges past the raw retention.
  daily,
}

/// One point of a raw series. A null [value] is a gap the line must not cross.
class RawHistoryPoint {
  final DateTime time;
  final double? value;

  const RawHistoryPoint(this.time, this.value);

  bool get isGap => value == null;
}

/// One day of a daily series. All three null is a day without data.
class DailyHistoryPoint {
  /// The day, as a local calendar date at midnight.
  final DateTime day;
  final double? mean;
  final double? min;
  final double? max;

  const DailyHistoryPoint(this.day, this.mean, this.min, this.max);

  bool get isGap => mean == null;
}

/// The answer of `GET vehicles/{id}/history/{metric}`.
class MetricHistorySeries {
  final String metric;
  final String unit;
  final DateTime from;
  final DateTime to;
  final HistoryResolution resolution;

  /// Silence in seconds after which the line breaks. Raw only; null when the
  /// server did not say.
  final double? gapSeconds;

  /// Raw only: when the reading behind the first point was taken, if the server
  /// carried an earlier reading in as a point at [from]. Shown in its tooltip. Null
  /// when the first point is a reading of its own.
  final DateTime? enteredAt;

  /// Non-empty for [HistoryResolution.raw] only.
  final List<RawHistoryPoint> rawPoints;

  /// Non-empty for [HistoryResolution.daily] only.
  final List<DailyHistoryPoint> dailyPoints;

  const MetricHistorySeries({
    required this.metric,
    required this.unit,
    required this.from,
    required this.to,
    required this.resolution,
    this.gapSeconds,
    this.enteredAt,
    this.rawPoints = const [],
    this.dailyPoints = const [],
  });

  bool get isEmpty => resolution == HistoryResolution.raw
      ? !rawPoints.any((p) => !p.isGap)
      : !dailyPoints.any((p) => !p.isGap);

  /// Every value passed through [convert] and labelled [unit]: server units (km,
  /// °C) to the user's. Gaps stay gaps.
  MetricHistorySeries converted(double Function(double) convert, String unit) {
    double? c(double? v) => v == null ? null : convert(v);
    return MetricHistorySeries(
      metric: metric,
      unit: unit,
      from: from,
      to: to,
      resolution: resolution,
      gapSeconds: gapSeconds,
      enteredAt: enteredAt,
      rawPoints: [
        for (final p in rawPoints) RawHistoryPoint(p.time, c(p.value))
      ],
      dailyPoints: [
        for (final p in dailyPoints)
          DailyHistoryPoint(p.day, c(p.mean), c(p.min), c(p.max)),
      ],
    );
  }

  /// Parses the server's answer. An unreadable point is skipped with a log line
  /// rather than failing the series.
  factory MetricHistorySeries.fromJson(Map<String, dynamic> json) {
    final resolution = json['resolution'] == 'daily'
        ? HistoryResolution.daily
        : HistoryResolution.raw;
    final rows = json['points'];
    if (rows is! List) throw const FormatException('points is not a list');
    final raw = <RawHistoryPoint>[];
    final daily = <DailyHistoryPoint>[];
    var skipped = 0;
    for (final row in rows) {
      try {
        final cells = row as List;
        if (resolution == HistoryResolution.raw) {
          raw.add(RawHistoryPoint(
            DateTime.parse(cells[0] as String),
            _double(cells[1]),
          ));
        } else {
          final d = DateTime.parse(cells[0] as String);
          daily.add(DailyHistoryPoint(
            DateTime(d.year, d.month, d.day),
            _double(cells[1]),
            cells.length > 2 ? _double(cells[2]) : null,
            cells.length > 3 ? _double(cells[3]) : null,
          ));
        }
      } catch (_) {
        skipped++;
      }
    }
    if (skipped > 0) {
      appLog('Metric history: skipped $skipped unreadable point(s) '
          'of ${json['metric']}');
    }
    return MetricHistorySeries(
      metric: json['metric'] as String? ?? '',
      unit: json['unit'] as String? ?? '',
      from: DateTime.parse(json['from'] as String),
      to: DateTime.parse(json['to'] as String),
      resolution: resolution,
      gapSeconds: _double(json['gap_seconds']),
      enteredAt: json['entered_at'] is String
          ? DateTime.tryParse(json['entered_at'] as String)
          : null,
      rawPoints: raw,
      dailyPoints: daily,
    );
  }
}

/// The history screen's curves in order, each with its colour index: `v.b.soc=0`.
/// A string list, so a backup carries it as one.
const String prefsKeyHistorySeries = 'history_series';

/// How many curves the history screen overlays.
const int kHistoryMaxSeries = 4;

/// One curve on the history chart: the metric and its index into the screen's
/// palette (a colour role, so it follows the theme).
class HistorySeriesChoice {
  final String metric;
  final int color;

  const HistorySeriesChoice(this.metric, this.color);

  String encode() => '$metric=$color';

  @override
  bool operator ==(Object other) =>
      other is HistorySeriesChoice &&
      other.metric == metric &&
      other.color == color;

  @override
  int get hashCode => Object.hash(metric, color);
}

/// [stored] as choices, normalised because a restore checks only its type: blank,
/// unreadable and repeated entries are dropped, a colour outside `0..<colorCount`
/// wraps, and the list is cut to [kHistoryMaxSeries].
List<HistorySeriesChoice> decodeHistorySeries(List<String>? stored,
    {required int colorCount}) {
  final out = <HistorySeriesChoice>[];
  for (final entry in stored ?? const <String>[]) {
    final at = entry.lastIndexOf('=');
    if (at <= 0) continue;
    final metric = entry.substring(0, at).trim();
    final color = int.tryParse(entry.substring(at + 1).trim());
    if (metric.isEmpty || color == null || color < 0) continue;
    if (out.any((c) => c.metric == metric)) continue;
    out.add(HistorySeriesChoice(metric, color % colorCount));
    if (out.length == kHistoryMaxSeries) break;
  }
  return out;
}

/// The first colour index no curve in [taken] uses; with all taken, the one after
/// the last curve's.
int nextHistoryColor(List<HistorySeriesChoice> taken, int colorCount) {
  for (var i = 0; i < colorCount; i++) {
    if (!taken.any((c) => c.color == i)) return i;
  }
  return taken.isEmpty ? 0 : (taken.last.color + 1) % colorCount;
}
