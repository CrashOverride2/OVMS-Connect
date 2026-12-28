import 'package:material_ui/material_ui.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:ovms_connect/core/api/charge_log_api_service.dart';
import 'package:ovms_connect/core/models/charge_log_models.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import 'package:ovms_connect/core/utils/formatters.dart' as formatters;
import 'dart:math' as math;
import 'package:latlong2/latlong.dart' as latlong;
import 'package:ovms_connect/presentation/screens/map_screen.dart';
import 'package:ovms_connect/presentation/widgets/api_error_view.dart';
import 'package:ovms_connect/presentation/widgets/metric_tile.dart';
import 'package:ovms_connect/core/utils/app_log.dart';

class ChargeLogDetailScreen extends StatefulWidget {
  final String chargeId;
  final bool showAppBar;
  final VoidCallback? onBackPressed;

  const ChargeLogDetailScreen({
    super.key,
    required this.chargeId,
    this.showAppBar = true,
    this.onBackPressed,
  });

  @override
  State<ChargeLogDetailScreen> createState() => _ChargeLogDetailScreenState();
}

class _ChargeLogDetailScreenState extends State<ChargeLogDetailScreen> {
  final ChargeLogApiService _apiService = ChargeLogApiService();
  ChargeDetail? _chargeDetail;
  bool _isLoading = true;

  /// Failure of the last load, null on success. Kept as the thrown object so
  /// the view can localize by cause.
  Object? _loadError;

  @override
  void initState() {
    super.initState();
    _fetchChargeDetails();
  }

  @override
  void dispose() {
    _apiService.dispose();
    super.dispose();
  }

  Future<void> _fetchChargeDetails() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _loadError = null;
      });
    }
    try {
      final detail =
          await _apiService.getChargeDetails(chargeId: widget.chargeId);
      if (mounted) {
        setState(() {
          _chargeDetail = detail;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        appLog("[ChargeLogDetailScreen._fetchChargeDetails] ERROR: $e");
        setState(() {
          _loadError = e;
          _isLoading = false;
        });
      }
    }
  }

  /// The key figures of a charge session, in reading order: six tiles, as on
  /// the trip screen.
  List<MetricTileData> _buildMetricItems(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final settingsProvider = context.watch<AppSettingsProvider>();
    final DateFormat dateFormat = DateFormat.yMd(settingsProvider.localeCode);
    final DateFormat timeFormat = DateFormat.Hm(settingsProvider.localeCode);
    final detail = _chargeDetail!;

    final startLocal = detail.startTime.toLocal();
    final endLocal = detail.endTime?.toLocal();
    // Both dates only when the session runs past midnight.
    final String dateSubtitle = endLocal != null &&
            DateUtils.dateOnly(endLocal) != DateUtils.dateOnly(startLocal)
        ? l10n.metric_valueRange(
            dateFormat.format(startLocal), dateFormat.format(endLocal))
        : dateFormat.format(startLocal);

    String? powerSubtitle;
    if (detail.averagePowerKw != null) {
      powerSubtitle =
          'Ø ${settingsProvider.formatNumber(detail.averagePowerKw!, precision: 1)} kW';
    }

    final startSoc = detail.startSoc;
    final endSoc = detail.endSoc;
    // Rounded to the shown precision before sign and color are decided, so
    // −0.04 reads "±0.0%", not "−0.0%".
    final double? socGained = startSoc != null && endSoc != null
        ? ((endSoc - startSoc) * 10).roundToDouble() / 10
        : null;

    return <MetricTileData>[
      MetricTileData(
        icon: Icons.schedule_outlined,
        label:
            endLocal != null ? l10n.metric_timeRange : l10n.chargeLog_startTime,
        value: endLocal != null
            ? l10n.metric_valueRange(
                timeFormat.format(startLocal), timeFormat.format(endLocal))
            : timeFormat.format(startLocal),
        subtitle: dateSubtitle,
      ),
      if (detail.durationSeconds != null)
        MetricTileData(
          icon: Icons.timer_outlined,
          label: l10n.chargeLog_duration,
          value: formatters.formatDurationHHMMSS(detail.durationSeconds!),
        ),
      if (detail.energyAddedKwh != null)
        MetricTileData(
          icon: Icons.local_gas_station_outlined,
          label: l10n.chargeLog_energyAdded,
          value:
              '${settingsProvider.formatNumber(detail.energyAddedKwh!, precision: 2)} kWh',
        ),
      // Without a recorded start, show the end alone, never a gain from 0 %.
      if (startSoc != null || endSoc != null)
        MetricTileData(
          icon: Icons.battery_charging_full_outlined,
          label: socGained != null ? l10n.chargeLog_socGained : 'SoC',
          // A session can end below its start (sensor drift, very short
          // session), hence the explicit sign.
          value: socGained != null
              ? '${formatters.changeSign(socGained)}${settingsProvider.formatNumber(socGained.abs(), precision: 1)}%'
              : '${settingsProvider.formatNumber((startSoc ?? endSoc)!, precision: 1)}%',
          subtitle: socGained != null
              ? l10n.trip_socStartEndRange(
                  settingsProvider.formatNumber(startSoc!, precision: 1),
                  settingsProvider.formatNumber(endSoc!, precision: 1))
              : null,
          // The only figure here that carries a state, so the only colored one.
          valueColor: socGained != null && socGained > 0
              ? AppColors.chargingIndicator
              : null,
        ),
      if (detail.maxPowerKw != null)
        MetricTileData(
          icon: Icons.bolt_outlined,
          label: l10n.chargeLog_maxPower,
          value:
              '${settingsProvider.formatNumber(detail.maxPowerKw!, precision: 1)} kW',
          subtitle: powerSubtitle,
        ),
      // Average power without a peak reading gets its own tile.
      if (detail.maxPowerKw == null && detail.averagePowerKw != null)
        MetricTileData(
          icon: Icons.speed_outlined,
          label: l10n.chargeLog_avgPower,
          value:
              '${settingsProvider.formatNumber(detail.averagePowerKw!, precision: 1)} kW',
        ),
      if (detail.startOdometer != null)
        MetricTileData(
          icon: Icons.explore_outlined,
          label: l10n.chargeLog_odometerStart,
          value: settingsProvider.unitSystem != UnitSystem.metric
              ? '${settingsProvider.formatNumber(detail.startOdometer! * 0.621371, precision: 1)} mi'
              : '${settingsProvider.formatNumber(detail.startOdometer!, precision: 1)} km',
        ),
    ];
  }

  bool _hasValidLocation() {
    final detail = _chargeDetail;
    if (detail == null) return false;
    final lat = detail.startLatitude;
    final lon = detail.startLongitude;
    if (lat == null || lon == null) return false;
    return lat.abs() > 0.1 || lon.abs() > 0.1;
  }

  Widget _buildExpandableMap(BuildContext context) {
    if (!_hasValidLocation()) return const SizedBox.shrink();

    final lat = _chargeDetail!.startLatitude!;
    final lon = _chargeDetail!.startLongitude!;
    final l10n = AppLocalizations.of(context)!;

    return Card(
      margin: EdgeInsets.zero,
      child: Semantics(
        button: true,
        child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => MapScreen(
                initialCenter: latlong.LatLng(lat, lon),
                initialZoom: 16.0,
                markerLabel: l10n.chargeLog_chargePoint,
                showStandaloneAppBar: true,
              ),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Row(
            children: [
              Icon(Icons.map_outlined,
                  color: AppColors.accentPrimary, size: 40),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.chargePoint_location,
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l10n.chargeLog_tapToViewMap,
                      style: TextStyle(
                        color: AppColors.textTertiary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: AppColors.accentPrimary),
            ],
          ),
        ),
      ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final bodyContent = SafeArea(
      child: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
              ? ApiErrorView(error: _loadError, onRetry: _fetchChargeDetails)
              : _chargeDetail == null
                  ? Center(child: Text(l10n.tripDetail_noData))
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final screenHeight = MediaQuery.sizeOf(context).height;
                        final double contentWidth =
                            math.min(constraints.maxWidth, 1200);
                        return Align(
                          alignment: Alignment.topCenter,
                          child: SizedBox(
                            width: contentWidth,
                            child: SingleChildScrollView(
                              // The page's only gutter: every card below has
                              // margin zero.
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (_chargeDetail!.points.length > 1)
                                    ChargeHistoryChart(
                                      points: _chargeDetail!.points,
                                      height: screenHeight * 0.35,
                                    ),
                                  const SizedBox(height: 20),
                                  // Capped and centered: a tablet's content is
                                  // up to 1200 dp wide, too much for three
                                  // tiles.
                                  Center(
                                    child: ConstrainedBox(
                                      constraints:
                                          const BoxConstraints(maxWidth: 560),
                                      child: MetricTileGroup(
                                        items: _buildMetricItems(context),
                                        style: context
                                            .watch<AppSettingsProvider>()
                                            .metricLayoutStyle,
                                        padding: EdgeInsets.zero,
                                      ),
                                    ),
                                  ),
                                  if (_hasValidLocation()) ...[
                                    const SizedBox(height: 20),
                                    _buildExpandableMap(context),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
    );

    if (!widget.showAppBar) {
      return Stack(
        children: [
          bodyContent,
          Positioned(
            top: 10,
            left: 10,
            child: Material(
              color: AppColors.surfaceElevated.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(20),
              child: BackButton(
                onPressed: widget.onBackPressed,
              ),
            ),
          )
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.chargeLog_detailTitle,
            style: Theme.of(context).appBarTheme.titleTextStyle),
      ),
      body: bodyContent,
    );
  }
}

/// The charge chart's x axis: [time] is the session as it happened, [soc] the
/// charge curve proper (power over state of charge), which leaves out pauses
/// and makes sessions comparable.
enum ChargeChartXAxis { time, soc }

class ChargeHistoryChart extends StatefulWidget {
  final List<ChargePoint> points;
  final double height;

  const ChargeHistoryChart({
    super.key,
    required this.points,
    this.height = 250,
  });

  @override
  State<ChargeHistoryChart> createState() => _ChargeHistoryChartState();
}

class _ChargeHistoryChartState extends State<ChargeHistoryChart> {
  ChargeChartXAxis _xAxis = ChargeChartXAxis.time;

  /// Height of the temperature band under the main chart; small, since it is
  /// only context.
  static const double _tempBandHeight = 84;

  /// Width reserved on either side of both plot areas. The band is a second
  /// chart, so the two only line up while both reserve the same margins. Kept
  /// to the widest labels ("100%", "12,5 kW").
  static const double _leftAxisWidth = 36;
  static const double _rightAxisWidth = 46;

  /// Smallest temperature span the band shows, in display degrees. Without it,
  /// autoscaling would draw a half-degree change like a 20 K rise.
  static const double _minTempSpan = 10;

  /// The band's axis for readings from [low] to [high], in display degrees: at
  /// least [_minTempSpan] wide and two round steps from a multiple of the step.
  ///
  /// fl_chart labels the axis ends and every multiple of the interval, so ends
  /// that are no multiple would make labels overlap.
  static (double, double) temperatureAxisRange(double low, double high) {
    final span = high - low;
    // A wildly broken reading would overflow the span, and the step search
    // below cannot handle infinity.
    if (!(span * 1.2).isFinite || !(high + low).isFinite) return (low, high);
    double lo, hi;
    if (span < _minTempSpan) {
      final mid = (high + low) / 2;
      lo = mid - _minTempSpan / 2;
      hi = mid + _minTempSpan / 2;
    } else {
      lo = low - span * 0.1;
      hi = high + span * 0.1;
    }
    // Steps from [_niceStep] of 5 and up are multiples of 0.5, so the ends are
    // exact and fl_chart's multiples land on them.
    var step = _niceStep((hi - lo) / 2);
    while (true) {
      final floor = (lo / step).floorToDouble() * step;
      if (floor + 2 * step >= hi) return (floor, floor + 2 * step);
      step = _niceStep(step * 1.0001);
    }
  }

  /// A round number at or above [value], for axis tick steps.
  static double _niceStep(double value) {
    if (value <= 0) return 1;
    final magnitude = math.pow(10, (math.log(value) / math.ln10).floor())
        .toDouble();
    for (final factor in const [1, 1.5, 2, 2.5, 3, 4, 5, 6, 8]) {
      final candidate = factor * magnitude;
      if (value <= candidate) return candidate;
    }
    return 10 * magnitude;
  }

  Widget _buildLegendItem(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 16,
          height: 3,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 4),
        Text(label,
            style:
                TextStyle(fontSize: 11, color: AppColors.textTertiary)),
      ],
    );
  }

  /// Reserves the axis gutter without drawing, so both charts share one plot
  /// area.
  AxisTitles _blankAxis(double width) => AxisTitles(
        sideTitles: SideTitles(
          showTitles: true,
          reservedSize: width,
          getTitlesWidget: (_, __) => const SizedBox.shrink(),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final settingsProvider = context.watch<AppSettingsProvider>();

    if (widget.points.length < 2) return const SizedBox.shrink();

    final startTime = widget.points.first.timestamp;
    final DateFormat timeFormat = DateFormat.Hm(settingsProvider.localeCode);

    double peakPower = 0;
    double? minTempC;
    double? maxTempC;
    double minSoc = 100;
    double maxSoc = 0;
    for (final p in widget.points) {
      if (p.powerKw > peakPower) peakPower = p.powerKw;
      if (p.soc < minSoc) minSoc = p.soc;
      if (p.soc > maxSoc) maxSoc = p.soc;
      final t = p.batteryTempC;
      if (t != null) {
        // Seeded from the data; a sentinel range would clamp readings outside.
        minTempC = (minTempC == null || t < minTempC) ? t : minTempC;
        maxTempC = (maxTempC == null || t > maxTempC) ? t : maxTempC;
      }
    }

    // The axis top is a tick value, so all labels are round numbers.
    final double powerAxisMax =
        peakPower > 0 ? _niceStep(peakPower / 5) * 5 : 1;

    final bool hasTemp = minTempC != null && maxTempC != null;
    double tempLow = 0;
    double tempHigh = 0;
    if (hasTemp) {
      (tempLow, tempHigh) = temperatureAxisRange(
          settingsProvider.temperatureInDisplayUnit(minTempC),
          settingsProvider.temperatureInDisplayUnit(maxTempC));
    }

    // Offered only where SoC moved; a top-up of a percent or two would give a
    // chart one sample wide.
    final bool socAxisAvailable = maxSoc - minSoc >= 2.0;
    final ChargeChartXAxis xAxis =
        socAxisAvailable ? _xAxis : ChargeChartXAxis.time;
    final bool byTime = xAxis == ChargeChartXAxis.time;

    double xOf(ChargePoint p) => byTime
        ? p.timestamp.difference(startTime).inSeconds.toDouble()
        : p.soc;

    final ordered = [...widget.points]
      ..sort((a, b) => xOf(a).compareTo(xOf(b)));

    final List<FlSpot> socSpots = [];
    final List<FlSpot> powerSpots = [];
    final List<FlSpot> tempSpots = [];
    for (final p in ordered) {
      final x = xOf(p);
      if (byTime) {
        socSpots.add(FlSpot(x, p.soc));
        // Normalized to the SoC axis' 0-100, whose plot area it shares; the
        // right-hand axis shows the real values.
        powerSpots.add(FlSpot(x, (p.powerKw / powerAxisMax) * 100));
      } else {
        // The only series here, so power keeps its unit and the left axis reads
        // in kW.
        powerSpots.add(FlSpot(x, p.powerKw));
      }
      final t = p.batteryTempC;
      if (t != null) {
        tempSpots
            .add(FlSpot(x, settingsProvider.temperatureInDisplayUnit(t)));
      }
    }

    final double minX = byTime ? 0 : minSoc;
    final double maxX = byTime
        ? ordered.last.timestamp.difference(startTime).inSeconds.toDouble()
        : maxSoc;
    final double xInterval =
        byTime ? math.max(1, (maxX - minX) / 5) : _niceStep((maxX - minX) / 5);

    String formatX(double value) {
      if (byTime) {
        return timeFormat
            .format(startTime.add(Duration(seconds: value.toInt())).toLocal());
      }
      return '${settingsProvider.formatNumber(value, precision: 0)}%';
    }

    final tempUnit = settingsProvider.temperatureUnitSymbol;
    final bool showTempBand = hasTemp && tempSpots.length > 1;

    Widget mainChart = LineChart(
      LineChartData(
        minX: minX,
        maxX: maxX,
        minY: 0,
        maxY: byTime ? 100 : powerAxisMax,
        lineBarsData: [
          if (byTime)
            LineChartBarData(
              spots: socSpots,
              isCurved: true,
              preventCurveOverShooting: true,
              color: AppColors.info,
              barWidth: 3,
              dotData: const FlDotData(show: false),
              // Filled: SoC is the baseline the rest is read against.
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    AppColors.info.withValues(alpha: 0.22),
                    AppColors.info.withValues(alpha: 0.02),
                  ],
                ),
              ),
            ),
          LineChartBarData(
            spots: powerSpots,
            // Not curved: a spline through stepped power dips below zero
            // whenever the charger stops.
            isCurved: false,
            color: AppColors.success,
            barWidth: byTime ? 3 : 2.5,
            dotData: const FlDotData(show: false),
            belowBarData: byTime
                ? BarAreaData()
                : BarAreaData(
                    show: true,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        AppColors.success.withValues(alpha: 0.20),
                        AppColors.success.withValues(alpha: 0.02),
                      ],
                    ),
                  ),
          ),
        ],
        titlesData: FlTitlesData(
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: _leftAxisWidth,
              interval: byTime ? 20 : powerAxisMax / 5,
              getTitlesWidget: (value, meta) {
                // Labels are centred on their tick, so the lowest one would
                // overlap the temperature band's topmost label.
                if (showTempBand && value <= meta.min) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Text(
                    byTime
                        ? '${value.toInt()}%'
                        : settingsProvider.formatNumber(value,
                            precision: powerAxisMax >= 10 ? 0 : 1),
                    textAlign: TextAlign.right,
                    style: TextStyle(
                        fontSize: 10,
                        color:
                            byTime ? AppColors.info : AppColors.success),
                  ),
                );
              },
            ),
          ),
          rightTitles: byTime
              ? AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: _rightAxisWidth,
                    interval: 20,
                    getTitlesWidget: (value, meta) {
                      if (showTempBand && value <= meta.min) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: Text(
                          '${settingsProvider.formatNumber((value / 100) * powerAxisMax, precision: powerAxisMax >= 10 ? 0 : 1)} kW',
                          style: TextStyle(
                              fontSize: 10, color: AppColors.success),
                        ),
                      );
                    },
                  ),
                )
              // Reserved only to line up with the band.
              : showTempBand
                  ? _blankAxis(_rightAxisWidth)
                  : const AxisTitles(
                      sideTitles: SideTitles(showTitles: false)),
          topTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          // The x labels belong to whichever chart is at the bottom.
          bottomTitles: showTempBand
              ? const AxisTitles(sideTitles: SideTitles(showTitles: false))
              : AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 26,
                    interval: xInterval,
                    getTitlesWidget: (value, meta) => Padding(
                      padding: const EdgeInsets.only(top: 6.0),
                      child: Text(
                        formatX(value),
                        style: TextStyle(
                            fontSize: 10, color: AppColors.textTertiary),
                      ),
                    ),
                  ),
                ),
        ),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: true,
          horizontalInterval: byTime ? 20 : powerAxisMax / 5,
          // Same interval as the labels, so grid lines and labels match.
          verticalInterval: xInterval,
          getDrawingHorizontalLine: (value) =>
              FlLine(color: AppColors.chartGridline, strokeWidth: 1),
          getDrawingVerticalLine: (value) =>
              FlLine(color: AppColors.chartGridline, strokeWidth: 1),
        ),
        borderData: FlBorderData(show: false),
        lineTouchData: LineTouchData(
          enabled: true,
          // fl_chart asks every series for its nearest sample at the touched x,
          // so one touch reads the whole column.
          touchSpotThreshold: 24,
          getTouchedSpotIndicator: (barData, indexes) => indexes
              .map((_) => TouchedSpotIndicatorData(
                    FlLine(color: AppColors.textTertiary, strokeWidth: 1),
                    FlDotData(
                      getDotPainter: (spot, percent, bar, index) =>
                          FlDotCirclePainter(
                        radius: 4,
                        color: bar.color ?? AppColors.accentPrimary,
                        strokeWidth: 2,
                        strokeColor: AppColors.surfaceElevated,
                      ),
                    ),
                  ))
              .toList(),
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) =>
                AppColors.surfaceElevated.withValues(alpha: 0.95),
            getTooltipItems: (touchedSpots) {
              return touchedSpots.asMap().entries.map((entry) {
                final spot = entry.value;
                final bool isSoc = byTime && spot.barIndex == 0;
                final String text = isSoc
                    ? '${settingsProvider.formatNumber(spot.y, precision: 1)}%'
                    : '${settingsProvider.formatNumber(byTime ? (spot.y / 100) * powerAxisMax : spot.y, precision: 1)} kW';
                final Color color =
                    isSoc ? AppColors.info : AppColors.success;
                return LineTooltipItem(
                  text,
                  TextStyle(
                      color: color,
                      fontWeight: FontWeight.bold,
                      fontSize: 12),
                  // The first entry also names the x position of the reading.
                  children: entry.key == 0
                      ? [
                          TextSpan(
                            text: '\n${formatX(spot.x)}',
                            style: TextStyle(
                                color: AppColors.textTertiary,
                                fontWeight: FontWeight.normal,
                                fontSize: 10),
                          ),
                        ]
                      : null,
                );
              }).toList();
            },
          ),
        ),
        clipData: const FlClipData.all(),
      ),
    );

    Widget? tempBand;
    if (showTempBand) {
      tempBand = LineChart(
        LineChartData(
          minX: minX,
          maxX: maxX,
          minY: tempLow,
          maxY: tempHigh,
          lineBarsData: [
            LineChartBarData(
              spots: tempSpots,
              isCurved: true,
              preventCurveOverShooting: true,
              color: AppColors.accentSecondary,
              barWidth: 2,
              dotData: const FlDotData(show: false),
            ),
          ],
          titlesData: FlTitlesData(
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: _leftAxisWidth,
                interval: (tempHigh - tempLow) / 2,
                getTitlesWidget: (value, meta) => Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Text(
                    '${settingsProvider.formatNumber(value, precision: 0)}$tempUnit',
                    textAlign: TextAlign.right,
                    style: TextStyle(
                        fontSize: 9, color: AppColors.accentSecondary),
                  ),
                ),
              ),
            ),
            rightTitles: _blankAxis(_rightAxisWidth),
            topTitles:
                const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 26,
                interval: xInterval,
                getTitlesWidget: (value, meta) => Padding(
                  padding: const EdgeInsets.only(top: 6.0),
                  child: Text(
                    formatX(value),
                    style: TextStyle(
                        fontSize: 10, color: AppColors.textTertiary),
                  ),
                ),
              ),
            ),
          ),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: true,
            horizontalInterval: (tempHigh - tempLow) / 2,
            verticalInterval: xInterval,
            getDrawingHorizontalLine: (value) =>
                FlLine(color: AppColors.chartGridline, strokeWidth: 1),
            getDrawingVerticalLine: (value) =>
                FlLine(color: AppColors.chartGridline, strokeWidth: 1),
          ),
          borderData: FlBorderData(show: false),
          lineTouchData: LineTouchData(
            enabled: true,
            touchSpotThreshold: 24,
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (_) =>
                  AppColors.surfaceElevated.withValues(alpha: 0.95),
              getTooltipItems: (touchedSpots) => touchedSpots
                  .map((spot) => LineTooltipItem(
                        '${settingsProvider.formatNumber(spot.y, precision: 1)}$tempUnit',
                        TextStyle(
                            color: AppColors.accentSecondary,
                            fontWeight: FontWeight.bold,
                            fontSize: 12),
                      ))
                  .toList(),
            ),
          ),
          clipData: const FlClipData.all(),
        ),
      );
    }

    return Card(
      // The page already provides the gutter.
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 16, 8, 12),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.chargeLog_chargeCurve,
                    style: theme.textTheme.titleLarge,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (socAxisAvailable)
                  SegmentedButton<ChargeChartXAxis>(
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    segments: [
                      ButtonSegment(
                        value: ChargeChartXAxis.time,
                        label: Text(l10n.chargeLog_xAxisTime),
                        tooltip: l10n.chargeLog_xAxisLabel,
                      ),
                      ButtonSegment(
                        value: ChargeChartXAxis.soc,
                        label: Text(l10n.chargeLog_xAxisSoc),
                        tooltip: l10n.chargeLog_xAxisLabel,
                      ),
                    ],
                    selected: {xAxis},
                    showSelectedIcon: false,
                    onSelectionChanged: (selection) =>
                        setState(() => _xAxis = selection.first),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 16,
              children: [
                if (byTime)
                  _buildLegendItem(
                      '${l10n.chargeLog_seriesSoc} (%)', AppColors.info),
                _buildLegendItem(
                    '${l10n.chargeLog_seriesPower} (kW)', AppColors.success),
                if (showTempBand)
                  _buildLegendItem(
                      '${l10n.chargeLog_seriesTemp} ($tempUnit)',
                      AppColors.accentSecondary),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: showTempBand
                  ? math.max(120, widget.height - _tempBandHeight)
                  : widget.height,
              child: mainChart,
            ),
            if (tempBand != null) ...[
              // Room for the band's topmost label, which is centred on its
              // ceiling and reaches into this gap.
              const SizedBox(height: 12),
              SizedBox(height: _tempBandHeight, child: tempBand),
            ],
          ],
        ),
      ),
    );
  }
}
