import 'package:material_ui/material_ui.dart';
import 'package:ovms_connect/core/models/custom_metric_style.dart';
import 'package:ovms_connect/core/models/ovms_metric_catalog.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/app_log.dart';
import 'package:ovms_connect/core/utils/custom_metric_icons.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:provider/provider.dart';

/// Awaits a dashboard configuration [save] and shows a message when it fails,
/// since the change is drawn before it is written. Never throws.
Future<void> reportDashboardSaveFailure(
    BuildContext context, Future<void> save) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final l10n = AppLocalizations.of(context);
  try {
    await save;
  } catch (e) {
    appLog('Dashboard configuration could not be saved: $e');
    if (messenger == null || l10n == null) return;
    messenger.showSnackBar(SnackBar(
      content: Text(l10n.dashboard_saveFailed),
      backgroundColor: AppColors.danger,
    ));
  }
}

/// Subscribes to the settings the formatters read (units, locale) only, so
/// other settings writes do not rebuild the dashboard.
AppSettingsProvider watchFormattingSettings(BuildContext context) {
  context.select<AppSettingsProvider,
          (String, UnitSystem, TemperatureUnit, ConsumptionUnit)>(
      (s) => (s.localeCode, s.unitSystem, s.temperatureUnit, s.consumptionUnit));
  return context.read<AppSettingsProvider>();
}

/// The icon of the custom metric [path]: the user's pick, else the catalog's.
IconData customMetricIcon(String path, CustomMetricStyle? style) =>
    customMetricIcons[style?.icon] ?? iconForMetricPath(path);

/// Whether a metric carries a value worth rendering: the module publishes
/// `N/A` and empty payloads for metrics it has no reading for.
bool isMetricValid(dynamic metricValue) {
  if (metricValue == null) return false;
  if (metricValue is String && (metricValue.trim().isEmpty || metricValue.trim().toLowerCase() == 'n/a')) {
    return false;
  }
  return true;
}

/// True only for a number above zero; for charge targets, `N/A`, empty and 0
/// all mean "no target set".
bool isPositiveMetric(dynamic metricValue) {
  if (!isMetricValid(metricValue)) return false;
  if (metricValue is num) return metricValue > 0;
  if (metricValue is String) return (num.tryParse(metricValue) ?? 0) > 0;
  return false;
}

/// A user-added raw OVMS metric as text, or null when there is nothing to show
/// (no value, `N/A`, a non-finite number, an empty list).
///
/// The user's [unit] follows numbers and lists of values, not yes/no or words.
String? formatRawDashboardValue(
  dynamic raw,
  AppSettingsProvider settings, {
  required String yes,
  required String no,
  String? unit,
}) {
  if (!isMetricValid(raw)) return null;
  if (raw is bool) return raw ? yes : no;
  String withUnit(String value) => unit == null ? value : '$value $unit';
  if (raw is double) {
    if (raw.isNaN || raw.isInfinite) return null;
    return withUnit(raw == raw.truncateToDouble()
        ? raw.toInt().toString()
        : settings.formatNumber(raw, precision: 2));
  }
  if (raw is num) return withUnit(raw.toString());
  if (raw is List) return raw.isEmpty ? null : withUnit(raw.join(', '));
  return raw.toString();
}

/// One icon, label and value line inside a dashboard card.
class DashboardMetricRow extends StatelessWidget {
  const DashboardMetricRow({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5.0),
      child: Semantics(
        // One statement, so a screen reader connects label and value.
        label: '$label: $value',
        excludeSemantics: true,
        child: Row(
          children: [
            Icon(icon, size: 18, color: AppColors.iconDefault.withValues(alpha: 0.8)),
            const SizedBox(width: 10),
            Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
            Text(
              value,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The card chrome every dashboard section shares. [glowColor] is the battery
/// card's charge/generate halo.
class DashboardCard extends StatelessWidget {
  const DashboardCard({super.key, required this.child, this.glowColor});

  final Widget child;
  final Color? glowColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final glow = glowColor;
    return Container(
      margin: theme.cardTheme.margin,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.cardTheme.color,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.cardBorder.withValues(alpha: 0.4), width: 0.8),
        boxShadow: [
          if (glow != null)
            BoxShadow(
              color: glow.withValues(alpha: 0.3),
              blurRadius: 15,
              spreadRadius: 3,
            ),
        ],
      ),
      child: child,
    );
  }
}

/// Heading row of a detail card: coloured icon and title.
class DashboardCardHeader extends StatelessWidget {
  const DashboardCardHeader({
    super.key,
    required this.icon,
    required this.title,
    required this.color,
  });

  final IconData icon;
  final String title;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Icon(icon, color: color, size: 22),
        const SizedBox(width: 8),
        Text(title, style: theme.textTheme.titleMedium?.copyWith(color: color)),
      ],
    );
  }
}
