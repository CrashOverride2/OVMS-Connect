import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import 'package:ovms_connect/core/models/metric_history_models.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/screens/history/metric_history_chart_data.dart';

/// [value] with its [unit] the way the app writes it: `63.7%`, `12.4 V`.
String formatHistoryValue(
    AppSettingsProvider settings, double value, String unit, int precision) {
  final number = settings.formatNumber(value, precision: precision);
  if (unit.isEmpty) return number;
  return unit == '%' ? '$number%' : '$number $unit';
}

/// The curve colours, by role so they follow the theme. A curve stores its
/// index ([HistorySeriesChoice.color]). The first four are the most distinct,
/// so defaults use them first.
List<Color> historySeriesColors() => [
      AppColors.accentPrimary,
      AppColors.warning,
      AppColors.success,
      AppColors.accentSecondary,
      AppColors.danger,
      AppColors.info,
      AppColors.accentHighlight,
    ];

/// Length of [historySeriesColors], for code without a theme.
const int kHistorySeriesColorCount = 7;

/// The colour at [index], wrapped into the palette.
Color historySeriesColor(int index) {
  final colors = historySeriesColors();
  return colors[index % colors.length];
}

/// One curve of the chart: a series already in display units, its colour and
/// its number of decimals.
class HistoryChartLine {
  final MetricHistorySeries series;
  final Color color;
  final int precision;

  const HistoryChartLine({
    required this.series,
    required this.color,
    required this.precision,
  });
}

/// What a chart bar is: a curve's readings (invisible, but the bar a touch
/// answers), or something drawn from them (smoothed line, band edge).
class _BarRole {
  final int line;
  final bool isMain;

  /// Daily only: the day's minimum and maximum for the tooltip, index-aligned
  /// with the main bar's spots.
  final List<FlSpot>? minEdge;
  final List<FlSpot>? maxEdge;
  final double? heldX;
  final double? heldFromX;

  const _BarRole.main(this.line,
      {this.minEdge, this.maxEdge, this.heldX, this.heldFromX})
      : isMain = true;
  const _BarRole.drawn(this.line)
      : isMain = false,
        minEdge = null,
        maxEdge = null,
        heldX = null,
        heldFromX = null;
}

/// A curve's spots before drawing: the readings and, for daily series, the
/// band's edges.
class _LineSpots {
  final List<FlSpot> spots;
  final Set<double> isolatedX;
  final List<FlSpot>? min;
  final List<FlSpot>? max;
  final double? heldX;
  final double? heldFromX;

  const _LineSpots(this.spots, this.isolatedX,
      {this.min, this.max, this.heldX, this.heldFromX});
}

/// One or more metrics over a range: raw values as a smoothed line, daily ones
/// as a mean line in a min/max band. Curves in another unit than the first are
/// scaled onto the chart ([HistoryScale]); the second unit is labelled on the
/// right.
///
/// Two fingers zoom and pan the time axis, one finger reads values. The spots
/// come from `metric_history_chart_data.dart`.
class MetricHistoryChart extends StatefulWidget {
  const MetricHistoryChart({
    super.key,
    required this.lines,
    this.height = 260,
    this.window,
  });

  /// Non-empty; the first sets the left axis.
  final List<HistoryChartLine> lines;

  /// Null fills the height the chart is given.
  final double? height;

  /// The zoomed part of the time axis, null for all of it. If not given, the
  /// chart keeps its own.
  final ValueNotifier<HistoryWindow?>? window;

  @override
  State<MetricHistoryChart> createState() => _MetricHistoryChartState();
}

class _MetricHistoryChartState extends State<MetricHistoryChart> {
  static const double _axisWidth = 44;
  static const double _axisNameSize = 16;

  ValueNotifier<HistoryWindow?>? _ownWindow;
  ValueNotifier<HistoryWindow?> get _window =>
      widget.window ?? (_ownWindow ??= ValueNotifier(null));

  // Set by the last build, for the gesture handlers.
  double _lowX = 0;
  double _highX = 1;
  double _plotLeft = 0;
  double _plotWidth = 1;

  HistoryWindow? _pinchStart;
  double _pinchAnchor = 0;

  /// Made and disposed by the gesture detector.
  _PinchZoomRecognizer? _pinch;

  @override
  void dispose() {
    _ownWindow?.dispose();
    super.dispose();
  }

  double _fractionAt(double dx) =>
      ((dx - _plotLeft) / _plotWidth).clamp(0.0, 1.0).toDouble();

  void _onPinchStart(ScaleStartDetails details) {
    // A single finger belongs to the tooltip. The recognizer lets one continue
    // only after two came down.
    if (!(_pinch?.sawTwoFingers ?? false)) {
      _pinchStart = null;
      return;
    }
    final view = clampHistoryWindow(_window.value, _lowX, _highX) ??
        HistoryWindow(_lowX, _highX);
    _pinchStart = view;
    _pinchAnchor =
        view.from + _fractionAt(details.localFocalPoint.dx) * view.span;
  }

  void _onPinchUpdate(ScaleUpdateDetails details) {
    final start = _pinchStart;
    if (start == null) return;
    _window.value = pinchHistoryWindow(
      lowX: _lowX,
      highX: _highX,
      start: start,
      anchorX: _pinchAnchor,
      focalFraction: _fractionAt(details.localFocalPoint.dx),
      scale: details.scale,
    );
  }

  @override
  Widget build(BuildContext context) {
    final chart = ValueListenableBuilder<HistoryWindow?>(
      valueListenable: _window,
      builder: (context, window, _) => _chart(context, window),
    );
    final height = widget.height;
    return height == null ? chart : SizedBox(height: height, child: chart);
  }

  Widget _chart(BuildContext context, HistoryWindow? zoomed) {
    final settings = context.watch<AppSettingsProvider>();
    final l10n = AppLocalizations.of(context)!;
    final lines = widget.lines;
    final locale = settings.localeCode;
    final daily =
        lines.any((l) => l.series.resolution == HistoryResolution.daily);
    final scales = historyScales([for (final l in lines) l.series]);
    final base = scales.first;
    final right = scales.length > 1 ? scales[1] : null;
    HistoryScale scaleOf(HistoryChartLine line) =>
        scales.firstWhere((s) => s.unit == line.series.unit);

    // The readings of every curve, and the range they span.
    double? minX;
    double? maxX;
    void widen(double lo, double hi) {
      minX = minX == null || lo < minX! ? lo : minX;
      maxX = maxX == null || hi > maxX! ? hi : maxX;
    }

    final readings = <_LineSpots>[];
    for (final line in lines) {
      final series = line.series;
      final scale = scaleOf(line);
      List<FlSpot> mapped(List<FlSpot> spots) => [
            for (final s in spots)
              s.isNull() ? s : FlSpot(s.x, scale.onto(base, s.y)),
          ];
      if (series.resolution == HistoryResolution.daily) {
        final d = buildDailyHistorySpots(series);
        final range = dailyXRange(series, d.mean);
        widen(range.minX, range.maxX);
        readings.add(_LineSpots(mapped(d.mean), d.isolatedX,
            min: mapped(d.min), max: mapped(d.max)));
      } else {
        final r = buildRawHistorySpots(series);
        widen(historyX(series.from), historyX(series.to));
        readings.add(_LineSpots(mapped(r.spots), r.isolatedX,
            heldX: r.heldX, heldFromX: r.heldFromX));
      }
    }

    final lowX = minX!;
    final highX = maxX!;
    _lowX = lowX;
    _highX = highX;
    final window = clampHistoryWindow(zoomed, lowX, highX);
    final view = window ?? HistoryWindow(lowX, highX);

    final bars = <LineChartBarData>[];
    final roles = <_BarRole>[];
    final between = <BetweenBarsData>[];
    final drawn = <LineChartBarData>[];
    final drawnRoles = <_BarRole>[];

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final color = line.color;
      final r = readings[i];
      final isDaily = line.series.resolution == HistoryResolution.daily;
      FlDotData dotsFor(Set<double> isolated) => FlDotData(
            show: isolated.isNotEmpty,
            checkToShowDot: (spot, _) => isolated.contains(spot.x),
            getDotPainter: (spot, percent, bar, index) => FlDotCirclePainter(
              radius: 3,
              color: color,
              strokeWidth: 0,
              strokeColor: color,
            ),
          );
      LineChartBarData invisible(List<FlSpot> spots, {FlDotData? dots}) =>
          LineChartBarData(
            spots: spots,
            color: Colors.transparent,
            barWidth: 0,
            dotData: dots ?? const FlDotData(show: false),
          );

      // The readings: what a touch finds, plus dots for runs too short to be
      // seen as a line.
      bars.add(invisible(r.spots, dots: dotsFor(r.isolatedX)));
      roles.add(_BarRole.main(i,
          minEdge: r.min,
          maxEdge: r.max,
          heldX: r.heldX,
          heldFromX: r.heldFromX));

      final single = lines.length == 1;
      final curve = smoothHistorySpots(r.spots, window: view, hold: !isDaily);
      drawn.add(LineChartBarData(
        spots: curve,
        color: color,
        barWidth: single ? 2.5 : 2,
        isStrokeCapRound: true,
        isStrokeJoinRound: true,
        dotData: const FlDotData(show: false),
        // Only a lone raw curve is filled: several would cover each other, and
        // daily series have a band.
        belowBarData: BarAreaData(
          show: single && !isDaily,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              color.withValues(alpha: 0.22),
              color.withValues(alpha: 0.0),
            ],
          ),
        ),
      ));
      drawnRoles.add(_BarRole.drawn(i));

      if (isDaily) {
        final from = bars.length;
        bars
          ..add(
              invisible(smoothHistorySpots(r.min!, window: view, hold: false)))
          ..add(
              invisible(smoothHistorySpots(r.max!, window: view, hold: false)));
        roles
          ..add(_BarRole.drawn(i))
          ..add(_BarRole.drawn(i));
        between.add(BetweenBarsData(
          fromIndex: from,
          toIndex: from + 1,
          // Fainter with several bands, which would hide each other's lines.
          color: color.withValues(alpha: lines.length > 1 ? 0.12 : 0.18),
        ));
      }
    }
    // Lines after the bands, so a band never covers a line.
    bars.addAll(drawn);
    roles.addAll(drawnRoles);

    final fromLocal = historyTimeOf(view.from);
    final baselineLocal =
        DateTime(fromLocal.year, fromLocal.month, fromLocal.day);
    final baseline = historyX(baselineLocal);
    final timeAxis = historyTimeAxis(
        Duration(milliseconds: view.span.round()), baselineLocal);
    final spanDays = view.span / Duration.millisecondsPerDay;
    final DateFormat axisFormat = spanDays <= 1.5
        ? DateFormat.Hm(locale)
        : spanDays <= 62
            ? DateFormat.MMMd(locale)
            : DateFormat.yMMM(locale);
    final DateFormat tipFormat =
        daily ? DateFormat.yMMMEd(locale) : DateFormat.yMMMd(locale).add_Hm();
    final DateFormat tipTimeOnly =
        daily ? DateFormat.MMMd(locale) : DateFormat.Hm(locale);
    int labelPrecision(HistoryScale s) =>
        s.step >= 1 ? 0 : (s.step >= 0.1 ? 1 : 2);
    final labelStyle = TextStyle(fontSize: 10, color: AppColors.textTertiary);

    // The unit over an axis only when there are two; otherwise the figures
    // already carry it.
    Widget? axisName(HistoryScale? s) => right == null || s == null
        ? null
        : Text(s.unit.isEmpty ? '–' : s.unit, style: labelStyle);

    AxisTitles valueAxis(HistoryScale s, {required bool isRight}) => AxisTitles(
          axisNameWidget: axisName(s),
          axisNameSize: right == null ? 0 : _axisNameSize,
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: _axisWidth,
            interval: s.stepOn(base),
            getTitlesWidget: (value, meta) => Padding(
              padding: EdgeInsets.only(
                  right: isRight ? 0 : 6, left: isRight ? 6 : 0),
              child: Text(
                settings.formatNumber(s.from(base, value),
                    precision: labelPrecision(s)),
                textAlign: isRight ? TextAlign.left : TextAlign.right,
                style: labelStyle,
              ),
            ),
          ),
        );

    String valueOf(int line, double y) {
      final l = lines[line];
      return formatHistoryValue(
          settings, scaleOf(l).from(base, y), l.series.unit, l.precision);
    }

    /// The touched value; for a day also its minimum and maximum, from the
    /// band's edges at the same index.
    String tooltipValue(LineBarSpot spot) {
      final role = roles[spot.barIndex];
      final value = valueOf(role.line, spot.y);
      final minEdge = role.minEdge;
      final maxEdge = role.maxEdge;
      if (minEdge == null || maxEdge == null) return value;
      final i = spot.spotIndex;
      final min = minEdge[i].y;
      final max = maxEdge[i].y;
      if (min == spot.y && max == spot.y) return value;
      return '$value\n${valueOf(role.line, min)} – ${valueOf(role.line, max)}';
    }

    DateTime tipTime(LineBarSpot spot) {
      final role = roles[spot.barIndex];
      final series = lines[role.line].series;
      return historyTipTime(
          spot.x,
          series.resolution == HistoryResolution.daily,
          role.heldX,
          role.heldFromX,
          series);
    }

    final chart = LineChart(
      // No animation: fl_chart lerps spot by spot, which between lists of
      // different length draws lines through values nobody measured.
      duration: Duration.zero,
      LineChartData(
        minX: view.from,
        maxX: view.to,
        minY: base.min,
        maxY: base.max,
        baselineX: baseline,
        clipData: const FlClipData.all(),
        lineBarsData: bars,
        betweenBarsData: between,
        titlesData: FlTitlesData(
          topTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: right == null
              ? const AxisTitles(sideTitles: SideTitles(showTitles: false))
              : valueAxis(right, isRight: true),
          leftTitles: valueAxis(base, isRight: false),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 26,
              interval: timeAxis.interval,
              // The range's ends are no round times, so only label the steps
              // between.
              minIncluded: false,
              maxIncluded: false,
              getTitlesWidget: (value, meta) => timeAxis.isLabel(value)
                  ? Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(axisFormat.format(timeAxis.labelTime(value)),
                          style: labelStyle),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
        ),
        gridData: FlGridData(
          show: true,
          horizontalInterval: base.step,
          verticalInterval: timeAxis.interval,
          checkToShowVerticalLine: timeAxis.isLabel,
          getDrawingHorizontalLine: (_) =>
              FlLine(color: AppColors.chartGridline, strokeWidth: 1),
          getDrawingVerticalLine: (_) =>
              FlLine(color: AppColors.chartGridline, strokeWidth: 1),
        ),
        borderData: FlBorderData(show: false),
        lineTouchData: LineTouchData(
          enabled: true,
          getTouchedSpotIndicator: (bar, indexes) {
            final index = bars.indexOf(bar);
            final role = index < 0 ? null : roles[index];
            return [
              for (final _ in indexes)
                // Only a curve's readings answer a touch, not the lines drawn
                // from them.
                role != null && role.isMain
                    ? TouchedSpotIndicatorData(
                        FlLine(color: AppColors.textTertiary, strokeWidth: 1),
                        FlDotData(
                          getDotPainter: (spot, percent, b, index) =>
                              FlDotCirclePainter(
                            radius: 4,
                            color: lines[role.line].color,
                            strokeWidth: 2,
                            strokeColor: AppColors.surfaceElevated,
                          ),
                        ),
                      )
                    : null,
            ];
          },
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) =>
                AppColors.surfaceElevated.withValues(alpha: 0.95),
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            getTooltipItems: (touched) {
              final mains = [
                for (final s in touched)
                  if (roles[s.barIndex].isMain) s
              ];
              if (mains.isEmpty) {
                return [for (final _ in touched) null];
              }
              final head = mains.first;
              final headTime = tipTime(head);
              return [
                for (final spot in touched)
                  !roles[spot.barIndex].isMain
                      ? null
                      : LineTooltipItem(
                          identical(spot, head)
                              ? '${tipFormat.format(headTime)}\n'
                              : '',
                          TextStyle(
                              fontSize: 11, color: AppColors.textSecondary),
                          children: [
                            TextSpan(
                              text: tooltipValue(spot),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: lines[roles[spot.barIndex].line].color,
                              ),
                            ),
                            // A curve's nearest reading may be from another
                            // time than the first's.
                            if (!identical(spot, head) &&
                                tipFormat.format(tipTime(spot)) !=
                                    tipFormat.format(headTime))
                              TextSpan(
                                text: '  ${tipTimeOnly.format(tipTime(spot))}',
                                style: TextStyle(
                                    fontSize: 10,
                                    color: AppColors.textTertiary),
                              ),
                          ],
                        ),
              ];
            },
          ),
        ),
      ),
    );

    return LayoutBuilder(builder: (context, constraints) {
      final named = right != null ? _axisNameSize : 0.0;
      _plotLeft = _axisWidth + named;
      _plotWidth = (constraints.maxWidth -
              _plotLeft -
              (right != null ? _axisWidth + named : 0))
          .clamp(1.0, double.infinity)
          .toDouble();
      return Stack(
        children: [
          Positioned.fill(
            child: RawGestureDetector(
              gestures: {
                _PinchZoomRecognizer:
                    GestureRecognizerFactoryWithHandlers<_PinchZoomRecognizer>(
                  () => _PinchZoomRecognizer(debugOwner: this),
                  (recognizer) => _pinch = recognizer
                    ..onStart = _onPinchStart
                    ..onUpdate = _onPinchUpdate
                    ..onEnd = (_) => _pinchStart = null,
                ),
              },
              child: chart,
            ),
          ),
          if (window != null)
            Positioned(
              top: 0,
              right: right != null ? _axisWidth + named : 0,
              child: IconButton.filledTonal(
                tooltip: l10n.history_zoomReset,
                visualDensity: VisualDensity.compact,
                iconSize: 18,
                icon: const Icon(Icons.zoom_out_map),
                onPressed: () => _window.value = null,
              ),
            ),
        ],
      );
    });
  }
}

/// A scale gesture that enters the arena only when a second finger is down and
/// then claims it at once. One finger stays with the chart's tooltip drag and
/// the list's scroll.
class _PinchZoomRecognizer extends ScaleGestureRecognizer {
  _PinchZoomRecognizer({super.debugOwner});

  bool _sawTwo = false;

  /// A second finger came down since the first; stays true while any finger is
  /// left.
  bool get sawTwoFingers => _sawTwo;

  @override
  void handleEvent(PointerEvent event) {
    final second = event is PointerDownEvent && pointerCount >= 1;
    if (second) _sawTwo = true;
    super.handleEvent(event);
    // Claim at once, before the chart's drag adds up both fingers' travel and
    // takes them as a scrub.
    if (second) resolve(GestureDisposition.accepted);
  }

  @override
  void resolve(GestureDisposition disposition) {
    if (disposition == GestureDisposition.accepted && !_sawTwo) return;
    super.resolve(disposition);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    super.didStopTrackingLastPointer(pointer);
    _sawTwo = false;
  }
}
