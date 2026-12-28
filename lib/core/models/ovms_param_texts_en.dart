// English descriptions for the OVMS config parameter catalog.
// Reference language: missing entries in the other locales fall back to these.
// Ids: "<param>" for a namespace, "<param>/<key>" for a single instance.

const Map<String, String> ovmsParamTextsEn = {
  'auto': 'Auto-initialisation. Controls which components start at boot.',
  'auto/init':
      'Auto-init level: full, minimal (basic networking only) or disabled (USB access only).',
  'auto/vehicle.type':
      'Vehicle type code of the driver loaded at boot (e.g. VWUP, RT, NEVO, MGEV).',
  'auto/wifi.mode': 'WiFi mode at boot: access point, client, both or off.',
  'auto/wifi.ssid.ap': 'SSID of the access point to create. Defaults to OVMS.',
  'auto/wifi.ssid.client':
      'SSID to connect to in client mode. Empty = scan for any known network.',
  'auto/modem': 'Start the cellular modem at boot.',
  'auto/server.v2': 'Connect to the V2 server at boot.',
  'auto/server.v3': 'Connect to the V3 MQTT server at boot.',
  'auto/ota': 'Enable automatic firmware update checks.',
  'auto/scripting': 'Start the JavaScript (Duktape) engine at boot.',
  'auto/dbc': 'Load DBC (CAN database) support at boot.',
  'auto/egpio': 'Start extended GPIO (MAX7317) support at boot.',
  'auto/ext12v': 'Switch on the external 12V supply at boot.',
  'auto/swcan': 'Start the single-wire CAN (SWCAN) adapter at boot.',
  'auto/obd2ecu':
      'Start OBD2 ECU emulation on this bus (can1 to can4). Empty = off.',

  'vehicle': 'Vehicle identity, units, monitoring and alarm settings.',
  'vehicle/id':
      'Vehicle ID used in MQTT topics and server registration. ASCII letters, digits and dash.',
  'vehicle/name': 'Display name of the car. Optional.',
  'vehicle/timezone':
      'Timezone in POSIX TZ format, e.g. CET-1CEST,M3.5.0,M10.5.0/3.',
  'vehicle/timezone_region':
      'Timezone region name selected in the web UI, e.g. Europe/Berlin.',
  'vehicle/units.distance': 'Distance unit: km or miles.',
  'vehicle/units.distanceshort': 'Short distance unit: meters or feet.',
  'vehicle/units.speed': 'Speed unit: kmph, miph, mps or ftps.',
  'vehicle/units.accel': 'Acceleration unit: kmphps or miphps.',
  'vehicle/units.accelshort': 'Short acceleration unit: mpss or ftpss.',
  'vehicle/units.power': 'Power unit: kw or watts.',
  'vehicle/units.energy': 'Energy unit: kwh, watthours or megajoules.',
  'vehicle/units.consumption':
      'Consumption unit: whpkm, whpmi, kwhp100km, kmpkwh or mipkwh.',
  'vehicle/units.temp': 'Temperature unit: celcius or fahrenheit.',
  'vehicle/units.pressure': 'Pressure unit: kpa, pa, psi or bar.',
  'vehicle/units.signal': 'Signal strength unit: dbm or sq.',
  'vehicle/units.ratio': 'Ratio unit: percent or permille.',
  'vehicle/units.charge': 'Charge unit: amphours or kilocoulombs.',
  'vehicle/canwrite':
      'Allow CAN write access. All remote control functions depend on this. Same as app feature 15.',
  'vehicle/carbits':
      'Bit mask of vehicle specific option flags. Same as app feature 14.',
  'vehicle/can.autooff':
      'Switch the CAN transceivers off automatically while the car sleeps.',
  'vehicle/stream':
      'Send a location update every n seconds while driving (V2 server). 0 = use the server update interval.',
  'vehicle/minsoc':
      'Warn when the state of charge drops below this level in percent. 0 = off.',
  'vehicle/climate.precondition':
      'Allow climate preconditioning to be started remotely.',
  'vehicle/dbc.can1': 'DBC file loaded for CAN bus 1.',
  'vehicle/dbc.can2': 'DBC file loaded for CAN bus 2.',
  'vehicle/dbc.can3': 'DBC file loaded for CAN bus 3.',
  'vehicle/12v.ref':
      'Reference voltage of a healthy 12V battery, used as the alert baseline.',
  'vehicle/12v.alert':
      'Voltage drop below the reference that raises a 12V battery alert.',
  'vehicle/12v.shutdown':
      'Shut the module down when the 12V voltage stays below this level. 0 = off.',
  'vehicle/12v.shutdown_delay':
      'Minutes the voltage must stay low before the shutdown is executed.',
  'vehicle/12v.wakeup':
      'Wake the module up again when the 12V voltage rises above this level. 0 = off.',
  'vehicle/12v.wakeup_interval':
      'Minutes between 12V checks while the module is shut down.',
  'vehicle/accel.smoothing':
      'Smoothing factor for the acceleration metrics. Higher = smoother.',
  'vehicle/batpwr.smoothing':
      'Smoothing factor for the battery power metric. Higher = smoother.',
  'vehicle/bms.alerts.enabled':
      'Send notifications on BMS cell deviation warnings and alerts.',
  'vehicle/bms.dev.voltage.warn':
      'Cell voltage deviation in millivolts that raises a warning.',
  'vehicle/bms.dev.voltage.alert':
      'Cell voltage deviation in millivolts that raises an alert.',
  'vehicle/bms.dev.voltage.maxgrad':
      'Maximum plausible cell voltage change in millivolts. Larger jumps are ignored.',
  'vehicle/bms.dev.voltage.maxsddev':
      'Maximum accepted standard deviation of the cell voltages in millivolts.',
  'vehicle/bms.dev.temp.warn':
      'Cell temperature deviation in degrees that raises a warning.',
  'vehicle/bms.dev.temp.alert':
      'Cell temperature deviation in degrees that raises an alert.',
  'vehicle/bms.log.voltage.interval':
      'Interval in seconds for logging cell voltages. 0 = off.',
  'vehicle/bms.log.temp.interval':
      'Interval in seconds for logging cell temperatures. 0 = off.',
  'vehicle/brakelight.enable':
      'Drive an additional brake light via an EGPIO port when regenerating.',
  'vehicle/brakelight.port': 'EGPIO port the brake light is wired to.',
  'vehicle/brakelight.on':
      'Deceleration in metres per second squared that switches the brake light on.',
  'vehicle/brakelight.off':
      'Deceleration in metres per second squared that switches the brake light off.',
  'vehicle/brakelight.basepwr':
      'Base recuperation power in kW subtracted before evaluating the thresholds.',
  'vehicle/brakelight.ignftbrk':
      'Ignore the foot brake signal and use deceleration only.',
  'vehicle/gps.sq.good': 'GPS signal quality in percent considered good.',
  'vehicle/gps.sq.bad': 'GPS signal quality in percent considered bad.',
  'vehicle/flatbed.alarmdistance':
      'Distance in metres the parked car may move before a flatbed or tow alarm is raised.',
  'vehicle/flatbed.alarminterval':
      'Minutes between repeated flatbed alarm notifications.',
  'vehicle/flatbed.simcombugdistance':
      'Position jumps larger than this distance in metres are discarded as modem GPS glitches.',
  'vehicle/valet.alarmdistance':
      'Distance in metres the car may travel in valet mode before an alarm. 0 = off.',
  'vehicle/valet.alarminterval':
      'Minutes between repeated valet alarm notifications.',
  'vehicle/tpms.alerts.enabled':
      'Send notifications on tyre pressure and temperature alerts.',
  'vehicle/tpms.fl': 'Sensor position assigned to the front left wheel.',
  'vehicle/tpms.fr': 'Sensor position assigned to the front right wheel.',
  'vehicle/tpms.rl': 'Sensor position assigned to the rear left wheel.',
  'vehicle/tpms.rr': 'Sensor position assigned to the rear right wheel.',

  'server.v3': 'MQTT (V3) server connection. The modern app and cloud link.',
  'server.v3/server': 'MQTT broker hostname or IP address.',
  'server.v3/user': 'MQTT broker username.',
  'server.v3/port': 'MQTT broker port. Empty = 1883, or 8883 with TLS.',
  'server.v3/tls': 'Encrypt the MQTT connection with TLS.',
  'server.v3/clientid':
      'MQTT client id. Derived from the vehicle ID when left empty.',
  'server.v3/topic.prefix':
      'Override the topic prefix. Defaults to ovms/user/vehicleid.',
  'server.v3/updatetime.connected@original':
      "Seconds between metric updates while a client is subscribed. Default 10.",
  'server.v3/updatetime.connected@fork':
      "Seconds between metric updates while a client is subscribed. Default 3.",
  'server.v3/updatetime.idle':
      'Seconds between metric updates while the car is idle.',
  'server.v3/updatetime.on':
      'Seconds between metric updates while the car is switched on.',
  'server.v3/updatetime.charging':
      'Seconds between metric updates while charging.',
  'server.v3/updatetime.awake':
      'Seconds between metric updates while the car is awake but off.',
  'server.v3/updatetime.sendall':
      "Seconds between full metric refreshes. The module's web UI accepts 60 or more.",
  'server.v3/updatetime.keepalive@original':
      "MQTT keepalive interval in seconds. Must be below the broker timeout. Default 1740.",
  'server.v3/updatetime.keepalive@fork':
      "MQTT keepalive interval in seconds. Must be below the broker timeout. Default 120, kept between 60 and 65535.",
  'server.v3/updatetime.probe@original':
      "Seconds without data from the broker before a ping checks the link; if unanswered, the connection is rebuilt. Only while liveness.enabled is on. Default 60, at least 10.",
  'server.v3/updatetime.probe@fork':
      "Seconds without data from the broker before a ping checks the link; if unanswered, the connection is rebuilt. Always active. 0 = follow the keepalive, otherwise at least 30.",
  'server.v3/conn.jitter.max':
      "Up to this many random extra seconds before connecting, so many modules do not reconnect at once. Default 5, 0 = none.",
  'server.v3/conn.stable_wait':
      "Seconds the network must be up before the first connect. Default 10, at least 3.",
  'server.v3/liveness.enabled':
      "Ping the broker after updatetime.probe seconds of silence and rebuild the connection if unanswered. Default no.",
  'server.v3/updatetime.immediately':
      'Publish the metrics listed under metrics.include.immediately without waiting for the interval.',
  'server.v3/updatetime.priority':
      'Publish the metrics listed under metrics.priority on a shortened interval.',
  'server.v3/metrics.include':
      'Only publish these metrics. One name or prefix per line. Empty = publish all.',
  'server.v3/metrics.exclude':
      'Never publish these metrics. One name or prefix per line.',
  'server.v3/metrics.include.immediately':
      'Metrics that are published as soon as they change.',
  'server.v3/metrics.exclude.immediately':
      'Metrics excluded from immediate publishing.',
  'server.v3/metrics.priority':
      'Metrics published on the shortened priority interval.',
  'server.v3/queue.modified':
      'Maximum number of changed metrics published per second.',
  'server.v3/queue.sendall':
      'Maximum number of metrics published per second during a full refresh.',
  'server.v3/retain.depth.limit':
      'Limit the retain depth to keep the broker from storing deep metric trees.',
  'server.v3/events.legacy_topic':
      'Also publish events on the legacy event topic for older clients.',
  'server.v3/conn.retry.min':
      'Seconds before the first reconnect after the connection closed. Doubles with every failure.',
  'server.v3/conn.retry.max':
      'Upper limit in seconds for the growing reconnect delay.',

  'server.v2': 'Legacy V2 server connection (classic OVMS protocol).',
  'server.v2/server': 'V2 server hostname or IP address.',
  'server.v2/port': 'V2 server port. Default 6867.',
  'server.v2/tls': 'Encrypt the V2 connection with TLS.',
  'server.v2/paranoid':
      'Paranoid mode: encrypt the payload end to end so the server cannot read it.',
  'server.v2/password': 'Password for V2 server authentication.',
  'server.v2/updatetime.connected':
      'Seconds between updates while an app is connected.',
  'server.v2/updatetime.idle': 'Seconds between updates while the car is idle.',
  'server.v2/timeout.rx':
      'Seconds without received data before the connection is re-established.',
  'server.v2/workaround.ios_tpms_display':
      "For a tyre without a temperature above 1 °C, send 1 °C, so that the old iOS app shows its pressure at all.",
  'server.v2/workaround.legacy_field_enc':
      "Replace every comma in command replies and notifications with a semicolon, for old V2 apps that cut them off at the first comma.",
  'server.v2/liveness.enabled':
      "Ping the server after the probe interval without inbound traffic and reconnect after another 30 s of silence.",
  'server.v2/updatetime.probe':
      "Seconds without inbound traffic before the liveness check pings the server. At least 10.",

  'modem': 'Cellular modem, SIM, mobile data and modem GPS settings.',
  'modem/apn': 'Mobile data APN of your provider. Often internet.',
  'modem/apn.user': 'APN username, if your provider requires one.',
  'modem/apn.password': 'APN password, if your provider requires one.',
  'modem/pincode': 'SIM card PIN. Leave empty if the SIM has no PIN.',
  'modem/wrongpincode':
      'Status flag: set by the firmware after a rejected PIN to avoid blocking the SIM.',
  'modem/driver':
      'Modem driver: auto detects the fitted modem; SIM5360, SIM7000, SIM7600 or A7670 forces one. Read when the modem powers on.',
  'modem/net.type':
      'Radio access technology: auto, 2G, 3G or 4G, as far as the modem supports them (SIM5360: no 4G, SIM7000: no 3G). The A7670 has no 3G radio.',
  'modem/baud':
      "UART baud rate between module and modem: 115200, 230400, 460800 or 921600. Set at every modem start; a rate the link cannot carry falls back to 115200 until the setting changes.",
  'modem/pdp.type': 'PDP context type: IP, IPV6 or IPV4V6.',
  'modem/enable.net': 'Enable mobile data (IP networking) via the modem.',
  'modem/enable.sms':
      "Enable SMS reception and SMS commands. Off when unset, although the module's web page shows it as on.",
  'modem/enable.gps': 'Use the GPS receiver of the modem module.',
  'modem/enable.gpstime':
      "Set the system clock from the GPS time signal. Applies when GPS next starts.",
  'modem/enable.gsmtime':
      "Set the system clock from the cellular network time (NITZ) when neither NTP nor GPS time is available.",
  'modem/enable.autotz':
      "Set the timezone from the cellular network (NITZ), in memory only: the stored timezone is not changed.",
  'modem/gps.parkpause':
      'Minutes after parking before GPS is switched off. 0 = never switch off.',
  'modem/gps.parkreactivate':
      'Minutes between GPS re-activations while parked. 0 = no re-activation.',
  'modem/gps.parkreactlock':
      'Minutes GPS stays on per re-activation to obtain a fix.',
  'modem/gps.parkreactawake':
      'Switch GPS on when the car wakes up during the parking pause. Faster first fix, more power.',
  'modem/gps.parkholiday':
      'Days parked after which the GPS reactivation interval is multiplied by gps.parkholiday.multi. 0 = off.',
  'modem/gps.parkholiday.multi':
      'Factor applied to the GPS reactivation interval when parked for a long time. 0 = off.',

  'network': 'Network stack, firewall, DNS and signal quality thresholds.',
  'network/dns':
      'Fixed DNS servers, space separated, e.g. 8.8.8.8 8.8.4.4. Empty = use DHCP.',
  'network/mac': 'Override the WiFi MAC address. For experts only.',
  'network/reboot.no.ip':
      'Reboot when no IP address is obtained within five minutes despite a good signal.',
  'network/modem.prefer.on':
      "Use the modem rather than WiFi while the vehicle is switched on.",
  'network/conncheck.v2v3':
      "Count a link as online only with the V2/V3 server connected. Empty = on while a V2 or V3 server is enabled.",
  'network/ipv6.prefer': 'Prefer IPv6 over IPv4 for outgoing connections.',
  'network/ipv6.fallback':
      "After an IPv6 connection to a server fails, use IPv4 for that server for this many seconds before trying IPv6 again. 0 = no fallback, keep using IPv6.",
  'network/ipv6.mtu': 'MTU used on IPv6 cellular links.',
  'network/ppp.fsm.timeout':
      'Seconds before an unanswered PPP configure request is repeated, 1 to 6.',
  'network/ppp.lcp.echo':
      'Seconds between PPP LCP echo requests that check the cellular link. 0 = off.',
  'network/ppp.lcp.fails':
      'Unanswered LCP echo requests before the cellular link is considered dead.',
  'network/fw.modem':
      'Drop inbound packets on the cellular link that do not belong to a connection started by the module. Strongly recommended on IPv6.',
  'network/fw.ping': 'Answer inbound ICMP echo requests (ping).',
  'network/fw.ports':
      'Inbound TCP ports to accept, space separated, e.g. 22 80. Empty = none.',
  'network/fw.log': 'Log packets dropped by the firewall.',
  'network/wifi.sq.good': 'WiFi signal strength in dBm considered usable.',
  'network/wifi.sq.bad': 'WiFi signal strength in dBm considered unusable.',
  'network/wifi.bad.reconnect':
      'Look for a better access point immediately when the signal gets bad.',
  'network/wifi.ap.bw': 'Channel bandwidth of the access point in MHz.',
  'network/wifi.ap2client.enable':
      'Switch from access point plus client to client only when no station connects.',
  'network/wifi.ap2client.timeout':
      'Minutes without a connected station before the access point is switched off.',
  'network/wifi.ap2client.notify':
      'Send a notification when the access point is switched off.',
  'network/wifi.scan.tmin': 'Minimum scan time per WiFi channel in ms.',
  'network/wifi.scan.tmax': 'Maximum scan time per WiFi channel in ms.',
  'network/modem.sq.good': 'Cellular signal strength in dBm considered usable.',
  'network/modem.sq.bad':
      'Cellular signal strength in dBm considered unusable.',

  'ota': 'Over-the-air firmware updates.',
  'ota/server@original':
      "Update server URL. Empty = api.openvehicles.com/firmware/ota.",
  'ota/server@fork': "Update server URL. Empty = firmware.turboserv.0-c.de.",
  'ota/tag@original':
      "Version tag of the update channel: main (stable), edge (development) or eap (early access). Empty = the tag the firmware was built with.",
  'ota/tag@fork':
      "Version tag of the update channel: main (stable) or edge (development). Empty = the tag the firmware was built with.",
  'ota/auto.hour': 'Hour of the day (0 to 23) for the automatic update check.',
  'ota/auto.allow.modem':
      'Allow firmware downloads over cellular data. May be expensive.',
  'ota/http.mru': 'Status: last firmware URL used for a manual update.',
  'ota/vfs.mru': 'Status: last firmware file used for a manual update.',
  'ota/parttype.notified':
      'Status: whether the partition layout warning has been sent.',
  'ota/parttype.notifyversion':
      'Status: firmware version the partition layout warning refers to.',
  'ota/fallback.enable':
      "Firmware trial after an update: if the new firmware crashes repeatedly before it has run long enough, the module boots the previous firmware again and sends an ota.fallback alert.",
  'ota/fallback.crashes':
      "Crashes (panic or watchdog resets) during the trial after which the previous firmware is booted. 0 = never fall back.",
  'ota/fallback.validate':
      "Seconds of uninterrupted uptime after which a new firmware counts as good and the trial ends.",
  'ota/auto.rejected':
      "Status: an auto-update image (version|size) that was refused or crashed and is not downloaded again. Remove it to allow that image again.",

  'power': 'Power management to reduce 12V drain while parked.',
  'power/enabled':
      'Enable power management: switch modem and WiFi off after a period without charging.',
  'power/modemoff_delay':
      'Hours without charging before the modem is switched off. 0 = never.',
  'power/wifioff_delay':
      'Hours without charging before WiFi is switched off. 0 = never.',
  'power/12v_shutdown_delay':
      'Minutes after a 12V battery alert before the module shuts down. 0 = never.',
  'power/modemoff_wifi_delay':
      "Minutes on WiFi without 12 V charging before the modem is switched off. 0 = never.",
  'power/modem_wifi_fallback':
      "Switch the modem back on when the WiFi connection is lost.",
  'power/wifioff_if_disconnected':
      "Switch WiFi off by the delay only while it has no connection.",
  'power/powersaving.enabled':
      "Periodic power saving after days without the vehicle switched on.",
  'power/powersaving.days':
      "Days without the vehicle switched on before periodic power saving starts.",
  'power/powersaving.target':
      "What periodic power saving switches off: modem, wifi, both or deepsleep.",
  'power/powersaving.interval':
      "Hours between the wake phases of periodic power saving.",
  'power/powersaving.duration':
      "Minutes of each wake phase of periodic power saving.",
  'power/powersaving.deepsleep_days':
      "Days of deep sleep before power saving continues with modem and WiFi. 0 = no limit.",

  'notify':
      'Notification routing and trip logging. Other instance keys are notification subtypes (e.g. charge.stopped) holding a channel filter: ovmsv2,ovmsv3 = only these, *,-pushover = all but these, - = none.',
  'notify/log.trip.storetime':
      'Days to keep trip log records on the server. 0 = do not log.',
  'notify/log.trip.minlength':
      'Minimum trip length in km before a trip log record is sent.',
  'notify/log.grid.storetime':
      'Days to keep charge and grid log records on the server. 0 = do not log.',
  'notify/report.trip.enable':
      'Send a textual trip summary notification after each trip.',
  'notify/report.trip.minlength':
      'Minimum trip length in km before a trip summary is sent.',

  'http.server': 'Built-in web server.',
  'http.server/enable.files':
      'Serve files from the SD card and internal storage.',
  'http.server/enable.dirlist': 'Allow directory listings in the file browser.',
  'http.server/docroot': 'Document root of the file browser.',
  'http.server/auth.domain': 'HTTP authentication realm.',
  'http.server/auth.file': 'Name of the per-directory htpasswd file.',
  'http.server/auth.global':
      'Protect all file access with the module password. Disabling allows public access to directories without an auth file.',
  'http.server/ws.txqueuesize':
      'WebSocket transmit queue size in frames. Raise it if updates are dropped.',
  'http.server/ws.auth':
      "Require a login (session cookie or ?apikey=<module password>) for the WebSocket /msg. Turn off only for kiosk displays; without a module password nothing is checked.",

  'http.plugin':
      'Web server plugins. Instance keys are plugin names, values their mount points.',

  'password': 'Password store. Values are write-only and cannot be read back.',
  'password/module':
      'Module password for the web UI, SSH and telnet. Also used as the API password.',
  'password/server.v2': 'Password for V2 server authentication.',
  'password/server.v3': 'Password for the MQTT broker.',
  'password/pin': 'Vehicle PIN required by some remote control commands.',
  'password/changed':
      'Status flag: whether the module password has been changed from the default.',

  'wifi.ssid':
      'WiFi client passwords (write-only). Instance keys are the SSIDs.',
  'wifi.ap':
      'WiFi access point passwords (write-only). Instance keys are the SSIDs.',

  'module': 'Module level settings and setup state.',
  'module/init':
      'Setup wizard state. Written by the wizard, do not edit by hand.',
  'module/cfgversion':
      'Configuration schema version used for automatic migrations. Do not edit.',
  'module/debug.tasks': 'Collect per-task CPU and stack statistics.',
  'module/debug.heap.alert': 'Send a notification when free heap runs low.',
  'module/duktape.heapsize':
      "Memory in KB reserved for the JavaScript engine. Takes effect after a restart.",

  'system.adc': 'Analog-digital converter calibration.',
  'system.adc/factor12v':
      'Calibration factor for the 12V measurement. Raise it if the reading is too low.',

  'log':
      'Logging. Add level.<component> instances to override the level per component.',
  'log/level': 'Default log level for all components.',
  'log/file.enable': 'Write the log to a file on the SD card.',
  'log/file.path': 'Path of the log file, e.g. /sd/ovms.log.',
  'log/file.maxsize':
      'Size in kB after which the log file is rotated. 0 = no rotation.',
  'log/file.keepdays': 'Days of rotated log files to keep. 0 = keep all.',
  'log/file.syncperiod':
      'Number of log lines between flushes to the SD card. 0 = flush every line.',
  'log/poller.timers': 'Log the CAN poller timer activity. Very verbose.',

  'sdcard': 'SD card slot.',
  'sdcard/automount': 'Mount the SD card automatically when inserted.',
  'sdcard/maxfreq.khz':
      'Maximum SD bus frequency in kHz. Lower it if the card is unreliable.',

  'pushover':
      'Pushover push notifications. Add np.<type> and ep.<event> instances to map priorities.',
  'pushover/enable': 'Enable Pushover notifications.',
  'pushover/user_key': 'Your Pushover user key, about 30 characters.',
  'pushover/token':
      'Application token of your Pushover app, about 30 characters.',
  'pushover/retry':
      'Seconds between repeated notifications for unacknowledged emergency messages.',
  'pushover/expire':
      'Seconds after which an unacknowledged emergency message expires.',
  'pushover/sound.normal': 'Sound used for normal priority messages.',
  'pushover/sound.high': 'Sound used for high priority messages.',
  'pushover/sound.emergency': 'Sound used for emergency priority messages.',
  'pushover/np.alert':
      'Pushover priority for alert notifications, -2 (lowest) to 2 (emergency). Empty = not sent.',
  'pushover/np.info':
      'Pushover priority for info notifications, -2 (lowest) to 2 (emergency). Empty = not sent.',
  'pushover/np.error':
      'Pushover priority for error notifications, -2 (lowest) to 2 (emergency). Empty = not sent.',

  'ssh.server': 'SSH server host key store.',
  'ssh.server/key':
      'Generated SSH host private key. Managed by the firmware, do not edit.',
  'ssh.info': 'SSH server information.',
  'ssh.info/fingerprint':
      'Fingerprint of the SSH host key. Compare it on first login.',
  'ssh.keys':
      'Authorised SSH public keys. Instance keys are user names, values the public keys.',

  'egpio': 'Extended GPIO (MAX7317 expander).',
  'egpio/monitor.ports':
      'EGPIO input ports to monitor, space separated. Changes raise events.',
  'egpio/monitor.interval': 'Polling interval for the monitored ports in ms.',

  'dbc': 'CAN database (DBC) support.',
  'dbc/autodirs': 'Directories scanned for DBC files at boot, space separated.',

  'obd2ecu': 'OBD2 ECU emulation: present metrics to an external OBD2 reader.',
  'obd2ecu/autocreate':
      'Create PID mappings automatically for the metrics of the active vehicle.',
  'obd2ecu/private':
      'Suppress VIN and other identifying data in the emulated responses.',
  'obd2ecu.map':
      'OBD2 PID to metric mapping. Instance keys are PIDs, values metric names.',

  'plugin': 'Plugin store.',
  'plugin/repo.refresh':
      'Seconds between plugin repository refreshes. 0 = manual only.',
  'plugin.repos':
      'Plugin repositories. Instance keys are repository names, values their URLs.',
  'plugin.enabled':
      'Explicitly enabled plugins. Instance keys are plugin names.',
  'plugin.disabled':
      'Explicitly disabled plugins. Instance keys are plugin names.',

  'can': 'CAN framework: settings of the CAN logger.',
  'can/log.events_filters':
      'Events recorded in CAN logs, comma separated, wildcards allowed.',
  'can/log.metrics_filters':
      'Metrics recorded in CAN logs, comma separated, wildcards allowed.',
  'can/log.queuesize':
      "Size of the CAN log queue in entries (frames and logged events). Applies to loggers started afterwards.",
  'can/log.monitor.maxrate':
      "Maximum CAN frame lines per second the monitor logger shows; frames beyond are counted and summarized. 0 = unlimited.",
  'tpms':
      'TPMS tyre sets (e.g. summer, winter): the sensor IDs of each set as stored by the tpms commands. Instance key = set name.',
  'locations':
      'Geo locations: latitude,longitude,radius in m, followed by the actions on entering and leaving. Instance key = location name.',
  'usr': 'Free namespace for plugins and scripts. Use a unique key prefix.',

  'xcb': 'Chevrolet Bolt EV / Opel Ampera-e.',
  'xcb/use_swcan_adapter':
      'An external MCP2515 plus TH8056 module is installed and used as CAN4.',
  'xcb/extended_wakeup': 'Use the extended wake-up sequence for the car.',
  'xcb/notify_va_metrics':
      'Send the vehicle specific metrics as notifications.',
  'xcb/preheat.max_time':
      'Maximum preheating or precooling time in minutes. Only applies with BCM override.',
  'xcb/preheat.override_bcm':
      'Override the body control module to extend preheating.',
  'xcb/range.km':
      'Range in km at full charge used for the ideal range. 0 = auto.',

  'xva': 'Chevrolet Volt / Opel Ampera.',
  'xva/use_swcan_adapter':
      'An external MCP2515 plus TH8056 module is installed and used as CAN4.',
  'xva/extended_wakeup': 'Use the extended wake-up sequence for the car.',
  'xva/notify_va_metrics':
      'Send the vehicle specific metrics as notifications.',
  'xva/preheat.max_time':
      'Maximum preheating or precooling time in minutes. Only applies with BCM override.',
  'xva/preheat.override_bcm':
      'Override the body control module to extend preheating.',
  'xva/range.km':
      'Range in km at full charge used for the ideal range. 0 = auto.',
  'xva/battery.capacity':
      'Usable battery capacity in kWh. 0 = derive it from the capacity the car reports.',
  'xva/soc.source':
      'Scale feeding the state of charge: displayed (dashboard) or raw (true pack level).',
  'xva/control.enabled':
      'Enable the engine start/stop, trunk and window controls.',
  'xva/chargelimit.enabled': 'Pause charging once the charge limit is reached.',
  'xva/chargelimit.soc':
      'Charge limit in percent. Charging resumes when the level falls more than 2 percent below it.',
  'xva/chargelimit.source':
      'Scale the charge limit is measured against: raw (true pack level) or displayed (dashboard).',
  'xva/chargelimit.location':
      'Only apply the charge limit inside this location. Empty = everywhere.',
  'xva/chargelimit.maxdefer':
      'Attempts per plug-in session before the charge limit gives up and raises an alert.',
  'xva/chargelimit.notify': 'Notify when the charge limit pauses charging.',
  'xva/chargelimit.debug':
      'Log every charge control frame sent. For debugging only.',
  'xva/chargelimit.unclear':
      'Status: the car still has to be switched back to immediate charging, set by the module.',
  'xva/modelyear':
      'Status: model year decoded from the VIN, set by the module.',

  'xhi': 'Hyundai Ioniq (vFL, via OBD2).',
  'xhi/range.ideal': 'Ideal maximum range in km of a new battery.',
  'xhi/range.user': 'Your own reference range in km at full charge.',
  'xhi/range.smoothing':
      'Smoothing factor for the range estimate. Higher = smoother.',
  'xhi/ctp.soclimit':
      'Target state of charge in percent used for the time-to-full estimate.',
  'xhi/ctp.maxpower':
      'Charge power limit in kW used for the time-to-full estimate. 0 = no limit.',
  'xhi/notify.charge.delay.ccs':
      'Seconds after a DC (CCS) charge starts before notifying.',
  'xhi/notify.charge.delay.type2':
      'Seconds after an AC (Type 2) charge starts before notifying.',
  'xhi/tpms.pressure.warn':
      'Tyre pressure in kPa at or below which a warning is raised.',
  'xhi/tpms.pressure.alert':
      'Tyre pressure in kPa at or below which an alert is raised.',
  'xhi/tpms.temp.warn':
      'Tyre temperature in degrees C at or above which a warning is raised.',
  'xhi/tpms.temp.alert':
      'Tyre temperature in degrees C at or above which an alert is raised.',

  'xiq': 'Hyundai Ioniq 5 and Kia EV6.',
  'xiq/canwrite': 'Allow CAN writes. All control functions depend on this.',
  'xiq/leftDrive': 'Left hand drive car. Disable for right hand drive.',
  'xiq/cap_act_kwh':
      "Override the usable battery capacity when new, in whole kWh (a value above 10000 is taken as Wh). Empty or 0 = from the cell layout.",
  'xiq/maxrange':
      'Range in km you normally reach at 100 percent SoC and 20 degrees C.',
  'xiq/suffrange': 'Notify or stop charging at this range in km. 0 = off.',
  'xiq/suffsoc':
      'Notify or stop charging at this state of charge in percent. 0 = off.',
  'xiq/notify.charge.delay.ccs':
      'Seconds after a DC (CCS) charge starts before notifying.',
  'xiq/notify.charge.delay.type2':
      'Seconds after an AC (Type 2) charge starts before notifying.',
  'xiq/poll_subtick':
      'Poll several times per second for faster metric updates.',

  'xkn': 'Kia e-Niro and Hyundai Kona EV.',
  'xkn/canwrite': 'Allow CAN writes. All control functions depend on this.',
  'xkn/leftDrive': 'Left hand drive car. Disable for right hand drive.',
  'xkn/consoleKilometers':
      'The dashboard odometer reads kilometres. Disable for miles.',
  'xkn/cap_act_kwh':
      'Usable battery capacity when new, in Wh despite the key name.',
  'xkn/maxrange':
      'Range in km you normally reach at 100 percent SoC and 20 degrees C.',
  'xkn/suffrange': 'Notify or stop charging at this range in km. 0 = off.',
  'xkn/suffsoc':
      'Notify or stop charging at this state of charge in percent. 0 = off.',

  'xks': 'Kia Soul EV.',
  'xks/canwrite': 'Allow CAN writes. All control functions depend on this.',
  'xks/remote_charge_port':
      'Open the charge port with the hold button on the key fob.',
  'xks/cap_act_kwh':
      'Usable battery capacity when new, in Wh despite the key name.',
  'xks/maxrange':
      'Range in km you normally reach at 100 percent SoC and 20 degrees C.',
  'xks/suffrange': 'Notify or stop charging at this range in km. 0 = off.',
  'xks/suffsoc':
      'Notify or stop charging at this state of charge in percent. 0 = off.',

  'xtc': 'Think City.',
  'xtc/canwrite':
      "Allow CAN writes. Stored by the module's web page; the current firmware does not act on it.",
  'xtc/remote_charge_port':
      "Open the charge port with the hold button on the key fob. Stored by the module's web page; the current firmware does not act on it.",
  'xtc/cap_act_kwh':
      "Usable battery capacity when new, in Wh despite the key name. Not read by the current firmware.",
  'xtc/maxrange':
      "Range in km you normally reach at 100 percent SoC and 20 degrees C. Not read by the current firmware.",
  'xtc/suffrange':
      "Notify or stop charging at this range in km. 0 = off. Not read by the current firmware.",
  'xtc/suffsoc':
      "Notify or stop charging at this state of charge in percent. 0 = off. Not read by the current firmware.",

  'xme': 'Maxus eUniq 5 and 6.',
  'xme/suffrange': 'Notify when this range in km is reached. 0 = off.',
  'xme/suffsoc':
      'Notify when this state of charge in percent is reached. 0 = off.',

  'xmg': 'MG ZS EV, MG5, MG4 and Maxus eDeliver 3.',
  'xmg/caninterface':
      'CAN bus the car is connected to, 1 to 4. Same as app feature 10.',
  'xmg/bmstype':
      'BMS firmware: 0 original, 1 updated, 2 updated but SoC not reaching 100 percent.',
  'xmg/bmsval':
      "Numeric BMS version, set together with the BMS type. Unset, the module uses 1; its web page shows 0.",
  'xmg/vehtype':
      'Model version: MG5 0 = 49 kWh, 1 = 57 kWh; MG4 0 = 51 kWh, 1 = 64 kWh, 2 = 77 kWh.',
  'xmg/vehval': 'Numeric vehicle version derived from the version choice.',
  'xmg/bms.dod.lower':
      "Raw BMS SoC value (in tenths of a percent) taken as 0 percent. Set from the BMS type on the ZS EV; an MG4 writes 25 at every start.",
  'xmg/bms.dod.upper':
      "Raw BMS SoC value (in tenths of a percent) taken as 100 percent. Set from the BMS type on the ZS EV; an MG4 writes 930 at every start.",
  'xmg/polling.manual':
      "1 = only poll the car when polling is switched on manually, 0 = automatic. The MG4 and MG5 set 1 at every start.",
  'xmg/suffrange':
      "Notify when this range is reached, in km or miles as set in vehicle units.distance. 0 = off.",
  'xmg/suffsoc':
      'Notify when this state of charge in percent is reached. 0 = off.',

  'xmi': 'Mitsubishi i-MiEV, Peugeot iOn and Citroen C-Zero.',
  'xmi/oldheater':
      'First generation heater, fitted to cars up to and including 2011.',
  'xmi/newcell':
      '80 cell battery, fitted to Peugeot iOn and Citroen C-Zero with VIN starting VF and an eighth character Y.',

  'xnevo': 'NIU MQi GT EVO and GT 100.',
  'xnevo/rangeideal': 'Ideal range in km you reach in daily riding, 10 to 100.',
  'xnevo/cap_user@original':
      "Battery capacity in Ah per battery, 10 to 200. Default 26.",
  'xnevo/cap_user@fork':
      "Battery capacity in Ah per battery, 10 to 200. 0 = use the rated capacity the batteries report themselves (26 Ah for an original pack).",
  'xnevo/soh_user@original':
      "Own state of health in percent, 30 to 100. Default 100.",
  'xnevo/soh_user@fork':
      "Own state of health in percent, 30 to 100. 0 = use the value reported by the BMS.",
  'xnevo/gps_source':
      'Position source: modem (module GPS) or can (position from the scooter).',
  'xnevo/gpslog_interval':
      'Interval in seconds for buffered GPS log records, 1 to 3600. 0 = off.',
  'xnevo/dash_send':
      'Show the hottest cell of each battery in the weather view of the dashboard while the ignition is on. Requires a patched ECU firmware.',
  'xnevo/wx_send':
      'Show the weather forecast (Open-Meteo, fetched over the modem) in the weather view of the dashboard. Sends the rounded position to a third party. Requires a patched ECU firmware.',
  'xnevo/dash_cycle':
      'Seconds each view is held on the dashboard while pack temperatures and forecast are both switched on, 2 to 120.',
  'xnevo/wx_interval':
      'Minutes between two forecast fetches, 10 to 360. Leaving the forecast area (20 km) pulls the next one in.',
  'xnevo/wx_wind':
      'Gust speed in km/h from which the strong wind icon replaces the weather icon, 20 to 150. 0 = off.',

  'xnl': 'Nissan Leaf and e-NV200.',
  'xnl/canwrite':
      'Allow CAN writes. Remote heating and similar functions depend on this.',
  'xnl/modelyear':
      'Model year. Determines the CAN message format, which differs between years.',
  'xnl/ze1': 'ZE1 model. Uses a different CAN structure than ZE0 and AZE0.',
  'xnl/cabintempoffset':
      'Offset in degrees C applied to the cabin temperature sensor reading.',
  'xnl/cfg_ev_request_port@original':
      "EGPIO port wired to the EV system activation request line. Unset reads as port 0, although the module's web page shows 1.",
  'xnl/cfg_ev_request_port@fork':
      "EGPIO port wired to the EV system activation request line. Default 1.",
  'xnl/command.wakeup': 'Allow the car to be woken up over CAN.',
  'xnl/autocharge':
      'Start charging automatically when the cable is plugged in.',
  'xnl/maxGids': 'Gids of a new battery, used for the capacity calculation.',
  'xnl/newCarAh': 'Capacity in Ah of a new battery.',
  'xnl/whPerGid': 'Watt hours per gid used for the energy calculation.',
  'xnl/kmPerKWh':
      'Assumed consumption in km per kWh used for the range estimate.',
  'xnl/speeddivisor': 'Divisor applied to the raw CAN speed value.',
  'xnl/soc.newcar':
      'Calculate the state of charge against the new car capacity instead of the current one.',
  'xnl/soc.newcar.capacity':
      'Use the new car capacity for the state of charge calculation.',
  'xnl/soh.newcar':
      'Calculate the state of health against the new car capacity.',
  'xnl/suffrange': 'Notify or stop charging at this range in km. 0 = off.',
  'xnl/suffsoc':
      'Notify or stop charging at this state of charge in percent. 0 = off.',
  'xnl/suffrangecalc':
      'Range used for the sufficient range check: ideal or est (estimated).',
  'xnl/rangedrop':
      'Notify or restart charging when the range drops this many km below the sufficient range. 0 = off.',
  'xnl/socdrop':
      'Notify or restart charging when the state of charge drops this many percent below the sufficient level. 0 = off.',
  'xnl/minrange': 'Notify or stop discharging at this range in km. 0 = off.',
  'xnl/minsoc':
      'Notify or stop discharging at this state of charge in percent. 0 = off.',

  'xrt': 'Renault Twizy.',
  'xrt/canwrite': 'Allow CAN writes. All control functions depend on this.',
  'xrt/type': 'SEVCON controller type: SC80GB45 or SC45GB80.',
  'xrt/autoreset':
      'Allow the SEVCON tuning to be reset by pushing D-N-R three times in STOP.',
  'xrt/autopower': 'Adjust the power limit automatically to the battery state.',
  'xrt/console': 'A SimpleConsole display is connected.',
  'xrt/kickdown': 'Enable the kickdown function.',
  'xrt/kd_threshold':
      'Kickdown sensitivity. Lower value = higher overall sensitivity.',
  'xrt/kd_compzero':
      'Kickdown compensation. Lower value = higher sensitivity at high speed.',
  'xrt/cap_nom_ah': 'Usable capacity in Ah of a new battery.',
  'xrt/cap_act_prc':
      'Current capacity as a percentage of the nominal capacity.',
  'xrt/maxrange':
      'Range in km you normally reach at 100 percent SoC and 20 degrees C.',
  'xrt/suffrange': 'Notify or stop charging at this range in km. 0 = off.',
  'xrt/suffsoc':
      'Notify or stop charging at this state of charge in percent. 0 = off.',
  'xrt/chargemode': 'Default charge mode. 0 = standard.',
  'xrt/chargelevel': 'Default charge power limit. 0 = no limit.',
  'xrt/gpslogint':
      'Interval in seconds for GPS log records while driving. 0 = off.',
  'xrt/cell_volt_min': 'Cell voltage considered empty, used for the SoC scale.',
  'xrt/cell_volt_max': 'Cell voltage considered full, used for the SoC scale.',
  'xrt/motor_rpm_rated':
      'Rated motor speed in rpm used for the tuning profiles.',
  'xrt/motor_trq_breakdown':
      'Motor breakdown torque in Nm used for the tuning profiles.',
  'xrt/profile_user': 'Currently selected SEVCON tuning profile, 0 to 3.',
  'xrt/profile_cfgmode':
      'Profile the configuration mode operates on. Managed by the firmware.',
  'xrt/profile_buttons':
      'Profiles reachable via the console buttons, comma separated.',
  'xrt/aux_charger_port': 'EGPIO port that switches the auxiliary charger.',
  'xrt/aux_fan_port': 'EGPIO port that switches the auxiliary fan.',
  'xrt/lock_on': 'Speed limit in kph applied while the car is locked.',
  'xrt/valet_on': 'Odometer value in km at which valet mode was armed.',
  'xrt/dtc_autoreset': 'Clear stored diagnostic trouble codes automatically.',

  'xrt32': 'Renault Twingo III Phase 2 (electric).',
  'xrt32/suffrange': 'Notify or stop charging at this range in km. 0 = off.',
  'xrt32/suffsoc':
      'Notify or stop charging at this state of charge in percent. 0 = off.',
  'xrt32/full.km':
      'Range in km at full charge used for the ideal range, 126 WLTP or 155 NEFZ.',
  'xrt32/cell_interval_drv':
      "Interval in seconds for cell monitoring while driving. Stored, but the Twingo does not use it at present.",
  'xrt32/cell_interval_chg':
      "Interval in seconds for cell monitoring while charging. Stored, but the Twingo does not use it at present.",
  'xrt32/resettrip':
      'Reset the trip counters when charging starts instead of when driving starts.',
  'xrt32/resettotal':
      'Reset the calculated kWh per 100 km when the car is switched on. Disables itself after the reset.',
  'xrt32/reset.notify': 'Send a notification with the trip values on reset.',
  'xrt32/extended.stats':
      'Show extended statistics including maintenance and trip data. Not recommended for the iOS app.',
  'xrt32/12v.charge':
      'Charge the 12V battery when a low voltage alert is raised.',
  'xrt32/modem.check': 'Restart the modem when the WiFi connection is lost.',
  'xrt32/unlock.warning':
      'Warn when the car has been parked unlocked for ten minutes.',
  'xrt32/door.warning':
      'Warn when the car has been parked with open doors for ten minutes.',
  'xrt32/park.timeout':
      'Seconds parked before the warnings for an unlocked car and open doors are checked.',
  'xrt32/tpms.temp': 'Show the tyre temperatures.',
  'xrt32/led': 'Show the connection state on the EGPIO status LEDs.',
  'xrt32/calc.adcfactor':
      'Recalculate the 12V ADC factor automatically from the CAN voltage reading.',
  'xrt32/adc.samples':
      'Number of ADC samples averaged for the 12V calibration.',
  'xrt32/climate.notify':
      'Send a notification when preconditioning has been started.',
  'xrt32/precond.mode':
      'Preconditioning method: can (car climate), dieselheater or both.',
  'xrt32/dieselheater.egpio': 'EGPIO port that switches the diesel heater.',
  'xrt32/dieselheater.input.egpio':
      'EGPIO input port for the diesel heater feedback signal.',
  'xrt32/ignition.trigger':
      'Pulse an EGPIO port for one second, five seconds after the ignition is switched on.',
  'xrt32/ignition.egpio': 'EGPIO port used for the ignition trigger pulse.',
  'xrt32/lock.byte': 'Raw CAN command bytes used to lock the car.',
  'xrt32/unlock.byte': 'Raw CAN command bytes used to unlock the car.',
  'xrt32/indicator': "Flash the indicators after a lock or unlock command.",
  'xrt32/indicator.byte':
      "Raw CAN request bytes (hex) sent for the indicator flash.",

  'xrz': 'Renault Zoe Phase 1 and Kangoo Z.E.',
  'xrz/canwrite':
      'Allow CAN writes and OBD polling. Some functions depend on this.',
  'xrz/vehicle.type': 'Vehicle: 0 Zoe R240 (Ph1), 1 Kangoo.',
  'xrz/battcapacity': 'Battery capacity in Wh.',
  'xrz/rangeideal': 'Ideal range in km at full charge.',
  'xrz/suffrange': 'Notify or stop charging at this range in km. 0 = off.',
  'xrz/suffsoc':
      'Notify or stop charging at this state of charge in percent. 0 = off.',
  'xrz/enable_egpio':
      'Use EGPIO ports 3, 4 and 5 for Homelink 1 to 3 instead of climate control.',
  'xrz/reset.trip.charge':
      'Reset the trip counters when charging starts instead of when driving starts.',

  'xrz2': 'Renault Zoe Phase 2.',
  'xrz2/vCanEnabled':
      'The V-CAN bus is tapped and wired to CAN1. OBD-only users leave this off.',
  'xrz2/battcapacity': 'Battery capacity in Wh.',
  'xrz2/rangeideal': 'Expected range in km at full charge.',
  'xrz2/UseBMScalculation@original':
      'Take the energy charged per session and the energy used and recovered on a trip from the BMS counters instead of integrating battery voltage and current in the module.',
  'xrz2/UseBMScalculation@fork':
      'Take the energy charged per session and the energy used and recovered on a trip from the BMS counters instead of integrating battery voltage and current in the module.',
  'xrz2/coming_home_enabled':
      'Keep the headlights on for 30 seconds after locking, if they were on before.',
  'xrz2/remote_climate_enabled':
      'Repurpose the remote lighting button on the key fob to start climate control.',
  'xrz2/alt_unlock_cmd':
      'Use the alternative unlock command if the car does not react to the standard one.',
  'xrz2/hfm.rke_code':
      'Identity of the key fob, learned by the module from the unlock and boot buttons of a genuine key and sent in the key fob commands it builds itself (lock, unlock, lighting). 0 = not learned yet: the known identity of the vehicle variant is used. Clear it to have it learned again.',
  'xrz2/pv_charge_notification':
      'PV mode: suppress individual charge start and stop notifications and send one summary when unplugging.',
  'xrz2/dtc_autoscan':
      'Read the diagnostic trouble codes of all known ECUs 30 seconds after ignition on and after charge start. New confirmed DTCs are sent as an alert.',
  'xrz2/dtc_known':
      'DTCs already reported, maintained by the module ("ECU:code", space separated). Clear it to have every current DTC reported again.',
  'xrz2/chargeport_egpio': 'EGPIO port that opens the charge port flap.',
  'xrz2/chargeport_ignore_state':
      'Ignore the reported charge port state and always allow the flap command.',
  'xrz2/auto_12v_recharge_enabled':
      'Start the DC/DC converter automatically when the 12V voltage drops while the car is locked and not charging.',
  'xrz2/auto_12v_threshold':
      'Voltage below which the automatic 12V recharge starts.',
  'xrz2/dcdc_after_ignition_time':
      'Minutes the DC/DC converter keeps running after the ignition is switched off. Reduces contactor wear.',
  'xrz2/dcdc_soc_limit@original':
      "Stop the DC/DC converter when the traction battery falls to this state of charge. Unset, the module uses 50; its web page shows 80.",
  'xrz2/dcdc_soc_limit@fork':
      'Stop the DC/DC converter when the traction battery falls to this state of charge.',
  'xrz2/dcdc_time_limit':
      'Stop the DC/DC converter after this many minutes. 0 = only at the SoC limit.',
  'xrz2/auto_ptc_enabled':
      'Switch the PTC heaters on automatically when the outside temperature is in the configured range.',
  'xrz2/auto_ptc_temp_min':
      'Enable the PTC heaters above this outside temperature in degrees C.',
  'xrz2/auto_ptc_temp_max':
      'Enable the PTC heaters below this outside temperature in degrees C.',
  'xrz2/ignition_trigger_enabled':
      'Pulse an EGPIO port for one second, five seconds after the ignition is switched on.',
  'xrz2/ignition_trigger_egpio':
      'EGPIO port used for the ignition trigger pulse.',
  'xrz2/awake_alert_time':
      "Minutes the V-CAN may stay active with the ignition off and no reason to be awake before an alert is sent (an ECU stuck awake drains the 12V battery). 0 = off, at most 240.",

  'xrk3': 'Renault Kangoo 3rd generation E-Tech Electric.',
  'xrk3/rangeideal': 'Expected range in km at full charge.',
  'xrk3/UseBMScalculation':
      'Take the energy charged per session from the BMS energy counter instead of integrating battery voltage and current in the module.',
  'xrk3/hfm.rke_code':
      'Identity of the key fob, learned by the module from the unlock and boot buttons of a genuine key and sent in the key fob commands it builds itself (lock, unlock, lighting). 0 = not learned yet: the known identity of the vehicle variant is used. Clear it to have it learned again.',
  'xrk3/coming_home_enabled':
      'After locking, switch the headlights on through the key fob lighting function for about 30 seconds, if the low beam was on when the ignition was switched off.',
  'xrk3/remote_climate_enabled':
      'Repurpose the lighting button on the key fob to start climate control. Presses within 30 seconds of the last one are ignored.',
  'xrk3/pv_charge_notification':
      'PV mode: suppress individual charge start and stop notifications and send one summary when unplugging.',
  'xrk3/dtc_autoscan':
      'Read the diagnostic trouble codes of all known ECUs 30 seconds after ignition on and after charge start. New confirmed DTCs are sent as an alert.',
  'xrk3/dtc_known':
      'DTCs already reported, maintained by the module ("ECU:code", space separated). Clear it to have every current DTC reported again.',
  'xrk3/chargeport_egpio': 'EGPIO port that opens the charge port flap.',
  'xrk3/chargeport_ignore_state':
      'Ignore the reported charge port state and always allow the flap command.',
  'xrk3/auto_12v_recharge_enabled':
      'Start the DC/DC converter automatically when the 12V voltage drops while the ignition is off, the car is not charging and no preconditioning runs.',
  'xrk3/auto_12v_threshold':
      'Voltage below which the automatic 12V recharge starts, 11.0 to 14.0.',
  'xrk3/dcdc_after_ignition_time':
      'Minutes the DC/DC converter keeps running after the ignition is switched off, 0 to 60. Reduces contactor wear.',
  'xrk3/dcdc_soc_limit':
      'Stop the DC/DC converter when the traction battery falls to this state of charge, 5 to 100.',
  'xrk3/dcdc_time_limit':
      'Stop the DC/DC converter after this many minutes. 0 = only at the SoC limit.',
  'xrk3/ignition_trigger_enabled':
      'Pulse an EGPIO port for one second, five seconds after the ignition is switched on.',
  'xrk3/ignition_trigger_egpio':
      'EGPIO port used for the ignition trigger pulse.',
  'xrk3/awake_alert_time':
      "Minutes the V-CAN may stay active with the ignition off and no reason to be awake before an alert is sent (an ECU stuck awake drains the 12V battery). 0 = off, at most 240.",

  'xse': 'Smart ED and Smart EQ (451 and 453).',
  'xse/canwrite':
      'Allow CAN writes and OBD polling. Some functions depend on this.',
  'xse/rangeideal': 'Ideal range in km at full charge, 90 to 200.',
  'xse/soc_rsoc':
      'Show the real state of charge instead of the value shown in the car.',
  'xse/suffrange': 'Notify or stop charging at this range in km. 0 = off.',
  'xse/suffsoc':
      'Notify or stop charging at this state of charge in percent. 0 = off.',
  'xse/cell_interval_drv':
      'Interval in seconds for cell monitoring while driving. 0 = off.',
  'xse/cell_interval_chg':
      'Interval in seconds for cell monitoring while charging. 0 = off.',
  'xse/cell_interval_awk':
      'Interval in seconds for cell monitoring while awake. Below 30 seconds may keep the car awake.',
  'xse/lockstate':
      'Read the door lock state. Only needed when the external door status is wired to the expansion port.',
  'xse/gpio_highlow':
      'Invert the EGPIO direction (high to low instead of low to high) for lock and unlock.',
  'xse/doorlock.port': 'EGPIO port that locks the car.',
  'xse/doorunlock.port': 'EGPIO port that unlocks the car.',
  'xse/doorstatus.port': 'EGPIO input port carrying the lock status.',
  'xse/ignition.port': 'EGPIO port that switches the ignition.',
  'xse/egpio_timout': 'Minutes the ignition stays switched on.',
  'xse/preclimatime': 'Preconditioning duration in minutes.',
  'xse/autosetrecu': 'Set the air recirculation automatically. 0 = off.',
  'xse/notify.trip': 'Send a notification with the trip values after driving.',
  'xse/reset.trip.charge':
      'Reset the trip counters when charging starts instead of when driving starts.',
  'xse/reboot':
      'Minutes without a V2 server connection before the network is restarted. 0 = off.',
  'xse/doreboot': 'Trigger a module reboot. Reset by the firmware afterwards.',

  'xsq': 'smart EQ fortwo and forfour (453).',
  'xsq/canwrite':
      'Allow CAN writes at all times, needed for OBD polling and preconditioning.',
  'xsq/canwrite.caron': 'Only allow CAN writes while the car is switched on.',
  'xsq/canwrite.caroff': 'Only allow CAN writes while the car is switched off.',
  'xsq/canwrite.sleep': 'Clear the polling list while the car sleeps.',
  'xsq/suffrange': 'Notify or stop charging at this range in km. 0 = off.',
  'xsq/suffsoc':
      'Notify or stop charging at this state of charge in percent. 0 = off.',
  'xsq/full.km':
      'Range in km at full charge used for the ideal range, 126 WLTP or 155 NEFZ.',
  'xsq/bcvalue': 'Show the kWh per 100 km value read via OBD.',
  'xsq/resettrip':
      'Reset the trip counters when charging starts instead of when driving starts.',
  'xsq/resettotal':
      'Reset the calculated kWh per 100 km when the car is switched on. Disables itself after the reset.',
  'xsq/reset.notify': 'Send a notification with the trip values on reset.',
  'xsq/extended.stats':
      'Show extended statistics including maintenance and trip data. Not recommended for the iOS app.',
  'xsq/12v.charge':
      'Charge the 12V battery on a low voltage alert by running preconditioning.',
  'xsq/rebootnw':
      'Minutes without a server connection before the network is restarted. 0 = off.',
  'xsq/led':
      'Status LED on EGPIO 7 to 9: red no internet, blue internet, green V2 connected.',
  'xsq/unlock.warning':
      'Warn when the car has been parked unlocked for ten minutes.',
  'xsq/door.warning':
      'Warn when the car has been parked with open doors for ten minutes.',
  'xsq/park.timeout':
      'Seconds parked before the warnings for an unlocked car and open doors are checked.',
  'xsq/indicator':
      "Flash the indicators when locking and unlocking remotely. xsq preset removes this setting, which switches it off.",
  'xsq/gps.log':
      'Send GPS history records while driving, so gaps in the connection can be filled in.',
  'xsq/service.time':
      'Days until the next service. -1 = unknown, taken from the car.',
  'xsq/calc.adcfactor':
      'Recalculate the 12V ADC factor once per DC/DC charge from the CAN voltage reading.',
  'xsq/bms.alert.above.cycles':
      "Raise a BMS alert once the HV contactor has switched this many times. After each alert the module raises the threshold itself.",
  'xsq/bms.contactor.1h.limit':
      'Maximum contactor cycles per hour before an alert is raised.',
  'xsq/tpms.temp': 'Show the tyre temperatures.',
  'xsq/tpms.alert.enable': 'Raise alerts on low and high tyre pressure.',
  'xsq/tpms.front.pressure': 'Target front tyre pressure in kPa.',
  'xsq/tpms.rear.pressure': 'Target rear tyre pressure in kPa.',
  'xsq/tpms.value.warn':
      'Deviation in kPa from the target pressure that raises a warning.',
  'xsq/tpms.value.alert':
      'Deviation in kPa from the target pressure that raises an alert.',
  'xsq/obdii.743': 'Poll ECU 743, e.g. maintenance data.',
  'xsq/obdii.745': 'Poll ECU 745, e.g. the door lock state.',
  'xsq/obdii.745.tpms':
      'Poll the full TPMS data (pressure, temperature, alert). Off = pressure only.',
  'xsq/obdii.79b': 'Poll ECU 79b, e.g. the high voltage battery state.',
  'xsq/obdii.79b.cell':
      'Poll the BMS cell monitor (voltages, temperatures, resistances).',
  'xsq/obdii.7e4': 'Poll ECU 7e4, e.g. whether the charge plug is connected.',
  'xsq/obdii.7e4.dcdc': 'Poll the DC/DC converter values.',
  'xsq/cfg.preset.ver':
      'Status: version of the configuration preset applied last, set by the module.',
  'xsq/12v.trickle.time':
      "Minutes a 12 V trickle charge runs. 5 to 30.",
  'xsq/12v.trickle.park.days':
      "Days parked before a scheduled 12 V trickle charge. 0 = off.",
  'xsq/12v.trickle.park.time':
      "Local time (HH:MM) of the scheduled 12 V trickle charge.",
  'xsq/12v.trickle.park.duration':
      "Minutes the scheduled 12 V trickle charge runs. 5 to 30.",
  'xsq/charge12v.threshold':
      "Input of the trickle charge page: it sets vehicle 12v.alert to 12v.ref minus this voltage. Writing it alone changes nothing.",
  'xsq/dcdc.log':
      "Send a DC-DC converter log as a data notification every minute while charging.",
  'xsq/calc.adcfactor.base':
      "Which of the calculated 12 V ADC factors is applied (index; 2 = trimmed average).",
  'xsq/canwrite.alert':
      "Lock every CAN write option after an unexpected jump in HV contactor cycles; the module sets it itself on such a jump. Off releases the lock.",
  'xsq/12v.trickle.charging':
      "12 V voltage below which a trickle charge starts.",

  'xtr': 'Tesla Roadster.',
  'xtr/cooldown.current': 'Charge current in A used during battery cooldown.',
  'xtr/cooldown.templimit':
      'Battery temperature in degrees C at which cooldown stops.',
  'xtr/cooldown.timelimit': 'Maximum cooldown duration in minutes.',
  'xtr/digital.speedo': 'Show a digital speed readout on the dashboard.',
  'xtr/digital.speedo.reps':
      'Number of times each digital speed frame is repeated.',
  'xtr/protect.lock':
      'Refuse commands that could unlock the car while it is driving.',

  'xvu': 'VW e-Up, Skoda Citigo-e iV and SEAT Mii electric.',
  'xvu/canwrite':
      'Allow CAN writes. OBD polling and climate control depend on this. Same as app feature 15.',
  'xvu/modelyear':
      'Model year. Sets parameters that differ for pre-2020 cars, e.g. the battery capacity.',
  'xvu/con_obd': 'CAN1 is connected to the OBD2 port.',
  'xvu/con_t26': 'CAN3 is connected to the T26A plug under the passenger seat.',
  'xvu/cc_onbat':
      'Allow climate control while running on the traction battery. Same as app feature 22.',
  'xvu/cc_temp': 'Target cabin temperature in degrees C for climate control.',
  'xvu/chg_climit':
      'Charge current limit in A set in the car. Charging equipment may reduce it further.',
  'xvu/chg_soclimit':
      'Charge limit in percent used when no timer schedule is available.',
  'xvu/chg_autostop':
      'Stop charging automatically when the charge limit is reached.',
  'xvu/chg_workaround':
      'Enable the workaround for cars that abort charging after a wake-up.',
  'xvu/ctp.maxpower':
      'Charge power limit in kW used for the time-to-full estimate. 0 = no limit.',
  'xvu/bat.soh.source':
      'State of health source: vw (official value via OBD), charge (charge capacity) or range (range estimate).',
  'xvu/bms.autoreset':
      'Reset the cell statistics automatically at the start of each charge.',
  'xvu/cell_interval_drv':
      'Interval in seconds for cell monitoring while driving. 0 = off.',
  'xvu/cell_interval_chg':
      'Interval in seconds for cell monitoring while charging. 0 = off.',
  'xvu/cell_interval_awk':
      'Interval in seconds for cell monitoring while awake. Below 30 seconds may keep the car awake.',
  'xvu/dc_interval':
      'Interval in seconds for DC charge polling. 0 = use the charge interval.',
  'xvu/notify.charge.start.delay':
      'Seconds after a charge starts before notifying, so the charge type is known.',
  'xvu/serv_warn_days': 'Warn this many days before the next service is due.',
  'xvu/serv_warn_range': 'Warn this many km before the next service is due.',
  'xvu/tpms_warn': 'Tyre pressure deviation in kPa that raises a warning.',
  'xvu/tpms_alert': 'Tyre pressure deviation in kPa that raises an alert.',
  'xvu/log.socmon.storetime':
      'Days to keep state of charge monitor log records. 0 = do not log.',
  'xvu/log.chargecap.storetime':
      'Days to keep charge capacity log records. 0 = do not log.',
  'xvu/log.chargecap.cpstep':
      'Charge percentage step size between charge capacity log records.',
  'xvu/log.chargecap.minvalid':
      'Minimum charge voltage in V for a charge capacity record to count as valid.',

  'xte': 'Toyota e-TNGA platform: Toyota bZ4X and Subaru Solterra.',
  'xte/tpms.pressure.warn':
      'Tyre pressure in kPa below which a warning is raised.',
  'xte/tpms.pressure.alert':
      'Tyre pressure in kPa below which an alert is raised.',
  'xte/tpms.temp.warn':
      'Tyre temperature in degrees C above which a warning is raised.',
  'xte/tpms.temp.alert':
      'Tyre temperature in degrees C above which an alert is raised.',
  'xte/bat.nominal.ah':
      'Nominal pack capacity in Ah for the state of health. 0 = automatic, known for the 96-cell pack only.',
  'xte/bat.nominal.volt':
      'Nominal pack voltage in V. 0 = automatic, known for the 96-cell pack only.',

  'xvc': 'VW Crafter (2017 on, combustion engine).',
  'xvc/tank.capacity':
      'Fuel tank capacity in litres, used to turn the fuel level into litres.',
  'xvc/probe.interval':
      'Seconds between heartbeat polls while the vehicle is off. Shorter drains the 12V battery faster. 0 = off.',
  'xvc/probe.idle':
      "Seconds between heartbeat polls once the vehicle has been off for probe.idle.after minutes.",
  'xvc/probe.idle.after':
      "Minutes after switching off before the heartbeat slows down to probe.idle. 0 = never slow down.",

  'xvg': 'VW e-Golf.',

  'xji': 'Jaguar I-Pace.',
};
