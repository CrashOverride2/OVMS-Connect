import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import 'package:ovms_connect/core/controllers/map_feature_controller.dart';
import 'package:ovms_connect/core/providers/app_settings_provider.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/charge_sites.dart';
import 'package:ovms_connect/core/utils/formatters.dart' as formatters;
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/screens/charge_logs/charge_log_detail_screen.dart';

// Bottom sheets shared by both map renderers; they only read data.

/// A place the car was charged at: charger type, totals and every session, each
/// opening its full log entry.
void showChargeSiteSheet(BuildContext context, ChargeSite site) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => _ChargeSiteSheet(site: site),
  );
}

class _ChargeSiteSheet extends StatelessWidget {
  const _ChargeSiteSheet({required this.site});

  final ChargeSite site;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final settings = context.read<AppSettingsProvider>();
    final theme = Theme.of(context);
    final palette = AppColors.of(context);
    final date = DateFormat.yMMMd(settings.localeCode);
    final time = DateFormat.Hm(settings.localeCode);
    final color = site.isFast ? palette.warning : palette.accentPrimary;
    final energy = site.totalEnergyKwh;
    final maxPower = site.maxPowerKw;

    String soc(double? v) =>
        v == null ? '–' : '${settings.formatNumber(v, precision: 0)}%';

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.75),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                        site.isFast ? Icons.bolt : Icons.ev_station,
                        color: color),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l10n.map_chargeSiteTitle,
                            style: theme.textTheme.titleLarge),
                        Text(
                          site.isFast
                              ? l10n.map_chargeSiteFast
                              : l10n.map_chargeSiteNormal,
                          style: theme.textTheme.bodyMedium
                              ?.copyWith(color: palette.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  _SiteFigure(
                      value: '${site.count}',
                      label: l10n.map_chargeSiteSessions(site.count)),
                  const SizedBox(width: 8),
                  _SiteFigure(
                      value: energy == null
                          ? '–'
                          : '${settings.formatNumber(energy, precision: energy >= 100 ? 0 : 1)} kWh',
                      label: l10n.chargeLog_energyAdded),
                  const SizedBox(width: 8),
                  _SiteFigure(
                      value: maxPower == null
                          ? '–'
                          : '${settings.formatNumber(maxPower, precision: maxPower >= 10 ? 0 : 1)} kW',
                      label: l10n.chargeLog_maxPower),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
              child: Text(
                l10n.map_chargeSiteLast(
                    date.format(site.lastStart.toLocal())),
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: palette.textTertiary),
              ),
            ),
            const Divider(height: 16),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                padding: withBottomSystemInset(
                    context, const EdgeInsets.only(bottom: 8)),
                itemCount: site.sessions.length,
                itemBuilder: (context, index) {
                  final charge = site.sessions[index];
                  final start = charge.startTime.toLocal();
                  final figures = [
                    if (charge.energyAddedKwh != null)
                      '${settings.formatNumber(charge.energyAddedKwh!, precision: 1)} kWh',
                    if (charge.durationSeconds != null)
                      formatters.formatCompactDuration(
                          l10n, Duration(seconds: charge.durationSeconds!)),
                    if (charge.startSoc != null || charge.endSoc != null)
                      l10n.metric_valueRange(
                          soc(charge.startSoc),
                          charge.endSoc == null ? '…' : soc(charge.endSoc)),
                  ].join(' · ');
                  return ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 20),
                    title: Text(
                      '${date.format(start)}  ${time.format(start)}',
                      style: TextStyle(color: palette.textPrimary),
                    ),
                    subtitle: figures.isEmpty
                        ? null
                        : Text(figures,
                            style: TextStyle(color: palette.textSecondary)),
                    trailing: Icon(Icons.chevron_right,
                        color: palette.textTertiary),
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) =>
                              ChargeLogDetailScreen(chargeId: charge.id),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One headline figure of a place: large value over its label.
class _SiteFigure extends StatelessWidget {
  const _SiteFigure({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppColors.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: palette.surfaceSubtle,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(value,
                  style: theme.textTheme.titleMedium?.copyWith(
                      color: palette.textPrimary,
                      fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: 2),
            Text(label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: palette.textSecondary)),
          ],
        ),
      ),
    );
  }
}

/// Start/stop navigation, pick a routing profile, clear the drawn route.
void showRouteOptionsSheet(
    BuildContext context, MapFeatureController controller) {
  final l10n = AppLocalizations.of(context)!;
  showModalBottomSheet(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Text(
              l10n.map_navigateToVehicle,
              style: Theme.of(ctx).textTheme.titleMedium,
            ),
          ),
          const Divider(height: 1),
          if (controller.hasRoute &&
              controller.maneuvers.isNotEmpty) ...[
            ListTile(
              leading: Icon(
                controller.isNavigating
                    ? Icons.stop_circle_outlined
                    : Icons.assistant_navigation,
                color: controller.isNavigating
                    ? AppColors.accentSecondary
                    : AppColors.success,
              ),
              title: Text(controller.isNavigating
                  ? l10n.nav_stopNavigation
                  : l10n.nav_startNavigation),
              textColor: controller.isNavigating
                  ? AppColors.accentSecondary
                  : AppColors.success,
              onTap: () {
                Navigator.pop(ctx);
                if (controller.isNavigating) {
                  controller.stopNavigation();
                } else {
                  controller.startNavigation();
                }
              },
            ),
            const Divider(height: 1),
          ],
          for (final profile in MapRouteProfile.values)
            ListTile(
              leading: Icon(
                profile.icon,
                color: controller.selectedRouteProfile == profile
                    ? AppColors.accentPrimary
                    : null,
              ),
              title: Text(profile.labelOf(l10n)),
              selected: controller.selectedRouteProfile == profile,
              selectedColor: AppColors.accentPrimary,
              onTap: () {
                Navigator.pop(ctx);
                controller.selectRouteProfile(profile);
              },
            ),
          if (controller.hasRoute) ...[
            const Divider(height: 1),
            ListTile(
              leading: Icon(Icons.clear, color: AppColors.accentSecondary),
              title: Text(l10n.map_clearRoute),
              onTap: () {
                Navigator.pop(ctx);
                controller.clearRoute();
              },
            ),
          ],
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}
