import 'package:material_ui/material_ui.dart';
import 'package:ovms_connect/core/utils/system_insets.dart';

import 'package:ovms_connect/core/providers/vehicle_dashboard_access.dart';
import 'package:ovms_connect/core/providers/metric_watch.dart';
import 'package:ovms_connect/core/services/mqtt_service.dart';
import 'package:ovms_connect/core/utils/constants.dart' as constants;
import 'package:ovms_connect/presentation/widgets/configurable_action_buttons_bar.dart';
import 'package:ovms_connect/core/theme/app_colors.dart';
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/widgets/dashboard/battery_status_card.dart';
import 'package:ovms_connect/presentation/widgets/dashboard/dashboard_details_card.dart';
import 'package:ovms_connect/presentation/widgets/dashboard/trip_stats_row.dart';
import 'package:ovms_connect/presentation/widgets/dashboard/vehicle_stage.dart';
import 'package:ovms_connect/presentation/widgets/metric_refresh_indicator.dart';

/// The dashboard: a stack of independently subscribed sections.
///
/// The screen itself watches only the three metrics that decide which sections
/// exist (charging, generating, driving); each section subscribes to its own,
/// so one reading does not rebuild the page.
class DashboardScreen extends StatefulWidget {
  /// The action bar's key for the home shell's one-off hint, which is drawn over
  /// the shell.
  final GlobalKey? hintActionBarKey;

  const DashboardScreen({super.key, this.hintActionBarKey});

  static const String predefinedActionLock = 'predefined_action_lock';
  static const String predefinedActionWakeup = 'predefined_action_wakeup';
  static const String predefinedActionClimateToggle = 'predefined_action_climate_toggle';
  static const String predefinedActionHomelink = 'predefined_action_homelink_menu';
  static const String predefinedActionValetMode = 'predefined_action_valet_mode';
  static const String predefinedActionChargeStart = 'predefined_action_charge_start';
  static const String predefinedActionChargeStop = 'predefined_action_charge_stop';
  static const String predefinedActionChargeCooldown = 'predefined_action_charge_cooldown';
  static const String predefinedActionChargeMenu = 'predefined_action_charge_menu';

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  /// Metrics pull-to-refresh asks the module to republish: the whole page's, not
  /// one section's.
  static const List<String> _refreshTopics = [
    constants.topicVBSoc, constants.topicVBRangeEst, constants.topicVPOdometer, constants.topicVBPower,
    constants.topicVBTemp, constants.topicVEOn, constants.topicVEParkTime, constants.topicVEDriveTime,
    constants.topicVCTime, constants.topicVPSpeed, constants.topicVCCharging, constants.topicVCDurationFull,
    constants.topicVCLimitSoc, constants.topicVCDurationSoc, constants.topicVCLimitRange, constants.topicVCDurationRange,
    constants.topicVCVoltage, constants.topicVCCurrent, constants.topicVCPower, constants.topicVCKwh,
    constants.topicVCClimit, constants.topicVCTemp, constants.topicVCType, constants.topicVEValet,
    constants.topicVCEfficiency, constants.topicVPTrip, constants.topicVBEnergyUsed, constants.topicVBEnergyRecd,
    constants.topicVBConsumption, constants.topicVIEfficiency, constants.topicVGGenerating, constants.topicVGTime,
    constants.topicVGPower, constants.topicVGKwh, constants.topicVGVoltage, constants.topicVGCurrent,
    constants.topicVGClimit, constants.topicVGMode, constants.topicVGEfficiency,
  ];

  @override
  Widget build(BuildContext context) {
    final detailFields = context.watchDashboardFields();
    // Only the three state metrics, which decide the detail card on screen.
    final ovmsProvider = context.watchMetrics(const [
      constants.topicVCCharging,
      constants.topicVGGenerating,
      constants.topicVEOn,
    ]);
    final l10n = AppLocalizations.of(context)!;

    final isGenerating = ovmsProvider.getMetric<bool>(constants.topicVGGenerating) ?? false;
    final isCharging = !isGenerating && (ovmsProvider.getMetric<bool>(constants.topicVCCharging) ?? false);
    final isVehicleOn = ovmsProvider.getMetric<bool>(constants.topicVEOn) ?? false;

    return Scaffold(
      body: MetricRefreshIndicator(
        onRefresh: () async {
          if (ovmsProvider.connectionStatus == OvmsMqttState.connected) {
            await ovmsProvider.refreshMetricsForScreen(
              refreshAll: false,
              specificMetrics: _refreshTopics,
            );

            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(l10n.homeScreen_snackbar_refreshing),
                  backgroundColor: AppColors.info,
                  duration: const Duration(seconds: 1),
                ),
              );
            }
          } else {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(l10n.homeScreen_snackbar_notConnected),
                  backgroundColor: AppColors.warning,
                  duration: const Duration(seconds: 2),
                ),
              );
            }
          }
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: withBottomSystemInset(
              context, const EdgeInsets.only(bottom: 24.0)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 10, 20, 10),
                child: Column(
                  children: [
                    VehicleStage(),
                    SizedBox(height: 10),
                    TripStatsRow(),
                  ],
                ),
              ),
              const BatteryStatusCard(),
              if (isCharging)
                DashboardDetailsCard(
                  title: l10n.dashboard_chargingDetailsTitle,
                  icon: Icons.power_outlined,
                  color: AppColors.success,
                  fieldIds: detailFields.charging,
                  customMetrics: detailFields.customMetrics,
                ),
              if (isGenerating)
                DashboardDetailsCard(
                  title: l10n.dashboard_generatorDetailsTitle,
                  icon: Icons.power_off_outlined,
                  color: AppColors.warning,
                  fieldIds: detailFields.generator,
                  customMetrics: detailFields.customMetrics,
                ),
              if (isVehicleOn && !isCharging && !isGenerating)
                DashboardDetailsCard(
                  title: l10n.dashboard_drivingTripDetailsTitle,
                  icon: Icons.directions_car_filled_outlined,
                  color: AppColors.info,
                  fieldIds: detailFields.driving,
                  customMetrics: detailFields.customMetrics,
                ),
              ConfigurableActionButtonsBar(key: widget.hintActionBarKey),
            ],
          ),
        ),
      ),
    );
  }
}
