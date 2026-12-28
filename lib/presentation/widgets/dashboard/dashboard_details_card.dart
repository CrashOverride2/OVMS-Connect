import 'package:material_ui/material_ui.dart';

import 'package:ovms_connect/core/models/dashboard_field_catalog.dart';
import 'package:ovms_connect/core/models/custom_metric_style.dart';
import 'package:ovms_connect/core/models/ovms_metric_catalog.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/providers/metric_watch.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/dashboard/dashboard_common.dart';

/// One of the three configurable detail cards: charging, generating, driving.
///
/// Subscribes only to the metrics behind its configured fields. Renders
/// nothing when none of them has a value.
class DashboardDetailsCard extends StatelessWidget {
  const DashboardDetailsCard({
    super.key,
    required this.title,
    required this.icon,
    required this.color,
    required this.fieldIds,
    this.customMetrics = const {},
  });

  final String title;
  final IconData icon;
  final Color color;
  final List<String> fieldIds;

  /// How the user wants the custom metrics among [fieldIds] shown.
  final Map<String, CustomMetricStyle> customMetrics;

  @override
  Widget build(BuildContext context) {
    final settings = watchFormattingSettings(context);
    final provider = context.watchMetrics(metricPathsForDashboardFields(fieldIds));
    final l10n = AppLocalizations.of(context)!;

    final rows = <Widget>[];
    for (final id in fieldIds) {
      final row = _buildField(id, provider, settings, l10n);
      if (row != null) rows.add(row);
    }
    if (rows.isEmpty) return const SizedBox.shrink();

    return DashboardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DashboardCardHeader(icon: icon, title: title, color: color),
          const SizedBox(height: 12),
          ...rows,
        ],
      ),
    );
  }

  /// The row for one field id, or null when the metric behind it has no value.
  Widget? _buildField(
    String id,
    OvmsDataProvider provider,
    AppSettingsProvider settings,
    AppLocalizations l10n,
  ) {
    final path = metricPathForDashboardField(id);
    if (path == null) return null;
    final raw = provider.getMetric(path);
    if (!isMetricValid(raw)) return null;

    /// The value as a number, string form parsed; 0 when not numeric.
    num asNum() => raw is num ? raw : (double.tryParse(raw.toString()) ?? 0);

    switch (id) {
      case 'charge_efficiency':
        return DashboardMetricRow(
          label: l10n.dashboard_chargerEfficiency,
          value: "${settings.formatNumber(raw, precision: 1)} %",
          icon: Icons.insights_outlined,
        );
      case 'charge_power':
        // Unlike the generator's, shows N/A rather than zero for a payload
        // without a number.
        final chargePowerWatts = raw is num ? raw.toDouble() : double.tryParse(raw.toString());
        return DashboardMetricRow(
          label: l10n.dashboard_chargerPower,
          value: chargePowerWatts == null
              ? "N/A"
              : "${settings.formatNumber(chargePowerWatts, precision: 1)} kW",
          icon: Icons.offline_bolt_outlined,
        );
      case 'charge_kwh':
        return DashboardMetricRow(
          label: l10n.dashboard_chargedEnergy,
          value: _chargedEnergyValue(raw, settings),
          icon: Icons.local_gas_station_outlined,
        );
      case 'charge_voltage':
        return DashboardMetricRow(
          label: l10n.dashboard_voltage,
          value: "${settings.formatNumber(asNum(), precision: 1)} V",
          icon: Icons.electrical_services_outlined,
        );
      case 'charge_current':
        return DashboardMetricRow(
          label: l10n.dashboard_current,
          value: "${settings.formatNumber(asNum(), precision: 1)} A",
          icon: Icons.waves_outlined,
        );
      case 'charge_limit':
        // A limit of zero means "no limit configured", not "limited to 0 A".
        if (raw is num ? raw == 0 : raw == "0") return null;
        return DashboardMetricRow(
          label: l10n.dashboard_limit,
          value: "${settings.formatNumber(asNum(), precision: 0)} A",
          icon: Icons.speed_outlined,
        );
      case 'charge_temp':
        return DashboardMetricRow(
          label: l10n.dashboard_chargerTemp,
          value: settings.formatTemperature(l10n, raw),
          icon: Icons.thermostat_outlined,
        );
      case 'charge_type':
        return DashboardMetricRow(
          label: l10n.dashboard_chargerType,
          value: "$raw",
          icon: Icons.settings_input_component_outlined,
        );
      case 'generator_efficiency':
        return DashboardMetricRow(
          label: l10n.dashboard_generatorEfficiency,
          value: "${settings.formatNumber(asNum(), precision: 1)} %",
          icon: Icons.insights_outlined,
        );
      case 'generator_power':
        return DashboardMetricRow(
          label: l10n.dashboard_generatorPower,
          value: "${settings.formatNumber(asNum(), precision: 1)} kW",
          icon: Icons.offline_bolt_outlined,
        );
      case 'generator_kwh':
        return DashboardMetricRow(
          label: l10n.dashboard_generatedEnergy,
          value: "${settings.formatNumber(asNum(), precision: 2)} kWh",
          icon: Icons.local_gas_station_outlined,
        );
      case 'generator_voltage':
        return DashboardMetricRow(
          label: l10n.dashboard_voltage,
          value: "${settings.formatNumber(asNum(), precision: 1)} V",
          icon: Icons.electrical_services_outlined,
        );
      case 'generator_current':
        return DashboardMetricRow(
          label: l10n.dashboard_current,
          value: "${settings.formatNumber(asNum(), precision: 1)} A",
          icon: Icons.waves_outlined,
        );
      case 'generator_limit':
        return DashboardMetricRow(
          label: l10n.dashboard_limit,
          value: "${settings.formatNumber(asNum(), precision: 0)} A",
          icon: Icons.speed_outlined,
        );
      case 'generator_mode':
        return DashboardMetricRow(
          label: l10n.dashboard_generatorMode,
          value: "$raw",
          icon: Icons.settings_input_component_outlined,
        );
      case 'driving_inverter_efficiency':
        return DashboardMetricRow(
          label: l10n.dashboard_inverterEfficiency,
          value: "${settings.formatNumber(asNum(), precision: 1)} %",
          icon: Icons.insights_outlined,
        );
      case 'driving_trip_distance':
        return DashboardMetricRow(
          label: l10n.dashboard_tripDistance,
          value: settings.formatDistance(l10n, raw),
          icon: Icons.social_distance_outlined,
        );
      case 'driving_energy_used':
        return DashboardMetricRow(
          label: l10n.dashboard_energyUsed,
          value: _tripEnergyValue(raw, settings),
          icon: Icons.battery_charging_full_outlined,
        );
      case 'driving_energy_regen':
        return DashboardMetricRow(
          label: l10n.dashboard_energyRegen,
          value: _tripEnergyValue(raw, settings),
          icon: Icons.replay_circle_filled_outlined,
        );
      case 'driving_avg_consumption':
        return DashboardMetricRow(
          label: l10n.dashboard_avgConsumption,
          value: settings.formatConsumption(l10n, raw),
          icon: Icons.trending_up_outlined,
        );
      default:
        return _buildRawMetricField(id, raw, settings);
    }
  }

  /// Charged energy. A non-numeric payload is echoed without the unit: the
  /// module sends words here, and "unknown kWh" reads as a measurement.
  String _chargedEnergyValue(dynamic raw, AppSettingsProvider settings) {
    if (raw is num) return "${settings.formatNumber(raw, precision: 2)} kWh";
    if (raw is String) {
      final parsed = double.tryParse(raw);
      return parsed != null ? "${settings.formatNumber(parsed, precision: 2)} kWh" : raw;
    }
    return raw.toString();
  }

  /// Trip energy used and regenerated. Unlike [_chargedEnergyValue], keeps the
  /// unit on a non-numeric payload.
  String _tripEnergyValue(dynamic raw, AppSettingsProvider settings) =>
      "${raw is num ? settings.formatNumber(raw, precision: 2) : raw} kWh";

  /// A raw OVMS path the user added: with their name and icon, else the metric
  /// catalog's.
  Widget? _buildRawMetricField(String id, dynamic raw, AppSettingsProvider settings) {
    if (!id.contains('/')) return null;
    final style = customMetrics[id];
    final valueStr =
        formatRawDashboardValue(raw, settings, yes: 'Yes', no: 'No', unit: style?.unit);
    if (valueStr == null) return null;

    return DashboardMetricRow(
      label: style?.label ?? labelForMetricPath(id),
      value: valueStr,
      icon: customMetricIcon(id, style),
    );
  }
}
