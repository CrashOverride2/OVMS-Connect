import 'package:material_ui/material_ui.dart';

import 'package:ovms_connect/core/utils/constants.dart' as constants;
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/detail_info/metric_detail_view.dart';

/// Drive train: inverter and motor. One flat list, no headings.
const List<MetricSection> _sections = [
  MetricSection(fields: [
    MetricField(
      topic: constants.topicVBSoc,
      title: _socTitle,
      format: MetricFormat.number,
      precision: 1,
      unit: '%',
      icon: Icons.battery_charging_full_outlined,
    ),
    MetricField(
      topic: constants.topicVPSpeed,
      title: _speedTitle,
      format: MetricFormat.speed,
      icon: Icons.speed_outlined,
    ),
    MetricField(
      topic: constants.topicVIEfficiency,
      title: _efficiencyTitle,
      format: MetricFormat.number,
      precision: 1,
      unit: '%',
      icon: Icons.settings_input_svideo_outlined,
    ),
    MetricField(
      topic: constants.topicVIPower,
      title: _powerTitle,
      format: MetricFormat.number,
      precision: 1,
      unit: 'kW',
      icon: Icons.power_outlined,
    ),
    MetricField(
      topic: constants.topicVITemp,
      title: _tempTitle,
      format: MetricFormat.temperature,
      precision: 1,
      icon: Icons.thermostat_outlined,
    ),
    MetricField(
      topic: constants.topicVMTemp,
      title: _motorTempTitle,
      format: MetricFormat.temperature,
      precision: 1,
      icon: Icons.settings_outlined,
    ),
    MetricField(
      topic: constants.topicVMRpm,
      title: _motorRpmTitle,
      format: MetricFormat.number,
      precision: 0,
      unit: 'rpm',
      icon: Icons.sync,
    ),
  ]),
];

const List<String> _refreshMetrics = [
  constants.topicVBSoc,
  constants.topicVPSpeed,
  constants.topicVIEfficiency,
  constants.topicVIPower,
  constants.topicVITemp,
  constants.topicVMTemp,
  constants.topicVMRpm,
];

String _socTitle(AppLocalizations l10n) => l10n.topicDisplayName_v_b_soc;
String _speedTitle(AppLocalizations l10n) => l10n.location_speedVehicle;
String _efficiencyTitle(AppLocalizations l10n) => l10n.inverter_efficiency;
String _powerTitle(AppLocalizations l10n) => l10n.inverter_power;
String _tempTitle(AppLocalizations l10n) => l10n.inverter_temp;
String _motorTempTitle(AppLocalizations l10n) => l10n.inverter_motorTemp;
String _motorRpmTitle(AppLocalizations l10n) => l10n.inverter_motorRpm;
String _screenTitle(AppLocalizations l10n) => l10n.detailScreen_inverter_title;
String _dataType(AppLocalizations l10n) => l10n.detailScreen_dataType_inverter;

class InverterInfoScreen extends StatelessWidget {
  final bool showAppBar;
  final String? scrollToTopic;

  const InverterInfoScreen({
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
      refreshSpecificMetrics: _refreshMetrics,
      showAppBar: showAppBar,
      scrollToTopic: scrollToTopic,
    );
  }
}
