import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ovms_connect/core/models/ovms_metric_catalog.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:provider/provider.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/providers/metric_watch.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/presentation/widgets/metric_display_card.dart';
import 'package:ovms_connect/core/services/mqtt_service.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/metric_refresh_indicator.dart';

class VehicleSpecificMetricsScreen extends StatefulWidget {
  final bool showAppBar;
  final String? scrollToTopic;
  const VehicleSpecificMetricsScreen({super.key, this.showAppBar = true, this.scrollToTopic});

  @override
  State<VehicleSpecificMetricsScreen> createState() =>
      _VehicleSpecificMetricsScreenState();
}

class _VehicleSpecificMetricsScreenState
    extends State<VehicleSpecificMetricsScreen> {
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
        settingsProvider.metricRefreshMethod ==
            MetricRefreshMethod.byRequestTopic) {
      ovmsData.refreshMetricsForScreen(
        refreshAll: false,
        patterns: ["x*"],
      );
    }
  }

  Map<String, String?> _extractValueAndUnit(
      dynamic rawValueDyn, AppSettingsProvider settingsProvider) {
    if (rawValueDyn == null) {
      return {'value': 'N/A', 'unit': null};
    }

    if (rawValueDyn is bool) {
      return {'value': rawValueDyn ? 'Yes' : 'No', 'unit': null};
    }
    if (rawValueDyn is num) {
      return {
        'value': settingsProvider.formatNumber(rawValueDyn),
        'unit': null
      };
    }

    String rawValue = rawValueDyn.toString();

    if (rawValue.isEmpty || rawValue.toLowerCase() == 'n/a') {
      return {'value': 'N/A', 'unit': null};
    }

    if (rawValue.toLowerCase() == 'true' || rawValue.toLowerCase() == 'yes') {
      return {'value': 'Yes', 'unit': null};
    }
    if (rawValue.toLowerCase() == 'false' || rawValue.toLowerCase() == 'no') {
      return {'value': 'No', 'unit': null};
    }

    final match = _numberWithUnit.firstMatch(rawValue.trim());

    if (match != null) {
      String numericPart = match.group(1)!;
      String? unitPart = match.group(2);

      double? numVal = double.tryParse(numericPart);
      if (numVal != null) {
        numericPart = settingsProvider.formatNumber(numVal);
      }

      return {'value': numericPart, 'unit': unitPart?.trim()};
    }
    return {'value': rawValue.trim(), 'unit': null};
  }

  /// Static so it is not compiled per row and rebuild.
  static final RegExp _numberWithUnit =
      RegExp(r"^(-?\d*\.?\d+(?:[eE][-+]?\d+)?)\s*([a-zA-Z%°µ\w\/.-]+)?$");

  /// Titles by metric path, which alone determines them.
  final Map<String, String> _titles = {};

  String _formatDisplayTitle(String relativeTopicKey) => _titles.putIfAbsent(
      relativeTopicKey, () => vehicleSpecificMetricTitle(relativeTopicKey));

  /// Rows in title order, cached for the key set they were sorted for: every
  /// `x…` value rebuilds this screen, while the set rarely changes.
  Set<String> _orderedFor = const {};
  List<String> _ordered = const [];

  List<String> _inTitleOrder(Iterable<String> keys) {
    final set = keys.toSet();
    if (setEquals(set, _orderedFor)) return _ordered;
    _orderedFor = set;
    _ordered = set.toList()
      ..sort((a, b) => _formatDisplayTitle(a).compareTo(_formatDisplayTitle(b)));
    return _ordered;
  }

  @override
  Widget build(BuildContext context) {
    // Subscribes to the `x…` set only, so `v/…` traffic does not rebuild it.
    final ovmsData = context.watchVehicleSpecificMetrics();
    context.select<OvmsDataProvider, OvmsMqttState>((p) => p.connectionStatus);
    final settingsProvider = context.watch<AppSettingsProvider>();
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final specificMetrics = ovmsData.getVehicleSpecificMetricsData();

    final List<String> validMetricKeys = _inTitleOrder(
        specificMetrics.keys.where((key) {
      dynamic rawValue = specificMetrics[key];
      if (rawValue == null) return false;
      if (rawValue is String) {
        final trimmedValue = rawValue.trim();
        return trimmedValue.isNotEmpty && trimmedValue.toLowerCase() != 'n/a';
      }
      if (rawValue is List) return rawValue.isNotEmpty;
      return true;
    }));

    return Scaffold(
      appBar: widget.showAppBar
          ? AppBar(
              title: Text(l10n.detailScreen_vehicleSpecific_title,
                  style: theme.appBarTheme.titleTextStyle),
            )
          : null,
      body: MetricRefreshIndicator(
        onRefresh: () async {
          final messenger = ScaffoldMessenger.of(context);
          final refreshingText = l10n.detailScreen_refreshing(
            l10n.detailScreen_dataType_vehicleSpecific,
          );
          final notConnectedText = l10n.error_notConnected;
          if (ovmsData.connectionStatus == OvmsMqttState.connected) {
            await ovmsData.refreshMetricsForScreen(
              refreshAll: false,
              patterns: ["x*"],
            );

            if (!mounted) return;
            messenger.showSnackBar(
              SnackBar(
                  content: Text(refreshingText),
                  backgroundColor: AppColors.info,
                  duration: const Duration(seconds: 1)),
            );
          } else {
            if (mounted) {
              messenger.showSnackBar(
                SnackBar(
                    content: Text(notConnectedText),
                    backgroundColor: AppColors.warning,
                    duration: const Duration(seconds: 2)),
              );
            }
          }
        },
        child: validMetricKeys.isEmpty
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Text(
                    ovmsData.connectionStatus == OvmsMqttState.connected
                        ? l10n.detailScreen_noVehicleSpecificData
                        : l10n.detailScreen_notConnectedVehicleSpecific,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: AppColors.textTertiary),
                  ),
                ),
              )
            : ListView.builder(
                padding: withBottomSystemInset(context, const EdgeInsets.fromLTRB(4, 4, 4, 8)),
                itemCount: validMetricKeys.length,
                itemBuilder: (context, index) {
                  String originalKey = validMetricKeys[index];
                  dynamic rawValue = specificMetrics[originalKey];

                  String displayTitle = _formatDisplayTitle(originalKey);
                  Map<String, String?> extracted =
                      _extractValueAndUnit(rawValue, settingsProvider);
                  String displayValue = extracted['value']!;
                  String? displayUnit = extracted['unit'];

                  bool isBoolType = false;
                  dynamic valueForCard = displayValue;

                  if (displayValue.toLowerCase() == 'yes') {
                    isBoolType = true;
                    valueForCard = true;
                  } else if (displayValue.toLowerCase() == 'no') {
                    isBoolType = true;
                    valueForCard = false;
                  } else {
                    double? numVal = double.tryParse(displayValue.replaceAll(
                        ',', '.')); // Handle both separators
                    if (numVal != null) {
                      valueForCard = displayValue; // Pass the formatted string
                    }
                  }

                  final card = MetricDisplayCard(
                    title: displayTitle,
                    value: valueForCard,
                    unit: displayUnit,
                    icon: _getIconForKey(originalKey),
                    isBoolSpecial: isBoolType,
                  );
                  if (originalKey == widget.scrollToTopic) {
                    return SizedBox(key: _scrollKey, child: card);
                  }
                  return card;
                },
              ),
      ),
    );
  }

  IconData _getIconForKey(String key) {
    final lowerKey = key.toLowerCase();
    if (lowerKey.contains('temp')) {
      return Icons.thermostat_outlined;
    }
    if (lowerKey.contains('volt') || lowerKey.contains('voltage')) {
      return Icons.flash_on_outlined;
    }
    if (lowerKey.contains('current') || lowerKey.contains('amps')) {
      return Icons.power_input_outlined;
    }
    if (lowerKey.contains('power') ||
        lowerKey.contains('chg') ||
        lowerKey.contains('kw')) {
      return Icons.electrical_services_outlined;
    }
    if (lowerKey.contains('soc') || lowerKey.contains('battery')) {
      return Icons.battery_std_outlined;
    }
    if (lowerKey.contains('speed') || lowerKey.contains('rpm')) {
      return Icons.speed_outlined;
    }
    if (lowerKey.contains('odo') ||
        lowerKey.contains('range') ||
        lowerKey.contains('dist')) {
      return Icons.directions_car_outlined;
    }
    if (lowerKey.contains('pressure') || lowerKey.contains('bar')) {
      return Icons.compress_outlined;
    }
    if (lowerKey.contains('stat') ||
        lowerKey.contains('mode') ||
        lowerKey.contains('phase')) {
      return Icons.info_outline;
    }
    if (lowerKey.contains('on') ||
        lowerKey.contains('off') ||
        lowerKey.contains('active') ||
        lowerKey.contains('enable') ||
        lowerKey.contains('awake') ||
        lowerKey.contains('inhibit')) {
      return Icons.toggle_on_outlined;
    }
    if (lowerKey.contains('req')) {
      return Icons.playlist_add_check_circle_outlined;
    }
    if (lowerKey.contains('limit')) {
      return Icons.speed_outlined;
    }
    if (lowerKey.contains('load') || lowerKey.contains('%')) {
      return Icons.pie_chart_outline;
    }
    if (lowerKey.contains('time') || lowerKey.contains('duration')) {
      return Icons.timer_outlined;
    }
    if (lowerKey.contains('cycles')) {
      return Icons.replay_circle_filled_outlined;
    }
    if (lowerKey.contains('recd') ||
        lowerKey.contains('used') ||
        lowerKey.contains('consumption')) {
      return Icons.ev_station_outlined;
    }
    if (lowerKey.contains('setpoint')) return Icons.filter_tilt_shift_outlined;
    if (lowerKey.contains('pump') ||
        lowerKey.contains('compressor') ||
        lowerKey.contains('motor') ||
        lowerKey.contains('inverter')) {
      return Icons.settings_outlined;
    }

    return Icons.display_settings_outlined;
  }
}
