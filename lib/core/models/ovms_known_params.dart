// Known OVMS module configuration parameters: structure only. Descriptions live in
// the localized text maps (ovms_param_texts*.dart). Keys, types, defaults and
// allowed values come from the OVMS V3 firmware sources (RegisterParam /
// GetParamValue* call sites and the built-in web configuration pages).

import 'package:ovms_connect/core/services/module_shell.dart';

import 'ovms_param_texts.dart';

enum OvmsValueType { text, boolean, integer, decimal, password, options }

class OvmsParamInstance {
  /// The config param (namespace) of this instance; set by [OvmsKnownParam].
  final String paramName;
  final String key;
  final OvmsValueType type;
  final String? defaultValue;
  final List<String>? allowedValues;

  /// The firmware line the key exists on, or null for both. The editor offers an
  /// unset key only there; on the other line nothing would read the stored value.
  final ModuleFirmware? only;

  const OvmsParamInstance({
    required this.key,
    this.paramName = '',
    this.type = OvmsValueType.text,
    this.defaultValue,
    this.allowedValues,
    this.only,
  });

  OvmsParamInstance _bind(String param, ModuleFirmware? paramOnly) =>
      OvmsParamInstance(
        key: key,
        paramName: param,
        type: type,
        defaultValue: defaultValue,
        allowedValues: allowedValues,
        only: only ?? paramOnly,
      );

  bool availableOn(ModuleFirmware firmware) => only == null || only == firmware;

  /// The line that reads this key when [firmware] does not, else null: a key left
  /// over from a change of firmware, which the editor still describes
  /// ([OvmsKnownParams.instanceFor]) but must mark as dead.
  ModuleFirmware? readOnlyBy(ModuleFirmware firmware) =>
      availableOn(firmware) ? null : only;

  /// Localized description for [localeCode], falling back to English. A key with a
  /// row per line has a text per line, `<param>/<key>@<line>`.
  String description(String localeCode) =>
      OvmsParamTexts.instance(localeCode, paramName, key, line: only?.name);
}

class OvmsKnownParam {
  final String name;
  final List<OvmsParamInstance> _rawInstances;

  /// The firmware line the whole namespace exists on, or null for both. Every
  /// instance inherits it unless it names its own.
  final ModuleFirmware? only;

  /// Instances with [OvmsParamInstance.paramName] bound to this param.
  late final List<OvmsParamInstance> knownInstances =
      List.unmodifiable(_rawInstances.map((i) => i._bind(name, only)));

  OvmsKnownParam({
    required this.name,
    List<OvmsParamInstance> knownInstances = const [],
    this.only,
  }) : _rawInstances = knownInstances;

  /// The instances that exist on [firmware].
  List<OvmsParamInstance> instancesOn(ModuleFirmware firmware) =>
      [for (final i in knownInstances) if (i.availableOn(firmware)) i];

  /// Localized description for [localeCode], falling back to English.
  String description(String localeCode) =>
      OvmsParamTexts.param(localeCode, name);
}

OvmsParamInstance _i(
  String key, {
  OvmsValueType type = OvmsValueType.text,
  String? def,
  List<String>? values,
  ModuleFirmware? only,
}) =>
    OvmsParamInstance(
      key: key,
      type: type,
      defaultValue: def,
      allowedValues: values,
      only: only,
    );

const _fork = ModuleFirmware.fork;
const _original = ModuleFirmware.original;

const _bool = OvmsValueType.boolean;
const _int = OvmsValueType.integer;
const _dec = OvmsValueType.decimal;
const _pwd = OvmsValueType.password;
const _opt = OvmsValueType.options;
const _pushoverPriorities = ['-2', '-1', '0', '1', '2'];

class OvmsKnownParams {
  static final List<OvmsKnownParam> params = List.unmodifiable([
    // Core module configuration.
    OvmsKnownParam(
      name: 'auto',
      knownInstances: [
        _i('init', type: _opt, def: 'yes', values: ['yes', 'minimal', 'no']),
        _i('vehicle.type'),
        _i('wifi.mode',
            type: _opt, def: 'ap', values: ['ap', 'client', 'apclient', 'off']),
        _i('wifi.ssid.ap', def: 'OVMS'),
        _i('wifi.ssid.client'),
        _i('modem', type: _bool, def: 'no'),
        _i('server.v2', type: _bool, def: 'no'),
        _i('server.v3', type: _bool, def: 'no'),
        _i('ota', type: _bool, def: 'yes'),
        _i('scripting', type: _bool, def: 'yes'),
        _i('dbc', type: _bool, def: 'no'),
        _i('egpio', type: _bool, def: 'no'),
        _i('ext12v', type: _bool, def: 'no'),
        _i('swcan', type: _bool, def: 'no'),
        _i('obd2ecu', type: _opt, values: ['', 'can1', 'can2', 'can3', 'can4']),
      ],
    ),

    OvmsKnownParam(
      name: 'vehicle',
      knownInstances: [
        _i('id'),
        _i('name'),
        _i('timezone'),
        _i('timezone_region'),
        // Unit preferences, one per metric group.
        _i('units.distance', type: _opt, def: 'km', values: ['km', 'miles']),
        _i('units.distanceshort', type: _opt, values: ['meters', 'feet']),
        _i('units.speed',
            type: _opt, def: 'kmph', values: ['kmph', 'miph', 'mps', 'ftps']),
        _i('units.accel', type: _opt, values: ['kmphps', 'miphps']),
        _i('units.accelshort', type: _opt, values: ['mpss', 'ftpss']),
        _i('units.power', type: _opt, values: ['kw', 'watts']),
        _i('units.energy',
            type: _opt, values: ['kwh', 'watthours', 'megajoules']),
        _i('units.consumption', type: _opt, values: [
          'whpkm',
          'whpmi',
          'kwhp100km',
          'kmpkwh',
          'mipkwh',
        ]),
        _i('units.temp',
            type: _opt, def: 'celcius', values: ['celcius', 'fahrenheit']),
        _i('units.pressure',
            type: _opt, def: 'kpa', values: ['kpa', 'pa', 'psi', 'bar']),
        _i('units.signal', type: _opt, values: ['dbm', 'sq']),
        _i('units.ratio', type: _opt, values: ['percent', 'permille']),
        _i('units.charge', type: _opt, values: ['amphours', 'kilocoulombs']),
        // Operation
        _i('canwrite', type: _bool, def: 'no'),
        _i('carbits', type: _int, def: '0'),
        _i('can.autooff', type: _bool, def: 'yes'),
        _i('stream', type: _int, def: '0'),
        _i('minsoc', type: _int, def: '0'),
        _i('climate.precondition', type: _bool, def: 'no'),
        _i('dbc.can1'),
        _i('dbc.can2'),
        _i('dbc.can3'),
        // 12V monitoring
        _i('12v.ref', type: _dec, def: '12.6'),
        _i('12v.alert', type: _dec, def: '1.6'),
        _i('12v.shutdown', type: _dec, def: '0'),
        _i('12v.shutdown_delay', type: _int, def: '2'),
        _i('12v.wakeup', type: _dec, def: '0'),
        _i('12v.wakeup_interval', type: _int, def: '60'),
        // Smoothing
        _i('accel.smoothing', type: _dec, def: '2.0'),
        _i('batpwr.smoothing', type: _dec, def: '2.0'),
        // BMS monitoring
        _i('bms.alerts.enabled', type: _bool, def: 'yes'),
        _i('bms.dev.voltage.warn', type: _dec),
        _i('bms.dev.voltage.alert', type: _dec),
        _i('bms.dev.voltage.maxgrad', type: _dec),
        _i('bms.dev.voltage.maxsddev', type: _dec),
        _i('bms.dev.temp.warn', type: _dec),
        _i('bms.dev.temp.alert', type: _dec),
        _i('bms.log.voltage.interval', type: _int, def: '0'),
        _i('bms.log.temp.interval', type: _int, def: '0'),
        // Brake light (EGPIO)
        _i('brakelight.enable', type: _bool, def: 'no'),
        _i('brakelight.port', type: _int, def: '1'),
        _i('brakelight.on', type: _dec, def: '1.3'),
        _i('brakelight.off', type: _dec, def: '0.7'),
        _i('brakelight.basepwr', type: _dec, def: '0'),
        _i('brakelight.ignftbrk', type: _bool, def: 'no'),
        // GPS / alarms
        _i('gps.sq.good', type: _int, def: '60'),
        _i('gps.sq.bad', type: _int, def: '40'),
        _i('flatbed.alarmdistance', type: _int, def: '500'),
        _i('flatbed.alarminterval', type: _int, def: '15'),
        _i('flatbed.simcombugdistance', type: _int, def: '500000'),
        _i('valet.alarmdistance', type: _int, def: '0'),
        _i('valet.alarminterval', type: _int, def: '15'),
        // TPMS
        _i('tpms.alerts.enabled', type: _bool, def: 'yes'),
        _i('tpms.fl'),
        _i('tpms.fr'),
        _i('tpms.rl'),
        _i('tpms.rr'),
      ],
    ),

    OvmsKnownParam(
      name: 'server.v3',
      knownInstances: [
        _i('server'),
        _i('user'),
        // Empty = 1883, or 8883 with TLS (ovms_server_v3.cpp).
        _i('port', type: _int),
        _i('tls', type: _bool, def: 'no'),
        _i('clientid'),
        _i('topic.prefix'),
        // Defaults differ per line (`OvmsServerV3` constructor), and the add dialog
        // fills the default in as the value: one entry per line.
        _i('updatetime.connected', type: _int, def: '10', only: _original),
        _i('updatetime.connected', type: _int, def: '3', only: _fork),
        _i('updatetime.idle', type: _int, def: '600'),
        _i('updatetime.on', type: _int, def: '5'),
        _i('updatetime.charging', type: _int, def: '10'),
        _i('updatetime.awake', type: _int, def: '60'),
        _i('updatetime.sendall', type: _int, def: '1200'),
        _i('updatetime.keepalive', type: _int, def: '1740', only: _original),
        _i('updatetime.keepalive', type: _int, def: '120', only: _fork),
        _i('updatetime.probe', type: _int, def: '60', only: _original),
        _i('updatetime.probe', type: _int, def: '0', only: _fork),
        _i('liveness.enabled', type: _bool, def: 'no', only: _original),
        _i('conn.stable_wait', type: _int, def: '10', only: _original),
        _i('conn.jitter.max', type: _int, def: '5', only: _original),
        _i('updatetime.immediately', type: _bool, def: 'no'),
        _i('updatetime.priority', type: _bool, def: 'no'),
        _i('metrics.include'),
        _i('metrics.exclude'),
        _i('metrics.include.immediately'),
        _i('metrics.exclude.immediately'),
        _i('metrics.priority'),
        _i('queue.modified', type: _int, def: '150'),
        _i('queue.sendall', type: _int, def: '100'),
        _i('retain.depth.limit', type: _bool, def: 'no'),
        _i('events.legacy_topic', type: _bool, def: 'yes'),
        _i('conn.retry.min', type: _int, def: '5', only: _fork),
        _i('conn.retry.max', type: _int, def: '60', only: _fork),
      ],
    ),

    OvmsKnownParam(
      name: 'server.v2',
      knownInstances: [
        _i('server'),
        _i('port', type: _int, def: '6867'),
        _i('tls', type: _bool, def: 'no'),
        _i('paranoid', type: _bool, def: 'no'),
        _i('password', type: _pwd),
        _i('updatetime.connected', type: _int, def: '60'),
        _i('updatetime.idle', type: _int, def: '600'),
        _i('timeout.rx', type: _int, def: '960'),
        _i('workaround.ios_tpms_display', type: _bool, def: 'yes'),
        _i('workaround.legacy_field_enc', type: _bool, def: 'no'),
        // Original firmware from 2026-11-29 on.
        _i('liveness.enabled', type: _bool, def: 'no', only: _original),
        _i('updatetime.probe', type: _int, def: '60', only: _original),
      ],
    ),

    OvmsKnownParam(
      name: 'modem',
      knownInstances: [
        _i('apn'),
        _i('apn.user'),
        _i('apn.password', type: _pwd),
        _i('pincode', type: _pwd),
        _i('wrongpincode', type: _bool, def: 'no'),
        // Selects the driver on the original only; the fork fixes it per board
        // (`MODEM_DRIVER_MODEL`).
        _i('driver', type: _opt, def: 'auto', values: [
          'auto',
          'SIM5360',
          'SIM7000',
          'SIM7600',
          'A7670',
        ], only: _original),
        _i('net.type',
            type: _opt, def: 'auto', values: ['auto', '2G', '3G', '4G']),
        // UART rate, set by AT+IPR at every modem start (`modem::ConfiguredBaud`);
        // any other value is ignored with a warning.
        _i('baud', type: _opt, def: '115200',
            values: ['115200', '230400', '460800', '921600'], only: _fork),
        _i('pdp.type',
            type: _opt, def: 'IPV4V6', values: ['IP', 'IPV6', 'IPV4V6'], only: _fork),
        _i('enable.net', type: _bool, def: 'yes'),
        // Absent is off: both consumers read it without a default
        // (`ovms_cellular.cpp`), although the web page shows it as on.
        _i('enable.sms', type: _bool, def: 'no'),
        _i('enable.gps', type: _bool, def: 'no'),
        _i('enable.gpstime', type: _bool, def: 'no'),
        _i('enable.gsmtime', type: _bool, def: 'no', only: _original),
        _i('enable.autotz', type: _bool, def: 'no', only: _original),
        _i('gps.parkpause', type: _int, def: '0'),
        _i('gps.parkreactivate', type: _int, def: '0'),
        _i('gps.parkreactlock', type: _int, def: '5'),
        _i('gps.parkreactawake', type: _bool, def: 'no'),
        _i('gps.parkholiday', type: _int, def: '3'),
        _i('gps.parkholiday.multi', type: _int, def: '5'),
      ],
    ),

    OvmsKnownParam(
      name: 'network',
      knownInstances: [
        _i('dns'),
        _i('mac'),
        _i('reboot.no.ip', type: _bool, def: 'no'),
        _i('modem.prefer.on', type: _bool, def: 'no'),
        // OvmsNetManager: absent = on while a V2/V3 server is enabled.
        _i('conncheck.v2v3', type: _bool, only: _original),
        _i('ipv6.prefer', type: _bool, def: 'yes', only: _fork),
        _i('ipv6.fallback', type: _int, def: '900', only: _fork),
        _i('ipv6.mtu', type: _int, def: '1400', only: _fork),
        _i('ppp.fsm.timeout', type: _int, def: '2', only: _fork),
        _i('ppp.lcp.echo', type: _int, def: '20', only: _fork),
        _i('ppp.lcp.fails', type: _int, def: '6', only: _fork),
        _i('fw.modem', type: _bool, def: 'yes', only: _fork),
        _i('fw.ping', type: _bool, def: 'no', only: _fork),
        _i('fw.ports', only: _fork),
        _i('fw.log', type: _bool, def: 'no', only: _fork),
        _i('wifi.sq.good', type: _dec, def: '-87'),
        _i('wifi.sq.bad', type: _dec, def: '-89'),
        _i('wifi.bad.reconnect', type: _bool, def: 'no'),
        _i('wifi.ap.bw', type: _opt, def: '20', values: ['20', '40']),
        _i('wifi.ap2client.enable', type: _bool, def: 'no'),
        _i('wifi.ap2client.timeout', type: _int, def: '30'),
        _i('wifi.ap2client.notify', type: _bool, def: 'no'),
        _i('wifi.scan.tmin', type: _int, def: '120'),
        _i('wifi.scan.tmax', type: _int, def: '120'),
        _i('modem.sq.good', type: _dec, def: '-93'),
        _i('modem.sq.bad', type: _dec, def: '-95'),
      ],
    ),

    OvmsKnownParam(
      name: 'ota',
      knownInstances: [
        // Empty = the line's own update server. Only the original has an eap
        // channel, so each line has its own text.
        _i('server', only: _original),
        _i('server', only: _fork),
        // Free text: empty = the tag the firmware was built with.
        _i('tag', only: _original),
        _i('tag', only: _fork),
        _i('auto.hour', type: _int, def: '2'),
        _i('auto.allow.modem', type: _bool, def: 'no'),
        _i('http.mru'),
        _i('vfs.mru'),
        _i('parttype.notified', type: _bool),
        _i('parttype.notifyversion', def: '3.3.006'),
        // Firmware trial after a flash (`ovms_boot.cpp`): this many crashes before
        // `fallback.validate` seconds of uptime boot the previous image.
        _i('fallback.enable', type: _bool, def: 'yes', only: _fork),
        _i('fallback.crashes', type: _int, def: '3', only: _fork),
        _i('fallback.validate', type: _int, def: '600', only: _fork),
        // Written by the firmware: `<version>|<size>` of an image the auto update
        // will not fetch again.
        _i('auto.rejected', only: _fork),
      ],
    ),

    OvmsKnownParam(
      name: 'power',
      knownInstances: [
        _i('enabled', type: _bool, def: 'no'),
        // powermgmt.h: hours, hours, minutes.
        _i('modemoff_delay', type: _int, def: '96'),
        _i('wifioff_delay', type: _int, def: '24'),
        // Unread on the original, whose alert shutdown is commented out (its delay
        // is vehicle 12v.shutdown_delay).
        _i('12v_shutdown_delay', type: _int, def: '30', only: _fork),
        // WiFi-side delays and periodic power saving of the original
        // (powermgmt.cpp ConfigChanged; defaults powermgmt.h).
        _i('modemoff_wifi_delay', type: _int, def: '0', only: _original),
        _i('modem_wifi_fallback', type: _bool, def: 'no', only: _original),
        _i('wifioff_if_disconnected',
            type: _bool, def: 'no', only: _original),
        _i('powersaving.enabled', type: _bool, def: 'no', only: _original),
        _i('powersaving.days', type: _int, def: '4', only: _original),
        _i('powersaving.target',
            type: _opt,
            def: 'both',
            values: ['modem', 'wifi', 'both', 'deepsleep'],
            only: _original),
        _i('powersaving.interval', type: _int, def: '6', only: _original),
        _i('powersaving.duration', type: _int, def: '15', only: _original),
        _i('powersaving.deepsleep_days',
            type: _int, def: '9', only: _original),
      ],
    ),

    OvmsKnownParam(
      name: 'notify',
      knownInstances: [
        // Every other instance is a notification subtype (e.g. charge.stopped)
        // holding a channel filter, see ovms_notify.cpp.
        _i('log.trip.storetime', type: _int, def: '0'),
        _i('log.trip.minlength', type: _dec, def: '0.2'),
        _i('log.grid.storetime', type: _int, def: '0'),
        _i('report.trip.enable', type: _bool, def: 'no'),
        _i('report.trip.minlength', type: _dec, def: '0.2'),
      ],
    ),

    OvmsKnownParam(
      name: 'http.server',
      knownInstances: [
        _i('enable.files', type: _bool, def: 'yes'),
        _i('enable.dirlist', type: _bool, def: 'yes'),
        _i('docroot', def: '/sd'),
        _i('auth.domain', def: 'ovms'),
        _i('auth.file', def: '.htpasswd'),
        _i('auth.global', type: _bool, def: 'yes'),
        _i('ws.txqueuesize', type: _int, def: '50'),
        // `/msg` needs the session cookie or `?apikey=` (ovms_webserver.cpp).
        _i('ws.auth', type: _bool, def: 'yes', only: _fork),
      ],
    ),

    OvmsKnownParam(name: 'http.plugin'),

    OvmsKnownParam(
      name: 'password',
      knownInstances: [
        _i('module', type: _pwd),
        _i('server.v2', type: _pwd),
        _i('server.v3', type: _pwd),
        _i('pin', type: _pwd),
        _i('changed', type: _bool),
      ],
    ),

    OvmsKnownParam(name: 'wifi.ssid'),
    OvmsKnownParam(name: 'wifi.ap'),

    OvmsKnownParam(
      name: 'module',
      knownInstances: [
        _i('init'),
        _i('cfgversion', type: _int),
        _i('debug.tasks', type: _bool, def: 'no'),
        _i('debug.heap.alert', type: _bool, def: 'no'),
        _i('duktape.heapsize', type: _int, def: '512'),
      ],
    ),

    OvmsKnownParam(
      name: 'system.adc',
      knownInstances: [
        _i('factor12v', type: _dec, def: '195.7'),
      ],
    ),

    OvmsKnownParam(
      name: 'log',
      knownInstances: [
        _i('level', type: _opt, def: 'info', values: [
          'none',
          'error',
          'warn',
          'info',
          'debug',
          'verbose',
        ]),
        _i('file.enable', type: _bool, def: 'no'),
        _i('file.path'),
        _i('file.maxsize', type: _int, def: '1024'),
        _i('file.keepdays', type: _int, def: '30'),
        _i('file.syncperiod', type: _int, def: '3'),
        _i('poller.timers', type: _bool, def: 'no'),
      ],
    ),

    OvmsKnownParam(
      name: 'sdcard',
      knownInstances: [
        _i('automount', type: _bool, def: 'yes'),
        _i('maxfreq.khz', type: _int, def: '16000'),
      ],
    ),

    OvmsKnownParam(
      name: 'pushover',
      knownInstances: [
        _i('enable', type: _bool, def: 'no'),
        _i('user_key', type: _pwd),
        _i('token', type: _pwd),
        _i('retry', type: _int, def: '30'),
        _i('expire', type: _int, def: '1800'),
        _i('sound.normal'),
        _i('sound.high'),
        _i('sound.emergency'),
        // np.<type>[/<subtype>] = priority; only the general types are listed.
        _i('np.alert', type: _opt, values: _pushoverPriorities),
        _i('np.info', type: _opt, values: _pushoverPriorities),
        _i('np.error', type: _opt, values: _pushoverPriorities),
      ],
    ),

    OvmsKnownParam(
      name: 'ssh.server',
      knownInstances: [_i('key')],
    ),
    OvmsKnownParam(
      name: 'ssh.info',
      knownInstances: [_i('fingerprint')],
    ),
    OvmsKnownParam(name: 'ssh.keys'),

    OvmsKnownParam(
      name: 'egpio',
      knownInstances: [
        _i('monitor.ports'),
        _i('monitor.interval', type: _int, def: '50'),
      ],
    ),

    OvmsKnownParam(
      name: 'dbc',
      knownInstances: [_i('autodirs')],
    ),

    OvmsKnownParam(
      name: 'obd2ecu',
      knownInstances: [
        _i('autocreate', type: _bool, def: 'no'),
        _i('private', type: _bool, def: 'no'),
      ],
    ),
    OvmsKnownParam(name: 'obd2ecu.map'),

    OvmsKnownParam(
      name: 'plugin',
      knownInstances: [
        _i('repo.refresh', type: _int, def: '3600'),
      ],
    ),
    OvmsKnownParam(name: 'plugin.repos'),
    OvmsKnownParam(name: 'plugin.enabled'),
    OvmsKnownParam(name: 'plugin.disabled'),

    OvmsKnownParam(
      name: 'can',
      knownInstances: [
        _i('log.events_filters', def: 'x*,vehicle*'),
        _i('log.metrics_filters'),
        _i('log.queuesize', type: _int, def: '100'),
        // canlog_monitor.cpp: frame lines per second, 0 = unlimited.
        _i('log.monitor.maxrate', type: _int, def: '20', only: _fork),
      ],
    ),
    OvmsKnownParam(name: 'tpms'),
    OvmsKnownParam(name: 'locations'),
    OvmsKnownParam(name: 'usr'),

    // Vehicle-specific configuration.
    OvmsKnownParam(
      name: 'xcb',
      knownInstances: [
        _i('use_swcan_adapter', type: _bool, def: 'no'),
        _i('extended_wakeup', type: _bool, def: 'no'),
        _i('notify_va_metrics', type: _bool, def: 'no'),
        _i('preheat.max_time', type: _int, def: '20'),
        _i('preheat.override_bcm', type: _bool, def: 'no'),
        _i('range.km', type: _int, def: '0'),
      ],
    ),

    OvmsKnownParam(
      name: 'xva',
      knownInstances: [
        _i('use_swcan_adapter', type: _bool, def: 'no'),
        _i('extended_wakeup', type: _bool, def: 'no'),
        _i('notify_va_metrics', type: _bool, def: 'no'),
        _i('preheat.max_time', type: _int, def: '20'),
        _i('preheat.override_bcm', type: _bool, def: 'no'),
        _i('range.km', type: _int, def: '0'),
        _i('battery.capacity', type: _dec, def: '0'),
        _i('soc.source',
            type: _opt, def: 'displayed', values: ['displayed', 'raw']),
        _i('control.enabled', type: _bool, def: 'no'),
        _i('chargelimit.enabled', type: _bool, def: 'no'),
        _i('chargelimit.soc', type: _int, def: '80'),
        _i('chargelimit.source',
            type: _opt, def: 'raw', values: ['raw', 'displayed']),
        _i('chargelimit.location'),
        _i('chargelimit.maxdefer', type: _int, def: '20'),
        _i('chargelimit.notify', type: _bool, def: 'yes'),
        _i('chargelimit.debug', type: _bool, def: 'no'),
        // State written by the module, kept across reboots.
        _i('chargelimit.unclear', type: _bool, def: 'no'),
        _i('modelyear', type: _int, def: '0'),
      ],
    ),

    OvmsKnownParam(
      name: 'xhi',
      knownInstances: [
        _i('range.ideal', type: _int, def: '200'),
        _i('range.user', type: _int, def: '200'),
        _i('range.smoothing', type: _int, def: '10'),
        _i('ctp.soclimit', type: _dec, def: '80'),
        _i('ctp.maxpower', type: _dec, def: '0'),
        _i('notify.charge.delay.ccs', type: _int, def: '15'),
        _i('notify.charge.delay.type2', type: _int, def: '3'),
        _i('tpms.pressure.warn', type: _dec, def: '230'),
        _i('tpms.pressure.alert', type: _dec, def: '220'),
        _i('tpms.temp.warn', type: _dec, def: '90'),
        _i('tpms.temp.alert', type: _dec, def: '100'),
      ],
    ),

    OvmsKnownParam(
      name: 'xiq',
      knownInstances: [
        _i('canwrite', type: _bool, def: 'no'),
        _i('leftDrive', type: _bool, def: 'yes'),
        // Read with GetParamValueInt: a decimal is cut off.
        _i('cap_act_kwh', type: _int),
        _i('maxrange', type: _int, def: '440'),
        _i('suffrange', type: _int, def: '0'),
        _i('suffsoc', type: _int, def: '0'),
        _i('notify.charge.delay.ccs', type: _int, def: '15'),
        _i('notify.charge.delay.type2', type: _int, def: '10'),
        _i('poll_subtick', type: _bool, def: 'yes'),
      ],
    ),

    OvmsKnownParam(
      name: 'xkn',
      knownInstances: [
        _i('canwrite', type: _bool, def: 'no'),
        _i('leftDrive', type: _bool, def: 'yes'),
        _i('consoleKilometers', type: _bool, def: 'yes'),
        // In Wh despite the name (kn_web.cpp).
        _i('cap_act_kwh', type: _int, def: '64000'),
        _i('maxrange', type: _int, def: '440'),
        _i('suffrange', type: _int, def: '0'),
        _i('suffsoc', type: _int, def: '0'),
      ],
    ),

    OvmsKnownParam(
      name: 'xks',
      knownInstances: [
        _i('canwrite', type: _bool, def: 'no'),
        _i('remote_charge_port', type: _bool, def: 'no'),
        // In Wh despite the name (ks_web.cpp).
        _i('cap_act_kwh', type: _int, def: '27000'),
        _i('maxrange', type: _int, def: '160'),
        _i('suffrange', type: _int, def: '0'),
        _i('suffsoc', type: _int, def: '0'),
      ],
    ),

    OvmsKnownParam(
      name: 'xtc',
      knownInstances: [
        _i('canwrite', type: _bool, def: 'no'),
        _i('remote_charge_port', type: _bool, def: 'no'),
        _i('cap_act_kwh', type: _int),
        _i('maxrange', type: _int),
        _i('suffrange', type: _int, def: '0'),
        _i('suffsoc', type: _int, def: '0'),
      ],
    ),

    OvmsKnownParam(
      name: 'xme',
      knownInstances: [
        _i('suffrange', type: _int, def: '0'),
        _i('suffsoc', type: _int, def: '0'),
      ],
    ),

    OvmsKnownParam(
      name: 'xmg',
      knownInstances: [
        _i('caninterface', type: _opt, def: '1', values: ['1', '2', '3', '4']),
        _i('bmstype', type: _opt, def: '0', values: ['0', '1', '2']),
        // The module falls back to 1 (DEFAULT_BMS_VERSION) for its DoD metrics; its
        // web page shows 0 for an unset key.
        _i('bmsval', type: _int, def: '1'),
        _i('vehtype', type: _opt, def: '0', values: ['0', '1', '2']),
        _i('vehval', type: _int, def: '0'),
        _i('bms.dod.lower', type: _dec),
        _i('bms.dod.upper', type: _dec),
        // Stored and compared as the number 1 (mg_web.cpp, vehicle_mg5.cpp): "yes"
        // reads as 0.
        _i('polling.manual', type: _opt, def: '0', values: ['0', '1']),
        _i('suffrange', type: _int, def: '0'),
        _i('suffsoc', type: _int, def: '0'),
      ],
    ),

    OvmsKnownParam(
      name: 'xmi',
      knownInstances: [
        _i('oldheater', type: _bool, def: 'no'),
        _i('newcell', type: _bool, def: 'no'),
      ],
    ),

    OvmsKnownParam(
      name: 'xnevo',
      knownInstances: [
        _i('rangeideal', type: _int, def: '70'),
        // Fork: 0 = what the packs report. The original has no 0 and defaults to
        // 26 Ah / 100 % (vehicle_niu_gtevo.cpp).
        _i('cap_user', type: _int, def: '26', only: _original),
        _i('cap_user', type: _int, def: '0', only: _fork),
        _i('soh_user', type: _int, def: '100', only: _original),
        _i('soh_user', type: _int, def: '0', only: _fork),
        _i('gps_source', type: _opt, def: 'modem', values: ['modem', 'can'], only: _fork),
        _i('gpslog_interval', type: _int, def: '0', only: _fork),
        _i('dash_send', type: _bool, def: 'no', only: _fork),
        _i('wx_send', type: _bool, def: 'no', only: _fork),
        _i('dash_cycle', type: _int, def: '10', only: _fork),
        _i('wx_interval', type: _int, def: '30', only: _fork),
        _i('wx_wind', type: _int, def: '20', only: _fork),
      ],
    ),

    OvmsKnownParam(
      name: 'xnl',
      knownInstances: [
        _i('canwrite', type: _bool, def: 'no'),
        _i('modelyear', type: _int, def: '2012'),
        _i('ze1', type: _bool, def: 'no'),
        _i('cabintempoffset', type: _dec, def: '0'),
        // The original reads it without a default (0 when unset), the fork with
        // DEFAULT_PIN_EV.
        _i('cfg_ev_request_port', type: _int, def: '0', only: _original),
        _i('cfg_ev_request_port', type: _int, def: '1', only: _fork),
        _i('command.wakeup', type: _bool, def: 'yes'),
        _i('autocharge', type: _bool, def: 'yes'),
        _i('maxGids', type: _int, def: '281'),
        _i('newCarAh', type: _dec, def: '66'),
        _i('whPerGid', type: _dec, def: '80'),
        _i('kmPerKWh', type: _dec, def: '7.1'),
        _i('speeddivisor', type: _dec, def: '98'),
        _i('soc.newcar', type: _bool, def: 'no'),
        _i('soc.newcar.capacity', type: _bool, def: 'no'),
        _i('soh.newcar', type: _bool, def: 'no'),
        _i('suffrange', type: _int, def: '0'),
        _i('suffsoc', type: _int, def: '0'),
        _i('suffrangecalc', type: _opt, def: 'ideal', values: ['ideal', 'est']),
        _i('rangedrop', type: _int, def: '0'),
        _i('socdrop', type: _int, def: '0'),
        _i('minrange', type: _int, def: '0'),
        _i('minsoc', type: _int, def: '0'),
      ],
    ),

    OvmsKnownParam(
      name: 'xrt',
      knownInstances: [
        _i('canwrite', type: _bool, def: 'no'),
        _i('type', type: _opt, values: ['SC80GB45', 'SC45GB80']),
        _i('autoreset', type: _bool, def: 'yes'),
        _i('autopower', type: _bool, def: 'yes'),
        _i('console', type: _bool, def: 'no'),
        _i('kickdown', type: _bool, def: 'yes'),
        _i('kd_threshold', type: _int, def: '35'),
        _i('kd_compzero', type: _int, def: '120'),
        _i('cap_nom_ah', type: _dec, def: '108'),
        _i('cap_act_prc', type: _dec, def: '100'),
        _i('maxrange', type: _int, def: '80'),
        _i('suffrange', type: _int, def: '0'),
        _i('suffsoc', type: _int, def: '0'),
        _i('chargemode', type: _int, def: '0'),
        _i('chargelevel', type: _int, def: '0'),
        _i('gpslogint', type: _int, def: '0'),
        _i('cell_volt_min', type: _dec, def: '3.165'),
        _i('cell_volt_max', type: _dec, def: '4.140'),
        _i('motor_rpm_rated', type: _dec, def: '0'),
        _i('motor_trq_breakdown', type: _dec, def: '0'),
        _i('profile_user', type: _int, def: '0'),
        _i('profile_cfgmode', type: _int),
        _i('profile_buttons', def: '0,1,2,3'),
        _i('aux_charger_port', type: _int),
        _i('aux_fan_port', type: _int),
        _i('lock_on', type: _int, def: '6'),
        _i('valet_on', type: _dec),
        _i('dtc_autoreset', type: _bool, def: 'no'),
      ],
    ),

    OvmsKnownParam(
      name: 'xrt32',
      only: _fork,
      knownInstances: [
        _i('suffrange', type: _int, def: '0'),
        _i('suffsoc', type: _int, def: '0'),
        _i('full.km', type: _int, def: '126'),
        _i('cell_interval_drv', type: _int, def: '60'),
        _i('cell_interval_chg', type: _int, def: '60'),
        _i('resettrip', type: _bool, def: 'yes'),
        _i('resettotal', type: _bool, def: 'no'),
        _i('reset.notify', type: _bool, def: 'no'),
        _i('extended.stats', type: _bool, def: 'no'),
        _i('12v.charge', type: _bool, def: 'yes'),
        _i('modem.check', type: _bool, def: 'no'),
        _i('unlock.warning', type: _bool, def: 'yes'),
        _i('door.warning', type: _bool, def: 'yes'),
        _i('park.timeout', type: _int, def: '600'),
        _i('tpms.temp', type: _bool, def: 'no'),
        _i('led', type: _bool, def: 'no'),
        _i('calc.adcfactor', type: _bool, def: 'no'),
        _i('adc.samples', type: _int, def: '4'),
        _i('climate.notify', type: _bool, def: 'no'),
        _i('precond.mode',
            type: _opt, def: 'can', values: ['can', 'dieselheater', 'both']),
        _i('dieselheater.egpio', type: _int, def: '0'),
        _i('dieselheater.input.egpio', type: _int, def: '1'),
        _i('ignition.trigger', type: _bool, def: 'no'),
        _i('ignition.egpio', type: _int, def: '1'),
        _i('lock.byte', def: '30010000'),
        _i('unlock.byte', def: '30010001'),
        // A switch; the request itself is `indicator.byte`.
        _i('indicator', type: _bool, def: 'no'),
        _i('indicator.byte', def: '30082002'),
      ],
    ),

    OvmsKnownParam(
      name: 'xrz',
      knownInstances: [
        _i('canwrite', type: _bool, def: 'no'),
        _i('vehicle.type', type: _opt, def: '0', values: ['0', '1']),
        _i('battcapacity', type: _int, def: '27000'),
        _i('rangeideal', type: _int, def: '160'),
        _i('suffrange', type: _int, def: '0'),
        _i('suffsoc', type: _int, def: '0'),
        _i('enable_egpio', type: _bool, def: 'no'),
        _i('reset.trip.charge', type: _bool, def: 'no'),
      ],
    ),

    OvmsKnownParam(
      name: 'xrz2',
      knownInstances: [
        _i('vCanEnabled', type: _bool, def: 'no'),
        _i('battcapacity', type: _int, def: '52000'),
        _i('rangeideal', type: _int, def: '350'),
        // The fork defaults to the BMS counters.
        _i('UseBMScalculation', type: _bool, def: 'no', only: _original),
        _i('UseBMScalculation', type: _bool, def: 'yes', only: _fork),
        _i('coming_home_enabled', type: _bool, def: 'no'),
        _i('remote_climate_enabled', type: _bool, def: 'no'),
        // The fork learns the fob identity instead and deletes this key at boot.
        _i('alt_unlock_cmd', type: _bool, def: 'no', only: _original),
        _i('hfm.rke_code', type: _int, def: '0', only: _fork),
        _i('pv_charge_notification', type: _bool, def: 'no'),
        _i('dtc_autoscan', type: _bool, def: 'no', only: _fork),
        _i('dtc_known', only: _fork),
        _i('chargeport_egpio', type: _int, def: '0', only: _fork),
        _i('chargeport_ignore_state', type: _bool, def: 'no', only: _fork),
        _i('auto_12v_recharge_enabled', type: _bool, def: 'no'),
        _i('auto_12v_threshold', type: _dec, def: '12.4'),
        _i('dcdc_after_ignition_time', type: _int, def: '0'),
        _i('dcdc_soc_limit', type: _int, def: '50', only: _original),
        _i('dcdc_soc_limit', type: _int, def: '30', only: _fork),
        _i('dcdc_time_limit', type: _int, def: '0'),
        _i('auto_ptc_enabled', type: _bool, def: 'no'),
        _i('auto_ptc_temp_min', type: _dec, def: '9.5'),
        _i('auto_ptc_temp_max', type: _dec, def: '20.0'),
        _i('ignition_trigger_enabled', type: _bool, def: 'no', only: _fork),
        _i('ignition_trigger_egpio', type: _int, def: '1', only: _fork),
        _i('awake_alert_time', type: _int, def: '30', only: _fork),
      ],
    ),

    // Derived from the Zoe Ph2 (vehicle_renaultkangoo3.cpp ConfigChanged), without
    // V-CAN switch, battery capacity and PTC automation.
    OvmsKnownParam(
      name: 'xrk3',
      only: _fork,
      knownInstances: [
        _i('rangeideal', type: _int, def: '285'),
        _i('UseBMScalculation', type: _bool, def: 'yes'),
        _i('hfm.rke_code', type: _int, def: '0'),
        _i('coming_home_enabled', type: _bool, def: 'no'),
        _i('remote_climate_enabled', type: _bool, def: 'no'),
        _i('pv_charge_notification', type: _bool, def: 'no'),
        _i('dtc_autoscan', type: _bool, def: 'no'),
        _i('dtc_known'),
        _i('chargeport_egpio', type: _int, def: '0'),
        _i('chargeport_ignore_state', type: _bool, def: 'no'),
        _i('auto_12v_recharge_enabled', type: _bool, def: 'no'),
        _i('auto_12v_threshold', type: _dec, def: '12.4'),
        _i('dcdc_after_ignition_time', type: _int, def: '0'),
        _i('dcdc_soc_limit', type: _int, def: '30'),
        _i('dcdc_time_limit', type: _int, def: '0'),
        _i('ignition_trigger_enabled', type: _bool, def: 'no'),
        _i('ignition_trigger_egpio', type: _int, def: '1'),
        _i('awake_alert_time', type: _int, def: '30'),
      ],
    ),

    OvmsKnownParam(
      name: 'xse',
      knownInstances: [
        _i('canwrite', type: _bool, def: 'no'),
        _i('rangeideal', type: _int, def: '135'),
        _i('soc_rsoc', type: _bool, def: 'no'),
        _i('suffrange', type: _int, def: '0'),
        _i('suffsoc', type: _int, def: '0'),
        _i('cell_interval_drv', type: _int, def: '60'),
        _i('cell_interval_chg', type: _int, def: '60'),
        _i('cell_interval_awk', type: _int, def: '60'),
        _i('lockstate', type: _bool, def: 'no'),
        _i('gpio_highlow', type: _bool, def: 'no'),
        _i('doorlock.port', type: _int, def: '9'),
        _i('doorunlock.port', type: _int, def: '8'),
        _i('doorstatus.port', type: _int, def: '6'),
        _i('ignition.port', type: _int, def: '7'),
        _i('egpio_timout', type: _int, def: '5'),
        _i('preclimatime', type: _int, def: '15'),
        _i('autosetrecu', type: _int, def: '0'),
        _i('notify.trip', type: _bool, def: 'yes'),
        _i('reset.trip.charge', type: _bool, def: 'no'),
        _i('reboot', type: _int, def: '0'),
        _i('doreboot', type: _bool, def: 'no'),
      ],
    ),

    OvmsKnownParam(
      name: 'xsq',
      knownInstances: [
        _i('canwrite', type: _bool, def: 'no'),
        _i('canwrite.caron', type: _bool, def: 'no'),
        _i('canwrite.caroff', type: _bool, def: 'no'),
        _i('canwrite.sleep', type: _bool, def: 'no'),
        _i('suffrange', type: _int, def: '0'),
        _i('suffsoc', type: _int, def: '0'),
        _i('full.km', type: _int, def: '126'),
        _i('bcvalue', type: _bool, def: 'no'),
        _i('resettrip', type: _bool, def: 'yes'),
        _i('resettotal', type: _bool, def: 'no'),
        _i('reset.notify', type: _bool, def: 'no'),
        _i('extended.stats', type: _bool, def: 'no'),
        _i('12v.charge', type: _bool, def: 'yes'),
        _i('rebootnw', type: _int, def: '20'),
        _i('led', type: _bool, def: 'no'),
        _i('unlock.warning', type: _bool, def: 'yes'),
        _i('door.warning', type: _bool, def: 'yes'),
        _i('park.timeout', type: _int, def: '600'),
        _i('indicator', type: _bool, def: 'no'),
        _i('gps.log', type: _bool, def: 'no'),
        _i('service.time', type: _int, def: '-1'),
        _i('calc.adcfactor', type: _bool, def: 'no'),
        _i('bms.alert.above.cycles', type: _int, def: '50000'),
        _i('bms.contactor.1h.limit', type: _int, def: '8'),
        _i('tpms.temp', type: _bool, def: 'yes'),
        _i('tpms.alert.enable', type: _bool, def: 'yes'),
        _i('tpms.front.pressure', type: _dec, def: '225'),
        _i('tpms.rear.pressure', type: _dec, def: '255'),
        _i('tpms.value.warn', type: _dec, def: '40'),
        _i('tpms.value.alert', type: _dec, def: '70'),
        _i('obdii.743', type: _bool, def: 'yes'),
        _i('obdii.745', type: _bool, def: 'yes'),
        _i('obdii.745.tpms', type: _bool, def: 'yes'),
        _i('obdii.79b', type: _bool, def: 'yes'),
        _i('obdii.79b.cell', type: _bool, def: 'yes'),
        _i('obdii.7e4', type: _bool, def: 'yes'),
        _i('obdii.7e4.dcdc', type: _bool, def: 'yes'),
        // Written by "xsq preset": the preset version the config is on.
        _i('cfg.preset.ver', type: _int, def: '0'),
        // 12 V trickle charge (vehicle_smarteq.cpp ConfigChanged).
        _i('12v.trickle.time', type: _int, def: '10'),
        _i('12v.trickle.park.days', type: _int, def: '0'),
        _i('12v.trickle.park.time', def: '12:00'),
        _i('12v.trickle.park.duration', type: _int, def: '10'),
        // Read only by the web page, which turns it into vehicle 12v.alert.
        _i('charge12v.threshold', type: _dec),
        _i('dcdc.log', type: _bool, def: 'no'),
        _i('calc.adcfactor.base', type: _int, def: '2'),
        // Original firmware from 2026-11-25 / 2026-12-06 on.
        _i('canwrite.alert', type: _bool, def: 'no', only: _original),
        _i('12v.trickle.charging', type: _dec, def: '12.0', only: _original),
      ],
    ),

    OvmsKnownParam(
      name: 'xtr',
      knownInstances: [
        _i('cooldown.current', type: _int, def: '12'),
        _i('cooldown.templimit', type: _int, def: '31'),
        _i('cooldown.timelimit', type: _int, def: '60'),
        _i('digital.speedo', type: _bool, def: 'no'),
        _i('digital.speedo.reps', type: _int, def: '3'),
        _i('protect.lock', type: _bool, def: 'yes'),
      ],
    ),

    OvmsKnownParam(
      name: 'xvu',
      knownInstances: [
        _i('canwrite', type: _bool, def: 'no'),
        _i('modelyear', type: _int, def: '2020'),
        _i('con_obd', type: _bool, def: 'yes'),
        _i('con_t26', type: _bool, def: 'yes'),
        _i('cc_onbat', type: _bool, def: 'no'),
        _i('cc_temp', type: _int, def: '21'),
        _i('chg_climit', type: _int, def: '16'),
        _i('chg_soclimit', type: _int, def: '80'),
        _i('chg_autostop', type: _bool, def: 'no'),
        _i('chg_workaround', type: _bool, def: 'no'),
        _i('ctp.maxpower', type: _dec, def: '0'),
        _i('bat.soh.source',
            type: _opt, def: 'vw', values: ['vw', 'charge', 'range']),
        _i('bms.autoreset', type: _bool, def: 'no'),
        _i('cell_interval_drv', type: _int, def: '15'),
        _i('cell_interval_chg', type: _int, def: '60'),
        _i('cell_interval_awk', type: _int, def: '60'),
        _i('dc_interval', type: _int, def: '0'),
        _i('notify.charge.start.delay', type: _int, def: '24'),
        _i('serv_warn_days', type: _int, def: '30'),
        _i('serv_warn_range', type: _int, def: '5000'),
        _i('tpms_warn', type: _dec, def: '80'),
        _i('tpms_alert', type: _dec, def: '60'),
        _i('log.socmon.storetime', type: _int, def: '0'),
        _i('log.chargecap.storetime', type: _int, def: '0'),
        _i('log.chargecap.cpstep', type: _int, def: '24'),
        _i('log.chargecap.minvalid', type: _int, def: '272'),
      ],
    ),

    OvmsKnownParam(
      name: 'xte',
      knownInstances: [
        _i('tpms.pressure.warn', type: _dec, def: '240'),
        _i('tpms.pressure.alert', type: _dec, def: '220'),
        _i('tpms.temp.warn', type: _dec, def: '90'),
        _i('tpms.temp.alert', type: _dec, def: '100'),
        // 0 = taken from the pack where its nominal is known (96 cells: 201.1 Ah,
        // 355 V), etnga_metrics.cpp.
        _i('bat.nominal.ah', type: _dec, def: '0'),
        _i('bat.nominal.volt', type: _dec, def: '0'),
      ],
    ),

    OvmsKnownParam(
      name: 'xvc',
      only: _fork,
      knownInstances: [
        _i('tank.capacity', type: _dec, def: '75'),
        _i('probe.interval', type: _int, def: '30'),
        _i('probe.idle', type: _int, def: '300'),
        _i('probe.idle.after', type: _int, def: '60'),
      ],
    ),

    OvmsKnownParam(name: 'xvg'),
    OvmsKnownParam(name: 'xji'),
  ]);

  static OvmsKnownParam? forName(String name) {
    for (final p in params) {
      if (p.name == name) return p;
    }
    return null;
  }

  /// The catalog entry for [key]. A key whose default differs per firmware line has
  /// two entries; [firmware] picks one, without it the first is returned.
  static OvmsParamInstance? instanceFor(String paramName, String key,
      {ModuleFirmware? firmware}) {
    final param = forName(paramName);
    if (param == null) return null;
    OvmsParamInstance? first;
    for (final i in param.knownInstances) {
      if (i.key != key) continue;
      if (firmware == null || i.availableOn(firmware)) return i;
      first ??= i;
    }
    return first;
  }
}
