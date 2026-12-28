import 'package:material_ui/material_ui.dart';

import 'package:ovms_connect/core/utils/constants.dart' as constants;
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/detail_info/metric_detail_view.dart';

/// The charge session: power flow, limits, timers and totals.
const List<MetricSection> _sections = [
  MetricSection(fields: [
    MetricField(
      topic: constants.topicVCCharging,
      title: _chargingTitle,
      icon: Icons.power_outlined,
      isBoolSpecial: true,
    ),
    MetricField(
      topic: constants.topicVCPower,
      title: _powerTitle,
      format: MetricFormat.number,
      precision: 1,
      unit: 'kW',
      icon: Icons.offline_bolt_outlined,
    ),
    MetricField(
      topic: constants.topicVCEfficiency,
      title: _efficiencyTitle,
      format: MetricFormat.number,
      precision: 1,
      unit: '%',
      icon: Icons.insights_outlined,
    ),
    MetricField(
      topic: constants.topicVCState,
      title: _stateTitle,
      icon: Icons.info_outline,
      customValue: _chargeState,
    ),
    MetricField(
      topic: constants.topicVCMode,
      title: _modeTitle,
      icon: Icons.tune_outlined,
    ),
    MetricField(
      topic: constants.topicVCSubstate,
      title: _substateTitle,
      icon: Icons.subdirectory_arrow_right_outlined,
      customValue: _chargeSubstate,
    ),
    MetricField(
      topic: constants.topicVCVoltage,
      title: _voltageTitle,
      format: MetricFormat.number,
      precision: 0,
      unit: 'V',
      icon: Icons.electrical_services_outlined,
    ),
    MetricField(
      topic: constants.topicVCCurrent,
      title: _currentTitle,
      format: MetricFormat.number,
      precision: 1,
      unit: 'A',
      icon: Icons.waves_outlined,
    ),
    MetricField(
      topic: constants.topicVCClimit,
      title: _limitTitle,
      format: MetricFormat.number,
      precision: 0,
      unit: 'A',
      icon: Icons.battery_charging_full_outlined,
    ),
    MetricField(
      topic: constants.topicVCLimitSoc,
      title: _limitSocTitle,
      format: MetricFormat.number,
      precision: 0,
      unit: '%',
      icon: Icons.rule_folder_outlined,
    ),
    MetricField(
      topic: constants.topicVCLimitRange,
      title: _limitRangeTitle,
      format: MetricFormat.distance,
      icon: Icons.rule_outlined,
    ),
    MetricField(
      topic: constants.topicVCKwh,
      title: _sessionEnergyTitle,
      format: MetricFormat.number,
      precision: 2,
      unit: 'kWh',
      icon: Icons.local_gas_station_outlined,
    ),
    MetricField(
      topic: constants.topicVCKwhGrid,
      title: _kwhFromGridTitle,
      format: MetricFormat.number,
      precision: 2,
      unit: 'kWh',
      icon: Icons.grid_on_outlined,
    ),
    MetricField(
      topic: constants.topicVCKwhGridTotal,
      title: _totalGridEnergyTitle,
      format: MetricFormat.number,
      precision: 0,
      unit: 'kWh',
      icon: Icons.dns_outlined,
    ),
    MetricField(
      topic: constants.topicVBEnergyRecdTotal,
      title: _energyRecdTotalTitle,
      format: MetricFormat.number,
      precision: 0,
      unit: 'kWh',
      icon: Icons.history_toggle_off_outlined,
    ),
    MetricField(
      topic: constants.topicVCTemp,
      title: _chargerTempTitle,
      format: MetricFormat.temperature,
      precision: 1,
      icon: Icons.thermostat_outlined,
    ),
    MetricField(
      topic: constants.topicVCPilot,
      title: _pilotTitle,
      icon: Icons.settings_input_component_outlined,
      isBoolSpecial: true,
    ),
    MetricField(
      topic: constants.topicVCTimerMode,
      title: _timerModeTitle,
      icon: Icons.schedule_outlined,
      isBoolSpecial: true,
    ),
    MetricField(
      topic: constants.topicVCTimerStart,
      title: _timerStartTitle,
      icon: Icons.hourglass_top_outlined,
    ),
    MetricField(
      topic: constants.topicVCDurationFull,
      title: _timeToFullTitle,
      format: MetricFormat.number,
      precision: 0,
      unit: 'min',
      icon: Icons.hourglass_full_outlined,
    ),
    MetricField(
      topic: constants.topicVCDurationSoc,
      title: _timeToTargetTitle,
      format: MetricFormat.number,
      precision: 0,
      unit: 'min',
      icon: Icons.hourglass_bottom_outlined,
    ),
    MetricField(
      topic: constants.topicVCDurationRange,
      title: _durationRangeTitle,
      format: MetricFormat.number,
      precision: 0,
      unit: 'min',
      icon: Icons.hourglass_bottom_rounded,
    ),
    MetricField(
      topic: constants.topicVCTime,
      title: _elapsedTitle,
      format: MetricFormat.number,
      precision: 0,
      unit: 'sec',
      icon: Icons.timer_outlined,
    ),
    MetricField(
      topic: constants.topicVCTimestamp,
      title: _lastChargeEndTitle,
      format: MetricFormat.utcTime,
      icon: Icons.update_outlined,
    ),
    MetricField(
      topic: constants.topicVCType,
      title: _chargerTypeTitle,
      icon: Icons.power_settings_new_outlined,
    ),
  ]),
];

/// The module's charge state, translated. An unknown state is shown by its raw
/// name, so a state added by newer firmware stays visible.
String _chargeState(MetricValueContext ctx) {
  final state = ctx.raw?.toString();
  final l10n = ctx.l10n;
  if (state == null) return l10n.valueNotAvailable;
  switch (state.toLowerCase()) {
    case 'charging':
      return l10n.chargeState_charging;
    case 'topoff':
      return l10n.chargeState_topoff;
    case 'done':
      return l10n.chargeState_done;
    case 'prepare':
      return l10n.chargeState_prepare;
    case 'timerwait':
      return l10n.chargeState_timerwait;
    case 'heating':
      return l10n.chargeState_heating;
    case 'stopped':
      return l10n.chargeState_stopped;
    default:
      return state;
  }
}

String _chargeSubstate(MetricValueContext ctx) {
  final substate = ctx.raw?.toString();
  final l10n = ctx.l10n;
  if (substate == null) return l10n.valueNotAvailable;
  switch (substate.toLowerCase()) {
    case 'scheduledstop':
      return l10n.chargeSubstate_scheduledstop;
    case 'scheduledstart':
      return l10n.chargeSubstate_scheduledstart;
    case 'onrequest':
      return l10n.chargeSubstate_onrequest;
    case 'timerwait':
      return l10n.chargeSubstate_timerwait;
    case 'powerwait':
      return l10n.chargeSubstate_powerwait;
    case 'stopped':
      return l10n.chargeSubstate_stopped;
    case 'interrupted':
      return l10n.chargeSubstate_interrupted;
    default:
      return substate;
  }
}

String _chargingTitle(AppLocalizations l10n) =>
    l10n.topicDisplayName_v_c_charging;
String _powerTitle(AppLocalizations l10n) => l10n.topicDisplayName_v_c_power;
String _efficiencyTitle(AppLocalizations l10n) => l10n.charging_efficiency;
String _stateTitle(AppLocalizations l10n) => l10n.charging_state;
String _modeTitle(AppLocalizations l10n) => l10n.topicDisplayName_v_c_mode;
String _substateTitle(AppLocalizations l10n) => l10n.charging_substate;
String _voltageTitle(AppLocalizations l10n) => l10n.dashboard_voltage;
String _currentTitle(AppLocalizations l10n) => l10n.dashboard_current;
String _limitTitle(AppLocalizations l10n) => l10n.charging_limit;
String _limitSocTitle(AppLocalizations l10n) => l10n.charging_limitSoc;
String _limitRangeTitle(AppLocalizations l10n) => l10n.charging_limitRange;
String _sessionEnergyTitle(AppLocalizations l10n) =>
    l10n.charging_sessionEnergy;
String _kwhFromGridTitle(AppLocalizations l10n) => l10n.charging_kwhFromGrid;
String _totalGridEnergyTitle(AppLocalizations l10n) =>
    l10n.charging_totalGridEnergy;
String _energyRecdTotalTitle(AppLocalizations l10n) =>
    l10n.topicDisplayName_v_b_energy_recd_total;
String _chargerTempTitle(AppLocalizations l10n) => l10n.dashboard_chargerTemp;
String _pilotTitle(AppLocalizations l10n) => l10n.charging_pilot;
String _timerModeTitle(AppLocalizations l10n) => l10n.charging_timerMode;
String _timerStartTitle(AppLocalizations l10n) => l10n.charging_timerStart;
String _timeToFullTitle(AppLocalizations l10n) => l10n.charging_timeToFull;
String _timeToTargetTitle(AppLocalizations l10n) => l10n.charging_timeToTarget;
String _durationRangeTitle(AppLocalizations l10n) =>
    l10n.charging_durationRange;
String _elapsedTitle(AppLocalizations l10n) => l10n.charging_elapsed;
String _lastChargeEndTitle(AppLocalizations l10n) =>
    l10n.charging_lastChargeEnd;
String _chargerTypeTitle(AppLocalizations l10n) => l10n.charging_chargerType;
String _screenTitle(AppLocalizations l10n) => l10n.detailScreen_charging_title;
String _dataType(AppLocalizations l10n) => l10n.detailScreen_dataType_charging;

class ChargingInfoScreen extends StatelessWidget {
  final bool showAppBar;
  final String? scrollToTopic;

  const ChargingInfoScreen({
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
      refreshPatterns: const ['v.c.*'],
      showAppBar: showAppBar,
      scrollToTopic: scrollToTopic,
    );
  }
}
