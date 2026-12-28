import 'package:material_ui/material_ui.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';

/// One key figure on a trip- or charge-detail screen.
///
/// [subtitle] holds a derived or secondary reading (consumption under energy,
/// the date under a time range), which keeps the number of entries down to a
/// full row; see [MetricTileGroup].
@immutable
class MetricTileData {
  const MetricTileData({
    required this.icon,
    required this.label,
    required this.value,
    this.subtitle,
    this.valueColor,
  });

  final IconData icon;
  final String label;
  final String value;
  final String? subtitle;

  /// Set only where the color means something (a charge gained or spent); null
  /// is the default text color.
  final Color? valueColor;
}

/// Renders [items] as a square-tile grid or as one row per figure, following
/// [AppSettingsProvider.metricLayoutStyle].
///
/// The tiles are a centered [Wrap], not a `GridView`: the entry count depends
/// on what the vehicle reported, and a short last row should stay centered.
class MetricTileGroup extends StatelessWidget {
  const MetricTileGroup({
    super.key,
    required this.items,
    required this.style,
    this.columns = 3,
    this.aspectRatio = 1.04,
    this.padding = const EdgeInsets.all(4.0),
    this.spacing = 4.0,
  });

  final List<MetricTileData> items;
  final MetricLayoutStyle style;

  /// Tile layout only: how many tiles fit across.
  final int columns;

  /// Tile layout only: width ÷ height of a single tile.
  final double aspectRatio;

  final EdgeInsets padding;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return switch (style) {
      MetricLayoutStyle.tiles => _buildTiles(context),
      MetricLayoutStyle.list => _buildList(context),
    };
  }

  Widget _buildTiles(BuildContext context) {
    return Padding(
      padding: padding,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final tileWidth =
              (constraints.maxWidth - spacing * (columns - 1)) / columns;
          return Wrap(
            spacing: spacing,
            runSpacing: spacing,
            alignment: WrapAlignment.center,
            children: [
              for (final item in items)
                SizedBox(
                  width: tileWidth,
                  height: tileWidth / aspectRatio,
                  child: _MetricTileCard(data: item),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildList(BuildContext context) {
    return Padding(
      padding: padding,
      child: Card(
        // [padding] positions the group; the theme's card margin would add to
        // it.
        margin: EdgeInsets.zero,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) Divider(height: 1, color: AppColors.cardBorder),
              _MetricListRow(data: items[i]),
            ],
          ],
        ),
      ),
    );
  }
}

class _MetricTileCard extends StatelessWidget {
  const _MetricTileCard({required this.data});

  final MetricTileData data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(8.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(data.icon, size: 28, color: AppColors.accentPrimary),
            const Spacer(flex: 2),
            Flexible(
              flex: 5,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Value and subtitle scale separately, or a long subtitle
                  // would shrink the value of one tile and not its neighbour's.
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      data.value,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: data.valueColor ?? AppColors.textPrimary,
                        fontSize: 14,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  if (data.subtitle != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2.0),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          data.subtitle!,
                          style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.textTertiary, fontSize: 10),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const Spacer(flex: 1),
            Text(
              data.label,
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: AppColors.textTertiary, fontSize: 10),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricListRow extends StatelessWidget {
  const _MetricListRow({required this.data});

  final MetricTileData data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(data.icon, size: 22, color: AppColors.accentPrimary),
          const SizedBox(width: 14),
          Expanded(
            flex: 4,
            child: Text(
              data.label,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: AppColors.textSecondary),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  data.value,
                  textAlign: TextAlign.end,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: data.valueColor ?? AppColors.textPrimary,
                    fontSize: 15,
                  ),
                ),
                if (data.subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2.0),
                    child: Text(
                      data.subtitle!,
                      textAlign: TextAlign.end,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: AppColors.textTertiary),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
