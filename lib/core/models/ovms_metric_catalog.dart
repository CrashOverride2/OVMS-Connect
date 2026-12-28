import 'package:material_ui/material_ui.dart';

class OvmsMetricEntry {
  final String path;
  final String label;
  final IconData icon;
  const OvmsMetricEntry({required this.path, required this.label, required this.icon});
}

class OvmsMetricCategory {
  final String name;
  final IconData icon;
  final List<OvmsMetricEntry> entries;
  const OvmsMetricCategory({required this.name, required this.icon, required this.entries});
}

const ovmsMetricCatalog = <OvmsMetricCategory>[
  OvmsMetricCategory(name: 'Battery', icon: Icons.battery_charging_full_outlined, entries: [
    OvmsMetricEntry(path: 'v/b/soc', label: 'SoC (%)', icon: Icons.battery_full_outlined),
    OvmsMetricEntry(path: 'v/b/soh', label: 'SoH (%)', icon: Icons.favorite_border),
    OvmsMetricEntry(path: 'v/b/voltage', label: 'Battery Voltage (V)', icon: Icons.electrical_services_outlined),
    OvmsMetricEntry(path: 'v/b/current', label: 'Battery Current (A)', icon: Icons.waves_outlined),
    OvmsMetricEntry(path: 'v/b/power', label: 'Battery Power (kW)', icon: Icons.offline_bolt_outlined),
    OvmsMetricEntry(path: 'v/b/temp', label: 'Battery Temperature', icon: Icons.thermostat_outlined),
    OvmsMetricEntry(path: 'v/b/range/est', label: 'Estimated Range', icon: Icons.drive_eta_outlined),
    OvmsMetricEntry(path: 'v/b/range/ideal', label: 'Ideal Range', icon: Icons.drive_eta_outlined),
    OvmsMetricEntry(path: 'v/b/range/full', label: 'Full Range', icon: Icons.drive_eta_outlined),
    OvmsMetricEntry(path: 'v/b/range/speed', label: 'Range Speed', icon: Icons.speed_outlined),
    OvmsMetricEntry(path: 'v/b/capacity', label: 'Capacity (Ah)', icon: Icons.battery_charging_full_outlined),
    OvmsMetricEntry(path: 'v/b/health', label: 'Battery Health (%)', icon: Icons.local_hospital_outlined),
    OvmsMetricEntry(path: 'v/b/cac', label: 'CAC (Ah)', icon: Icons.science),
    OvmsMetricEntry(path: 'v/b/consumption', label: 'Consumption', icon: Icons.trending_up_outlined),
    OvmsMetricEntry(path: 'v/b/energy/used', label: 'Energy Used (kWh)', icon: Icons.battery_charging_full_outlined),
    OvmsMetricEntry(path: 'v/b/energy/recd', label: 'Energy Recovered (kWh)', icon: Icons.replay_circle_filled_outlined),
    OvmsMetricEntry(path: 'v/b/energy/used/total', label: 'Energy Used Total (kWh)', icon: Icons.battery_charging_full_outlined),
    OvmsMetricEntry(path: 'v/b/energy/recd/total', label: 'Energy Recovered Total (kWh)', icon: Icons.replay_circle_filled_outlined),
    OvmsMetricEntry(path: 'v/b/coulomb/used', label: 'Coulombs Used (Ah)', icon: Icons.battery_charging_full_outlined),
    OvmsMetricEntry(path: 'v/b/coulomb/recd', label: 'Coulombs Recovered (Ah)', icon: Icons.replay_circle_filled_outlined),
    OvmsMetricEntry(path: 'v/b/coulomb/used/total', label: 'Coulombs Used Total (Ah)', icon: Icons.battery_charging_full_outlined),
    OvmsMetricEntry(path: 'v/b/coulomb/recd/total', label: 'Coulombs Recovered Total (Ah)', icon: Icons.replay_circle_filled_outlined),
    OvmsMetricEntry(path: 'v/b/12v/voltage', label: '12V Battery Voltage', icon: Icons.electrical_services_outlined),
    OvmsMetricEntry(path: 'v/b/12v/current', label: '12V Battery Current', icon: Icons.waves_outlined),
    OvmsMetricEntry(path: 'v/b/12v/voltage/ref', label: '12V Reference Voltage', icon: Icons.electrical_services_outlined),
    OvmsMetricEntry(path: 'v/b/12v/voltage/alert', label: '12V Voltage Alert', icon: Icons.warning_amber_outlined),
    OvmsMetricEntry(path: 'v/b/p/level/avg', label: 'Pack Level Avg (%)', icon: Icons.view_list_outlined),
    OvmsMetricEntry(path: 'v/b/p/level/min', label: 'Pack Level Min (%)', icon: Icons.view_list_outlined),
    OvmsMetricEntry(path: 'v/b/p/level/max', label: 'Pack Level Max (%)', icon: Icons.view_list_outlined),
    OvmsMetricEntry(path: 'v/b/p/level/stddev', label: 'Pack Level Std. Dev. (%)', icon: Icons.view_list_outlined),
    OvmsMetricEntry(path: 'v/b/p/voltage/avg', label: 'Pack Voltage Avg (V)', icon: Icons.electrical_services_outlined),
    OvmsMetricEntry(path: 'v/b/p/voltage/min', label: 'Pack Voltage Min (V)', icon: Icons.electrical_services_outlined),
    OvmsMetricEntry(path: 'v/b/p/voltage/max', label: 'Pack Voltage Max (V)', icon: Icons.electrical_services_outlined),
    OvmsMetricEntry(path: 'v/b/p/voltage/stddev', label: 'Pack Voltage Std. Dev. (V)', icon: Icons.electrical_services_outlined),
    OvmsMetricEntry(path: 'v/b/p/voltage/stddev/max', label: 'Pack Voltage Std. Dev. Max (V)', icon: Icons.electrical_services_outlined),
    OvmsMetricEntry(path: 'v/b/p/voltage/grad', label: 'Pack Voltage Gradient (V)', icon: Icons.electrical_services_outlined),
    OvmsMetricEntry(path: 'v/b/p/temp/avg', label: 'Pack Temp Avg', icon: Icons.thermostat_outlined),
    OvmsMetricEntry(path: 'v/b/p/temp/min', label: 'Pack Temp Min', icon: Icons.thermostat_outlined),
    OvmsMetricEntry(path: 'v/b/p/temp/max', label: 'Pack Temp Max', icon: Icons.thermostat_outlined),
    OvmsMetricEntry(path: 'v/b/p/temp/stddev', label: 'Pack Temp Std. Dev.', icon: Icons.thermostat_outlined),
    OvmsMetricEntry(path: 'v/b/p/temp/stddev/max', label: 'Pack Temp Std. Dev. Max', icon: Icons.thermostat_outlined),
    OvmsMetricEntry(path: 'v/b/c/voltage', label: 'Cell Voltages (V)', icon: Icons.grid_view_outlined),
    OvmsMetricEntry(path: 'v/b/c/voltage/min', label: 'Cell Voltage Min (V)', icon: Icons.grid_view_outlined),
    OvmsMetricEntry(path: 'v/b/c/voltage/max', label: 'Cell Voltage Max (V)', icon: Icons.grid_view_outlined),
    OvmsMetricEntry(path: 'v/b/c/voltage/dev/max', label: 'Cell Voltage Max Deviation (V)', icon: Icons.grid_view_outlined),
    OvmsMetricEntry(path: 'v/b/c/voltage/alert', label: 'Cell Voltage Alerts', icon: Icons.warning_amber_outlined),
    OvmsMetricEntry(path: 'v/b/c/temp', label: 'Cell Temperatures', icon: Icons.thermostat_outlined),
    OvmsMetricEntry(path: 'v/b/c/temp/min', label: 'Cell Temp Min', icon: Icons.thermostat_outlined),
    OvmsMetricEntry(path: 'v/b/c/temp/max', label: 'Cell Temp Max', icon: Icons.thermostat_outlined),
    OvmsMetricEntry(path: 'v/b/c/temp/dev/max', label: 'Cell Temp Max Deviation', icon: Icons.thermostat_outlined),
    OvmsMetricEntry(path: 'v/b/c/temp/alert', label: 'Cell Temp Alerts', icon: Icons.warning_amber_outlined),
  ]),
  OvmsMetricCategory(name: 'Charging', icon: Icons.ev_station_outlined, entries: [
    OvmsMetricEntry(path: 'v/c/power', label: 'Charge Power (kW)', icon: Icons.offline_bolt_outlined),
    OvmsMetricEntry(path: 'v/c/current', label: 'Charge Current (A)', icon: Icons.waves_outlined),
    OvmsMetricEntry(path: 'v/c/voltage', label: 'Charge Voltage (V)', icon: Icons.electrical_services_outlined),
    OvmsMetricEntry(path: 'v/c/efficiency', label: 'Charge Efficiency (%)', icon: Icons.insights_outlined),
    OvmsMetricEntry(path: 'v/c/kwh', label: 'Charged Energy (kWh)', icon: Icons.local_gas_station_outlined),
    OvmsMetricEntry(path: 'v/c/kwh/grid', label: 'Grid Energy (kWh)', icon: Icons.power_outlined),
    OvmsMetricEntry(path: 'v/c/kwh/grid/total', label: 'Grid Energy Total (kWh)', icon: Icons.power_outlined),
    OvmsMetricEntry(path: 'v/c/temp', label: 'Charger Temperature', icon: Icons.thermostat_outlined),
    OvmsMetricEntry(path: 'v/c/type', label: 'Charge Type', icon: Icons.settings_input_component_outlined),
    OvmsMetricEntry(path: 'v/c/climit', label: 'Charge Limit (A)', icon: Icons.speed_outlined),
    OvmsMetricEntry(path: 'v/c/state', label: 'Charge State', icon: Icons.info_outlined),
    OvmsMetricEntry(path: 'v/c/charging', label: 'Charging', icon: Icons.ev_station_outlined),
    OvmsMetricEntry(path: 'v/c/mode', label: 'Charge Mode', icon: Icons.tune_outlined),
    OvmsMetricEntry(path: 'v/c/duration/full', label: 'Time to Full', icon: Icons.timer_outlined),
    OvmsMetricEntry(path: 'v/c/duration/soc', label: 'Time to Target SoC', icon: Icons.timer_outlined),
    OvmsMetricEntry(path: 'v/c/duration/range', label: 'Time to Target Range', icon: Icons.timer_outlined),
    OvmsMetricEntry(path: 'v/c/limit/soc', label: 'Target SoC (%)', icon: Icons.outlined_flag),
    OvmsMetricEntry(path: 'v/c/limit/range', label: 'Target Range', icon: Icons.outlined_flag),
    OvmsMetricEntry(path: 'v/c/pilot', label: 'Pilot Current (A)', icon: Icons.electrical_services_outlined),
    OvmsMetricEntry(path: 'v/c/time', label: 'Charge Duration', icon: Icons.timer_outlined),
    OvmsMetricEntry(path: 'v/c/12v/current', label: '12V Charger Current', icon: Icons.waves_outlined),
    OvmsMetricEntry(path: 'v/c/12v/power', label: '12V Charger Power', icon: Icons.offline_bolt_outlined),
    OvmsMetricEntry(path: 'v/c/12v/voltage', label: '12V Charger Voltage', icon: Icons.electrical_services_outlined),
    OvmsMetricEntry(path: 'v/c/12v/temp', label: '12V Charger Temperature', icon: Icons.thermostat_outlined),
    OvmsMetricEntry(path: 'v/c/timermode', label: 'Charge Timer Mode', icon: Icons.schedule_outlined),
    OvmsMetricEntry(path: 'v/c/timerstart', label: 'Charge Timer Start', icon: Icons.schedule_outlined),
    OvmsMetricEntry(path: 'v/c/substate', label: 'Charge Substate', icon: Icons.info_outlined),
    OvmsMetricEntry(path: 'v/c/timestamp', label: 'Charge Timestamp', icon: Icons.event_outlined),
  ]),
  OvmsMetricCategory(name: 'Generator', icon: Icons.power_outlined, entries: [
    OvmsMetricEntry(path: 'v/g/power', label: 'Generator Power (kW)', icon: Icons.offline_bolt_outlined),
    OvmsMetricEntry(path: 'v/g/current', label: 'Generator Current (A)', icon: Icons.waves_outlined),
    OvmsMetricEntry(path: 'v/g/voltage', label: 'Generator Voltage (V)', icon: Icons.electrical_services_outlined),
    OvmsMetricEntry(path: 'v/g/efficiency', label: 'Generator Efficiency (%)', icon: Icons.insights_outlined),
    OvmsMetricEntry(path: 'v/g/kwh', label: 'Generated Energy (kWh)', icon: Icons.local_gas_station_outlined),
    OvmsMetricEntry(path: 'v/g/temp', label: 'Generator Temperature', icon: Icons.thermostat_outlined),
    OvmsMetricEntry(path: 'v/g/mode', label: 'Generator Mode', icon: Icons.tune_outlined),
    OvmsMetricEntry(path: 'v/g/climit', label: 'Generator Limit (A)', icon: Icons.speed_outlined),
    OvmsMetricEntry(path: 'v/g/state', label: 'Generator State', icon: Icons.info_outlined),
    OvmsMetricEntry(path: 'v/g/type', label: 'Generator Type', icon: Icons.settings_input_component_outlined),
    OvmsMetricEntry(path: 'v/g/kwh/grid', label: 'Grid Export (kWh)', icon: Icons.power_outlined),
    OvmsMetricEntry(path: 'v/g/kwh/grid/total', label: 'Grid Export Total (kWh)', icon: Icons.power_outlined),
    OvmsMetricEntry(path: 'v/g/generating', label: 'Generating', icon: Icons.power_outlined),
    OvmsMetricEntry(path: 'v/g/limit/soc', label: 'Generator SoC Limit (%)', icon: Icons.outlined_flag),
    OvmsMetricEntry(path: 'v/g/limit/range', label: 'Generator Range Limit', icon: Icons.outlined_flag),
    OvmsMetricEntry(path: 'v/g/duration/empty', label: 'Time to Empty', icon: Icons.timer_outlined),
    OvmsMetricEntry(path: 'v/g/duration/range', label: 'Generator Time to Range', icon: Icons.timer_outlined),
    OvmsMetricEntry(path: 'v/g/duration/soc', label: 'Generator Time to SoC', icon: Icons.timer_outlined),
    OvmsMetricEntry(path: 'v/g/pilot', label: 'Generator Pilot (A)', icon: Icons.electrical_services_outlined),
    OvmsMetricEntry(path: 'v/g/substate', label: 'Generator Substate', icon: Icons.info_outlined),
    OvmsMetricEntry(path: 'v/g/timermode', label: 'Generator Timer Mode', icon: Icons.schedule_outlined),
    OvmsMetricEntry(path: 'v/g/timerstart', label: 'Generator Timer Start', icon: Icons.schedule_outlined),
    OvmsMetricEntry(path: 'v/g/time', label: 'Generator Duration', icon: Icons.timer_outlined),
    OvmsMetricEntry(path: 'v/g/timestamp', label: 'Generator Timestamp', icon: Icons.event_outlined),
  ]),
  OvmsMetricCategory(name: 'Motor / Inverter', icon: Icons.electric_car_outlined, entries: [
    OvmsMetricEntry(path: 'v/i/efficiency', label: 'Inverter Efficiency (%)', icon: Icons.insights_outlined),
    OvmsMetricEntry(path: 'v/i/power', label: 'Inverter Power (kW)', icon: Icons.offline_bolt_outlined),
    OvmsMetricEntry(path: 'v/i/temp', label: 'Inverter Temperature', icon: Icons.thermostat_outlined),
    OvmsMetricEntry(path: 'v/m/rpm', label: 'Motor RPM', icon: Icons.sync_outlined),
    OvmsMetricEntry(path: 'v/m/temp', label: 'Motor Temperature', icon: Icons.thermostat_outlined),
  ]),
  OvmsMetricCategory(name: 'Environment', icon: Icons.wb_sunny_outlined, entries: [
    OvmsMetricEntry(path: 'v/e/temp', label: 'Ambient Temperature', icon: Icons.thermostat_outlined),
    OvmsMetricEntry(path: 'v/e/cabintemp', label: 'Cabin Temperature', icon: Icons.thermostat_outlined),
    OvmsMetricEntry(path: 'v/e/cabinsetpoint', label: 'Cabin Setpoint', icon: Icons.thermostat_outlined),
    OvmsMetricEntry(path: 'v/e/cabinfan', label: 'Cabin Fan Speed', icon: Icons.ac_unit_outlined),
    OvmsMetricEntry(path: 'v/e/cabinintake', label: 'Cabin Air Intake', icon: Icons.air_outlined),
    OvmsMetricEntry(path: 'v/e/cabinvent', label: 'Cabin Vents', icon: Icons.air_outlined),
    OvmsMetricEntry(path: 'v/e/hvac', label: 'HVAC Active', icon: Icons.ac_unit_outlined),
    OvmsMetricEntry(path: 'v/e/heating', label: 'Heating Active', icon: Icons.thermostat_outlined),
    OvmsMetricEntry(path: 'v/e/cooling', label: 'Cooling Active', icon: Icons.ac_unit_outlined),
    OvmsMetricEntry(path: 'v/e/gear', label: 'Gear', icon: Icons.settings_outlined),
    OvmsMetricEntry(path: 'v/e/throttle', label: 'Throttle (%)', icon: Icons.speed_outlined),
    OvmsMetricEntry(path: 'v/e/footbrake', label: 'Foot Brake (%)', icon: Icons.speed_outlined),
    OvmsMetricEntry(path: 'v/e/handbrake', label: 'Handbrake', icon: Icons.speed_outlined),
    OvmsMetricEntry(path: 'v/e/regenbrake', label: 'Regen Braking (%)', icon: Icons.replay_circle_filled_outlined),
    OvmsMetricEntry(path: 'v/e/drivemode', label: 'Drive Mode', icon: Icons.tune_outlined),
    OvmsMetricEntry(path: 'v/e/locked', label: 'Locked', icon: Icons.lock_outlined),
    OvmsMetricEntry(path: 'v/e/on', label: 'Vehicle On', icon: Icons.power_settings_new_outlined),
    OvmsMetricEntry(path: 'v/e/awake', label: 'Vehicle Awake', icon: Icons.visibility_outlined),
    OvmsMetricEntry(path: 'v/e/parktime', label: 'Park Time', icon: Icons.local_parking_rounded),
    OvmsMetricEntry(path: 'v/e/drivetime', label: 'Drive Time', icon: Icons.timer_outlined),
    OvmsMetricEntry(path: 'v/e/valet', label: 'Valet Mode', icon: Icons.local_parking_rounded),
    OvmsMetricEntry(path: 'v/e/alarm', label: 'Alarm', icon: Icons.warning_amber_outlined),
    OvmsMetricEntry(path: 'v/e/headlights', label: 'Headlights', icon: Icons.light_mode_outlined),
    OvmsMetricEntry(path: 'v/e/aux12v', label: 'Aux 12V Active', icon: Icons.electrical_services_outlined),
    OvmsMetricEntry(path: 'v/e/charging12v', label: '12V Charging', icon: Icons.electrical_services_outlined),
    OvmsMetricEntry(path: 'v/e/serv/range', label: 'Service Range', icon: Icons.build_outlined),
    OvmsMetricEntry(path: 'v/e/serv/time', label: 'Service Time', icon: Icons.build_outlined),
    OvmsMetricEntry(path: 'v/e/c/login', label: 'Control Login', icon: Icons.key_outlined),
    OvmsMetricEntry(path: 'v/e/c/config', label: 'Control Config Mode', icon: Icons.settings_outlined),
  ]),
  OvmsMetricCategory(name: 'Position', icon: Icons.location_on_outlined, entries: [
    OvmsMetricEntry(path: 'v/p/speed', label: 'Speed', icon: Icons.speed_outlined),
    OvmsMetricEntry(path: 'v/p/odometer', label: 'Odometer', icon: Icons.straighten),
    OvmsMetricEntry(path: 'v/p/latitude', label: 'Latitude', icon: Icons.location_on_outlined),
    OvmsMetricEntry(path: 'v/p/longitude', label: 'Longitude', icon: Icons.location_on_outlined),
    OvmsMetricEntry(path: 'v/p/location', label: 'Location', icon: Icons.place_outlined),
    OvmsMetricEntry(path: 'v/p/trip', label: 'Trip Distance', icon: Icons.social_distance_outlined),
    OvmsMetricEntry(path: 'v/p/altitude', label: 'Altitude (m)', icon: Icons.terrain),
    OvmsMetricEntry(path: 'v/p/gpslock', label: 'GPS Lock', icon: Icons.gps_fixed),
    OvmsMetricEntry(path: 'v/p/gpsstale', label: 'GPS Stale', icon: Icons.gps_off_outlined),
    OvmsMetricEntry(path: 'v/p/gpsmode', label: 'GPS Mode', icon: Icons.gps_fixed),
    OvmsMetricEntry(path: 'v/p/gpstime', label: 'GPS Time', icon: Icons.schedule_outlined),
    OvmsMetricEntry(path: 'v/p/gpssq', label: 'GPS Signal Quality', icon: Icons.signal_cellular_alt),
    OvmsMetricEntry(path: 'v/p/satcount', label: 'Satellite Count', icon: Icons.satellite_alt_outlined),
    OvmsMetricEntry(path: 'v/p/acceleration', label: 'Acceleration', icon: Icons.trending_up_outlined),
    OvmsMetricEntry(path: 'v/p/direction', label: 'Direction (°)', icon: Icons.explore_outlined),
    OvmsMetricEntry(path: 'v/p/gpsspeed', label: 'GPS Speed', icon: Icons.speed_outlined),
    OvmsMetricEntry(path: 'v/p/gpshdop', label: 'GPS HDOP', icon: Icons.gps_not_fixed_outlined),
    OvmsMetricEntry(path: 'v/p/valet/latitude', label: 'Valet Latitude', icon: Icons.local_parking_rounded),
    OvmsMetricEntry(path: 'v/p/valet/longitude', label: 'Valet Longitude', icon: Icons.local_parking_rounded),
    OvmsMetricEntry(path: 'v/p/valet/distance', label: 'Valet Distance', icon: Icons.local_parking_rounded),
  ]),
  OvmsMetricCategory(name: 'Doors', icon: Icons.meeting_room_outlined, entries: [
    OvmsMetricEntry(path: 'v/d/fl', label: 'Front Left Door', icon: Icons.meeting_room_outlined),
    OvmsMetricEntry(path: 'v/d/fr', label: 'Front Right Door', icon: Icons.meeting_room_outlined),
    OvmsMetricEntry(path: 'v/d/rl', label: 'Rear Left Door', icon: Icons.meeting_room_outlined),
    OvmsMetricEntry(path: 'v/d/rr', label: 'Rear Right Door', icon: Icons.meeting_room_outlined),
    OvmsMetricEntry(path: 'v/d/hood', label: 'Hood', icon: Icons.directions_car_outlined),
    OvmsMetricEntry(path: 'v/d/trunk', label: 'Trunk', icon: Icons.directions_car_outlined),
    OvmsMetricEntry(path: 'v/d/cp', label: 'Charge Port', icon: Icons.ev_station_outlined),
  ]),
  OvmsMetricCategory(name: 'Tires', icon: Icons.circle_outlined, entries: [
    OvmsMetricEntry(path: 'v/t/pressure', label: 'Tyre Pressure', icon: Icons.circle_outlined),
    OvmsMetricEntry(path: 'v/t/temp', label: 'Tyre Temperature', icon: Icons.thermostat_outlined),
    OvmsMetricEntry(path: 'v/t/health', label: 'Tyre Health (%)', icon: Icons.local_hospital_outlined),
    OvmsMetricEntry(path: 'v/t/alert', label: 'Tyre Alert', icon: Icons.warning_amber_outlined),
    // Legacy per-wheel metrics, superseded by the v/t vectors above but still
    // published by some vehicles.
    OvmsMetricEntry(path: 'v/tp/fl/p', label: 'Front Left Tyre Pressure (legacy)', icon: Icons.circle_outlined),
    OvmsMetricEntry(path: 'v/tp/fr/p', label: 'Front Right Tyre Pressure (legacy)', icon: Icons.circle_outlined),
    OvmsMetricEntry(path: 'v/tp/rl/p', label: 'Rear Left Tyre Pressure (legacy)', icon: Icons.circle_outlined),
    OvmsMetricEntry(path: 'v/tp/rr/p', label: 'Rear Right Tyre Pressure (legacy)', icon: Icons.circle_outlined),
    OvmsMetricEntry(path: 'v/tp/fl/t', label: 'Front Left Tyre Temp (legacy)', icon: Icons.thermostat_outlined),
    OvmsMetricEntry(path: 'v/tp/fr/t', label: 'Front Right Tyre Temp (legacy)', icon: Icons.thermostat_outlined),
    OvmsMetricEntry(path: 'v/tp/rl/t', label: 'Rear Left Tyre Temp (legacy)', icon: Icons.thermostat_outlined),
    OvmsMetricEntry(path: 'v/tp/rr/t', label: 'Rear Right Tyre Temp (legacy)', icon: Icons.thermostat_outlined),
  ]),
  OvmsMetricCategory(name: 'Vehicle', icon: Icons.directions_car_outlined, entries: [
    OvmsMetricEntry(path: 'v/type', label: 'Vehicle Type', icon: Icons.directions_car_outlined),
    OvmsMetricEntry(path: 'v/vin', label: 'VIN', icon: Icons.badge_outlined),
  ]),
  OvmsMetricCategory(name: 'Module', icon: Icons.memory_outlined, entries: [
    OvmsMetricEntry(path: 'm/version', label: 'Firmware Version', icon: Icons.system_update_outlined),
    OvmsMetricEntry(path: 'm/hardware', label: 'Hardware', icon: Icons.memory_outlined),
    OvmsMetricEntry(path: 'm/serial', label: 'Serial Number', icon: Icons.tag),
    OvmsMetricEntry(path: 'm/tasks', label: 'Task Count', icon: Icons.list_alt_outlined),
    OvmsMetricEntry(path: 'm/freeram', label: 'Free RAM (bytes)', icon: Icons.memory_outlined),
    OvmsMetricEntry(path: 'm/monotonic', label: 'Uptime (s)', icon: Icons.timer_outlined),
    OvmsMetricEntry(path: 'm/time/utc', label: 'Module Time (UTC)', icon: Icons.schedule_outlined),
    OvmsMetricEntry(path: 'm/egpio/input', label: 'EGPIO Inputs', icon: Icons.input_outlined),
    OvmsMetricEntry(path: 'm/egpio/output', label: 'EGPIO Outputs', icon: Icons.output_outlined),
    OvmsMetricEntry(path: 'm/egpio/monitor', label: 'EGPIO Monitored Ports', icon: Icons.visibility_outlined),
    OvmsMetricEntry(path: 'm/obdc2ecu/on', label: 'OBD2ECU Active', icon: Icons.cable_outlined),
  ]),
  OvmsMetricCategory(name: 'Network', icon: Icons.signal_cellular_alt, entries: [
    OvmsMetricEntry(path: 'm/net/type', label: 'Network Type', icon: Icons.lan_outlined),
    OvmsMetricEntry(path: 'm/net/connected', label: 'Network Connected', icon: Icons.link_outlined),
    OvmsMetricEntry(path: 'm/net/sq', label: 'Signal Quality (dBm)', icon: Icons.signal_cellular_alt),
    OvmsMetricEntry(path: 'm/net/good/sq', label: 'Signal Good', icon: Icons.signal_cellular_alt),
    OvmsMetricEntry(path: 'm/net/ip', label: 'IP Address', icon: Icons.lan_outlined),
    OvmsMetricEntry(path: 'm/net/provider', label: 'Network Provider', icon: Icons.cell_tower_outlined),
    OvmsMetricEntry(path: 'm/net/wifi/network', label: 'WiFi Network', icon: Icons.wifi),
    OvmsMetricEntry(path: 'm/net/wifi/sq', label: 'WiFi Signal (dBm)', icon: Icons.wifi),
    OvmsMetricEntry(path: 'm/net/mdm/network', label: 'Cellular Network', icon: Icons.cell_tower_outlined),
    OvmsMetricEntry(path: 'm/net/mdm/sq', label: 'Cellular Signal (dBm)', icon: Icons.signal_cellular_alt),
    OvmsMetricEntry(path: 'm/net/mdm/netreg', label: 'Cellular Registration', icon: Icons.cell_tower_outlined),
    OvmsMetricEntry(path: 'm/net/mdm/mode', label: 'Cellular Mode', icon: Icons.cell_tower_outlined),
    OvmsMetricEntry(path: 'm/net/mdm/model', label: 'Modem Model', icon: Icons.sim_card_outlined),
    OvmsMetricEntry(path: 'm/net/mdm/iccid', label: 'SIM ICCID', icon: Icons.sim_card_outlined),
    OvmsMetricEntry(path: 'm/net/mdm/temp', label: 'Modem Temperature', icon: Icons.thermostat_outlined),
  ]),
  OvmsMetricCategory(name: 'Server', icon: Icons.cloud_outlined, entries: [
    OvmsMetricEntry(path: 's/v3/connected', label: 'Server V3 Connected', icon: Icons.cloud_done_outlined),
    OvmsMetricEntry(path: 's/v3/peers', label: 'Server V3 Peers', icon: Icons.people_outline),
    OvmsMetricEntry(path: 's/v2/connected', label: 'Server V2 Connected', icon: Icons.cloud_done_outlined),
    OvmsMetricEntry(path: 's/v2/peers', label: 'Server V2 Peers', icon: Icons.people_outline),
  ]),
];

OvmsMetricEntry? metricEntryForPath(String path) {
  for (final cat in ovmsMetricCatalog) {
    for (final e in cat.entries) {
      if (e.path == path) return e;
    }
  }
  return null;
}

/// Display title of a vehicle-specific metric (`xrz2/hvbat/temp` → "Hvbat Temp"):
/// the vehicle code is dropped, the rest split into title-cased words.
String vehicleSpecificMetricTitle(String relativeTopicKey) {
  var title = relativeTopicKey;
  if (title.toLowerCase().startsWith('x')) {
    final slash = title.indexOf('/');
    final dot = title.indexOf('.');
    final sep = slash == -1
        ? dot
        : (dot == -1 ? slash : (slash < dot ? slash : dot));
    if (sep > 0) title = title.substring(sep + 1);
  }
  title = title.replaceAll('/', ' ').replaceAll('.', ' ').replaceAll('_', ' ').trim();
  return title.split(' ').map((word) {
    if (word.isEmpty) return '';
    final lower = word.toLowerCase();
    if (lower == 'soc' || lower == 'soh' || lower == 'vin') return word.toUpperCase();
    return word.substring(0, 1).toUpperCase() + word.substring(1).toLowerCase();
  }).join(' ');
}

/// The vehicle-specific metrics among [relativeTopics] (from
/// `getVehicleSpecificMetricsData`) that a dashboard field can hold, sorted by
/// title. Only slash paths qualify: an id without a slash is read as a predefined
/// field and would show nothing.
List<String> vehicleSpecificDashboardPaths(Iterable<String> relativeTopics) {
  final paths = relativeTopics
      .where((t) => t.startsWith('x') && t.contains('/'))
      .toSet()
      .toList();
  paths.sort((a, b) {
    final byTitle = vehicleSpecificMetricTitle(a).compareTo(vehicleSpecificMetricTitle(b));
    return byTitle != 0 ? byTitle : a.compareTo(b);
  });
  return paths;
}

String labelForMetricPath(String path) {
  final entry = metricEntryForPath(path);
  if (entry != null) return entry.label;

  if (path.startsWith('x')) return vehicleSpecificMetricTitle(path);

  final parts = path.split('/').where((s) => s.isNotEmpty).toList();
  if (parts.length <= 1) return path;

  // Skip the leading 'v'; the second segment is the category, the rest the label.
  final relevant = parts.sublist(1);
  final category = switch (relevant.isNotEmpty ? relevant[0] : '') {
    'b' => 'Battery',
    'c' => 'Charge',
    'g' => 'Generator',
    'e' => 'Vehicle',
    'p' => 'Position',
    'i' => 'Inverter',
    'm' => 'Motor',
    'd' => 'Door',
    't' => 'Tire',
    _ => relevant[0],
  };

  if (relevant.length == 1) return category;

  final rest = relevant.sublist(1).map((s) => s[0].toUpperCase() + s.substring(1)).join(' ');
  return '$category $rest';
}

IconData iconForMetricPath(String path) {
  return metricEntryForPath(path)?.icon ?? Icons.analytics_outlined;
}
