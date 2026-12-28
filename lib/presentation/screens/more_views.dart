import 'package:material_ui/material_ui.dart';
import 'package:ovms_connect/core/providers/ovms_data_provider.dart';
import 'package:ovms_connect/core/services/server_profile.dart';
import 'package:ovms_connect/core/utils/constants.dart' as constants;
import 'package:ovms_connect/l10n/app_localizations.dart';
import 'package:ovms_connect/presentation/screens/charge_logs/charge_log_list_screen.dart';
import 'package:ovms_connect/presentation/screens/commands_screen.dart';
import 'package:ovms_connect/presentation/screens/console_screen.dart';
import 'package:ovms_connect/presentation/screens/detail_info/battery_12v_info_screen.dart';
import 'package:ovms_connect/presentation/screens/detail_info/battery_info_screen.dart';
import 'package:ovms_connect/presentation/screens/detail_info/charging_info_screen.dart';
import 'package:ovms_connect/presentation/screens/detail_info/climate_scheduler_screen.dart';
import 'package:ovms_connect/presentation/screens/detail_info/event_log_screen.dart';
import 'package:ovms_connect/presentation/screens/detail_info/generator_info_screen.dart';
import 'package:ovms_connect/presentation/screens/detail_info/inverter_info_screen.dart';
import 'package:ovms_connect/presentation/screens/detail_info/location_info_screen.dart';
import 'package:ovms_connect/presentation/screens/detail_info/network_info_screen.dart';
import 'package:ovms_connect/presentation/screens/detail_info/system_info_screen.dart';
import 'package:ovms_connect/presentation/screens/detail_info/trip_info_screen.dart';
import 'package:ovms_connect/presentation/screens/detail_info/vehicle_specific_metrics_screen.dart';
import 'package:ovms_connect/presentation/screens/detail_info/vehicle_status_screen.dart';
import 'package:ovms_connect/presentation/screens/history/metric_history_screen.dart';
import 'package:ovms_connect/presentation/screens/module_configuration_screen.dart';
import 'package:ovms_connect/presentation/screens/timeline/timeline_screen.dart';
import 'package:ovms_connect/presentation/screens/trips/trip_list_screen.dart';
import 'package:ovms_connect/presentation/widgets/vehicle_bound_page.dart';

/// Where a view may be offered.
enum MoreViewGate {
  always,

  /// Only for a vehicle that reports a generator mode.
  generator,

  /// Not on a V2 server; see the climate scheduler's entry.
  notV2,

  /// Only against a PyOVMS server, whose API holds the histories.
  pyovms,
}

/// One screen of the "More" tab; the dashboard's buttons use the same table
/// and conditions.
///
/// [id] is persisted in the dashboard's slot table and travels in backups, so
/// it must never be renamed.
class MoreView {
  final String id;
  final String Function(AppLocalizations l10n) title;
  final IconData icon;
  final MoreViewGate gate;

  /// Builds the screen. [onFeatureSelected] is the tablet shell's detail pane,
  /// for screens that open a further screen inside it.
  final Widget Function(
          bool isTablet, Function(Widget screen, String title)? onFeatureSelected)
      builder;

  const MoreView({
    required this.id,
    required this.title,
    required this.icon,
    required this.builder,
    this.gate = MoreViewGate.always,
  });

  bool isAvailable(OvmsDataProvider provider) {
    switch (gate) {
      case MoreViewGate.always:
        return true;
      case MoreViewGate.generator:
        return provider.isMetricValidAndNotEmpty(constants.topicVGMode);
      // Read live, so a server switch reaches every caller. Independent of the
      // direct WiFi link, which does not change what the configured server
      // offers.
      case MoreViewGate.notV2:
        return !ServerProfile.isV2.value;
      case MoreViewGate.pyovms:
        return ServerProfile.isPyovms.value;
    }
  }
}

/// Prefix of a dashboard slot that opens a view rather than sending a command.
const String moreViewSlotPrefix = 'view_';

bool isMoreViewSlot(String identifier) =>
    identifier.startsWith(moreViewSlotPrefix);

MoreView? moreViewById(String id) {
  for (final view in moreViews) {
    if (view.id == id) return view;
  }
  return null;
}

String _systemInfo(AppLocalizations l) => l.remoteFeatures_systemInfo;
String _hvBattery(AppLocalizations l) => l.remoteFeatures_hvBattery;
String _battery12v(AppLocalizations l) => l.remoteFeatures_12vSystem;
String _charging(AppLocalizations l) => l.remoteFeatures_chargingStatus;
String _generator(AppLocalizations l) => l.remoteFeatures_generator;
String _inverter(AppLocalizations l) => l.remoteFeatures_inverter;
String _tripInfo(AppLocalizations l) => l.remoteFeatures_tripInfo;
String _vehicleStatus(AppLocalizations l) => l.remoteFeatures_vehicleStatus;
String _network(AppLocalizations l) => l.remoteFeatures_networkInfo;
String _location(AppLocalizations l) => l.remoteFeatures_location;
String _eventLog(AppLocalizations l) => l.remoteFeatures_eventLog;
String _vehicleSpecific(AppLocalizations l) => l.remoteFeatures_vehicleSpecific;
String _commands(AppLocalizations l) => l.remoteFeatures_commands;
String _console(AppLocalizations l) => l.remoteFeatures_console;
String _moduleConfig(AppLocalizations l) => l.moduleConfig_title;
String _climateScheduler(AppLocalizations l) =>
    l.remoteFeatures_climateScheduler;
String _timeline(AppLocalizations l) => l.remoteFeatures_timeline;
String _trips(AppLocalizations l) => l.remoteFeatures_trips;
String _chargeLogs(AppLocalizations l) => l.remoteFeatures_chargeLogs;
String _history(AppLocalizations l) => l.remoteFeatures_history;

/// The "More" tab, in menu order.
final List<MoreView> moreViews = [
  MoreView(
      id: 'view_system_info',
      title: _systemInfo,
      icon: Icons.display_settings_outlined,
      builder: (isTablet, _) => SystemInfoScreen(showAppBar: !isTablet)),
  MoreView(
      id: 'view_hv_battery',
      title: _hvBattery,
      icon: Icons.battery_charging_full_outlined,
      builder: (isTablet, onFeatureSelected) => BatteryInfoScreen(
            showAppBar: !isTablet,
            onFeatureSelected: isTablet ? onFeatureSelected : null,
          )),
  MoreView(
      id: 'view_12v',
      title: _battery12v,
      icon: Icons.battery_alert_outlined,
      builder: (isTablet, _) => Battery12vInfoScreen(showAppBar: !isTablet)),
  MoreView(
      id: 'view_charging',
      title: _charging,
      icon: Icons.power_outlined,
      builder: (isTablet, _) => ChargingInfoScreen(showAppBar: !isTablet)),
  MoreView(
      id: 'view_generator',
      title: _generator,
      icon: Icons.power_off_outlined,
      gate: MoreViewGate.generator,
      builder: (isTablet, _) => GeneratorInfoScreen(showAppBar: !isTablet)),
  MoreView(
      id: 'view_inverter',
      title: _inverter,
      icon: Icons.swap_horiz_outlined,
      builder: (isTablet, _) => InverterInfoScreen(showAppBar: !isTablet)),
  MoreView(
      id: 'view_trip_info',
      title: _tripInfo,
      icon: Icons.route_outlined,
      builder: (isTablet, _) => TripInfoScreen(showAppBar: !isTablet)),
  MoreView(
      id: 'view_vehicle_status',
      title: _vehicleStatus,
      icon: Icons.directions_car_outlined,
      builder: (isTablet, _) => VehicleStatusScreen(showAppBar: !isTablet)),
  MoreView(
      id: 'view_network',
      title: _network,
      icon: Icons.wifi_tethering_outlined,
      builder: (isTablet, _) => NetworkInfoScreen(showAppBar: !isTablet)),
  MoreView(
      id: 'view_location',
      title: _location,
      icon: Icons.location_on_outlined,
      builder: (isTablet, _) => LocationInfoScreen(showAppBar: !isTablet)),
  MoreView(
      id: 'view_event_log',
      title: _eventLog,
      icon: Icons.list_alt_rounded,
      builder: (isTablet, _) => EventLogScreen(showAppBar: !isTablet)),
  MoreView(
      id: 'view_vehicle_specific',
      title: _vehicleSpecific,
      icon: Icons.extension_outlined,
      builder: (isTablet, _) =>
          VehicleSpecificMetricsScreen(showAppBar: !isTablet)),
  MoreView(
      id: 'view_commands',
      title: _commands,
      icon: Icons.send_to_mobile_outlined,
      builder: (isTablet, _) => const CommandsScreen()),
  MoreView(
      id: 'view_console',
      title: _console,
      icon: Icons.terminal_outlined,
      builder: (isTablet, _) => const ConsoleScreen()),
  // The module's own settings; their table, and the V2 gate on the
  // configuration editor, are in `ModuleConfigurationScreen`.
  MoreView(
      id: 'view_module_config',
      title: _moduleConfig,
      icon: Icons.settings_applications_outlined,
      builder: (isTablet, onFeatureSelected) => ModuleConfigurationScreen(
            onFeatureSelected: isTablet ? onFeatureSelected : null,
          )),
  // Absent on V2, like the configuration editor (`ModuleConfigurationScreen`):
  // firmware up to 3.3.006 (or with `[server.v2]
  // workaround.legacy_field_enc` set) turns `,` into `;` in the output of
  // `climatecontrol schedule list`, and a day's slots are comma-separated
  // (`07:15/10,08:30/25`, `vehicle_shell.cpp:317`). Saving an untouched day
  // would delete every slot after the first on the module, and the app cannot
  // tell which firmware it talks to.
  MoreView(
      id: 'view_climate_scheduler',
      title: _climateScheduler,
      icon: Icons.thermostat_auto_outlined,
      gate: MoreViewGate.notV2,
      builder: (isTablet, _) =>
          const VehicleBoundPage(child: ClimateSchedulerScreen())),
  MoreView(
      id: 'view_timeline',
      title: _timeline,
      icon: Icons.history,
      gate: MoreViewGate.pyovms,
      builder: (isTablet, onFeatureSelected) => TimelineScreen(
            isTabletView: isTablet,
            onFeatureSelected: isTablet ? onFeatureSelected : null,
          )),
  MoreView(
      id: 'view_trips',
      title: _trips,
      icon: Icons.map_outlined,
      gate: MoreViewGate.pyovms,
      builder: (isTablet, onFeatureSelected) => TripListScreen(
            isTabletView: isTablet,
            onFeatureSelected: isTablet ? onFeatureSelected : null,
          )),
  MoreView(
      id: 'view_charge_logs',
      title: _chargeLogs,
      icon: Icons.ev_station_outlined,
      gate: MoreViewGate.pyovms,
      builder: (isTablet, onFeatureSelected) => ChargeLogListScreen(
            isTabletView: isTablet,
            onFeatureSelected: isTablet ? onFeatureSelected : null,
          )),
  // The metric history PyOVMS records (`/api/v1/vehicles/{id}/history`); an
  // older server answers 404, which the screen handles.
  MoreView(
      id: 'view_history',
      title: _history,
      icon: Icons.show_chart,
      gate: MoreViewGate.pyovms,
      builder: (isTablet, _) => MetricHistoryScreen(isTabletView: isTablet)),
];
