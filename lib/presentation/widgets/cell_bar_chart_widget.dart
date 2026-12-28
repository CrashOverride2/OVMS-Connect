import 'package:material_ui/material_ui.dart';
import 'package:fl_chart/fl_chart.dart';
import 'dart:math' as math;
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';

class CellDataPoint {
  final int index;
  final double value;
  final double? minValue; 
  final double? maxValue; 
  final bool isAlert;    

  CellDataPoint({
    required this.index,
    required this.value,
    this.minValue,
    this.maxValue,
    this.isAlert = false,
  });
}

class CellBarChartWidget extends StatelessWidget {
  final String title;
  final List<CellDataPoint> cellDataPoints;
  final String unit;
  final IconData? icon;

  const CellBarChartWidget({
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

    final Color barColor = AppColors.accentPrimary;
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

    List<double> allValuesForScale = [];
    for (var p in cellDataPoints) {
      allValuesForScale.add(p.value);
    }
    if (allValuesForScale.isEmpty) allValuesForScale.add(0.0);

    double overallMin = allValuesForScale.reduce(math.min);
    double overallMax = allValuesForScale.reduce(math.max);
    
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

    final List<BarChartGroupData> barGroups = [];
    const double rodWidth = 8.0; 

    for (int i = 0; i < cellDataPoints.length; i++) {
      final point = cellDataPoints[i];
      final bool isOverallMinCell = (point.value - overallMin).abs() < 0.0001; 
      final bool isOverallMaxCell = (point.value - overallMax).abs() < 0.0001;

      Color mainValueBarColor = barColor;
      if (isOverallMinCell) mainValueBarColor = minColor;
      if (isOverallMaxCell) mainValueBarColor = maxColor;
      if (point.isAlert) mainValueBarColor = alertColor;

      barGroups.add(
        BarChartGroupData(
          x: i,
          barRods: [BarChartRodData(
            toY: point.value,
            fromY: yAxisMin < 0 ? 0 : yAxisMin, 
            color: mainValueBarColor,
            width: rodWidth, 
            borderRadius: const BorderRadius.all(Radius.circular(3.5)), 
          )],
        ),
      );
    }
    
    const int maxCellsForDirectLabels = 10; 
    final bool showDirectBottomLabels = cellDataPoints.length <= maxCellsForDirectLabels;
    final double groupSpace = cellDataPoints.length <= 6 ? 20.0 
                            : (cellDataPoints.length <= 12 ? 16.0 
                            : (cellDataPoints.length <= 18 ? 10.0 
                            : (cellDataPoints.length <=24 ? 8.0 : 6.0))); 
    final double calculatedChartContentWidth = cellDataPoints.length * (rodWidth + groupSpace); 

    Widget chartWidget = SizedBox(
      height: 250, 
      child: BarChart(
        BarChartData(
          alignment: BarChartAlignment.spaceBetween, 
          maxY: yAxisMax,
          minY: yAxisMin,
          barGroups: barGroups,
          groupsSpace: groupSpace, 
          titlesData: FlTitlesData(
            show: true,
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true, 
                reservedSize: 30,
                interval: 1, 
                getTitlesWidget: (double value, TitleMeta meta) {
                  final index = value.toInt();
                  if (index < 0 || index >= cellDataPoints.length) return Container();
                  
                  int showInterval = 1;
                  if (!showDirectBottomLabels) { 
                    if (cellDataPoints.length <= 20) { 
                      showInterval = 2; 
                    } else if (cellDataPoints.length <= 40) { 
                      showInterval = 4;
                    } else if (cellDataPoints.length > 40) { 
                      showInterval = (cellDataPoints.length / 10).ceil(); 
                    }
                  }

                   if (index % showInterval != 0 && index != cellDataPoints.length -1 && index != 0 && !showDirectBottomLabels) {
                       return Container();
                   }
                  return Padding(
                    padding: const EdgeInsets.only(top:8.0), 
                    child: Text((index + 1).toString(), style: TextStyle(color: AppColors.textTertiary.withValues(alpha:0.8), fontSize: 10)), 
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
          borderData: FlBorderData(
            show: true,
            border: Border.all(color: AppColors.textTertiary.withValues(alpha:0.3), width: 0.8), 
          ),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: cellDataPoints.length <= 20, 
            getDrawingHorizontalLine: (value) {
              return FlLine(
                color: AppColors.textTertiary.withValues(alpha:0.15), 
                strokeWidth: 0.6,
              );
            },
             getDrawingVerticalLine: (value) {
              return FlLine(
                color: AppColors.textTertiary.withValues(alpha:0.1), 
                strokeWidth: 0.6,
              );
            },
          ),
          barTouchData: BarTouchData(
            enabled: true, 
            touchTooltipData: BarTouchTooltipData(
              // fl_chart clips to the plot area, which would cut off the
              // tooltip of a tall bar or an outer cell.
              fitInsideHorizontally: true,
              fitInsideVertically: true,
              getTooltipColor: (BarChartGroupData group) {
                return AppColors.surfaceInput.withValues(alpha:0.97);
              },
              tooltipBorder: BorderSide(color: AppColors.accentPrimary.withValues(alpha:0.4), width: 1),
              tooltipPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8), 
              tooltipBorderRadius: BorderRadius.circular(8),
              getTooltipItem: (group, groupIndex, rod, rodIndex) {
                final point = cellDataPoints[group.x.toInt()];

                String mainText = l10n.widget_cellBarChart_tooltip_cell(point.index + 1, appSettings.formatNumber(point.value, precision: unit == "V" ? 3 : 1), unit);

                List<TextSpan> childrenSpans = [];
                if (point.isAlert) {
                  childrenSpans.add(TextSpan(text: l10n.widget_cellBarChart_tooltip_alert, style: TextStyle(color: alertColor, fontWeight: FontWeight.bold, fontSize: 10)));
                }
                
                return BarTooltipItem(
                  mainText, 
                  TextStyle(color: AppColors.textPrimary, fontWeight: point.isAlert ? FontWeight.bold : FontWeight.w600, fontSize: 12), 
                  children: childrenSpans.isNotEmpty ? childrenSpans : null, 
                  textAlign: TextAlign.left, 
                );
              },
            ),
             handleBuiltInTouches: true, 
             touchCallback: (FlTouchEvent event, barTouchResponse) {},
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
            SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Container( 
                  width: math.max(MediaQuery.sizeOf(context).width - 64, calculatedChartContentWidth), 
                  constraints: BoxConstraints(
                    minWidth: MediaQuery.sizeOf(context).width - 64, 
                  ),
                  child: chartWidget,
                )
            ),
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