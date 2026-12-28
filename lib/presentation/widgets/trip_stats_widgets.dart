import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:ovms_connect/core/models/trip_models.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'dart:math' as math;

import 'package:provider/provider.dart';

import 'package:ovms_connect/core/providers/app_settings_provider.dart';

enum ChartPeriod { daily, weekly, monthly }

String _formatDuration(int totalSeconds) {
  final duration = Duration(seconds: totalSeconds);
  String twoDigits(int n) => n.toString().padLeft(2, '0');
  final hours = twoDigits(duration.inHours);
  final minutes = twoDigits(duration.inMinutes.remainder(60));
  return "$hours:$minutes";
}

String _translateWeekday(BuildContext context, String? weekday) {
  final l10n = AppLocalizations.of(context)!;
  if (weekday == null) return 'N/A';
  switch (weekday.toLowerCase()) {
    case 'monday':
      return l10n.weekday_monday;
    case 'tuesday':
      return l10n.weekday_tuesday;
    case 'wednesday':
      return l10n.weekday_wednesday;
    case 'thursday':
      return l10n.weekday_thursday;
    case 'friday':
      return l10n.weekday_friday;
    case 'saturday':
      return l10n.weekday_saturday;
    case 'sunday':
      return l10n.weekday_sunday;
    default:
      return weekday;
  }
}

int _weekNumber(DateTime date) {
  int dayOfYear = int.parse(DateFormat("D").format(date));
  return ((dayOfYear - date.weekday + 10) / 7).floor();
}

class TotalStatsCard extends StatelessWidget {
  final TotalStats stats;
  const TotalStatsCard({super.key, required this.stats});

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
                Expanded(child: _StatItem(label: l10n.trip_totalTrips, value: stats.totalTrips.toString())),
                Expanded(
                    child: _StatItem(
                        label: l10n.trip_totalDistance, value: settingsProvider.formatDistance(l10n, stats.totalDistanceKm, precision: 0))),
                Expanded(
                    child:
                        _StatItem(label: l10n.trip_totalDuration, value: _formatDuration(stats.totalDurationSeconds))),
              ],
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                    child:
                        _StatItem(label: l10n.trip_longestTrip, value: settingsProvider.formatDistance(l10n, stats.longestTripKm))),
                Expanded(
                    child: _StatItem(
                        label: l10n.trip_shortestTrip, value: settingsProvider.formatDistance(l10n, stats.shortestTripKm))),
                Expanded(child: _StatItem(label: l10n.trip_busiestDay, value: _translateWeekday(context, stats.mostActiveDayOfWeek))),
              ],
            ),
            if (stats.totalEnergyUsedKwh != null) ...[
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                      child: _StatItem(
                          label: l10n.trip_totalEnergyUsed,
                          value: '${stats.totalEnergyUsedKwh!.toStringAsFixed(1)} kWh')),
                ],
              ),
            ],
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

class StatsBarChart extends StatelessWidget {
  final List<StatDetail> stats;
  final ChartPeriod period;

  const StatsBarChart({super.key, required this.stats, required this.period});

  String _getShortWeekday(BuildContext context, int weekday) {
    final l10n = AppLocalizations.of(context)!;
    switch (weekday) {
      case DateTime.monday: return l10n.weekday_short_monday;
      case DateTime.tuesday: return l10n.weekday_short_tuesday;
      case DateTime.wednesday: return l10n.weekday_short_wednesday;
      case DateTime.thursday: return l10n.weekday_short_thursday;
      case DateTime.friday: return l10n.weekday_short_friday;
      case DateTime.saturday: return l10n.weekday_short_saturday;
      case DateTime.sunday: return l10n.weekday_short_sunday;
      default: return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;

    if (stats.isEmpty) {
      return SizedBox(
          height: 200,
          child: Center(
              child: Text(AppLocalizations.of(context)!.common_noStatisticalData)));
    }

    final settings = context.watch<AppSettingsProvider>();
    final double maxVal = stats.isNotEmpty ? stats.map((s) => s.totalDistanceKm).reduce(math.max) : 0;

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
                  '${settings.formatDistance(l10n, stat.totalDistanceKm)}\n'
                      '${l10n.trip_trips(stat.tripCount)}',
                  TextStyle(color: AppColors.textPrimary),
                );
              },
            ),
            touchCallback: (event, response) {
              if (response != null && response.spot != null && event is FlTapUpEvent) {
                final index = response.spot!.touchedBarGroupIndex;
                if (index >= 0 && index < stats.length) {
                  showStatDetailDialog(context, stats[index], period);
                }
              }
            },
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
                  String text;
                  switch (period) {
                    case ChartPeriod.daily:
                      text = _getShortWeekday(context, stat.period.weekday);
                      break;
                    case ChartPeriod.weekly:
                      text = l10n.trip_weekNumber(_weekNumber(stat.period).toString());
                      break;
                    case ChartPeriod.monthly:
                      text = DateFormat.MMM().format(stat.period);
                      break;
                  }
                  return Text(text, style: theme.textTheme.bodySmall?.copyWith(fontSize: 10), textAlign: TextAlign.center);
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
                            toY: stat.totalDistanceKm,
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

void showStatDetailDialog(BuildContext context, StatDetail stat, ChartPeriod period) {
  showDialog(
    context: context,
    builder: (context) => StatDetailDialog(stat: stat, period: period),
  );
}

class StatDetailDialog extends StatelessWidget {
  final StatDetail stat;
  final ChartPeriod period;

  const StatDetailDialog({super.key, required this.stat, required this.period});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final settingsProvider = context.watch<AppSettingsProvider>();
    final theme = Theme.of(context);

    String periodTitle;
    switch (period) {
      case ChartPeriod.daily:
        periodTitle = DateFormat.yMMMEd(settingsProvider.localeCode).format(stat.period);
        break;
      case ChartPeriod.weekly:
        final endPeriod = stat.period.add(const Duration(days: 6));
        periodTitle =
            "${DateFormat.MMMd(settingsProvider.localeCode).format(stat.period)} - ${DateFormat.MMMd(settingsProvider.localeCode).format(endPeriod)}";
        break;
      case ChartPeriod.monthly:
        periodTitle = DateFormat.yMMM(settingsProvider.localeCode).format(stat.period);
        break;
    }

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: AppColors.surfaceBase,
            border: Border.all(color: AppColors.cardBorder.withValues(alpha:0.5)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.trip_detailsFor(periodTitle),
                style: theme.textTheme.titleLarge?.copyWith(color: AppColors.accentPrimary),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              _StatDetailRow(label: l10n.trip_totalTrips, value: stat.tripCount.toString()),
              _StatDetailRow(
                  label: l10n.trip_totalDistance, value: settingsProvider.formatDistance(l10n, stat.totalDistanceKm)),
              _StatDetailRow(label: l10n.trip_totalDuration, value: _formatDuration(stat.totalDurationSeconds)),
              _StatDetailRow(
                  label: l10n.trip_avgSpeed, value: settingsProvider.formatSpeed(l10n, stat.overallAverageSpeedKph)),
              _StatDetailRow(label: l10n.trip_longestTrip, value: settingsProvider.formatDistance(l10n, stat.longestTripKm)),
              _StatDetailRow(label: l10n.trip_shortestTrip, value: settingsProvider.formatDistance(l10n, stat.shortestTripKm)),
              if (period != ChartPeriod.daily && stat.mostActiveDayOfWeek != null)
                _StatDetailRow(label: l10n.trip_busiestDay, value: _translateWeekday(context, stat.mostActiveDayOfWeek!)),
              if (stat.totalEnergyUsedKwh != null)
                _StatDetailRow(
                    label: l10n.trip_totalEnergyUsed,
                    value: '${stat.totalEnergyUsedKwh!.toStringAsFixed(1)} kWh'),
              const SizedBox(height: 24),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(l10n.widget_dashboardConfig_close.toUpperCase()),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatDetailRow extends StatelessWidget {
  final String label;
  final String value;
  const _StatDetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodyMedium),
          Text(value, style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
        ],
      ),
    );
  }
}