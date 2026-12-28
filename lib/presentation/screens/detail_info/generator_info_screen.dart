import 'package:material_ui/material_ui.dart';

import 'package:ovms_connect/core/utils/constants.dart' as constants;
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/detail_info/metric_detail_view.dart';

/// Vehicle-to-load / vehicle-to-grid generation.
const List<MetricSection> _sections = [
  MetricSection(fields: [
    MetricField(
      topic: constants.topicVGGenerating,
      title: _generatingTitle,
      icon: Icons.power_off_outlined,
      isBoolSpecial: true,
    ),
    MetricField(
      topic: constants.topicVGState,
      title: _stateTitle,
      icon: Icons.info_outline,
    ),
    MetricField(
      topic: constants.topicVGSubstate,
      title: _substateTitle,
      icon: Icons.subdirectory_arrow_right_outlined,
    ),
    MetricField(
      topic: constants.topicVGPower,
      title: _powerTitle,
      format: MetricFormat.number,
      precision: 1,
      unit: 'kW',
      icon: Icons.offline_bolt_outlined,
    ),
    MetricField(
      topic: constants.topicVGKwh,
      title: _energySessionTitle,
      format: MetricFormat.number,
      precision: 2,
      unit: 'kWh',
      icon: Icons.local_gas_station_outlined,
    ),
    MetricField(
      topic: constants.topicVGVoltage,
      title: _voltageTitle,
      format: MetricFormat.number,
      precision: 0,
      unit: 'V',
      icon: Icons.electrical_services_outlined,
    ),
    MetricField(
      topic: constants.topicVGCurrent,
      title: _currentTitle,
      format: MetricFormat.number,
      precision: 1,
      unit: 'A',
      icon: Icons.waves_outlined,
    ),
    MetricField(
      topic: constants.topicVGEfficiency,
      title: _efficiencyTitle,
      format: MetricFormat.number,
      precision: 1,
      unit: '%',
      icon: Icons.insights_outlined,
    ),
    MetricField(
      topic: constants.topicVGClimit,
      title: _currentLimitTitle,
      format: MetricFormat.number,
      precision: 0,
      unit: 'A',
      icon: Icons.speed_outlined,
    ),
    MetricField(
      topic: constants.topicVGTime,
      title: _runTimeTitle,
      format: MetricFormat.number,
      precision: 0,
      unit: 'sec',
      icon: Icons.timer_outlined,
    ),
    MetricField(
      topic: constants.topicVGKwhGrid,
      title: _energyToGridTitle,
      format: MetricFormat.number,
      precision: 2,
      unit: 'kWh',
      icon: Icons.grid_on_outlined,
    ),
    MetricField(
      topic: constants.topicVGKwhGridTotal,
      title: _energyToGridTotalTitle,
      format: MetricFormat.number,
      precision: 0,
      unit: 'kWh',
      icon: Icons.dns_outlined,
    ),
    MetricField(
      topic: constants.topicVGMode,
      title: _modeTitle,
      icon: Icons.tune_outlined,
    ),
    MetricField(
      topic: constants.topicVGTimerMode,
      title: _timerModeTitle,
      icon: Icons.schedule_outlined,
      isBoolSpecial: true,
    ),
    MetricField(
      topic: constants.topicVGTimerStart,
      title: _timerStartTitle,
      icon: Icons.hourglass_top_outlined,
    ),
    MetricField(
      topic: constants.topicVGType,
      title: _typeTitle,
      icon: Icons.settings_input_component_outlined,
    ),
    MetricField(
      topic: constants.topicVGPilot,
      title: _pilotTitle,
      icon: Icons.power_rounded,
      isBoolSpecial: true,
    ),
    MetricField(
      topic: constants.topicVGLimitRange,
      title: _limitRangeTitle,
      format: MetricFormat.distance,
      icon: Icons.rule_outlined,
    ),
    MetricField(
      topic: constants.topicVGLimitSoc,
      title: _limitSocTitle,
      format: MetricFormat.number,
      precision: 0,
      unit: '%',
      icon: Icons.rule_folder_outlined,
    ),
    MetricField(
      topic: constants.topicVGDurationEmpty,
      title: _durationEmptyTitle,
      format: MetricFormat.number,
      precision: 0,
      unit: 'min',
      icon: Icons.hourglass_empty_outlined,
    ),
    MetricField(
      topic: constants.topicVGDurationRange,
      title: _durationRangeTitle,
      format: MetricFormat.number,
      precision: 0,
      unit: 'min',
      icon: Icons.hourglass_bottom_outlined,
    ),
    MetricField(
      topic: constants.topicVGDurationSoc,
      title: _durationSocTitle,
      format: MetricFormat.number,
      precision: 0,
      unit: 'min',
      icon: Icons.hourglass_bottom_rounded,
    ),
    MetricField(
      topic: constants.topicVGTemp,
      title: _tempTitle,
      format: MetricFormat.temperature,
      precision: 1,
      icon: Icons.thermostat_outlined,
    ),
    MetricField(
      topic: constants.topicVGTimestamp,
      title: _lastGenEndTitle,
      icon: Icons.update_outlined,
    ),
  ]),
];

String _generatingTitle(AppLocalizations l10n) => l10n.generator_generating;
String _stateTitle(AppLocalizations l10n) => l10n.generator_state;
String _substateTitle(AppLocalizations l10n) => l10n.generator_substate;
String _powerTitle(AppLocalizations l10n) => l10n.generator_power;
String _energySessionTitle(AppLocalizations l10n) =>
    l10n.generator_energySession;
String _voltageTitle(AppLocalizations l10n) => l10n.generator_voltage;
String _currentTitle(AppLocalizations l10n) => l10n.generator_current;
String _efficiencyTitle(AppLocalizations l10n) => l10n.generator_efficiency;
String _currentLimitTitle(AppLocalizations l10n) => l10n.generator_currentLimit;
String _runTimeTitle(AppLocalizations l10n) => l10n.generator_runTime;
String _energyToGridTitle(AppLocalizations l10n) => l10n.generator_energyToGrid;
String _energyToGridTotalTitle(AppLocalizations l10n) =>
    l10n.generator_energyToGridTotal;
String _modeTitle(AppLocalizations l10n) => l10n.generator_mode;
String _timerModeTitle(AppLocalizations l10n) => l10n.generator_timerMode;
String _timerStartTitle(AppLocalizations l10n) => l10n.generator_timerStart;
String _typeTitle(AppLocalizations l10n) => l10n.generator_type;
String _pilotTitle(AppLocalizations l10n) => l10n.generator_pilot;
String _limitRangeTitle(AppLocalizations l10n) => l10n.generator_limitRange;
String _limitSocTitle(AppLocalizations l10n) => l10n.generator_limitSoc;
String _durationEmptyTitle(AppLocalizations l10n) =>
    l10n.generator_durationEmpty;
String _durationRangeTitle(AppLocalizations l10n) =>
    l10n.generator_durationRange;
String _durationSocTitle(AppLocalizations l10n) => l10n.generator_durationSoc;
String _tempTitle(AppLocalizations l10n) => l10n.generator_temp;
String _lastGenEndTitle(AppLocalizations l10n) => l10n.generator_lastGenEnd;
String _screenTitle(AppLocalizations l10n) => l10n.detailScreen_generator_title;
String _dataType(AppLocalizations l10n) => l10n.detailScreen_dataType_generator;

class GeneratorInfoScreen extends StatelessWidget {
  final bool showAppBar;
  final String? scrollToTopic;

  const GeneratorInfoScreen({
    super.key,
    this.showAppBar = true,
    this.scrollToTopic,
  });

  @override
  Widget build(BuildContext context) {
    return MetricDetailView(
      sections: _sections,
      title: _screenTitle,
      dataTypeLabel: _dataType,
      refreshPatterns: const ['v.g.*'],
      showAppBar: showAppBar,
      scrollToTopic: scrollToTopic,
    );
  }
}
