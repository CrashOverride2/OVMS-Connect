import 'package:material_ui/material_ui.dart';
import 'package:fl_chart/fl_chart.dart';
import 'dart:math' as math;
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/presentation/widgets/cell_bar_chart_widget.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';

class CellLineChartWidget extends StatelessWidget {
  final String title;
  final List<CellDataPoint> cellDataPoints;
  final String unit;
  final IconData? icon;

  const CellLineChartWidget({
    super.key,
    required this.title,
    required this.cellDataPoints,
    required this.unit,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context)!;
    final appSettings = context.read<AppSettingsProvider>();

    final Color lineColor = AppColors.accentPrimary;
    final Color alertColor = AppColors.danger;
    final Color minColor = AppColors.warning;
    final Color maxColor = AppColors.accentSecondary;

    if (cellDataPoints.isEmpty) {
      return Card(
        child: ListTile(
          leading: icon != null ? Icon(icon, color: AppColors.iconSecondary) : null,
          title: Text(title),
          subtitle: Text(l10n.widget_cellBarChart_noData, style: TextStyle(color: AppColors.textTertiary)),
        ),
      );
    }
    
    double overallMin = cellDataPoints.map((p) => p.value).reduce(math.min);
    double overallMax = cellDataPoints.map((p) => p.value).reduce(math.max);
    
    final double diff = (overallMax - overallMin).abs();
    double yAxisPadding = diff * 0.1;
    if (diff.abs() < 0.001) yAxisPadding = 0.05; 

    double yAxisMin = overallMin - yAxisPadding;
    double yAxisMax = overallMax + yAxisPadding;

    if (cellDataPoints.every((p) => p.value >=0) && yAxisMin < 0 && unit != "°C" && unit != "°F") {
        yAxisMin = 0;
    }
    if (yAxisMax <= yAxisMin) {
      yAxisMax = yAxisMin + 0.1; 
    }

    final spots = cellDataPoints.map((p) => FlSpot(p.index.toDouble(), p.value)).toList();

    Widget chartWidget = SizedBox(
      height: 250,
      child: LineChart(
        LineChartData(
          minY: yAxisMin,
          maxY: yAxisMax,
          lineBarsData: [
            LineChartBarData(
              spots: spots,
              isCurved: true,
              color: lineColor,
              barWidth: 2.5,
              isStrokeCapRound: true,
              dotData: FlDotData(
                show: true,
                getDotPainter: (spot, percent, barData, index) {
                  final point = cellDataPoints[index];
                  if (point.isAlert) {
                    return FlDotCirclePainter(radius: 5, color: alertColor, strokeWidth: 1.5, strokeColor: AppColors.surfaceElevated);
                  }
                  final bool isMin = (point.value - overallMin).abs() < 0.0001;
                  final bool isMax = (point.value - overallMax).abs() < 0.0001;
                  if (isMin) {
                    return FlDotSquarePainter(size: 8, color: minColor,);
                  }
                  if (isMax) {
                    return FlDotSquarePainter(size: 8, color: maxColor,);
                  }
                  return FlDotCirclePainter(radius: 1.5, color: lineColor);
                },
              ),
              belowBarData: BarAreaData(show: true, color: lineColor.withValues(alpha:0.2)),
            ),
          ],
          titlesData: FlTitlesData(
            show: true,
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 30,
                interval: (cellDataPoints.length / 5).ceil().toDouble(),
                getTitlesWidget: (double value, TitleMeta meta) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 8.0),
                    child: Text((value.toInt() + 1).toString(), style: TextStyle(color: AppColors.textTertiary.withValues(alpha:0.8), fontSize: 10)),
                  );
                },
              ),
            ),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 50,
                getTitlesWidget: (double value, TitleMeta meta) {
                  // The min/max lines are rarely round numbers: no label.
                  if (value == meta.max || value == meta.min) {
                    return Container();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(right: 6.0),
                    child: Text(meta.formattedValue, style: TextStyle(color: AppColors.textTertiary.withValues(alpha:0.8), fontSize: 10)),
                  );
                },
              ),
            ),
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          ),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: true,
            getDrawingHorizontalLine: (value) => FlLine(color: AppColors.textTertiary.withValues(alpha:0.15), strokeWidth: 0.6),
            getDrawingVerticalLine: (value) => FlLine(color: AppColors.textTertiary.withValues(alpha:0.1), strokeWidth: 0.6),
          ),
          borderData: FlBorderData(show: true, border: Border.all(color: AppColors.textTertiary.withValues(alpha:0.3), width: 0.8)),
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              // Otherwise the chart border clips the tooltip at the top and
              // at both ends of the axis.
              fitInsideHorizontally: true,
              fitInsideVertically: true,
              getTooltipColor: (_) => AppColors.surfaceInput.withValues(alpha:0.97),
              getTooltipItems: (touchedSpots) {
                return touchedSpots.map((spot) {
                  final point = cellDataPoints[spot.spotIndex];
                  String mainText = l10n.widget_cellBarChart_tooltip_cell(point.index + 1, appSettings.formatNumber(point.value, precision: unit == "V" ? 3 : 1), unit);

                  List<TextSpan> childrenSpans = [];
                  if (point.minValue != null) {
                    childrenSpans.add(TextSpan(text: l10n.widget_cellBarChart_tooltip_min(appSettings.formatNumber(point.minValue!, precision: unit == "V" ? 3 : 1), ''), style: TextStyle(color: minColor, fontSize: 10)));
                  }
                  if (point.maxValue != null) {
                    childrenSpans.add(TextSpan(text: l10n.widget_cellBarChart_tooltip_max(appSettings.formatNumber(point.maxValue!, precision: unit == "V" ? 3 : 1), ''), style: TextStyle(color: maxColor, fontSize: 10)));
                  }
                  if (point.isAlert) {
                    childrenSpans.add(TextSpan(text: l10n.widget_cellBarChart_tooltip_alert, style: TextStyle(color: alertColor, fontWeight: FontWeight.bold, fontSize: 10)));
                  }

                  return LineTooltipItem(
                    mainText,
                    TextStyle(color: AppColors.textPrimary, fontWeight: point.isAlert ? FontWeight.bold : FontWeight.w600, fontSize: 12),
                    children: childrenSpans,
                  );
                }).toList();
              },
            ),
          ),
        ),
      ),
    );

    return Card(
      elevation: theme.cardTheme.elevation,
      margin: theme.cardTheme.margin,
      shape: theme.cardTheme.shape,
      color: theme.cardTheme.color,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (icon != null) Icon(icon, color: AppColors.iconSecondary, size: 20),
                if (icon != null) const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.widget_cellChart_title(title, cellDataPoints.length),
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600, color: AppColors.accentPrimary),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildSummaryCard(context, l10n.widget_cellBarChart_summaryMin, '${appSettings.formatNumber(overallMin, precision: unit == "V" ? 3 : 1)}$unit', minColor),
                _buildSummaryCard(context, l10n.widget_cellBarChart_summaryMax, '${appSettings.formatNumber(overallMax, precision: unit == "V" ? 3 : 1)}$unit', maxColor),
                _buildSummaryCard(context, l10n.widget_cellBarChart_delta, '${appSettings.formatNumber(diff, precision: unit == "V" ? 3 : 1)}$unit', AppColors.textSecondary),
              ],
            ),
            const SizedBox(height: 16),
            chartWidget,
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryCard(BuildContext context, String title, String value, Color color) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: AppColors.textTertiary)),
        const SizedBox(height: 2),
        Text(value, style: Theme.of(context).textTheme.titleMedium?.copyWith(color: color, fontWeight: FontWeight.bold, fontSize: 16)),
      ],
    );
  }
}