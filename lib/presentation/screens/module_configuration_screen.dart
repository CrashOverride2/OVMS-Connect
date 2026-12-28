import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/services/server_profile.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/screens/detail_info/ovms_config_screen.dart';
import 'package:ovms_connect/presentation/screens/firmware_update_screen.dart';
import 'package:ovms_connect/presentation/screens/module_config/cellular_settings_screen.dart';
import 'package:ovms_connect/presentation/screens/module_config/locations_screen.dart';
import 'package:ovms_connect/presentation/screens/module_config/live_log_screen.dart';
import 'package:ovms_connect/presentation/screens/module_config/logging_settings_screen.dart';
import 'package:ovms_connect/presentation/screens/module_config/module_diagnostics_screen.dart';
import 'package:ovms_connect/presentation/screens/module_config/module_setting_tables.dart';
import 'package:ovms_connect/presentation/screens/module_config/server_v3_settings_screen.dart';
import 'package:ovms_connect/presentation/screens/module_config/pushover_settings_screen.dart';
import 'package:ovms_connect/presentation/screens/module_config/module_password_screen.dart';
import 'package:ovms_connect/presentation/screens/module_config/time_settings_screen.dart';
import 'package:ovms_connect/presentation/screens/module_config/wifi_settings_screen.dart';
import 'package:ovms_connect/presentation/screens/v2_config_screen.dart';
import 'package:ovms_connect/presentation/widgets/module_settings_form.dart';
import 'package:ovms_connect/presentation/widgets/vehicle_bound_page.dart';

/// One entry of the module configuration hub.
class ModuleFeature {
  const ModuleFeature({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.screenBuilder,
  });

  final String title;
  final String subtitle;
  final IconData icon;

  /// [isTablet] is true when the screen opens in the home shell's detail pane
  /// rather than on a pushed route.
  final Widget Function(bool isTablet) screenBuilder;
}

/// The hub for everything the firmware configures about itself: the pages of
/// its *Config* menu, the firmware update and the raw configuration store. The
/// table is [moduleFeatures].
///
/// Behind the V2 passthrough the generic editor gives way to [V2ConfigScreen]
/// and the locations page is absent, because that wire loses commas. The gate
/// is therefore [ServerProfile.isV2] **and** the transport in use: over the
/// module's own access point both pages come back. The live log exists on the
/// direct link only.
class ModuleConfigurationScreen extends StatelessWidget {
  const ModuleConfigurationScreen({super.key, this.onFeatureSelected});

  /// Set by the home shell on a tablet: the chosen screen replaces the detail
  /// pane instead of being pushed as a route.
  final void Function(Widget screen, String title)? onFeatureSelected;

  /// The entries, in display order. [v2]: the module's answers come through the
  /// V2 passthrough. [direct]: the app is on the module's own access point.
  static List<ModuleFeature> moduleFeatures(AppLocalizations l10n,
          {required bool v2, bool direct = false}) =>
      [
        ModuleFeature(
          title: l10n.moduleWifi_title,
          subtitle: l10n.moduleConfig_wifiSub,
          icon: Icons.wifi,
          screenBuilder: (_) => const WifiSettingsScreen(),
        ),
        // Listed on every module; the page itself says when there is no modem.
        ModuleFeature(
          title: l10n.moduleCellular_title,
          subtitle: l10n.moduleConfig_cellularSub,
          icon: Icons.signal_cellular_alt,
          screenBuilder: (_) => const CellularSettingsScreen(),
        ),
        ModuleFeature(
          title: l10n.moduleTime_title,
          subtitle: l10n.moduleConfig_timeSub,
          icon: Icons.schedule,
          screenBuilder: (_) => const TimeSettingsScreen(),
        ),
        ModuleFeature(
          title: l10n.moduleAuto_title,
          subtitle: l10n.moduleConfig_autostartSub,
          icon: Icons.power_settings_new,
          screenBuilder: (_) => ModuleSettingsScreen(
            title: l10n.moduleAuto_title,
            sections: autostartSections,
          ),
        ),
        ModuleFeature(
          title: l10n.moduleVehicle_title,
          subtitle: l10n.moduleConfig_vehicleSub,
          icon: Icons.directions_car_outlined,
          screenBuilder: (_) => ModuleSettingsScreen(
            title: l10n.moduleVehicle_title,
            sections: vehicleSections,
          ),
        ),
        ModuleFeature(
          title: l10n.moduleServer_title,
          subtitle: l10n.moduleConfig_serverSub,
          icon: Icons.cloud_sync_outlined,
          screenBuilder: (_) => const ServerV3SettingsScreen(),
        ),
        ModuleFeature(
          title: l10n.moduleServerV2_title,
          subtitle: l10n.moduleConfig_serverV2Sub,
          icon: Icons.cloud_outlined,
          screenBuilder: (_) => const ServerV2SettingsScreen(),
        ),
        ModuleFeature(
          title: l10n.moduleNotify_title,
          subtitle: l10n.moduleConfig_notifySub,
          icon: Icons.notifications_active_outlined,
          screenBuilder: (_) => ModuleSettingsScreen(
            title: l10n.moduleNotify_title,
            sections: notifySections,
            intro: l10n.moduleNotify_intro,
          ),
        ),
        ModuleFeature(
          title: l10n.modulePushover_title,
          subtitle: l10n.moduleConfig_pushoverSub,
          icon: Icons.send_to_mobile_outlined,
          screenBuilder: (_) => const PushoverSettingsScreen(),
        ),
        ModuleFeature(
          title: l10n.moduleLogging_title,
          subtitle: l10n.moduleConfig_loggingSub,
          icon: Icons.article_outlined,
          screenBuilder: (_) => const LoggingSettingsScreen(),
        ),
        // The live log is streamed by the module's websocket, which only the
        // direct link reaches.
        if (direct)
          ModuleFeature(
            title: l10n.moduleLiveLog_title,
            subtitle: l10n.moduleConfig_liveLogSub,
            icon: Icons.terminal_outlined,
            screenBuilder: (_) => const LiveLogScreen(),
          ),
        // Absent on V2: a location's stored value carries commas, which the
        // passthrough turns into the `;` that separates its actions.
        if (!v2)
          ModuleFeature(
            title: l10n.moduleLocations_title,
            subtitle: l10n.moduleConfig_locationsSub,
            icon: Icons.place_outlined,
            screenBuilder: (_) => const LocationsScreen(),
          ),
        ModuleFeature(
          title: l10n.moduleWeb_title,
          subtitle: l10n.moduleConfig_webserverSub,
          icon: Icons.language_outlined,
          screenBuilder: (_) => ModuleSettingsScreen(
            title: l10n.moduleWeb_title,
            sections: webServerSections,
            intro: l10n.moduleWeb_intro,
          ),
        ),
        // Write-only, so nothing is read back through the V2 passthrough.
        ModuleFeature(
          title: l10n.modulePassword_title,
          subtitle: l10n.moduleConfig_passwordSub,
          icon: Icons.password_outlined,
          screenBuilder: (_) => const ModulePasswordScreen(),
        ),
        ModuleFeature(
          title: l10n.moduleDiag_title,
          subtitle: l10n.moduleConfig_diagSub,
          icon: Icons.monitor_heart_outlined,
          screenBuilder: (_) => const ModuleDiagnosticsScreen(),
        ),
        ModuleFeature(
          title: l10n.remoteFeatures_firmwareUpdate,
          subtitle: l10n.moduleConfig_firmwareSub,
          icon: Icons.system_update_alt_outlined,
          screenBuilder: (_) => const FirmwareUpdateScreen(),
        ),
        // On V2 the generic editor would corrupt what it edits. Values pass
        // `mp_encode`, which on firmware up to 3.3.006 (or newer with
        // `[server.v2] workaround.legacy_field_enc` set) irreversibly replaces
        // `,` with `;`, and the app cannot tell which firmware it talks to.
        // Writes keep the comma, so opening and saving an unchanged value
        // stores semicolons: `vehicle.timezone` `CET-1CEST,M3.5.0,M10.5.0/3`
        // becomes a rule the firmware cannot parse, and a wrong clock.
        // The protocol's numbered channel ([V2ConfigScreen]) stands in: fewer
        // settings, but correct.
        ModuleFeature(
          title: l10n.moduleConfig_parameters,
          subtitle: v2
              ? l10n.moduleConfig_parametersV2Sub
              : l10n.moduleConfig_parametersSub,
          icon: Icons.tune_outlined,
          screenBuilder: (_) =>
              v2 ? const V2ConfigScreen() : const OvmsConfigScreen(),
        ),
      ];

  void _open(BuildContext context, ModuleFeature feature) {
    final onFeatureSelected = this.onFeatureSelected;
    if (onFeatureSelected != null) {
      onFeatureSelected(
          VehicleBoundPage(child: feature.screenBuilder(true)), feature.title);
    } else {
      Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) =>
                VehicleBoundPage(child: feature.screenBuilder(false))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    // The direct link is lossless. Selected, so a link that drops back to V2
    // while the hub is open takes the two pages with it.
    final direct =
        context.select<OvmsDataProvider, bool>((p) => p.isDirectMode);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.moduleConfig_title)),
      body: ValueListenableBuilder<ServerKind>(
        valueListenable: ServerProfile.kind,
        builder: (context, kind, __) => ListView(
          padding: withBottomSystemInset(context, const EdgeInsets.all(8.0)),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              child: Text(
                l10n.moduleConfig_intro,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: AppColors.textSecondary),
              ),
            ),
            for (final feature in moduleFeatures(l10n,
                v2: kind == ServerKind.v2 && !direct, direct: direct))
              Card(
                elevation: theme.cardTheme.elevation,
                shape: theme.cardTheme.shape,
                color: theme.cardTheme.color,
                margin: theme.cardTheme.margin,
                child: ListTile(
                  leading: Icon(feature.icon,
                      color: AppColors.accentPrimary.withValues(alpha: 0.8)),
                  title: Text(feature.title,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(color: AppColors.textPrimary)),
                  subtitle: Text(feature.subtitle,
                      style: theme.textTheme.bodySmall
                          ?.copyWith(color: AppColors.textTertiary)),
                  trailing: Icon(Icons.arrow_forward_ios_rounded,
                      size: 16, color: AppColors.textTertiary),
                  onTap: () => _open(context, feature),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
