import 'package:material_ui/material_ui.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';

enum BoolValueType { generic, openClose }

class MetricDisplayCard extends StatelessWidget {
  final String title;
  final dynamic value;
  final String? unit;
  final IconData? icon;
  final bool isBoolSpecial;
  final BoolValueType boolValueType;

  const MetricDisplayCard({
    super.key,
    required this.title,
    required this.value,
    this.unit,
    this.icon,
    this.isBoolSpecial = false,
    this.boolValueType = BoolValueType.generic,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final appSettings = context.read<AppSettingsProvider>();
    // A local promotes under `value is String` below; a field never does.
    final dynamic value = this.value;
    String displayValueStr;
    Color? valueColor;
    final theme = Theme.of(context);

    if (value == null) {
      displayValueStr = l10n.valueNotAvailable;
    } else if (value is String && value.trim().toLowerCase() == 'n/a') {
      displayValueStr = l10n.valueNotAvailable;
    } else if (value is List) {
      if (value.isEmpty) {
        displayValueStr = l10n.widget_metricCard_naEmpty;
      } else {
        displayValueStr = value.map((e) => e?.toString() ?? '--').join(', ');
        if (displayValueStr.trim().isEmpty && value.isNotEmpty) {
          displayValueStr = l10n.widget_metricCard_naValues;
        }
      }
    } else if (value is bool) {
      if (boolValueType == BoolValueType.openClose) {
        displayValueStr = value ? l10n.generic_open : l10n.generic_closed;
      } else {
        displayValueStr = value ? l10n.widget_metricCard_yes : l10n.widget_metricCard_no;
      }

      if (isBoolSpecial) {
        valueColor = value ? AppColors.success : AppColors.danger;
      }
    } else if (value is double) {
      if (value.isNaN || value.isInfinite) {
        displayValueStr = l10n.widget_metricCard_naError;
      } else if (value == value.truncate()) {
        displayValueStr = value.toInt().toString();
      } else if (value.abs() < 0.01 && value.abs() > 0) {
        displayValueStr = appSettings.formatNumber(value, precision: 4);
      } else {
        displayValueStr = appSettings.formatNumber(value, precision: 2);
      }
    } else if (value is int) {
      displayValueStr = value.toString();
    } else {
      displayValueStr = value.toString();
    }

    if (displayValueStr.trim().isEmpty) {
      displayValueStr = "--";
    }

    String textToDisplay = displayValueStr;
    bool isNA = textToDisplay == l10n.valueNotAvailable || textToDisplay.startsWith('N/A (') || textToDisplay == '--';
    
    valueColor ??= isNA ? theme.textTheme.bodySmall?.color : theme.textTheme.bodyLarge?.color;


    if (!isNA && (unit?.isNotEmpty ?? false)) {
      textToDisplay += ' $unit';
    }

    // Title and value as one statement for screen readers. An explicit label
    // with excludeSemantics, not MergeSemantics: the value is a SelectableText,
    // whose text-field node drops out of a merge and leaves only the title. The
    // cost is that a screen reader cannot select the value. Pinned in
    // metric_card_semantics_test.dart.
    return Semantics(
      container: true,
      label: '$title: $textToDisplay',
      excludeSemantics: true,
      child: Card(
        margin: theme.cardTheme.margin,
        shape: theme.cardTheme.shape,
        color: theme.cardTheme.color,
        elevation: theme.cardTheme.elevation,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              if (icon != null) ...[
                Icon(icon, color: AppColors.iconSecondary, size: 24),
                const SizedBox(width: 16),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.normal,
                            fontSize: 15,
                          ),
                    ),
                    const SizedBox(height: 4), 
                    SelectableText(
                      textToDisplay,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontSize: 16,
                        color: valueColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}