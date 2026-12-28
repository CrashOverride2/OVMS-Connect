import 'package:material_ui/material_ui.dart';

/// The icons a user may give a custom metric on the dashboard, by stable key.
///
/// The key is persisted (per vehicle and in the backup): never rename it. Every
/// glyph must be a `const` here, or the tree-shaker drops it in release builds.
const Map<String, IconData> customMetricIcons = {
  'thermostat': Icons.thermostat_outlined,
  'device_thermostat': Icons.device_thermostat,
  'ac_unit': Icons.ac_unit_outlined,
  'fire': Icons.local_fire_department_outlined,
  'bolt': Icons.bolt_outlined,
  'electric_meter': Icons.electric_meter_outlined,
  'power': Icons.power_outlined,
  'battery_full': Icons.battery_full_outlined,
  'battery_charging': Icons.battery_charging_full_outlined,
  'battery_alert': Icons.battery_alert_outlined,
  'ev_station': Icons.ev_station_outlined,
  'speed': Icons.speed_outlined,
  'route': Icons.route_outlined,
  'straighten': Icons.straighten_outlined,
  'timer': Icons.timer_outlined,
  'schedule': Icons.schedule_outlined,
  'eco': Icons.eco_outlined,
  'trending_up': Icons.trending_up,
  'trending_down': Icons.trending_down,
  'water_drop': Icons.water_drop_outlined,
  'air': Icons.air_outlined,
  'compress': Icons.compress_outlined,
  'tire': Icons.tire_repair_outlined,
  'car': Icons.directions_car_outlined,
  'lock': Icons.lock_outline,
  'light': Icons.lightbulb_outline,
  'cellular': Icons.signal_cellular_alt,
  'wifi': Icons.wifi,
  'gps': Icons.gps_fixed,
  'memory': Icons.memory_outlined,
  'settings': Icons.settings_outlined,
  'warning': Icons.warning_amber_outlined,
  'info': Icons.info_outline,
  'analytics': Icons.analytics_outlined,
};
