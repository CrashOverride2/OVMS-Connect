import 'package:material_ui/material_ui.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:provider/provider.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/providers/metric_watch.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/services/mqtt_service.dart';
import 'package:ovms_connect/core/utils/constants.dart' as constants;
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/detail_info/metric_detail_view.dart';
import 'package:ovms_connect/presentation/screens/home_screen.dart';
import 'package:ovms_connect/presentation/screens/detail_info/battery_info_screen.dart';
import 'package:ovms_connect/presentation/widgets/metric_refresh_indicator.dart';

/// The two per-cell deviation arrays whose values the grids read. The
/// statistic cards come from [_sections] and subscribe individually.
const List<String> _deviationTopics = [
  constants.topicVBCellVoltagesDevMax,
  constants.topicVBCellTempsDevMax,
];

/// Per-pack min/max/average/spread for level, voltage and temperature. The
/// per-cell deviation grids are not cards and stay hand-built.
const List<MetricSection> _sections = [
  MetricSection(title: _levelT, fields: [
    MetricField(topic: constants.topicVBPLevelMin, title: _levelMinT, format: MetricFormat.number, precision: 1, unit: '%', icon: Icons.arrow_downward),
    MetricField(topic: constants.topicVBPLevelMax, title: _levelMaxT, format: MetricFormat.number, precision: 1, unit: '%', icon: Icons.arrow_upward),
    MetricField(topic: constants.topicVBPLevelAvg, title: _levelAvgT, format: MetricFormat.number, precision: 1, unit: '%', icon: Icons.horizontal_rule),
    MetricField(topic: constants.topicVBPLevelStddev, title: _levelStdDevT, format: MetricFormat.number, precision: 2, unit: '%', icon: Icons.unfold_more),
  ]),
  MetricSection(title: _voltageT, fields: [
    MetricField(topic: constants.topicVBPVoltageMin, title: _voltageMinT, format: MetricFormat.number, precision: 3, unit: 'V', icon: Icons.arrow_downward),
    MetricField(topic: constants.topicVBPVoltageMax, title: _voltageMaxT, format: MetricFormat.number, precision: 3, unit: 'V', icon: Icons.arrow_upward),
    MetricField(topic: constants.topicVBPVoltageAvg, title: _voltageAvgT, format: MetricFormat.number, precision: 3, unit: 'V', icon: Icons.horizontal_rule),
    MetricField(topic: constants.topicVBPVoltageStddev, title: _voltageStdDevT, format: MetricFormat.number, precision: 4, unit: 'V', icon: Icons.unfold_more),
    MetricField(topic: constants.topicVBPVoltageStddevMax, title: _voltageStdDevMaxT, format: MetricFormat.number, precision: 4, unit: 'V', icon: Icons.warning_amber_outlined),
    MetricField(topic: constants.topicVBPVoltageGrad, title: _voltageGradT, format: MetricFormat.number, precision: 2, unit: 'V', icon: Icons.waterfall_chart_outlined),
  ]),
  MetricSection(title: _tempT, fields: [
    MetricField(topic: constants.topicVBPTempMin, title: _tempMinT, format: MetricFormat.temperature, precision: 1, icon: Icons.arrow_downward),
    MetricField(topic: constants.topicVBPTempMax, title: _tempMaxT, format: MetricFormat.temperature, precision: 1, icon: Icons.arrow_upward),
    MetricField(topic: constants.topicVBPTempAvg, title: _tempAvgT, format: MetricFormat.temperature, precision: 1, icon: Icons.horizontal_rule),
    MetricField(topic: constants.topicVBPTempStddev, title: _tempStdDevT, format: MetricFormat.temperatureDifference, precision: 2, icon: Icons.unfold_more),
    MetricField(topic: constants.topicVBPTempStddevMax, title: _tempStdDevMaxT, format: MetricFormat.temperatureDifference, precision: 2, icon: Icons.warning_amber_outlined),
  ]),
];

String _levelT(AppLocalizations l) => l.battery_packLevel_title;
String _levelMinT(AppLocalizations l) => l.battery_packLevelMin;
String _levelMaxT(AppLocalizations l) => l.battery_packLevelMax;
String _levelAvgT(AppLocalizations l) => l.battery_packLevelAvg;
String _levelStdDevT(AppLocalizations l) => l.battery_packLevelStdDev;
String _voltageT(AppLocalizations l) => l.battery_packVoltage_title;
String _voltageMinT(AppLocalizations l) => l.battery_packVoltageMin;
String _voltageMaxT(AppLocalizations l) => l.battery_packVoltageMax;
String _voltageAvgT(AppLocalizations l) => l.battery_packVoltageAvg;
String _voltageStdDevT(AppLocalizations l) => l.battery_packVoltageStdDev;
String _voltageStdDevMaxT(AppLocalizations l) => l.battery_packVoltageStdDevMax;
String _voltageGradT(AppLocalizations l) => l.battery_packVoltageGrad;
String _tempT(AppLocalizations l) => l.battery_packTemp_title;
String _tempMinT(AppLocalizations l) => l.battery_packTempMin;
String _tempMaxT(AppLocalizations l) => l.battery_packTempMax;
String _tempAvgT(AppLocalizations l) => l.battery_packTempAvg;
String _tempStdDevT(AppLocalizations l) => l.battery_packTempStdDev;
String _tempStdDevMaxT(AppLocalizations l) => l.battery_packTempStdDevMax;

class AdvancedBatteryMetricsScreen extends StatefulWidget {
  final bool showAppBar;

  const AdvancedBatteryMetricsScreen({super.key, this.showAppBar = true});

  @override
  State<AdvancedBatteryMetricsScreen> createState() => _AdvancedBatteryMetricsScreenState();
}

class _AdvancedBatteryMetricsScreenState extends State<AdvancedBatteryMetricsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initialRefresh();
    });
  }

  void _initialRefresh() {
    final ovmsData = context.read<OvmsDataProvider>();
    final settingsProvider = context.read<AppSettingsProvider>();

    if (ovmsData.connectionStatus == OvmsMqttState.connected &&
        settingsProvider.metricRefreshMethod == MetricRefreshMethod.byRequestTopic) {
      ovmsData.refreshMetricsForScreen(
        refreshAll: false,
        patterns: ["v.b.p.*", "v.b.c.*"],
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Values for the deviation grids; the cards only need presence.
    final ovmsData = context.watchMetrics(_deviationTopics);
    context.watchMetricPresence(collectSectionTopics(_sections));
    final settingsProvider = context.watch<AppSettingsProvider>();
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;

    final catalogCards = buildMetricSections(
      context,
      _sections,
      data: ovmsData,
    );

    final List<Widget> deviationWidgets = [];
    if (ovmsData.isMetricValidAndNotEmpty(constants.topicVBCellVoltagesDevMax)) {
      final dynamic rawValue = ovmsData.getMetric(constants.topicVBCellVoltagesDevMax);
      List<String> cellDeviations = [];

      if (rawValue is List) {
        cellDeviations = rawValue.map((e) => e.toString()).toList();
      } else if (rawValue is String) {
        cellDeviations = rawValue.split(',').map((e) => e.trim()).toList();
      }

      if (cellDeviations.isNotEmpty) {
        deviationWidgets.add(
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Padding(
              padding: const EdgeInsets.all(12.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.table_rows_outlined, color: AppColors.accentPrimary, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        l10n.battery_cellVoltageDeviationMax,
                        style: theme.textTheme.titleSmall,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: cellDeviations.asMap().entries.map((entry) {
                      final index = entry.key;
                      final value = entry.value;
                      final numValue = double.tryParse(value);
                      final displayValue = numValue != null
                          ? settingsProvider.formatNumber(numValue, precision: 4)
                          : value;

                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceElevated,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '${index + 1}: ${displayValue}V',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 11,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ),
        );
      }
    }
    if (ovmsData.isMetricValidAndNotEmpty(constants.topicVBCellTempsDevMax)) {
      final dynamic rawTempValue = ovmsData.getMetric(constants.topicVBCellTempsDevMax);
      List<String> cellTempDeviations = [];

      if (rawTempValue is List) {
        cellTempDeviations = rawTempValue.map((e) => e.toString()).toList();
      } else if (rawTempValue is String) {
        cellTempDeviations = rawTempValue.split(',').map((e) => e.trim()).toList();
      }

      if (cellTempDeviations.isNotEmpty) {
        deviationWidgets.add(
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Padding(
              padding: const EdgeInsets.all(12.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.table_chart_outlined, color: AppColors.accentPrimary, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        l10n.battery_cellTempDeviationMax,
                        style: theme.textTheme.titleSmall,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: cellTempDeviations.asMap().entries.map((entry) {
                      final index = entry.key;
                      final value = entry.value;
                      final numValue = double.tryParse(value);
                      final displayValue = numValue != null
                          ? settingsProvider.formatTemperatureDifference(
                              l10n, numValue,
                              precision: 2)
                          : value;

                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceElevated,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '${index + 1}: $displayValue',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: 11,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ),
        );
      }
    }

    return Scaffold(
      appBar: widget.showAppBar
          ? AppBar(
              title: Text(l10n.detailScreen_battery_advanced_title, style: theme.appBarTheme.titleTextStyle),
            )
          : null,
      body: MetricRefreshIndicator(
        onRefresh: () async {
          if (ovmsData.connectionStatus == OvmsMqttState.connected) {
            await ovmsData.refreshMetricsForScreen(
              refreshAll: false,
              patterns: ["v.b.p.*", "v.b.c.*"],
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
        child: ListView(
          padding: withBottomSystemInset(context, const EdgeInsets.fromLTRB(4, 4, 4, 8)),
          children: [
            if (!widget.showAppBar)
              Padding(
                padding: const EdgeInsets.all(8.0),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: BackButton(onPressed: () {
                    final homeScreenState = context.findAncestorStateOfType<HomeScreenState>();
                    homeScreenState?.onTabletDetailSelected(
                      BatteryInfoScreen(showAppBar: false, onFeatureSelected: homeScreenState.onTabletDetailSelected),
                      l10n.remoteFeatures_hvBattery,
                    );
                  }),
                ),
              ),
            ...deviationWidgets,
            ...catalogCards,
          ],
        ),
      ),
    );
  }
}