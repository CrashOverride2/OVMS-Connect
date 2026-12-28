import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';

import 'package:ovms_connect/core/models/metric_history_models.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';

/// The history chart's arithmetic, free of widgets so it can be tested:
/// mistakes here render fine but show something untrue.

/// x of [time] on the chart: milliseconds since the epoch.
double historyX(DateTime time) => time.millisecondsSinceEpoch.toDouble();

/// Inverse of [historyX], in local time.
DateTime historyTimeOf(double x) =>
    DateTime.fromMillisecondsSinceEpoch(x.round());

/// A raw series as chart spots.
class RawHistorySpots {
  /// In time order; [FlSpot.nullSpot] where the line breaks.
  final List<FlSpot> spots;

  /// The x of every spot with no non-null neighbour. A single point has no
  /// visible length as a line, so it gets a dot.
  final Set<double> isolatedX;

  /// The spot at `to` that holds the last value, and the time of the reading it
  /// repeats, which its tooltip names. Null when the line is not held.
  final double? heldX;
  final double? heldFromX;

  const RawHistorySpots(this.spots, this.isolatedX,
      {this.heldX, this.heldFromX});
}

/// A daily series as chart spots: mean line and min/max band edges. The three
/// lists are index-aligned.
class DailyHistorySpots {
  final List<FlSpot> mean;
  final List<FlSpot> min;
  final List<FlSpot> max;
  final Set<double> isolatedX;

  const DailyHistorySpots(this.mean, this.min, this.max, this.isolatedX);
}

/// The x of a day: its local noon. The server's days are calendar days in the
/// owner's profile time zone, so only the date counts.
double dailyX(DateTime day) =>
    historyX(DateTime(day.year, day.month, day.day, 12));

/// The calendar day a [dailyX] stands for; never carries a time of day.
DateTime dailyDayOf(double x) {
  final t = historyTimeOf(x);
  return DateTime(t.year, t.month, t.day);
}

/// [series]' raw points as a step line.
///
/// - A null value breaks the line ([FlSpot.nullSpot]) and is never bridged;
///   several in a row are one break, leading and trailing ones none.
/// - A last value no more than `gap_seconds` before `to` is held to `to`.
///   Further back the vehicle went quiet, and the line ends at that reading.
RawHistorySpots buildRawHistorySpots(MetricHistorySeries series) {
  final spots = <FlSpot>[];
  for (final p in series.rawPoints) {
    final value = p.value;
    if (value == null || !value.isFinite) {
      if (spots.isNotEmpty && !spots.last.isNull()) spots.add(FlSpot.nullSpot);
      continue;
    }
    spots.add(FlSpot(historyX(p.time), value));
  }
  while (spots.isNotEmpty && spots.last.isNull()) {
    spots.removeLast();
  }

  final gap = series.gapSeconds;
  final lastReal = series.rawPoints.isEmpty ? null : series.rawPoints.last;
  if (gap != null &&
      lastReal != null &&
      lastReal.value != null &&
      spots.isNotEmpty &&
      !spots.last.isNull()) {
    final behind = series.to.difference(lastReal.time).inMilliseconds / 1000;
    if (behind > 0 && behind <= gap) {
      final from = spots.last.x;
      spots.add(FlSpot(historyX(series.to), spots.last.y));
      return RawHistorySpots(
          spots, isolatedSpotXs(spots, minSpan: _dotSpan(series)),
          heldX: spots.last.x, heldFromX: from);
    }
  }
  return RawHistorySpots(
      spots, isolatedSpotXs(spots, minSpan: _dotSpan(series)));
}

/// A run shorter than this gets a dot: a few seconds of readings have no
/// visible length on a day's chart.
double _dotSpan(MetricHistorySeries series) =>
    series.to.difference(series.from).inMilliseconds * 0.005;

/// [series]' daily points, without steps, and with a break on a day without
/// data.
DailyHistorySpots buildDailyHistorySpots(MetricHistorySeries series) {
  final mean = <FlSpot>[];
  final min = <FlSpot>[];
  final max = <FlSpot>[];
  void breakLine() {
    if (mean.isNotEmpty && !mean.last.isNull()) {
      mean.add(FlSpot.nullSpot);
      min.add(FlSpot.nullSpot);
      max.add(FlSpot.nullSpot);
    }
  }

  for (final p in series.dailyPoints) {
    final m = p.mean;
    if (m == null || !m.isFinite) {
      breakLine();
      continue;
    }
    final x = dailyX(p.day);
    mean.add(FlSpot(x, m));
    // A day with a mean but no extremes gets a band of no width.
    min.add(FlSpot(x, p.min ?? m));
    max.add(FlSpot(x, p.max ?? m));
  }
  while (mean.isNotEmpty && mean.last.isNull()) {
    mean.removeLast();
    min.removeLast();
    max.removeLast();
  }
  return DailyHistorySpots(mean, min, max, isolatedSpotXs(mean));
}

/// The x of the last point of each run between breaks that spans at most
/// [minSpan]: a single reading, or a run too short to be seen as a line. That
/// point gets the dot.
Set<double> isolatedSpotXs(List<FlSpot> spots, {double minSpan = 0}) {
  final out = <double>{};
  int? start;
  for (var i = 0; i <= spots.length; i++) {
    final isValue = i < spots.length && !spots[i].isNull();
    if (isValue) {
      start ??= i;
      continue;
    }
    if (start != null) {
      final last = spots[i - 1];
      if (last.x - spots[start].x <= minSpan) out.add(last.x);
      start = null;
    }
  }
  return out;
}

/// Latest, lowest and highest value of a series; all null without data.
class HistorySummary {
  final double? latest;
  final double? min;
  final double? max;

  const HistorySummary({this.latest, this.min, this.max});
}

/// The figures above the chart. Daily: the latest day's mean, and the extremes
/// of the range, not of the means.
HistorySummary summarizeHistory(MetricHistorySeries series) {
  double? latest;
  double? lo;
  double? hi;
  void take(double? low, double? high) {
    if (low != null && low.isFinite) lo = lo == null ? low : math.min(lo!, low);
    if (high != null && high.isFinite) {
      hi = hi == null ? high : math.max(hi!, high);
    }
  }

  if (series.resolution == HistoryResolution.raw) {
    for (final p in series.rawPoints) {
      final v = p.value;
      if (v == null || !v.isFinite) continue;
      latest = v;
      take(v, v);
    }
  } else {
    for (final p in series.dailyPoints) {
      final m = p.mean;
      if (m == null || !m.isFinite) continue;
      latest = m;
      take(p.min ?? m, p.max ?? m);
    }
  }
  return HistorySummary(latest: latest, min: lo, max: hi);
}

/// The y axis for values from [low] to [high], ending on multiples of a round
/// step. A flat series gets a span around its value.
({double min, double max, double step}) historyAxisRange(
    double low, double high) {
  if (!low.isFinite || !high.isFinite) return (min: 0, max: 1, step: 0.25);
  var lo = low;
  var hi = high;
  if (hi - lo < 1e-9) {
    final pad = lo.abs() < 1 ? 1.0 : lo.abs() * 0.05;
    lo -= pad;
    hi += pad;
  }
  final step = _niceStep((hi - lo) / 4);
  final min = (lo / step).floorToDouble() * step;
  final max = (hi / step).ceilToDouble() * step;
  return (min: min, max: max, step: step);
}

double _niceStep(double value) {
  if (value <= 0 || !value.isFinite) return 1;
  final magnitude =
      math.pow(10, (math.log(value) / math.ln10).floor()).toDouble();
  for (final factor in const [1, 2, 2.5, 5]) {
    final candidate = factor * magnitude;
    if (value <= candidate) return candidate;
  }
  return 10 * magnitude;
}

/// One y scale of the chart: the round range of every curve in one [unit].
///
/// The first unit is the chart's own y (left axis). Every other unit is mapped
/// onto it linearly ([onto]) so its curves fill the height; the second is
/// labelled on the right. Tooltips use the real value ([from]).
class HistoryScale {
  final String unit;
  final double min;
  final double max;
  final double step;

  const HistoryScale(this.unit, this.min, this.max, this.step);

  double get span => max - min;

  /// [value] in this scale as a y on a chart whose own scale is [base].
  double onto(HistoryScale base, double value) => identical(this, base)
      ? value
      : base.min + (value - min) / span * base.span;

  /// The value in this scale that a chart y of [base] stands for.
  double from(HistoryScale base, double y) =>
      identical(this, base) ? y : min + (y - base.min) / base.span * span;

  /// This scale's [step] in chart units of [base], so axis labels fall on this
  /// scale's round values.
  double stepOn(HistoryScale base) =>
      identical(this, base) ? step : step / span * base.span;
}

/// The scales of [series], one per unit in order of appearance; the first is
/// the chart's own. Each spans the extremes of its curves; a unit without a
/// value gets 0 to 1.
List<HistoryScale> historyScales(List<MetricHistorySeries> series) {
  final lows = <String, double>{};
  final highs = <String, double>{};
  final order = <String>[];
  for (final s in series) {
    if (!order.contains(s.unit)) order.add(s.unit);
    final summary = summarizeHistory(s);
    final lo = summary.min;
    final hi = summary.max;
    if (lo != null) {
      lows[s.unit] = math.min(lows[s.unit] ?? lo, lo);
    }
    if (hi != null) {
      highs[s.unit] = math.max(highs[s.unit] ?? hi, hi);
    }
  }
  return [
    for (final unit in order)
      () {
        final axis = historyAxisRange(lows[unit] ?? 0, highs[unit] ?? 1);
        return HistoryScale(unit, axis.min, axis.max, axis.step);
      }(),
  ];
}

/// Conversion and display unit for a server unit. Kilometres and degrees
/// Celsius follow the user's setting; everything else is shown as it arrives.
({double Function(double) convert, String unit}) historyDisplayUnit(
    String serverUnit, AppSettingsProvider settings) {
  // The history is always km and °C (the server converts a V2 module's miles).
  // Not [AppSettingsProvider.distanceInDisplayUnit]: it leaves the legacy "as
  // received" settings unconverted, which would label km as "mi".
  switch (serverUnit) {
    case 'km':
      final miles = settings.distanceUnitSymbol == 'mi';
      return (
        convert: miles ? (double km) => km * 0.621371 : (double km) => km,
        unit: miles ? 'mi' : 'km',
      );
    case '°C':
      final fahrenheit = settings.temperatureUnitSymbol == '°F';
      return (
        convert:
            fahrenheit ? (double c) => (c * 9.0 / 5.0) + 32.0 : (double c) => c,
        unit: fahrenheit ? '°F' : '°C',
      );
    default:
      return (convert: (double v) => v, unit: serverUnit);
  }
}

/// The time axis' label step over [span], in the units of [historyX]: a round
/// duration giving four to six labels. See [historyTimeAxis].
double historyTimeStep(Duration span) {
  const steps = [
    Duration(minutes: 5),
    Duration(minutes: 10),
    Duration(minutes: 15),
    Duration(minutes: 30),
    Duration(hours: 1),
    Duration(hours: 2),
    Duration(hours: 3),
    Duration(hours: 4),
    Duration(hours: 6),
    Duration(hours: 12),
    Duration(days: 1),
    Duration(days: 2),
    Duration(days: 3),
    Duration(days: 7),
    Duration(days: 14),
    Duration(days: 30),
    Duration(days: 61),
    Duration(days: 91),
  ];
  final target = span.inMilliseconds / 5;
  for (final step in steps) {
    if (step.inMilliseconds >= target) return step.inMilliseconds.toDouble();
  }
  return steps.last.inMilliseconds.toDouble();
}

/// Where the time axis is labelled.
///
/// fl_chart puts titles at `baselineX + k * interval` milliseconds, which
/// drifts across a daylight-saving change and never meets the first of a month.
/// So the chart asks at every five minutes (steps below an hour), hour (below a
/// day) or day, and [isLabel] keeps the calendar-aligned ones. [labelTime] is
/// the local time a label names; for day steps the nearest local midnight,
/// since 24 h steps are an hour off after the change.
class HistoryTimeAxis {
  final double interval;
  final bool Function(double x) isLabel;
  final DateTime Function(double x) labelTime;

  const HistoryTimeAxis(this.interval, this.isLabel, this.labelTime);
}

HistoryTimeAxis historyTimeAxis(Duration span, DateTime baselineLocal) {
  const hourMs = Duration.millisecondsPerHour;
  const dayMs = Duration.millisecondsPerDay;
  final step = historyTimeStep(span);
  final origin =
      DateTime(baselineLocal.year, baselineLocal.month, baselineLocal.day);

  if (step < hourMs) {
    const fiveMinutes = 5 * Duration.millisecondsPerMinute;
    final minutes = (step / Duration.millisecondsPerMinute).round();
    DateTime local(double x) => historyTimeOf(x);
    return HistoryTimeAxis(
      fiveMinutes.toDouble(),
      (x) {
        final t = local(x);
        return t.second == 0 && (t.hour * 60 + t.minute) % minutes == 0;
      },
      local,
    );
  }

  if (step < dayMs) {
    final hours = (step / hourMs).round();
    DateTime local(double x) => historyTimeOf(x);
    return HistoryTimeAxis(
      hourMs.toDouble(),
      (x) {
        final t = local(x);
        return t.minute == 0 && t.hour % hours == 0;
      },
      local,
    );
  }

  DateTime nearestMidnight(double x) {
    final t = historyTimeOf(x);
    final day = DateTime(t.year, t.month, t.day);
    return t.hour >= 12 ? DateTime(t.year, t.month, t.day + 1) : day;
  }

  final days = (step / dayMs).round();
  if (days < 30) {
    return HistoryTimeAxis(
      dayMs.toDouble(),
      (x) {
        final d = nearestMidnight(x);
        // Calendar days, counted in UTC because it has no DST.
        final index = DateTime.utc(d.year, d.month, d.day)
            .difference(DateTime.utc(origin.year, origin.month, origin.day))
            .inDays;
        return index % days == 0;
      },
      nearestMidnight,
    );
  }
  final months = days >= 91 ? 3 : (days >= 61 ? 2 : 1);
  return HistoryTimeAxis(
    dayMs.toDouble(),
    (x) {
      final d = nearestMidnight(x);
      return d.day == 1 && (d.month - 1) % months == 0;
    },
    nearestMidnight,
  );
}

/// The x-range of a daily chart: the phone's dates of `from` and `to`, but at
/// least half a day past the outer points. The server cuts days in the
/// profile's time zone, so a day may lie outside the phone's dates.
({double minX, double maxX}) dailyXRange(
    MetricHistorySeries series, List<FlSpot> spots) {
  final from = series.from.toLocal();
  final to = series.to.toLocal();
  var minX = historyX(DateTime(from.year, from.month, from.day));
  var maxX = historyX(DateTime(to.year, to.month, to.day + 1));
  const halfDay = Duration.millisecondsPerDay / 2;
  for (final s in spots) {
    if (s.x - halfDay < minX) minX = s.x - halfDay;
    if (s.x + halfDay > maxX) maxX = s.x + halfDay;
  }
  return (minX: minX, maxX: maxX);
}

/// The time a tooltip names: the reading's own; for the value held to "now" the
/// reading it repeats; for the point the server put at `from` the earlier
/// reading it carries in; for a day its calendar date.
DateTime historyTipTime(double x, bool daily, double? heldX, double? heldFromX,
    MetricHistorySeries series) {
  if (daily) return dailyDayOf(x);
  if (heldX != null && heldFromX != null && x == heldX) {
    return historyTimeOf(heldFromX);
  }
  final entered = series.enteredAt;
  if (entered != null && x == historyX(series.from)) {
    return entered.toLocal();
  }
  return historyTimeOf(x);
}

/// The part of the time axis on screen. A null window means the whole range.
class HistoryWindow {
  final double from;
  final double to;

  const HistoryWindow(this.from, this.to);

  double get span => to - from;

  @override
  bool operator ==(Object other) =>
      other is HistoryWindow && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(from, to);

  @override
  String toString() => 'HistoryWindow($from, $to)';
}

/// The smallest zoom window: a sixtieth of the range, at least five minutes
/// (the axis' finest label step), at most the range itself.
double historyMinWindowSpan(double fullSpan) => math.min(
    fullSpan,
    math.max(
        fullSpan / 60, const Duration(minutes: 5).inMilliseconds.toDouble()));

/// [window] kept inside [lowX]..[highX] and at least [historyMinWindowSpan]
/// wide; null when it covers the whole range. The input may lie anywhere, e.g.
/// after a range change.
HistoryWindow? clampHistoryWindow(
    HistoryWindow? window, double lowX, double highX) {
  if (window == null) return null;
  final full = highX - lowX;
  if (full <= 0) return null;
  final span = window.span.clamp(historyMinWindowSpan(full), full).toDouble();
  if (span >= full) return null;
  final from = window.from.clamp(lowX, highX - span).toDouble();
  return HistoryWindow(from, from + span);
}

/// The window a pinch makes. [start] is the window when the fingers came down,
/// [anchorX] the time under their focal point then. The span shrinks by [scale]
/// and the anchor follows [focalFraction] of the plot's width, so moving both
/// fingers pans.
HistoryWindow? pinchHistoryWindow({
  required double lowX,
  required double highX,
  required HistoryWindow start,
  required double anchorX,
  required double focalFraction,
  required double scale,
}) {
  final full = highX - lowX;
  if (full <= 0 || !scale.isFinite || scale <= 0) return null;
  final span =
      (start.span / scale).clamp(historyMinWindowSpan(full), full).toDouble();
  final from = anchorX - focalFraction * span;
  return clampHistoryWindow(HistoryWindow(from, from + span), lowX, highX);
}

/// Share of the visible span over which a held value turns into the next
/// reading: a few pixels at any zoom.
const double kHistoryRampShare = 0.012;

/// Points per visible span for a curved stretch: about one every three pixels
/// on a phone.
const int kHistorySamplesPerSpan = 140;

/// [spots] (with [FlSpot.nullSpot] breaks, which stay) as a smooth line through
/// every reading, sampled into short straight pieces.
///
/// A monotone cubic (Fritsch–Carlson), so it never overshoots a reading. With
/// [hold] (raw series) a value holds until just before the next one, over a
/// ramp of [kHistoryRampShare] of [window]; readings closer than the ramp join
/// as a curve. Pieces outside [window] are not subdivided.
List<FlSpot> smoothHistorySpots(
  List<FlSpot> spots, {
  required HistoryWindow window,
  required bool hold,
}) {
  final span = window.span;
  if (spots.length < 2 || span <= 0) return spots;
  final ramp = span * kHistoryRampShare;
  final out = <FlSpot>[];
  var run = <FlSpot>[];

  void flush() {
    if (run.isEmpty) return;
    if (out.isNotEmpty) out.add(FlSpot.nullSpot);
    out.addAll(_smoothRun(hold ? _holdKnots(run, ramp) : run, window));
    run = <FlSpot>[];
  }

  for (final s in spots) {
    if (s.isNull()) {
      flush();
    } else {
      run.add(s);
    }
  }
  flush();
  return out;
}

/// [run] with a knot at the end of every hold: the earlier value up to [ramp]
/// before the next reading.
List<FlSpot> _holdKnots(List<FlSpot> run, double ramp) {
  final knots = <FlSpot>[run.first];
  for (var i = 1; i < run.length; i++) {
    final a = run[i - 1];
    final b = run[i];
    if (a.y != b.y && b.x - a.x > ramp) {
      knots.add(FlSpot(b.x - ramp, a.y));
    }
    knots.add(b);
  }
  return knots;
}

/// One run without breaks, sampled through Fritsch–Carlson tangents.
List<FlSpot> _smoothRun(List<FlSpot> k, HistoryWindow window) {
  final n = k.length;
  if (n < 2) return List.of(k);
  // Secants; a repeated x (two rows in the same millisecond) is a jump.
  final d = List<double>.generate(n - 1, (i) {
    final dx = k[i + 1].x - k[i].x;
    return dx <= 0 ? 0 : (k[i + 1].y - k[i].y) / dx;
  });
  final m = List<double>.filled(n, 0);
  m[0] = d[0];
  m[n - 1] = d[n - 2];
  for (var i = 1; i < n - 1; i++) {
    m[i] = d[i - 1] * d[i] <= 0 ? 0 : (d[i - 1] + d[i]) / 2;
  }
  for (var i = 0; i < n - 1; i++) {
    if (d[i] == 0) {
      m[i] = 0;
      m[i + 1] = 0;
      continue;
    }
    final a = m[i] / d[i];
    final b = m[i + 1] / d[i];
    final h = a * a + b * b;
    if (h > 9) {
      final t = 3 / math.sqrt(h);
      m[i] = t * a * d[i];
      m[i + 1] = t * b * d[i];
    }
  }

  final out = <FlSpot>[k.first];
  for (var i = 0; i < n - 1; i++) {
    final p = k[i];
    final q = k[i + 1];
    final dx = q.x - p.x;
    final visible = q.x >= window.from && p.x <= window.to;
    final straight = d[i] == 0 || dx <= 0;
    final steps = !visible || straight
        ? 1
        : (dx / window.span * kHistorySamplesPerSpan).ceil().clamp(1, 24);
    for (var j = 1; j < steps; j++) {
      final t = j / steps;
      final t2 = t * t;
      final t3 = t2 * t;
      final y = (2 * t3 - 3 * t2 + 1) * p.y +
          (t3 - 2 * t2 + t) * dx * m[i] +
          (-2 * t3 + 3 * t2) * q.y +
          (t3 - t2) * dx * m[i + 1];
      out.add(FlSpot(p.x + t * dx, y));
    }
    out.add(q);
  }
  return out;
}
