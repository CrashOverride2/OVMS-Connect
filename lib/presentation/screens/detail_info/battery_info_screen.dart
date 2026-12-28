import 'package:material_ui/material_ui.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:provider/provider.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/providers/metric_watch.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/services/mqtt_service.dart';
import 'package:ovms_connect/presentation/widgets/cell_bar_chart_widget.dart';
import 'package:ovms_connect/presentation/widgets/cell_line_chart_widget.dart';
import 'package:ovms_connect/presentation/screens/detail_info/advanced_battery_metrics_screen.dart';
import 'package:ovms_connect/core/utils/constants.dart' as constants;
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/detail_info/metric_detail_view.dart';
import 'package:ovms_connect/presentation/widgets/metric_refresh_indicator.dart';
import 'package:ovms_connect/presentation/widgets/vehicle_overlays.dart' show isAlertLevel;

/// The cell arrays whose values the charts read, plus the readings that decide
/// whether the "advanced" button is offered. The scalar cards come from
/// [_sections] and subscribe individually, so a SoC update does not rebuild
/// the charts.
const List<String> _cellAndGateTopics = [
  constants.topicVBCellTemps,
  constants.topicVBCellTempsAlert,
  constants.topicVBCellTempsMax,
  constants.topicVBCellTempsMin,
  constants.topicVBCellVoltages,
  constants.topicVBCellVoltagesAlert,
  constants.topicVBCellVoltagesMax,
  constants.topicVBCellVoltagesMin,
  constants.topicVBCellTempsDevMax,
  constants.topicVBCellVoltagesDevMax,
  constants.topicVBPLevelMin,
  constants.topicVBPTempMin,
  constants.topicVBPVoltageMin,
];

/// The scalar cards. The cell charts are not a table and stay hand-built.
const List<MetricSection> _sections = [
  MetricSection(fields: [
    MetricField(
      topic: constants.topicVBSoc,
      title: _socTitle,
      format: MetricFormat.number,
      precision: 1,
      unit: '%',
      icon: Icons.battery_std_outlined,
    ),
    MetricField(
      topic: constants.topicVBSoH,
      title: _sohTitle,
      format: MetricFormat.number,
      precision: 2,
      unit: '%',
      icon: Icons.health_and_safety_outlined,
    ),
    MetricField(
      topic: constants.topicVBRangeEst,
      title: _rangeEstTitle,
      format: MetricFormat.distance,
      icon: Icons.route_outlined,
    ),
    MetricField(
      topic: constants.topicVBRangeFull,
      title: _rangeFullTitle,
      format: MetricFormat.distance,
      icon: Icons.all_out_outlined,
    ),
    MetricField(
      topic: constants.topicVBRangeIdeal,
      title: _rangeIdealTitle,
      format: MetricFormat.distance,
      icon: Icons.all_out_sharp,
    ),
    MetricField(
      topic: constants.topicVBRangeSpeed,
      title: _rangeSpeedTitle,
      format: MetricFormat.speed,
      icon: Icons.speed_outlined,
    ),
    MetricField(
      topic: constants.topicVBVoltage,
      title: _hvVoltageTitle,
      format: MetricFormat.number,
      precision: 1,
      unit: 'V',
      icon: Icons.flash_on_outlined,
    ),
    MetricField(
      topic: constants.topicVBCurrent,
      title: _hvCurrentTitle,
      format: MetricFormat.number,
      precision: 1,
      unit: 'A',
      icon: Icons.power_input_outlined,
    ),
    MetricField(
      topic: constants.topicVBPower,
      title: _hvPowerTitle,
      format: MetricFormat.number,
      precision: 1,
      unit: 'kW',
      icon: Icons.electrical_services_outlined,
    ),
    MetricField(
      topic: constants.topicVBTemp,
      title: _hvTempTitle,
      format: MetricFormat.temperature,
      precision: 1,
      icon: Icons.thermostat_outlined,
    ),
    MetricField(
      topic: constants.topicVBHealth,
      title: _hvHealthTitle,
      icon: Icons.assignment_turned_in_outlined,
    ),
    MetricField(
      topic: constants.topicVBCac,
      title: _cacTitle,
      format: MetricFormat.number,
      precision: 2,
      unit: 'Ah',
      icon: Icons.battery_charging_full,
    ),
    MetricField(
      topic: constants.topicVBCapacity,
      title: _capacityTitle,
      format: MetricFormat.number,
      precision: 1,
      unit: 'kWh',
      icon: Icons.battery_charging_full_outlined,
    ),
  ]),
];

String _socTitle(AppLocalizations l10n) => l10n.topicDisplayName_v_b_soc;
String _sohTitle(AppLocalizations l10n) => l10n.battery_soh;
String _rangeEstTitle(AppLocalizations l10n) =>
    l10n.topicDisplayName_v_b_range_est;
String _rangeFullTitle(AppLocalizations l10n) => l10n.battery_rangeFull;
String _rangeIdealTitle(AppLocalizations l10n) => l10n.battery_rangeIdeal;
String _rangeSpeedTitle(AppLocalizations l10n) => l10n.battery_rangeSpeed;
String _hvVoltageTitle(AppLocalizations l10n) => l10n.battery_hvVoltage;
String _hvCurrentTitle(AppLocalizations l10n) => l10n.battery_hvCurrent;
String _hvPowerTitle(AppLocalizations l10n) => l10n.battery_hvPower;
String _hvTempTitle(AppLocalizations l10n) => l10n.battery_hvTemp;
String _hvHealthTitle(AppLocalizations l10n) => l10n.battery_hvHealth;
String _cacTitle(AppLocalizations l10n) => l10n.battery_cac;
String _capacityTitle(AppLocalizations l10n) => l10n.battery_capacity;

class BatteryInfoScreen extends StatefulWidget {
  final bool showAppBar;
  final Function(Widget screen, String title)? onFeatureSelected;
  final String? scrollToTopic;

  const BatteryInfoScreen({
    super.key,
    this.showAppBar = true,
    this.onFeatureSelected,
    this.scrollToTopic,
  });

  @override
  State<BatteryInfoScreen> createState() => _BatteryInfoScreenState();
}

class _BatteryInfoScreenState extends State<BatteryInfoScreen> {
  bool _showLineChart = false;
  final GlobalKey _scrollKey = GlobalKey();


  void _scrollToHighlight() {
    final ctx = _scrollKey.currentContext;
    if (ctx != null) Scrollable.ensureVisible(ctx, alignment: 0.0, duration: const Duration(milliseconds: 400), curve: Curves.easeOut);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initialRefresh();
      if (widget.scrollToTopic != null) _scrollToHighlight();
    });
  }

  void _initialRefresh() {
    final ovmsData = context.read<OvmsDataProvider>();
    final settingsProvider = context.read<AppSettingsProvider>();

    if (ovmsData.connectionStatus == OvmsMqttState.connected &&
        settingsProvider.metricRefreshMethod == MetricRefreshMethod.byRequestTopic) {
      ovmsData.refreshMetricsForScreen(refreshAll: false, patterns: ["v.b.*"]);
    }
  }

  List<double?> _parseNumericList(List<String> stringList) {
    if (stringList.isEmpty) {
      return [];
    }

    if (stringList.length == 1) {
      final singleString = stringList.first;
      if (singleString.contains(',')) {
        stringList = singleString.split(',').map((e) => e.trim()).toList();
      } else if (singleString.contains(';')) {
        stringList = singleString.split(';').map((e) => e.trim()).toList();
      }
    }

    return stringList.map((s) {
      String cleanedString = s.trim();

      if (cleanedString.endsWith('V') || cleanedString.endsWith('v')) {
        cleanedString = cleanedString.substring(0, cleanedString.length - 1);
      } else if (cleanedString.endsWith('°C') || cleanedString.endsWith('C') || cleanedString.endsWith('c')) {
        if (cleanedString.endsWith('°C')) {
          cleanedString = cleanedString.substring(0, cleanedString.length - 2);
        } else if (cleanedString.endsWith('C') || cleanedString.endsWith('c')) {
          cleanedString = cleanedString.substring(0, cleanedString.length - 1);
        }
      }

      if (cleanedString.trim().isEmpty || cleanedString.trim().toLowerCase() == 'n/a') {
        return null;
      }

      double? parsedValue = double.tryParse(cleanedString.trim());
      return parsedValue;
    }).toList();
  }

  List<bool> _parseAlertList(List<String> stringList) {
    if (stringList.isEmpty) return [];

    if (stringList.length == 1) {
      final singleString = stringList.first;
      if (singleString.contains(',')) {
        stringList = singleString.split(',').map((e) => e.trim()).toList();
      } else if (singleString.contains(';')) {
        stringList = singleString.split(';').map((e) => e.trim()).toList();
      }
    }

    return stringList.map((s) {
      final val = s.trim().toLowerCase();
      String cleanedVal = val;
      if (cleanedVal.endsWith('V') || cleanedVal.endsWith('v')) {
        cleanedVal = cleanedVal.substring(0, cleanedVal.length - 1);
      } else if (cleanedVal.endsWith('°C') || cleanedVal.endsWith('C') || cleanedVal.endsWith('c')) {
        if (cleanedVal.endsWith('°C')) {
          cleanedVal = cleanedVal.substring(0, cleanedVal.length - 2);
        } else if (cleanedVal.endsWith('C') || cleanedVal.endsWith('c')) {
          cleanedVal = cleanedVal.substring(0, cleanedVal.length - 1);
        }
      }
      return isAlertLevel(cleanedVal);
    }).toList();
  }

  Widget _buildChartToggleButton() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          TextButton.icon(
            icon: Icon(_showLineChart ? Icons.bar_chart_outlined : Icons.show_chart_outlined),
            label: Text(AppLocalizations.of(context)!.battery_chartTab),
            onPressed: () {
              setState(() {
                _showLineChart = !_showLineChart;
              });
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Values for the charts and the button; the cards only need presence.
    final ovmsData = context.watchMetrics(_cellAndGateTopics);
    context.watchMetricPresence(collectSectionTopics(_sections));
    final settingsProvider = context.watch<AppSettingsProvider>();
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;

    final cellVoltagesStrList = ovmsData.getListMetricAsString(constants.topicVBCellVoltages);
    final cellVoltagesMinStrList = ovmsData.getListMetricAsString(constants.topicVBCellVoltagesMin);
    final cellVoltagesMaxStrList = ovmsData.getListMetricAsString(constants.topicVBCellVoltagesMax);
    final cellVoltagesAlertStrList = ovmsData.getListMetricAsString(constants.topicVBCellVoltagesAlert);

    final cellTempsStrList = ovmsData.getListMetricAsString(constants.topicVBCellTemps);
    final cellTempsMinStrList = ovmsData.getListMetricAsString(constants.topicVBCellTempsMin);
    final cellTempsMaxStrList = ovmsData.getListMetricAsString(constants.topicVBCellTempsMax);
    final cellTempsAlertStrList = ovmsData.getListMetricAsString(constants.topicVBCellTempsAlert);

    List<CellDataPoint> voltageDataPoints = [];
    final voltages = _parseNumericList(cellVoltagesStrList);

    if (voltages.isNotEmpty && voltages.any((v) => v != null)) {
      final minVoltages = cellVoltagesMinStrList.isNotEmpty
          ? _parseNumericList(cellVoltagesMinStrList)
          : List<double?>.filled(voltages.length, null, growable: true);
      final maxVoltages = cellVoltagesMaxStrList.isNotEmpty
          ? _parseNumericList(cellVoltagesMaxStrList)
          : List<double?>.filled(voltages.length, null, growable: true);
      final alerts = cellVoltagesAlertStrList.isNotEmpty
          ? _parseAlertList(cellVoltagesAlertStrList)
          : List<bool>.filled(voltages.length, false, growable: true);

      for (int i = 0; i < voltages.length; i++) {
        if (voltages[i] != null) {
          voltageDataPoints.add(CellDataPoint(
            index: i,
            value: voltages[i]!,
            minValue: (i < minVoltages.length) ? minVoltages[i] : null,
            maxValue: (i < maxVoltages.length) ? maxVoltages[i] : null,
            isAlert: (i < alerts.length) ? alerts[i] : false,
          ));
        }
      }
    }

    List<CellDataPoint> tempDataPoints = [];
    final temps = _parseNumericList(cellTempsStrList);

    if (temps.isNotEmpty && temps.any((t) => t != null)) {
      final minTemps = cellTempsMinStrList.isNotEmpty
          ? _parseNumericList(cellTempsMinStrList)
          : List<double?>.filled(temps.length, null, growable: true);
      final maxTemps = cellTempsMaxStrList.isNotEmpty
          ? _parseNumericList(cellTempsMaxStrList)
          : List<double?>.filled(temps.length, null, growable: true);
      final alerts = cellTempsAlertStrList.isNotEmpty
          ? _parseAlertList(cellTempsAlertStrList)
          : List<bool>.filled(temps.length, false, growable: true);

      double? convertTemp(double? celsius) {
        if (celsius == null) return null;
        if (settingsProvider.temperatureUnit == TemperatureUnit.fahrenheitConverted) {
          return (celsius * 9.0 / 5.0) + 32.0;
        }
        return celsius;
      }

      for (int i = 0; i < temps.length; i++) {
        if (temps[i] != null) {
          tempDataPoints.add(CellDataPoint(
            index: i,
            value: convertTemp(temps[i])!,
            minValue: (i < minTemps.length) ? convertTemp(minTemps[i]) : null,
            maxValue: (i < maxTemps.length) ? convertTemp(maxTemps[i]) : null,
            isAlert: (i < alerts.length) ? alerts[i] : false,
          ));
        }
      }
    }

    final metricCards = buildMetricSections(
      context,
      _sections,
      data: ovmsData,
      scrollToTopic: widget.scrollToTopic,
      scrollKey: _scrollKey,
    );

    final bool hasAdvancedMetrics = ovmsData.isMetricValidAndNotEmpty(constants.topicVBCellVoltagesDevMax) ||
        ovmsData.isMetricValidAndNotEmpty(constants.topicVBCellTempsDevMax) ||
        ovmsData.isMetricValidAndNotEmpty(constants.topicVBPLevelMin) ||
        ovmsData.isMetricValidAndNotEmpty(constants.topicVBPVoltageMin) ||
        ovmsData.isMetricValidAndNotEmpty(constants.topicVBPTempMin);

    return Scaffold(
      appBar: widget.showAppBar
          ? AppBar(
              title: Text(l10n.detailScreen_battery_title, style: theme.appBarTheme.titleTextStyle),
              actions: [
                if (voltageDataPoints.length > 20 || tempDataPoints.length > 20)
                  IconButton(
                    icon: Icon(_showLineChart ? Icons.bar_chart_outlined : Icons.show_chart_outlined),
                    tooltip: _showLineChart
                        ? l10n.battery_showBarChart
                        : l10n.battery_showLineChart,
                    onPressed: () {
                      setState(() {
                        _showLineChart = !_showLineChart;
                      });
                    },
                  ),
              ],
            )
          : null,
      body: MetricRefreshIndicator(
        onRefresh: () async {
          if (ovmsData.connectionStatus == OvmsMqttState.connected) {
            await ovmsData.refreshMetricsForScreen(
              refreshAll: false,
              patterns: ["v.b.*"],
            );
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                    content: Text(l10n.detailScreen_refreshing(l10n.detailScreen_dataType_battery)),
                    backgroundColor: AppColors.info,
                    duration: const Duration(seconds: 1)),
              );
            }
          } else {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                    content: Text(l10n.error_notConnected),
                    backgroundColor: AppColors.warning,
                    duration: const Duration(seconds: 2)),
              );
            }
          }
        },
        child: OrientationBuilder(builder: (context, orientation) {
          return ListView(
            padding: withBottomSystemInset(context, const EdgeInsets.fromLTRB(8, 8, 8, 8)),
            children: [
              ...metricCards,
              if (!widget.showAppBar && (voltageDataPoints.isNotEmpty || tempDataPoints.isNotEmpty))
                _buildChartToggleButton(),
              if (voltageDataPoints.isNotEmpty)
                _showLineChart
                    ? CellLineChartWidget(
                        title: l10n.battery_cellVoltages,
                        cellDataPoints: voltageDataPoints,
                        unit: 'V',
                        icon: Icons.show_chart_outlined,
                      )
                    : CellBarChartWidget(
                        title: l10n.battery_cellVoltages,
                        cellDataPoints: voltageDataPoints,
                        unit: 'V',
                        icon: Icons.table_rows_outlined,
                      ),
              if (tempDataPoints.isNotEmpty)
                _showLineChart
                    ? CellLineChartWidget(
                        title: l10n.battery_cellTemps,
                        cellDataPoints: tempDataPoints,
                        unit: settingsProvider.temperatureUnitSymbol,
                        icon: Icons.show_chart_outlined,
                      )
                    : CellBarChartWidget(
                        title: l10n.battery_cellTemps,
                        cellDataPoints: tempDataPoints,
                        unit: settingsProvider.temperatureUnitSymbol,
                        icon: Icons.thermostat_auto_outlined,
                      ),
              if (metricCards.isEmpty && voltageDataPoints.isEmpty && tempDataPoints.isEmpty)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20.0),
                    child: Text(
                      ovmsData.connectionStatus == OvmsMqttState.connected
                          ? l10n.detailScreen_noData(l10n.detailScreen_dataType_battery)
                          : l10n.detailScreen_notConnected(l10n.detailScreen_dataType_battery),
                      style: theme.textTheme.bodyMedium?.copyWith(color: AppColors.textTertiary),
                      textAlign: TextAlign.center,
                    ),
                  ),
                )
              else if (hasAdvancedMetrics)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 24.0),
                  child: Center(
                    child: ElevatedButton.icon(
                      icon: const Icon(Icons.analytics_outlined),
                      label: Text(l10n.battery_advancedButton, style: theme.textTheme.labelLarge?.copyWith(color: AppColors.surfaceBase)),
                      onPressed: () {
                        final advancedScreen = AdvancedBatteryMetricsScreen(
                          showAppBar: widget.onFeatureSelected == null,
                        );
                        if (widget.onFeatureSelected != null) {
                          widget.onFeatureSelected!(advancedScreen, l10n.detailScreen_battery_advanced_title);
                        } else {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => advancedScreen,
                            ),
                          );
                        }
                      },
                    ),
                  ),
                ),
            ],
          );
        }),
      ),
    );
  }
}