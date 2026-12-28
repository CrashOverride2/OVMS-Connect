import 'package:material_ui/material_ui.dart';

import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/utils/constants.dart' as constants;
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/detail_info/metric_detail_view.dart';

/// Energy in and out of the pack, for the current trip and the lifetime.
const List<MetricSection> _sections = [
  MetricSection(fields: [
    MetricField(
      topic: constants.topicVPTrip,
      title: _tripDistanceTitle,
      format: MetricFormat.distance,
      icon: Icons.social_distance_outlined,
    ),
    MetricField(
      topic: constants.topicVBEnergyUsed,
      title: _energyUsedTitle,
      format: MetricFormat.number,
      precision: 2,
      unit: 'kWh',
      icon: Icons.battery_charging_full_outlined,
    ),
    MetricField(
      topic: constants.topicVBCoulombUsed,
      title: _coulombUsedTitle,
      format: MetricFormat.number,
      precision: 1,
      unit: 'Ah',
      icon: Icons.battery_charging_full_outlined,
    ),
    MetricField(
      topic: constants.topicVBEnergyRecd,
      title: _energyRegenTitle,
      format: MetricFormat.number,
      precision: 2,
      unit: 'kWh',
      icon: Icons.replay_circle_filled_outlined,
    ),
    MetricField(
      topic: constants.topicVBCoulombRecd,
      title: _coulombRecdTitle,
      format: MetricFormat.number,
      precision: 1,
      unit: 'Ah',
      icon: Icons.replay_circle_filled_outlined,
    ),
    // Recovered energy as a share of energy drawn; `energy_used` rides along
    // so the row follows both metrics.
    MetricField(
      topic: constants.topicVBEnergyRecd,
      extraTopics: [constants.topicVBEnergyUsed],
      title: _regenPercentageTitle,
      icon: Icons.percent_outlined,
      customValue: _regenPercentage,
      visibleWhen: _hasRegenPercentage,
    ),
    MetricField(
      topic: constants.topicVBConsumption,
      title: _avgConsumptionTitle,
      icon: Icons.trending_up_outlined,
      customValue: _consumption,
    ),
    MetricField(
      topic: constants.topicVBEnergyUsedTotal,
      title: _energyUsedTotalTitle,
      format: MetricFormat.number,
      precision: 0,
      unit: 'kWh',
      icon: Icons.data_usage_outlined,
    ),
    MetricField(
      topic: constants.topicVBCoulombUsedTotal,
      title: _coulombUsedTotalTitle,
      format: MetricFormat.number,
      precision: 0,
      unit: 'Ah',
      icon: Icons.data_usage_outlined,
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
      topic: constants.topicVBCoulombRecdTotal,
      title: _coulombRecdTotalTitle,
      format: MetricFormat.number,
      precision: 0,
      unit: 'Ah',
      icon: Icons.history_toggle_off_outlined,
    ),
  ]),
];

const List<String> _refreshMetrics = [
  constants.topicVPTrip,
  constants.topicVBEnergyUsed,
  constants.topicVBCoulombUsed,
  constants.topicVBEnergyRecd,
  constants.topicVBCoulombRecd,
  constants.topicVBConsumption,
  constants.topicVBEnergyUsedTotal,
  constants.topicVBCoulombUsedTotal,
  constants.topicVBEnergyRecdTotal,
  constants.topicVBCoulombRecdTotal,
];

/// [raw] as a number, or null when missing or not numeric.
double? _asNumber(dynamic raw) {
  if (raw is num) return raw.toDouble();
  if (raw is String) return double.tryParse(raw);
  return null;
}

/// False until the trip has drawn energy, which would divide by zero.
bool _hasRegenPercentage(OvmsDataProvider data) {
  final used = _asNumber(data.getMetric(constants.topicVBEnergyUsed));
  final recd = _asNumber(data.getMetric(constants.topicVBEnergyRecd));
  return used != null && recd != null && used > 0;
}

String? _regenPercentage(MetricValueContext ctx) {
  final used = _asNumber(ctx.data.getMetric(constants.topicVBEnergyUsed));
  final recd = _asNumber(ctx.raw);
  if (used == null || recd == null || used <= 0) return null;
  return '${ctx.settings.formatNumber(recd / used * 100, precision: 1)}%';
}

String _consumption(MetricValueContext ctx) =>
    ctx.settings.formatConsumption(ctx.l10n, ctx.raw);

String _tripDistanceTitle(AppLocalizations l10n) => l10n.dashboard_tripDistance;
String _energyUsedTitle(AppLocalizations l10n) => l10n.dashboard_energyUsed;
String _coulombUsedTitle(AppLocalizations l10n) => l10n.trip_coulombUsed;
String _energyRegenTitle(AppLocalizations l10n) => l10n.dashboard_energyRegen;
String _coulombRecdTitle(AppLocalizations l10n) => l10n.trip_coulombRecd;
String _regenPercentageTitle(AppLocalizations l10n) =>
    l10n.trip_regenPercentage;
String _avgConsumptionTitle(AppLocalizations l10n) =>
    l10n.dashboard_avgConsumption;
String _energyUsedTotalTitle(AppLocalizations l10n) =>
    l10n.trip_energyUsedTotal;
String _coulombUsedTotalTitle(AppLocalizations l10n) =>
    l10n.trip_coulombUsedTotal;
String _energyRecdTotalTitle(AppLocalizations l10n) =>
    l10n.topicDisplayName_v_b_energy_recd_total;
String _coulombRecdTotalTitle(AppLocalizations l10n) =>
    l10n.trip_coulombRecdTotal;
String _screenTitle(AppLocalizations l10n) => l10n.detailScreen_trip_title;
String _dataType(AppLocalizations l10n) => l10n.detailScreen_dataType_trip;

class TripInfoScreen extends StatelessWidget {
  final bool showAppBar;
  final String? scrollToTopic;

  const TripInfoScreen({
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
