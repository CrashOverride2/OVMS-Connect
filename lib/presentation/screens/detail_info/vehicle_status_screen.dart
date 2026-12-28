import 'package:material_ui/material_ui.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:provider/provider.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/providers/metric_watch.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/services/mqtt_service.dart';
import 'package:ovms_connect/presentation/widgets/metric_display_card.dart';
import 'package:ovms_connect/core/utils/constants.dart' as constants;
import 'dart:math' as math;
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/detail_info/metric_detail_view.dart';
import 'package:ovms_connect/presentation/widgets/metric_refresh_indicator.dart';
import 'package:ovms_connect/presentation/widgets/vehicle_overlays.dart' show isAlertLevel, listEntry;

/// The four TPMS list metrics whose values the per-wheel gauges read. The
/// scalar cards come from [_sections] and subscribe individually.
const List<String> _tyreTopics = [
  constants.topicVTPressure,
  constants.topicVTTemp,
  constants.topicVTAlert,
  constants.topicVTHealth,
];

String formatParkTime(dynamic secondsDyn) {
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

  List<String> parts = [];
  if (days > 0) parts.add("${days}d");
  if (hours != "00" || days > 0) parts.add("${hours}h");
  parts.add("${minutes}m");
  return parts.join(' ');
}

/// The status cards. The TPMS block derives its gauges from four parallel list
/// metrics and stays hand-built.
const List<MetricSection> _sections = [
  MetricSection(fields: [
    MetricField(topic: constants.topicVELocked, title: _lockedT, icon: Icons.lock_outline, isBoolSpecial: true),
    MetricField(topic: constants.topicVEOn, title: _onT, icon: Icons.power_settings_new_outlined, isBoolSpecial: true),
    MetricField(topic: constants.topicVEAwake, title: _awakeT, icon: Icons.visibility_outlined, isBoolSpecial: true),
    MetricField(topic: constants.topicVEAux12v, title: _aux12vT, icon: Icons.rss_feed_outlined, isBoolSpecial: true),
    MetricField(topic: constants.topicVECtrlLogin, title: _ctrlLoginT, icon: Icons.login_outlined, isBoolSpecial: true),
    MetricField(topic: constants.topicVECtrlConfig, title: _ctrlConfigT, icon: Icons.build_outlined, isBoolSpecial: true),
    MetricField(topic: constants.topicVEDriveMode, title: _driveModeT, icon: Icons.settings_suggest_outlined),
    MetricField(topic: constants.topicVEGear, title: _gearT, icon: Icons.settings_outlined),
    MetricField(topic: constants.topicVEThrottle, title: _throttleT, format: MetricFormat.number, precision: 0, unit: '%', icon: Icons.speed_outlined),
    MetricField(topic: constants.topicVEFootbrake, title: _footbrakeT, format: MetricFormat.number, precision: 0, unit: '%', icon: Icons.do_not_step_outlined),
    MetricField(topic: constants.topicVEHandbrake, title: _handbrakeT, icon: Icons.local_parking_outlined, isBoolSpecial: true),
    MetricField(topic: constants.topicVERegenBrake, title: _regenBrakeT, icon: Icons.replay_circle_filled_outlined, isBoolSpecial: true),
    MetricField(topic: constants.topicVEValet, title: _valetT, icon: Icons.local_parking_outlined, isBoolSpecial: true),
    MetricField(topic: constants.topicVEHeadlights, title: _headlightsT, icon: Icons.lightbulb_outline, isBoolSpecial: true),
    MetricField(topic: constants.topicVEAlarm, title: _alarmT, icon: Icons.notifications_active_outlined, isBoolSpecial: true),
    MetricField(topic: constants.topicVETemp, title: _ambientT, format: MetricFormat.temperature, precision: 1, icon: Icons.wb_sunny_outlined),
    MetricField(topic: constants.topicVEParkTime, title: _parkTimeT, icon: Icons.local_parking_outlined, customValue: _parkTimeValue),
    MetricField(topic: constants.topicVEDriveTime, title: _driveTimeT, unit: 'sec', icon: Icons.timer_outlined),
    MetricField(topic: constants.topicVVin, title: _vinT, icon: Icons.admin_panel_settings_outlined),
    MetricField(topic: constants.topicVType, title: _vehicleTypeT, icon: Icons.directions_car_outlined),
  ]),
  MetricSection(title: _doorsT, fields: [
    MetricField(topic: constants.topicVDHood, title: _hoodT, icon: Icons.sensor_door_outlined, isBoolSpecial: true, boolValueType: BoolValueType.openClose),
    MetricField(topic: constants.topicVDTrunk, title: _trunkT, icon: Icons.sensor_door_outlined, isBoolSpecial: true, boolValueType: BoolValueType.openClose),
    MetricField(topic: constants.topicVDFl, title: _doorFlT, icon: Icons.door_front_door_outlined, isBoolSpecial: true, boolValueType: BoolValueType.openClose),
    MetricField(topic: constants.topicVDFr, title: _doorFrT, icon: Icons.door_front_door_outlined, isBoolSpecial: true, boolValueType: BoolValueType.openClose),
    MetricField(topic: constants.topicVDRl, title: _doorRlT, icon: Icons.door_back_door_outlined, isBoolSpecial: true, boolValueType: BoolValueType.openClose),
    MetricField(topic: constants.topicVDRr, title: _doorRrT, icon: Icons.door_back_door_outlined, isBoolSpecial: true, boolValueType: BoolValueType.openClose),
    MetricField(topic: constants.topicVDCP, title: _chargePortT, icon: Icons.electrical_services_outlined, isBoolSpecial: true, boolValueType: BoolValueType.openClose),
  ]),
  MetricSection(title: _cabinT, fields: [
    MetricField(topic: constants.topicVEHvac, title: _hvacT, icon: Icons.hvac_outlined, isBoolSpecial: true),
    MetricField(topic: constants.topicVECooling, title: _coolingT, icon: Icons.ac_unit_outlined, isBoolSpecial: true),
    MetricField(topic: constants.topicVEHeating, title: _heatingT, icon: Icons.whatshot_outlined, isBoolSpecial: true),
    MetricField(topic: constants.topicVECabinTemp, title: _cabinTempT, format: MetricFormat.temperature, precision: 1, icon: Icons.thermostat),
    MetricField(topic: constants.topicVECabinFan, title: _cabinFanT, format: MetricFormat.number, precision: 0, unit: '%', icon: Icons.air_outlined),
    MetricField(topic: constants.topicVECabinSetpoint, title: _cabinSetpointT, format: MetricFormat.temperature, precision: 1, icon: Icons.thermostat_auto_outlined),
    MetricField(topic: constants.topicVECabinIntake, title: _cabinIntakeT, icon: Icons.sync_alt),
    MetricField(topic: constants.topicVECabinVent, title: _cabinVentT, icon: Icons.air_outlined),
  ]),
  MetricSection(title: _serviceT, fields: [
    MetricField(topic: constants.topicVEServiceRange, title: _serviceRangeT, unit: 'km', icon: Icons.build_circle_outlined),
    MetricField(topic: constants.topicVEServiceTime, title: _serviceTimeT, icon: Icons.event_available_outlined),
  ]),
];

String _parkTimeValue(MetricValueContext ctx) => formatParkTime(ctx.raw);

String _lockedT(AppLocalizations l) => l.topicDisplayName_v_e_locked;
String _onT(AppLocalizations l) => l.topicDisplayName_v_e_on;
String _aux12vT(AppLocalizations l) => l.topicDisplayName_v_e_aux12v;
String _ctrlLoginT(AppLocalizations l) => l.status_ctrlLogin;
String _ctrlConfigT(AppLocalizations l) => l.status_ctrlConfig;
String _driveModeT(AppLocalizations l) => l.status_driveMode;
String _gearT(AppLocalizations l) => l.status_gear;
String _throttleT(AppLocalizations l) => l.status_throttle;
String _footbrakeT(AppLocalizations l) => l.status_footbrake;
String _handbrakeT(AppLocalizations l) => l.status_handbrake;
String _regenBrakeT(AppLocalizations l) => l.status_regenBrake;
String _valetT(AppLocalizations l) => l.status_valetMode;
String _headlightsT(AppLocalizations l) => l.status_headlights;
String _alarmT(AppLocalizations l) => l.status_alarm;
String _ambientT(AppLocalizations l) => l.topicDisplayName_v_e_temp;
String _parkTimeT(AppLocalizations l) => l.status_parkTime;
String _driveTimeT(AppLocalizations l) => l.status_driveTime;
String _vinT(AppLocalizations l) => l.status_vin;
String _vehicleTypeT(AppLocalizations l) => l.status_vehicleTypeCode;
String _doorsT(AppLocalizations l) => l.status_doors;
String _hoodT(AppLocalizations l) => l.status_hood;
String _trunkT(AppLocalizations l) => l.status_trunk;
String _doorFlT(AppLocalizations l) => l.status_doorFrontLeft;
String _doorFrT(AppLocalizations l) => l.status_doorFrontRight;
String _doorRlT(AppLocalizations l) => l.status_doorRearLeft;
String _doorRrT(AppLocalizations l) => l.status_doorRearRight;
String _chargePortT(AppLocalizations l) => l.status_chargePort;
String _cabinT(AppLocalizations l) => l.status_cabinTitle;
String _hvacT(AppLocalizations l) => l.status_hvac;
String _coolingT(AppLocalizations l) => l.status_cooling;
String _heatingT(AppLocalizations l) => l.status_heating;
String _cabinTempT(AppLocalizations l) => l.status_cabinTemp;
String _cabinFanT(AppLocalizations l) => l.status_cabinFan;
String _cabinSetpointT(AppLocalizations l) => l.status_cabinSetpoint;
String _cabinIntakeT(AppLocalizations l) => l.status_cabinIntake;
String _cabinVentT(AppLocalizations l) => l.status_cabinVent;
String _serviceT(AppLocalizations l) => l.status_serviceTitle;
String _serviceRangeT(AppLocalizations l) => l.status_serviceRange;
String _serviceTimeT(AppLocalizations l) => l.status_serviceTime;
String _awakeT(AppLocalizations l) => l.status_awake;

class _TyreBarWidget extends StatelessWidget {
  final String label;
  final double? valueKpa;
  final double maxPressureScaleKpa;
  final bool isAlert;

  const _TyreBarWidget({
    required this.label,
    required this.valueKpa,
    required this.maxPressureScaleKpa,
    this.isAlert = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settingsProvider = context.watch<AppSettingsProvider>();
    final pressureUnit = settingsProvider.pressureUnit;
    final l10n = AppLocalizations.of(context)!;

    final double barHeight = 16.0;
    final double barWidthFactor =
        maxPressureScaleKpa > 0 && (valueKpa ?? -1) >= 0 ? ((valueKpa ?? 0) / maxPressureScaleKpa).clamp(0.0, 1.0) : 0.0;

    double valueForColorLogic;
    Color currentBarColor;

    switch (pressureUnit) {
      case PressureUnit.bar:
        valueForColorLogic = (valueKpa ?? 0) / 100.0;
        break;
      case PressureUnit.psi:
        valueForColorLogic = (valueKpa ?? 0) * 0.145038;
        break;
      case PressureUnit.kpa:
        valueForColorLogic = valueKpa ?? 0;
        break;
    }

    if (isAlert) {
      currentBarColor = AppColors.danger;
    } else {
      switch (pressureUnit) {
        case PressureUnit.bar:
          if (valueForColorLogic < 1.6) {
            currentBarColor = AppColors.danger;
          } else if (valueForColorLogic < 2.0) {
            currentBarColor = AppColors.warning;
          } else if (valueForColorLogic <= 2.8) {
            currentBarColor = AppColors.success;
          } else if (valueForColorLogic <= 3.0) {
            currentBarColor = AppColors.warning;
          } else {
            currentBarColor = AppColors.danger;
          }
          break;
        case PressureUnit.psi:
          if (valueForColorLogic < 23) {
            currentBarColor = AppColors.danger;
          } else if (valueForColorLogic < 29) {
            currentBarColor = AppColors.warning;
          } else if (valueForColorLogic <= 40) {
            currentBarColor = AppColors.success;
          } else if (valueForColorLogic <= 43) {
            currentBarColor = AppColors.warning;
          } else {
            currentBarColor = AppColors.danger;
          }
          break;
        case PressureUnit.kpa:
          if (valueForColorLogic < 160) {
            currentBarColor = AppColors.danger;
          } else if (valueForColorLogic < 200) {
            currentBarColor = AppColors.warning;
          } else if (valueForColorLogic <= 280) {
            currentBarColor = AppColors.success;
          } else if (valueForColorLogic <= 300) {
            currentBarColor = AppColors.warning;
          } else {
            currentBarColor = AppColors.danger;
          }
          break;
      }
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: Row(
        children: [
          SizedBox(
            width: 55,
            child: Text(label, style: theme.textTheme.bodySmall?.copyWith(fontSize: 10)),
          ),
          Expanded(
            child: Container(
              height: barHeight,
              decoration: BoxDecoration(
                  border: Border.all(color: theme.dividerColor.withValues(alpha:0.3)),
                  borderRadius: BorderRadius.circular(3),
                  color: theme.colorScheme.surfaceContainerHighest.withValues(alpha:0.15)),
              child: Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: barWidthFactor,
                  child: Container(
                    decoration: BoxDecoration(
                      color: currentBarColor.withValues(alpha:isAlert ? 0.8 : 0.7),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 60,
            child: Text(
              settingsProvider.formatPressure(l10n, valueKpa),
              style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 10,
                  fontWeight: isAlert ? FontWeight.bold : FontWeight.normal,
                  color: isAlert
                      ? AppColors.danger
                      : currentBarColor
                          .withGreen(math.max(0, (currentBarColor.g * 255.0).round().clamp(0, 255) - 50))
                          .withBlue(math.max(0, (currentBarColor.b * 255.0).round().clamp(0, 255) - 50))
                          .withRed(math.max(0, (currentBarColor.r * 255.0).round().clamp(0, 255) - 50))),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }
}

class VehicleStatusScreen extends StatefulWidget {
  final bool showAppBar;
  final String? scrollToTopic;
  const VehicleStatusScreen({super.key, this.showAppBar = true, this.scrollToTopic});

  @override
  State<VehicleStatusScreen> createState() => _VehicleStatusScreenState();
}

class _VehicleStatusScreenState extends State<VehicleStatusScreen> {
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
      ovmsData.refreshMetricsForScreen(
        refreshAll: false,
        patterns: ["v.e.*", "v.d.*", "v.t.*"],
      );
    }
  }


  double? _getListNumericValue(List<String> list, int index) {
    if (index < 0 || index >= list.length) return null;
    String value = list[index].trim();
    if (value.isEmpty || value.toLowerCase() == 'n/a') return null;

    String parsableValue = value.replaceAll(RegExp(r'[^\d.-]'), '');

    return double.tryParse(parsableValue);
  }

  Widget _buildTyreDetailCard(BuildContext context, String label, double? pressureValKpa, double? tempVal,
      bool alertFromMqtt, double maxPressureScaleKpa, double maxTempScale) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final settingsProvider = context.watch<AppSettingsProvider>();

    bool uiPressureAlert = false;
    if (pressureValKpa != null) {
      switch (settingsProvider.pressureUnit) {
        case PressureUnit.bar:
          final pressureBar = pressureValKpa / 100.0;
          if (pressureBar < 1.6 || pressureBar > 3.0) uiPressureAlert = true;
          break;
        case PressureUnit.psi:
          final pressurePsi = pressureValKpa * 0.145038;
          if (pressurePsi < 23 || pressurePsi > 43) uiPressureAlert = true;
          break;
        case PressureUnit.kpa:
          if (pressureValKpa < 160 || pressureValKpa > 300) uiPressureAlert = true;
          break;
      }
    }

    // No lower limit: a cold tyre is normal in winter.
    final bool uiTempAlert = tempVal != null && tempVal > 40;

    bool overallCardAlert = alertFromMqtt || uiPressureAlert || uiTempAlert;

    return Card(
      elevation: 0.8,
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      child: Padding(
        padding: const EdgeInsets.all(10.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(label,
                    style: theme.textTheme.titleMedium?.copyWith(
                        fontSize: 15, fontWeight: FontWeight.w600, color: overallCardAlert ? AppColors.warning : null)),
                if (alertFromMqtt)
                  Icon(Icons.warning_amber_rounded, color: AppColors.danger, size: 20)
                else if (uiPressureAlert || uiTempAlert)
                  Icon(Icons.info_outline_rounded, color: AppColors.warning, size: 20),
              ],
            ),
            const SizedBox(height: 6),
            if (pressureValKpa != null)
              _TyreBarWidget(
                  label: l10n.status_pressureLabel,
                  valueKpa: pressureValKpa,
                  maxPressureScaleKpa: maxPressureScaleKpa,
                  isAlert: alertFromMqtt),
            if (tempVal != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4.0),
                child: Row(
                  children: [
                    SizedBox(
                        width: 55, child: Text(l10n.status_tempLabel, style: theme.textTheme.bodySmall?.copyWith(fontSize: 10))),
                    Text(settingsProvider.formatTemperature(l10n, tempVal, precision: 0), style: theme.textTheme.bodyMedium),
                  ],
                ),
              ),
            if (pressureValKpa == null && tempVal == null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8.0),
                child: Text(l10n.status_noData, style: theme.textTheme.bodySmall?.copyWith(color: theme.hintColor)),
              )
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Values for the TPMS gauges; the cards only need presence.
    final ovmsData = context.watchMetrics(_tyreTopics);
    context.watchMetricPresence(collectSectionTopics(_sections));
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;

    final tyrePressuresRawList = ovmsData.getListMetricAsString(constants.topicVTPressure);
    final tyreTempsRawList = ovmsData.getListMetricAsString(constants.topicVTTemp);
    final tyreAlertsRawList = ovmsData.getListMetricAsString(constants.topicVTAlert);
    final tyreHealthRawList = ovmsData.getListMetricAsString(constants.topicVTHealth);

    int numTyres = 0;
    List<int> lengths = [
      tyrePressuresRawList.length,
      tyreTempsRawList.length,
      tyreAlertsRawList.length,
      tyreHealthRawList.length
    ];
    lengths.removeWhere((l) => l == 0);
    if (lengths.isNotEmpty) {
      numTyres = lengths.reduce((a, b) => a < b ? a : b);
    }

    List<double?> pressuresKpaList = List.generate(numTyres, (i) => _getListNumericValue(tyrePressuresRawList, i));
    List<double?> tempsNumList = List.generate(numTyres, (i) => _getListNumericValue(tyreTempsRawList, i));

    const double fixedMaxPressureForScaleKpa = 400.0;
    const double fixedMaxTempForScale = 50.0;

    final catalogCards = buildMetricSections(
      context,
      _sections,
      data: ovmsData,
      scrollToTopic: widget.scrollToTopic,
      scrollKey: _scrollKey,
    );

    final List<Widget> tyreWidgets = [];
    if (ovmsData.isMetricValidAndNotEmpty(constants.topicVTHealth)) {
      tyreWidgets.add(MetricDisplayCard(
          title: l10n.status_tyreHealth,
          value: ovmsData.getListMetricAsString(constants.topicVTHealth).join(', '),
          icon: Icons.health_and_safety_outlined));
    }
    if (numTyres > 0 && (pressuresKpaList.any((p) => p != null) || tempsNumList.any((t) => t != null))) {
      tyreWidgets.add(Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
          child: Text(l10n.status_tyres_detected(numTyres), style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold))));
      tyreWidgets.add(ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: numTyres,
          itemBuilder: (context, index) {
            double? pVal = pressuresKpaList[index];
            double? tVal = tempsNumList[index];
            bool alert = isAlertLevel(listEntry(tyreAlertsRawList, index));
            String tyreLabel;
            if (numTyres == 2) {
              tyreLabel = index == 0 ? l10n.status_tyreLabelFront : l10n.status_tyreLabelRear;
            } else if (numTyres == 4) {
              final labels = [
                l10n.status_tyreLabelFrontLeft,
                l10n.status_tyreLabelFrontRight,
                l10n.status_tyreLabelRearLeft,
                l10n.status_tyreLabelRearRight
              ];
              tyreLabel = index < labels.length ? labels[index] : l10n.status_tyreLabelGeneric(index + 1);
            } else {
              tyreLabel = l10n.status_tyreLabelGeneric(index + 1);
            }
            if (pVal != null || tVal != null) {
              return _buildTyreDetailCard(context, tyreLabel, pVal, tVal, alert, fixedMaxPressureForScaleKpa, fixedMaxTempForScale);
            }
            return const SizedBox.shrink();
          }));
    } else if (ovmsData.isMetricValidAndNotEmpty(constants.topicVTPressure) ||
        ovmsData.isMetricValidAndNotEmpty(constants.topicVTTemp) ||
        ovmsData.isMetricValidAndNotEmpty(constants.topicVTAlert)) {
      tyreWidgets.add(Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
          child: Text(l10n.status_tyres, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold))));
      tyreWidgets.add(MetricDisplayCard(title: l10n.status_tyres, value: "N/A", icon: Icons.tire_repair_outlined));
    }

    final bool hasAnyData = catalogCards.isNotEmpty || tyreWidgets.isNotEmpty;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: widget.showAppBar
          ? AppBar(
              title: Text(l10n.detailScreen_vehicleStatus_title, style: theme.appBarTheme.titleTextStyle),
              backgroundColor: theme.appBarTheme.backgroundColor,
              elevation: theme.appBarTheme.elevation,
              iconTheme: theme.appBarTheme.iconTheme,
            )
          : null,
      body: MetricRefreshIndicator(
        onRefresh: () async {
          if (ovmsData.connectionStatus == OvmsMqttState.connected) {
            await ovmsData.refreshMetricsForScreen(
              refreshAll: false,
              patterns: ["v.e.*", "v.d.*", "v.t.*"],
            );
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                    content: Text(l10n.detailScreen_refreshing(l10n.detailScreen_dataType_status)),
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
        child: !hasAnyData
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(20.0),
                  child: Text(
                    ovmsData.connectionStatus == OvmsMqttState.connected
                        ? l10n.detailScreen_noData(l10n.detailScreen_dataType_status)
                        : l10n.detailScreen_notConnected(l10n.detailScreen_dataType_status),
                    style: theme.textTheme.bodyMedium?.copyWith(color: theme.hintColor),
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            : ListView(
                padding: withBottomSystemInset(context, const EdgeInsets.fromLTRB(4, 4, 4, 8)),
                children: [
                  ...catalogCards,
                  if (tyreWidgets.isNotEmpty) ...[const SizedBox(height: 10), ...tyreWidgets]
                ],
              ),
      ),
    );
  }
}