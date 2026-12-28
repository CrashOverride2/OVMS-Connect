import 'package:material_ui/material_ui.dart';

import 'package:ovms_connect/l10n/app_localizations.dart';

import 'package:ovms_connect/core/utils/constants.dart' as constants;
import 'package:ovms_connect/presentation/widgets/detail_info/metric_detail_view.dart';

/// The 12 V system: the battery itself and the DC-DC converter that feeds it.
const List<MetricSection> _sections = [
  MetricSection(
    title: _batteryTitle,
    fields: [
      MetricField(
        topic: constants.topicVB12vVoltage,
        title: _voltageTitle,
        format: MetricFormat.number,
        precision: 1,
        unit: 'V',
        icon: Icons.battery_std_outlined,
      ),
      MetricField(
        topic: constants.topicVB12vVoltageRef,
        title: _refVoltageTitle,
        format: MetricFormat.number,
        precision: 1,
        unit: 'V',
        icon: Icons.compare_arrows_outlined,
      ),
      MetricField(
        topic: constants.topicVB12vVoltageAlert,
        title: _voltageAlertTitle,
        icon: Icons.warning_amber_outlined,
        isBoolSpecial: true,
      ),
      MetricField(
        topic: constants.topicVB12vCurrent,
        title: _currentTitle,
        format: MetricFormat.number,
        precision: 1,
        unit: 'A',
        icon: Icons.power_input_outlined,
      ),
      MetricField(
        topic: constants.topicVECharging12v,
        title: _dcdcActiveTitle,
        icon: Icons.sync_alt_outlined,
        isBoolSpecial: true,
      ),
    ],
  ),
  MetricSection(
    title: _chargerTitle,
    fields: [
      MetricField(
        topic: constants.topicVC12vVoltage,
        title: _chargerVoltageTitle,
        format: MetricFormat.number,
        precision: 1,
        unit: 'V',
        icon: Icons.electrical_services_outlined,
      ),
      MetricField(
        topic: constants.topicVC12vCurrent,
        title: _chargerCurrentTitle,
        format: MetricFormat.number,
        precision: 1,
        unit: 'A',
        icon: Icons.waves_outlined,
      ),
      MetricField(
        topic: constants.topicVC12vPower,
        title: _chargerPowerTitle,
        format: MetricFormat.number,
        precision: 0,
        unit: 'W',
        icon: Icons.offline_bolt_outlined,
      ),
      MetricField(
        topic: constants.topicVC12vTemp,
        title: _chargerTempTitle,
        format: MetricFormat.temperature,
        precision: 1,
        icon: Icons.thermostat_outlined,
      ),
    ],
  ),
];

// Tear-offs, not closures, so the table above stays const.
String _batteryTitle(AppLocalizations l10n) => l10n.battery12v_title;
String _chargerTitle(AppLocalizations l10n) => l10n.battery12v_chargerTitle;
String _voltageTitle(AppLocalizations l10n) => l10n.topicDisplayName_v_b_12v_voltage;
String _refVoltageTitle(AppLocalizations l10n) => l10n.battery12v_refVoltage;
String _voltageAlertTitle(AppLocalizations l10n) => l10n.topicDisplayName_v_b_12v_voltage_alert;
String _currentTitle(AppLocalizations l10n) => l10n.battery12v_current;
String _dcdcActiveTitle(AppLocalizations l10n) => l10n.battery12v_dcdcActive;
String _chargerVoltageTitle(AppLocalizations l10n) => l10n.battery12v_chargerVoltage;
String _chargerCurrentTitle(AppLocalizations l10n) => l10n.battery12v_chargerCurrent;
String _chargerPowerTitle(AppLocalizations l10n) => l10n.battery12v_chargerPower;
String _chargerTempTitle(AppLocalizations l10n) => l10n.topicDisplayName_v_c_12v_temp;
String _screenTitle(AppLocalizations l10n) => l10n.detailScreen_battery12v_title;
String _dataType(AppLocalizations l10n) => l10n.detailScreen_dataType_battery12v;

class Battery12vInfoScreen extends StatelessWidget {
  final bool showAppBar;
  final String? scrollToTopic;

  const Battery12vInfoScreen({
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
      refreshPatterns: const ['v.b.12v.*', 'v.c.12v.*'],
      refreshSpecificMetrics: const [constants.topicVECharging12v],
      showAppBar: showAppBar,
      scrollToTopic: scrollToTopic,
    );
  }
}
