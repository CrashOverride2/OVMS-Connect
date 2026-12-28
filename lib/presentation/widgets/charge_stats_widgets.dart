import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:ovms_connect/core/models/charge_log_models.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import 'dart:math' as math;

String _formatDuration(int totalSeconds) {
  final duration = Duration(seconds: totalSeconds);
  String twoDigits(int n) => n.toString().padLeft(2, '0');
  final hours = twoDigits(duration.inHours);
  final minutes = twoDigits(duration.inMinutes.remainder(60));
  return "$hours:$minutes";
}

class TotalChargeStatsCard extends StatelessWidget {
  final TotalChargeStats stats;
  const TotalChargeStatsCard({super.key, required this.stats});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final settingsProvider = context.watch<AppSettingsProvider>();
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 20.0, horizontal: 8.0),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _StatItem(label: l10n.chargeLog_totalCharges, value: stats.totalCharges.toString())),
                Expanded(
                    child: _StatItem(
                        label: l10n.chargeLog_totalEnergy, value: '${settingsProvider.formatNumber(stats.totalEnergyKwh, precision: 1)} kWh')),
                Expanded(
                    child:
                        _StatItem(label: l10n.chargeLog_totalDuration, value: _formatDuration(stats.totalDurationSeconds))),
              ],
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                    child: _StatItem(
                        label: l10n.chargeLog_avgEnergy, value: '${settingsProvider.formatNumber(stats.averageEnergyKwh, precision: 1)} kWh')),
                Expanded(
                    child: _StatItem(label: l10n.chargeLog_avgDuration, value: _formatDuration(stats.averageDurationSeconds))),
                Expanded(
                    child: _StatItem(
                        label: l10n.chargeLog_avgSocGained, value: '${settingsProvider.formatNumber(stats.averageSocGained, precision: 1)} %')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatItem extends StatelessWidget {
  final String label;
  final String value;
  const _StatItem({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          value,
          style: theme.textTheme.headlineSmall
              ?.copyWith(color: AppColors.textPrimary, fontWeight: FontWeight.bold, fontSize: 22),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(color: AppColors.textTertiary, fontSize: 11),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class ChargeStatsBarChart extends StatelessWidget {
  final List<MonthlyChargeStats> stats;

  const ChargeStatsBarChart({super.key, required this.stats});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final settingsProvider = context.watch<AppSettingsProvider>();

    if (stats.isEmpty) {
      return SizedBox(
          height: 200,
          child: Center(
              child: Text(AppLocalizations.of(context)!.common_noStatisticalData)));
    }

    final double maxVal = stats.isNotEmpty ? stats.map((s) => s.totalEnergyKwh).reduce(math.max) : 0;

    return Container(
      height: 220,
      padding: const EdgeInsets.fromLTRB(12, 24, 12, 12),
      child: BarChart(
        BarChartData(
          maxY: maxVal > 0 ? maxVal * 1.2 : 10,
          barTouchData: BarTouchData(
            touchTooltipData: BarTouchTooltipData(
              getTooltipColor: (_) => AppColors.surfaceInput,
              getTooltipItem: (group, groupIndex, rod, rodIndex) {
                final stat = stats[groupIndex];
                return BarTooltipItem(
                  '${settingsProvider.formatNumber(stat.totalEnergyKwh, precision: 1)} kWh\n${l10n.chargeLog_charges(stat.totalCharges)}',
                  TextStyle(color: AppColors.textPrimary),
                );
              },
            ),
          ),
          titlesData: FlTitlesData(
            leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                getTitlesWidget: (value, meta) {
                  final index = value.toInt();
                  if (index >= stats.length) return const Text('');
                  final stat = stats[index];
                  return Text(DateFormat.MMM().format(stat.period), style: theme.textTheme.bodySmall?.copyWith(fontSize: 10));
                },
                reservedSize: 40,
              ),
            ),
          ),
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          barGroups: stats
              .asMap()
              .map((index, stat) => MapEntry(
                    index,
                    BarChartGroupData(
                      x: index,
                      barRods: [
                        BarChartRodData(
                            toY: stat.totalEnergyKwh,
                            color: AppColors.accentPrimary,
                            width: 16,
                            borderRadius:
                                const BorderRadius.only(topLeft: Radius.circular(4), topRight: Radius.circular(4))),
                      ],
                    ),
                  ))
              .values
              .toList(),
        ),
      ),
    );
  }
}