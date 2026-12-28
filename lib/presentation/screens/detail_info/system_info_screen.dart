import 'package:material_ui/material_ui.dart';

import 'package:ovms_connect/core/utils/constants.dart' as constants;
import 'package:ovms_connect/core/utils/formatters.dart' as formatters;
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/detail_info/metric_detail_view.dart';

/// The module itself: firmware, hardware, resources, and its two server links.
const List<MetricSection> _sections = [
  MetricSection(fields: [
    MetricField(
      topic: constants.topicVersion,
      title: _firmwareTitle,
      icon: Icons.info_outline,
    ),
    MetricField(
      topic: constants.topicHardware,
      title: _hardwareTitle,
      icon: Icons.memory,
    ),
    MetricField(
      topic: constants.topicSerial,
      title: _serialTitle,
      icon: Icons.qr_code_2_outlined,
    ),
    MetricField(
      topic: constants.topicObd2EcuOn,
      title: _obd2EcuTitle,
      icon: Icons.settings_input_component_outlined,
      isBoolSpecial: true,
    ),
    MetricField(
      topic: constants.topicFreeRam,
      title: _freeRamTitle,
      format: MetricFormat.number,
      precision: 0,
      unit: 'bytes',
      icon: Icons.developer_board,
    ),
    MetricField(
      topic: constants.topicMonotonic,
      title: _uptimeTitle,
      icon: Icons.timer_outlined,
      // Uptime is seconds since boot shown as d/h/m; the only such field, so
      // no MetricFormat for it.
      customValue: _uptimeValue,
    ),
    MetricField(
      topic: constants.topicTasks,
      title: _tasksTitle,
      format: MetricFormat.number,
      precision: 0,
      icon: Icons.list_alt_outlined,
    ),
    MetricField(
      topic: constants.topicTimeUtc,
      title: _moduleTimeTitle,
      format: MetricFormat.utcTime,
      icon: Icons.access_time_outlined,
    ),
    MetricField(
      topic: constants.topicEGpioInput,
      title: _egpioInTitle,
      format: MetricFormat.list,
      icon: Icons.input_outlined,
    ),
    MetricField(
      topic: constants.topicEGpioOutput,
      title: _egpioOutTitle,
      format: MetricFormat.list,
      icon: Icons.output_outlined,
    ),
    MetricField(
      topic: constants.topicEGpioMonitor,
      title: _egpioMonitorTitle,
      format: MetricFormat.list,
      icon: Icons.monitor_heart_outlined,
    ),
  ]),
  MetricSection(
    title: _serverTitle,
    fields: [
      MetricField(
        topic: constants.topicSV2Connected,
        title: _v2ConnectedTitle,
        icon: Icons.cloud_queue_outlined,
        isBoolSpecial: true,
      ),
      MetricField(
        topic: constants.topicSV2Peers,
        title: _v2PeersTitle,
        format: MetricFormat.number,
        precision: 0,
        icon: Icons.people_alt_outlined,
      ),
      MetricField(
        topic: constants.topicSV3Connected,
        title: _v3ConnectedTitle,
        icon: Icons.cloud_done_outlined,
        isBoolSpecial: true,
      ),
      MetricField(
        topic: constants.topicSV3Peers,
        title: _v3PeersTitle,
        format: MetricFormat.number,
        precision: 0,
        icon: Icons.groups_outlined,
      ),
    ],
  ),
];

String _uptimeValue(MetricValueContext ctx) =>
    formatters.formatMonotonicTime(ctx.raw);

String _firmwareTitle(AppLocalizations l10n) => l10n.system_firmware;
String _hardwareTitle(AppLocalizations l10n) => l10n.system_hardware;
String _serialTitle(AppLocalizations l10n) => l10n.system_serial;
String _obd2EcuTitle(AppLocalizations l10n) => l10n.system_obd2ecu;
String _freeRamTitle(AppLocalizations l10n) => l10n.system_freeRam;
String _uptimeTitle(AppLocalizations l10n) => l10n.system_uptime;
String _tasksTitle(AppLocalizations l10n) => l10n.system_tasks;
String _moduleTimeTitle(AppLocalizations l10n) => l10n.system_moduleTime;
String _egpioInTitle(AppLocalizations l10n) => l10n.system_egpioIn;
String _egpioOutTitle(AppLocalizations l10n) => l10n.system_egpioOut;
String _egpioMonitorTitle(AppLocalizations l10n) => l10n.system_egpioMonitor;
String _serverTitle(AppLocalizations l10n) => l10n.system_serverConnection;
String _v2ConnectedTitle(AppLocalizations l10n) => l10n.system_v2Connected;
String _v2PeersTitle(AppLocalizations l10n) => l10n.system_v2Peers;
String _v3ConnectedTitle(AppLocalizations l10n) => l10n.system_v3Connected;
String _v3PeersTitle(AppLocalizations l10n) => l10n.system_v3Peers;
String _screenTitle(AppLocalizations l10n) =>
    l10n.detailScreen_systemInfo_title;
String _dataType(AppLocalizations l10n) => l10n.detailScreen_dataType_system;

class SystemInfoScreen extends StatelessWidget {
  final bool showAppBar;
  final String? scrollToTopic;

  const SystemInfoScreen({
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
      refreshPatterns: const ['m.*', 's.*'],
      showAppBar: showAppBar,
      scrollToTopic: scrollToTopic,
    );
  }
}
