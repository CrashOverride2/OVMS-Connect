import 'package:material_ui/material_ui.dart';

import 'package:ovms_connect/core/utils/constants.dart' as constants;
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/detail_info/metric_detail_view.dart';

/// Connectivity: the module's overall link, its modem, and Wi-Fi.
const List<MetricSection> _sections = [
  MetricSection(fields: [
    MetricField(
      topic: constants.topicNetConnected,
      title: _overallTitle,
      icon: Icons.network_check_outlined,
      isBoolSpecial: true,
    ),
    MetricField(
      topic: constants.topicNetType,
      title: _activeTypeTitle,
      icon: Icons.settings_ethernet_outlined,
    ),
    MetricField(
      topic: constants.topicNetProvider,
      title: _providerTitle,
      icon: Icons.router_outlined,
    ),
    MetricField(
      topic: constants.topicNetSq,
      title: _signalQualityTitle,
      format: MetricFormat.number,
      precision: 0,
      unit: 'dBm',
      icon: Icons.signal_cellular_alt_outlined,
    ),
    MetricField(
      topic: constants.topicNetIp,
      title: _ipTitle,
      icon: Icons.lan_outlined,
    ),
    MetricField(
      topic: constants.topicNetGoodSq,
      title: _goodSignalTitle,
      icon: Icons.thumb_up_alt_outlined,
      isBoolSpecial: true,
    ),
  ]),
  MetricSection(
    title: _modemTitle,
    fields: [
      MetricField(
        topic: constants.topicNetMdmModel,
        title: _modemModelTitle,
        icon: Icons.developer_board_outlined,
      ),
      MetricField(
        topic: constants.topicNetMdmMode,
        title: _modemModeTitle,
        icon: Icons.five_g_outlined,
      ),
      MetricField(
        topic: constants.topicNetMdmNetwork,
        title: _modemNameTitle,
        icon: Icons.network_cell_outlined,
      ),
      MetricField(
        topic: constants.topicNetMdmSq,
        title: _modemSignalTitle,
        format: MetricFormat.number,
        precision: 0,
        unit: 'dBm',
        icon: Icons.cell_tower_outlined,
      ),
      MetricField(
        topic: constants.topicNetMdmTemp,
        title: _modemTempTitle,
        format: MetricFormat.temperature,
        icon: Icons.thermostat_outlined,
      ),
      MetricField(
        topic: constants.topicNetMdmNetreg,
        title: _modemRegTitle,
        icon: Icons.app_registration_outlined,
      ),
      MetricField(
        topic: constants.topicNetMdmIccid,
        title: _iccidTitle,
        icon: Icons.sim_card_outlined,
      ),
    ],
  ),
  MetricSection(
    title: _wifiTitle,
    fields: [
      MetricField(
        topic: constants.topicNetWifiNetwork,
        title: _wifiNameTitle,
        icon: Icons.wifi_outlined,
      ),
      MetricField(
        topic: constants.topicNetWifiSq,
        title: _wifiSignalTitle,
        format: MetricFormat.number,
        precision: 0,
        unit: 'dBm',
        icon: Icons.wifi_channel_outlined,
      ),
    ],
  ),
];

String _overallTitle(AppLocalizations l10n) => l10n.network_overall;
String _activeTypeTitle(AppLocalizations l10n) => l10n.network_activeType;
String _providerTitle(AppLocalizations l10n) => l10n.network_provider;
String _signalQualityTitle(AppLocalizations l10n) =>
    l10n.topicDisplayName_m_net_sq;
String _ipTitle(AppLocalizations l10n) => l10n.network_ip;
String _goodSignalTitle(AppLocalizations l10n) =>
    l10n.network_goodSignalQuality;
String _modemTitle(AppLocalizations l10n) => l10n.network_modemTitle;
String _modemModelTitle(AppLocalizations l10n) => l10n.network_modemModel;
String _modemModeTitle(AppLocalizations l10n) => l10n.network_modemMode;
String _modemNameTitle(AppLocalizations l10n) => l10n.network_modemName;
String _modemSignalTitle(AppLocalizations l10n) => l10n.network_modemSignal;
String _modemTempTitle(AppLocalizations l10n) => l10n.network_modemTemp;
String _modemRegTitle(AppLocalizations l10n) => l10n.network_modemReg;
String _iccidTitle(AppLocalizations l10n) => l10n.network_iccid;
String _wifiTitle(AppLocalizations l10n) => l10n.network_wifiTitle;
String _wifiNameTitle(AppLocalizations l10n) => l10n.network_wifiName;
String _wifiSignalTitle(AppLocalizations l10n) => l10n.network_wifiSignal;
String _screenTitle(AppLocalizations l10n) => l10n.detailScreen_network_title;
String _dataType(AppLocalizations l10n) => l10n.detailScreen_dataType_network;

class NetworkInfoScreen extends StatelessWidget {
  final bool showAppBar;
  final String? scrollToTopic;

  const NetworkInfoScreen({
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
      refreshPatterns: const ['m.net.*'],
      showAppBar: showAppBar,
      scrollToTopic: scrollToTopic,
    );
  }
}
