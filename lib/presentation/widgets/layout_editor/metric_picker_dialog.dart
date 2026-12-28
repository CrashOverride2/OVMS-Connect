/// Picks a metric topic, searchable, from what the module currently publishes.
library;
import 'package:material_ui/material_ui.dart';

import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/utils/constants.dart' as constants;
import 'package:ovms_connect/l10n/app_localizations.dart';

class MetricPickerDialog extends StatefulWidget {
  final OvmsDataProvider provider;
  const MetricPickerDialog({super.key, required this.provider});

  @override
  State<MetricPickerDialog> createState() => _MetricPickerDialogState();
}

class _MetricPickerDialogState extends State<MetricPickerDialog> {
  late Map<String, List<_MetricInfo>> _categorizedMetrics;
  Map<String, List<_MetricInfo>> _filteredMetrics = {};
  final TextEditingController _searchController = TextEditingController();
  bool _didRunDidChangeDependencies = false;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_filterMetrics);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didRunDidChangeDependencies) {
      _categorizeMetrics();
      _filteredMetrics = _categorizedMetrics;
      _didRunDidChangeDependencies = true;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _filterMetrics() {
    final query = _searchController.text.toLowerCase();
    if (query.isEmpty) {
      setState(() {
        _filteredMetrics = _categorizedMetrics;
      });
      return;
    }

    final Map<String, List<_MetricInfo>> filtered = {};
    _categorizedMetrics.forEach((category, metrics) {
      final matchingMetrics = metrics.where((metric) {
        return metric.topic.toLowerCase().contains(query) ||
            metric.displayName.toLowerCase().contains(query);
      }).toList();
      if (matchingMetrics.isNotEmpty) {
        filtered[category] = matchingMetrics;
      }
    });

    setState(() {
      _filteredMetrics = filtered;
    });
  }

  void _categorizeMetrics() {
    final l10n = AppLocalizations.of(context)!;
    final Map<String, String> categoryMap = {
      l10n.layoutEditor_category_system:
          'm/version,m/hardware,m/serial,m/freeram,m/monotonic,m/tasks,m/time/utc,m/egpio',
      l10n.layoutEditor_category_network: 'm/net',
      l10n.layoutEditor_category_server: 's/',
      l10n.layoutEditor_category_battery: 'v/b',
      l10n.layoutEditor_category_charging: 'v/c',
      l10n.layoutEditor_category_status: 'v/d,v/e',
      l10n.layoutEditor_category_generator: 'v/g',
      l10n.layoutEditor_category_inverter: 'v/i',
      l10n.layoutEditor_category_motor: 'v/m',
      l10n.layoutEditor_category_location: 'v/p',
      l10n.layoutEditor_category_tyres: 'v/t',
      l10n.layoutEditor_category_identification: 'v/vin,v/type',
      l10n.layoutEditor_category_custom: 'x'
    };

    // Uses the provider's own prefix, which differs per transport; empty with
    // no vehicle selected.
    final activeMetrics = widget.provider.getAllMetricsData();
    final Map<String, List<_MetricInfo>> categorized = {};

    for (final topic in activeMetrics.keys) {
      final displayName = _getTopicDisplayName(l10n, topic);

      String category = l10n.layoutEditor_category_custom;
      for (final cat in categoryMap.keys) {
        final prefixes = categoryMap[cat]!.split(',');
        if (prefixes.any((prefix) => topic.startsWith(prefix))) {
          category = cat;
          break;
        }
      }

      if (!categorized.containsKey(category)) {
        categorized[category] = [];
      }
      categorized[category]!
          .add(_MetricInfo(topic: topic, displayName: displayName));
    }

    final sortedCategories = categorized.keys.toList()..sort();
    final Map<String, List<_MetricInfo>> sortedMap = {};
    for (var cat in sortedCategories) {
      categorized[cat]!.sort((a, b) => a.displayName.compareTo(b.displayName));
      sortedMap[cat] = categorized[cat]!;
    }

    _categorizedMetrics = sortedMap;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l10n.layoutEditor_selectMetric),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _searchController,
              decoration: InputDecoration(
                labelText: l10n.layoutEditor_searchMetrics,
                prefixIcon: const Icon(Icons.search),
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: _filteredMetrics.isEmpty
                  ? Center(child: Text(l10n.layoutEditor_noResults))
                  : ListView(
                      children: _filteredMetrics.entries.map((entry) {
                        // Keyed on whether a search is typed: the tile reads
                        // `initiallyExpanded` only once, so the categories
                        // would stay folded over the matches.
                        final searching = _searchController.text.isNotEmpty;
                        return ExpansionTile(
                          key: ValueKey('${entry.key}|$searching'),
                          title: Text(entry.key,
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold)),
                          initiallyExpanded: searching,
                          children: entry.value.map((metric) {
                            return ListTile(
                              title: Text(metric.displayName),
                              subtitle: Text(metric.topic,
                                  style: Theme.of(context).textTheme.bodySmall),
                              onTap: () {
                                Navigator.of(context).pop(metric.topic);
                              },
                            );
                          }).toList(),
                        );
                      }).toList(),
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.serverSettings_cancel),
        ),
      ],
    );
  }
}

class _MetricInfo {
  final String topic;
  final String displayName;
  _MetricInfo({required this.topic, required this.displayName});
}

String _getTopicDisplayName(AppLocalizations l10n, String topic) {
  switch (topic) {
    case constants.topicVBSoc:
      return l10n.topicDisplayName_v_b_soc;
    case constants.topicVBRangeEst:
      return l10n.topicDisplayName_v_b_range_est;
    case constants.topicVCDurationFull:
      return l10n.topicDisplayName_v_c_duration_full;
    case constants.topicVCDurationSoc:
      return l10n.topicDisplayName_v_c_duration_soc;
    case constants.topicVELocked:
      return l10n.topicDisplayName_v_e_locked;
    case constants.topicVCCharging:
      return l10n.topicDisplayName_v_c_charging;
    case constants.topicVCPower:
      return l10n.topicDisplayName_v_c_power;
    case constants.topicVCMode:
      return l10n.topicDisplayName_v_c_mode;
    case constants.topicVB12vVoltage:
      return l10n.topicDisplayName_v_b_12v_voltage;
    case constants.topicVB12vVoltageAlert:
      return l10n.topicDisplayName_v_b_12v_voltage_alert;
    case constants.topicVC12vTemp:
      return l10n.topicDisplayName_v_c_12v_temp;
    case constants.topicVCState:
      return l10n.topicDisplayName_v_c_state;
    case constants.topicNetConnected:
      return l10n.topicDisplayName_m_net_connected;
    case constants.topicNetType:
      return l10n.topicDisplayName_m_net_type;
    case constants.topicNetProvider:
      return l10n.topicDisplayName_m_net_provider;
    case constants.topicNetSq:
      return l10n.topicDisplayName_m_net_sq;
    case constants.topicTimeUtc:
      return l10n.topicDisplayName_m_time_utc;
    case constants.topicVersion:
      return l10n.topicDisplayName_m_version;
    case constants.topicHardware:
      return l10n.topicDisplayName_m_hardware;
    case constants.topicVPGpsLock:
      return l10n.topicDisplayName_v_p_gpslock;
    case constants.topicVPLatitude:
      return l10n.topicDisplayName_v_p_latitude;
    case constants.topicVPLongitude:
      return l10n.topicDisplayName_v_p_longitude;
    case constants.topicVPOdometer:
      return l10n.topicDisplayName_v_p_odometer;
    case constants.topicVEOn:
      return l10n.topicDisplayName_v_e_on;
    case constants.topicVETemp:
      return l10n.topicDisplayName_v_e_temp;
    case constants.topicVEAux12v:
      return l10n.topicDisplayName_v_e_aux12v;
    case constants.topicVBVoltage:
      return l10n.topicDisplayName_v_b_voltage;
    case constants.topicVBTemp:
      return l10n.topicDisplayName_v_b_temp;
    case constants.topicNetMdmSq:
      return l10n.topicDisplayName_m_net_mdm_sq;
    case constants.topicVEValet:
      return l10n.topicDisplayName_v_e_valet;
    case constants.topicVIPower:
      return l10n.topicDisplayName_v_i_power;
    case constants.topicVITemp:
      return l10n.topicDisplayName_v_i_temp;
    case constants.topicVIEfficiency:
      return l10n.topicDisplayName_v_i_efficiency;
    case constants.topicVBEnergyRecdTotal:
      return l10n.topicDisplayName_v_b_energy_recd_total;
    case constants.topicEGpioMonitor:
      return l10n.system_egpioMonitor;
    case constants.topicNetMdmTemp:
      return l10n.network_modemTemp;
    case constants.topicVBRangeSpeed:
      return l10n.battery_rangeSpeed;
    case constants.topicVECtrlLogin:
      return l10n.status_ctrlLogin;
    case constants.topicVECtrlConfig:
      return l10n.status_ctrlConfig;
    default:
      return _formatGenericTopicName(topic);
  }
}

String _formatGenericTopicName(String topic) {
  String displayTitle = topic;
  int firstSeparatorIndex = -1;
  int xIndex = displayTitle.toLowerCase().indexOf('x');

  if (xIndex == 0) {
    int slashIndex = displayTitle.indexOf('/');
    int dotIndex = displayTitle.indexOf('.');

    if (slashIndex != -1 && (dotIndex == -1 || slashIndex < dotIndex)) {
      firstSeparatorIndex = slashIndex;
    } else if (dotIndex != -1 && (slashIndex == -1 || dotIndex < slashIndex)) {
      firstSeparatorIndex = dotIndex;
    }

    if (firstSeparatorIndex != -1 && firstSeparatorIndex > xIndex) {
      displayTitle = displayTitle.substring(firstSeparatorIndex + 1);
    }
  }

  displayTitle = displayTitle
      .replaceAll('/', ' ')
      .replaceAll('.', ' ')
      .replaceAll('_', ' ')
      .trim();
  if (displayTitle.isNotEmpty) {
    displayTitle = displayTitle.split(' ').map((word) {
      if (word.isEmpty) return '';
      if (word.toLowerCase() == 'soc' ||
          word.toLowerCase() == 'soh' ||
          word.toLowerCase() == 'vin') {
        return word.toUpperCase();
      }
      return word.substring(0, 1).toUpperCase() +
          word.substring(1).toLowerCase();
    }).join(' ');
  }

  return displayTitle;
}
