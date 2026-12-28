# Screens and their sources

For developers: which file draws which screen. What the screens offer is described under
[All screens](../screens/README.md); the names are the app's English titles.

## Start and setup

| Screen | Source |
| --- | --- |
| Welcome, *I'm new here* | [welcome_screen.dart](../../lib/presentation/screens/welcome_screen.dart) |
| *Getting Started* | [getting_started_screen.dart](../../lib/presentation/screens/getting_started_screen.dart) |
| *Sign in* | [account_login_screen.dart](../../lib/presentation/screens/account_login_screen.dart) |
| *Your Vehicles* | [server_vehicles_screen.dart](../../lib/presentation/screens/server_vehicles_screen.dart) |
| *Set Up a New Module* | [module_setup_wizard_screen.dart](../../lib/presentation/screens/module_setup_wizard_screen.dart) |
| *Server & Connection* | [server_settings_screen.dart](../../lib/presentation/screens/server_settings_screen.dart) |
| *Backup & Restore* | [backup_restore_screen.dart](../../lib/presentation/screens/backup_restore_screen.dart) |
| *What's New* | [whats_new_screen.dart](../../lib/presentation/screens/whats_new_screen.dart) |

## Tabs and daily use

| Screen | Source |
| --- | --- |
| Home shell with the tabs | [home_screen.dart](../../lib/presentation/screens/home_screen.dart) |
| Connection line | [connection_status_widget.dart](../../lib/presentation/widgets/connection_status_widget.dart) |
| *Direct Connection (Module WiFi)* | [direct_connection_sheet.dart](../../lib/presentation/widgets/direct_connection_sheet.dart) |
| *Overview* | [dashboard_screen.dart](../../lib/presentation/screens/dashboard_screen.dart) |
| Status card | [battery_status_card.dart](../../lib/presentation/widgets/dashboard/battery_status_card.dart) |
| Detail card | [dashboard_details_card.dart](../../lib/presentation/widgets/dashboard/dashboard_details_card.dart) |
| Command buttons | [configurable_action_buttons_bar.dart](../../lib/presentation/widgets/configurable_action_buttons_bar.dart) |
| *Vehicle* | [vehicle_info_screen.dart](../../lib/presentation/screens/vehicle_info_screen.dart) |
| Vehicle picture and layout editor | [vehicle_detail_screen.dart](../../lib/presentation/screens/detail_info/vehicle_detail_screen.dart) |
| Tools of the layout editor | [layout_editor](../../lib/presentation/widgets/layout_editor) |
| *Map* | [map_screen.dart](../../lib/presentation/screens/map_screen.dart) |
| *More* | [remote_features_screen.dart](../../lib/presentation/screens/remote_features_screen.dart) |
| Table of the *More* entries | [more_views.dart](../../lib/presentation/screens/more_views.dart) |
| *Vehicle Commands* | [commands_screen.dart](../../lib/presentation/screens/commands_screen.dart) |
| *Command Terminal* | [console_screen.dart](../../lib/presentation/screens/console_screen.dart) |
| *Notifications* | [notifications_screen.dart](../../lib/presentation/screens/notifications_screen.dart) |

## Trips, charging, history

| Screen | Source |
| --- | --- |
| *Vehicle Trips* | [trip_list_screen.dart](../../lib/presentation/screens/trips/trip_list_screen.dart) |
| *Trip Details* | [trip_detail_screen.dart](../../lib/presentation/screens/trips/trip_detail_screen.dart) |
| *Charge Logs* | [charge_log_list_screen.dart](../../lib/presentation/screens/charge_logs/charge_log_list_screen.dart) |
| *Charge Details* | [charge_log_detail_screen.dart](../../lib/presentation/screens/charge_logs/charge_log_detail_screen.dart) |
| *Timeline* | [timeline_screen.dart](../../lib/presentation/screens/timeline/timeline_screen.dart) |
| *History* | [metric_history_screen.dart](../../lib/presentation/screens/history/metric_history_screen.dart) |

## Vehicle details

| Screen | Source |
| --- | --- |
| Common layout | [metric_detail_view.dart](../../lib/presentation/widgets/detail_info/metric_detail_view.dart) |
| *System Information* | [system_info_screen.dart](../../lib/presentation/screens/detail_info/system_info_screen.dart) |
| *HV Battery Details* | [battery_info_screen.dart](../../lib/presentation/screens/detail_info/battery_info_screen.dart) |
| *Advanced Battery Details* | [advanced_battery_metrics_screen.dart](../../lib/presentation/screens/detail_info/advanced_battery_metrics_screen.dart) |
| *12V System Details* | [battery_12v_info_screen.dart](../../lib/presentation/screens/detail_info/battery_12v_info_screen.dart) |
| *Charging Status* | [charging_info_screen.dart](../../lib/presentation/screens/detail_info/charging_info_screen.dart) |
| *Generator Details (V2G/V2H)* | [generator_info_screen.dart](../../lib/presentation/screens/detail_info/generator_info_screen.dart) |
| *Inverter Details* | [inverter_info_screen.dart](../../lib/presentation/screens/detail_info/inverter_info_screen.dart) |
| *Trip Information* | [trip_info_screen.dart](../../lib/presentation/screens/detail_info/trip_info_screen.dart) |
| *Vehicle Status* | [vehicle_status_screen.dart](../../lib/presentation/screens/detail_info/vehicle_status_screen.dart) |
| *Network Information* | [network_info_screen.dart](../../lib/presentation/screens/detail_info/network_info_screen.dart) |
| *Location Details* | [location_info_screen.dart](../../lib/presentation/screens/detail_info/location_info_screen.dart) |
| *Event Log* | [event_log_screen.dart](../../lib/presentation/screens/detail_info/event_log_screen.dart) |
| *Vehicle-Specific Metrics* | [vehicle_specific_metrics_screen.dart](../../lib/presentation/screens/detail_info/vehicle_specific_metrics_screen.dart) |
| *Climate Scheduler* | [climate_scheduler_screen.dart](../../lib/presentation/screens/detail_info/climate_scheduler_screen.dart) |

## Module and server

| Screen | Source |
| --- | --- |
| *Module Configuration* | [module_configuration_screen.dart](../../lib/presentation/screens/module_configuration_screen.dart) |
| Common form of the module pages | [module_settings_form.dart](../../lib/presentation/widgets/module_settings_form.dart) |
| *Autostart*, *Vehicle*, *Notifications & Logging*, *Web Server* (`autostartSections`, `vehicleSections`, `notifySections`, `webServerSections`) | [module_setting_tables.dart](../../lib/presentation/screens/module_config/module_setting_tables.dart) |
| *WiFi* | [wifi_settings_screen.dart](../../lib/presentation/screens/module_config/wifi_settings_screen.dart) |
| *Cellular* | [cellular_settings_screen.dart](../../lib/presentation/screens/module_config/cellular_settings_screen.dart) |
| *Time & Time Zone* | [time_settings_screen.dart](../../lib/presentation/screens/module_config/time_settings_screen.dart) |
| *Server connection*, *V2 server* (`serverV3Sections`, `serverV2Sections`) | [server_v3_settings_screen.dart](../../lib/presentation/screens/module_config/server_v3_settings_screen.dart) |
| *Pushover* | [pushover_settings_screen.dart](../../lib/presentation/screens/module_config/pushover_settings_screen.dart) |
| *System Log* | [logging_settings_screen.dart](../../lib/presentation/screens/module_config/logging_settings_screen.dart) |
| Log file | [log_file_viewer_screen.dart](../../lib/presentation/screens/module_config/log_file_viewer_screen.dart) |
| *Live Log* | [live_log_screen.dart](../../lib/presentation/screens/module_config/live_log_screen.dart) |
| *Locations* | [locations_screen.dart](../../lib/presentation/screens/module_config/locations_screen.dart) |
| *Module Password* | [module_password_screen.dart](../../lib/presentation/screens/module_config/module_password_screen.dart) |
| *Diagnostics* | [module_diagnostics_screen.dart](../../lib/presentation/screens/module_config/module_diagnostics_screen.dart) |
| *Firmware Update* | [firmware_update_screen.dart](../../lib/presentation/screens/firmware_update_screen.dart) |
| *Configuration Parameters* | [ovms_config_screen.dart](../../lib/presentation/screens/detail_info/ovms_config_screen.dart) |
| A single parameter | [ovms_config_detail_screen.dart](../../lib/presentation/screens/detail_info/ovms_config_detail_screen.dart) |
| *Configuration Parameters* over V2 | [v2_config_screen.dart](../../lib/presentation/screens/v2_config_screen.dart) |
| *PyOVMS Configuration* | [pyovms_config_screen.dart](../../lib/presentation/screens/pyovms_config_screen.dart) |
| *Data Logs* | [pyovms_data_logs_screen.dart](../../lib/presentation/screens/pyovms_data_logs_screen.dart) |
| *Crash & Debug Logs* | [pyovms_crash_logs_screen.dart](../../lib/presentation/screens/pyovms_crash_logs_screen.dart) |

## Settings

| Screen | Source |
| --- | --- |
| *Config* | [settings_screen.dart](../../lib/presentation/screens/settings_screen.dart) |
| *Vehicle Management* | [vehicle_management_screen.dart](../../lib/presentation/screens/vehicle_management_screen.dart) |
| *Appearance & Language* | [appearance_settings_screen.dart](../../lib/presentation/screens/appearance_settings_screen.dart) |
| *Custom App Theme Colors* | [custom_app_theme_editor_screen.dart](../../lib/presentation/screens/custom_app_theme_editor_screen.dart) |
| *Map & Sources* | [map_settings_screen.dart](../../lib/presentation/screens/map_settings_screen.dart) |
| *Custom Map Theme Colors* | [custom_map_theme_editor_screen.dart](../../lib/presentation/screens/custom_map_theme_editor_screen.dart) |
| *Dashboard Fields* | [dashboard_fields_settings_screen.dart](../../lib/presentation/screens/dashboard_fields_settings_screen.dart) |
| *Unit Preferences* | [unit_settings_screen.dart](../../lib/presentation/screens/unit_settings_screen.dart) |
| *Vehicle Data & Behavior* | [behavior_settings_screen.dart](../../lib/presentation/screens/behavior_settings_screen.dart) |
| *Notifications* | [notifications_settings_screen.dart](../../lib/presentation/screens/notifications_settings_screen.dart) |
| *Automations & Shortcuts* | [automation_help_screen.dart](../../lib/presentation/screens/automation_help_screen.dart) |
| *Developer Options* | [developer_settings_screen.dart](../../lib/presentation/screens/developer_settings_screen.dart) |
| *MQTT Log* (opened by *Diagnostic Log*) | [mqtt_log_screen.dart](../../lib/presentation/screens/mqtt_log_screen.dart) |
| *Privacy Policy* | [privacy_policy_screen.dart](../../lib/presentation/screens/privacy_policy_screen.dart) |
| *About OVMS Connect* | [about_screen.dart](../../lib/presentation/screens/about_screen.dart) |

## Metrics behind common displays

Metric names use the module's own notation with `/` (see [MQTT protocol](mqtt-protocol.md#topics)).

| Display | Metrics |
| --- | --- |
| Connection line | `m/net/mdm/sq`, `v/p/gpslock`, `v/p/gpssq`, `v/e/aux12v`, `v/b/12v/voltage`, `v/e/charging12v` |
| Line below the vehicle picture | `v/e/parktime`, `v/e/drivetime`, `v/p/odometer`, `v/c/time`, `v/g/time` |
| Detail card | generator with `v/g/generating` (takes precedence), charging with `v/c/charging`, driving with `v/e/on` |
| *VALET MODE* | `v/e/valet` |
| Doors, hood, trunk, charge port | `v/d/fl`, `v/d/fr`, `v/d/rl`, `v/d/rr`, `v/d/hood`, `v/d/trunk`, `v/d/cp` |
| Headlights | `v/e/headlights` |
| Tires | `v/t/pressure`, `v/t/temp`, `v/t/alert`, `v/t/health` |
| Vehicle on the map | `v/p/latitude`, `v/p/longitude`, `v/p/direction` (arrow from 3 km/h) |
| State of charge, health, range | `v/b/soc`, `v/b/soh`, `v/b/range/est`, `v/b/range/ideal`, `v/b/range/full`, `v/b/range/speed` |
| Battery | `v/b/voltage`, `v/b/current`, `v/b/power`, `v/b/temp`, `v/b/health`, `v/b/cac`, `v/b/capacity` |
| Battery cells | `v/b/c/voltage`, `v/b/c/temp`, `v/b/c/voltage/dev/max`, `v/b/c/temp/dev/max`, `v/b/p/level/*`, `v/b/p/voltage/*`, `v/b/p/temp/*` |
| 12 V system | `v/b/12v/voltage`, `v/e/charging12v`, `v/c/12v/*` |
| Charging, generator | `v/c/*`, `v/g/*` (the generator entry needs `v/g/mode`) |
| Inverter and motor | `v/i/efficiency`, `v/i/power`, `v/i/temp`, `v/m/temp`, `v/m/rpm` |
| Trip | `v/p/trip`, `v/b/energy/used`, `v/b/energy/recd`, `v/b/consumption` |
| Status, climate, service | `v/e/*`, `v/vin`, `v/type`, `v/e/hvac`, `v/e/cabin*`, `v/e/serv/range`, `v/e/serv/time` |
| Module and network | `m/version`, `m/hardware`, `m/monotonic`, `m/time/utc`, `m/net/*` |
| Vehicle-specific | start with `x` and the vehicle code, for example `xrz2/…` |
